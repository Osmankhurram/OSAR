import SwiftUI
import AVKit

enum CF {
    static let yellow = Color(red: 0.98, green: 0.85, blue: 0.19)
    static let background = Color(red: 0.045, green: 0.048, blue: 0.045)
    static let surface = Color(red: 0.095, green: 0.10, blue: 0.09)
    static let muted = Color(red: 0.58, green: 0.60, blue: 0.55)
    static let line = Color.white.opacity(0.12)
    static func display(_ size: CGFloat) -> Font { .system(size: size, weight: .black, design: .rounded) }
}

struct PrimaryButton: View {
    let title: String
    var icon = "arrow.up.right"
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack { Text(title); Spacer(); Image(systemName: icon) }
                .font(.system(size: 17, weight: .bold)).padding(.horizontal, 22)
                .frame(maxWidth: .infinity).frame(height: 60)
                .foregroundStyle(CF.background).background(CF.yellow, in: RoundedRectangle(cornerRadius: 18))
        }.buttonStyle(.plain)
    }
}

struct Eyebrow: View {
    let text: String
    var body: some View { Text(text.uppercased()).font(.system(size: 10, weight: .bold, design: .monospaced)).tracking(2).foregroundStyle(CF.muted) }
}

struct FlowMark: View {
    var size: CGFloat = 28
    var body: some View {
        Image(systemName: "arrow.triangle.branch").font(.system(size: size, weight: .black))
            .rotationEffect(.degrees(90)).foregroundStyle(CF.yellow)
            .accessibilityHidden(true)
    }
}

struct Panel<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View { content.padding(20).frame(maxWidth: .infinity, alignment: .leading).background(CF.surface, in: RoundedRectangle(cornerRadius: 22)) }
}

enum Media {
    static func url(_ name: String, ext: String) -> URL? {
        Bundle.main.url(forResource: name, withExtension: ext, subdirectory: "Media") ?? Bundle.main.url(forResource: name, withExtension: ext)
    }
    static func poster(_ name: String) -> UIImage? {
        guard let url = url(name, ext: "jpg") ?? url(name, ext: "png") else { return nil }
        return UIImage(contentsOfFile: url.path)
    }
}

struct TechniquePoster: View {
    let id: String
    var body: some View {
        GeometryReader { geo in
            if let image = Media.poster(id) {
                Image(uiImage: image).resizable().scaledToFill().frame(width: geo.size.width, height: geo.size.height).clipped()
            } else {
                ZStack {
                    CF.surface
                    Image(systemName: "figure.boxing").font(.system(size: 110, weight: .ultraLight)).foregroundStyle(CF.yellow)
                }.frame(width: geo.size.width, height: geo.size.height)
            }
        }.accessibilityHidden(true)
    }
}

final class LoopPlayer: ObservableObject {
    let player: AVQueuePlayer
    private var looper: AVPlayerLooper?
    init(url: URL) {
        player = AVQueuePlayer()
        looper = AVPlayerLooper(player: player, templateItem: AVPlayerItem(url: url))
        player.isMuted = true
    }
}

struct LoopingTechniqueVideo: View {
    @StateObject private var playback: LoopPlayer
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var playing = true
    @State private var slow = false
    init(url: URL) { _playback = StateObject(wrappedValue: LoopPlayer(url: url)) }
    var body: some View {
        ZStack(alignment: .bottom) {
            VideoPlayer(player: playback.player).disabled(true)
            HStack {
                Button { playing.toggle(); updatePlayback() } label: { Label(playing ? "Pause" : "Play", systemImage: playing ? "pause.fill" : "play.fill") }
                Spacer()
                Button { slow.toggle(); updatePlayback() } label: { Text(slow ? "0.5×" : "1×").monospacedDigit() }
            }.font(.footnote.bold()).padding(14).background(.black.opacity(0.75))
        }
        .onAppear { playing = !reduceMotion; updatePlayback() }
        .onDisappear { playback.player.pause() }
        .onChange(of: phase) { _, value in if value != .active { playback.player.pause() } else { updatePlayback() } }
    }
    private func updatePlayback() { playback.player.rate = playing ? (slow ? 0.5 : 1) : 0 }
}

struct CloseButton: View {
    let action: () -> Void
    var body: some View {
        Button(action: action) { Image(systemName: "xmark").font(.body.bold()).frame(width: 44, height: 44).background(CF.surface, in: Circle()) }
            .accessibilityLabel("Close")
    }
}
