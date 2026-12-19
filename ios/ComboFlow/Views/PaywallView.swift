import SwiftUI
import StoreKit

struct PaywallView: View {
    @EnvironmentObject private var store: SubscriptionStore
    @EnvironmentObject private var account: AccountStore
    @Environment(\.dismiss) private var dismiss
    @State private var selected = "combo.flow.annual"
    @State private var legal: LegalPage?
    private let plans: [(id: String, title: String, fallback: String, period: String)] = [
        ("combo.flow.annual", "Annual", "$252.00", "year"),
        ("combo.flow.monthly", "Monthly", "$30.00", "month"),
        ("combo.flow.weekly", "Weekly", "$15.00", "week")
    ]
    private var selectedProduct: Product? { store.products.first { $0.id == selected } }
    private var canOfferPro: Bool { account.cloudAvailable || AdPolicy.unitID != nil }
    private var selectedHasFreeTrial: Bool { store.hasFreeTrial(for: selected) }
    private var selectedPlan: (id: String, title: String, fallback: String, period: String) { plans.first { $0.id == selected } ?? plans[0] }
    private var purchaseTitle: String {
        if store.isLoading { return "Connecting to App Store…" }
        return selectedHasFreeTrial ? "Start 7-day free trial" : "Continue with \(selectedPlan.title)"
    }
    private var savings: String? {
        guard let annual = store.product("combo.flow.annual"), let monthly = store.product("combo.flow.monthly"), monthly.price > 0 else { return store.products.isEmpty ? "Save 30%*" : nil }
        let percentage = (1 - NSDecimalNumber(decimal: annual.price / (monthly.price * 12)).doubleValue) * 100
        return percentage > 0 ? "Save \(Int(percentage.rounded()))%" : nil
    }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                HStack {
                    FlowMark()
                    Text("Combo Flow Pro").font(.title3.bold())
                    Spacer()
                    CloseButton { dismiss() }
                }
                Text("Camera Coach with Flo").font(CF.display(36))
                VStack(alignment: .leading, spacing: 12) {
                    benefit("waveform", "Hear live AI tips as you move")
                    benefit("checkmark.circle", "Remove ads throughout the app")
                }
                Text("Exercises, on-device camera review and your progress log stay free.")
                    .font(.body).foregroundStyle(CF.muted)
                if account.cloudAvailable {
                    Text("Camera Coach requires Sign in with Apple and internet access. You choose whether to share video and microphone audio with OpenAI for each set.")
                        .font(.subheadline).foregroundStyle(CF.muted)
                } else if canOfferPro {
                    Text("Camera Coach is unavailable in this build. Pro can still remove ads.")
                        .font(.headline).foregroundStyle(CF.accent)
                } else {
                    Text("Camera Coach and ads are off in this build. New subscriptions are unavailable.")
                        .font(.headline).foregroundStyle(CF.accent)
                }
                VStack(spacing: 12) {
                    ForEach(plans, id: \.id) { plan in
                        Button { selected = plan.id } label: {
                            HStack(alignment: .top, spacing: 14) {
                                Image(systemName: selected == plan.id ? "largecircle.fill.circle" : "circle")
                                    .font(.title2).foregroundStyle(selected == plan.id ? CF.accent : CF.muted)
                                VStack(alignment: .leading, spacing: 8) {
                                    HStack {
                                        Text(plan.title).font(.title3.bold())
                                        Spacer(minLength: 4)
                                        if plan.id.hasSuffix("annual"), let savings {
                                            Text(savings).font(.subheadline.bold()).padding(.horizontal, 10).padding(.vertical, 6)
                                                .background(CF.accent, in: Capsule()).foregroundStyle(CF.onAccent)
                                        }
                                    }
                                    Text("\(store.product(plan.id)?.displayPrice ?? (store.products.isEmpty ? plan.fallback : "Unavailable")) / \(plan.period)")
                                        .font(.title3.weight(.semibold))
                                    if store.hasFreeTrial(for: plan.id) {
                                        Text("7 days free, then the price above").font(.body).foregroundStyle(CF.accent)
                                    }
                                    Text("Renews every \(plan.period)").font(.subheadline).foregroundStyle(CF.muted)
                                }
                            }.padding(20).frame(maxWidth: .infinity, alignment: .leading)
                                .background(selected == plan.id ? CF.surfaceTint : CF.surface, in: RoundedRectangle(cornerRadius: 20))
                                .overlay(RoundedRectangle(cornerRadius: 20).stroke(selected == plan.id ? CF.accent : CF.line, lineWidth: selected == plan.id ? 2 : 1))
                        }.buttonStyle(.plain).disabled(!store.products.isEmpty && store.product(plan.id) == nil)
                            .accessibilityValue(selected == plan.id ? "Selected" : "Not selected")
                    }
                }
                if store.hasPro || !canOfferPro {
                    PrimaryButton(title: "Continue exercising", icon: "checkmark") { dismiss() }
                } else {
                    if let product = selectedProduct {
                        Text(selectedHasFreeTrial ? "7 days free, then \(product.displayPrice) / \(selectedPlan.period)." : "\(product.displayPrice) / \(selectedPlan.period). Billed on confirmation.")
                            .font(.body.weight(.semibold)).accessibilityIdentifier("paywall.billingSummary")
                    }
                    PrimaryButton(title: purchaseTitle, icon: "arrow.right") {
                        if let product = selectedProduct {
                            let expectsTrial = selectedHasFreeTrial
                            Task {
                                await store.purchase(product, expectingFreeTrial: expectsTrial, accountID: account.account?.cloudUserID)
                                if store.hasPro { dismiss() }
                            }
                        }
                    }.disabled(selectedProduct == nil || store.isLoading).opacity(selectedProduct == nil ? 0.55 : 1).accessibilityIdentifier("paywall.subscribe")
                    Text("Cancel anytime in You → Manage subscription.").font(.body).foregroundStyle(CF.muted)
                    if selectedHasFreeTrial {
                        Text("To avoid a charge, cancel at least 24 hours before your trial ends. One free trial per Apple Account in this subscription group.")
                            .font(.subheadline).foregroundStyle(CF.muted).fixedSize(horizontal: false, vertical: true)
                    }
                }
                if let error = store.errorMessage { Text(error).font(.body).foregroundStyle(CF.accent) }
                if store.products.isEmpty {
                    Text("Preview prices in USD. A 7-day free trial is planned on every plan for eligible subscribers. The App Store must confirm the offer and your eligibility before purchase. No payment can be made here yet.")
                        .font(.subheadline).foregroundStyle(CF.muted)
                    Button("Retry App Store connection") { Task { await store.load() } }.font(.body.bold()).frame(minHeight: 48)
                }
                Text("If your purchase includes a free trial, payment begins after the trial unless cancelled. Otherwise, payment is charged to your Apple Account on confirmation. All plans renew automatically. Cancel at least 24 hours before the trial or current billing period ends to avoid the next charge. The Weekly plan renews weekly after any trial. Deleting the app or your account does not cancel a subscription.")
                    .font(.subheadline).foregroundStyle(CF.muted).fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("paywall.billingTerms")
                if store.products.isEmpty {
                    Text("*Annual saves $108 against 12 monthly payments: $252 instead of $360 USD.").font(.subheadline).foregroundStyle(CF.muted)
                }
                VStack(spacing: 4) {
                    Button("Restore purchases") { Task { await store.restore() } }.disabled(store.isLoading).frame(maxWidth: .infinity, minHeight: 48)
                    HStack(spacing: 24) {
                        Button("Terms") { legal = .terms }.frame(maxWidth: .infinity, minHeight: 48)
                        Button("Privacy") { legal = .privacy }.frame(maxWidth: .infinity, minHeight: 48)
                    }
                    Button(store.hasPro ? "Done" : "Keep practicing for free") { dismiss() }.frame(maxWidth: .infinity, minHeight: 48)
                }.font(.body).foregroundStyle(CF.muted)
            }.padding(24)
        }.background(CF.background).task { await store.load(); if !store.products.isEmpty && selectedProduct == nil { selected = store.products[0].id } }
        .sheet(item: $legal) { LegalView(page: $0) }
    }
    private func benefit(_ icon: String, _ text: String) -> some View {
        Label(text, systemImage: icon).font(.body).foregroundStyle(CF.ink).labelStyle(.titleAndIcon)
    }
}
