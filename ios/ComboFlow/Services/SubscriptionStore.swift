import Foundation
import StoreKit
import Combine

enum FreeTrialPolicy {
    // Never advertise seven free days based on eligibility alone: Apple may return
    // eligible even when no introductory offer is configured for this storefront.
    static func offersOneFreeWeek(isEligible: Bool, paymentMode: Product.SubscriptionOffer.PaymentMode,
                                 price: Decimal, unit: Product.SubscriptionPeriod.Unit,
                                 value: Int, periodCount: Int) -> Bool {
        guard isEligible, paymentMode == .freeTrial, price == 0, periodCount == 1 else { return false }
        return (unit == .week && value == 1) || (unit == .day && value == 7)
    }
}

/// Any active purchase removes ads. Older and guest purchases are linked to
/// the first account that uses Camera Coach by the server.
struct ProEntitlement: Equatable {
    let appAccountToken: UUID?

    func allowsCoaching(for accountID: UUID) -> Bool {
        appAccountToken == nil || appAccountToken == accountID
    }
}

@MainActor final class SubscriptionStore: ObservableObject {
    static let productIDs = ["combo.flow.weekly", "combo.flow.monthly", "combo.flow.annual"]
    @Published private(set) var products: [Product] = []
    @Published private(set) var entitlement: ProEntitlement?
    var hasPro: Bool { entitlement != nil }
    @Published private(set) var hasCheckedEntitlements = false
    @Published private(set) var isLoading = false
    @Published var errorMessage: String?
    @Published private(set) var purchasePending = false
    @Published private(set) var freeTrialProductIDs: Set<String> = []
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
        guard !isLoading else { return }
        isLoading = true; defer { isLoading = false }
        freeTrialProductIDs = []
        do {
            products = try await Product.products(for: Self.productIDs).sorted { a, b in
                (Self.productIDs.firstIndex(of: a.id) ?? 0) < (Self.productIDs.firstIndex(of: b.id) ?? 0)
            }
            errorMessage = products.isEmpty ? "Subscriptions aren't available yet. Please try again later." : nil
        } catch {
            products = []
            errorMessage = "Couldn't load subscription options. Check your connection."
        }
        await refreshEntitlements()
    }
    func purchase(_ product: Product, expectingFreeTrial: Bool = false, accountID: UUID? = nil) async {
        guard !isLoading, Self.productIDs.contains(product.id) else { return }
        isLoading = true; errorMessage = nil; purchasePending = false
        defer { isLoading = false }
        if expectingFreeTrial {
            await refreshTrialEligibility()
            guard hasFreeTrial(for: product.id) else {
                errorMessage = "Your free-trial eligibility changed. Review the updated price before continuing."
                return
            }
        }
        do {
            var options: Set<Product.PurchaseOption> = []
            if let accountID { options.insert(.appAccountToken(accountID)) }
            switch try await product.purchase(options: options) {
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
        guard !isLoading else { return }
        isLoading = true; errorMessage = nil; defer { isLoading = false }
        do {
            try await AppStore.sync()
            await refreshEntitlements()
            if !hasPro { errorMessage = "No active Combo Flow subscription was found for this Apple Account." }
        } catch { errorMessage = "Couldn't restore purchases. Check your connection and Apple Account." }
    }
    func refreshEntitlements() async {
        freeTrialProductIDs = []
        let proof = await Self.currentSubscriptionProof()
        guard !Task.isCancelled else { return }
        entitlement = proof?.entitlement
        hasCheckedEntitlements = true
        await refreshTrialEligibility()
    }

    // Read fresh StoreKit evidence for each live call. The signed transaction stays out of storage and logs.
    static func currentSubscriptionProof() async -> (entitlement: ProEntitlement, jws: String)? {
        for await result in Transaction.currentEntitlements {
            guard case .verified(let transaction) = result,
                  productIDs.contains(transaction.productID), transaction.productType == .autoRenewable,
                  transaction.revocationDate == nil, !transaction.isUpgraded else { continue }
            // StoreKit includes eligible billing-grace entitlements here even when the
            // previous billing period expired. Trust the verified current entitlement.
            return (ProEntitlement(appAccountToken: transaction.appAccountToken), result.jwsRepresentation)
        }
        return nil
    }
    private func refreshTrialEligibility() async {
        freeTrialProductIDs = []
        guard !hasPro else { return }
        var eligibleProducts: Set<String> = []
        var eligibilityByGroup: [String: Bool] = [:]
        for product in products {
            guard let subscription = product.subscription, let offer = subscription.introductoryOffer else { continue }
            let eligible: Bool
            if let cached = eligibilityByGroup[subscription.subscriptionGroupID] { eligible = cached }
            else {
                eligible = await subscription.isEligibleForIntroOffer
                eligibilityByGroup[subscription.subscriptionGroupID] = eligible
            }
            if FreeTrialPolicy.offersOneFreeWeek(isEligible: eligible, paymentMode: offer.paymentMode,
                                                price: offer.price, unit: offer.period.unit,
                                                value: offer.period.value, periodCount: offer.periodCount) {
                eligibleProducts.insert(product.id)
            }
        }
        freeTrialProductIDs = hasPro ? [] : eligibleProducts
    }
    func hasFreeTrial(for id: String) -> Bool { !hasPro && freeTrialProductIDs.contains(id) }
    func product(_ id: String) -> Product? { products.first { $0.id == id } }
}
