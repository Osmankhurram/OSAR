import Foundation

struct Technique: Identifiable, Codable, Hashable {
    let id: String
    let title: String
    let subtitle: String
    let punches: [String]
    let durationSeconds: Int
    let category: String
    let assetName: String
    let instructions: [String]

    // Keep the stored field name `punches` so older exported Technique records still decode.
    // For the current catalog it holds short exercise steps.
    static let catalog: [Technique] = [
        .init(id: "march", title: "Gentle marching", subtitle: "Hip flexors · Quads", punches: ["Lift", "Lower", "Alternate"], durationSeconds: 20, category: "Mobility", assetName: "march", instructions: ["Stand tall near a wall or stable surface for support.", "Lift one knee a little, then place your foot down gently.", "Alternate legs at your own pace. Small steps are enough."]),
        .init(id: "weight-shift", title: "Weight shifts", subtitle: "Balance · Core", punches: ["Shift", "Center", "Repeat"], durationSeconds: 20, category: "Balance", assetName: "weight-shift", instructions: ["Stand with feet apart near a wall for support.", "Keep both feet on the floor and gently shift toward one side.", "Return to the middle, then shift the other way. Keep it small."]),
        .init(id: "side-step", title: "Side steps", subtitle: "Glutes · Balance", punches: ["Step", "Together", "Return"], durationSeconds: 25, category: "Balance", assetName: "side-step", instructions: ["Stand tall near a wall, with room to step each way.", "Step sideways a little. Bring your other foot closer without crossing.", "Step back the other way slowly, keeping your hips level."]),
        .init(id: "mini-squat", title: "Mini squats", subtitle: "Quads · Glutes", punches: ["Bend", "Pause", "Rise"], durationSeconds: 20, category: "Strength", assetName: "mini-squat", instructions: ["Stand with feet hip-width apart. Hold a steady support if needed.", "Bend your hips and knees a little. Keep your knees facing forward.", "Rise slowly from a comfortable bend until you stand tall."]),
        .init(id: "heel-raise", title: "Heel raises", subtitle: "Calves · Ankles", punches: ["Lift", "Pause", "Lower"], durationSeconds: 20, category: "Strength", assetName: "heel-raise", instructions: ["Stand with feet hip-width apart near a stable surface for support.", "Slowly lift both heels, keeping the balls of your feet on the floor.", "Lower your heels gently. Use a small, comfortable range."]),
        .init(id: "arm-raise", title: "Gentle arm raises", subtitle: "Shoulders · Upper back", punches: ["Raise", "Pause", "Lower"], durationSeconds: 20, category: "Mobility", assetName: "arm-raise", instructions: ["Stand comfortably with your arms relaxed by your sides.", "Keep elbows soft. Lift both arms out to the sides, up to shoulder height.", "Lower both arms slowly. Keep the movement comfortable."]),
        .init(id: "seated-march", title: "Seated march", subtitle: "Hips · Thighs",
              punches: ["Lift", "Lower", "Switch"], durationSeconds: 20, category: "Chair", assetName: "seated-march",
              instructions: [
                "Sit tall on a firm, steady chair without wheels. Place both feet flat.",
                "Hold the seat for support. Lift one knee a little, keeping it bent.",
                "Set your foot down gently. Repeat on the other side."
              ]),
        .init(id: "knee-extension", title: "Knee extensions", subtitle: "Thighs · Knees",
              punches: ["Straighten", "Lower", "Switch"], durationSeconds: 25, category: "Chair", assetName: "knee-extension",
              instructions: [
                "Sit tall on a steady chair without wheels. Start with both feet flat.",
                "Keep your thigh on the seat. Straighten one knee as far as feels easy.",
                "Lower your foot to the floor. Switch legs."
              ]),
        .init(id: "sit-to-stand", title: "Sit to stand", subtitle: "Thighs · Glutes",
              punches: ["Lean", "Stand", "Sit"], durationSeconds: 30, category: "Chair", assetName: "sit-to-stand",
              instructions: [
                "Set a sturdy chair without wheels against a wall. Sit forward, feet flat and hip-width apart.",
                "Lean forward a little. Stand slowly, using your hands if needed.",
                "Once steady, bend your knees and reach your hips back. Sit down gently."
              ]),
        .init(id: "seated-side-bend", title: "Seated side bends", subtitle: "Waist · Core",
              punches: ["Tilt", "Center", "Switch"], durationSeconds: 25, category: "Chair", assetName: "seated-side-bend",
              instructions: [
                "Sit tall on a sturdy, armless chair without wheels. Keep both feet flat.",
                "Tilt a little to one side. Keep both hips on the seat.",
                "Slowly sit tall again, then tilt to the other side."
              ]),
        .init(id: "seated-reach", title: "Seated reaches", subtitle: "Arms · Shoulders",
              punches: ["Reach", "Lower", "Switch"], durationSeconds: 25, category: "Chair", assetName: "seated-reach",
              instructions: [
                "Sit tall on a steady chair without wheels, feet flat and arms relaxed.",
                "Reach one arm diagonally forward and out, no higher than your shoulder.",
                "Lower your arm slowly to your side. Keep both hips on the chair."
              ]),
        .init(id: "seated-row", title: "Seated rows", subtitle: "Arms · Upper back",
              punches: ["Reach", "Pull", "Repeat"], durationSeconds: 20, category: "Chair", assetName: "seated-row",
              instructions: [
                "Sit upright on a steady chair without wheels. Keep both feet flat.",
                "Reach both arms forward at chest height. Keep your shoulders relaxed.",
                "Draw your elbows back by your sides. Slowly reach forward again."
              ]),
        .init(id: "bicep-curl", title: "Bicep curls", subtitle: "Arms · Elbows",
              punches: ["Curl", "Pause", "Lower"], durationSeconds: 20, category: "Strength", assetName: "bicep-curl",
              instructions: [
                "Stand comfortably, arms by your sides and palms facing forward.",
                "Keep elbows at your sides. Curl both hands toward your shoulders.",
                "Pause briefly. Slowly lower both hands."
              ]),
        .init(id: "front-raise", title: "Front arm raises", subtitle: "Shoulders · Arms",
              punches: ["Lift", "Pause", "Lower"], durationSeconds: 20, category: "Mobility", assetName: "front-raise",
              instructions: [
                "Stand tall with your arms relaxed and room in front of you.",
                "Lift both arms forward with soft elbows. Stop at shoulder level or lower.",
                "Slowly lower your arms. Keep breathing comfortably."
              ]),
        .init(id: "shoulder-shrug", title: "Shoulder shrugs", subtitle: "Shoulders · Upper back",
              punches: ["Lift", "Pause", "Relax"], durationSeconds: 20, category: "Mobility", assetName: "shoulder-shrug",
              instructions: [
                "Stand comfortably, facing forward. Let your arms hang by your sides.",
                "Gently lift both shoulders toward your ears. Keep your head still.",
                "Pause briefly, then slowly relax both shoulders."
              ]),
        .init(id: "side-leg-raise", title: "Side leg raises", subtitle: "Hips · Glutes",
              punches: ["Lift", "Lower", "Switch"], durationSeconds: 25, category: "Strength", assetName: "side-leg-raise",
              instructions: [
                "Hold a sturdy support. Stand tall with room on both sides.",
                "Stay tall, toes forward. Lift one leg a little to the side.",
                "Lower your foot slowly. Once steady, switch legs while holding on."
              ]),
        .init(id: "hamstring-curl", title: "Hamstring curls", subtitle: "Thighs · Knees",
              punches: ["Bend", "Lower", "Switch"], durationSeconds: 25, category: "Strength", assetName: "hamstring-curl",
              instructions: [
                "Hold a sturdy support. Stand tall with space behind you.",
                "Keep knees close. Bend one knee to lift your heel behind you.",
                "Lower your foot gently. Once steady, switch legs while holding on."
              ]),
        .init(id: "side-tap", title: "Side toe taps", subtitle: "Balance · Hips",
              punches: ["Tap", "Return", "Switch"], durationSeconds: 25, category: "Balance", assetName: "side-tap",
              instructions: [
                "Hold a sturdy support. Leave room to move your feet on both sides.",
                "Move one foot a little to the side and tap your toes on the floor.",
                "Hold on and bring your foot back. When steady, tap the other way."
              ]),
        .init(id: "forward-tap", title: "Forward toe taps", subtitle: "Balance · Legs",
              punches: ["Tap", "Return", "Switch"], durationSeconds: 25, category: "Balance", assetName: "forward-tap",
              instructions: [
                "Stand tall holding a sturdy support. Clear the floor in front of you.",
                "Reach one foot a little forward and lightly tap your toes on the floor.",
                "Bring your foot back. Once steady, switch feet while holding on."
              ]),
        .init(id: "supported-knee-lift", title: "Supported knee lifts", subtitle: "Balance · Hips",
              punches: ["Lift", "Pause", "Switch"], durationSeconds: 30, category: "Balance", assetName: "supported-knee-lift",
              instructions: [
                "Stand tall and hold on to a sturdy support throughout.",
                "Lift one knee slightly. Pause briefly if comfortable.",
                "Set your foot down gently. Once steady, switch legs."
              ])
    ]

    var requiresChair: Bool { category == "Chair" }

    var usesSupport: Bool {
        switch id {
        case "side-leg-raise", "hamstring-curl", "side-tap", "forward-tap", "supported-knee-lift": return true
        default: return false
        }
    }

    var prefersAngledCamera: Bool {
        switch id {
        case "knee-extension", "sit-to-stand", "mini-squat", "hamstring-curl", "forward-tap",
             "seated-row", "bicep-curl", "front-raise": return true
        default: return false
        }
    }

    var cameraGuidance: String {
        guard prefersAngledCamera else { return "Place your phone in front of you with your whole body in view." }
        if ["seated-row", "bicep-curl", "front-raise"].contains(id) {
            return "Place your phone slightly to one side so both elbows and hands are visible."
        }
        return "Place your phone slightly to one side so both knees and feet are visible."
    }

    // Old results keep their original identity; they are never relabeled as senior exercises.
    private static let legacyCatalog: [Technique] = [
        .init(id: "jab", title: "The jab", subtitle: "Find your range. Set your rhythm.", punches: ["1"], durationSeconds: 20, category: "FOUNDATION", assetName: "jab", instructions: ["Keep your rear hand by your cheek.", "Send your lead hand straight out.", "Bring it straight back to your guard."]),
        .init(id: "cross", title: "The cross", subtitle: "Turn your body. Let the hand follow.", punches: ["2"], durationSeconds: 20, category: "FOUNDATION", assetName: "cross", instructions: ["Start in a balanced guard.", "Turn your rear heel and hip together.", "Extend without locking your elbow. Reset."]),
        .init(id: "hook", title: "The hook", subtitle: "A short arc. A strong connection.", punches: ["3"], durationSeconds: 20, category: "FOUNDATION", assetName: "hook", instructions: ["Keep your elbow softly bent.", "Turn your lead foot, hip, and shoulder.", "Keep the arc short. Return to guard."]),
        .init(id: "one-two", title: "The one–two", subtitle: "Two movements. One smooth flow.", punches: ["1", "2"], durationSeconds: 25, category: "COMBINATION", assetName: "one-two", instructions: ["Send the jab out and back.", "Follow with your cross as the jab returns.", "Reset your stance before repeating."]),
        .init(id: "one-two-hook", title: "Jab · cross · hook", subtitle: "Build the sequence. Own the rhythm.", punches: ["1", "2", "3"], durationSeconds: 30, category: "COMBINATION", assetName: "one-two-hook", instructions: ["Start slowly with a jab, then a cross.", "Turn back into a compact lead hook.", "Keep your free hand up throughout."]),
        .init(id: "slip-cross", title: "Slip · cross", subtitle: "Move off the line. Come back sharp.", punches: ["S", "2"], durationSeconds: 25, category: "COMBINATION", assetName: "slip-cross", instructions: ["Bend your knees slightly in guard.", "Move your head a little off the center line.", "Return with a controlled cross. Reset."])
    ]
    static func find(_ id: String) -> Technique {
        if let technique = (catalog + legacyCatalog).first(where: { $0.id == id }) { return technique }
        return .init(id: id, title: "Previous exercise", subtitle: "Saved from an earlier program.", punches: [], durationSeconds: 20, category: "History", assetName: "march", instructions: [])
    }

}

struct MovementMetric: Identifiable, Codable, Hashable {
    let id: String
    let title: String
    let value: Double
    let unit: String
}

struct TrainingResult: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var date: Date = Date()
    let techniqueID: String
    let score: Int?
    let cues: [String]
    let metrics: [MovementMetric]
    let analysisNote: String
    var recordingFilename: String?
    var technique: Technique { Technique.find(techniqueID) }
}

struct UserAccount: Codable, Equatable {
    let appleUserID: String
    var displayName: String
    var email: String?
    var cloudUserID: UUID?
}

struct PosePoint: Codable, Hashable {
    let x: Double
    let y: Double
    let confidence: Double
    func distance(to other: PosePoint) -> Double { hypot(x - other.x, y - other.y) }
}

struct PoseFrame: Codable {
    let time: Double
    let joints: [String: PosePoint]
    func reliable(_ key: String) -> PosePoint? {
        // The portrait camera provides normalized landmarks. Reject off-screen or
        // non-finite values before computing any distances or joint angles.
        guard let p = joints[key], (0.45...1).contains(p.confidence),
              (0...1).contains(p.x), (0...1).contains(p.y) else { return nil }
        return p
    }
}

/// Uses the existing on-device pose pipeline for observable movement cues.
/// The percentage is tracking coverage, never a validated exercise-accuracy or safety grade.
enum PoseFeedback {
    static func evaluate(frames: [PoseFrame], sampledFrames: Int, techniqueID: String, stance: String = "Orthodox") -> TrainingResult {
        let note = "Experimental 2D movement feedback. The percentage shows clear tracking, not exercise accuracy. Camera angle affects results. This cannot assess balance safety, pain, or medical suitability."
        let required = TechniqueEvidence.requiredJoints(for: techniqueID)
        let usable = frames.filter { frame in
            frame.time.isFinite && required.allSatisfy { frame.reliable($0) != nil }
        }.sorted { $0.time < $1.time }
        let coverage = min(1, Double(usable.count) / Double(max(sampledFrames, 1)))
        guard !required.isEmpty, usable.count >= 8, coverage >= 0.6,
              let first = usable.first, let last = usable.last, last.time - first.time >= 2 else {
            return TrainingResult(techniqueID: techniqueID, score: nil,
                cues: ["Set the phone on a steady surface so your whole body is visible.", "Use good light and move at a comfortable pace."],
                metrics: [], analysisNote: "Not enough clear movement to give feedback. " + note)
        }
        let evidence = TechniqueEvidence.evaluate(frames: usable, techniqueID: techniqueID, stance: stance)
        let metrics = [MovementMetric(id: "coverage", title: "Clear tracking", value: coverage * 100, unit: "%")] + evidence.metrics
        guard evidence.matched else {
            return TrainingResult(techniqueID: techniqueID, score: nil, cues: evidence.cues,
                metrics: metrics, analysisNote: "The selected movement wasn't clear enough to review. " + note)
        }
        return TrainingResult(techniqueID: techniqueID, score: Int((coverage * 100).rounded()),
            cues: evidence.cues, metrics: metrics, analysisNote: note)
    }
}
