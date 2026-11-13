import SwiftUI

@main
struct ComboFlowApp: App {
    @StateObject private var history = HistoryStore()
    @StateObject private var subscriptions = SubscriptionStore(observeTransactions: ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil)
    @StateObject private var account = AccountStore()
    var body: some Scene {
        WindowGroup {
            AppRootView()
                .environmentObject(history).environmentObject(subscriptions).environmentObject(account)
                .preferredColorScheme(.dark).tint(CF.yellow)
                .task {
                    history.setAccount(account.account)
                    // Hosted unit tests install their own StoreKit environment.
                    guard ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil else { return }
                    await subscriptions.load(); await account.restoreSession(); await account.sync(history)
                }
        }
    }
}

struct AppRootView: View {
    @EnvironmentObject private var account: AccountStore
    @EnvironmentObject private var history: HistoryStore
    @EnvironmentObject private var subscriptions: SubscriptionStore
    @Environment(\.scenePhase) private var phase
    @State private var tab = 0
    @State private var showPaywall = false
    var body: some View {
        ZStack {
            CF.background.ignoresSafeArea()
            TabView(selection: $tab) {
                NavigationStack { HomeView(showPaywall: $showPaywall) }
                    .tabItem { Label("Train", systemImage: "figure.boxing") }.tag(0)
                NavigationStack { HistoryView() }
                    .tabItem { Label("Log", systemImage: "chart.xyaxis.line") }.tag(1)
                NavigationStack { SettingsView(showPaywall: $showPaywall) }
                    .tabItem { Label("You", systemImage: "person.crop.circle") }.tag(2)
            }.tint(CF.yellow)
            if account.isLocked || phase != .active {
                CF.background.ignoresSafeArea()
                VStack(spacing: 24) {
                    FlowMark(size: 56)
                    Text("YOUR SPACE.").font(CF.display(32))
                    if account.isLocked {
                        PrimaryButton(title: "Unlock Combo Flow", icon: "faceid") { Task { await account.unlock() } }.padding(.horizontal, 32)
                    }
                }
            }
        }.background(PrivacyShield(account: account).frame(width: 0, height: 0))
        .sheet(isPresented: $showPaywall) { PaywallView() }
        .onChange(of: phase) { _, value in
            if value == .background { account.lockIfNeeded() }
            if value == .active && !account.isLocked && ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil {
                Task { await subscriptions.refreshEntitlements(); await account.sync(history) }
            }
        }
        .onChange(of: account.account) { _, value in history.setAccount(value); Task { await account.sync(history) } }
        .onChange(of: account.isLocked) { _, value in if !value { history.setAccount(account.account) } }
        .onAppear {
            #if DEBUG
            if ProcessInfo.processInfo.arguments.contains("--screen-log") { tab = 1 }
            if ProcessInfo.processInfo.arguments.contains("--screen-settings") { tab = 2 }
            if ProcessInfo.processInfo.arguments.contains("--screen-paywall") { showPaywall = true }
            #endif
        }
    }
}
