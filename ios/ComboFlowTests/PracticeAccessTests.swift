import XCTest
import Security
@testable import ComboFlow

@MainActor final class PracticeAccessTests: XCTestCase {
    func testCameraCoachOffersUpgradeToEveryFreeUser() {
        for accountID in [nil, UUID()] {
            for cloudAvailable in [false, true] {
                let access = CameraCoachAccess(entitlement: nil, cloudAvailable: cloudAvailable, accountID: accountID)
                XCTAssertEqual(access, .upgrade)
                XCTAssertFalse(access.permitsSharing(consent: true))
            }
        }
    }

    func testMembershipAloneCannotEnableSharing() {
        let purchase = ProEntitlement(appAccountToken: nil)
        let unavailable = CameraCoachAccess(entitlement: purchase, cloudAvailable: false, accountID: UUID())
        XCTAssertEqual(unavailable, .unavailable)
        XCTAssertFalse(unavailable.permitsSharing(consent: true))
        let guest = CameraCoachAccess(entitlement: purchase, cloudAvailable: true, accountID: nil)
        XCTAssertEqual(guest, .signIn)
        XCTAssertFalse(guest.permitsSharing(consent: true))
    }

    func testDifferentAccountCannotEnableCameraCoachEvenWithConsent() {
        let purchase = ProEntitlement(appAccountToken: UUID())
        let access = CameraCoachAccess(entitlement: purchase, cloudAvailable: true, accountID: UUID())
        XCTAssertEqual(access, .accountMismatch)
        XCTAssertFalse(access.permitsSharing(consent: true))
    }

    func testGuestOrLegacyPurchaseCanRequestServerVerificationAfterSignIn() {
        let purchase = ProEntitlement(appAccountToken: nil)
        let signedIn = CameraCoachAccess(entitlement: purchase, cloudAvailable: true, accountID: UUID())
        XCTAssertEqual(signedIn, .ready)
        XCTAssertFalse(signedIn.permitsSharing(consent: false))
    }

    func testLiveSharingRequiresConsentForEachSetAndEndsWithPro() {
        let owner = UUID()
        let active = CameraCoachAccess(entitlement: ProEntitlement(appAccountToken: owner),
                                       cloudAvailable: true, accountID: owner)
        XCTAssertEqual(active, .ready)
        XCTAssertFalse(active.permitsSharing(consent: false))
        XCTAssertTrue(active.permitsSharing(consent: true))
        let expired = CameraCoachAccess(entitlement: nil, cloudAvailable: true, accountID: owner)
        XCTAssertFalse(expired.permitsSharing(consent: true))
    }

    func testAppCanReadAndWriteItsDeviceOnlyKeychain() throws {
        // Verify the app host's signing/access-group configuration using a unique
        // disposable item. Never inspect or change the customer's credentials.
        let key = "practice-storage-test-" + UUID().uuidString
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "com.comboflow.credentials",
            kSecAttrAccount as String: key,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var value: CFTypeRef?
        let initialStatus = SecItemCopyMatching(query as CFDictionary, &value)
        XCTAssertEqual(initialStatus, errSecItemNotFound,
                       "The app must have Keychain access; unsigned simulator hosts may return errSecMissingEntitlement (-34018).")
        guard initialStatus == errSecItemNotFound else { return }
        defer { SecureStore.delete(key) }
        let payload = Data("disposable-test-value".utf8)
        try SecureStore.write(payload, key: key)
        XCTAssertEqual(SecItemCopyMatching(query as CFDictionary, &value), errSecSuccess)
        XCTAssertEqual(value as? Data, payload)
        SecureStore.delete(key)
        XCTAssertEqual(SecItemCopyMatching(query as CFDictionary, &value), errSecItemNotFound)
    }
}
