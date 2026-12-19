import SwiftUI
import AVFoundation
import AVKit
import UIKit
import AuthenticationServices

struct TechniqueDetailView: View {
    let technique: Technique
    private let tutorial: ExerciseTutorial
    @EnvironmentObject private var account: AccountStore
    @State private var liveCoaching = false
    @EnvironmentObject private var subscriptions: SubscriptionStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.scenePhase) private var phase
    @AccessibilityFocusState private var instructionFocused: Bool
    @ScaledMetric(relativeTo: .headline) private var stepNumberSize = 28.0
    @State private var showCamera = false
    @State private var showPaywall = false
    @State private var playing = false
    @State private var playbackSpeed = DemonstrationSpeed.normal
    @State private var showPlaybackSettings = false
    @State private var step = 0
    @State private var fullMovement = false
    @State private var finished = false
    @State private var sequence = 0
    @State private var movingForward = true

    init(technique: Technique) {
        self.technique = technique
        tutorial = ExerciseTutorial(id: technique.id)
    }

    private var focus: TutorialStep? {
        guard !fullMovement, tutorial.steps.indices.contains(step) else { return nil }
        return tutorial.steps[step]
    }
    private var isReadiness: Bool { step >= technique.instructions.count }
    private var coachAccess: CameraCoachAccess { .init(subscriptions: subscriptions, account: account) }
    private var transition: AnyTransition {
        reduceMotion ? .identity : .asymmetric(insertion: .opacity.combined(with: .offset(x: movingForward ? 20 : -20)), removal: .opacity)
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if !isReadiness {
                        demonstration
                        if !fullMovement { stepPicker }
                    }
                    Group {
                        if isReadiness { readinessCard } else { instructionCard }
                    }.id(step).transition(transition)
                }.id("instruction-top").padding(.horizontal, 20).padding(.top, 12).padding(.bottom, 20)
            }.onChange(of: step) { _, _ in
                proxy.scrollTo("instruction-top", anchor: .top)
                instructionFocused = true
            }
            .onChange(of: technique.id) { _, _ in proxy.scrollTo("instruction-top", anchor: .top) }
        }
        .background(CF.background)
        .navigationTitle(isReadiness ? "Before you begin" : technique.title).navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if isReadiness { readinessControls }
        }
        .fullScreenCover(isPresented: $showCamera, onDismiss: { liveCoaching = false }) {
            TrainingCameraView(technique: technique, shareThisSet: coachAccess.permitsSharing(consent: liveCoaching))
        }
        .onChange(of: account.account) { _, _ in liveCoaching = false }
        .onChange(of: coachAccess) { _, access in if access != .ready { liveCoaching = false } }
        .onChange(of: phase) { _, next in if next == .background { liveCoaching = false } }
        .sheet(isPresented: $showPaywall) { PaywallView() }
        .sheet(isPresented: $showPlaybackSettings) { playbackSettings }
        .onAppear { playing = !reduceMotion }
        .onChange(of: reduceMotion) { _, value in if value { playing = false } }
    }

    private var demonstration: some View {
        ExerciseDemonstrationView(
            techniqueID: technique.id,
            playing: playing && !finished && phase == .active && !showCamera && !showPaywall && !showPlaybackSettings,
            speed: playbackSpeed.rawValue, step: focus, sequence: sequence,
            playbackControls: playbackControls, stepControls: stepControls,
            onFinish: { [sequence] in
                if self.sequence == sequence { finished = true }
            }
        )
        .id(technique.id)
    }

    private var playbackControls: some View {
        HStack(spacing: 0) {
            Button {
                if finished {
                    restart()
                    playing = true
                } else {
                    playing.toggle()
                }
            } label: {
                DemonstrationIcon(
                    title: finished ? "Replay" : (playing ? "Pause" : "Play"),
                    symbol: finished ? "arrow.counterclockwise" : (playing ? "pause.fill" : "play.fill"))
            }
            .accessibilityIdentifier("demonstration.playback")
            .accessibilityShowsLargeContentViewer()
            Button {
                showPlaybackSettings = true
            } label: {
                DemonstrationIcon(title: "Playback settings", symbol: "slider.horizontal.3")
            }
            .accessibilityIdentifier("demonstration.speed")
            .accessibilityValue(playbackSpeed.label)
            .accessibilityHint("Choose step by step, full movement, or playback speed.")
            .accessibilityShowsLargeContentViewer()
        }
        .buttonStyle(FlowButtonStyle())
        .foregroundStyle(CF.accent)
        .background(CF.surface.opacity(0.94), in: Capsule())
    }

    private var stepControls: some View {
        HStack {
            Button {
                if fullMovement {
                    fullMovement = false
                    restart()
                } else {
                    changeStep(by: -1)
                }
            } label: {
                DemonstrationIcon(
                    title: fullMovement ? "Step by step" : "Previous",
                    symbol: fullMovement ? "list.number" : "arrow.left"
                )
                .foregroundStyle(CF.accent).background(CF.surface, in: Circle())
            }
            .disabled(!fullMovement && step == 0)
            .opacity(!fullMovement && step == 0 ? 0.45 : 1)
            .accessibilityIdentifier("instruction.previous")
            .accessibilityShowsLargeContentViewer()
            Spacer()
            Button {
                let offset = fullMovement ? technique.instructions.count - step : 1
                fullMovement = false
                changeStep(by: offset)
            } label: {
                DemonstrationIcon(
                    title: fullMovement || step == technique.instructions.count - 1 ? "Get ready" : "Next",
                    symbol: "arrow.right"
                )
                .foregroundStyle(CF.onAccent).background(CF.accent, in: Circle())
            }
            .accessibilityIdentifier("instruction.next")
            .accessibilityShowsLargeContentViewer()
        }
        .buttonStyle(FlowButtonStyle())
    }

    private var modePicker: some View {
        let layout = dynamicTypeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 4)) : AnyLayout(HStackLayout(spacing: 4))
        return layout {
            modeButton("Step by step", full: false)
            modeButton("Full movement", full: true)
        }
        .padding(4).background(CF.surfaceTint, in: RoundedRectangle(cornerRadius: 18))
    }

    private func modeButton(_ title: String, full: Bool) -> some View {
        let selected = fullMovement == full
        return Button {
            showPlaybackSettings = false
            guard !selected else { return }
            fullMovement = full
            restart()
        } label: {
            Text(title).font(.headline).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 4).padding(.vertical, 6)
                .frame(maxWidth: .infinity, minHeight: 46)
                .foregroundStyle(selected ? CF.onAccent : CF.accent)
                .background(selected ? CF.accent : Color.clear, in: RoundedRectangle(cornerRadius: 14))
        }.buttonStyle(FlowButtonStyle())
            .accessibilityIdentifier(full ? "demonstration.full" : "demonstration.steps")
            .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var stepPicker: some View {
        let steps = tutorial.steps
        let layout = dynamicTypeSize >= .xxLarge ? AnyLayout(VStackLayout(spacing: 6)) : AnyLayout(HStackLayout(spacing: 6))
        return layout {
            ForEach(steps.indices, id: \.self) { index in
                let selected = step == index
                let title = steps[index].title
                Button { changeStep(by: index - step) } label: {
                    HStack(spacing: 7) {
                        Text("\(index + 1)").font(.headline.monospacedDigit())
                            .frame(width: stepNumberSize, height: stepNumberSize)
                            .foregroundStyle(CF.accent)
                            .background(selected ? CF.surface : CF.surfaceTint, in: Circle())
                        Text(title).font(.headline).fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .foregroundStyle(selected ? CF.onAccent : CF.ink)
                    .background(selected ? CF.accent : CF.surface, in: RoundedRectangle(cornerRadius: 14))
                }.buttonStyle(FlowButtonStyle())
                    .accessibilityLabel("Step \(index + 1) of \(steps.count), \(title)")
                    .accessibilityIdentifier("instruction.step.\(index + 1)")
                    .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
    }

    private var instructionCard: some View {
        Text(fullMovement ? tutorial.summary : technique.instructions[step])
            .font(.system(.largeTitle, design: .rounded, weight: .semibold))
            .lineSpacing(3)
            .dynamicTypeSize(.large ... .accessibility5)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .foregroundStyle(CF.ink)
            .accessibilityAddTraits(.isHeader).accessibilityFocused($instructionFocused)
            .accessibilityIdentifier("instruction.text")
            .accessibilityValue(fullMovement ? "Full movement" : "Step \(step + 1) of \(technique.instructions.count)")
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
            Text(technique.cameraGuidance)
            Text("Clear a little space. Stop if you feel pain or dizziness.").foregroundStyle(CF.muted)
            Divider()
            VStack(alignment: .leading, spacing: 10) {
                CameraCoachControls(access: coachAccess, enabled: $liveCoaching) { showPaywall = true }
                if !liveCoaching {
                    Text("Practice as often as you like for free. Your iPhone reviews each set with the microphone off.")
                        .foregroundStyle(CF.muted)
                }
            }.font(.body)
        }.fixedSize(horizontal: false, vertical: true)
            .padding(24).frame(maxWidth: .infinity, alignment: .leading)
            .background(CF.surface, in: RoundedRectangle(cornerRadius: 26))
    }

    private var readinessControls: some View {
        VStack(spacing: 8) {
            PrimaryButton(title: "Open camera", icon: "camera") { showCamera = true }
                .accessibilityIdentifier("training.ready")
            Button("Review steps") { changeStep(by: -1) }
                .font(.body.weight(.semibold)).frame(maxWidth: .infinity, minHeight: 44)
                .accessibilityIdentifier("instruction.previous")
        }.padding(.horizontal, 20).padding(.top, 10).padding(.bottom, 12)
            .background(CF.background)
    }

    private var playbackSettings: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    modePicker
                    Text("Playback speed").font(.title2.bold()).padding(.top, 12)
                    ForEach(DemonstrationSpeed.allCases) { speed in
                        Button {
                            playbackSpeed = speed
                            showPlaybackSettings = false
                        } label: {
                            HStack {
                                Text(speed.label).monospacedDigit()
                                Spacer()
                                if speed == .normal { Text("Real time").font(.headline) }
                                if speed == playbackSpeed { Image(systemName: "checkmark.circle.fill") }
                            }.font(.title2.bold()).padding(.horizontal, 18).padding(.vertical, 12)
                                .frame(maxWidth: .infinity, minHeight: 56)
                                .foregroundStyle(speed == playbackSpeed ? CF.onAccent : CF.ink)
                                .background(speed == playbackSpeed ? CF.accent : CF.surface, in: RoundedRectangle(cornerRadius: 16))
                        }.buttonStyle(FlowButtonStyle())
                            .accessibilityIdentifier("demonstration.speed.\(speed.id)")
                            .accessibilityAddTraits(speed == playbackSpeed ? .isSelected : [])
                    }
                }.padding(20)
            }.background(CF.background)
                .navigationTitle("Playback settings").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { showPlaybackSettings = false }.font(.headline)
                    }
                }
        }.presentationDetents(dynamicTypeSize.isAccessibilitySize ? [.large] : [.height(640), .large])
            .presentationDragIndicator(.visible)
    }

    private func restart() {
        sequence += 1
        finished = false
    }

    private func changeStep(by offset: Int) {
        movingForward = offset > 0
        restart()
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.28)) {
            step = min(technique.instructions.count, max(0, step + offset))
        }
    }

}

/// The same choices appear before opening the camera and in its preview.
private struct CameraCoachControls: View {
    @EnvironmentObject private var account: AccountStore
    let access: CameraCoachAccess
    @Binding var enabled: Bool
    var inPreview = false
    let viewPlans: () -> Void

    var body: some View {
        switch access {
        case .upgrade:
            Button(action: viewPlans) {
                HStack(spacing: 10) {
                    Label("Camera Coach", systemImage: "waveform")
                    Spacer(minLength: 0)
                    Text("Pro")
                    Image(systemName: "chevron.right").accessibilityHidden(true)
                }
                .font(.headline).padding(.horizontal, 16).padding(.vertical, 14)
                .frame(maxWidth: .infinity, minHeight: 54)
                .foregroundStyle(CF.accent).background(CF.surfaceTint, in: RoundedRectangle(cornerRadius: 16))
            }.buttonStyle(FlowButtonStyle())
                .accessibilityHint("View plans for live voice coaching and no ads")
                .accessibilityIdentifier("training.coachPlans")
        case .unavailable:
            Text("Camera Coach isn’t set up in this build.")
        case .accountMismatch:
            Text("Ads are off. To use Camera Coach, sign in with the account you used to subscribe or contact support.")
                .fixedSize(horizontal: false, vertical: true)
        case .signIn:
            VStack(alignment: .leading, spacing: 8) {
                Text("Sign in to use Camera Coach.")
                SignInWithAppleButton(.signIn, onRequest: account.prepareAppleRequest) { response in
                    Task { await account.completeAppleSignIn(response) }
                }.signInWithAppleButtonStyle(inPreview ? .white : .black).frame(height: 52).disabled(account.isBusy)
                if let error = account.errorMessage { Text(error) }
            }
        case .ready:
            LiveCoachChoice(enabled: $enabled)
            if !inPreview {
                Text(enabled ? "Flo will watch and speak during this set." : "Turn on live coaching to hear Flo’s tips as you move.")
            }
        }
    }
}

/// Opt in separately for each set, even if iOS already grants microphone access.
struct LiveCoachChoice: View {
    @Binding var enabled: Bool
    @EnvironmentObject private var subscriptions: SubscriptionStore
    @EnvironmentObject private var account: AccountStore
    @State private var confirm = false
    @State private var denied = false
    @State private var requesting = false
    @State private var permissionTask: Task<Void, Never>?
    @Environment(\.scenePhase) private var phase

    var body: some View {
        Toggle("Camera Coach with Flo", isOn: Binding(get: { enabled }, set: { value in
            if value { confirm = true } else { enabled = false }
        }))
        .font(.headline)
        .accessibilityIdentifier("training.liveCoach")
        .disabled(requesting)
        .alert("Share camera and microphone?", isPresented: $confirm) {
            Button("Share for this set") {
                guard let accountID = account.account?.cloudUserID else { return }
                requesting = true
                permissionTask = Task { @MainActor in
                    defer { requesting = false }
                    await subscriptions.refreshEntitlements()
                    guard !Task.isCancelled, account.account?.cloudUserID == accountID,
                          CameraCoachAccess(subscriptions: subscriptions, account: account) == .ready else { return }
                    let allowed = await AVCaptureDevice.requestAccess(for: .audio)
                    guard !Task.isCancelled, account.account?.cloudUserID == accountID,
                          CameraCoachAccess(subscriptions: subscriptions, account: account) == .ready else { return }
                    enabled = allowed
                    denied = !allowed
                }
            }
            Button("Keep on iPhone", role: .cancel) {}
        } message: {
            Text("Flo uses OpenAI’s GPT-Live-1.2 for spoken tips. During this set, OpenAI receives live video, microphone audio and the exercise name. OpenAI may keep safety logs, typically for 30 days. Saving video is separate.\n\nFlo can miss movements and cannot judge your safety. Keep other people out of view. You can stop sharing at any time.")
        }
        .onDisappear { cancelRequest() }
        .onChange(of: phase) { _, state in
            if state == .background { cancelRequest(); enabled = false }
        }
        .alert("Microphone access is off", isPresented: $denied) {
            Button("Open Settings") {
                if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
            }
            Button("Use local review", role: .cancel) {}
        } message: {
            Text("Enable the microphone in Settings for live coaching. Local review works without it.")
        }
    }

    private func cancelRequest() {
        permissionTask?.cancel()
        permissionTask = nil
        requesting = false
        confirm = false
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
        // A tall display must still show the full frame received by the coach.
        view.previewLayer.videoGravity = .resizeAspect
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
    @StateObject private var coach = LiveCoach()
    @State var shareThisSet: Bool

    @EnvironmentObject private var history: HistoryStore
    @EnvironmentObject private var account: AccountStore
    @EnvironmentObject private var subscriptions: SubscriptionStore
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
    private var coachAccess: CameraCoachAccess { .init(subscriptions: subscriptions, account: account) }
    var body: some View {
        ZStack {
            CF.background.ignoresSafeArea()
            if let result {
                ResultView(result: result, technique: technique, saved: saved, onSave: {
                    saved = history.add(result)
                    if saved { Task { await account.sync(history) } }
                }, onDone: { dismiss() }, onRetry: {
                    guard phase == .active, !account.isLocked else { return }
                    if !saved { discardRecording(result) }
                    self.result = nil
                    saved = false
                    shareThisSet = false
                    camera.start()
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
                        CloseButton { stopSession(); dismiss() }
                    }
                    if camera.isRecording && shareThisSet { coachStatus }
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
                        // The microphone prompt can temporarily stop the preview. Keep the permission task alive.
                        if camera.permission == .authorized && !camera.isRecording && countdown == nil {
                            CameraCoachControls(access: coachAccess, enabled: $shareThisSet, inPreview: true) {
                                stopSession()
                                showPaywall = true
                            }.tint(CF.accent).disabled(!camera.isReady)
                        }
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
                                PrimaryButton(title: camera.isRecording ? "Finish" : countdown != nil ? "Get ready…" : (shareThisSet ? "Start with Flo" : "Start · \(technique.durationSeconds)s"), icon: camera.isRecording ? "stop.fill" : "record.circle") {
                                    if camera.isRecording { roundTask?.cancel(); Task { await finish() } } else { beginCountdown() }
                                }.disabled(countdown != nil).accessibilityIdentifier("training.record")
                            }
                        } else if camera.permission == .denied {
                            PrimaryButton(title: "Open Settings", icon: "gearshape") {
                                if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                            }
                        } else if camera.permission == .unknown {
                            PrimaryButton(title: "Enable camera", icon: "camera") { Task { await requestCamera() } }
                        } else if camera.permission == .authorized || camera.permission == .unavailable {
                            PrimaryButton(title: "Try again", icon: "arrow.clockwise") { camera.start() }
                        }
                    }
                }.padding(20).foregroundStyle(.white)
            }
        }.task { await requestCamera() }
        .sheet(isPresented: $showPaywall, onDismiss: {
            if phase == .active && !account.isLocked && result == nil { camera.start() }
        }) { PaywallView() }
        .onChange(of: coachAccess) { _, access in
            // A revoked entitlement ends sharing immediately. Local recording can continue.
            if access != .ready { shareThisSet = false; coach.stop() }
        }
        .onChange(of: camera.isRecording) { _, active in
            if !active { shareThisSet = false; coach.stop() }
        }
        .onDisappear { stopSession(); if let result, !saved { discardRecording(result) } }
        .onChange(of: account.account) { previous, current in
            // Signing in from the idle preview exposes the opt-in toggle, never sharing by itself.
            shareThisSet = false
            if previous == nil && current != nil && countdown == nil && !camera.isRecording && !camera.isAnalyzing && result == nil { return }
            stopSession(); dismiss()
        }
        .onChange(of: phase) { _, state in
            if state == .background { shareThisSet = false }
            if state != .active { stopSession() }
            else if result == nil && !account.isLocked && !showPaywall { camera.start() }
        }
        .onChange(of: account.isLocked) { _, locked in
            if locked { shareThisSet = false; stopSession() }
            else if phase == .active && result == nil && !showPaywall { camera.start() }
        }
    }
    @ViewBuilder private var coachStatus: some View {
        VStack(alignment: .leading, spacing: 8) {
            switch coach.state {
            case .connecting:
                Label("Connecting Flo · Camera and mic", systemImage: "video.fill")
            case .live:
                Label("Flo is live · Camera and mic", systemImage: "waveform")
                if !coach.caption.isEmpty {
                    Text(coach.caption).font(.body).lineLimit(3).truncationMode(.head)
                }
            case .failed(let message):
                Text(message)
            case .idle: EmptyView()
            }
            if coach.state == .live || coach.state == .connecting {
                Button("Stop sharing") { coach.stop(); shareThisSet = false }
                    .font(.headline).frame(minHeight: 44)
                    .accessibilityIdentifier("training.stopSharing")
            }
        }
        .font(.headline)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14).background(.black.opacity(0.78), in: RoundedRectangle(cornerRadius: 16))
    }

    private func requestCamera() async {
        await camera.requestAccess()
        guard !Task.isCancelled, phase == .active, !account.isLocked,
              camera.permission == .authorized else { return }
        camera.start()
    }

    private func stopSession() {
        lifecycle = UUID()
        roundTask?.cancel()
        countdown = nil
        if camera.isRecording || camera.isAnalyzing { shareThisSet = false }
        coach.stop()
        camera.stop()
    }

    private func beginCountdown() {
        guard countdown == nil else { return }
        let requestedCoach = shareThisSet
        countdown = 3
        roundTask = Task { @MainActor in
            if requestedCoach {
                await subscriptions.refreshEntitlements()
                guard !Task.isCancelled else { return }
                guard coachAccess.permitsSharing(consent: shareThisSet) else {
                    shareThisSet = false
                    countdown = nil
                    return
                }
            }
            for value in (1...3).reversed() {
                guard !Task.isCancelled else { countdown = nil; return }
                countdown = value
                if haptics { UIImpactFeedbackGenerator(style: .medium).impactOccurred() }
                try? await Task.sleep(for: .seconds(1))
            }
            countdown = nil
            guard !Task.isCancelled, phase == .active, !account.isLocked else { return }
            guard !requestedCoach || coachAccess.permitsSharing(consent: shareThisSet) else { return }
            camera.startRecording(liveCoaching: requestedCoach)
            guard camera.isRecording else { return }
            if requestedCoach, let accountID = account.account?.cloudUserID {
                coach.start(technique: technique, camera: camera, accountID: accountID)
            }
            for value in stride(from: technique.durationSeconds, through: 1, by: -1) {
                guard !Task.isCancelled, camera.isRecording else { return }
                remaining = value
                try? await Task.sleep(for: .seconds(1))
            }
            guard !Task.isCancelled else { return }
            await finish()
        }
    }
    private func finish() async {
        guard camera.isRecording else { return }
        coach.stop()
        shareThisSet = false
        let currentLifecycle = lifecycle
        let completed = await camera.finishRecording(technique: technique, keepVideo: keepVideo, stance: stance)
        guard currentLifecycle == lifecycle else { if let completed { discardRecording(completed) }; return }
        if let completed {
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
