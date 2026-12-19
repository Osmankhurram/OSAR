import Foundation

/// Local practice and retries are unlimited. Only live sharing needs a membership.
enum CameraCoachAccess: Equatable {
    case upgrade, unavailable, signIn, accountMismatch, ready

    init(entitlement: ProEntitlement?, cloudAvailable: Bool, accountID: UUID?) {
        guard let entitlement else { self = .upgrade; return }
        guard cloudAvailable else { self = .unavailable; return }
        guard let accountID else { self = .signIn; return }
        self = entitlement.allowsCoaching(for: accountID) ? .ready : .accountMismatch
    }

    @MainActor init(subscriptions: SubscriptionStore, account: AccountStore) {
        self.init(entitlement: subscriptions.entitlement, cloudAvailable: account.cloudAvailable,
                  accountID: account.account?.cloudUserID)
    }

    func permitsSharing(consent: Bool) -> Bool {
        self == .ready && consent
    }
}
