import XCTest
import StoreKit
import StoreKitTest
@testable import ComboFlow

@MainActor final class SubscriptionTests: XCTestCase {
    func testTrialRequiresEligibilityAndAZeroPriceFreeOffer() {
        XCTAssertTrue(FreeTrialPolicy.offersOneFreeWeek(isEligible: true, paymentMode: .freeTrial, price: 0, unit: .week, value: 1, periodCount: 1))
        XCTAssertFalse(FreeTrialPolicy.offersOneFreeWeek(isEligible: false, paymentMode: .freeTrial, price: 0, unit: .week, value: 1, periodCount: 1))
        XCTAssertFalse(FreeTrialPolicy.offersOneFreeWeek(isEligible: true, paymentMode: .payAsYouGo, price: 0, unit: .week, value: 1, periodCount: 1))
        XCTAssertFalse(FreeTrialPolicy.offersOneFreeWeek(isEligible: true, paymentMode: .payUpFront, price: 5, unit: .week, value: 1, periodCount: 1))
        XCTAssertFalse(FreeTrialPolicy.offersOneFreeWeek(isEligible: true, paymentMode: .freeTrial, price: 1, unit: .week, value: 1, periodCount: 1))
    }

    func testTrialCopyRequiresExactlySevenDays() {
        XCTAssertTrue(FreeTrialPolicy.offersOneFreeWeek(isEligible: true, paymentMode: .freeTrial, price: 0, unit: .day, value: 7, periodCount: 1))
        for (unit, value, count) in [(Product.SubscriptionPeriod.Unit.day, 3, 1), (.week, 2, 1), (.month, 1, 1), (.week, 1, 2), (.week, 0, 1)] {
            XCTAssertFalse(FreeTrialPolicy.offersOneFreeWeek(isEligible: true, paymentMode: .freeTrial, price: 0, unit: unit, value: value, periodCount: count))
        }
    }

    func testUnloadedProductsCannotPromiseTrialOrUnlockAccess() {
        let store = SubscriptionStore(observeTransactions: false)
        XCTAssertFalse(store.hasPro)
        for id in SubscriptionStore.productIDs { XCTAssertFalse(store.hasFreeTrial(for: id)) }
    }

    func testEveryConfiguredPlanHasOneFreeWeekAndTheRequestedRenewalPrice() throws {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "ComboFlow", withExtension: "storekit"))
        let configuration = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        let groups = try XCTUnwrap(configuration["subscriptionGroups"] as? [[String: Any]])
        XCTAssertEqual(groups.count, 1, "All plans must share trial eligibility")
        let group = try XCTUnwrap(groups.first)
        let products = try XCTUnwrap(group["subscriptions"] as? [[String: Any]])
        XCTAssertEqual(Set(products.compactMap { $0["productID"] as? String }), Set(SubscriptionStore.productIDs))
        let prices = ["combo.flow.weekly": "15.00", "combo.flow.monthly": "30.00", "combo.flow.annual": "252.00"]
        let periods = ["combo.flow.weekly": "P1W", "combo.flow.monthly": "P1M", "combo.flow.annual": "P1Y"]
        for product in products {
            let id = try XCTUnwrap(product["productID"] as? String)
            XCTAssertEqual(product["subscriptionGroupID"] as? String, group["id"] as? String)
            XCTAssertEqual(product["displayPrice"] as? String, prices[id])
            XCTAssertEqual(product["recurringSubscriptionPeriod"] as? String, periods[id])
            let offer = try XCTUnwrap(product["introductoryOffer"] as? [String: Any])
            XCTAssertEqual(offer["paymentMode"] as? String, "free")
            XCTAssertEqual(offer["displayPrice"] as? String, "0")
            XCTAssertEqual(offer["subscriptionPeriod"] as? String, "P1W")
            XCTAssertEqual(offer["numberOfPeriods"] as? Int, 1)
        }
    }

    func testVerifiedTrialUnlocksAndCancelledExpiryRemovesAccessWithoutAnotherTrial() async throws {
        executionTimeAllowance = 90
        let version = ProcessInfo.processInfo.operatingSystemVersion
        // Apple-confirmed SKTestSession runtime bug, FB22237318. Run this test on
        // iOS 26.1/26.2 or a fixed newer runtime; never weaken purchase assertions.
        try XCTSkipIf(version.majorVersion == 26 && (3...5).contains(version.minorVersion), "StoreKitTest is broken on this simulator runtime: https://developer.apple.com/forums/thread/826971")
        let session = try SKTestSession(configurationFileNamed: "ComboFlow")
        session.resetToDefaultState()
        session.timeRate = .realTime
        session.disableDialogs = true
        session.clearTransactions()
        defer { session.clearTransactions() }
        print("StoreKit acceptance: requesting raw configured products")
        let rawProducts = try await Product.products(for: SubscriptionStore.productIDs)
        print("StoreKit acceptance: raw Product.products returned \(rawProducts.count) products")
        XCTAssertEqual(Set(rawProducts.map(\.id)), Set(SubscriptionStore.productIDs))
        print("StoreKit acceptance: enumerating raw current entitlements")
        var entitlementCount = 0
        for await _ in Transaction.currentEntitlements { entitlementCount += 1 }
        print("StoreKit acceptance: raw currentEntitlements completed with \(entitlementCount) entries")
        let store = SubscriptionStore()
        print("StoreKit acceptance: loading products and entitlements through app service")
        await store.load()
        print("StoreKit acceptance: loaded \(store.products.count) products")
        XCTAssertEqual(Set(store.products.map(\.id)), Set(SubscriptionStore.productIDs))
        let annual = try XCTUnwrap(store.product("combo.flow.annual"))
        let monthly = try XCTUnwrap(store.product("combo.flow.monthly"))
        XCTAssertEqual(annual.price, Decimal(252))
        XCTAssertEqual(monthly.price, Decimal(30))
        let weekly = try XCTUnwrap(store.product("combo.flow.weekly"))
        XCTAssertEqual(weekly.price, Decimal(15))
        XCTAssertEqual(annual.price, monthly.price * 12 * Decimal(string: "0.7")!)
        XCTAssertFalse(store.hasPro)
        XCTAssertEqual(store.freeTrialProductIDs, Set(SubscriptionStore.productIDs))
        let purchaser = UUID()
        await store.purchase(annual, expectingFreeTrial: true, accountID: purchaser)
        print("StoreKit acceptance: purchase completed")
        XCTAssertEqual(store.entitlement?.appAccountToken, purchaser)
        XCTAssertEqual(CameraCoachAccess(entitlement: store.entitlement, cloudAvailable: true, accountID: UUID()),
                       .accountMismatch)
        XCTAssertTrue(store.hasPro, "A verified purchase still removes ads across account changes")
        XCTAssertTrue(store.freeTrialProductIDs.isEmpty, "Active members must not be offered another trial")
        let latest = await Transaction.latest(for: annual.id)
        guard case .verified(let transaction) = latest else { return XCTFail("Expected a verified trial transaction") }
        if #available(iOS 17.2, *) {
            XCTAssertEqual(transaction.offer?.type, .introductory)
            XCTAssertEqual(transaction.offer?.paymentMode, .freeTrial)
        }
        let expiration = try XCTUnwrap(transaction.expirationDate)
        XCTAssertEqual(expiration.timeIntervalSince(transaction.purchaseDate), 7 * 24 * 60 * 60, accuracy: 5)
        try session.disableAutoRenewForTransaction(identifier: UInt(transaction.id))
        try session.expireSubscription(productIdentifier: annual.id)
        await store.refreshEntitlements()
        XCTAssertFalse(store.hasPro, "Expired access must not remain unlocked")
        XCTAssertNil(store.entitlement)
        XCTAssertTrue(store.freeTrialProductIDs.isEmpty, "Switching plans must not reset the group's used trial")
    }
}
