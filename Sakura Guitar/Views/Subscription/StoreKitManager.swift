import Foundation
import Observation
import StoreKit

@MainActor
@Observable
final class StoreKitManager {
    static let shared = StoreKitManager()

    static let monthlyID = "vn.sakuraguitar.pro.monthly"
    static let yearlyID = "vn.sakuraguitar.pro.yearly"
    static let lifetimeID = "vn.sakuraguitar.pro.lifetime"

    static let allProductIDs: [String] = [monthlyID, yearlyID, lifetimeID]

    private(set) var productsByID: [String: Product] = [:]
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
                        self.entitlementRevision &+= 1
                        self.onEntitlementChange?(activePlan)
                    }
                }
            }
        }
    }

    static func productID(forPlanKey key: String) -> String {
        switch key {
        case "month": return monthlyID
        case "lifetime": return lifetimeID
        default: return yearlyID
        }
    }

    static func planKey(forProductID id: String) -> String {
        switch id {
        case monthlyID: return "month"
        case lifetimeID: return "lifetime"
        default: return "year"
        }
    }

    func loadProducts() async {
        do {
            let loaded = try await Product.products(for: Self.allProductIDs)
            var dict: [String: Product] = [:]
            for product in loaded {
                dict[product.id] = product
            }
            productsByID = dict
        } catch {
            // Gracefully fall back to bundled display pricing when offline / unsigned
        }
    }

    func displayPrice(forPlanKey key: String, fallback: String) -> String {
        let pid = Self.productID(forPlanKey: key)
        return productsByID[pid]?.displayPrice ?? fallback
    }

    func currentActivePlanKey() async -> String? {
        for await result in Transaction.currentEntitlements {
            if case .verified(let tx) = result,
               Self.allProductIDs.contains(tx.productID),
               tx.revocationDate == nil,
               (tx.expirationDate.map { $0 > .now } ?? true) {
                return Self.planKey(forProductID: tx.productID)
            }
        }
        return nil
    }

    enum PurchaseOutcome {
        case purchased(planKey: String)
        case cancelled
        case pending
        case fallbackLocal(planKey: String)
    }

    func purchase(planKey: String) async -> PurchaseOutcome {
        statusMessage = nil
        isStatusError = false
        let pid = Self.productID(forPlanKey: planKey)
        if productsByID.isEmpty {
            await loadProducts()
        }
        guard let product = productsByID[pid] else {
            #if DEBUG
            // Offline / sideloaded unsigned debug build without StoreKit daemon product catalog
            return .fallbackLocal(planKey: planKey)
            #else
            isStatusError = true
            statusMessage = "Không thể kết nối App Store. Vui lòng kiểm tra mạng và thử lại."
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
                    entitlementRevision &+= 1
                    onEntitlementChange?(planKey)
                    return .purchased(planKey: planKey)
                }
                isStatusError = true
                statusMessage = "Không xác minh được giao dịch StoreKit."
                return .cancelled
            case .userCancelled:
                return .cancelled
            case .pending:
                isStatusError = false
                statusMessage = "Giao dịch đang chờ phê duyệt."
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
        isRestoring = true
        statusMessage = nil
        isStatusError = false
        defer { isRestoring = false }

        do {
            try await AppStore.sync()
        } catch {
            // Ignore sync error on offline / simulator without Apple ID and still inspect local entitlements
        }

        if let plan = await currentActivePlanKey() {
            isStatusError = false
            statusMessage = "Đã khôi phục gói Sakura Guitar Pro thành công!"
            entitlementRevision &+= 1
            onEntitlementChange?(plan)
            return plan
        }
        isStatusError = true
        statusMessage = "Chưa tìm thấy giao dịch Sakura Pro nào trên tài khoản này."
        return nil
    }
}
