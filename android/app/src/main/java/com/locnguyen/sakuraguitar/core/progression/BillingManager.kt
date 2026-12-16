package com.locnguyen.sakuraguitar.core.progression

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
import com.locnguyen.sakuraguitar.BuildConfig
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlin.coroutines.resume

sealed interface PurchaseOutcome {
    data class Purchased(val planKey: String) : PurchaseOutcome
    data object Cancelled : PurchaseOutcome
    data object Pending : PurchaseOutcome
    data class FallbackLocal(val planKey: String) : PurchaseOutcome
    data class Failed(val message: String) : PurchaseOutcome
}

class BillingManager(context: Context) : PurchasesUpdatedListener {
    private val appContext = context.applicationContext
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)

    private val billingClient: BillingClient = BillingClient.newBuilder(appContext)
        .setListener(this)
        .enablePendingPurchases(
            PendingPurchasesParams.newBuilder()
                .enableOneTimeProducts()
                .build()
        )
        .build()

    private val productsById = mutableMapOf<String, ProductDetails>()
    private var pendingPurchaseContinuation: ((PurchaseOutcome) -> Unit)? = null
    private var pendingPlanKey: String = "year"

    private val _isPurchasing = MutableStateFlow(false)
    val isPurchasing: StateFlow<Boolean> = _isPurchasing.asStateFlow()

    private val _isRestoring = MutableStateFlow(false)
    val isRestoring: StateFlow<Boolean> = _isRestoring.asStateFlow()

    private val _statusMessage = MutableStateFlow<String?>(null)
    val statusMessage: StateFlow<String?> = _statusMessage.asStateFlow()

    private val _activePlanKey = MutableStateFlow<String?>(null)
    val activePlanKey: StateFlow<String?> = _activePlanKey.asStateFlow()

    var onEntitlementActivated: ((String) -> Unit)? = null
    var onEntitlementRevoked: (() -> Unit)? = null

    fun startConnection() {
        scope.launch {
            loadProducts()
            currentActivePlanKey()
        }
    }

    fun displayPrice(planKey: String, fallback: String = defaultFallbackPrice(planKey)): String {
        val pid = productIdForPlanKey(planKey)
        val details = productsById[pid] ?: return fallback
        return if (pid == LIFETIME_PRODUCT_ID) {
            details.oneTimePurchaseOfferDetails?.formattedPrice ?: fallback
        } else {
            details.subscriptionOfferDetails
                ?.firstOrNull()
                ?.pricingPhases
                ?.pricingPhaseList
                ?.lastOrNull()
                ?.formattedPrice
                ?: fallback
        }
    }

    suspend fun loadProducts() {
        if (!ensureConnected()) return

        val subsQuery = QueryProductDetailsParams.newBuilder()
            .setProductList(
                listOf(MONTHLY_PRODUCT_ID, YEARLY_PRODUCT_ID).map { pid ->
                    QueryProductDetailsParams.Product.newBuilder()
                        .setProductId(pid)
                        .setProductType(BillingClient.ProductType.SUBS)
                        .build()
                }
            )
            .build()

        val inAppQuery = QueryProductDetailsParams.newBuilder()
            .setProductList(
                listOf(
                    QueryProductDetailsParams.Product.newBuilder()
                        .setProductId(LIFETIME_PRODUCT_ID)
                        .setProductType(BillingClient.ProductType.INAPP)
                        .build()
                )
            )
            .build()

        runCatching {
            val subsResult = billingClient.queryProductDetails(subsQuery)
            subsResult.productDetailsList?.forEach { productsById[it.productId] = it }
            val inAppResult = billingClient.queryProductDetails(inAppQuery)
            inAppResult.productDetailsList?.forEach { productsById[it.productId] = it }
        }
    }

    suspend fun purchase(activity: Activity?, planKey: String): PurchaseOutcome {
        _statusMessage.value = null
        val pid = productIdForPlanKey(planKey)
        if (productsById.isEmpty()) {
            loadProducts()
        }
        val details = productsById[pid]
        if (activity == null || details == null || !billingClient.isReady) {
            return if (BuildConfig.DEBUG) {
                _activePlanKey.value = planKey
                onEntitlementActivated?.invoke(planKey)
                PurchaseOutcome.FallbackLocal(planKey)
            } else {
                val msg = "Không thể kết nối Google Play. Vui lòng kiểm tra mạng và thử lại."
                _statusMessage.value = msg
                PurchaseOutcome.Failed(msg)
            }
        }

        val productParamsBuilder = BillingFlowParams.ProductDetailsParams.newBuilder()
            .setProductDetails(details)
        if (pid != LIFETIME_PRODUCT_ID) {
            val offerToken = details.subscriptionOfferDetails?.firstOrNull()?.offerToken
            if (offerToken != null) {
                productParamsBuilder.setOfferToken(offerToken)
            }
        }

        val flowParams = BillingFlowParams.newBuilder()
            .setProductDetailsParamsList(listOf(productParamsBuilder.build()))
            .build()

        _isPurchasing.value = true
        pendingPlanKey = planKey
        return try {
            suspendCancellableCoroutine { cont ->
                pendingPurchaseContinuation = { outcome ->
                    if (cont.isActive) cont.resume(outcome)
                }
                val launchResult = billingClient.launchBillingFlow(activity, flowParams)
                if (launchResult.responseCode != BillingClient.BillingResponseCode.OK) {
                    pendingPurchaseContinuation = null
                    if (BuildConfig.DEBUG) {
                        _activePlanKey.value = planKey
                        onEntitlementActivated?.invoke(planKey)
                        if (cont.isActive) cont.resume(PurchaseOutcome.FallbackLocal(planKey))
                    } else {
                        val msg = "Không thể mở thanh toán Google Play (${launchResult.debugMessage.ifBlank { "Lỗi kết nối" }})."
                        _statusMessage.value = msg
                        if (cont.isActive) cont.resume(PurchaseOutcome.Failed(msg))
                    }
                }
            }
        } finally {
            _isPurchasing.value = false
        }
    }

    suspend fun restorePurchases(): String? {
        _isRestoring.value = true
        _statusMessage.value = null
        return try {
            val active = currentActivePlanKey()
            if (active != null) {
                _activePlanKey.value = active
                onEntitlementActivated?.invoke(active)
                _statusMessage.value = "Đã khôi phục gói Sakura Guitar Pro thành công!"
                active
            } else {
                _statusMessage.value = "Chưa tìm thấy giao dịch Sakura Pro nào trên tài khoản Google Play này."
                null
            }
        } finally {
            _isRestoring.value = false
        }
    }

    suspend fun currentActivePlanKey(): String? {
        if (!ensureConnected()) return _activePlanKey.value
        val subsPurchases = runCatching {
            billingClient.queryPurchasesAsync(
                QueryPurchasesParams.newBuilder().setProductType(BillingClient.ProductType.SUBS).build()
            ).purchasesList
        }.getOrDefault(emptyList())

        val inAppPurchases = runCatching {
            billingClient.queryPurchasesAsync(
                QueryPurchasesParams.newBuilder().setProductType(BillingClient.ProductType.INAPP).build()
            ).purchasesList
        }.getOrDefault(emptyList())

        for (purchase in (inAppPurchases + subsPurchases)) {
            if (purchase.purchaseState == Purchase.PurchaseState.PURCHASED) {
                acknowledgeIfNeeded(purchase)
                val matchedProduct = purchase.products.firstOrNull { it in ALL_PRODUCT_IDS }
                if (matchedProduct != null) {
                    val key = planKeyForProductId(matchedProduct)
                    _activePlanKey.value = key
                    onEntitlementActivated?.invoke(key)
                    return key
                }
            }
        }
        if (!BuildConfig.DEBUG) {
            _activePlanKey.value = null
            onEntitlementRevoked?.invoke()
            return null
        }
        return _activePlanKey.value
    }

    override fun onPurchasesUpdated(billingResult: BillingResult, purchases: MutableList<Purchase>?) {
        val callback = pendingPurchaseContinuation
        pendingPurchaseContinuation = null

        when (billingResult.responseCode) {
            BillingClient.BillingResponseCode.OK -> {
                val purchased = purchases?.firstOrNull()
                if (purchased != null && purchased.purchaseState == Purchase.PurchaseState.PURCHASED) {
                    scope.launch { acknowledgeIfNeeded(purchased) }
                    val key = purchased.products.firstOrNull()?.let { planKeyForProductId(it) } ?: pendingPlanKey
                    _activePlanKey.value = key
                    onEntitlementActivated?.invoke(key)
                    callback?.invoke(PurchaseOutcome.Purchased(key))
                } else if (purchased != null && purchased.purchaseState == Purchase.PurchaseState.PENDING) {
                    _statusMessage.value = "Giao dịch đang chờ phê duyệt trên Google Play."
                    callback?.invoke(PurchaseOutcome.Pending)
                } else {
                    callback?.invoke(PurchaseOutcome.Cancelled)
                }
            }

            BillingClient.BillingResponseCode.USER_CANCELED -> {
                callback?.invoke(PurchaseOutcome.Cancelled)
            }

            else -> {
                if (BuildConfig.DEBUG) {
                    _statusMessage.value = "Không thể kết nối Google Play. Đã kích hoạt chế độ thử nghiệm cục bộ (Debug)."
                    _activePlanKey.value = pendingPlanKey
                    onEntitlementActivated?.invoke(pendingPlanKey)
                    callback?.invoke(PurchaseOutcome.FallbackLocal(pendingPlanKey))
                } else {
                    val msg = "Giao dịch chưa hoàn tất. Vui lòng kiểm tra kết nối Google Play và thử lại."
                    _statusMessage.value = msg
                    callback?.invoke(PurchaseOutcome.Failed(msg))
                }
            }
        }
    }

    private suspend fun ensureConnected(): Boolean {
        if (billingClient.isReady) return true
        return suspendCancellableCoroutine { cont ->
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
    }

    private suspend fun acknowledgeIfNeeded(purchase: Purchase) {
        if (!purchase.isAcknowledged) {
            val params = AcknowledgePurchaseParams.newBuilder()
                .setPurchaseToken(purchase.purchaseToken)
                .build()
            runCatching { billingClient.acknowledgePurchase(params) }
        }
    }

    fun release() {
        runCatching { billingClient.endConnection() }
        scope.cancel()
    }

    companion object {
        const val MONTHLY_PRODUCT_ID = "vn.sakuraguitar.pro.monthly"
        const val YEARLY_PRODUCT_ID = "vn.sakuraguitar.pro.yearly"
        const val LIFETIME_PRODUCT_ID = "vn.sakuraguitar.pro.lifetime"

        val ALL_PRODUCT_IDS: List<String> = listOf(
            MONTHLY_PRODUCT_ID,
            YEARLY_PRODUCT_ID,
            LIFETIME_PRODUCT_ID
        )

        fun productIdForPlanKey(key: String): String {
            return when (key.lowercase()) {
                "month", "monthly" -> MONTHLY_PRODUCT_ID
                "lifetime" -> LIFETIME_PRODUCT_ID
                else -> YEARLY_PRODUCT_ID
            }
        }

        fun planKeyForProductId(id: String): String {
            return when (id) {
                MONTHLY_PRODUCT_ID -> "month"
                LIFETIME_PRODUCT_ID -> "lifetime"
                else -> "year"
            }
        }

        fun defaultFallbackPrice(planKey: String): String {
            return when (planKey.lowercase()) {
                "month", "monthly" -> "79.000đ"
                "lifetime" -> "999.000đ"
                else -> "499.000đ"
            }
        }
    }
}
