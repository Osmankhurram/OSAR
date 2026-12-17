import SwiftUI
import AVFoundation
import AVKit
import UIKit

struct TechniqueDetailView: View {
    @State var technique: Technique
    @EnvironmentObject private var subscriptions: SubscriptionStore
    @EnvironmentObject private var practiceAccess: PracticeAccessStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.scenePhase) private var phase
    @AccessibilityFocusState private var instructionFocused: Bool
    @ScaledMetric(relativeTo: .title) private var instructionSize = 30.0
    @State private var showCamera = false
    @State private var showPaywall = false
    @State private var accessError: String?
    @State private var playing = false
    @State private var playbackSpeed = DemonstrationSpeed.normal
    @State private var showSpeedPicker = false
    @State private var step = 0
    @State private var movingForward = true
    @State private var checkingAccess = false

    private var isReadiness: Bool { step >= technique.instructions.count }
    private var pageTitle: String { isReadiness ? "Before you begin" : "Step \(step + 1) of \(technique.instructions.count)" }
    private var transition: AnyTransition {
        reduceMotion ? .identity : .asymmetric(insertion: .opacity.combined(with: .offset(x: movingForward ? 20 : -20)), removal: .opacity)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                ForEach(0...technique.instructions.count, id: \.self) { index in
                    Capsule().fill(index <= step ? CF.yellow : CF.line).frame(height: 5)
                }
            }.padding(.horizontal, 20).padding(.top, 4).padding(.bottom, 10)
                .accessibilityLabel(pageTitle)
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        if !isReadiness {
                            ExerciseDemonstrationView(techniqueID: technique.id, playing: playing && phase == .active && !showCamera && !showPaywall,
                                                      speed: playbackSpeed.rawValue)
                                .id(technique.id).aspectRatio(16.0 / 9.0, contentMode: .fit)
                                .accessibilityIdentifier("demonstration.video")
                            playbackControlsLayout {
                                demonstrationControl(playing ? "Pause" : "Play", icon: playing ? "pause.fill" : "play.fill", id: "demonstration.playback") { playing.toggle() }
                                demonstrationControl(playbackSpeed.label, icon: "chevron.down", id: "demonstration.speed") { showSpeedPicker = true }
                                    .accessibilityLabel("Playback speed")
                                    .accessibilityValue(playbackSpeed.label)
                                    .accessibilityHint("Choose a slower or faster speed")
                            }.fixedSize(horizontal: false, vertical: true)
                        }
                        Group {
                            if isReadiness { readinessCard }
                            else { instructionCard }
                        }.id(step).transition(transition)
                    }.id("instruction-top").padding(.horizontal, 20).padding(.bottom, 16)
                }.onChange(of: step) { _, _ in
                    proxy.scrollTo("instruction-top", anchor: .top)
                    instructionFocused = true
                }
                .onChange(of: technique.id) { _, _ in proxy.scrollTo("instruction-top", anchor: .top) }
            }
        }
        .background(CF.background)
        .navigationTitle(isReadiness ? "Before you begin" : "Learn the movement").navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .safeAreaInset(edge: .bottom, spacing: 0) { navigationControls }
        .fullScreenCover(isPresented: $showCamera) { TrainingCameraView(technique: technique) }
        .sheet(isPresented: $showPaywall, onDismiss: { if subscriptions.hasPro { showCamera = true } }) { PaywallView() }
        .sheet(isPresented: $showSpeedPicker) { speedPicker }
        .alert("Free exercise unavailable", isPresented: Binding(get: { accessError != nil }, set: { if !$0 { accessError = nil } })) {
            Button("Try again") { practiceAccess.refresh() }
            Button("OK", role: .cancel) { }
        } message: { Text(accessError ?? "Please try again.") }
        .onAppear { playing = !reduceMotion }
        .onChange(of: reduceMotion) { _, value in if value { playing = false } }
    }

    private var instructionCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(pageTitle).font(.title3.bold()).foregroundStyle(CF.yellow)
            Text(technique.instructions[step])
                .font(.system(size: instructionSize, weight: .semibold, design: .rounded))
                .dynamicTypeSize(.large ... .accessibility5)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader).accessibilityFocused($instructionFocused)
                .accessibilityIdentifier("instruction.text")
        }.padding(.vertical, 8).frame(maxWidth: .infinity, alignment: .leading)
    }

    private var readinessCard: some View {
        VStack(alignment: .leading, spacing: 24) {
            VStack(alignment: .leading, spacing: 12) {
                Text("Ready to move?").font(.largeTitle.bold())
                    .accessibilityAddTraits(.isHeader).accessibilityFocused($instructionFocused)
                Text(technique.title).font(.title2.weight(.semibold))
                Label("\(technique.durationSeconds) seconds · Your pace", systemImage: "clock")
                    .font(.body).foregroundStyle(CF.muted)
            }
            Text("Clear a little space. Stop if you feel pain or dizziness.")
                .font(.body).foregroundStyle(CF.muted)
            if !subscriptions.hasPro && practiceAccess.hasFreeSession {
                Text("First exercise free").font(.subheadline.weight(.semibold)).foregroundStyle(CF.accent)
            }
        }.fixedSize(horizontal: false, vertical: true)
            .padding(24).frame(maxWidth: .infinity, alignment: .leading)
            .background(CF.surface, in: RoundedRectangle(cornerRadius: 26))
    }

    private var navigationControls: some View {
        let layout = dynamicTypeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 12))
        return Group {
            if isReadiness {
                VStack(spacing: 8) {
                    PrimaryButton(title: checkingAccess ? "Checking…" : "Open camera", icon: "camera") { startExercise() }
                        .disabled(checkingAccess).accessibilityIdentifier("training.ready")
                    Button("Review steps") { changeStep(by: -1) }
                        .font(.body.weight(.semibold)).frame(maxWidth: .infinity, minHeight: 44)
                        .accessibilityIdentifier("instruction.previous")
                }
            } else {
                layout {
                    Button { changeStep(by: -1) } label: {
                        Label("Previous", systemImage: "arrow.left")
                            .font(.title3.bold()).frame(maxWidth: .infinity, minHeight: 64)
                            .background(CF.surface, in: RoundedRectangle(cornerRadius: 18))
                    }.disabled(step == 0).opacity(step == 0 ? 0.4 : 1).accessibilityIdentifier("instruction.previous")
                    PrimaryButton(title: "Next", icon: "arrow.right") { changeStep(by: 1) }
                        .accessibilityIdentifier("instruction.next")
                }
            }
        }.padding(.horizontal, 20).padding(.top, 10).padding(.bottom, 12)
            .background(CF.background)
    }

    private var playbackControlsLayout: AnyLayout {
        dynamicTypeSize >= .accessibility3
            ? AnyLayout(VStackLayout(spacing: 12))
            : AnyLayout(HStackLayout(spacing: 12))
    }

    private func demonstrationControl(_ title: String, icon: String, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) {
                    Image(systemName: icon)
                    Text(title).monospacedDigit()
                }
                VStack(spacing: 8) {
                    Image(systemName: icon)
                    Text(title).monospacedDigit()
                }
            }.font(.title.bold()).padding(.horizontal, 12).padding(.vertical, 16)
                .frame(maxWidth: .infinity, minHeight: 80, maxHeight: .infinity)
                .foregroundStyle(CF.accent).background(CF.surface, in: RoundedRectangle(cornerRadius: 16))
        }.buttonStyle(FlowButtonStyle()).accessibilityIdentifier(id)
    }

    private var speedPicker: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    ForEach(DemonstrationSpeed.allCases) { speed in
                        Button {
                            playbackSpeed = speed
                            showSpeedPicker = false
                        } label: {
                            HStack {
                                Text(speed.label).monospacedDigit()
                                Spacer()
                                if speed == .normal { Text("Normal").font(.title3) }
                                if speed == playbackSpeed { Image(systemName: "checkmark.circle.fill") }
                            }.font(.title.bold()).padding(20).frame(maxWidth: .infinity, minHeight: 72)
                                .foregroundStyle(speed == playbackSpeed ? CF.onAccent : CF.ink)
                                .background(speed == playbackSpeed ? CF.accent : CF.surface, in: RoundedRectangle(cornerRadius: 16))
                        }.buttonStyle(FlowButtonStyle())
                            .accessibilityIdentifier("demonstration.speed.\(speed.id)")
                            .accessibilityAddTraits(speed == playbackSpeed ? .isSelected : [])
                    }
                }.padding(20)
            }.background(CF.background)
                .navigationTitle("Playback speed").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { showSpeedPicker = false }.font(.title3.bold())
                    }
                }
        }.presentationDetents([.large]).presentationDragIndicator(.visible)
    }

    private func changeStep(by offset: Int) {
        movingForward = offset > 0
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.28)) {
            step = min(technique.instructions.count, max(0, step + offset))
        }
    }

    private func startExercise() {
        practiceAccess.refresh()
        // The complimentary exercise works without waiting for App Store products.
        if practiceAccess.hasFreeSession { showCamera = true; return }
        checkingAccess = true
        Task { @MainActor in
            await subscriptions.refreshEntitlements()
            checkingAccess = false
            practiceAccess.refresh()
            if practiceAccess.canStart(hasPro: subscriptions.hasPro) { showCamera = true }
            else if let error = practiceAccess.errorMessage { accessError = error }
            else { showPaywall = true }
        }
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
    @EnvironmentObject private var subscriptions: SubscriptionStore
    @EnvironmentObject private var practiceAccess: PracticeAccessStore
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
    @State private var showPaywall = false
    @State private var accessError: String?
    var body: some View {
        ZStack {
            CF.background.ignoresSafeArea()
            if let result {
                ResultView(result: result, technique: technique, saved: saved, onSave: {
                    saved = history.add(result)
                    if saved { Task { await account.sync(history) } }
                }, onDone: { dismiss() }, onRetry: {
                    let retryLifecycle = lifecycle
                    Task { @MainActor in
                        if !practiceAccess.hasFreeSession { await subscriptions.refreshEntitlements() }
                        guard retryLifecycle == lifecycle else { return }
                        if practiceAccess.canStart(hasPro: subscriptions.hasPro) {
                            if !saved { discardRecording(result) }
                            self.result = nil; saved = false; camera.start()
                        } else if let error = practiceAccess.errorMessage { accessError = error }
                        else { showPaywall = true }
                    }
                })
            } else {
                Color.black.ignoresSafeArea()
                if camera.isReady { CameraPreview(session: camera.session, mirrored: mirror).ignoresSafeArea() }
                LinearGradient(colors: [.black.opacity(0.85), .clear, .black.opacity(0.9)], startPoint: .top, endPoint: .bottom).ignoresSafeArea()
                VStack(spacing: 20) {
                    HStack(alignment: .top, spacing: 16) {
                        Text(technique.title).font(.title2.bold())
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .accessibilityAddTraits(.isHeader).accessibilityIdentifier("training.title")
                        CloseButton { roundTask?.cancel(); camera.stop(); dismiss() }
                    }
                    Spacer(minLength: 0)
                    if let countdown {
                        Text("\(countdown)").font(.system(size: 120, weight: .black, design: .rounded))
                            .accessibilityLabel("Starting in \(countdown)")
                    } else if camera.isRecording {
                        HStack(spacing: 12) {
                            Circle().fill(.red).frame(width: 12, height: 12).accessibilityHidden(true)
                            Text(String(format: "00:%02d", remaining))
                                .font(.system(size: 64, weight: .bold, design: .monospaced))
                                .minimumScaleFactor(0.6).lineLimit(1)
                        }.accessibilityElement(children: .ignore)
                            .accessibilityLabel("Recording. \(remaining) seconds remaining")
                    } else if camera.isAnalyzing {
                        ProgressView("Reviewing…").tint(.white)
                    }
                    else if !camera.isReady {
                        ScrollView {
                            VStack(spacing: 16) {
                                Image(systemName: "camera").font(.system(size: 44, weight: .light)).accessibilityHidden(true)
                                Text(camera.permission == .denied ? "Camera access is off" : "Camera unavailable")
                                    .font(.title2.bold())
                                Text(camera.errorMessage ?? "Allow camera access to begin.")
                                    .font(.body).foregroundStyle(.white.opacity(0.8))
                            }.frame(maxWidth: .infinity).padding(.vertical, 24)
                        }.multilineTextAlignment(.center)
                    }
                    Spacer(minLength: 0)
                    if !camera.isAnalyzing {
                        if camera.isReady {
                            VStack(spacing: 16) {
                                if let error = camera.errorMessage {
                                    Text(error).font(.body).fixedSize(horizontal: false, vertical: true)
                                }
                                if !camera.isRecording && countdown == nil {
                                    Toggle("Save video", isOn: $keepVideo)
                                        .font(.body).tint(Color(red: 0.78, green: 0.94, blue: 0.82))
                                        .accessibilityLabel("Save video on this iPhone")
                                }
                                PrimaryButton(title: camera.isRecording ? "Finish" : countdown != nil ? "Get ready…" : "Start · \(technique.durationSeconds)s", icon: camera.isRecording ? "stop.fill" : "record.circle") {
                                    if camera.isRecording { roundTask?.cancel(); Task { await finish() } } else { beginCountdown() }
                                }.disabled(countdown != nil).accessibilityIdentifier("training.record")
                            }
                        } else if camera.permission == .denied {
                            PrimaryButton(title: "Open Settings", icon: "gearshape") {
                                if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                            }
                        } else if camera.permission == .unknown {
                            PrimaryButton(title: "Enable camera", icon: "camera") { Task { await camera.requestAccess(); camera.start() } }
                        } else if camera.permission == .authorized || camera.permission == .unavailable {
                            PrimaryButton(title: "Try again", icon: "arrow.clockwise") { camera.start() }
                        }
                    }
                }.padding(20).foregroundStyle(.white)
            }
        }.task { await camera.requestAccess(); camera.start() }
        .sheet(isPresented: $showPaywall, onDismiss: {
            if subscriptions.hasPro {
                if let result, !saved { discardRecording(result) }
                result = nil; saved = false; camera.start()
            }
        }) { PaywallView() }
        .alert("Free exercise unavailable", isPresented: Binding(get: { accessError != nil }, set: { if !$0 { accessError = nil } })) {
            Button("Try again") { practiceAccess.refresh() }
            Button("OK", role: .cancel) { }
        } message: { Text(accessError ?? "Please try again.") }
        .onDisappear { lifecycle = UUID(); roundTask?.cancel(); camera.stop(); if let result, !saved { discardRecording(result) } }
        .onChange(of: account.account) { _, _ in
            lifecycle = UUID(); roundTask?.cancel(); camera.stop(); dismiss()
        }
        .onChange(of: phase) { _, state in
            if state != .active { lifecycle = UUID(); roundTask?.cancel(); countdown = nil; camera.stop() }
            else if result == nil { camera.start() }
        }
    }
    private func beginCountdown() {
        guard countdown == nil else { return }
        countdown = 3
        roundTask = Task { @MainActor in
            if !practiceAccess.hasFreeSession { await subscriptions.refreshEntitlements() }
            guard !Task.isCancelled else { countdown = nil; return }
            guard practiceAccess.canStart(hasPro: subscriptions.hasPro) else {
                countdown = nil
                if let error = practiceAccess.errorMessage { accessError = error } else { showPaywall = true }
                return
            }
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
        if let completed {
            _ = practiceAccess.complete(completed, hasPro: subscriptions.hasPro)
            result = completed; camera.stop()
        }
        else if phase == .active { camera.errorMessage = "The recording ended before review. Try the exercise again."; camera.start() }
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
                HStack { Eyebrow(text: "Exercise complete"); Spacer(); CloseButton(action: onDone) }
                Text("Progress at\nyour own pace.").font(CF.display(34)).tracking(-1.2)
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    Text(result.score.map(String.init) ?? "—").font(.system(size: 100, weight: .black, design: .rounded)).foregroundStyle(CF.yellow)
                    if result.score != nil { Text("%").font(.title2).foregroundStyle(CF.muted) }
                }
                Text(result.score == nil ? "Let's take another look." : "Clear tracking").font(.headline)
                Text(result.analysisNote).font(.subheadline).foregroundStyle(CF.muted)
                Eyebrow(text: "Your next focus")
                ForEach(Array(result.cues.enumerated()), id: \.offset) { index, cue in
                    Panel { HStack(alignment: .top, spacing: 16) { Text("0\(index + 1)").font(.system(.caption, design: .monospaced).bold()).foregroundStyle(CF.yellow); Text(cue).font(.body.weight(.medium)) } }
                }
                Text("\(technique.title) · \(result.date.formatted(date: .abbreviated, time: .shortened))").font(.subheadline).foregroundStyle(CF.muted)
                PrimaryButton(title: saved ? "Saved to your log" : "Save to my log", icon: saved ? "checkmark" : "bookmark") { onSave() }.disabled(saved)
                Button("Try again", action: onRetry).font(.body.bold()).frame(maxWidth: .infinity, minHeight: 56).background(CF.surface, in: RoundedRectangle(cornerRadius: 16))
                Button("Back to exercise", action: onDone).font(.body).foregroundStyle(CF.muted).frame(maxWidth: .infinity, minHeight: 52)
            }.padding(24)
        }.background(CF.background)
    }
}
