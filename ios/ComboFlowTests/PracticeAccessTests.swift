import XCTest
import Security
@testable import ComboFlow

@MainActor final class PracticeAccessTests: XCTestCase {
    @MainActor private final class MemoryStorage {
        var data: Data?
        var failRead = false
        var failWrite = false
        enum Failure: Error { case unavailable }
        func store() -> PracticeAccessStore {
            PracticeAccessStore(read: {
                if self.failRead { throw Failure.unavailable }
                return self.data
            }, write: {
                if self.failWrite { throw Failure.unavailable }
                self.data = $0
            })
        }
    }

    private func result(score: Int? = 90) -> TrainingResult {
        TrainingResult(techniqueID: "arm-raise", score: score, cues: ["Move at your own pace."], metrics: [], analysisNote: "Feedback")
    }

    private func account(_ id: String) -> UserAccount {
        UserAccount(appleUserID: id, displayName: "Test", cloudUserID: UUID())
    }

    func testOneGradedExerciseUsesTrialAcrossExercisesAndRelaunch() {
        let storage = MemoryStorage()
        let store = storage.store()
        XCTAssertTrue(store.hasFreeSession)
        XCTAssertTrue(store.canStart(hasPro: false))
        let completed = result()
        XCTAssertTrue(store.complete(completed, hasPro: false))
        XCTAssertFalse(store.hasFreeSession)
        XCTAssertFalse(store.canStart(hasPro: false))
        XCTAssertTrue(store.complete(completed, hasPro: false), "Repeated delivery of one result must be idempotent")
        XCTAssertFalse(store.complete(result(), hasPro: false), "A second completed session is not free")
        let relaunched = storage.store()
        XCTAssertFalse(relaunched.hasFreeSession)
        XCTAssertTrue(relaunched.canStart(hasPro: true))
    }

    func testPoorTrackingAndSubscriberSessionsDoNotSpendFreeExercise() {
        let storage = MemoryStorage()
        let store = storage.store()
        XCTAssertTrue(store.complete(result(score: nil), hasPro: false))
        XCTAssertTrue(store.hasFreeSession)
        XCTAssertTrue(store.complete(result(), hasPro: true))
        XCTAssertTrue(store.hasFreeSession)
        XCTAssertNil(storage.data)
        XCTAssertTrue(storage.store().hasFreeSession)
    }

    func testGuestUsageTransfersOnceAndDifferentAccountsHaveTheirOwnTrial() {
        let storage = MemoryStorage()
        let store = storage.store()
        XCTAssertTrue(store.complete(result(), hasPro: false))
        let first = account("first-person")
        let second = account("second-person")
        store.setAccount(first)
        XCTAssertFalse(store.hasFreeSession, "Signing in must not reset a guest's trial")
        store.setAccount(nil)
        XCTAssertFalse(store.hasFreeSession)
        store.setAccount(second)
        XCTAssertTrue(store.hasFreeSession, "A different signed-in person gets their own trial")
        XCTAssertTrue(store.complete(result(), hasPro: false))
        store.setAccount(first)
        XCTAssertFalse(store.hasFreeSession)
        let relaunched = storage.store()
        relaunched.setAccount(second)
        XCTAssertFalse(relaunched.hasFreeSession)
    }

    func testSignedInUsageCannotBeResetBySigningOutOrChangingCloudID() {
        let storage = MemoryStorage()
        let store = storage.store()
        store.setAccount(account("stable-apple-subject"))
        XCTAssertTrue(store.complete(result(), hasPro: false))
        store.setAccount(nil)
        XCTAssertFalse(store.hasFreeSession)
        store.setAccount(account("stable-apple-subject"))
        XCTAssertFalse(store.hasFreeSession)
        store.setAccount(account("different-person"))
        XCTAssertTrue(store.hasFreeSession)
    }

    func testFailedWriteKeepsAccessClosedAndCanPersistAfterUnlock() {
        let storage = MemoryStorage()
        let store = storage.store()
        storage.failWrite = true
        let completed = result()
        XCTAssertFalse(store.complete(completed, hasPro: false))
        XCTAssertFalse(store.hasFreeSession)
        XCTAssertNotNil(store.errorMessage)
        store.setAccount(account("another-account"))
        XCTAssertFalse(store.hasFreeSession, "A failed protected write cannot be bypassed by switching accounts")
        storage.failWrite = false
        store.refresh()
        XCTAssertNil(store.errorMessage)
        let relaunched = storage.store()
        XCTAssertFalse(relaunched.hasFreeSession)
        relaunched.setAccount(account("another-account"))
        XCTAssertFalse(relaunched.hasFreeSession)
    }

    func testUnreadableLedgerFailsClosedButSubscribersRetainAccess() {
        let storage = MemoryStorage()
        storage.failRead = true
        let store = storage.store()
        XCTAssertFalse(store.hasFreeSession)
        XCTAssertFalse(store.canStart(hasPro: false))
        XCTAssertTrue(store.canStart(hasPro: true))
        XCTAssertFalse(store.complete(result(), hasPro: false))
        XCTAssertNil(storage.data, "An unreadable ledger must not be overwritten")
        storage.failRead = false
        store.refresh()
        XCTAssertTrue(store.hasFreeSession)
    }

    func testCorruptedLedgerDoesNotGrantAnotherTrial() {
        let storage = MemoryStorage()
        let corrupt = Data("broken-ledger".utf8)
        storage.data = corrupt
        let store = storage.store()
        XCTAssertFalse(store.hasFreeSession)
        XCTAssertFalse(store.complete(result(), hasPro: false))
        XCTAssertEqual(storage.data, corrupt)
    }

    func testAppCanReadAndWriteItsDeviceOnlyKeychain() throws {
        // Verify the app host's signing/access-group configuration using a unique
        // disposable item. Never inspect, clear, or reset the customer's ledger.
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
