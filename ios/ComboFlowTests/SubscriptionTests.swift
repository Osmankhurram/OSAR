import XCTest
import StoreKit
import StoreKitTest
@testable import ComboFlow

@MainActor final class SubscriptionTests: XCTestCase {
    func testVerifiedPurchaseUnlocksAndExpiryRemovesAccess() async throws {
        let version = ProcessInfo.processInfo.operatingSystemVersion
        // Apple-confirmed SKTestSession runtime bug, FB22237318. Run this test on
        // iOS 26.1/26.2 or a fixed newer runtime; never weaken purchase assertions.
        try XCTSkipIf(version.majorVersion == 26 && (3...5).contains(version.minorVersion), "StoreKitTest is broken on this simulator runtime: https://developer.apple.com/forums/thread/826971")
        let session = try SKTestSession(configurationFileNamed: "ComboFlow")
        session.disableDialogs = true
        session.clearTransactions()
        defer { session.clearTransactions() }
        let store = SubscriptionStore()
        await store.load()
        XCTAssertEqual(Set(store.products.map(\.id)), Set(SubscriptionStore.productIDs))
        let annual = try XCTUnwrap(store.product("combo.flow.annual"))
        let monthly = try XCTUnwrap(store.product("combo.flow.monthly"))
        XCTAssertEqual(annual.price, Decimal(126))
        XCTAssertEqual(monthly.price, Decimal(15))
        XCTAssertFalse(store.hasPro)
        await store.purchase(annual)
        XCTAssertTrue(store.hasPro, "Only a verified transaction should unlock training")
        try session.expireSubscription(productIdentifier: annual.id)
        await store.refreshEntitlements()
        XCTAssertFalse(store.hasPro, "Expired access must not remain unlocked")
    }
}
