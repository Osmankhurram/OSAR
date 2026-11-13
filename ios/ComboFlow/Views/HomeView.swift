import SwiftUI

struct HomeView: View {
    @Binding var showPaywall: Bool
    @EnvironmentObject private var history: HistoryStore
    @EnvironmentObject private var subscriptions: SubscriptionStore
    @State private var browse = false
    var body: some View {
        GeometryReader { geo in
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 24) {
                    HStack {
                        FlowMark()
                        Text("COMBO FLOW").font(.system(size: 15, weight: .black)).tracking(2)
                        Spacer()
                        Button { showPaywall = true } label: { Text(subscriptions.hasPro ? "PRO" : "GO PRO ↗").font(.system(size: 10, weight: .heavy)).tracking(1).foregroundStyle(CF.yellow).padding(.horizontal, 13).padding(.vertical, 10).overlay(Capsule().stroke(CF.yellow.opacity(0.4))) }
                    }.padding(.top, 16)
                    VStack(alignment: .leading, spacing: 7) {
                        Eyebrow(text: "Your next level starts here")
                        Text("ONE MORE.\nONE BETTER.").font(CF.display(45)).lineSpacing(-4).tracking(-2)
                    }
                    ZStack(alignment: .bottomLeading) {
                        TechniquePoster(id: "one-two")
                        LinearGradient(colors: [.clear, .black.opacity(0.85)], startPoint: .center, endPoint: .bottom)
                        VStack(alignment: .leading, spacing: 9) {
                            HStack(spacing: 6) { Circle().fill(CF.yellow).frame(width: 5, height: 5); Text("FOCUS. FORM. FLOW.").tracking(2) }.font(.system(size: 9, weight: .bold, design: .monospaced)).foregroundStyle(CF.yellow)
                            Text("Small moves.\nReal progress.").font(.system(size: 27, weight: .bold)).tracking(-0.8)
                        }.padding(24)
                    }.frame(height: max(240, min(geo.size.height * 0.41, 340))).clipShape(RoundedRectangle(cornerRadius: 28))
                    HStack(alignment: .top, spacing: 0) {
                        homeStat("01", "Choose a move")
                        homeStat("02", "Train with focus")
                        homeStat("03", "Find your edge")
                    }
                    PrimaryButton(title: "Train") { browse = true }.accessibilityIdentifier("home.train")
                    HStack(spacing: 6) {
                        Image(systemName: "lock.shield")
                        Text("Your camera. Your space. Video stays on device.")
                    }.font(.system(size: 10)).foregroundStyle(CF.muted).frame(maxWidth: .infinity)
                    if !history.results.isEmpty {
                        Text("\(history.results.count) sessions in your corner.").font(.footnote).foregroundStyle(CF.muted)
                    }
                }.padding(.horizontal, 24).padding(.bottom, 24)
            }.background(CF.background)
        }.toolbar(.hidden, for: .navigationBar)
        .navigationDestination(isPresented: $browse) {
            #if DEBUG
            if ProcessInfo.processInfo.arguments.contains("--screen-detail") { TechniqueDetailView(technique: Technique.find("cross")) }
            else { TechniqueLibraryView() }
            #else
            TechniqueLibraryView()
            #endif
        }
        .onAppear {
            #if DEBUG
            if ProcessInfo.processInfo.arguments.contains("--screen-library") || ProcessInfo.processInfo.arguments.contains("--screen-detail") { browse = true }
            #endif
        }
    }
    private func homeStat(_ number: String, _ title: String) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(number).font(.system(size: 10, weight: .bold, design: .monospaced)).foregroundStyle(CF.yellow)
            Text(title).font(.system(size: 11, weight: .medium)).foregroundStyle(.white.opacity(0.75))
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct TechniqueLibraryView: View {
    @State private var category = "All"
    @State private var selected: Technique?
    private var filtered: [Technique] { Technique.catalog.filter { category == "All" || (category == "Singles" ? $0.punches.count == 1 : $0.punches.count > 1) } }
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                Eyebrow(text: "The training floor / 06 techniques")
                Text("FIND YOUR\nFLOW.").font(CF.display(38)).tracking(-1.5).lineSpacing(-3)
            }.padding(.horizontal, 24)
            HStack(spacing: 10) {
                ForEach(["All", "Singles", "Combos"], id: \.self) { item in
                    Button { category = item } label: {
                        Text(item).font(.system(size: 12, weight: .semibold)).padding(.horizontal, 20).padding(.vertical, 11)
                            .foregroundStyle(category == item ? CF.background : .white)
                            .background(category == item ? CF.yellow : CF.surface, in: Capsule())
                    }
                }
            }.padding(.horizontal, 24)
            GeometryReader { geo in
                ScrollView(showsIndicators: false) {
                    LazyVStack(spacing: 14) {
                        ForEach(filtered) { technique in
                            Button { selected = technique } label: { TechniqueCard(technique: technique).frame(height: max(200, (geo.size.height - 14) / 2)) }
                                .buttonStyle(.plain).accessibilityIdentifier("technique.\(technique.id)")
                        }
                    }.scrollTargetLayout().padding(.horizontal, 24)
                }.scrollTargetBehavior(.viewAligned)
            }
            HStack { Image(systemName: "arrow.down"); Text("Scroll to discover your next move") }.font(.system(size: 10)).foregroundStyle(CF.muted).frame(maxWidth: .infinity).padding(.bottom, 8)
        }.background(CF.background).navigationTitle("Train").navigationBarTitleDisplayMode(.inline)
        .navigationDestination(item: $selected) { TechniqueDetailView(technique: $0) }
    }
}

struct TechniqueCard: View {
    let technique: Technique
    var body: some View {
        ZStack(alignment: .bottomLeading) {
            TechniqueSimulationView(techniqueID: technique.id, animated: false)
            LinearGradient(colors: [.black.opacity(0.03), .black.opacity(0.85)], startPoint: .center, endPoint: .bottom)
            VStack(alignment: .leading, spacing: 8) {
                Spacer()
                Text(technique.punches.joined(separator: " → ").uppercased()).font(.system(size: 9, weight: .bold, design: .monospaced)).tracking(2).foregroundStyle(CF.yellow)
                HStack(alignment: .bottom) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(technique.title.uppercased()).font(CF.display(27)).tracking(-0.5)
                        Text(technique.subtitle).font(.system(size: 11)).foregroundStyle(.white.opacity(0.65))
                    }
                    Spacer()
                    Image(systemName: "arrow.up.right").font(.body.bold()).foregroundStyle(CF.background).frame(width: 42, height: 42).background(CF.yellow, in: Circle())
                }
            }.padding(20)
            VStack { HStack { Text(technique.punches.count > 1 ? "COMBINATION" : "FUNDAMENTAL").font(.system(size: 8, weight: .bold)).tracking(1.5).padding(9).background(.black.opacity(0.5), in: Capsule()); Spacer(); Image(systemName: "play.fill").font(.system(size: 10)).padding(10).background(.black.opacity(0.5), in: Circle()) }; Spacer() }.padding(16)
        }.clipShape(RoundedRectangle(cornerRadius: 24)).overlay(RoundedRectangle(cornerRadius: 24).stroke(CF.line))
        .accessibilityElement(children: .ignore).accessibilityLabel("\(technique.title). \(technique.subtitle). Preview and train.")
    }
}
