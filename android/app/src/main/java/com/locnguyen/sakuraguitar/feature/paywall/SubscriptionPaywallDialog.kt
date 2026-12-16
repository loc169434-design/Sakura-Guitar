package com.locnguyen.sakuraguitar.feature.paywall

import android.app.Activity
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.defaultMinSize
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.AutoAwesome
import androidx.compose.material.icons.rounded.CheckCircle
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material.icons.rounded.Favorite
import androidx.compose.material.icons.rounded.Restore
import androidx.compose.material.icons.rounded.WorkspacePremium
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewmodel.compose.viewModel
import com.locnguyen.sakuraguitar.BuildConfig
import com.locnguyen.sakuraguitar.core.progression.BillingManager
import com.locnguyen.sakuraguitar.core.progression.HeartsState
import com.locnguyen.sakuraguitar.core.progression.PurchaseOutcome
import com.locnguyen.sakuraguitar.ui.CircleIconButton
import com.locnguyen.sakuraguitar.ui.GuitarCard
import com.locnguyen.sakuraguitar.ui.GuitarPillButton
import com.locnguyen.sakuraguitar.ui.GuitarTactileButton
import com.locnguyen.sakuraguitar.ui.GuitarTheme
import com.locnguyen.sakuraguitar.ui.SakuraIconName
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch

private const val PLAN_KEY_MONTH = "month"
private const val PLAN_KEY_YEAR = "year"
private const val PLAN_KEY_LIFETIME = "lifetime"

private data class ProPlanOption(
    val planKey: String,
    val title: String,
    val fallbackPrice: String,
    val periodSubtitle: String,
    val badgeText: String?,
    val badgeColor: Color
)

private val PRO_PLAN_OPTIONS: List<ProPlanOption> = listOf(
    ProPlanOption(
        planKey = PLAN_KEY_MONTH,
        title = "Gói Tháng",
        fallbackPrice = "79.000đ",
        periodSubtitle = "Thanh toán mỗi tháng · Huỷ bất cứ lúc nào",
        badgeText = null,
        badgeColor = GuitarTheme.teal
    ),
    ProPlanOption(
        planKey = PLAN_KEY_YEAR,
        title = "Gói Năm",
        fallbackPrice = "499.000đ",
        periodSubtitle = "Chỉ ~41.500đ/tháng · Phổ biến nhất",
        badgeText = "Tiết kiệm 47%",
        badgeColor = GuitarTheme.gold
    ),
    ProPlanOption(
        planKey = PLAN_KEY_LIFETIME,
        title = "Trọn đời",
        fallbackPrice = "999.000đ",
        periodSubtitle = "Mua 1 lần duy nhất · Sở hữu vĩnh viễn",
        badgeText = "Ưu đãi",
        badgeColor = GuitarTheme.lavender
    )
)

private val PRO_BENEFIT_ITEMS: List<String> = listOf(
    "Trái tim vô hạn (∞) — Luyện tập & trả lời câu hỏi thoải mái không lo hết lượt",
    "Huấn luyện viên Tay 3D 360° & Capo ảo 0–7 cho toàn bộ 18 hợp âm và 29 bản nhạc",
    "Quét ảnh & PDF Tab/Sheet (OMR AI ngoại tuyến) thành bài tập tương tác tức thì",
    "Lộ trình AI 60/90 ngày, Rada điểm yếu & Gia sư giọng nói Tiếng Việt trọn vẹn"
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
                        selectedPlanKey = intent.planKey,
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

@Composable
fun SubscriptionPaywallDialog(
    heartsState: HeartsState,
    billingManager: BillingManager,
    onActivatePro: (String) -> Unit,
    onDebugRefillHearts: () -> Unit,
    onDebugResetFree: () -> Unit,
    onDismiss: () -> Unit,
    viewModel: PaywallViewModel = viewModel()
) {
    val context = LocalContext.current
    val activity = context as? Activity
    val scope = rememberCoroutineScope()

    val uiState by viewModel.uiState.collectAsState()
    val isPurchasing by billingManager.isPurchasing.collectAsState()
    val isRestoring by billingManager.isRestoring.collectAsState()
    val billingStatus by billingManager.statusMessage.collectAsState()

    LaunchedEffect(Unit) {
        billingManager.loadProducts()
    }

    // Live 1-second heart regeneration countdown
    LaunchedEffect(heartsState) {
        while (true) {
            viewModel.handleIntent(
                PaywallIntent.UpdateCountdown(heartsState.nextHeartCountdownText())
            )
            delay(1_000L)
        }
    }

    Dialog(
        onDismissRequest = onDismiss,
        properties = DialogProperties(usePlatformDefaultWidth = false)
    ) {
        BoxWithConstraints(
            modifier = Modifier
                .fillMaxSize()
                .background(Color.Black.copy(alpha = 0.42f))
                .padding(horizontal = 24.dp, vertical = 14.dp),
            contentAlignment = Alignment.Center
        ) {
            val isCompactHeight = maxHeight < 460.dp

            GuitarCard(
                modifier = Modifier
                    .fillMaxWidth(0.95f)
                    .fillMaxHeight(0.94f),
                padding = if (isCompactHeight) 12.dp else 18.dp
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
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(10.dp)
                        ) {
                            Box(
                                modifier = Modifier
                                    .size(36.dp)
                                    .clip(CircleShape)
                                    .background(GuitarTheme.gold.copy(alpha = 0.20f)),
                                contentAlignment = Alignment.Center
                            ) {
                                Icon(
                                    imageVector = Icons.Rounded.WorkspacePremium,
                                    contentDescription = null,
                                    tint = GuitarTheme.gold,
                                    modifier = Modifier.size(22.dp)
                                )
                            }
                            Column {
                                Text(
                                    text = "Sakura Guitar Pro · Học đàn không giới hạn",
                                    color = GuitarTheme.ink,
                                    fontSize = if (isCompactHeight) 16.sp else 18.sp,
                                    fontWeight = FontWeight.Black
                                )
                                Text(
                                    text = if (heartsState.isSubscriber) {
                                        "Đang kích hoạt gói Sakura Pro (${heartsState.subscriptionPlan ?: PLAN_KEY_YEAR})"
                                    } else {
                                        "Mở khoá trái tim vô hạn, 3D Hand Coach & Quét Tab AI"
                                    },
                                    color = GuitarTheme.inkSecondary,
                                    fontSize = 11.sp
                                )
                            }
                        }

                        CircleIconButton(
                            icon = Icons.Rounded.Close,
                            contentDescription = "Đóng",
                            size = 44.dp,
                            onClick = onDismiss
                        )
                    }

                    // 2-Column Body
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.spacedBy(14.dp)
                    ) {
                        // Left Column: Current Hearts Status + 4 Benefits + Debug Helpers
                        Column(
                            modifier = Modifier.weight(0.48f),
                            verticalArrangement = Arrangement.spacedBy(8.dp)
                        ) {
                            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                                // Hearts Status Card
                                Row(
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .clip(RoundedCornerShape(14.dp))
                                        .background(GuitarTheme.coralRose.copy(alpha = 0.12f))
                                        .border(
                                            1.dp,
                                            GuitarTheme.coralRose.copy(alpha = 0.35f),
                                            RoundedCornerShape(14.dp)
                                        )
                                        .padding(10.dp),
                                    verticalAlignment = Alignment.CenterVertically,
                                    horizontalArrangement = Arrangement.spacedBy(10.dp)
                                ) {
                                    Icon(
                                        imageVector = Icons.Rounded.Favorite,
                                        contentDescription = null,
                                        tint = GuitarTheme.coralRose,
                                        modifier = Modifier.size(24.dp)
                                    )
                                    Column {
                                        Text(
                                            text = if (heartsState.isSubscriber) {
                                                "Trái tim hiện tại: ∞ Vô hạn (Sakura Pro)"
                                            } else {
                                                "Trái tim hiện tại: ${heartsState.hearts}/${HeartsState.MAX_FREE_HEARTS}"
                                            },
                                            color = GuitarTheme.ink,
                                            fontSize = 13.sp,
                                            fontWeight = FontWeight.ExtraBold
                                        )
                                        val countdown = uiState.countdownText
                                        Text(
                                            text = if (heartsState.isSubscriber) {
                                                "Bạn có thể học mọi bài không giới hạn lượt sai"
                                            } else if (countdown != null) {
                                                "Hồi thêm +1 tim sau $countdown (3 giờ / tim)"
                                            } else {
                                                "Trái tim đã đầy sẵn sàng cho bài học mới"
                                            },
                                            color = GuitarTheme.inkSecondary,
                                            fontSize = 11.sp
                                        )
                                    }
                                }

                                // 4 Pro Benefits
                                PRO_BENEFIT_ITEMS.forEach { benefit ->
                                    Row(
                                        verticalAlignment = Alignment.Top,
                                        horizontalArrangement = Arrangement.spacedBy(8.dp)
                                    ) {
                                        Icon(
                                            imageVector = Icons.Rounded.CheckCircle,
                                            contentDescription = null,
                                            tint = GuitarTheme.mint,
                                            modifier = Modifier
                                                .padding(top = 2.dp)
                                                .size(16.dp)
                                        )
                                        Text(
                                            text = benefit,
                                            color = GuitarTheme.ink,
                                            fontSize = 12.sp,
                                            lineHeight = 16.sp
                                        )
                                    }
                                }
                            }

                            // Debug controls strictly gated behind BuildConfig.DEBUG
                            if (BuildConfig.DEBUG) {
                                Row(
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .padding(top = 6.dp),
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
                                                PaywallIntent.SetFeedbackBanner("Đã nạp đầy 5/5 trái tim (Debug)")
                                            )
                                        }
                                    )
                                    if (heartsState.isSubscriber) {
                                        GuitarPillButton(
                                            text = "Debug: Về bản Free",
                                            isSelected = false,
                                            accent = GuitarTheme.inkMuted,
                                            minHeight = 44.dp,
                                            onClick = {
                                                onDebugResetFree()
                                                viewModel.handleIntent(
                                                    PaywallIntent.SetFeedbackBanner("Đã chuyển về tài khoản Free (Debug)")
                                                )
                                            }
                                        )
                                    }
                                }
                            }
                        }

                        // Right Column: 3 Tactile Plans + Purchase CTA + 44dp Footer CTAs
                        Column(
                            modifier = Modifier.weight(0.52f),
                            verticalArrangement = Arrangement.spacedBy(8.dp)
                        ) {
                            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                                PRO_PLAN_OPTIONS.forEach { option ->
                                    val isSelected = uiState.selectedPlanKey == option.planKey
                                    val priceLabel = billingManager.displayPrice(
                                        planKey = option.planKey,
                                        fallback = option.fallbackPrice
                                    )

                                    Row(
                                        modifier = Modifier
                                            .fillMaxWidth()
                                            .clip(RoundedCornerShape(14.dp))
                                            .background(
                                                if (isSelected) {
                                                    GuitarTheme.primary.copy(alpha = 0.12f)
                                                } else {
                                                    GuitarTheme.surfaceRaised
                                                }
                                            )
                                            .border(
                                                width = if (isSelected) 2.dp else 1.dp,
                                                color = if (isSelected) GuitarTheme.primary else GuitarTheme.border,
                                                shape = RoundedCornerShape(14.dp)
                                            )
                                            .clickable {
                                                viewModel.handleIntent(PaywallIntent.SelectPlan(option.planKey))
                                            }
                                            .padding(horizontal = 12.dp, vertical = if (isCompactHeight) 8.dp else 10.dp),
                                        horizontalArrangement = Arrangement.SpaceBetween,
                                        verticalAlignment = Alignment.CenterVertically
                                    ) {
                                        Column(modifier = Modifier.weight(1f)) {
                                            Row(
                                                verticalAlignment = Alignment.CenterVertically,
                                                horizontalArrangement = Arrangement.spacedBy(6.dp)
                                            ) {
                                                Text(
                                                    text = option.title,
                                                    color = GuitarTheme.ink,
                                                    fontSize = 14.sp,
                                                    fontWeight = FontWeight.ExtraBold
                                                )
                                                if (option.badgeText != null) {
                                                    Text(
                                                        text = option.badgeText,
                                                        color = Color.White,
                                                        fontSize = 10.sp,
                                                        fontWeight = FontWeight.ExtraBold,
                                                        modifier = Modifier
                                                            .clip(CircleShape)
                                                            .background(option.badgeColor)
                                                            .padding(horizontal = 7.dp, vertical = 2.dp)
                                                    )
                                                }
                                            }
                                            Text(
                                                text = option.periodSubtitle,
                                                color = GuitarTheme.inkSecondary,
                                                fontSize = 11.sp
                                            )
                                        }

                                        Text(
                                            text = priceLabel,
                                            color = if (isSelected) GuitarTheme.primary else GuitarTheme.ink,
                                            fontSize = 16.sp,
                                            fontWeight = FontWeight.Black
                                        )
                                    }
                                }
                            }

                            val banner = uiState.feedbackBanner ?: billingStatus
                            val isWarning = uiState.isWarningBanner ||
                                (uiState.feedbackBanner == null && !billingStatus.isNullOrBlank() &&
                                    (billingStatus!!.contains("Không thể", ignoreCase = true) ||
                                        billingStatus!!.contains("Chưa tìm thấy", ignoreCase = true) ||
                                        billingStatus!!.contains("chưa hoàn tất", ignoreCase = true)))
                            if (!banner.isNullOrBlank()) {
                                Text(
                                    text = banner,
                                    color = if (isWarning) GuitarTheme.warning else GuitarTheme.teal,
                                    fontSize = 11.sp,
                                    fontWeight = FontWeight.Bold,
                                    modifier = Modifier.padding(vertical = 2.dp)
                                )
                            }

                            Spacer(modifier = Modifier.height(4.dp))

                            Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                                GuitarTactileButton(
                                    text = if (isPurchasing) "Đang xử lý thanh toán..." else "Mở khoá Sakura Pro",
                                    icon = Icons.Rounded.AutoAwesome,
                                    color = GuitarTheme.primary,
                                    lipColor = GuitarTheme.primaryLip,
                                    enabled = !isPurchasing && !isRestoring,
                                    onClick = {
                                        scope.launch {
                                            when (val outcome = billingManager.purchase(activity, uiState.selectedPlanKey)) {
                                                is PurchaseOutcome.Purchased -> {
                                                    onActivatePro(outcome.planKey)
                                                    viewModel.handleIntent(
                                                        PaywallIntent.SetFeedbackBanner(
                                                            message = "Đã kích hoạt Sakura Pro thành công!",
                                                            isWarning = false
                                                        )
                                                    )
                                                }
                                                is PurchaseOutcome.FallbackLocal -> {
                                                    if (BuildConfig.DEBUG) {
                                                        onActivatePro(outcome.planKey)
                                                        viewModel.handleIntent(
                                                            PaywallIntent.SetFeedbackBanner(
                                                                message = "Đã kích hoạt Sakura Pro (chế độ Debug cục bộ)!",
                                                                isWarning = false
                                                            )
                                                        )
                                                    } else {
                                                        viewModel.handleIntent(
                                                            PaywallIntent.SetFeedbackBanner(
                                                                message = "Không thể kết nối Google Play. Vui lòng kiểm tra mạng và thử lại.",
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
                                                            message = "Giao dịch đang chờ xác nhận từ Google Play.",
                                                            isWarning = false
                                                        )
                                                    )
                                                }
                                                PurchaseOutcome.Cancelled -> {
                                                    viewModel.handleIntent(
                                                        PaywallIntent.SetFeedbackBanner(
                                                            message = "Đã huỷ giao dịch.",
                                                            isWarning = true
                                                        )
                                                    )
                                                }
                                            }
                                        }
                                    },
                                    modifier = Modifier.fillMaxWidth()
                                )

                                Row(
                                    modifier = Modifier.fillMaxWidth(),
                                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                                    verticalAlignment = Alignment.CenterVertically
                                ) {
                                    Row(
                                        modifier = Modifier
                                            .weight(1f)
                                            .defaultMinSize(minHeight = 44.dp)
                                            .clip(RoundedCornerShape(12.dp))
                                            .background(GuitarTheme.surfaceRaised)
                                            .border(1.dp, GuitarTheme.border, RoundedCornerShape(12.dp))
                                            .clickable(enabled = !isPurchasing && !isRestoring) {
                                                scope.launch {
                                                    val restoredPlan = billingManager.restorePurchases()
                                                    if (restoredPlan != null) {
                                                        onActivatePro(restoredPlan)
                                                        viewModel.handleIntent(
                                                            PaywallIntent.SetFeedbackBanner(
                                                                message = "Đã khôi phục gói Sakura Pro ($restoredPlan)!",
                                                                isWarning = false
                                                            )
                                                        )
                                                    } else {
                                                        viewModel.handleIntent(
                                                            PaywallIntent.SetFeedbackBanner(
                                                                message = "Chưa tìm thấy giao dịch Sakura Pro trước đó.",
                                                                isWarning = true
                                                            )
                                                        )
                                                    }
                                                }
                                            }
                                            .padding(horizontal = 10.dp, vertical = 8.dp),
                                        horizontalArrangement = Arrangement.Center,
                                        verticalAlignment = Alignment.CenterVertically
                                    ) {
                                        Icon(
                                            imageVector = Icons.Rounded.Restore,
                                            contentDescription = null,
                                            tint = GuitarTheme.inkSecondary,
                                            modifier = Modifier.size(15.dp)
                                        )
                                        Text(
                                            text = if (isRestoring) " Đang khôi phục..." else " Khôi phục giao dịch",
                                            color = GuitarTheme.inkSecondary,
                                            fontSize = 12.sp,
                                            fontWeight = FontWeight.Bold
                                        )
                                    }

                                    Box(
                                        modifier = Modifier
                                            .defaultMinSize(minWidth = 84.dp, minHeight = 44.dp)
                                            .clip(RoundedCornerShape(12.dp))
                                            .background(GuitarTheme.surfaceRaised)
                                            .border(1.dp, GuitarTheme.border, RoundedCornerShape(12.dp))
                                            .clickable(onClick = onDismiss)
                                            .padding(horizontal = 12.dp, vertical = 8.dp),
                                        contentAlignment = Alignment.Center
                                    ) {
                                        Text(
                                            text = "Để sau",
                                            color = GuitarTheme.inkSecondary,
                                            fontSize = 12.sp,
                                            fontWeight = FontWeight.Bold
                                        )
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
