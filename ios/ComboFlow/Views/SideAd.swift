import SwiftUI
import GoogleMobileAds
import UserMessagingPlatform

enum AdPolicy {
    static func mayLoad(checked: Bool, hasPro: Bool, consent: Bool) -> Bool {
        checked && !hasPro && consent
    }

    static var unitID: String? {
        let demo = "ca-app-pub-3940256099942544/3986624511"
        #if DEBUG
        // A developer device must never generate paid impressions.
        return demo
        #else
        guard let id = Bundle.main.object(forInfoDictionaryKey: "ADMOB_NATIVE_UNIT_ID") as? String,
              let app = Bundle.main.object(forInfoDictionaryKey: "GADApplicationIdentifier") as? String,
              id.hasPrefix("ca-app-pub-"), id.contains("/"), id != demo,
              app.hasPrefix("ca-app-pub-"), !app.hasPrefix("ca-app-pub-3940256099942544") else { return nil }
        return id
        #endif
    }
}

/// Resolve StoreKit before contacting the advertising or consent services.
@MainActor final class AdConsent: ObservableObject {
    @Published private(set) var allowed = false
    @Published private(set) var needsOptions = false
    private var updating = false
    private var started = false

    func prepare(for subscriptions: SubscriptionStore) async {
        guard AdPolicy.unitID != nil, subscriptions.hasCheckedEntitlements, !subscriptions.hasPro,
              !updating, !allowed else { return }
        updating = true
        defer { updating = false }
        let info = ConsentInformation.shared
        do {
            try await info.requestConsentInfoUpdate(with: RequestParameters())
            needsOptions = info.privacyOptionsRequirementStatus == .required
            guard !Task.isCancelled, !subscriptions.hasPro else { return }
            try await ConsentForm.loadAndPresentIfRequired(from: nil)
        } catch {
            // Keep practice available when the consent service is offline.
            needsOptions = info.privacyOptionsRequirementStatus == .required
            return
        }
        guard !Task.isCancelled, !subscriptions.hasPro, info.canRequestAds else { return }
        if !started {
            let configuration = MobileAds.shared.requestConfiguration
            configuration.publisherPrivacyPersonalizationState = .disabled
            configuration.setPublisherFirstPartyIDEnabled(false)
            configuration.coarseLocationCollectionEnabled = false
            configuration.maxAdContentRating = .general
            _ = await MobileAds.shared.start()
            started = true
        }
        allowed = !subscriptions.hasPro && info.canRequestAds
    }

    func showPrivacyOptions() async throws {
        allowed = false
        defer {
            needsOptions = ConsentInformation.shared.privacyOptionsRequirementStatus == .required
            allowed = started && ConsentInformation.shared.canRequestAds
        }
        try await ConsentForm.presentPrivacyOptionsForm(from: nil)
    }
}

struct AdPrivacyOptions: View {
    @EnvironmentObject private var consent: AdConsent
    @EnvironmentObject private var subscriptions: SubscriptionStore
    @State private var failed = false

    var body: some View {
        if consent.allowed && !subscriptions.hasPro {
            Text("Ads are non-personalized. Google may use general information such as your device type. To report an ad, open its AdChoices menu.")
                .font(.subheadline).foregroundStyle(CF.muted)
        }
        if consent.needsOptions {
            Button("Ad privacy choices") {
                Task {
                    do { try await consent.showPrivacyOptions() }
                    catch { failed = true }
                }
            }
            .alert("Couldn’t open ad privacy choices", isPresented: $failed) {
                Button("OK", role: .cancel) {}
            } message: { Text("Check your connection and try again.") }
        }
    }
}

@MainActor private final class SideAdLoader: NSObject, ObservableObject, NativeAdLoaderDelegate {
    @Published private(set) var ad: NativeAd?
    private var loader: AdLoader?

    func load() {
        guard let unit = AdPolicy.unitID, loader == nil, ad == nil,
              ConsentInformation.shared.canRequestAds else { return }
        let loader = AdLoader(adUnitID: unit, rootViewController: nil, adTypes: [.native], options: nil)
        self.loader = loader
        loader.delegate = self
        // No exercise, account, subscription or recording data goes into this request.
        loader.load(Request())
    }

    func clear() {
        loader?.delegate = nil
        loader = nil
        ad = nil
    }

    func adLoader(_ adLoader: AdLoader, didReceive nativeAd: NativeAd) {
        guard adLoader === loader else { return }
        loader = nil
        // This narrow layout is for static ads only.
        guard !nativeAd.mediaContent.hasVideoContent, nativeAd.headline != nil,
              nativeAd.callToAction != nil else { return }
        ad = nativeAd
    }

    func adLoader(_ adLoader: AdLoader, didFailToReceiveAdWithError error: Error) {
        if loader === adLoader { clear() }
    }
}

/// A single side placement. No slot or empty space remains on Pro or when an ad cannot load.
struct SideAdRow<Content: View>: View {
    @EnvironmentObject private var subscriptions: SubscriptionStore
    @EnvironmentObject private var account: AccountStore
    @EnvironmentObject private var consent: AdConsent
    @Environment(\.dynamicTypeSize) private var typeSize
    @StateObject private var loader = SideAdLoader()
    var leading = false
    @ViewBuilder var content: (Bool) -> Content

    private var eligible: Bool {
        !account.isLocked && AdPolicy.mayLoad(checked: subscriptions.hasCheckedEntitlements,
                         hasPro: subscriptions.hasPro, consent: consent.allowed)
    }

    var body: some View {
        let ad = eligible ? loader.ad : nil
        let stacked = typeSize >= .xxLarge
        let layout = stacked ? AnyLayout(VStackLayout(spacing: 18)) : AnyLayout(HStackLayout(spacing: 18))
        layout {
            if let ad, leading && !stacked { placement(ad) }
            content(ad != nil && !stacked)
            if let ad, !leading || stacked { placement(ad) }
        }
        .task(id: subscriptions.hasCheckedEntitlements && !subscriptions.hasPro && !account.isLocked) {
            if !account.isLocked { await consent.prepare(for: subscriptions) }
        }
        .task(id: eligible) {
            if eligible { loader.load() } else { loader.clear() }
        }
        .onDisappear { loader.clear() }
    }

    private func placement(_ ad: NativeAd) -> some View {
        NativeSideAd(ad: ad)
            .frame(width: typeSize >= .xxLarge ? 230 : 140)
            .background(Color.white, in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(CF.line).allowsHitTesting(false))
    }
}

private struct NativeSideAd: UIViewRepresentable {
    let ad: NativeAd

    func makeUIView(context: Context) -> NativeAdView {
        let view = NativeAdView()
        view.accessibilityIdentifier = "advertising.native"
        let badge = UILabel()
        badge.text = "Ad"
        badge.font = .systemFont(ofSize: 13, weight: .bold)
        badge.textColor = .darkGray
        badge.textAlignment = .center
        badge.layer.borderWidth = 1
        badge.layer.borderColor = UIColor.lightGray.cgColor
        badge.layer.cornerRadius = 4
        let image = UIImageView()
        image.contentMode = .scaleAspectFit
        image.layer.cornerRadius = 10
        image.clipsToBounds = true
        let headline = UILabel()
        headline.font = .systemFont(ofSize: 16, weight: .semibold)
        headline.textColor = .black
        headline.textAlignment = .center
        headline.numberOfLines = 0
        let action = UILabel()
        action.font = .systemFont(ofSize: 15, weight: .semibold)
        action.textColor = .white
        action.backgroundColor = UIColor(red: 0.17, green: 0.27, blue: 0.46, alpha: 1)
        action.layer.cornerRadius = 9
        action.clipsToBounds = true
        action.numberOfLines = 0
        action.textAlignment = .center
        action.isUserInteractionEnabled = false

        // Keep the top-right corner clear for Google's AdChoices disclosure and reporting menu.
        let stack = UIStackView(arrangedSubviews: [image, headline, action])
        stack.axis = .vertical
        stack.spacing = 10
        for item in [badge, stack] {
            item.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(item)
        }
        NSLayoutConstraint.activate([
            badge.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 10),
            badge.topAnchor.constraint(equalTo: view.topAnchor, constant: 10),
            badge.widthAnchor.constraint(equalToConstant: 32),
            badge.heightAnchor.constraint(equalToConstant: 21),
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 10),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -10),
            stack.topAnchor.constraint(equalTo: badge.bottomAnchor, constant: 10),
            stack.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -10),
            image.heightAnchor.constraint(equalToConstant: 58),
            action.heightAnchor.constraint(greaterThanOrEqualToConstant: 44)
        ])
        view.headlineView = headline
        view.iconView = image
        view.callToActionView = action
        return view
    }

    func updateUIView(_ view: NativeAdView, context: Context) {
        guard view.nativeAd !== ad else { return }
        (view.headlineView as? UILabel)?.text = ad.headline
        (view.iconView as? UIImageView)?.image = ad.icon?.image
        view.iconView?.isHidden = ad.icon?.image == nil
        (view.callToActionView as? UILabel)?.text = ad.callToAction
        view.nativeAd = ad
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: NativeAdView, context: Context) -> CGSize? {
        guard let width = proposal.width else { return nil }
        return uiView.systemLayoutSizeFitting(CGSize(width: width, height: 0),
            withHorizontalFittingPriority: .required, verticalFittingPriority: .fittingSizeLevel)
    }

    static func dismantleUIView(_ view: NativeAdView, coordinator: ()) {
        view.nativeAd = nil
    }
}
