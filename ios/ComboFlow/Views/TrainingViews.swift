import SwiftUI
import AVFoundation
import AVKit
import UIKit

struct TechniqueDetailView: View {
    @State var technique: Technique
    @EnvironmentObject private var subscriptions: SubscriptionStore
    @EnvironmentObject private var history: HistoryStore
    @State private var showCamera = false
    @State private var showPaywall = false
    @State private var consent = false
    @State private var playing = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("stance") private var stance = "Orthodox"
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                HStack {
                    Eyebrow(text: "Learn it. Then own it.")
                    Spacer()
                    Menu {
                        ForEach(Technique.catalog) { item in Button(item.title) { technique = item } }
                    } label: { Label("Change", systemImage: "arrow.triangle.2.circlepath").font(.caption.bold()) }
                }
                Text(technique.title.uppercased()).font(CF.display(39)).tracking(-1.5)
                ZStack(alignment: .bottomTrailing) {
                    TechniqueSimulationView(techniqueID: technique.id, animated: playing, mirrored: stance == "Southpaw").id(technique.id)
                    Button { playing.toggle() } label: { Label(playing ? "Pause" : "Play", systemImage: playing ? "pause.fill" : "play.fill").font(.caption.bold()).padding(12).background(.black.opacity(0.75), in: Capsule()) }.padding(14)
                }.frame(height: 290).clipShape(RoundedRectangle(cornerRadius: 24))
                HStack {
                    Label("3D movement study", systemImage: "cube.transparent")
                    Spacer()
                    Text("\(technique.durationSeconds)s round")
                }.font(.system(size: 11, weight: .medium)).foregroundStyle(CF.muted)
                Text("MAKE EVERY\nMOVE COUNT.").font(CF.display(25)).tracking(-0.7)
                VStack(alignment: .leading, spacing: 18) {
                    ForEach(Array(technique.instructions.enumerated()), id: \.offset) { index, text in
                        HStack(alignment: .top, spacing: 14) {
                            Text(String(format: "%02d", index + 1)).font(.system(size: 11, weight: .bold, design: .monospaced)).foregroundStyle(CF.yellow).padding(.top, 3)
                            Text(text).font(.system(size: 14)).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                Panel {
                    VStack(alignment: .leading, spacing: 12) {
                        Label("Set your stance", systemImage: "shoeprints.fill").font(.subheadline.bold())
                        Picker("Stance", selection: $stance) { Text("Orthodox").tag("Orthodox"); Text("Southpaw").tag("Southpaw") }.pickerStyle(.segmented)
                        Text(stance == "Orthodox" ? "Left foot leads. Rear hand throws the cross." : "Right foot leads. Mirror the demonstration.").font(.caption).foregroundStyle(CF.muted)
                    }
                }
                Toggle(isOn: $consent) {
                    Text("I have clear space and will shadowbox at a comfortable pace.").font(.caption)
                }.tint(CF.yellow)
                Text("Illustrations can be imperfect. Train without contact, avoid locking your joints, and stop if anything hurts. Movement feedback is an estimate, not a coach or medical assessment.").font(.system(size: 11)).foregroundStyle(CF.muted)
                PrimaryButton(title: "I'm ready. Train.", icon: "camera.fill") {
                    Task {
                        await subscriptions.refreshEntitlements()
                        if subscriptions.hasPro || technique.id == "jab" { showCamera = true } else { showPaywall = true }
                    }
                }.disabled(!consent).opacity(consent ? 1 : 0.45).accessibilityIdentifier("training.ready")
                if technique.id == "jab" { Text("Try the jab free. No subscription required.").font(.caption).foregroundStyle(CF.muted).frame(maxWidth: .infinity) }
            }.padding(24)
        }.background(CF.background).navigationTitle("The breakdown").navigationBarTitleDisplayMode(.inline)
        .fullScreenCover(isPresented: $showCamera) { TrainingCameraView(technique: technique) }
        .sheet(isPresented: $showPaywall, onDismiss: { if subscriptions.hasPro { showCamera = true } }) { PaywallView() }
        .onAppear { playing = !reduceMotion }
        .onChange(of: reduceMotion) { _, value in if value { playing = false } }
    }
}

private final class PreviewLayerView: UIView {
    override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
    var previewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
}

struct CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession
    var mirrored: Bool
    func makeUIView(context: Context) -> UIView {
        let view = PreviewLayerView()
        view.previewLayer.session = session
        view.previewLayer.videoGravity = .resizeAspectFill
        return view
    }
    func updateUIView(_ uiView: UIView, context: Context) {
        guard let view = uiView as? PreviewLayerView, let connection = view.previewLayer.connection else { return }
        if connection.isVideoMirroringSupported { connection.automaticallyAdjustsVideoMirroring = false; connection.isVideoMirrored = mirrored }
        if connection.isVideoRotationAngleSupported(90) { connection.videoRotationAngle = 90 }
    }
}

struct TrainingCameraView: View {
    let technique: Technique
    @StateObject private var camera = CameraService()
    @EnvironmentObject private var history: HistoryStore
    @EnvironmentObject private var account: AccountStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @AppStorage("stance") private var stance = "Orthodox"
    @AppStorage("keepVideo") private var keepVideo = false
    @AppStorage("mirrorCamera") private var mirror = true
    @AppStorage("haptics") private var haptics = true
    @State private var countdown: Int?
    @State private var remaining = 0
    @State private var roundTask: Task<Void, Never>?
    @State private var result: TrainingResult?
    @State private var saved = false
    @State private var lifecycle = UUID()
    var body: some View {
        ZStack {
            CF.background.ignoresSafeArea()
            if let result {
                ResultView(result: result, technique: technique, saved: saved, onSave: {
                    saved = history.add(result)
                    if saved { Task { await account.sync(history) } }
                }, onDone: { dismiss() }, onRetry: {
                    if !saved { discardRecording(result) }
                    self.result = nil; saved = false; camera.start()
                })
            } else {
                if camera.isReady { CameraPreview(session: camera.session, mirrored: mirror).ignoresSafeArea() }
                LinearGradient(colors: [.black.opacity(0.85), .clear, .black.opacity(0.9)], startPoint: .top, endPoint: .bottom).ignoresSafeArea()
                VStack(spacing: 20) {
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Eyebrow(text: camera.isRecording ? "Recording · on your device" : "Find your frame")
                            Text(technique.title.uppercased()).font(CF.display(25))
                        }
                        Spacer()
                        CloseButton { roundTask?.cancel(); camera.stop(); dismiss() }
                    }
                    HStack(spacing: 7) { Circle().fill(camera.isRecording ? .red : CF.yellow).frame(width: 6, height: 6); Text(camera.statusText).font(.caption) }.padding(12).background(.black.opacity(0.55), in: Capsule())
                    if camera.isReady, let error = camera.errorMessage { Text(error).font(.caption).foregroundStyle(CF.yellow).multilineTextAlignment(.center) }
                    Spacer()
                    if let countdown { Text("\(countdown)").font(.system(size: 120, weight: .black, design: .rounded)).foregroundStyle(CF.yellow) }
                    else if camera.isRecording { Text(String(format: "00:%02d", remaining)).font(.system(size: 64, weight: .black, design: .monospaced)).foregroundStyle(CF.yellow) }
                    else if !camera.isReady {
                        VStack(spacing: 20) {
                            Image(systemName: "camera.viewfinder").font(.system(size: 70, weight: .ultraLight)).foregroundStyle(CF.yellow)
                            Text("YOU'RE THE\nMAIN EVENT.").font(CF.display(32)).multilineTextAlignment(.center)
                            Text(camera.errorMessage ?? "Allow camera access to see your stance and record a round. Audio is never recorded.").font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
                            if camera.permission == .denied {
                                Button("Open iPhone Settings") { if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) } }
                            }
                        }.padding(24)
                    } else {
                        RoundedRectangle(cornerRadius: 100).stroke(CF.yellow.opacity(0.5), style: StrokeStyle(lineWidth: 1, dash: [10, 10])).frame(width: 210, height: 300).overlay(alignment: .bottom) { Text("Head to feet in frame").font(.caption).padding(10).background(.black.opacity(0.6), in: Capsule()).offset(y: 22) }.accessibilityHidden(true)
                    }
                    Spacer()
                    if camera.isAnalyzing {
                        ProgressView("Finding your next improvement…").tint(CF.yellow).padding()
                    } else if camera.isReady {
                        VStack(spacing: 14) {
                            if !camera.isRecording && countdown == nil {
                                Text("Prop your phone at waist height, 2–3 metres away. Keep your whole body visible.").font(.caption).multilineTextAlignment(.center).foregroundStyle(.white.opacity(0.8))
                                Toggle("Keep video on this iPhone", isOn: $keepVideo).font(.caption).tint(CF.yellow)
                            }
                            PrimaryButton(title: camera.isRecording ? "Finish round" : "Start \(technique.durationSeconds)s round", icon: camera.isRecording ? "stop.fill" : "record.circle") {
                                if camera.isRecording { roundTask?.cancel(); Task { await finish() } } else { beginCountdown() }
                            }.disabled(countdown != nil)
                            Text("Video stays here. Only your movement is analyzed.").font(.system(size: 10)).foregroundStyle(CF.muted)
                        }
                    } else if camera.permission == .unknown {
                        PrimaryButton(title: "Enable camera", icon: "camera") { Task { await camera.requestAccess(); camera.start() } }
                    } else if camera.permission == .authorized {
                        PrimaryButton(title: "Try camera again", icon: "arrow.clockwise") { camera.start() }
                    }
                }.padding(24)
            }
        }.task { await camera.requestAccess(); camera.start() }
        .onDisappear { lifecycle = UUID(); roundTask?.cancel(); camera.stop(); if let result, !saved { discardRecording(result) } }
        .onChange(of: phase) { _, state in
            if state != .active { lifecycle = UUID(); roundTask?.cancel(); countdown = nil; camera.stop() }
            else if result == nil { camera.start() }
        }
    }
    private func beginCountdown() {
        roundTask = Task { @MainActor in
            for value in (1...3).reversed() {
                guard !Task.isCancelled else { countdown = nil; return }
                countdown = value
                if haptics { UIImpactFeedbackGenerator(style: .medium).impactOccurred() }
                try? await Task.sleep(for: .seconds(1))
            }
            countdown = nil
            guard !Task.isCancelled else { return }
            camera.startRecording()
            for value in stride(from: technique.durationSeconds, through: 1, by: -1) {
                guard !Task.isCancelled else { return }
                remaining = value
                try? await Task.sleep(for: .seconds(1))
            }
            guard !Task.isCancelled else { return }
            await finish()
        }
    }
    private func finish() async {
        let currentLifecycle = lifecycle
        let completed = await camera.finishRecording(technique: technique, keepVideo: keepVideo, stance: stance)
        guard currentLifecycle == lifecycle else { if let completed { discardRecording(completed) }; return }
        if let completed { result = completed; camera.stop() }
        else if phase == .active { camera.errorMessage = "The recording ended before review. Try another round."; camera.start() }
    }
    private func discardRecording(_ result: TrainingResult) {
        history.discardUnsavedRecording(result)
    }
}

struct ResultView: View {
    let result: TrainingResult
    let technique: Technique
    var saved: Bool
    var onSave: () -> Void
    var onDone: () -> Void
    var onRetry: () -> Void
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                HStack { Eyebrow(text: "Round complete"); Spacer(); CloseButton(action: onDone) }
                Text("PROGRESS,\nONE REP AT A TIME.").font(CF.display(34)).tracking(-1.2)
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    Text(result.score.map(String.init) ?? "—").font(.system(size: 100, weight: .black, design: .rounded)).foregroundStyle(CF.yellow)
                    if result.score != nil { Text("/100").font(.title2).foregroundStyle(CF.muted) }
                }
                Text(result.score == nil ? "Let's take another look." : "Visible guard score").font(.headline)
                Text(result.analysisNote).font(.caption).foregroundStyle(CF.muted)
                Eyebrow(text: "Your next focus")
                ForEach(Array(result.cues.enumerated()), id: \.offset) { index, cue in
                    Panel { HStack(alignment: .top, spacing: 16) { Text("0\(index + 1)").font(.system(.caption, design: .monospaced).bold()).foregroundStyle(CF.yellow); Text(cue).font(.body.weight(.medium)) } }
                }
                Text("\(technique.title) · \(result.date.formatted(date: .abbreviated, time: .shortened))").font(.caption).foregroundStyle(CF.muted)
                PrimaryButton(title: saved ? "Saved to your log" : "Save to my log", icon: saved ? "checkmark" : "bookmark") { onSave() }.disabled(saved)
                Button("Train again", action: onRetry).font(.subheadline.bold()).frame(maxWidth: .infinity).padding(8)
                Button("Back to technique", action: onDone).font(.caption).foregroundStyle(CF.muted).frame(maxWidth: .infinity)
            }.padding(24)
        }.background(CF.background)
    }
}
