import SwiftUI

struct HomeView: View {
    @Binding var showPaywall: Bool
    @EnvironmentObject private var subscriptions: SubscriptionStore
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var browse = false
    @State private var selectedCategory = "All"

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 20) {
                header.padding(.bottom, 8)

                Button { openProgram("All") } label: {
                    HStack(spacing: 16) {
                        Text("Train Now").font(.largeTitle.bold())
                        if !dynamicTypeSize.isAccessibilitySize {
                            Spacer(minLength: 0)
                            Image(systemName: "arrow.right").font(.title.bold()).accessibilityHidden(true)
                        }
                    }
                    .padding(24)
                    .frame(maxWidth: .infinity, minHeight: 96, alignment: .leading)
                    .foregroundStyle(CF.onAccent)
                    .background(CF.accent, in: RoundedRectangle(cornerRadius: 22))
                }.buttonStyle(FlowButtonStyle()).accessibilityIdentifier("home.train")

                programShortcut("Balance", icon: "figure.stand")
                programShortcut("Strength", icon: "figure.strengthtraining.functional")
                programShortcut("Mobility", icon: "figure.walk")
            }.padding(24)
        }.background(CF.background)
        .toolbar(.hidden, for: .navigationBar)
        .navigationDestination(isPresented: $browse) { TechniqueLibraryView(initialCategory: selectedCategory) }
    }

    @ViewBuilder private var header: some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 12) {
                brand
                plansButton
            }
        } else {
            ViewThatFits(in: .horizontal) {
                HStack {
                    brand
                    Spacer(minLength: 12)
                    plansButton
                }
                VStack(alignment: .leading, spacing: 12) {
                    brand
                    plansButton
                }
            }
        }
    }

    private var brand: some View {
        HStack(spacing: 10) {
            if !dynamicTypeSize.isAccessibilitySize { FlowMark(size: 32) }
            Text("Combo Flow").font(.title2.bold())
                .fixedSize(horizontal: !dynamicTypeSize.isAccessibilitySize, vertical: true)
        }
    }

    private var plansButton: some View {
        Button { showPaywall = true } label: {
            Text(subscriptions.hasPro ? "Pro active" : "View plans")
                .font(.title3.weight(.semibold)).foregroundStyle(CF.accent)
                .padding(.horizontal, 16).padding(.vertical, 12)
                .frame(minHeight: 52)
                .background(CF.surface, in: Capsule())
        }.accessibilityIdentifier("home.plans")
    }

    private func programShortcut(_ title: String, icon: String) -> some View {
        Button { openProgram(title) } label: {
            HStack(spacing: 20) {
                if !dynamicTypeSize.isAccessibilitySize {
                    Image(systemName: icon).font(.title).frame(width: 36).accessibilityHidden(true)
                }
                Text(title).font(.title.bold())
                if !dynamicTypeSize.isAccessibilitySize {
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.title3.bold()).accessibilityHidden(true)
                }
            }
            .foregroundStyle(CF.accent)
            .padding(22)
            .frame(maxWidth: .infinity, minHeight: 88, alignment: .leading)
            .background(CF.surface, in: RoundedRectangle(cornerRadius: 22))
        }.buttonStyle(FlowButtonStyle())
            .accessibilityIdentifier("home.program.\(title.lowercased())")
            .accessibilityHint("Shows \(title.lowercased()) exercises")
    }

    private func openProgram(_ category: String) {
        selectedCategory = category
        browse = true
    }
}

struct TechniqueLibraryView: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var category: String
    @State private var selected: Technique?
    private let categories = ["All", "Balance", "Strength", "Mobility"]
    private var filtered: [Technique] { Technique.catalog.filter { category == "All" || $0.category.localizedCaseInsensitiveCompare(category) == .orderedSame } }

    init(initialCategory: String = "All") {
        _category = State(initialValue: initialCategory)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: dynamicTypeSize.isAccessibilitySize ? 1 : 2), spacing: 10) {
                    ForEach(categories, id: \.self) { item in
                        Button { category = item } label: {
                            Text(item).font(.title3.weight(.semibold))
                                .padding(.horizontal, 16).padding(.vertical, 12)
                                .frame(maxWidth: .infinity, minHeight: 56)
                                .foregroundStyle(category == item ? CF.onAccent : CF.ink)
                                .background(category == item ? CF.accent : CF.surface, in: RoundedRectangle(cornerRadius: 16))
                                .contentShape(RoundedRectangle(cornerRadius: 16))
                        }.buttonStyle(.plain).accessibilityIdentifier("program.\(item.lowercased())")
                            .accessibilityAddTraits(category == item ? .isSelected : [])
                    }
                }
                LazyVStack(spacing: 20) {
                    ForEach(filtered) { technique in
                        Button { selected = technique } label: { TechniqueCard(technique: technique) }
                            .buttonStyle(FlowButtonStyle()).accessibilityIdentifier("technique.\(technique.id)")
                    }
                }
            }.padding(.horizontal, 20).padding(.top, 12).padding(.bottom, 24)
        }.background(CF.background).navigationTitle("Exercises").navigationBarTitleDisplayMode(.inline)
        .navigationDestination(item: $selected) { TechniqueDetailView(technique: $0) }
    }
}

struct TechniqueCard: View {
    let technique: Technique
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            TechniquePoster(id: technique.id)
                .aspectRatio(4.0 / 3.0, contentMode: .fit)
            HStack(alignment: .center, spacing: 16) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(technique.title).font(.title2.bold()).foregroundStyle(CF.ink)
                    Text(technique.subtitle).font(.body).foregroundStyle(CF.muted)
                    Label("\(technique.durationSeconds) seconds", systemImage: "clock")
                        .font(.subheadline).foregroundStyle(CF.muted)
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                if !dynamicTypeSize.isAccessibilitySize {
                    Image(systemName: "arrow.right").font(.body.bold())
                        .foregroundStyle(CF.accent).frame(width: 44, height: 44)
                        .background(CF.surfaceTint, in: Circle()).accessibilityHidden(true)
                }
            }.padding(20)
        }.background(CF.surface).clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(technique.title). \(technique.category.capitalized). \(technique.subtitle). \(technique.durationSeconds) seconds. Watch and exercise.")
    }
}
