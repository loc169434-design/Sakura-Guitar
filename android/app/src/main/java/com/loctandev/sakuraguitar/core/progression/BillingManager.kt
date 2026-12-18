package com.loctandev.sakuraguitar.core.progression

import android.app.Activity
import android.content.Context
import com.android.billingclient.api.AcknowledgePurchaseParams
import com.android.billingclient.api.BillingClient
import com.android.billingclient.api.BillingClientStateListener
import com.android.billingclient.api.BillingFlowParams
import com.android.billingclient.api.BillingResult
import com.android.billingclient.api.PendingPurchasesParams
import com.android.billingclient.api.ProductDetails
import com.android.billingclient.api.Purchase
import com.android.billingclient.api.PurchasesUpdatedListener
import com.android.billingclient.api.QueryProductDetailsParams
import com.android.billingclient.api.QueryPurchasesParams
import com.android.billingclient.api.acknowledgePurchase
import com.android.billingclient.api.queryProductDetails
import com.android.billingclient.api.queryPurchasesAsync
import com.loctandev.sakuraguitar.BuildConfig
import com.loctandev.sakuraguitar.ui.localized
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull
import kotlin.coroutines.resume
import kotlin.math.roundToInt

sealed interface PurchaseOutcome {
    data class Purchased(val planKey: String) : PurchaseOutcome
    data object Cancelled : PurchaseOutcome
    data object Pending : PurchaseOutcome
    data class FallbackLocal(val planKey: String) : PurchaseOutcome
    data class Failed(val message: String) : PurchaseOutcome
}

sealed interface RestoreOutcome {
    data class Found(val planKey: String) : RestoreOutcome
    data object NoneFound : RestoreOutcome
    data object OfflineUnavailable : RestoreOutcome
}

data class ProPlanOffer(
    val planKey: String,
    val productId: String,
    val basePlanId: String,
    val offerToken: String,
    val formattedPrice: String,
    val billingPeriod: String,
    val priceAmountMicros: Long,
    val priceCurrencyCode: String,
    val isYearly: Boolean,
    val hasFreeTrial: Boolean,
    val freeTrialPeriodIso: String? = null,
    val introFormattedPrice: String? = null,
    val introBillingPeriodIso: String? = null,
    val introBillingCycles: Int = 1,
    val productDetails: ProductDetails? = null
) {
    fun localizedPeriodUnit(): String {
        return if (isYearly) localized("năm", "yr") else localized("tháng", "mo")
    }

    fun localizedTrialBadge(): String? {
        if (!hasFreeTrial) return null
        val duration = BillingManager.formatIsoPeriodLocalized(freeTrialPeriodIso)
        return if (duration.isNotBlank()) {
            localized("Dùng thử miễn phí $duration", "$duration free trial")
        } else {
            localized("Dùng thử miễn phí", "Free trial")
        }
    }

    fun localizedPhasesSummary(): String {
        val unit = localizedPeriodUnit()
        val trialText = BillingManager.formatIsoPeriodLocalized(freeTrialPeriodIso)
        val introDuration = BillingManager.formatIsoPeriodLocalized(introBillingPeriodIso, introBillingCycles)
        return when {
            hasFreeTrial && introFormattedPrice != null -> {
                localized(
                    "Miễn phí $trialText, ưu đãi $introFormattedPrice ($introDuration), sau đó $formattedPrice/$unit · Huỷ bất cứ lúc nào",
                    "Free for $trialText, then $introFormattedPrice ($introDuration), then $formattedPrice/$unit · Cancel anytime"
                )
            }
            hasFreeTrial -> {
                val periodDesc = trialText.ifBlank { localized("kỳ đầu", "trial period") }
                localized(
                    "Miễn phí $periodDesc, sau đó tự động gia hạn $formattedPrice/$unit · Huỷ bất cứ lúc nào",
                    "Free for $periodDesc, then auto-renews at $formattedPrice/$unit · Cancel anytime"
                )
            }
            introFormattedPrice != null -> {
                val introDesc = introDuration.ifBlank { localized("kỳ đầu", "intro period") }
                localized(
                    "Ưu đãi $introFormattedPrice ($introDesc), sau đó $formattedPrice/$unit · Huỷ bất cứ lúc nào",
                    "Intro $introFormattedPrice ($introDesc), then $formattedPrice/$unit · Cancel anytime"
                )
            }
            isYearly -> {
                localized(
                    "Thanh toán $formattedPrice/$unit qua Google Play · Tự động gia hạn, huỷ bất cứ lúc nào",
                    "$formattedPrice/$unit billed annually · Auto-renews, cancel anytime"
                )
            }
            else -> {
                localized(
                    "Thanh toán $formattedPrice/$unit qua Google Play · Tự động gia hạn, huỷ bất cứ lúc nào",
                    "$formattedPrice/$unit billed monthly · Auto-renews, cancel anytime"
                )
            }
        }
    }
}

class BillingManager(
    context: Context,
    private val nowMillisProvider: () -> Long = { System.currentTimeMillis() }
) : PurchasesUpdatedListener {

    private sealed interface EntitlementQueryResult {
        data class Active(val planKey: String) : EntitlementQueryResult
        data object NoneActive : EntitlementQueryResult
        data object Unreachable : EntitlementQueryResult
    }

    private val appContext = context.applicationContext
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    private val cachePrefs = appContext.getSharedPreferences(CACHE_PREFS_NAME, Context.MODE_PRIVATE)

    private val connectionMutex = Mutex()
    private val purchaseMutex = Mutex()

    @Volatile
    private var isReleased = false
    private var isLocalDebugOverride = false

    private val billingClient: BillingClient = BillingClient.newBuilder(appContext)
        .setListener(this)
        .enableAutoServiceReconnection()
        .enablePendingPurchases(
            PendingPurchasesParams.newBuilder()
                .enableOneTimeProducts()
                .enablePrepaidPlans()
                .build()
        )
        .build()

    private val productsById = LinkedHashMap<String, ProductDetails>()
    private var pendingPurchaseContinuation: ((PurchaseOutcome) -> Unit)? = null
    private var pendingPlanKey: String = PLAN_KEY_YEAR

    private val _isPurchasing = MutableStateFlow(false)
    val isPurchasing: StateFlow<Boolean> = _isPurchasing.asStateFlow()

    private val _isRestoring = MutableStateFlow(false)
    val isRestoring: StateFlow<Boolean> = _isRestoring.asStateFlow()

    private val _isLoadingProducts = MutableStateFlow(false)
    val isLoadingProducts: StateFlow<Boolean> = _isLoadingProducts.asStateFlow()

    private val _statusMessage = MutableStateFlow<String?>(null)
    val statusMessage: StateFlow<String?> = _statusMessage.asStateFlow()

    private val _offersByPlanKey = MutableStateFlow<Map<String, ProPlanOffer>>(emptyMap())
    val offersByPlanKey: StateFlow<Map<String, ProPlanOffer>> = _offersByPlanKey.asStateFlow()

    private val _hasLiveStorePrices = MutableStateFlow(false)
    val hasLiveStorePrices: StateFlow<Boolean> = _hasLiveStorePrices.asStateFlow()

    private val _activePlanKey = MutableStateFlow<String?>(cachedActivePlanKey())
    val activePlanKey: StateFlow<String?> = _activePlanKey.asStateFlow()

    var onEntitlementActivated: ((String) -> Unit)? = null
    var onEntitlementRevoked: (() -> Unit)? = null

    fun cachedActivePlanKey(): String? {
        val rawPlan = cachePrefs.getString(KEY_CACHED_PLAN, null)?.takeIf { it.isNotBlank() } ?: return null
        val verifiedAt = cachePrefs.getLong(KEY_LAST_VERIFIED_MS, -1L)
        if (verifiedAt <= 0L) return null
        return if (isOfflineGraceValid(verifiedAt, nowMillisProvider())) {
            normalizePlanKey(rawPlan)
        } else {
            null
        }
    }

    fun isCachedGraceExpired(): Boolean {
        val rawPlan = cachePrefs.getString(KEY_CACHED_PLAN, null)?.takeIf { it.isNotBlank() } ?: return false
        val verifiedAt = cachePrefs.getLong(KEY_LAST_VERIFIED_MS, -1L)
        return rawPlan.isNotBlank() && verifiedAt > 0L && !isOfflineGraceValid(verifiedAt, nowMillisProvider())
    }

    fun clearDebugOverride() {
        isLocalDebugOverride = false
        clearCachedEntitlement()
        _activePlanKey.value = null
    }

    fun startConnection() {
        if (isReleased) return
        scope.launch {
            loadProducts()
            currentActivePlanKey()
        }
    }

    fun offerForPlanKey(planKey: String): ProPlanOffer? {
        return _offersByPlanKey.value[normalizePlanKey(planKey)]
    }

    fun displayPrice(planKey: String): String {
        val normalized = normalizePlanKey(planKey)
        val liveOffer = _offersByPlanKey.value[normalized]
        if (liveOffer != null) return liveOffer.formattedPrice
        return if (normalized == PLAN_KEY_MONTH) {
            localized("29.000₫ / tháng", "29,000₫ / mo")
        } else {
            localized("290.000₫ / năm", "290,000₫ / yr")
        }
    }

    fun computeYearlySavingsPercent(): Int? {
        val offers = _offersByPlanKey.value
        val monthly = offers[PLAN_KEY_MONTH]
        val yearly = offers[PLAN_KEY_YEAR]
        if (monthly != null && yearly != null) {
            return computeYearlySavingsPercent(
                monthlyMicros = monthly.priceAmountMicros,
                yearlyMicros = yearly.priceAmountMicros,
                monthlyCurrency = monthly.priceCurrencyCode,
                yearlyCurrency = yearly.priceCurrencyCode
            )
        }
        return computeYearlySavingsPercent(
            monthlyMicros = REFERENCE_MONTHLY_MICROS,
            yearlyMicros = REFERENCE_YEARLY_MICROS,
            monthlyCurrency = "VND",
            yearlyCurrency = "VND"
        ) ?: DEFAULT_SAVINGS_PERCENT
    }

    suspend fun loadProducts() {
        if (isReleased) return
        _isLoadingProducts.value = true
        try {
            if (!ensureConnected()) return

            val subsQuery = QueryProductDetailsParams.newBuilder()
                .setProductList(
                    ALL_PRODUCT_IDS.map { pid ->
                        QueryProductDetailsParams.Product.newBuilder()
                            .setProductId(pid)
                            .setProductType(BillingClient.ProductType.SUBS)
                            .build()
                    }
                )
                .build()

            val subsResult = withContext(Dispatchers.IO) {
                runCatching { billingClient.queryProductDetails(subsQuery) }.getOrNull()
            } ?: return

            if (subsResult.billingResult.responseCode == BillingClient.BillingResponseCode.OK) {
                val detailsList = subsResult.productDetailsList.orEmpty()
                val parsedOffers = LinkedHashMap<String, ProPlanOffer>()
                for (details in detailsList) {
                    productsById[details.productId] = details
                    extractOfferForProduct(details)?.let { offer ->
                        parsedOffers[offer.planKey] = offer
                    }
                }
                if (parsedOffers.isNotEmpty()) {
                    _offersByPlanKey.value = parsedOffers.toMap()
                    _hasLiveStorePrices.value = true
                }
            }
        } finally {
            _isLoadingProducts.value = false
        }
    }

    suspend fun purchase(activity: Activity?, planKey: String): PurchaseOutcome {
        if (isReleased) {
            return PurchaseOutcome.Failed(
                localized("Dịch vụ thanh toán chưa sẵn sàng.", "Billing service is unavailable.")
            )
        }
        if (!purchaseMutex.tryLock()) {
            return PurchaseOutcome.Pending
        }

        _isPurchasing.value = true
        _statusMessage.value = null
        val normalizedPlan = normalizePlanKey(planKey)
        pendingPlanKey = normalizedPlan

        return try {
            val pid = productIdForPlanKey(normalizedPlan)
            if (pid !in productsById || normalizedPlan !in _offersByPlanKey.value) {
                loadProducts()
            }
            val details = productsById[pid]
            val offer = _offersByPlanKey.value[normalizedPlan]

            if (activity == null || details == null || offer == null || !billingClient.isReady) {
                return if (BuildConfig.DEBUG) {
                    isLocalDebugOverride = true
                    _activePlanKey.value = normalizedPlan
                    onEntitlementActivated?.invoke(normalizedPlan)
                    PurchaseOutcome.FallbackLocal(normalizedPlan)
                } else {
                    val msg = localized(
                        "Không thể kết nối Google Play. Vui lòng kiểm tra mạng và thử lại.",
                        "Could not reach Google Play. Check your internet connection and try again."
                    )
                    _statusMessage.value = msg
                    PurchaseOutcome.Failed(msg)
                }
            }

            val productParams = BillingFlowParams.ProductDetailsParams.newBuilder()
                .setProductDetails(details)
                .setOfferToken(offer.offerToken)
                .build()

            val flowParams = BillingFlowParams.newBuilder()
                .setProductDetailsParamsList(listOf(productParams))
                .build()

            val launchOutcome = suspendCancellableCoroutine<PurchaseOutcome> { cont ->
                pendingPurchaseContinuation = { outcome ->
                    if (cont.isActive) cont.resume(outcome)
                }
                cont.invokeOnCancellation {
                    pendingPurchaseContinuation = null
                }

                val launchResult = billingClient.launchBillingFlow(activity, flowParams)
                when (launchResult.responseCode) {
                    BillingClient.BillingResponseCode.OK -> Unit
                    BillingClient.BillingResponseCode.ITEM_ALREADY_OWNED -> {
                        pendingPurchaseContinuation = null
                        if (cont.isActive) {
                            cont.resume(PurchaseOutcome.Purchased(normalizedPlan))
                        }
                    }
                    BillingClient.BillingResponseCode.USER_CANCELED -> {
                        pendingPurchaseContinuation = null
                        if (cont.isActive) cont.resume(PurchaseOutcome.Cancelled)
                    }
                    else -> {
                        pendingPurchaseContinuation = null
                        val msg = localized(
                            "Không thể mở thanh toán Google Play (mã ${launchResult.responseCode}).",
                            "Could not open Google Play checkout (code ${launchResult.responseCode})."
                        )
                        _statusMessage.value = msg
                        if (cont.isActive) cont.resume(PurchaseOutcome.Failed(msg))
                    }
                }
            }

            if (launchOutcome is PurchaseOutcome.Purchased) {
                // Re-verify & acknowledge if launchBillingFlow returned ITEM_ALREADY_OWNED
                val verified = currentActivePlanKey() ?: launchOutcome.planKey
                saveCachedEntitlement(verified)
                _activePlanKey.value = verified
                onEntitlementActivated?.invoke(verified)
                PurchaseOutcome.Purchased(verified)
            } else {
                launchOutcome
            }
        } finally {
            pendingPurchaseContinuation = null
            _isPurchasing.value = false
            purchaseMutex.unlock()
        }
    }

    suspend fun restorePurchases(): RestoreOutcome {
        if (isReleased) return RestoreOutcome.OfflineUnavailable
        _isRestoring.value = true
        _statusMessage.value = null
        return try {
            when (val result = querySubscriptionEntitlement()) {
                is EntitlementQueryResult.Active -> {
                    _statusMessage.value = localized(
                        "Đã khôi phục gói Sakura Guitar Pro thành công!",
                        "Your Sakura Guitar Pro subscription has been restored."
                    )
                    RestoreOutcome.Found(result.planKey)
                }
                EntitlementQueryResult.NoneActive -> {
                    _statusMessage.value = localized(
                        "Chưa tìm thấy gói Sakura Guitar Pro đang hoạt động trên tài khoản Google Play này.",
                        "No active Sakura Guitar Pro subscription was found for this Google Play account."
                    )
                    RestoreOutcome.NoneFound
                }
                EntitlementQueryResult.Unreachable -> {
                    _statusMessage.value = localized(
                        "Không thể kết nối Google Play. Vui lòng kiểm tra mạng và thử lại.",
                        "Could not reach Google Play. Check your internet connection and try again."
                    )
                    RestoreOutcome.OfflineUnavailable
                }
            }
        } finally {
            _isRestoring.value = false
        }
    }

    suspend fun currentActivePlanKey(): String? {
        if (isReleased) return _activePlanKey.value
        return when (val result = querySubscriptionEntitlement()) {
            is EntitlementQueryResult.Active -> result.planKey
            EntitlementQueryResult.NoneActive -> _activePlanKey.value
            EntitlementQueryResult.Unreachable -> _activePlanKey.value
        }
    }

    private suspend fun querySubscriptionEntitlement(): EntitlementQueryResult {
        if (!ensureConnected()) {
            preserveOrExpireCachedEntitlementOnOffline()
            return EntitlementQueryResult.Unreachable
        }

        val queryResult = withContext(Dispatchers.IO) {
            runCatching {
                billingClient.queryPurchasesAsync(
                    QueryPurchasesParams.newBuilder()
                        .setProductType(BillingClient.ProductType.SUBS)
                        .build()
                )
            }.getOrNull()
        }

        if (queryResult == null || queryResult.billingResult.responseCode != BillingClient.BillingResponseCode.OK) {
            preserveOrExpireCachedEntitlementOnOffline()
            return EntitlementQueryResult.Unreachable
        }

        val activePurchases = queryResult.purchasesList.filter { purchase ->
            purchase.purchaseState == Purchase.PurchaseState.PURCHASED &&
                purchase.products.any { it in ALL_PRODUCT_IDS }
        }

        if (activePurchases.isNotEmpty()) {
            // Acknowledge ALL purchased subscriptions with retry
            for (purchase in activePurchases) {
                acknowledgeIfNeeded(purchase)
            }
            val matchedProducts = activePurchases.flatMap { it.products }.filter { it in ALL_PRODUCT_IDS }
            val preferredProduct = if (YEARLY_PRODUCT_ID in matchedProducts) {
                YEARLY_PRODUCT_ID
            } else {
                matchedProducts.first()
            }
            val resolvedKey = planKeyForProductId(preferredProduct)
            isLocalDebugOverride = false
            saveCachedEntitlement(resolvedKey)
            _activePlanKey.value = resolvedKey
            onEntitlementActivated?.invoke(resolvedKey)
            return EntitlementQueryResult.Active(resolvedKey)
        }

        // BillingResponseCode.OK with zero active PURCHASED subscriptions -> revoke Pro
        clearCachedEntitlement()
        if (!BuildConfig.DEBUG || !isLocalDebugOverride) {
            _activePlanKey.value = null
            onEntitlementRevoked?.invoke()
        }
        return EntitlementQueryResult.NoneActive
    }

    private fun preserveOrExpireCachedEntitlementOnOffline() {
        val validCached = cachedActivePlanKey()
        if (validCached != null) {
            _activePlanKey.value = validCached
            onEntitlementActivated?.invoke(validCached)
        } else if (isCachedGraceExpired() && (!BuildConfig.DEBUG || !isLocalDebugOverride)) {
            clearCachedEntitlement()
            _activePlanKey.value = null
            onEntitlementRevoked?.invoke()
        }
    }

    override fun onPurchasesUpdated(billingResult: BillingResult, purchases: MutableList<Purchase>?) {
        val callback = pendingPurchaseContinuation
        pendingPurchaseContinuation = null

        when (billingResult.responseCode) {
            BillingClient.BillingResponseCode.OK -> {
                val matching = purchases.orEmpty().filter { entry ->
                    entry.products.any { it in ALL_PRODUCT_IDS }
                }
                val purchasedList = matching.filter { it.purchaseState == Purchase.PurchaseState.PURCHASED }
                val pendingList = matching.filter { it.purchaseState == Purchase.PurchaseState.PENDING }

                if (purchasedList.isNotEmpty()) {
                    scope.launch {
                        for (item in purchasedList) {
                            acknowledgeIfNeeded(item)
                        }
                    }
                    val matchedIds = purchasedList.flatMap { it.products }.filter { it in ALL_PRODUCT_IDS }
                    val chosenProductId = if (YEARLY_PRODUCT_ID in matchedIds) {
                        YEARLY_PRODUCT_ID
                    } else {
                        matchedIds.first()
                    }
                    val key = planKeyForProductId(chosenProductId)
                    isLocalDebugOverride = false
                    saveCachedEntitlement(key)
                    _activePlanKey.value = key
                    onEntitlementActivated?.invoke(key)
                    callback?.invoke(PurchaseOutcome.Purchased(key))
                } else if (pendingList.isNotEmpty()) {
                    _statusMessage.value = localized(
                        "Giao dịch đang chờ Google Play xác nhận. Gói Sakura Pro sẽ tự mở ngay khi hoàn tất.",
                        "Your payment is pending confirmation on Google Play. Sakura Pro unlocks automatically once completed."
                    )
                    callback?.invoke(PurchaseOutcome.Pending)
                } else {
                    callback?.invoke(PurchaseOutcome.Cancelled)
                }
            }

            BillingClient.BillingResponseCode.USER_CANCELED -> {
                callback?.invoke(PurchaseOutcome.Cancelled)
            }

            BillingClient.BillingResponseCode.ITEM_ALREADY_OWNED -> {
                scope.launch {
                    val active = currentActivePlanKey() ?: pendingPlanKey
                    callback?.invoke(PurchaseOutcome.Purchased(active))
                }
            }

            else -> {
                val msg = localized(
                    "Giao dịch chưa hoàn tất (mã ${billingResult.responseCode}). Vui lòng kiểm tra kết nối Google Play và thử lại.",
                    "Payment did not complete (code ${billingResult.responseCode}). Check your Google Play connection and try again."
                )
                _statusMessage.value = msg
                callback?.invoke(PurchaseOutcome.Failed(msg))
            }
        }
    }

    private suspend fun ensureConnected(): Boolean {
        if (isReleased) return false
        if (billingClient.isReady) return true
        return connectionMutex.withLock {
            if (isReleased) return false
            if (billingClient.isReady) return true
            withTimeoutOrNull(BILLING_CONNECT_TIMEOUT_MS) {
                suspendCancellableCoroutine { cont ->
                    runCatching {
                        billingClient.startConnection(object : BillingClientStateListener {
                            override fun onBillingSetupFinished(result: BillingResult) {
                                if (cont.isActive) {
                                    cont.resume(result.responseCode == BillingClient.BillingResponseCode.OK)
                                }
                            }

                            override fun onBillingServiceDisconnected() {
                                if (cont.isActive) {
                                    cont.resume(false)
                                }
                            }
                        })
                    }.onFailure {
                        if (cont.isActive) cont.resume(false)
                    }
                }
            } ?: false
        }
    }

    private suspend fun acknowledgeIfNeeded(purchase: Purchase): Boolean {
        if (purchase.isAcknowledged) return true
        val params = AcknowledgePurchaseParams.newBuilder()
            .setPurchaseToken(purchase.purchaseToken)
            .build()
        repeat(ACKNOWLEDGE_MAX_ATTEMPTS) { attempt ->
            val ackResult = withContext(Dispatchers.IO) {
                runCatching { billingClient.acknowledgePurchase(params) }.getOrNull()
            }
            if (ackResult?.responseCode == BillingClient.BillingResponseCode.OK) {
                return true
            }
            if (attempt < ACKNOWLEDGE_MAX_ATTEMPTS - 1) {
                delay(ACKNOWLEDGE_RETRY_DELAY_MS * (attempt + 1))
            }
        }
        return false
    }

    private fun saveCachedEntitlement(planKey: String) {
        val normalized = normalizePlanKey(planKey)
        cachePrefs.edit()
            .putString(KEY_CACHED_PLAN, normalized)
            .putLong(KEY_LAST_VERIFIED_MS, nowMillisProvider())
            .apply()
    }

    private fun clearCachedEntitlement() {
        cachePrefs.edit()
            .remove(KEY_CACHED_PLAN)
            .remove(KEY_LAST_VERIFIED_MS)
            .apply()
    }

    fun release() {
        isReleased = true
        pendingPurchaseContinuation = null
        runCatching { billingClient.endConnection() }
        scope.cancel()
    }

    companion object {
        const val PLAN_KEY_MONTH = "month"
        const val PLAN_KEY_YEAR = "year"

        const val MONTHLY_PRODUCT_ID = "sakura_guitar_pro_monthly"
        const val YEARLY_PRODUCT_ID = "sakura_guitar_pro_yearly"

        const val MONTHLY_BASE_PLAN_ID = "monthly"
        const val YEARLY_BASE_PLAN_ID = "yearly"

        const val MANAGE_SUBSCRIPTIONS_URL = "https://play.google.com/store/account/subscriptions"
        const val PRIVACY_POLICY_URL = "https://loc169434-design.github.io/piano-for-free-privacy/"

        const val CACHE_PREFS_NAME = "sakura_pro_billing_cache"
        private const val KEY_CACHED_PLAN = "active_plan_key"
        private const val KEY_LAST_VERIFIED_MS = "last_verified_epoch_ms"

        const val OFFLINE_GRACE_MS = 7L * 24L * 60L * 60L * 1000L
        private const val CLOCK_DRIFT_TOLERANCE_MS = 5L * 60L * 1000L
        private const val BILLING_CONNECT_TIMEOUT_MS = 10_000L
        private const val ACKNOWLEDGE_MAX_ATTEMPTS = 3
        private const val ACKNOWLEDGE_RETRY_DELAY_MS = 350L

        const val REFERENCE_MONTHLY_MICROS = 29_000_000_000L
        const val REFERENCE_YEARLY_MICROS = 290_000_000_000L
        const val DEFAULT_SAVINGS_PERCENT = 17

        val ALL_PRODUCT_IDS: List<String> = listOf(
            MONTHLY_PRODUCT_ID,
            YEARLY_PRODUCT_ID
        )

        fun normalizePlanKey(key: String): String {
            return when (key.trim().lowercase()) {
                "month", "monthly", MONTHLY_PRODUCT_ID -> PLAN_KEY_MONTH
                else -> PLAN_KEY_YEAR
            }
        }

        fun productIdForPlanKey(key: String): String {
            return when (normalizePlanKey(key)) {
                PLAN_KEY_MONTH -> MONTHLY_PRODUCT_ID
                else -> YEARLY_PRODUCT_ID
            }
        }

        fun planKeyForProductId(id: String): String {
            return when (id) {
                MONTHLY_PRODUCT_ID -> PLAN_KEY_MONTH
                else -> PLAN_KEY_YEAR
            }
        }

        fun isOfflineGraceValid(lastVerifiedEpochMs: Long, nowEpochMs: Long): Boolean {
            if (lastVerifiedEpochMs <= 0L) return false
            val elapsed = nowEpochMs - lastVerifiedEpochMs
            return elapsed in -CLOCK_DRIFT_TOLERANCE_MS..OFFLINE_GRACE_MS
        }

        fun computeYearlySavingsPercent(
            monthlyMicros: Long,
            yearlyMicros: Long,
            monthlyCurrency: String = "",
            yearlyCurrency: String = ""
        ): Int? {
            if (monthlyMicros <= 0L || yearlyMicros <= 0L) return null
            if (
                monthlyCurrency.isNotEmpty() &&
                yearlyCurrency.isNotEmpty() &&
                !monthlyCurrency.equals(yearlyCurrency, ignoreCase = true)
            ) {
                return null
            }
            val annualMonthlyCost = monthlyMicros.toDouble() * 12.0
            if (annualMonthlyCost <= 0.0 || yearlyMicros.toDouble() >= annualMonthlyCost) return null
            val pct = (((annualMonthlyCost - yearlyMicros.toDouble()) / annualMonthlyCost) * 100.0).roundToInt()
            return pct.takeIf { it in 1..99 }
        }

        fun formatIsoPeriodLocalized(isoPeriod: String?, cycleCount: Int = 1): String {
            val raw = isoPeriod?.trim()?.uppercase()?.takeIf { it.startsWith("P") && it.length >= 3 } ?: return ""
            val body = raw.removePrefix("P")
            val unit = body.last()
            val count = (body.dropLast(1).toIntOrNull() ?: return "") * cycleCount.coerceAtLeast(1)
            return when (unit) {
                'D' -> localized("$count ngày", if (count == 1) "1 day" else "$count days")
                'W' -> localized("$count tuần", if (count == 1) "1 week" else "$count weeks")
                'M' -> localized("$count tháng", if (count == 1) "1 month" else "$count months")
                'Y' -> localized("$count năm", if (count == 1) "1 year" else "$count years")
                else -> ""
            }
        }

        internal fun extractOfferForProduct(details: ProductDetails): ProPlanOffer? {
            val subOffers = details.subscriptionOfferDetails.orEmpty()
            if (subOffers.isEmpty()) return null
            val planKey = planKeyForProductId(details.productId)
            val expectedBasePlan = if (planKey == PLAN_KEY_YEAR) YEARLY_BASE_PLAN_ID else MONTHLY_BASE_PLAN_ID
            val basePlanCandidates = subOffers.filter {
                it.basePlanId.equals(expectedBasePlan, ignoreCase = true)
            }.ifEmpty { subOffers }

            val chosen = basePlanCandidates.firstOrNull { offer ->
                offer.pricingPhases.pricingPhaseList.any { it.priceAmountMicros == 0L }
            } ?: basePlanCandidates.firstOrNull { offer ->
                offer.pricingPhases.pricingPhaseList.size > 1
            } ?: basePlanCandidates.first()

            val phases = chosen.pricingPhases.pricingPhaseList
            val recurringPhase = phases.lastOrNull { it.priceAmountMicros > 0L }
                ?: phases.lastOrNull()
                ?: return null
            val freeTrialPhase = phases.firstOrNull { it.priceAmountMicros == 0L }
            val introPhase = phases.firstOrNull { phase ->
                phase !== recurringPhase && phase.priceAmountMicros > 0L
            }
            val isYearly = details.productId == YEARLY_PRODUCT_ID ||
                recurringPhase.billingPeriod.contains("Y", ignoreCase = true)

            return ProPlanOffer(
                planKey = planKey,
                productId = details.productId,
                basePlanId = chosen.basePlanId,
                offerToken = chosen.offerToken,
                formattedPrice = recurringPhase.formattedPrice,
                billingPeriod = recurringPhase.billingPeriod,
                priceAmountMicros = recurringPhase.priceAmountMicros,
                priceCurrencyCode = recurringPhase.priceCurrencyCode,
                isYearly = isYearly,
                hasFreeTrial = freeTrialPhase != null,
                freeTrialPeriodIso = freeTrialPhase?.billingPeriod,
                introFormattedPrice = introPhase?.formattedPrice,
                introBillingPeriodIso = introPhase?.billingPeriod,
                introBillingCycles = introPhase?.billingCycleCount?.coerceAtLeast(1) ?: 1,
                productDetails = details
            )
        }
    }
}
