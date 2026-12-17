import SwiftUI
import AVFoundation

enum DemonstrationSpeed: Double, CaseIterable, Identifiable {
    case quarter = 0.25, half = 0.5, threeQuarter = 0.75, normal = 1, oneAndQuarter = 1.25, oneAndHalf = 1.5

    var id: String { rawValue == 1 ? "1" : String(rawValue) }
    var label: String { "\(id)×" }
}

/// Generated clips are bundled locally; watching never sends camera data to KIE.
struct ExerciseDemonstrationView: View {
    let techniqueID: String
    var playing: Bool
    var speed: Double

    var body: some View {
        Group {
            if let url = Media.url(techniqueID, ext: "mp4") {
                DemonstrationVideo(url: url, playing: playing, speed: speed)
            } else {
                TechniqueSimulationView(techniqueID: techniqueID, animated: playing, speed: speed)
            }
        }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(Technique.find(techniqueID).title) movement demonstration")
            .accessibilityValue(playing ? "Playing" : "Paused")
    }
}

private struct DemonstrationVideo: UIViewRepresentable {
    let url: URL
    let playing: Bool
    let speed: Double

    func makeUIView(context: Context) -> DemonstrationPlayerView {
        DemonstrationPlayerView(url: url)
    }

    func updateUIView(_ view: DemonstrationPlayerView, context: Context) {
        view.player.rate = playing ? Float(speed) : 0
    }

    static func dismantleUIView(_ view: DemonstrationPlayerView, coordinator: ()) {
        view.player.pause()
        view.player.removeAllItems()
    }
}

private final class DemonstrationPlayerView: UIView {
    override class var layerClass: AnyClass { AVPlayerLayer.self }
    let player = AVQueuePlayer()
    private var looper: AVPlayerLooper?

    init(url: URL) {
        super.init(frame: .zero)
        backgroundColor = .clear
        let playerLayer = layer as! AVPlayerLayer
        playerLayer.player = player
        playerLayer.videoGravity = .resizeAspect
        player.isMuted = true
        player.preventsDisplaySleepDuringVideoPlayback = false
        looper = AVPlayerLooper(player: player, templateItem: AVPlayerItem(url: url))
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}
