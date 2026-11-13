import SwiftUI
import AuthenticationServices
import StoreKit
import WebKit

enum LegalPage: String, Identifiable {
    case privacy, terms, support, safety
    var id: String { rawValue }
    var title: String { switch self { case .privacy: "Privacy policy"; case .terms: "Terms of use"; case .support: "Help & support"; case .safety: "Train safely" } }
}

struct SettingsView: View {
    @EnvironmentObject private var account: AccountStore
    @EnvironmentObject private var history: HistoryStore
    @EnvironmentObject private var subscriptions: SubscriptionStore
    @Binding var showPaywall: Bool
    @AppStorage("stance") private var stance = "Orthodox"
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
                    Eyebrow(text: "Your corner")
                    Text(account.account?.displayName.uppercased() ?? "MAKE IT\nYOUR OWN.").font(CF.display(34)).tracking(-1)
                    Text(account.isSignedIn ? "Your account. Your progress." : "Train as a guest. Sign in to keep a private cloud copy of your progress.").font(.caption).foregroundStyle(CF.muted)
                }.padding(.vertical, 14).listRowBackground(Color.clear)
                if !account.isSignedIn {
                    SignInWithAppleButton(.signIn, onRequest: account.prepareAppleRequest) { result in Task { await account.completeAppleSignIn(result) } }
                        .signInWithAppleButtonStyle(.white).frame(height: 48).disabled(!account.cloudAvailable || account.isBusy)
                    if !account.cloudAvailable { Text("Account connection is not configured in this development build. Guest training and local history are available.").font(.caption).foregroundStyle(CF.muted) }
                } else {
                    Toggle("Sync my progress", isOn: $account.cloudSyncEnabled)
                        .onChange(of: account.cloudSyncEnabled) { _, value in if value { Task { await account.sync(history) } } }
                    Text("When enabled, your account stores scores, cues, and session dates. Videos always stay on this iPhone.").font(.caption).foregroundStyle(CF.muted)
                    Button("Sync now") { Task { await account.sync(history) } }.disabled(!account.cloudSyncEnabled || account.isBusy)
                }
                if let error = account.errorMessage { Text(error).font(.caption).foregroundStyle(CF.yellow) }
            }
            Section("Your training") {
                Picker("Stance", selection: $stance) { Text("Orthodox").tag("Orthodox"); Text("Southpaw").tag("Southpaw") }
                Toggle("Mirror camera preview", isOn: $mirror)
                Toggle("Countdown haptics", isOn: $haptics)
                Toggle("Keep recordings on this iPhone", isOn: $keepVideo)
                Text("Recordings are off by default. Saved videos are private app files and are excluded from device backups.").font(.caption).foregroundStyle(CF.muted)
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
                if let message { Text(message).font(.caption).foregroundStyle(CF.yellow) }
            }
            Section("Membership") {
                Button { showPaywall = true } label: { HStack { Label(subscriptions.hasPro ? "Combo Flow Pro is active" : "Explore Combo Flow Pro", systemImage: "sparkle"); Spacer(); Image(systemName: "arrow.up.right") } }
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
                Text("Cancel your trial or subscription anytime here. To avoid the next charge, cancel at least 24 hours before the trial or billing period ends.").font(.caption).foregroundStyle(CF.muted)
                if let error = subscriptions.errorMessage { Text(error).font(.caption).foregroundStyle(CF.yellow) }
            }
            Section("In your corner") {
                ForEach([LegalPage.support, .safety, .privacy, .terms]) { page in Button(page.title) { legal = page } }
            }
            Section {
                HStack { FlowMark(size: 18); Text("COMBO FLOW").font(.system(size: 10, weight: .bold)).tracking(2); Spacer(); Text("1.0 · Build 1").font(.caption2).foregroundStyle(CF.muted) }
                Text("Built for the work you put in.").font(.caption).foregroundStyle(CF.muted)
            }.listRowBackground(Color.clear)
        }.scrollContentBackground(.hidden).background(CF.background).tint(CF.yellow).navigationTitle("You").navigationBarTitleDisplayMode(.inline)
        .onChange(of: account.account) { _, _ in export = nil; message = nil }
        .sheet(item: $legal) { LegalView(page: $0) }
        .confirmationDialog("Delete your account permanently?", isPresented: $confirmDeleteAccount, titleVisibility: .visible) {
            Button("Delete account and data", role: .destructive) { Task { if await account.deleteAccount(history: history) { message = "Your account was deleted." } } }
        } message: { Text("This removes your cloud account, training history, and local account recordings. An Apple subscription must be cancelled separately in Manage subscription.") }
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
                        supportEntry("Camera not working?", "Allow camera access in iPhone Settings → Combo Flow. Real camera training requires an iPhone; the simulator has no camera. No microphone access is needed.")
                        supportEntry("Getting no score?", "Step back until your hands, shoulders, and hips stay visible. Use even light, a stable phone, and slow movements. Unclear video is never given a made-up score.")
                        supportEntry("How does the free trial work?", "Eligible subscribers can try any Pro plan free for 7 days. After the trial, the selected weekly, monthly, or annual price renews automatically. Apple allows one introductory trial per subscription group; switching plans or reinstalling doesn't reset it.")
                        supportEntry("How do I cancel?", "Cancel anytime in You → Manage subscription, or iPhone Settings → your name → Subscriptions. To avoid a charge, cancel at least 24 hours before your trial or billing period ends. Deleting an account or app doesn't cancel an Apple subscription.")
                        supportEntry("Where is my video?", "Video is discarded after analysis unless you turn on Keep recordings. Saved recordings stay on this phone and can be replayed from the log. They don't sync.")
                        supportEntry("New phone?", "Sign in with the same Apple account and enable progress sync. Restore purchases to recover your membership. Only previously synced results can be restored.")
                        if let email, let url = URL(string: "mailto:\(email)?subject=Combo%20Flow%20support") { Link("Email support", destination: url).font(.headline) }
                        else { Text("The developer hasn't configured a support email for this build yet.").font(.caption).foregroundStyle(CF.muted) }
                        Text("Don't send recordings or sensitive information when reporting a problem. Include your iPhone model, iOS version, and a short description.").font(.caption).foregroundStyle(CF.muted)
                    } else if page == .safety {
                        supportEntry("Make room to move.", "Shadowbox without contact. Clear at least an arm's reach around you and put your phone on a stable surface.")
                        supportEntry("Control beats speed.", "Warm up, keep your joints soft, and start slowly. Stop for pain, dizziness, or shortness of breath. Ask a qualified professional if you are unsure whether this activity is suitable for you.")
                        supportEntry("Use a coach for technique.", "Illustrations and automated cues may be wrong. They cannot measure muscle activation, punch force, injury risk, or readiness for sparring. The app is not medical advice.")
                    } else {
                        Text(legalText).font(.system(size: 14)).lineSpacing(6).textSelection(.enabled)
                        if let url = configuredURL { Link("Read the published \(page.title.lowercased())", destination: url) }
                    }
                }.padding(24)
            }.background(CF.background).toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } } }
        }
    }
    private var legalText: String {
        if let url = Bundle.main.url(forResource: page.rawValue, withExtension: "txt", subdirectory: "Legal"), let text = try? String(contentsOf: url, encoding: .utf8) { return text }
        if page == .privacy { return "Your training video is processed on this iPhone. Video is never sent to our servers or an AI provider. It is deleted after analysis unless you choose to keep it. Local files are protected by iOS and excluded from backup.\n\nAn optional Apple account stores a name, account identifier, and email if shared. Optional cloud sync stores session dates, technique choices, visible movement estimates, and feedback. We do not use advertising, tracking, or sell your data. Face ID is managed by iOS; we never receive face or biometric data.\n\nYou can export or delete your history and delete your account in You. Apple processes purchases. Cloud features use Supabase.\n\nThis development build is awaiting the operator's legal name, support address, retention details, and final published policy. These must be completed before public release." }
        return "Combo Flow supports personal, non-contact movement practice. Demonstrations and feedback are estimates and can contain errors. They are not medical advice or a substitute for a qualified coach.\n\nEligible subscribers receive a 7-day free trial when the App Store confirms the offer. One introductory offer is available per Apple Account in the Combo Flow Pro subscription group. After the trial, subscriptions renew automatically: 1 week cap at US$10 per week, Monthly at US$15 per month, Annual at US$126 per year. Annual saves 30% versus twelve US$15 monthly payments. The App Store purchase sheet shows your local price and billing terms. Without an eligible trial, payment is charged on confirmation.\n\nCancel anytime through You → Manage subscription or your Apple Account. To avoid the next charge, cancel at least 24 hours before the trial or current billing period ends. Deleting your app or account does not cancel a subscription. Refund requests are handled by Apple.\n\nApple's standard Licensed Application End User License Agreement applies where selected in App Store Connect.\n\nThe operator's legal identity, support address, eligibility rules, and applicable consumer terms must be finalized before release."
    }
    private var configuredURL: URL? {
        let key = page == .privacy ? "PRIVACY_URL" : "TERMS_URL"
        guard let value = Bundle.main.object(forInfoDictionaryKey: key) as? String, value.hasPrefix("https://") else { return nil }; return URL(string: value)
    }
    private func supportEntry(_ title: String, _ body: String) -> some View {
        VStack(alignment: .leading, spacing: 8) { Text(title).font(.headline); Text(body).font(.subheadline).foregroundStyle(CF.muted).fixedSize(horizontal: false, vertical: true) }
    }
}
