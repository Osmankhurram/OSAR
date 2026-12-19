import SwiftUI
import AVFoundation

struct HomeView: View {
    @Binding var showPaywall: Bool
    @EnvironmentObject private var subscriptions: SubscriptionStore
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var phase
    @State private var browse = false
    @State private var selectedCategory = "All"

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                header
                SideAdRow { compact in welcome(compact: compact) }

                Button { openProgram("All") } label: {
                    HStack(spacing: 16) {
                        Text("Train Now").font(.largeTitle.bold())
                        if !dynamicTypeSize.isAccessibilitySize {
                            Spacer(minLength: 0)
                            Image(systemName: "arrow.right").font(.title.bold()).accessibilityHidden(true)
                        }
                    }
                    .padding(.horizontal, 22).padding(.vertical, 14)
                    .frame(maxWidth: .infinity, minHeight: 78, alignment: .leading)
                    .foregroundStyle(CF.onAccent)
                    .background(CF.accent, in: RoundedRectangle(cornerRadius: 22))
                }.buttonStyle(FlowButtonStyle()).accessibilityIdentifier("home.train")

                VStack(spacing: 0) {
                    programShortcut("Balance", icon: "figure.stand")
                    Divider().padding(.leading, 76)
                    programShortcut("Strength", icon: "figure.strengthtraining.functional")
                    Divider().padding(.leading, 76)
                    programShortcut("Mobility", icon: "figure.walk")
                    Divider().padding(.leading, 76)
                    programShortcut("Chair", icon: "chair")
                }.background(CF.surface, in: RoundedRectangle(cornerRadius: 24))
            }.padding(.horizontal, 20).padding(.vertical, 14)
        }.background(CF.background)
        .toolbar(.hidden, for: .navigationBar)
        .navigationDestination(isPresented: $browse) { TechniqueLibraryView(initialCategory: selectedCategory) }
    }

    private func welcome(compact: Bool) -> some View {
        let stacked = compact || dynamicTypeSize >= .xxLarge
        let layout = stacked ? AnyLayout(VStackLayout(spacing: 0)) : AnyLayout(HStackLayout(spacing: 0))
        return layout {
            VStack(alignment: .leading, spacing: 8) {
                Text("Hi, I’m Flo.").font(.system(.title, design: .rounded, weight: .bold))
                if !compact {
                    Text("I’ll show you each move, step by step.")
                        .font(.body).fixedSize(horizontal: false, vertical: true)
                }
            }.frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, compact ? 12 : 20).padding(.top, 20).padding(.bottom, compact ? 0 : 20)
            TechniqueSimulationView(techniqueID: "welcome",
                                    animated: phase == .active && !browse && !showPaywall && !reduceMotion)
                .aspectRatio(1, contentMode: .fit)
                .frame(maxWidth: compact ? 155 : (stacked ? 190 : 172))
                .accessibilityHidden(true)
        }
        .background {
            RadialGradient(colors: [Color(red: 1, green: 0.97, blue: 0.81), CF.studio,
                                    Color(red: 0.82, green: 0.92, blue: 0.88)],
                           center: stacked ? .center : UnitPoint(x: 0.70, y: 0.48),
                           startRadius: 12, endRadius: stacked ? 154 : 216)
        }
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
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
                Text(title).font(.title2.bold())
                if !dynamicTypeSize.isAccessibilitySize {
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.title3.bold()).accessibilityHidden(true)
                }
            }
            .foregroundStyle(CF.accent)
            .padding(.horizontal, 20).padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: 70, alignment: .leading)
            .contentShape(Rectangle())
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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var phase
    @State private var category: String
    @State private var selected: Technique?
    @State private var visiblePreview: String?
    @State private var previewsPaused = false
    private let categories = ["Balance", "Strength", "Mobility", "Chair"]
    private var filtered: [Technique] { Technique.catalog.filter { category == "All" || $0.category.localizedCaseInsensitiveCompare(category) == .orderedSame } }
    private var allowsPreviews: Bool { !reduceMotion && UIAccessibility.isVideoAutoplayEnabled }

    private func filterButton(_ item: String) -> some View {
        Button { category = item } label: {
            Text(item == "All" ? "All \(Technique.catalog.count) exercises" : item)
                .font(.title3.weight(.semibold)).padding(.horizontal, 8).padding(.vertical, 12)
                .frame(maxWidth: .infinity, minHeight: 56)
                .foregroundStyle(category == item ? CF.onAccent : CF.ink)
                .background(category == item ? CF.accent : CF.surface, in: RoundedRectangle(cornerRadius: 16))
                .contentShape(RoundedRectangle(cornerRadius: 16))
        }.buttonStyle(.plain).accessibilityIdentifier("program.\(item.lowercased())")
            .accessibilityAddTraits(category == item ? .isSelected : [])
    }

    init(initialCategory: String = "All") {
        _category = State(initialValue: initialCategory)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                filterButton("All")
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: dynamicTypeSize.isAccessibilitySize ? 1 : 2), spacing: 10) {
                    ForEach(categories, id: \.self) { item in filterButton(item) }
                }.padding(.top, -10)
                LazyVStack(spacing: 20) {
                    ForEach(Array(filtered.enumerated()), id: \.element.id) { index, technique in
                        if index % 5 == 1 {
                            SideAdRow(leading: (index / 5).isMultiple(of: 2)) { compact in
                                exercise(technique, compact: compact)
                            }
                        } else {
                            exercise(technique, compact: false)
                        }
                    }
                }
            }.padding(.horizontal, 20).padding(.top, 12).padding(.bottom, 24)
        }.background(CF.background).navigationTitle("Exercises").navigationBarTitleDisplayMode(.inline)
        .onPreferenceChange(VisiblePreview.self) { best in
            if visiblePreview != best?.id { visiblePreview = best?.id }
        }
        .toolbar {
            if allowsPreviews {
                ToolbarItem(placement: .topBarTrailing) {
                    let title = previewsPaused ? "Play" : "Pause"
                    Button { previewsPaused.toggle() } label: {
                        HStack(spacing: 6) {
                            Image(systemName: previewsPaused ? "play.fill" : "pause.fill")
                                .accessibilityHidden(true)
                            if !dynamicTypeSize.isAccessibilitySize { Text(title) }
                        }
                    }
                    .accessibilityLabel("\(title) exercise previews")
                    .accessibilityIdentifier("library.previews")
                }
            }
        }
        .navigationDestination(item: $selected) { TechniqueDetailView(technique: $0) }
    }

    private func exercise(_ technique: Technique, compact: Bool) -> some View {
        let active = allowsPreviews && phase == .active && selected == nil && visiblePreview == technique.id
        return Button { selected = technique } label: {
            TechniqueCard(technique: technique, compact: compact,
                          preview: active ? (previewsPaused ? .paused : .playing) : .still)
        }.buttonStyle(FlowButtonStyle()).accessibilityIdentifier("technique.\(technique.id)")
    }
}

// Rank just the image area, even on cards beside an ad or with large text.
// When two previews fit, prefer the one nearer the centre of the scroll view.
private struct VisiblePreview: PreferenceKey, Equatable {
    let id: String
    let score: CGFloat

    init?(_ id: String, in proxy: GeometryProxy) {
        guard let viewport = proxy.bounds(of: .scrollView), viewport.height > 0, proxy.size.height > 0 else { return nil }
        let image = CGRect(origin: .zero, size: proxy.size)
        let fraction = image.intersection(viewport).height / min(image.height, viewport.height)
        guard fraction >= 0.5 else { return nil }
        self.id = id
        score = fraction - 0.1 * abs(viewport.midY - image.midY) / viewport.height
    }

    static var defaultValue: Self? { nil }
    static func reduce(value: inout Self?, nextValue: () -> Self?) {
        if let next = nextValue(), next.score > (value?.score ?? -.infinity) { value = next }
    }
}

struct TechniqueCard: View {
    enum Preview { case still, playing, paused }
    let technique: Technique
    var compact = false
    var preview: Preview = .still
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var clip: URL?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            TechniquePoster(id: technique.id)
                .aspectRatio(4.0 / 3.0, contentMode: .fit)
                .background {
                    GeometryReader { proxy in
                        Color.clear.preference(key: VisiblePreview.self, value: VisiblePreview(technique.id, in: proxy))
                    }
                }
                .overlay {
                    if preview != .still, let clip {
                        PreviewMovie(url: clip, paused: preview == .paused)
                            .allowsHitTesting(false).accessibilityHidden(true)
                    }
                }
                .task(id: preview) {
                    if preview == .still { clip = nil }
                    guard preview == .playing, clip == nil else { return }
                    // Avoid starting a decoder for every exercise during a quick swipe.
                    do { try await Task.sleep(for: .milliseconds(180)) } catch { return }
                    clip = Media.url("\(technique.id)-preview", ext: "mp4")
                }
                .onDisappear { clip = nil }
            HStack(alignment: .center, spacing: 16) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(technique.title).font(.title2.bold()).foregroundStyle(CF.ink)
                    Text(technique.punches.joined(separator: " → "))
                        .font(.headline).foregroundStyle(CF.accent).fixedSize(horizontal: false, vertical: true)
                    Text(technique.subtitle).font(.body).foregroundStyle(CF.muted)
                    Label("\(technique.durationSeconds) seconds", systemImage: "clock")
                        .font(.subheadline).foregroundStyle(CF.muted)
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                if !compact && !dynamicTypeSize.isAccessibilitySize {
                    Image(systemName: "arrow.right").font(.body.bold())
                        .foregroundStyle(CF.accent).frame(width: 44, height: 44)
                        .background(CF.surfaceTint, in: Circle()).accessibilityHidden(true)
                }
            }.padding(compact ? 12 : 20)
        }.background(CF.surface).clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(technique.title). \(technique.category.capitalized). \(technique.subtitle). \(technique.durationSeconds) seconds. \(ExerciseTutorial(id: technique.id).summary) Watch and exercise.")
    }
}

// A transparent player layer leaves the still in place until the first frame.
// The card stays one large tap target, including the entire moving picture.
private struct PreviewMovie: UIViewRepresentable {
    let url: URL
    let paused: Bool

    final class Surface: UIView {
        override class var layerClass: AnyClass { AVPlayerLayer.self }
        var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
    }

    func makeCoordinator() -> LoopPlayer { LoopPlayer(url: url) }

    func makeUIView(context: Context) -> Surface {
        let view = Surface()
        view.isOpaque = false
        view.backgroundColor = .clear
        view.playerLayer.player = context.coordinator.player
        return view
    }

    func updateUIView(_ view: Surface, context: Context) {
        let player = context.coordinator.player
        if paused { player.pause() } else { player.play() }
    }

    static func dismantleUIView(_ view: Surface, coordinator: LoopPlayer) {
        coordinator.player.pause()
        view.playerLayer.player = nil
    }
}
