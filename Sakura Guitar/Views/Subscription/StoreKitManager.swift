import Foundation
import Observation
import StoreKit
import UIKit

@MainActor
@Observable
final class StoreKitManager {
    static let shared = StoreKitManager()

    static let monthlyID = SakuraProCatalog.monthlyID
    static let yearlyID = SakuraProCatalog.yearlyID
    static let allProductIDs: [String] = SakuraProCatalog.allProductIDs

    static let manageSubscriptionsURL = URL(string: SakuraProCatalog.manageSubscriptionsURLString)!
    static let privacyPolicyURL = URL(string: SakuraProCatalog.privacyPolicyURLString)!

    private static let cachedPlanKey = "guitar.storekit.cachedPlan.v1"
    private static let cachedVerifiedAtKey = "guitar.storekit.cachedVerifiedAt.v1"
    private static let offlineGraceSeconds: TimeInterval = 7 * 24 * 3600

    private(set) var productsByID: [String: Product] = [:]
    private(set) var isLoadingProducts = false
    private(set) var isPurchasing = false
    private(set) var isRestoring = false
    private(set) var statusMessage: String?
    private(set) var isStatusError = false
    private(set) var entitlementRevision = 0

    @ObservationIgnored var onEntitlementChange: ((String?) -> Void)?
    @ObservationIgnored private var updatesTask: Task<Void, Never>?

    private init() {
        updatesTask = Task { [weak self] in
            for await verification in Transaction.updates {
                guard let self else { return }
                if case .verified(let tx) = verification {
                    await tx.finish()
                    if Self.allProductIDs.contains(tx.productID) {
                        let isValid = tx.revocationDate == nil && (tx.expirationDate.map { $0 > .now } ?? true)
                        let activePlan: String?
                        if isValid {
                            activePlan = (await self.currentActivePlanKey()) ?? Self.planKey(forProductID: tx.productID)
                        } else {
                            activePlan = await self.currentActivePlanKey()
                        }
                        self.updateOfflineCache(planKey: activePlan)
                        self.entitlementRevision &+= 1
                        self.onEntitlementChange?(activePlan)
                    }
                }
            }
        }
    }

    static func productID(forPlanKey key: String) -> String {
        SakuraProCatalog.productID(forPlanKey: key)
    }

    static func planKey(forProductID id: String) -> String {
        SakuraProCatalog.planKey(forProductID: id)
    }

    func loadProducts() async {
        guard !isLoadingProducts else { return }
        isLoadingProducts = true
        defer { isLoadingProducts = false }
        do {
            let loaded = try await Product.products(for: Self.allProductIDs)
            var dict: [String: Product] = [:]
            for product in loaded where Self.allProductIDs.contains(product.id) {
                dict[product.id] = product
            }
            productsByID = dict
        } catch {
            // Gracefully fall back to reference Vietnam pricing when offline or unsigned
        }
    }

    func displayPrice(forPlanKey key: String, fallback: String) -> String {
        let pid = Self.productID(forPlanKey: key)
        guard let product = productsByID[pid] else { return fallback }
        let suffix = key == "month" ? " / tháng" : " / năm"
        if product.displayPrice.contains("/") {
            return product.displayPrice
        }
        return product.displayPrice + suffix
    }

    func introTrialBadge(forPlanKey key: String) -> String? {
        let pid = Self.productID(forPlanKey: key)
        guard let intro = productsByID[pid]?.subscription?.introductoryOffer else { return nil }
        if intro.paymentMode == .freeTrial {
            return "Dùng thử miễn phí"
        }
        return nil
    }

    func computeYearlySavingsPercent() -> Int {
        if let monthly = productsByID[Self.monthlyID]?.price,
           let yearly = productsByID[Self.yearlyID]?.price {
            let m = NSDecimalNumber(decimal: monthly).doubleValue
            let y = NSDecimalNumber(decimal: yearly).doubleValue
            return SakuraProCatalog.computeYearlySavingsPercent(monthlyAmount: m, yearlyAmount: y)
        }
        return SakuraProCatalog.computeYearlySavingsPercent()
    }

    func currentActivePlanKey() async -> String? {
        for await result in Transaction.currentEntitlements {
            if case .verified(let tx) = result,
               Self.allProductIDs.contains(tx.productID),
               tx.revocationDate == nil,
               (tx.expirationDate.map { $0 > .now } ?? true) {
                let plan = Self.planKey(forProductID: tx.productID)
                updateOfflineCache(planKey: plan)
                return plan
            }
        }
        if productsByID.isEmpty, let cached = cachedOfflinePlanKey() {
            return cached
        }
        if !productsByID.isEmpty {
            updateOfflineCache(planKey: nil)
        }
        return nil
    }

    private func updateOfflineCache(planKey: String?) {
        let defaults = UserDefaults.standard
        if let planKey {
            defaults.set(planKey, forKey: Self.cachedPlanKey)
            defaults.set(Date().timeIntervalSince1970, forKey: Self.cachedVerifiedAtKey)
        } else {
            defaults.removeObject(forKey: Self.cachedPlanKey)
            defaults.removeObject(forKey: Self.cachedVerifiedAtKey)
        }
    }

    private func cachedOfflinePlanKey() -> String? {
        let defaults = UserDefaults.standard
        guard let plan = defaults.string(forKey: Self.cachedPlanKey), !plan.isEmpty else { return nil }
        let verifiedAt = defaults.double(forKey: Self.cachedVerifiedAtKey)
        guard verifiedAt > 0 else { return nil }
        let age = Date().timeIntervalSince1970 - verifiedAt
        guard age >= -300 && age <= Self.offlineGraceSeconds else { return nil }
        return plan
    }

    enum PurchaseOutcome {
        case purchased(planKey: String)
        case cancelled
        case pending
        case fallbackLocal(planKey: String)
    }

    func purchase(planKey: String) async -> PurchaseOutcome {
        guard !isPurchasing else { return .cancelled }
        statusMessage = nil
        isStatusError = false
        let normalizedKey = Self.planKey(forProductID: Self.productID(forPlanKey: planKey))
        let pid = Self.productID(forPlanKey: normalizedKey)
        if productsByID.isEmpty {
            await loadProducts()
        }
        guard let product = productsByID[pid] else {
            #if DEBUG
            // Offline / sideloaded unsigned debug build without StoreKit daemon product catalog
            return .fallbackLocal(planKey: normalizedKey)
            #else
            isStatusError = true
            statusMessage = "Không thể kết nối App Store. Vui lòng kiểm tra mạng và bấm Tải lại giá."
            return .cancelled
            #endif
        }

        isPurchasing = true
        defer { isPurchasing = false }

        do {
            let result = try await product.purchase()
            switch result {
            case .success(let verification):
                if case .verified(let tx) = verification {
                    await tx.finish()
                    updateOfflineCache(planKey: normalizedKey)
                    entitlementRevision &+= 1
                    onEntitlementChange?(normalizedKey)
                    return .purchased(planKey: normalizedKey)
                }
                isStatusError = true
                statusMessage = "Không xác minh được giao dịch StoreKit."
                return .cancelled
            case .userCancelled:
                return .cancelled
            case .pending:
                isStatusError = false
                statusMessage = "Giao dịch đang chờ phê duyệt từ App Store."
                return .pending
            @unknown default:
                return .cancelled
            }
        } catch {
            isStatusError = true
            statusMessage = "Không thể kết nối App Store. Vui lòng thử lại."
            return .cancelled
        }
    }

    func restorePurchases() async -> String? {
        guard !isRestoring else { return nil }
        isRestoring = true
        statusMessage = nil
        isStatusError = false
        defer { isRestoring = false }

        var syncFailed = false
        do {
            try await AppStore.sync()
        } catch {
            syncFailed = true
        }

        if let plan = await currentActivePlanKey() {
            isStatusError = false
            statusMessage = "Đã khôi phục gói Sakura Guitar Pro thành công!"
            entitlementRevision &+= 1
            onEntitlementChange?(plan)
            return plan
        }

        isStatusError = true
        if syncFailed && productsByID.isEmpty {
            statusMessage = "Chưa kết nối được App Store. Vui lòng kiểm tra mạng rồi thử lại."
        } else {
            statusMessage = "Chưa tìm thấy gói đăng ký Sakura Pro đang hoạt động trên Apple ID này."
        }
        return nil
    }

    func openManageSubscriptions() async {
        let activeScene = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive }
        if let activeScene {
            do {
                try await AppStore.showManageSubscriptions(in: activeScene)
                return
            } catch {
                // Fall back to direct App Store subscriptions URL below
            }
        }
        await UIApplication.shared.open(Self.manageSubscriptionsURL)
    }
}
