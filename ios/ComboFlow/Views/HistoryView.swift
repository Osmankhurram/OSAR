import SwiftUI
import Charts
import AVKit

struct HistoryView: View {
    @EnvironmentObject private var history: HistoryStore
    @EnvironmentObject private var account: AccountStore
    @State private var filter = "all"
    @State private var selected: TrainingResult?
    @State private var deletion: TrainingResult?
    @State private var error: String?
    private var results: [TrainingResult] { history.results.filter { filter == "all" || $0.techniqueID == filter } }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                Eyebrow(text: "Proof of showing up")
                Text("YOUR\nPROGRESS.").font(CF.display(42)).tracking(-1.5).lineSpacing(-3)
                HStack {
                    VStack(alignment: .leading, spacing: 5) { Text("\(results.count)").font(CF.display(46)).foregroundStyle(CF.yellow); Eyebrow(text: "Sessions logged") }
                    Spacer()
                    Menu {
                        Button("All techniques") { filter = "all" }
                        ForEach(Technique.catalog) { technique in Button(technique.title) { filter = technique.id } }
                    } label: { Label(filter == "all" ? "All techniques" : Technique.find(filter).title, systemImage: "line.3.horizontal.decrease").font(.caption.bold()).padding(12).background(CF.surface, in: Capsule()) }
                }
                if results.isEmpty {
                    VStack(spacing: 22) {
                        Image(systemName: "chart.xyaxis.line").font(.system(size: 54, weight: .ultraLight)).foregroundStyle(CF.yellow)
                        Text("EVERY EXPERT\nSTARTED AT ZERO.").font(CF.display(27)).multilineTextAlignment(.center)
                        Text("Finish a round and save it here. Your technique history, short cues, and next focus will grow with you.").font(.subheadline).foregroundStyle(CF.muted).multilineTextAlignment(.center)
                        NavigationLink { TechniqueLibraryView() } label: { Label("Find your first move", systemImage: "arrow.up.right").font(.subheadline.bold()).foregroundStyle(CF.yellow) }
                    }.padding(28).frame(maxWidth: .infinity).background(CF.surface, in: RoundedRectangle(cornerRadius: 24))
                } else {
                    if results.compactMap(\.score).count > 1 {
                        Panel {
                            VStack(alignment: .leading, spacing: 18) {
                                Eyebrow(text: "Visible guard · last 20 sessions")
                                Chart(Array(results.prefix(20).reversed())) { result in
                                    if let score = result.score {
                                        LineMark(x: .value("Date", result.date), y: .value("Guard", score)).foregroundStyle(CF.yellow).interpolationMethod(.linear)
                                        PointMark(x: .value("Date", result.date), y: .value("Guard", score)).foregroundStyle(CF.yellow)
                                    }
                                }.chartYScale(domain: 0...100).frame(height: 150)
                                Text("Camera angle and light affect scores. Compare similar setups.").font(.system(size: 10)).foregroundStyle(CF.muted)
                            }
                        }
                    }
                    ForEach(results) { result in
                        Button { selected = result } label: {
                            Panel {
                                HStack(alignment: .top, spacing: 16) {
                                    Text(result.score.map(String.init) ?? "—").font(CF.display(30)).foregroundStyle(CF.yellow).frame(width: 50)
                                    VStack(alignment: .leading, spacing: 7) {
                                        Text(result.technique.title).font(.headline)
                                        Text(result.cues.first ?? "Review your round").font(.caption).foregroundStyle(CF.muted).multilineTextAlignment(.leading)
                                        Text(result.date.formatted(date: .abbreviated, time: .shortened)).font(.system(size: 9, design: .monospaced)).foregroundStyle(CF.muted)
                                    }
                                    Spacer(minLength: 0)
                                    Image(systemName: "arrow.up.right").font(.caption).foregroundStyle(CF.muted)
                                }
                            }
                        }.buttonStyle(.plain).contextMenu { Button("Delete session", role: .destructive) { deletion = result } }
                    }
                }
                if let error { Text(error).font(.caption).foregroundStyle(.red) }
                if let error = history.errorMessage { Text(error).font(.caption).foregroundStyle(.red) }
            }.padding(24)
        }.background(CF.background).navigationTitle("Training log").navigationBarTitleDisplayMode(.inline)
        .sheet(item: $selected) { result in SessionDetailView(result: result) }
        .confirmationDialog("Delete this session and its recording?", isPresented: Binding(get: { deletion != nil }, set: { if !$0 { deletion = nil } })) {
            Button("Delete session", role: .destructive) { if let result = deletion { Task { await delete(result) } } }
        } message: { Text("This cannot be undone. Synced results are removed from your account too.") }
    }
    private func delete(_ result: TrainingResult) async {
        do {
            if account.isSignedIn { try await CloudService.shared.deleteResult(result.id) }
            if history.delete(result) { deletion = nil; error = nil }
            else { error = history.errorMessage ?? "Local deletion couldn't finish. Please retry." }
        } catch { self.error = "Couldn't delete this session from your account. Please reconnect and try again." }
    }
}

struct SessionDetailView: View {
    let result: TrainingResult
    @EnvironmentObject private var history: HistoryStore
    @Environment(\.dismiss) private var dismiss
    @State private var player: AVPlayer?
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Text(result.technique.title.uppercased()).font(CF.display(32))
                    Text(result.date.formatted()).font(.caption).foregroundStyle(CF.muted)
                    if let player { VideoPlayer(player: player).frame(height: 300).clipShape(RoundedRectangle(cornerRadius: 20)) }
                    ForEach(result.metrics) { metric in
                        HStack { Text(metric.title); Spacer(); Text("\(Int(metric.value.rounded()))\(metric.unit)").foregroundStyle(CF.yellow).bold() }.font(.subheadline)
                    }
                    ForEach(result.cues, id: \.self) { cue in Panel { Text(cue).font(.headline) } }
                    Text(result.analysisNote).font(.caption).foregroundStyle(CF.muted)
                    NavigationLink { TechniqueDetailView(technique: result.technique) } label: { Label("Train this again", systemImage: "arrow.clockwise").font(.headline).foregroundStyle(CF.yellow) }
                }.padding(24)
            }.background(CF.background).toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } } }
        }.onAppear { if let url = history.recordingURL(for: result), FileManager.default.fileExists(atPath: url.path) { player = AVPlayer(url: url) } }.onDisappear { player?.pause() }
    }
}
