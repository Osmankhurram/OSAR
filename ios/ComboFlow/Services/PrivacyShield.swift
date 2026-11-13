import Combine
import SwiftUI
import UIKit

/// A window-level cover also hides presented sheets, camera covers, and app-switcher snapshots.
/// It stays above the UI until the device owner unlocks; biometric prompts do not re-lock the app.
struct PrivacyShield: UIViewRepresentable {
    @ObservedObject var account: AccountStore
    func makeCoordinator() -> Coordinator { Coordinator(account: account) }
    func makeUIView(context: Context) -> Anchor {
        let anchor = Anchor()
        anchor.isUserInteractionEnabled = false
        anchor.onWindow = { [weak coordinator = context.coordinator] window in coordinator?.attach(to: window) }
        return anchor
    }
    func updateUIView(_ uiView: Anchor, context: Context) { context.coordinator.refresh() }
    static func dismantleUIView(_ uiView: Anchor, coordinator: Coordinator) { coordinator.detach() }
    final class Anchor: UIView {
        var onWindow: ((UIWindow?) -> Void)?
        override func didMoveToWindow() { super.didMoveToWindow(); onWindow?(window) }
    }
    @MainActor final class Coordinator: NSObject {
        private let account: AccountStore
        private weak var window: UIWindow?
        private let cover = UIView()
        private let button = UIButton(type: .system)
        private let detail = UILabel()
        private var observers: [NSObjectProtocol] = []
        private var inactive = UIApplication.shared.applicationState != .active
        init(account: AccountStore) {
            self.account = account
            super.init()
            cover.backgroundColor = UIColor(red: 0.035, green: 0.04, blue: 0.035, alpha: 1)
            cover.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            cover.accessibilityViewIsModal = true
            let title = UILabel()
            title.text = "COMBO FLOW"
            title.font = .systemFont(ofSize: 28, weight: .black)
            title.textColor = UIColor(red: 1, green: 0.85, blue: 0.15, alpha: 1)
            title.textAlignment = .center
            detail.text = "YOUR SPACE."
            detail.font = .systemFont(ofSize: 15, weight: .semibold)
            detail.textColor = .white
            detail.textAlignment = .center
            button.setTitle("Unlock Combo Flow", for: .normal)
            button.setImage(UIImage(systemName: "faceid"), for: .normal)
            button.tintColor = title.textColor
            button.titleLabel?.font = .systemFont(ofSize: 17, weight: .semibold)
            button.addTarget(self, action: #selector(unlock), for: .touchUpInside)
            button.heightAnchor.constraint(greaterThanOrEqualToConstant: 54).isActive = true
            let stack = UIStackView(arrangedSubviews: [title, detail, button])
            stack.axis = .vertical; stack.spacing = 24; stack.translatesAutoresizingMaskIntoConstraints = false
            cover.addSubview(stack)
            NSLayoutConstraint.activate([stack.centerXAnchor.constraint(equalTo: cover.centerXAnchor), stack.centerYAnchor.constraint(equalTo: cover.centerYAnchor), stack.leadingAnchor.constraint(greaterThanOrEqualTo: cover.leadingAnchor, constant: 24)])
            observers.append(NotificationCenter.default.addObserver(forName: UIApplication.willResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.inactive = true; self?.refresh() }
            })
            observers.append(NotificationCenter.default.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.account.lockIfNeeded(); self?.refresh() }
            })
            observers.append(NotificationCenter.default.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.inactive = false; self?.refresh() }
            })
        }
        func attach(to window: UIWindow?) { self.window = window; refresh() }
        func refresh() {
            guard let window else { return }
            if inactive || account.isLocked {
                cover.frame = window.bounds
                if cover.superview == nil { window.addSubview(cover) }
                window.bringSubviewToFront(cover)
                button.isHidden = !account.isLocked || inactive
            } else { cover.removeFromSuperview() }
        }
        @objc private func unlock() {
            button.isEnabled = false
            Task { @MainActor in
                let unlocked = await account.unlock()
                button.isEnabled = true
                detail.text = unlocked ? "YOUR SPACE." : "Use Face ID or your device passcode to continue."
                detail.numberOfLines = 2
                refresh()
            }
        }
        func detach() { cover.removeFromSuperview(); observers.forEach(NotificationCenter.default.removeObserver); observers = [] }
    }
}
