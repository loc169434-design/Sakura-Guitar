package com.locnguyen.sakuraguitar.feature.paywall

import android.app.Activity
import android.content.Context
import android.content.ContextWrapper
import android.content.Intent
import android.net.Uri
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.defaultMinSize
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewmodel.compose.viewModel
import com.locnguyen.sakuraguitar.BuildConfig
import com.locnguyen.sakuraguitar.core.progression.BillingManager
import com.locnguyen.sakuraguitar.core.progression.HeartsState
import com.locnguyen.sakuraguitar.core.progression.ProPlanOffer
import com.locnguyen.sakuraguitar.core.progression.PurchaseOutcome
import com.locnguyen.sakuraguitar.core.progression.RestoreOutcome
import com.locnguyen.sakuraguitar.core.progression.TabScanQuotaStore
import com.locnguyen.sakuraguitar.ui.CircleIconButton
import com.locnguyen.sakuraguitar.ui.GuitarCard
import com.locnguyen.sakuraguitar.ui.GuitarPillButton
import com.locnguyen.sakuraguitar.ui.GuitarTactileButton
import com.locnguyen.sakuraguitar.ui.GuitarTheme
import com.locnguyen.sakuraguitar.ui.SakuraIcon
import com.locnguyen.sakuraguitar.ui.SakuraIconName
import com.locnguyen.sakuraguitar.ui.localized
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch

private const val PLAN_KEY_YEAR = BillingManager.PLAN_KEY_YEAR
private const val PLAN_KEY_MONTH = BillingManager.PLAN_KEY_MONTH

private tailrec fun Context.findActivity(): Activity? = when (this) {
    is Activity -> this
    is ContextWrapper -> baseContext.findActivity()
    else -> null
}

private fun openExternalUrl(context: Context, url: String) {
    runCatching {
        val intent = Intent(Intent.ACTION_VIEW, Uri.parse(url)).apply {
            if (context.findActivity() == null) {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
        }
        context.startActivity(intent)
    }
}

private data class PaywallPlanCardSpec(
    val planKey: String,
    val title: String,
    val priceDisplay: String,
    val subtitle: String,
    val primaryBadgeText: String?,
    val primaryBadgeTint: Color,
    val trialBadgeText: String?
)

private data class PaywallComparisonRowSpec(
    val feature: String,
    val freeValue: String,
    val proValue: String
)

sealed interface PaywallIntent {
    data class SelectPlan(val planKey: String) : PaywallIntent
    data class UpdateCountdown(val countdownText: String?) : PaywallIntent
    data class SetFeedbackBanner(val message: String?, val isWarning: Boolean = false) : PaywallIntent
}

data class PaywallUiState(
    val selectedPlanKey: String = PLAN_KEY_YEAR,
    val countdownText: String? = null,
    val feedbackBanner: String? = null,
    val isWarningBanner: Boolean = false
)

class PaywallViewModel : ViewModel() {
    private val _uiState = MutableStateFlow(PaywallUiState())
    val uiState: StateFlow<PaywallUiState> = _uiState.asStateFlow()

    fun handleIntent(intent: PaywallIntent) {
        when (intent) {
            is PaywallIntent.SelectPlan -> {
                _uiState.update {
                    it.copy(
                        selectedPlanKey = BillingManager.normalizePlanKey(intent.planKey),
                        feedbackBanner = null,
                        isWarningBanner = false
                    )
                }
            }

            is PaywallIntent.UpdateCountdown -> {
                _uiState.update { it.copy(countdownText = intent.countdownText) }
            }

            is PaywallIntent.SetFeedbackBanner -> {
                _uiState.update {
                    it.copy(
                        feedbackBanner = intent.message,
                        isWarningBanner = intent.isWarning
                    )
                }
            }
        }
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
fun SubscriptionPaywallDialog(
    heartsState: HeartsState,
    billingManager: BillingManager,
    onActivatePro: (String) -> Unit,
    onDebugRefillHearts: () -> Unit,
    onDebugResetFree: () -> Unit,
    onDismiss: () -> Unit,
    remainingTabScansToday: Int = TabScanQuotaStore.FREE_DAILY_LIMIT,
    viewModel: PaywallViewModel = viewModel()
) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()

    val uiState by viewModel.uiState.collectAsState()
    val isPurchasing by billingManager.isPurchasing.collectAsState()
    val isRestoring by billingManager.isRestoring.collectAsState()
    val isLoadingProducts by billingManager.isLoadingProducts.collectAsState()
    val billingStatus by billingManager.statusMessage.collectAsState()
    val offersByPlanKey by billingManager.offersByPlanKey.collectAsState()
    val hasLiveStorePrices by billingManager.hasLiveStorePrices.collectAsState()

    var showDebugControls by remember { mutableStateOf(false) }

    LaunchedEffect(Unit) {
        viewModel.handleIntent(PaywallIntent.SetFeedbackBanner(null))
        billingManager.loadProducts()
    }

    // Live 1-second heart regeneration countdown (30-min refill cycle)
    LaunchedEffect(heartsState) {
        while (true) {
            viewModel.handleIntent(
                PaywallIntent.UpdateCountdown(heartsState.nextHeartCountdownText())
            )
            delay(1_000L)
        }
    }

    // Compute localized plan cards & comparison rows dynamically inside @Composable for live Vi <-> En switching
    val savingsPercent = billingManager.computeYearlySavingsPercent() ?: BillingManager.DEFAULT_SAVINGS_PERCENT
    val yearlyLiveOffer: ProPlanOffer? = offersByPlanKey[PLAN_KEY_YEAR]
    val monthlyLiveOffer: ProPlanOffer? = offersByPlanKey[PLAN_KEY_MONTH]

    val planCards = listOf(
        PaywallPlanCardSpec(
            planKey = PLAN_KEY_YEAR,
            title = localized("Gói Năm", "Annual Plan"),
            priceDisplay = if (yearlyLiveOffer != null) {
                "${yearlyLiveOffer.formattedPrice} / ${yearlyLiveOffer.localizedPeriodUnit()}"
            } else {
                localized("290.000₫ / năm", "290,000₫ / yr")
            },
            subtitle = yearlyLiveOffer?.localizedPhasesSummary()
                ?: localized(
                    "~24.100₫/tháng · Gia hạn hằng năm, huỷ bất cứ lúc nào",
                    "~24,100₫/mo · Renews annually, cancel anytime"
                ),
            primaryBadgeText = localized(
                "Tiết kiệm nhất · Giảm $savingsPercent%",
                "Best value · Save $savingsPercent%"
            ),
            primaryBadgeTint = GuitarTheme.amberDeep,
            trialBadgeText = yearlyLiveOffer?.localizedTrialBadge()
        ),
        PaywallPlanCardSpec(
            planKey = PLAN_KEY_MONTH,
            title = localized("Gói Tháng", "Monthly Plan"),
            priceDisplay = if (monthlyLiveOffer != null) {
                "${monthlyLiveOffer.formattedPrice} / ${monthlyLiveOffer.localizedPeriodUnit()}"
            } else {
                localized("29.000₫ / tháng", "29,000₫ / mo")
            },
            subtitle = monthlyLiveOffer?.localizedPhasesSummary()
                ?: localized(
                    "Thanh toán mỗi tháng · Huỷ bất cứ lúc nào",
                    "Renews monthly · Cancel anytime"
                ),
            primaryBadgeText = null,
            primaryBadgeTint = GuitarTheme.teal,
            trialBadgeText = monthlyLiveOffer?.localizedTrialBadge()
        )
    )

    val comparisonRows = listOf(
        PaywallComparisonRowSpec(
            feature = localized("Tuner 6 dây & Điệu quạt", "6-string Tuner & Strumming"),
            freeValue = localized("Miễn phí ✓", "Free ✓"),
            proValue = "Pro ✓"
        ),
        PaywallComparisonRowSpec(
            feature = localized("Tim học bài & bài hát", "Hearts for lessons & songs"),
            freeValue = localized("5 tim (30p/tim, tập Drill +1)", "5 (30m, Drill +1)"),
            proValue = localized("Vô hạn ∞", "Unlimited ∞")
        ),
        PaywallComparisonRowSpec(
            feature = localized("Quét Ảnh/PDF sang TAB", "Photo/PDF to TAB scan"),
            freeValue = localized("3 lượt / ngày", "3 / day"),
            proValue = localized("Không giới hạn", "Unlimited")
        ),
        PaywallComparisonRowSpec(
            feature = localized("Tay 3D 360° & Capo 0–7 & Lộ trình 90 ngày", "3D Hand, Capo 0–7 & 90-Day Plan"),
            freeValue = localized("Cơ bản", "Basic"),
            proValue = localized("Toàn diện", "Full access")
        )
    )

    val selectedLiveOffer = offersByPlanKey[uiState.selectedPlanKey]
    val selectedCard = planCards.firstOrNull { it.planKey == uiState.selectedPlanKey } ?: planCards.first()
    val ctaLabel = when {
        isPurchasing -> localized("Đang mở Google Play...", "Opening Google Play…")
        heartsState.isSubscriber -> localized("Quản lý gói trên Google Play", "Manage subscription on Google Play")
        selectedLiveOffer?.hasFreeTrial == true -> localized(
            "Dùng thử miễn phí · ${selectedLiveOffer.formattedPrice}/${selectedLiveOffer.localizedPeriodUnit()}",
            "Start free trial · ${selectedLiveOffer.formattedPrice}/${selectedLiveOffer.localizedPeriodUnit()}"
        )
        else -> localized(
            "Mở khoá Sakura Pro · ${selectedCard.priceDisplay}",
            "Unlock Sakura Pro · ${selectedCard.priceDisplay}"
        )
    }

    Dialog(
        onDismissRequest = onDismiss,
        properties = DialogProperties(usePlatformDefaultWidth = false)
    ) {
        BoxWithConstraints(
            modifier = Modifier
                .fillMaxSize()
                .background(Color.Black.copy(alpha = 0.42f))
                .padding(horizontal = 10.dp, vertical = 10.dp),
            contentAlignment = Alignment.Center
        ) {
            val isTwoColumn = maxWidth >= 640.dp
            val isCompactHeight = maxHeight < 480.dp || !isTwoColumn

            GuitarCard(
                modifier = Modifier
                    .widthIn(max = 1040.dp)
                    .fillMaxWidth(if (isTwoColumn) 0.96f else 1f)
                    .fillMaxHeight(0.95f),
                padding = if (isCompactHeight) 12.dp else 18.dp,
                radius = 22.dp
            ) {
                Column(
                    modifier = Modifier
                        .fillMaxSize()
                        .verticalScroll(rememberScrollState()),
                    verticalArrangement = Arrangement.spacedBy(if (isCompactHeight) 8.dp else 12.dp)
                ) {
                    // Header row
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.SpaceBetween,
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Row(
                            modifier = Modifier.weight(1f),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(10.dp)
                        ) {
                            Box(
                                modifier = Modifier
                                    .size(38.dp)
                                    .clip(CircleShape)
                                    .background(GuitarTheme.gold.copy(alpha = 0.16f))
                                    .border(1.dp, GuitarTheme.gold.copy(alpha = 0.40f), CircleShape)
                                    .then(
                                        if (BuildConfig.DEBUG) {
                                            Modifier.clickable { showDebugControls = !showDebugControls }
                                        } else {
                                            Modifier
                                        }
                                    ),
                                contentAlignment = Alignment.Center
                            ) {
                                SakuraIcon(
                                    name = SakuraIconName.Crown,
                                    tint = GuitarTheme.amberDeep,
                                    size = 20.dp
                                )
                            }
                            Column {
                                Text(
                                    text = "Sakura Guitar Pro",
                                    color = GuitarTheme.ink,
                                    fontSize = if (isCompactHeight) 17.sp else 19.sp,
                                    fontWeight = FontWeight.Black
                                )
                                Text(
                                    text = if (heartsState.isSubscriber) {
                                        val activeLabel = if (heartsState.subscriptionPlan == PLAN_KEY_MONTH) {
                                            localized("Gói Tháng", "Monthly")
                                        } else {
                                            localized("Gói Năm", "Annual")
                                        }
                                        localized(
                                            "Đang kích hoạt Sakura Pro ($activeLabel) · ∞ Tim & Quét TAB vô hạn",
                                            "Sakura Pro active ($activeLabel) · ∞ Hearts & TAB scans"
                                        )
                                    } else {
                                        localized(
                                            "Học đàn không giới hạn tim · Quét Ảnh/PDF sang TAB vô hạn · 100% Offline AI",
                                            "Unlimited hearts · Unlimited Photo/PDF TAB scans · 100% Offline AI"
                                        )
                                    },
                                    color = GuitarTheme.inkSecondary,
                                    fontSize = 11.5.sp,
                                    maxLines = 2,
                                    overflow = TextOverflow.Ellipsis
                                )
                            }
                        }

                        CircleIconButton(
                            sakuraIcon = SakuraIconName.Close,
                            contentDescription = localized("Đóng", "Close"),
                            size = 44.dp,
                            onClick = onDismiss
                        )
                    }

                    FlowRow(
                        modifier = Modifier.fillMaxWidth(),
                        maxItemsInEachRow = if (isTwoColumn) 2 else 1,
                        verticalArrangement = Arrangement.spacedBy(10.dp),
                        horizontalArrangement = Arrangement.spacedBy(14.dp)
                    ) {
                        // Left Column: Live Hearts + TAB Quota Status & Free vs Sakura Pro Comparison Table
                        Column(
                            modifier = if (isTwoColumn) Modifier.weight(0.50f) else Modifier.fillMaxWidth(),
                            verticalArrangement = Arrangement.spacedBy(8.dp)
                        ) {
                            PaywallStatusSummaryStrip(
                                heartsState = heartsState,
                                countdownText = uiState.countdownText,
                                remainingTabScansToday = remainingTabScansToday
                            )

                            FreeVsProComparisonCard(rows = comparisonRows)

                            // Debug controls strictly gated behind BuildConfig.DEBUG (tap crown icon in debug to toggle)
                            if (BuildConfig.DEBUG && showDebugControls) {
                                Row(
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .padding(top = 2.dp),
                                    horizontalArrangement = Arrangement.spacedBy(8.dp)
                                ) {
                                    GuitarPillButton(
                                        text = "Debug: +5 Tim",
                                        sakuraIcon = SakuraIconName.HeartFilled,
                                        isSelected = false,
                                        accent = GuitarTheme.coralRose,
                                        minHeight = 44.dp,
                                        onClick = {
                                            onDebugRefillHearts()
                                            viewModel.handleIntent(
                                                PaywallIntent.SetFeedbackBanner(
                                                    localized("Đã nạp đầy 5/5 trái tim (Debug)", "Hearts refilled (debug)")
                                                )
                                            )
                                        }
                                    )
                                    if (heartsState.isSubscriber) {
                                        GuitarPillButton(
                                            text = localized("Debug: Về bản Free", "Debug · Free plan"),
                                            isSelected = false,
                                            accent = GuitarTheme.inkMuted,
                                            minHeight = 44.dp,
                                            onClick = {
                                                billingManager.clearDebugOverride()
                                                onDebugResetFree()
                                                viewModel.handleIntent(
                                                    PaywallIntent.SetFeedbackBanner(
                                                        localized("Đã chuyển về tài khoản Free (Debug)", "Switched to free (debug)")
                                                    )
                                                )
                                            }
                                        )
                                    }
                                }
                            }
                        }

                        // Right Column: 2 Clean US Plan Cards + Reference/Reload Notice + CTA + Compliance Footer
                        Column(
                            modifier = if (isTwoColumn) Modifier.weight(0.50f) else Modifier.fillMaxWidth(),
                            verticalArrangement = Arrangement.spacedBy(8.dp)
                        ) {
                            planCards.forEach { option ->
                                val isSelected = uiState.selectedPlanKey == option.planKey
                                PaywallPlanOptionCard(
                                    spec = option,
                                    isSelected = isSelected,
                                    isCompact = isCompactHeight,
                                    onSelect = {
                                        viewModel.handleIntent(PaywallIntent.SelectPlan(option.planKey))
                                    }
                                )
                            }

                            if (!hasLiveStorePrices) {
                                Row(
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .clip(RoundedCornerShape(12.dp))
                                        .background(GuitarTheme.surfaceSubtle)
                                        .border(1.dp, GuitarTheme.border, RoundedCornerShape(12.dp))
                                        .padding(horizontal = 10.dp, vertical = 6.dp),
                                    verticalAlignment = Alignment.CenterVertically,
                                    horizontalArrangement = Arrangement.SpaceBetween
                                ) {
                                    Text(
                                        text = if (isLoadingProducts) {
                                            localized(
                                                "Đang đồng bộ bảng giá trực tiếp từ Google Play...",
                                                "Loading live prices from Google Play…"
                                            )
                                        } else {
                                            localized(
                                                "Giá tham khảo VN · Kết nối mạng để tải giá trực tiếp Google Play",
                                                "Reference VN price · Connect to load live Google Play pricing"
                                            )
                                        },
                                        color = GuitarTheme.inkSecondary,
                                        fontSize = 11.sp,
                                        lineHeight = 14.sp,
                                        modifier = Modifier
                                            .weight(1f)
                                            .padding(end = 8.dp)
                                    )
                                    GuitarPillButton(
                                        text = localized("Tải lại giá Google Play", "Reload plans"),
                                        sakuraIcon = SakuraIconName.Refresh,
                                        minHeight = 44.dp,
                                        onClick = {
                                            if (!isLoadingProducts) {
                                                scope.launch {
                                                    viewModel.handleIntent(PaywallIntent.SetFeedbackBanner(null))
                                                    billingManager.loadProducts()
                                                }
                                            }
                                        }
                                    )
                                }
                            }

                            val banner = uiState.feedbackBanner ?: billingStatus
                            val isWarning = uiState.isWarningBanner ||
                                (uiState.feedbackBanner == null && !billingStatus.isNullOrBlank() &&
                                    (billingStatus!!.contains("Không thể", ignoreCase = true) ||
                                        billingStatus!!.contains("Could not", ignoreCase = true) ||
                                        billingStatus!!.contains("Chưa tìm thấy", ignoreCase = true) ||
                                        billingStatus!!.contains("No active", ignoreCase = true) ||
                                        billingStatus!!.contains("chưa hoàn tất", ignoreCase = true) ||
                                        billingStatus!!.contains("did not complete", ignoreCase = true)))
                            if (!banner.isNullOrBlank()) {
                                Box(
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .clip(RoundedCornerShape(10.dp))
                                        .background(
                                            if (isWarning) {
                                                GuitarTheme.warning.copy(alpha = 0.10f)
                                            } else {
                                                GuitarTheme.mintSoft
                                            }
                                        )
                                        .border(
                                            1.dp,
                                            if (isWarning) {
                                                GuitarTheme.warning.copy(alpha = 0.35f)
                                            } else {
                                                GuitarTheme.primary.copy(alpha = 0.35f)
                                            },
                                            RoundedCornerShape(10.dp)
                                        )
                                        .padding(horizontal = 10.dp, vertical = 6.dp)
                                ) {
                                    Text(
                                        text = banner,
                                        color = if (isWarning) GuitarTheme.warning else GuitarTheme.primaryDeep,
                                        fontSize = 11.5.sp,
                                        fontWeight = FontWeight.Bold,
                                        lineHeight = 15.sp
                                    )
                                }
                            }

                            GuitarTactileButton(
                                text = ctaLabel,
                                sakuraIcon = if (heartsState.isSubscriber) SakuraIconName.Crown else SakuraIconName.Sparkles,
                                color = GuitarTheme.primary,
                                lipColor = GuitarTheme.primaryLip,
                                enabled = !isPurchasing && !isRestoring,
                                minHeight = 48.dp,
                                onClick = {
                                    if (heartsState.isSubscriber) {
                                        openExternalUrl(context, BillingManager.MANAGE_SUBSCRIPTIONS_URL)
                                        return@GuitarTactileButton
                                    }
                                    val hostActivity = context.findActivity()
                                    scope.launch {
                                        when (val outcome = billingManager.purchase(hostActivity, uiState.selectedPlanKey)) {
                                            is PurchaseOutcome.Purchased -> {
                                                onActivatePro(outcome.planKey)
                                                viewModel.handleIntent(
                                                    PaywallIntent.SetFeedbackBanner(
                                                        message = localized(
                                                            "Đã kích hoạt Sakura Guitar Pro thành công!",
                                                            "Sakura Guitar Pro is now active!"
                                                        ),
                                                        isWarning = false
                                                    )
                                                )
                                            }
                                            is PurchaseOutcome.FallbackLocal -> {
                                                if (BuildConfig.DEBUG) {
                                                    onActivatePro(outcome.planKey)
                                                    viewModel.handleIntent(
                                                        PaywallIntent.SetFeedbackBanner(
                                                            message = localized(
                                                                "Đã kích hoạt Sakura Pro (chế độ Debug cục bộ)!",
                                                                "Sakura Pro activated locally (debug)"
                                                            ),
                                                            isWarning = false
                                                        )
                                                    )
                                                } else {
                                                    viewModel.handleIntent(
                                                        PaywallIntent.SetFeedbackBanner(
                                                            message = localized(
                                                                "Không thể kết nối Google Play. Vui lòng kiểm tra mạng và thử lại.",
                                                                "Could not reach Google Play. Check your connection and try again."
                                                            ),
                                                            isWarning = true
                                                        )
                                                    )
                                                }
                                            }
                                            is PurchaseOutcome.Failed -> {
                                                viewModel.handleIntent(
                                                    PaywallIntent.SetFeedbackBanner(
                                                        message = outcome.message,
                                                        isWarning = true
                                                    )
                                                )
                                            }
                                            PurchaseOutcome.Pending -> {
                                                viewModel.handleIntent(
                                                    PaywallIntent.SetFeedbackBanner(
                                                        message = localized(
                                                            "Giao dịch đang chờ Google Play xác nhận.",
                                                            "Waiting for confirmation from Google Play."
                                                        ),
                                                        isWarning = false
                                                    )
                                                )
                                            }
                                            PurchaseOutcome.Cancelled -> {
                                                viewModel.handleIntent(
                                                    PaywallIntent.SetFeedbackBanner(
                                                        message = localized("Đã huỷ giao dịch.", "Purchase canceled."),
                                                        isWarning = true
                                                    )
                                                )
                                            }
                                        }
                                    }
                                },
                                modifier = Modifier.fillMaxWidth()
                            )

                            // Mandatory Google Play Subscriptions Policy compliance footer links
                            FlowRow(
                                modifier = Modifier.fillMaxWidth(),
                                horizontalArrangement = Arrangement.spacedBy(6.dp),
                                verticalArrangement = Arrangement.spacedBy(6.dp)
                            ) {
                                FooterLinkChip(
                                    text = if (isRestoring) {
                                        localized("Đang khôi phục...", "Restoring…")
                                    } else {
                                        localized("Khôi phục giao dịch", "Restore purchases")
                                    },
                                    sakuraIcon = SakuraIconName.Refresh,
                                    enabled = !isPurchasing && !isRestoring,
                                    onClick = {
                                        scope.launch {
                                            when (val outcome = billingManager.restorePurchases()) {
                                                is RestoreOutcome.Found -> {
                                                    onActivatePro(outcome.planKey)
                                                    viewModel.handleIntent(
                                                        PaywallIntent.SetFeedbackBanner(
                                                            message = localized(
                                                                "Đã khôi phục gói Sakura Guitar Pro!",
                                                                "Restored Sakura Guitar Pro!"
                                                            ),
                                                            isWarning = false
                                                        )
                                                    )
                                                }
                                                RestoreOutcome.NoneFound -> {
                                                    viewModel.handleIntent(
                                                        PaywallIntent.SetFeedbackBanner(
                                                            message = localized(
                                                                "Chưa tìm thấy gói Sakura Pro đang hoạt động trên tài khoản Google Play này.",
                                                                "No active Sakura Pro subscription found on this Google Play account."
                                                            ),
                                                            isWarning = true
                                                        )
                                                    )
                                                }
                                                RestoreOutcome.OfflineUnavailable -> {
                                                    viewModel.handleIntent(
                                                        PaywallIntent.SetFeedbackBanner(
                                                            message = localized(
                                                                "Không thể kết nối Google Play. Vui lòng kiểm tra mạng và thử lại.",
                                                                "Could not reach Google Play. Check your internet connection and try again."
                                                            ),
                                                            isWarning = true
                                                        )
                                                    )
                                                }
                                            }
                                        }
                                    }
                                )

                                FooterLinkChip(
                                    text = localized("Quản lý gói trên Google Play", "Manage subscription"),
                                    onClick = { openExternalUrl(context, BillingManager.MANAGE_SUBSCRIPTIONS_URL) }
                                )

                                FooterLinkChip(
                                    text = localized("Chính sách quyền riêng tư", "Privacy Policy"),
                                    onClick = { openExternalUrl(context, BillingManager.PRIVACY_POLICY_URL) }
                                )

                                FooterLinkChip(
                                    text = localized("Để sau", "Later"),
                                    onClick = onDismiss
                                )
                            }

                            Text(
                                text = localized(
                                    "Thanh toán qua tài khoản Google Play và tự động gia hạn mỗi kỳ trừ khi bạn huỷ ít nhất 24 giờ trước ngày gia hạn. Bạn có thể quản lý hoặc huỷ bất cứ lúc nào tại Google Play > Thanh toán & gói thuê bao.",
                                    "Charged to your Google Play account and auto-renews each period unless canceled at least 24 hours before renewal. Manage or cancel anytime in Google Play > Payments & subscriptions."
                                ),
                                color = GuitarTheme.inkMuted,
                                fontSize = 10.5.sp,
                                lineHeight = 14.sp,
                                textAlign = TextAlign.Start,
                                modifier = Modifier.fillMaxWidth()
                            )
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun PaywallStatusSummaryStrip(
    heartsState: HeartsState,
    countdownText: String?,
    remainingTabScansToday: Int
) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(14.dp))
            .background(GuitarTheme.surfaceSubtle)
            .border(1.dp, GuitarTheme.border, RoundedCornerShape(14.dp))
            .padding(horizontal = 12.dp, vertical = 9.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(10.dp)
    ) {
        Box(
            modifier = Modifier
                .size(32.dp)
                .clip(CircleShape)
                .background(
                    if (heartsState.isSubscriber) {
                        GuitarTheme.mintSoft
                    } else {
                        GuitarTheme.coralRose.copy(alpha = 0.12f)
                    }
                ),
            contentAlignment = Alignment.Center
        ) {
            SakuraIcon(
                name = if (heartsState.isSubscriber) SakuraIconName.Crown else SakuraIconName.HeartFilled,
                tint = if (heartsState.isSubscriber) GuitarTheme.primary else GuitarTheme.coralRose,
                size = 17.dp
            )
        }
        Column(
            modifier = Modifier.weight(1f),
            verticalArrangement = Arrangement.spacedBy(2.dp)
        ) {
            val scanSummary = if (heartsState.isSubscriber) {
                localized("Quét TAB: ∞", "TAB scans: ∞")
            } else {
                val safeRem = remainingTabScansToday.coerceIn(0, TabScanQuotaStore.FREE_DAILY_LIMIT)
                localized(
                    "Quét TAB hôm nay: $safeRem/${TabScanQuotaStore.FREE_DAILY_LIMIT}",
                    "TAB scans today: $safeRem/${TabScanQuotaStore.FREE_DAILY_LIMIT}"
                )
            }
            Text(
                text = if (heartsState.isSubscriber) {
                    localized("Tim hiện tại: ∞ Vô hạn · $scanSummary", "Hearts: ∞ Unlimited · $scanSummary")
                } else {
                    localized(
                        "Tim hiện tại: ${heartsState.hearts}/${HeartsState.MAX_FREE_HEARTS} · $scanSummary",
                        "Hearts: ${heartsState.hearts}/${HeartsState.MAX_FREE_HEARTS} · $scanSummary"
                    )
                },
                color = GuitarTheme.ink,
                fontSize = 12.5.sp,
                fontWeight = FontWeight.ExtraBold
            )
            Text(
                text = when {
                    heartsState.isSubscriber -> localized(
                        "Mọi bài học, bài hát & quét Ảnh/PDF sang TAB đều mở không giới hạn",
                        "All lessons, songs & Photo/PDF TAB scans are unlocked without limits"
                    )
                    countdownText != null -> localized(
                        "Hồi +1 tim sau $countdownText (30 phút/tim · Tập Drill/Ghi nhớ nhận ngay +1 tim)",
                        "Next heart in $countdownText (30m/heart · Complete a Drill/Theory review for +1)"
                    )
                    else -> localized(
                        "5/5 tim sẵn sàng · Hồi 30 phút/tim hoặc tập Drill/Ghi nhớ nhận thêm +1 tim",
                        "5/5 hearts ready · Refills every 30m or earn +1 from Drill/Theory practice"
                    )
                },
                color = GuitarTheme.inkSecondary,
                fontSize = 11.sp,
                lineHeight = 14.5.sp
            )
        }
    }
}

@Composable
private fun FreeVsProComparisonCard(rows: List<PaywallComparisonRowSpec>) {
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(14.dp))
            .background(GuitarTheme.surface)
            .border(1.dp, GuitarTheme.border, RoundedCornerShape(14.dp))
            .padding(horizontal = 12.dp, vertical = 10.dp),
        verticalArrangement = Arrangement.spacedBy(7.dp)
    ) {
        Row(
            modifier = Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically
        ) {
            Text(
                text = localized("So sánh quyền lợi", "Free vs Sakura Pro"),
                color = GuitarTheme.ink,
                fontSize = 12.5.sp,
                fontWeight = FontWeight.ExtraBold,
                modifier = Modifier.weight(1.26f)
            )
            Text(
                text = localized("Miễn phí", "Free"),
                color = GuitarTheme.inkSecondary,
                fontSize = 11.5.sp,
                fontWeight = FontWeight.Bold,
                textAlign = TextAlign.Center,
                modifier = Modifier.weight(0.90f)
            )
            Text(
                text = "Sakura Pro",
                color = GuitarTheme.primaryDeep,
                fontSize = 11.5.sp,
                fontWeight = FontWeight.ExtraBold,
                textAlign = TextAlign.Center,
                modifier = Modifier.weight(0.98f)
            )
        }

        HorizontalDivider(thickness = 1.dp, color = GuitarTheme.border)

        rows.forEachIndexed { idx, row ->
            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(6.dp)
            ) {
                Text(
                    text = row.feature,
                    color = GuitarTheme.ink,
                    fontSize = 11.5.sp,
                    fontWeight = FontWeight.SemiBold,
                    lineHeight = 14.5.sp,
                    modifier = Modifier.weight(1.26f)
                )
                Text(
                    text = row.freeValue,
                    color = GuitarTheme.inkSecondary,
                    fontSize = 11.sp,
                    lineHeight = 14.sp,
                    textAlign = TextAlign.Center,
                    modifier = Modifier.weight(0.90f)
                )
                Box(
                    modifier = Modifier
                        .weight(0.98f)
                        .clip(RoundedCornerShape(8.dp))
                        .background(GuitarTheme.mintSoft)
                        .padding(horizontal = 5.dp, vertical = 3.dp),
                    contentAlignment = Alignment.Center
                ) {
                    Text(
                        text = row.proValue,
                        color = GuitarTheme.primaryDeep,
                        fontSize = 10.5.sp,
                        maxLines = 1,
                        fontWeight = FontWeight.ExtraBold,
                        textAlign = TextAlign.Center
                    )
                }
            }
            if (idx < rows.lastIndex) {
                HorizontalDivider(thickness = 0.5.dp, color = GuitarTheme.borderSubtle)
            }
        }
    }
}

@Composable
private fun PaywallPlanOptionCard(
    spec: PaywallPlanCardSpec,
    isSelected: Boolean,
    isCompact: Boolean,
    onSelect: () -> Unit
) {
    val shape = RoundedCornerShape(14.dp)
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .defaultMinSize(minHeight = 64.dp)
            .clip(shape)
            .background(if (isSelected) GuitarTheme.mintSoft else GuitarTheme.surface)
            .border(
                width = if (isSelected) 2.dp else 1.dp,
                color = if (isSelected) GuitarTheme.primary else GuitarTheme.border,
                shape = shape
            )
            .selectable(
                selected = isSelected,
                role = Role.RadioButton,
                onClick = onSelect
            )
            .padding(horizontal = 12.dp, vertical = if (isCompact) 8.dp else 10.dp),
        verticalArrangement = Arrangement.spacedBy(4.dp)
    ) {
        if (spec.primaryBadgeText != null || spec.trialBadgeText != null) {
            Row(
                horizontalArrangement = Arrangement.spacedBy(6.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                if (spec.primaryBadgeText != null) {
                    Text(
                        text = spec.primaryBadgeText,
                        color = Color.White,
                        fontSize = 10.sp,
                        fontWeight = FontWeight.ExtraBold,
                        modifier = Modifier
                            .clip(CircleShape)
                            .background(spec.primaryBadgeTint)
                            .padding(horizontal = 8.dp, vertical = 2.dp)
                    )
                }
                if (spec.trialBadgeText != null) {
                    Text(
                        text = spec.trialBadgeText,
                        color = GuitarTheme.primaryDeep,
                        fontSize = 10.sp,
                        fontWeight = FontWeight.ExtraBold,
                        modifier = Modifier
                            .clip(CircleShape)
                            .background(GuitarTheme.primary.copy(alpha = 0.14f))
                            .border(1.dp, GuitarTheme.primary.copy(alpha = 0.35f), CircleShape)
                            .padding(horizontal = 8.dp, vertical = 2.dp)
                    )
                }
            }
        }

        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.SpaceBetween,
            verticalAlignment = Alignment.CenterVertically
        ) {
            Row(
                modifier = Modifier
                    .weight(1f)
                    .padding(end = 8.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(9.dp)
            ) {
                Box(
                    modifier = Modifier
                        .size(20.dp)
                        .clip(CircleShape)
                        .background(if (isSelected) GuitarTheme.primary else Color.Transparent)
                        .border(
                            width = 1.5.dp,
                            color = if (isSelected) GuitarTheme.primary else GuitarTheme.borderStrong,
                            shape = CircleShape
                        ),
                    contentAlignment = Alignment.Center
                ) {
                    if (isSelected) {
                        SakuraIcon(
                            name = SakuraIconName.Check,
                            tint = Color.White,
                            size = 12.dp
                        )
                    }
                }

                Column(verticalArrangement = Arrangement.spacedBy(1.dp)) {
                    Text(
                        text = spec.title,
                        color = GuitarTheme.ink,
                        fontSize = 14.5.sp,
                        fontWeight = FontWeight.ExtraBold
                    )
                    Text(
                        text = spec.subtitle,
                        color = GuitarTheme.inkSecondary,
                        fontSize = 11.sp,
                        lineHeight = 14.sp
                    )
                }
            }

            Text(
                text = spec.priceDisplay,
                color = if (isSelected) GuitarTheme.primaryDeep else GuitarTheme.ink,
                fontSize = 15.5.sp,
                fontWeight = FontWeight.Black,
                textAlign = TextAlign.End
            )
        }
    }
}

@Composable
private fun FooterLinkChip(
    text: String,
    onClick: () -> Unit,
    sakuraIcon: SakuraIconName? = null,
    enabled: Boolean = true
) {
    Row(
        modifier = Modifier
            .defaultMinSize(minHeight = 44.dp)
            .clip(RoundedCornerShape(11.dp))
            .background(GuitarTheme.surfaceSubtle)
            .border(1.dp, GuitarTheme.border, RoundedCornerShape(11.dp))
            .clickable(enabled = enabled, onClick = onClick)
            .padding(horizontal = 10.dp, vertical = 7.dp),
        horizontalArrangement = Arrangement.spacedBy(5.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        if (sakuraIcon != null) {
            SakuraIcon(
                name = sakuraIcon,
                tint = GuitarTheme.inkSecondary,
                size = 14.dp
            )
        }
        Text(
            text = text,
            color = GuitarTheme.inkSecondary,
            fontSize = 11.5.sp,
            fontWeight = FontWeight.Bold
        )
    }
}
