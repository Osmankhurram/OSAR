import SwiftUI
import AuthenticationServices
import StoreKit
import WebKit

enum LegalPage: String, Identifiable {
    case privacy, terms, support, safety
    var id: String { rawValue }
    var title: String { switch self { case .privacy: "Privacy policy"; case .terms: "Terms of use"; case .support: "Help & support"; case .safety: "Exercise safely" } }
}

struct SettingsView: View {
    @EnvironmentObject private var account: AccountStore
    @EnvironmentObject private var history: HistoryStore
    @EnvironmentObject private var subscriptions: SubscriptionStore
    @Binding var showPaywall: Bool
    @AppStorage("keepVideo") private var keepVideo = false
    @AppStorage("mirrorCamera") private var mirror = true
    @AppStorage("haptics") private var haptics = true
    @State private var legal: LegalPage?
    @State private var export: URL?
    @State private var confirmDeleteAccount = false
    @State private var confirmDeleteHistory = false
    @State private var confirmDeleteVideos = false
    @State private var message: String?
    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    Eyebrow(text: "Your preferences")
                    Text(account.account?.displayName ?? "Make yourself\nat home.").font(CF.display(34)).tracking(-1)
                    Text(account.isSignedIn ? "Your account. Your progress." : "Exercise as a guest. Sign in to keep a private cloud copy of your progress.").font(.subheadline).foregroundStyle(CF.muted)
                }.padding(.vertical, 14).listRowBackground(Color.clear)
                if !account.isSignedIn {
                    SignInWithAppleButton(.signIn, onRequest: account.prepareAppleRequest) { result in Task { await account.completeAppleSignIn(result) } }
                        .signInWithAppleButtonStyle(.black).frame(height: 56).disabled(!account.cloudAvailable || account.isBusy)
                    if !account.cloudAvailable { Text("Account connection is not configured in this development build. Guest exercise and local history are available.").font(.subheadline).foregroundStyle(CF.muted) }
                } else {
                    Toggle("Sync my progress", isOn: $account.cloudSyncEnabled)
                        .onChange(of: account.cloudSyncEnabled) { _, value in if value { Task { await account.sync(history) } } }
                    Text("When enabled, your account stores scores, cues, and session dates. History sync never sends your videos.").font(.subheadline).foregroundStyle(CF.muted)
                    Button("Sync now") { Task { await account.sync(history) } }.disabled(!account.cloudSyncEnabled || account.isBusy)
                }
                if let error = account.errorMessage { Text(error).font(.subheadline).foregroundStyle(CF.accent) }
            }
            Section("Your exercise") {
                Toggle("Mirror camera preview", isOn: $mirror)
                Toggle("Countdown haptics", isOn: $haptics)
                Toggle("Keep recordings on this iPhone", isOn: $keepVideo)
                Text("The app discards silent video after review unless you keep it and save the set. Saved videos stay on this device.").font(.subheadline).foregroundStyle(CF.muted)
            }
            Section("Camera Coach") {
                Text("With Pro, turn on Camera Coach with Flo before a set for spoken AI tips. You choose when to share live video and microphone audio with OpenAI. You can stop sharing at any time.")
                Text("Camera Coach needs Sign in with Apple and internet access. Flo can miss movements and cannot assess your safety.").font(.subheadline).foregroundStyle(CF.muted)
            }
            Section("Privacy & security") {
                Toggle("Face ID / device passcode lock", isOn: Binding(get: { account.biometricsEnabled }, set: { value in Task { if value { await account.enableBiometrics() } else if await account.unlock() { account.biometricsEnabled = false } } }))
                Button("Export my training data", systemImage: "square.and.arrow.up") {
                    do { export = try history.exportURL() } catch { message = "Export couldn't be created. Please try again." }
                }
                if let export { ShareLink("Share data export", item: export) }
                Button("Delete videos on this iPhone", role: .destructive) { confirmDeleteVideos = true }.disabled(!history.hasLocalRecordings)
                Button("Delete training history", role: .destructive) { confirmDeleteHistory = true }.disabled((history.results.isEmpty && history.errorMessage == nil) || account.isBusy)
                if account.isSignedIn {
                    Button("Sign out") { Task { await account.signOut() } }.disabled(account.isBusy)
                    Button("Delete my account", role: .destructive) { confirmDeleteAccount = true }.disabled(account.isBusy)
                }
                if let message { Text(message).font(.subheadline).foregroundStyle(CF.accent) }
                AdPrivacyOptions()
            }
            Section("Membership") {
                Button { showPaywall = true } label: { HStack { Label(subscriptions.hasPro ? "Combo Flow Pro is active" : "Explore Combo Flow Pro", systemImage: "sparkle"); Spacer(); Image(systemName: "arrow.up.right") } }
                Text("Pro includes Camera Coach and removes ads. You can always practice and review sets on this iPhone for free.")
                    .font(.subheadline).foregroundStyle(CF.muted)
                Button("Restore purchases") { Task { await subscriptions.restore() } }
                Button("Manage subscription") { Task {
                    guard let scene = UIApplication.shared.connectedScenes.first(where: { $0.activationState == .foregroundActive }) as? UIWindowScene else {
                        subscriptions.errorMessage = "Open iPhone Settings → your name → Subscriptions to manage or cancel your plan."
                        return
                    }
                    do {
                        try await AppStore.showManageSubscriptions(in: scene)
                        await subscriptions.refreshEntitlements()
                    } catch { subscriptions.errorMessage = "Couldn't open subscription settings. Open iPhone Settings → your name → Subscriptions to manage or cancel your plan." }
                } }
                Text("Cancel your trial or subscription anytime here. To avoid the next charge, cancel at least 24 hours before the trial or billing period ends.").font(.subheadline).foregroundStyle(CF.muted)
                if let error = subscriptions.errorMessage { Text(error).font(.subheadline).foregroundStyle(CF.accent) }
            }
            Section("Help & information") {
                ForEach([LegalPage.support, .safety, .privacy, .terms]) { page in Button(page.title) { legal = page } }
            }
            Section {
                HStack { FlowMark(size: 18); Text("COMBO FLOW").font(.subheadline.bold()).tracking(2); Spacer(); Text("1.0 · Build 1").font(.subheadline).foregroundStyle(CF.muted) }
                Text("Move well. Every day.").font(.subheadline).foregroundStyle(CF.muted)
            }.listRowBackground(Color.clear)
        }.environment(\.defaultMinListRowHeight, 56).scrollContentBackground(.hidden).background(CF.background).tint(CF.accent).navigationTitle("You").navigationBarTitleDisplayMode(.inline)
        .onChange(of: account.account) { _, _ in export = nil; message = nil }
        .sheet(item: $legal) { LegalView(page: $0) }
        .confirmationDialog("Delete your account permanently?", isPresented: $confirmDeleteAccount, titleVisibility: .visible) {
            Button("Delete account and data", role: .destructive) { Task { if await account.deleteAccount(history: history) { message = "Your account was deleted." } } }
        } message: { Text("This deletes your account, its history and recordings. If you bought Pro while signed in, you may need support to use Camera Coach with a new account. Cancel Apple billing separately in Manage subscription.") }
        .confirmationDialog("Delete local training videos?", isPresented: $confirmDeleteVideos, titleVisibility: .visible) {
            Button("Delete videos on this iPhone", role: .destructive) {
                if history.deleteRecordings() { message = "Local videos deleted. Your scores and cloud history were kept." }
                else { message = history.errorMessage ?? "Video cleanup couldn't finish. Please retry." }
            }
        } message: { Text("This permanently removes saved videos for the current account or guest profile from this iPhone. Your scores, cues, and cloud history stay. No internet connection is needed.") }
        .confirmationDialog("Delete all training history?", isPresented: $confirmDeleteHistory, titleVisibility: .visible) {
            Button("Delete history and recordings", role: .destructive) { Task {
                do {
                    if account.isSignedIn { try await CloudService.shared.deleteAllResults() }
                    if history.deleteAll() { message = "Training history deleted."; export = nil }
                    else { message = history.errorMessage ?? "Local deletion couldn't finish. Please retry." }
                } catch { message = "Cloud deletion couldn't complete. Please reconnect and try again." }
            } }
        } message: { Text("Your saved sessions and recordings will be permanently removed. This cannot be undone.") }
    }
}

struct LegalView: View {
    let page: LegalPage
    @Environment(\.dismiss) private var dismiss
    private var email: String? {
        guard let value = Bundle.main.object(forInfoDictionaryKey: "SUPPORT_EMAIL") as? String, value.contains("@"), !value.contains("$(") else { return nil }; return value
    }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Text(page.title.uppercased()).font(CF.display(30))
                    if page == .support {
                        supportEntry(
                            "How do I change the demonstration?",
                            "Tap Flo to hide or show the controls. Drag to rotate the view. Tap the magnifying glass to zoom. "
                                + "Tap the sliders to change the speed or watch the full movement."
                        )
                        supportEntry("Camera not working?", "Allow camera access in iPhone Settings → Combo Flow. Use a physical iPhone to record. Only live coaching needs microphone access.")
                        supportEntry("Getting no score?", "Step back until your whole body, including your feet, stays visible. Use even light, a stable phone, and slow movements. Unclear video is never given a made-up score.")
                        supportEntry("What’s free?", "Watch any exercise, practice as often as you like, review your movement on your iPhone and keep a progress log. No account or payment is required. Only development builds may show free users test ads.")
                        supportEntry("What does Pro include?", "Pro removes ads and unlocks Camera Coach with Flo. Sign in with Apple and opt in before each set for live spoken feedback. You can also practice with the microphone off.")
                        supportEntry("How does the subscription trial work?", "Eligible subscribers can try any Pro plan free for 7 days. After the trial, the selected weekly, monthly, or annual price renews automatically. Apple allows one introductory trial per subscription group; switching plans or reinstalling doesn't reset it.")
                        supportEntry("How do I cancel?", "Cancel anytime in You → Manage subscription, or iPhone Settings → your name → Subscriptions. To avoid a charge, cancel at least 24 hours before your trial or billing period ends. Deleting an account or app doesn't cancel an Apple subscription.")
                        supportEntry("Where is my video?", "Video is discarded after analysis unless you turn on Keep recordings. Saved recordings stay on this phone and can be replayed from the log. They don't sync.")
                        supportEntry("New phone?", "Sign in with the same Apple account and enable progress sync. Restore purchases to recover your membership. Only previously synced results can be restored.")
                        if let email, let url = URL(string: "mailto:\(email)?subject=Combo%20Flow%20support") { Link("Email support", destination: url).font(.headline) }
                        else { Text("The developer hasn't configured a support email for this build yet.").font(.subheadline).foregroundStyle(CF.muted) }
                        Text("Don't send recordings or sensitive information when reporting a problem. Include your iPhone model, iOS version, and a short description.").font(.subheadline).foregroundStyle(CF.muted)
                    } else if page == .safety {
                        supportEntry("Make room to move.", "Clear your floor and put your phone on a stable surface. Keep a wall or stable surface within reach if you need support. For chair exercises, use a sturdy chair without wheels.")
                        supportEntry("Take your time.", "Warm up, keep your joints soft, and start slowly. Stop for pain, dizziness, or shortness of breath. Ask a qualified professional if you are unsure whether this activity is suitable for you.")
                        supportEntry("Get personal guidance when needed.", "Animations and AI feedback are movement guides and can be wrong. They cannot assess your fall risk, diagnose a condition, or decide which exercises are suitable for you. A qualified professional can help you adapt your activity.")
                    } else {
                        Text(legalText).font(.body).lineSpacing(6).textSelection(.enabled)
                        if let url = configuredURL { Link("Read the published \(page.title.lowercased())", destination: url) }
                    }
                }.padding(24)
            }.background(CF.background).toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } } }
        }
    }
    private var legalText: String {
        if let url = Bundle.main.url(forResource: page.rawValue, withExtension: "txt", subdirectory: "Legal"), let text = try? String(contentsOf: url, encoding: .utf8) { return text }
        if page == .privacy { return "This iPhone reviews and discards your silent recording unless you keep and save it. With your permission for a set, OpenAI receives live camera video, microphone audio and exercise context for AI coaching. For Camera Coach, Supabase checks a signed transaction with Apple, handles connection setup and limits session starts. Until deletion, your account is linked to the purchase environment and a hash of the original transaction ID. Apple receives your account ID if you buy Pro while signed in. OpenAI may retain safety logs, normally for up to 30 days. Local files are protected by iOS and excluded from backup.\n\nAn optional Apple account stores a name, account identifier, and email if shared. Optional cloud sync stores session dates, technique choices, visible movement estimates, and feedback. Face ID is managed by iOS. We never receive face or biometric data from Face ID.\n\nOnly development builds may show non-personalized Google AdMob test ads to free users. Google may process device, network and ad interaction data. We send no account, camera, microphone or training data to the ad service. Pro removes ads. Where available, manage ad privacy choices in You.\n\nYou can export or delete your history and delete your account in You. Apple processes purchases. Cloud features use Supabase.\n\nThis development build is awaiting the operator's legal name, support address, retention details, and final published policy. These must be completed before public release." }
        return "Combo Flow supports gentle standing and chair exercises for older adults. Demonstrations and feedback are estimates and can contain errors. They are not medical advice or a substitute for a qualified professional.\n\nDemonstrations, on-device exercise review and local history are free. Practice as often as you like. Only development builds may show free users test ads. Combo Flow Pro removes ads and includes Camera Coach. Live coaching requires Sign in with Apple, an internet connection and permission to share camera video and microphone audio with OpenAI for each set.\n\nEligible subscribers receive a 7-day free trial when the App Store confirms the offer. One introductory offer is available per Apple Account in the Combo Flow Pro subscription group. After the trial, subscriptions renew automatically at US$15 per week, US$30 per month or US$252 per year. Annual saves 30% versus twelve US$30 monthly payments. The App Store purchase sheet shows your local price and billing terms. Without an eligible trial, payment is charged on confirmation.\n\nCancel anytime through You → Manage subscription or your Apple Account. To avoid the next charge, cancel at least 24 hours before the trial or current billing period ends. Deleting your app or account does not cancel a subscription. Refund requests are handled by Apple.\n\nApple's standard Licensed Application End User License Agreement applies where selected in App Store Connect.\n\nThe operator's legal identity, support address, eligibility rules, and applicable consumer terms must be finalized before release."
    }
    private var configuredURL: URL? {
        let key = page == .privacy ? "PRIVACY_URL" : "TERMS_URL"
        guard let value = Bundle.main.object(forInfoDictionaryKey: key) as? String, value.hasPrefix("https://") else { return nil }; return URL(string: value)
    }
    private func supportEntry(_ title: String, _ body: String) -> some View {
        VStack(alignment: .leading, spacing: 8) { Text(title).font(.headline); Text(body).font(.subheadline).foregroundStyle(CF.muted).fixedSize(horizontal: false, vertical: true) }
    }
}
