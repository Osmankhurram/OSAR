import Foundation
import StoreKit
import Combine

@MainActor final class SubscriptionStore: ObservableObject {
    static let productIDs = ["combo.flow.weekly", "combo.flow.monthly", "combo.flow.annual"]
    @Published private(set) var products: [Product] = []
    @Published private(set) var hasPro = false
    @Published private(set) var isLoading = false
    @Published var errorMessage: String?
    @Published private(set) var purchasePending = false
    private var updatesTask: Task<Void, Never>?
    init(observeTransactions: Bool = true) {
        guard observeTransactions else { return }
        updatesTask = Task { [weak self] in
            for await result in Transaction.updates {
                guard let self else { return }
                if case .verified(let transaction) = result {
                    await self.refreshEntitlements()
                    await transaction.finish()
                }
            }
        }
    }
    deinit { updatesTask?.cancel() }
    func load() async {
        isLoading = true; defer { isLoading = false }
        do {
            products = try await Product.products(for: Self.productIDs).sorted { a, b in
                (Self.productIDs.firstIndex(of: a.id) ?? 0) < (Self.productIDs.firstIndex(of: b.id) ?? 0)
            }
            errorMessage = products.isEmpty ? "Subscriptions aren't available yet. Please try again later." : nil
        } catch { errorMessage = "Couldn't load subscription options. Check your connection." }
        await refreshEntitlements()
    }
    func purchase(_ product: Product) async {
        guard !isLoading, Self.productIDs.contains(product.id) else { return }
        isLoading = true; errorMessage = nil; purchasePending = false
        defer { isLoading = false }
        do {
            switch try await product.purchase() {
            case .success(.verified(let transaction)):
                await refreshEntitlements()
                await transaction.finish()
            case .success(.unverified): errorMessage = "This purchase couldn't be verified. Please restore purchases or contact Apple."
            case .pending: purchasePending = true; errorMessage = "Your purchase is awaiting approval. Access unlocks after Apple confirms it."
            case .userCancelled: break
            @unknown default: errorMessage = "The purchase hasn't completed. Please try again."
            }
        } catch { errorMessage = "The purchase couldn't complete. Please try again." }
    }
    func restore() async {
        isLoading = true; errorMessage = nil; defer { isLoading = false }
        do {
            try await AppStore.sync()
            await refreshEntitlements()
            if !hasPro { errorMessage = "No active Combo Flow subscription was found for this Apple Account." }
        } catch { errorMessage = "Couldn't restore purchases. Check your connection and Apple Account." }
    }
    func refreshEntitlements() async {
        var active = false
        for await result in Transaction.currentEntitlements {
            guard case .verified(let transaction) = result,
                  Self.productIDs.contains(transaction.productID), transaction.revocationDate == nil, !transaction.isUpgraded else { continue }
            // StoreKit includes eligible billing-grace entitlements here even when the
            // previous billing period expired. Trust the verified current entitlement.
            active = true
        }
        hasPro = active
    }
    func product(_ id: String) -> Product? { products.first { $0.id == id } }
}
