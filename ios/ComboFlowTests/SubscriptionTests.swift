import XCTest
import StoreKit
import StoreKitTest
@testable import ComboFlow

@MainActor final class SubscriptionTests: XCTestCase {
    func testVerifiedPurchaseUnlocksAndExpiryRemovesAccess() async throws {
        executionTimeAllowance = 90
        let version = ProcessInfo.processInfo.operatingSystemVersion
        // Apple-confirmed SKTestSession runtime bug, FB22237318. Run this test on
        // iOS 26.1/26.2 or a fixed newer runtime; never weaken purchase assertions.
        try XCTSkipIf(version.majorVersion == 26 && (3...5).contains(version.minorVersion), "StoreKitTest is broken on this simulator runtime: https://developer.apple.com/forums/thread/826971")
        let session = try SKTestSession(configurationFileNamed: "ComboFlow")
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
        XCTAssertEqual(annual.price, Decimal(126))
        XCTAssertEqual(monthly.price, Decimal(15))
        XCTAssertFalse(store.hasPro)
        await store.purchase(annual)
        print("StoreKit acceptance: purchase completed")
        XCTAssertTrue(store.hasPro, "Only a verified transaction should unlock training")
        try session.expireSubscription(productIdentifier: annual.id)
        await store.refreshEntitlements()
        XCTAssertFalse(store.hasPro, "Expired access must not remain unlocked")
    }
}
