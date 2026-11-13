import SwiftUI
import StoreKit

struct PaywallView: View {
    @EnvironmentObject private var store: SubscriptionStore
    @Environment(\.dismiss) private var dismiss
    @State private var selected = "combo.flow.annual"
    @State private var legal: LegalPage?
    private let plans: [(id: String, title: String, fallback: String, period: String)] = [
        ("combo.flow.annual", "Annual", "$126.00", "year"),
        ("combo.flow.monthly", "Monthly", "$15.00", "month"),
        ("combo.flow.weekly", "1 week cap", "$10.00", "week")
    ]
    private var selectedProduct: Product? { store.products.first { $0.id == selected } }
    private var savings: String? {
        guard let annual = store.products.first(where: { $0.id == "combo.flow.annual" }), let monthly = store.products.first(where: { $0.id == "combo.flow.monthly" }), monthly.price > 0 else { return store.products.isEmpty ? "30% SAVED*" : nil }
        let percentage = (1 - NSDecimalNumber(decimal: annual.price / (monthly.price * 12)).doubleValue) * 100
        return percentage > 0 ? "\(Int(percentage.rounded()))% SAVED" : nil
    }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 23) {
                HStack { HStack(spacing: 8) { FlowMark(); Text("COMBO FLOW PRO").font(.system(size: 12, weight: .heavy)).tracking(1.5) }; Spacer(); CloseButton { dismiss() } }
                Text("YOUR NEXT\nLEVEL IS YOU.").font(CF.display(41)).tracking(-1.7).lineSpacing(-3)
                Text("A little more focus. A lot more flow.").font(.subheadline).foregroundStyle(CF.muted)
                HStack(alignment: .top, spacing: 18) {
                    benefit("figure.boxing", "Every\ntechnique")
                    benefit("viewfinder", "Movement\nfeedback")
                    benefit("chart.xyaxis.line", "Your personal\nprogress log")
                }.padding(.vertical, 8)
                VStack(spacing: 11) {
                    ForEach(plans, id: \.id) { plan in
                        Button { selected = plan.id } label: {
                            HStack(spacing: 12) {
                                Image(systemName: selected == plan.id ? "largecircle.fill.circle" : "circle").font(.title3).foregroundStyle(selected == plan.id ? CF.yellow : CF.muted)
                                VStack(alignment: .leading, spacing: 6) {
                                    HStack { Text(plan.title).font(.subheadline.bold()); if plan.id.hasSuffix("annual"), let savings { Text(savings).font(.system(size: 8, weight: .heavy)).padding(.horizontal, 7).padding(.vertical, 5).background(CF.yellow, in: Capsule()).foregroundStyle(CF.background) } }
                                    Text("Renews every \(plan.period)").font(.system(size: 10)).foregroundStyle(CF.muted)
                                }
                                Spacer()
                                VStack(alignment: .trailing, spacing: 4) {
                                    Text(store.products.first(where: { $0.id == plan.id })?.displayPrice ?? (store.products.isEmpty ? plan.fallback : "Unavailable")).font(.system(size: 19, weight: .bold))
                                    Text("/ \(plan.period)").font(.system(size: 10)).foregroundStyle(CF.muted)
                                }
                            }.padding(18).background(selected == plan.id ? CF.yellow.opacity(0.06) : CF.surface, in: RoundedRectangle(cornerRadius: 20))
                                .overlay(RoundedRectangle(cornerRadius: 20).stroke(selected == plan.id ? CF.yellow : CF.line, lineWidth: selected == plan.id ? 1.5 : 1))
                        }.buttonStyle(.plain).disabled(!store.products.isEmpty && store.product(plan.id) == nil)
                    }
                }
                if store.hasPro {
                    PrimaryButton(title: "You're ready to flow", icon: "checkmark") { dismiss() }
                } else {
                    PrimaryButton(title: store.isLoading ? "Connecting to App Store…" : "Continue with \(plans.first(where: { $0.id == selected })?.title ?? "Annual")", icon: "arrow.right") {
                        if let product = selectedProduct { Task { await store.purchase(product); if store.hasPro { dismiss() } } }
                    }.disabled(selectedProduct == nil || store.isLoading).opacity(selectedProduct == nil ? 0.55 : 1)
                }
                if let error = store.errorMessage { Text(error).font(.caption).foregroundStyle(CF.yellow) }
                if store.products.isEmpty {
                    Text("Preview prices in USD. Subscriptions become available when this build is connected to App Store products. No payment can be made here yet.").font(.system(size: 11)).foregroundStyle(CF.muted)
                    Button("Retry App Store connection") { Task { await store.load() } }.font(.caption.bold())
                }
                Text("Payment is charged to your Apple Account on confirmation. All plans renew automatically until cancelled in App Store settings at least 24 hours before renewal. The 1 week cap is a recurring weekly subscription, not a one-time pass. No free trial.").font(.system(size: 10)).foregroundStyle(CF.muted).fixedSize(horizontal: false, vertical: true)
                if store.products.isEmpty { Text("*Annual saves $54 against 12 monthly payments: $126 instead of $180.").font(.system(size: 10)).foregroundStyle(CF.muted) }
                HStack {
                    Button("Restore purchases") { Task { await store.restore() } }
                    Spacer()
                    Button("Terms") { legal = .terms }
                    Button("Privacy") { legal = .privacy }
                }.font(.system(size: 10)).foregroundStyle(.white.opacity(0.7))
                Button("Keep exploring") { dismiss() }.font(.caption).foregroundStyle(CF.muted).frame(maxWidth: .infinity)
            }.padding(24)
        }.background(CF.background).task { await store.load(); if !store.products.isEmpty && selectedProduct == nil { selected = store.products[0].id } }
        .sheet(item: $legal) { LegalView(page: $0) }
    }
    private func benefit(_ icon: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 12) { Image(systemName: icon).font(.title3).foregroundStyle(CF.yellow); Text(text).font(.system(size: 11, weight: .medium)).lineSpacing(4) }.frame(maxWidth: .infinity, alignment: .leading)
    }
}
