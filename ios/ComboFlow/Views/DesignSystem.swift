import SwiftUI
import AVKit

enum CF {
    static let accent = Color(red: 0.15, green: 0.36, blue: 0.30)
    // Retained for existing callers; all accents now share the light-theme palette.
    static let yellow = accent
    static let background = Color(red: 0.97, green: 0.97, blue: 0.94)
    static let surface = Color.white
    static let studio = Color(red: 0.90, green: 0.956, blue: 0.93)
    static let surfaceTint = Color(red: 0.89, green: 0.94, blue: 0.89)
    static let ink = Color(red: 0.13, green: 0.20, blue: 0.17)
    static let muted = Color(red: 0.35, green: 0.41, blue: 0.37)
    static let line = Color(red: 0.81, green: 0.85, blue: 0.80)
    static let onAccent = Color.white
    static func display(_ size: CGFloat) -> Font { .custom("AvenirNext-Bold", size: size, relativeTo: .largeTitle) }
}

struct PrimaryButton: View {
    let title: String
    var icon = "arrow.right"
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack { Text(title); Spacer(); Image(systemName: icon) }
                .font(.title3.bold()).padding(.horizontal, 22).padding(.vertical, 18)
                .frame(maxWidth: .infinity).frame(minHeight: 64)
                .foregroundStyle(CF.onAccent).background(CF.accent, in: RoundedRectangle(cornerRadius: 18))
        }.buttonStyle(FlowButtonStyle())
    }
}

struct FlowButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.86 : 1)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.985 : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: configuration.isPressed)
    }
}

struct Eyebrow: View {
    let text: String
    var body: some View { Text(text).font(.subheadline.weight(.semibold)).foregroundStyle(CF.muted) }
}

struct FlowMark: View {
    var size: CGFloat = 28
    var body: some View {
        Image(systemName: "figure.walk.circle.fill").font(.system(size: size, weight: .bold)).foregroundStyle(CF.yellow)
            .accessibilityHidden(true)
    }
}

struct Panel<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        content.padding(20).frame(maxWidth: .infinity, alignment: .leading)
            .background(CF.surface, in: RoundedRectangle(cornerRadius: 22))
            .overlay(RoundedRectangle(cornerRadius: 22).stroke(CF.line.opacity(0.7), lineWidth: 1))
    }
}

enum Media {
    static func url(_ name: String, ext: String) -> URL? {
        Bundle.main.url(forResource: name, withExtension: ext, subdirectory: "Media") ?? Bundle.main.url(forResource: name, withExtension: ext)
    }
    static func poster(_ name: String) -> UIImage? {
        // Only the Flo renderer supplies card previews. Bare filenames belong to legacy videos.
        guard let url = url("\(name)-preview", ext: "png") else { return nil }
        return UIImage(contentsOfFile: url.path)
    }
}

struct TechniquePoster: View {
    let id: String
    var body: some View {
        GeometryReader { geo in
            if let image = Media.poster(id) {
                Image(uiImage: image).resizable().scaledToFill()
                    .frame(width: geo.size.width, height: geo.size.height)
                    .clipped()
            } else {
                ZStack {
                    CF.surfaceTint
                    Image(systemName: "figure.walk").font(.system(size: 110, weight: .ultraLight)).foregroundStyle(CF.yellow)
                }.frame(width: geo.size.width, height: geo.size.height)
            }
        }
        // The enclosing card owns taps. Clipping an image alone does not
        // constrain its hit area when its scaled content extends past its frame.
        .allowsHitTesting(false)
        .accessibilityHidden(true)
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
            }.font(.body.bold()).foregroundStyle(.white).padding(14).background(.black.opacity(0.75))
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
        Button(action: action) { Image(systemName: "xmark").font(.body.bold()).foregroundStyle(CF.ink).frame(width: 52, height: 52).background(CF.surface, in: Circle()).overlay(Circle().stroke(CF.line, lineWidth: 1)) }
            .accessibilityLabel("Close")
    }
}
