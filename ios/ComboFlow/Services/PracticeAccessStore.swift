import Combine
import CryptoKit
import Foundation
import Security

/// One completed exercise with usable feedback, independent of subscription offers.
/// Guest usage is device-local. Account usage is scoped to an Apple identity on this
/// device; enforcing one trial across devices would require a server-side ledger.
@MainActor final class PracticeAccessStore: ObservableObject {
    @Published private(set) var hasFreeSession = false
    @Published private(set) var errorMessage: String?

    private struct Ledger: Codable {
        var version = 1
        var guestConsumed = false
        var unassignedGuestConsumption = false
        var consumedAccounts: Set<String> = []
        var completedResultIDs: Set<UUID> = []
    }

    private let read: () throws -> Data?
    private let write: (Data) throws -> Void
    private var ledger = Ledger()
    private var accountScope: String?
    private var storageReadable = false
    private var needsPersistence = false
    private static let key = "complimentary-exercise-v1"

    convenience init() {
        self.init(read: Self.readKeychain, write: { try SecureStore.write($0, key: Self.key) })
    }

    /// Injectable storage keeps tests isolated from the customer's real trial.
    init(read: @escaping () throws -> Data?, write: @escaping (Data) throws -> Void) {
        self.read = read
        self.write = write
        refresh()
    }

    func setAccount(_ account: UserAccount?) {
        accountScope = account.map {
            // Hash the stable Apple subject; do not store an email or display name.
            SHA256.hash(data: Data($0.appleUserID.utf8)).map { String(format: "%02x", $0) }.joined()
        }
        if storageReadable, let accountScope, ledger.unassignedGuestConsumption {
            // Signing in after a guest exercise must not award that person a second one.
            ledger.consumedAccounts.insert(accountScope)
            ledger.unassignedGuestConsumption = false
            needsPersistence = true
            _ = persist()
        }
        updateAvailability()
    }

    func canStart(hasPro: Bool) -> Bool { hasPro || hasFreeSession }

    /// Call after camera analysis returns, before offering another recording.
    /// Poor visibility is a retry, not the person's completed free experience.
    @discardableResult func complete(_ result: TrainingResult, hasPro: Bool) -> Bool {
        guard !hasPro, result.score != nil else { return true }
        guard storageReadable else {
            errorMessage = "Your free exercise couldn't be checked. Unlock this iPhone and try again."
            return false
        }
        if ledger.completedResultIDs.contains(result.id) {
            return needsPersistence ? persist() : true
        }
        guard hasFreeSession else { return false }
        ledger.completedResultIDs.insert(result.id)
        ledger.guestConsumed = true
        if let accountScope {
            ledger.consumedAccounts.insert(accountScope)
        } else {
            ledger.unassignedGuestConsumption = true
        }
        needsPersistence = true
        // Keep the completed trial spent in memory even if protected storage fails.
        // The earned feedback remains available; retry requires a valid entitlement.
        updateAvailability()
        return persist()
    }

    /// Retry protected storage after unlock. Never overwrite an unreadable ledger.
    func refresh() {
        if needsPersistence {
            _ = persist()
            return
        }
        do {
            if let data = try read() {
                let stored = try JSONDecoder().decode(Ledger.self, from: data)
                guard stored.version == 1 else { throw StorageError.unsupportedVersion }
                ledger = stored
            } else {
                ledger = Ledger()
            }
            storageReadable = true
            errorMessage = nil
            if let accountScope, ledger.unassignedGuestConsumption {
                ledger.consumedAccounts.insert(accountScope)
                ledger.unassignedGuestConsumption = false
                needsPersistence = true
                _ = persist()
            }
        } catch {
            storageReadable = false
            errorMessage = "Your free exercise couldn't be checked. Unlock this iPhone and reopen the app."
        }
        updateAvailability()
    }

    @discardableResult private func persist() -> Bool {
        guard storageReadable else { return false }
        do {
            try write(JSONEncoder().encode(ledger))
            needsPersistence = false
            errorMessage = nil
            updateAvailability()
            return true
        } catch {
            errorMessage = "Your feedback is ready, but trial status couldn't be saved. Unlock this iPhone and reopen the app."
            updateAvailability()
            return false
        }
    }

    private func updateAvailability() {
        hasFreeSession = storageReadable && !needsPersistence &&
            (accountScope.map { !ledger.consumedAccounts.contains($0) } ?? !ledger.guestConsumed)
    }

    private enum StorageError: Error { case keychain(OSStatus), unsupportedVersion }

    /// SecureStore.read intentionally treats all errors as absent for credentials.
    /// A trial ledger must distinguish a missing entry from a locked Keychain.
    private static func readKeychain() throws -> Data? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "com.comboflow.credentials",
            kSecAttrAccount as String: key,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var value: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &value)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = value as? Data else { throw StorageError.keychain(status) }
        return data
    }
}
