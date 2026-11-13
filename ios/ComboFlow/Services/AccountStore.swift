import AuthenticationServices
import Combine
import CryptoKit
import Foundation
import LocalAuthentication
import Security

@MainActor final class AccountStore: ObservableObject {
    @Published private(set) var account: UserAccount?
    @Published private(set) var isLocked = false
    @Published private(set) var isBusy = false
    @Published var errorMessage: String?
    @Published var biometricsEnabled: Bool {
        didSet { UserDefaults.standard.set(biometricsEnabled, forKey: "biometricsEnabled") }
    }
    @Published var cloudSyncEnabled: Bool {
        didSet { UserDefaults.standard.set(cloudSyncEnabled, forKey: "cloudSyncEnabled") }
    }
    var cloudAvailable: Bool { CloudConfiguration.current != nil }
    var isSignedIn: Bool { account != nil }
    private var pendingNonce: String?
    private let accountKey = "apple-account"
    private let pendingDeletionKey = "pending-local-account-deletion"
    private var pendingLocalDeletion: UserAccount?
    private var credentialObserver: NSObjectProtocol?
    init() {
        biometricsEnabled = UserDefaults.standard.bool(forKey: "biometricsEnabled")
        cloudSyncEnabled = UserDefaults.standard.bool(forKey: "cloudSyncEnabled")
        if let data = SecureStore.read(accountKey) { account = try? JSONDecoder().decode(UserAccount.self, from: data) }
        if let data = SecureStore.read(pendingDeletionKey) {
            pendingLocalDeletion = try? JSONDecoder().decode(UserAccount.self, from: data)
            if let pendingLocalDeletion {
                account = pendingLocalDeletion
                errorMessage = "Your cloud account was deleted. Retry Delete my account to finish removing local files."
            }
        }
        isLocked = biometricsEnabled
        credentialObserver = NotificationCenter.default.addObserver(forName: ASAuthorizationAppleIDProvider.credentialRevokedNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in await self?.signOut() }
        }
    }
    deinit { if let credentialObserver { NotificationCenter.default.removeObserver(credentialObserver) } }
    func prepareAppleRequest(_ request: ASAuthorizationAppleIDRequest) {
        errorMessage = nil
        do {
            let nonce = try Self.randomNonce()
            pendingNonce = nonce
            request.requestedScopes = [.fullName, .email]
            request.nonce = SHA256.hash(data: Data(nonce.utf8)).map { String(format: "%02x", $0) }.joined()
        } catch { errorMessage = "Couldn't start a secure sign-in. Please try again." }
    }
    func completeAppleSignIn(_ result: Result<ASAuthorization, Error>) async {
        guard !isBusy else { return }
        isBusy = true; defer { isBusy = false; pendingNonce = nil }
        do {
            let authorization = try result.get()
            guard let credential = authorization.credential as? ASAuthorizationAppleIDCredential,
                  let nonce = pendingNonce,
                  let tokenData = credential.identityToken,
                  let token = String(data: tokenData, encoding: .utf8) else { throw AccountError.invalidCredential }
            // A production account is created only after the backend verifies Apple's ID token.
            guard cloudAvailable else { throw CloudService.CloudError.notConfigured }
            let session = try await CloudService.shared.signIn(idToken: token, rawNonce: nonce)
            let name = credential.fullName.map { PersonNameComponentsFormatter().string(from: $0) }.flatMap { $0.isEmpty ? nil : $0 } ?? account?.displayName ?? "Athlete"
            let value = UserAccount(appleUserID: credential.user, displayName: name, email: credential.email ?? account?.email, cloudUserID: session.user.id)
            try SecureStore.write(JSONEncoder().encode(value), key: accountKey)
            account = value; isLocked = false
            if let codeData = credential.authorizationCode, let code = String(data: codeData, encoding: .utf8) {
                do { try await CloudService.shared.registerAppleRevocation(authorizationCode: code) }
                catch { errorMessage = "You're signed in. Apple account-link setup is incomplete; you may need to sign in again before deleting your account." }
            }
        } catch let error as ASAuthorizationError where error.code == .canceled { }
        catch { errorMessage = error.localizedDescription }
    }
    func restoreSession() async {
        guard pendingLocalDeletion == nil else { return }
        guard let account else { return }
        do {
            let state = try await ASAuthorizationAppleIDProvider().credentialState(forUserID: account.appleUserID)
            switch state {
            case .authorized:
                if cloudAvailable { try await CloudService.shared.refreshIfNeeded() }
            case .revoked, .notFound, .transferred: await signOut()
            @unknown default: await signOut()
            }
        } catch { errorMessage = "You're offline or your account needs reconnecting. Local training is still available." }
    }
    @discardableResult func unlock() async -> Bool {
        let context = LAContext()
        context.localizedCancelTitle = "Cancel"
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
            errorMessage = "Set a device passcode to use secure unlock."
            return false
        }
        do {
            let success = try await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "Unlock your private Combo Flow history.")
            isLocked = !success
            return success
        } catch { errorMessage = "Unlock was cancelled or couldn't complete."; return false }
    }
    func lockIfNeeded() { if biometricsEnabled { isLocked = true } }
    @discardableResult func enableBiometrics() async -> Bool {
        guard await unlock() else { return false }
        biometricsEnabled = true
        return true
    }
    func signOut() async {
        guard pendingLocalDeletion == nil else {
            errorMessage = "Finish Delete my account first so no local account files are left behind."
            return
        }
        isBusy = true
        account = nil; SecureStore.delete(accountKey); cloudSyncEnabled = false
        await CloudService.shared.signOut()
        isBusy = false
    }
    func sync(_ history: HistoryStore) async {
        guard !isBusy, pendingLocalDeletion == nil, cloudSyncEnabled, let syncingUserID = account?.cloudUserID else { return }
        isBusy = true; defer { isBusy = false }
        do {
            let deletions = try await CloudService.shared.deletedResultIDs()
            guard account?.cloudUserID == syncingUserID, cloudSyncEnabled else { return }
            guard history.removeSyncedDeletions(deletions) else { errorMessage = history.errorMessage; return }
            try await CloudService.shared.upload(history.results)
            let remote = try await CloudService.shared.download()
            let latestDeletions = try await CloudService.shared.deletedResultIDs()
            guard account?.cloudUserID == syncingUserID, cloudSyncEnabled else { return }
            history.merge(remote)
            guard history.removeSyncedDeletions(latestDeletions) else { errorMessage = history.errorMessage; return }
        } catch { errorMessage = error.localizedDescription }
    }
    /// Caller clears the matching local history only after this succeeds.
    @discardableResult func deleteAccount(history: HistoryStore) async -> Bool {
        guard !isBusy else { return false }
        guard let deletingAccount = account else { return true }
        isBusy = true; defer { isBusy = false }
        do {
            if pendingLocalDeletion?.appleUserID != deletingAccount.appleUserID {
                try await CloudService.shared.deleteAccount()
                pendingLocalDeletion = deletingAccount
                // Continue local cleanup even if saving the retry marker fails: a full
                // successful local wipe still completes the deletion in this invocation.
                try? SecureStore.write(JSONEncoder().encode(deletingAccount), key: pendingDeletionKey)
            }
            // A cloud deletion can succeed while local storage is locked or full. Keep an
            // explicit retryable cleanup state rather than announcing false success.
            guard history.deleteAll(forAccount: deletingAccount) else {
                errorMessage = "Your cloud account was deleted, but local cleanup couldn't finish. Unlock this iPhone and tap Delete my account again."
                return false
            }
            pendingLocalDeletion = nil
            SecureStore.delete(pendingDeletionKey)
            if account?.appleUserID == deletingAccount.appleUserID {
                account = nil; SecureStore.delete(accountKey); cloudSyncEnabled = false
            }
            errorMessage = nil
            return true
        } catch { errorMessage = error.localizedDescription; return false }
    }
    private static func randomNonce() throws -> String {
        var bytes = [UInt8](repeating: 0, count: 32)
        guard SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes) == errSecSuccess else { throw AccountError.invalidCredential }
        return Data(bytes).base64EncodedString()
    }
    enum AccountError: LocalizedError {
        case invalidCredential
        var errorDescription: String? { "Apple sign-in couldn't be verified. Please try again." }
    }
}
