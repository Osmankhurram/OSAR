import SwiftUI

enum DemonstrationSpeed: Double, CaseIterable, Identifiable {
    case quarter = 0.25, half = 0.5, threeQuarter = 0.75, normal = 1, oneAndQuarter = 1.25, oneAndHalf = 1.5

    var id: String { rawValue == 1 ? "1" : String(rawValue) }
    var label: String { "\(id)×" }
}

/// Fractions of Flo's motion cycle. A range may cross the loop boundary,
/// e.g. alternating legs after demonstrating the first marching step.
struct TutorialStep: Equatable {
    let title: String
    let range: ClosedRange<Double>
    let preview: Double

    var isSetup: Bool { range.lowerBound == range.upperBound }

    init(_ title: String, _ range: ClosedRange<Double>, preview: Double) {
        self.title = title
        self.range = range
        self.preview = preview
    }
}

struct ExerciseTutorial {
    let steps: [TutorialStep]
    let summary: String

    init(id: String) {
        // Use the actual change of direction in the rig, not equal thirds.
        // An exercise with two sides reaches its first peak near one quarter.
        func actions(_ first: String, _ second: String, split: Double = 0.5,
                     firstPose: Double? = nil, secondPose: Double = 0.75,
                     end: Double = 1) -> [TutorialStep] {
            [TutorialStep("Start", 0...0, preview: 0),
             TutorialStep(first, 0...split, preview: firstPose ?? split),
             TutorialStep(second, split...end, preview: secondPose)]
        }
        switch id {
        case "march":
            steps = actions("Lift", "Switch", firstPose: 0.245, secondPose: 0.745, end: 1.5)
            summary = "Lift one knee, set your foot down, then switch legs."
        case "seated-march":
            steps = actions("Lift", "Switch", split: 0.245, secondPose: 0.745)
            summary = "Hold the seat. Lift and lower one knee at a time."
        case "weight-shift":
            steps = actions("Shift", "Switch", split: 0.25)
            summary = "Shift gently from side to side with both feet planted."
        case "side-step":
            steps = actions("Step", "Return", firstPose: 0.25)
            summary = "Step sideways, bring your feet closer, then step back the other way."
        case "mini-squat":
            steps = actions("Bend", "Rise")
            summary = "Bend your knees and hips a little, then stand tall again."
        case "heel-raise":
            steps = actions("Lift", "Lower")
            summary = "Lift both heels, then lower them gently to the floor."
        case "arm-raise":
            steps = actions("Lift", "Lower")
            summary = "Lift both arms out to the sides, up to shoulder height. Lower slowly."
        case "knee-extension":
            steps = actions("Extend", "Switch", split: 0.25)
            summary = "Straighten one knee, lower your foot, then switch legs."
        case "sit-to-stand":
            steps = actions("Stand", "Sit", secondPose: 0.8)
            summary = "Lean forward, stand up slowly, then sit back down gently."
        case "seated-side-bend":
            steps = actions("Tilt", "Switch", split: 0.25)
            summary = "Tilt gently to one side, sit tall, then tilt the other way."
        case "seated-reach":
            // Teach one reach and its return. The opposite arm starts in the
            // second half of the cycle, which plays in Full movement.
            steps = actions("Reach", "Lower", split: 0.25, secondPose: 0.35, end: 0.5)
            summary = "Reach diagonally forward, lower your arm, then switch sides."
        case "seated-row":
            // The repeating row begins with extended arms. Teach the reach first.
            steps = [TutorialStep("Start", 0.5...0.5, preview: 0.5),
                     TutorialStep("Reach", 0.5...1, preview: 1),
                     TutorialStep("Pull", 0...1, preview: 0.5)]
            summary = "Reach both arms forward, pull your elbows back, then reach again."
        case "bicep-curl":
            steps = actions("Curl", "Lower")
            summary = "Bend your elbows to lift both hands, then lower them slowly."
        case "front-raise":
            steps = actions("Lift", "Lower")
            summary = "Lift both arms forward, up to shoulder height. Lower slowly."
        case "shoulder-shrug":
            steps = actions("Lift", "Relax")
            summary = "Lift your shoulders toward your ears, then let them relax."
        case "side-leg-raise":
            steps = actions("Lift", "Switch", split: 0.25)
            summary = "Hold on. Lift one leg to the side, lower it, then switch legs."
        case "hamstring-curl":
            steps = actions("Bend", "Switch", split: 0.25)
            summary = "Hold on. Lift one heel behind you, lower it, then switch legs."
        case "side-tap":
            steps = actions("Tap", "Switch", split: 0.25)
            summary = "Hold on. Tap to the side, bring your foot back, then switch feet."
        case "forward-tap":
            steps = actions("Tap", "Switch", split: 0.25)
            summary = "Hold on. Tap forward, bring your foot back, then switch feet."
        case "supported-knee-lift":
            steps = actions("Lift", "Switch", split: 0.335)
            summary = "Hold on. Lift one knee, pause, lower your foot, then switch legs."
        default:
            steps = []
            summary = ""
        }
    }
}

/// Keep the touch area stable so the controls stay clear of Flo at large text sizes.
struct DemonstrationIcon: View {
    let title: String
    let symbol: String

    var body: some View {
        Label(title, systemImage: symbol)
            .labelStyle(.iconOnly)
            .font(.title2.weight(.semibold))
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            .frame(width: 48, height: 48)
            .contentShape(Rectangle())
    }
}

/// Renders the same coach at every speed and camera angle, even while offline.
struct ExerciseDemonstrationView<PlaybackControls: View, StepControls: View>: View {
    let techniqueID: String
    var playing: Bool
    var speed: Double
    let step: TutorialStep?
    let sequence: Int
    let playbackControls: PlaybackControls
    let stepControls: StepControls
    let onFinish: () -> Void
    @State private var showsControls = true
    @State private var angle = StudioAngle.guided
    @State private var zoomSteps = false
    @State private var zoomLoop = true

    private var zoomed: Bool { angle == .guided && (step == nil ? zoomLoop : zoomSteps) }

    var body: some View {
        TechniqueSimulationView(
            techniqueID: techniqueID, animated: playing, speed: speed, angle: angle,
            step: step, focusMovement: zoomed, sequence: sequence,
            onFinish: onFinish, onRotate: { angle = $0 }
        )
        .aspectRatio(CGFloat(ComboTechniqueRig.playerAspect), contentMode: .fit)
        .background(LinearGradient(colors: [CF.studio, CF.surfaceTint], startPoint: .top, endPoint: .bottom))
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .contentShape(Rectangle())
        .onTapGesture { showsControls.toggle() }
        .accessibilityElement(children: .ignore)
        .accessibilityIdentifier("demonstration.video")
        .accessibilityLabel("Flo demonstrating \(Technique.find(techniqueID).title)")
        .accessibilityValue("\(playing ? "Playing" : "Paused"), \(angle.label), \(zoomed ? "Close-up" : "Full body")")
        .accessibilityHint("Double-tap to \(showsControls ? "hide" : "show") controls. Swipe up or down to change the viewing angle.")
        .accessibilityAction { showsControls.toggle() }
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: angle = angle.adjusted(by: 1)
            case .decrement: angle = angle.adjusted(by: -1)
            @unknown default: break
            }
        }
        .overlay {
            if showsControls {
                VStack {
                    HStack {
                        playbackControls
                        Spacer()
                        cameraControls
                    }
                    Spacer()
                    stepControls
                }.padding(12)
            }
        }
        .onChange(of: sequence) { _, _ in showsControls = true }
    }

    private var cameraControls: some View {
        HStack(spacing: 0) {
            viewMenu
            Button {
                let target = !zoomed
                if step == nil { zoomLoop = target } else { zoomSteps = target }
                angle = .guided
            } label: {
                DemonstrationIcon(
                    title: zoomed ? "Full body" : "Close-up",
                    symbol: zoomed ? "minus.magnifyingglass" : "plus.magnifyingglass")
            }
            .buttonStyle(FlowButtonStyle())
            .accessibilityIdentifier("demonstration.zoom")
            .accessibilityHint("Switches to the suggested camera angle.")
            .accessibilityShowsLargeContentViewer()
        }
        .foregroundStyle(CF.accent)
        .background(CF.surface.opacity(0.94), in: Capsule())
    }

    private var viewMenu: some View {
        Menu {
            ForEach(StudioAngle.presets, id: \.self) { view in
                Button {
                    angle = view
                } label: {
                    if angle == view { Label(view.label, systemImage: "checkmark") } else { Text(view.label) }
                }
            }
        } label: {
            DemonstrationIcon(title: "View angle", symbol: "rotate.3d")
        }
        .accessibilityLabel("View angle")
        .accessibilityValue(angle.label)
        .accessibilityIdentifier("demonstration.angle")
    }
}
