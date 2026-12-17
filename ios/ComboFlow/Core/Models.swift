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
        .init(id: "side-step", title: "Side steps", subtitle: "Glutes · Balance", punches: ["Step", "Together", "Return"], durationSeconds: 25, category: "Balance", assetName: "side-step", instructions: ["Stand tall near a wall, with room to step each way.", "Take a small step sideways. Bring the other foot toward it without crossing.", "Step back the other way slowly, keeping your hips level."]),
        .init(id: "mini-squat", title: "Mini squats", subtitle: "Quads · Glutes", punches: ["Bend", "Pause", "Rise"], durationSeconds: 20, category: "Strength", assetName: "mini-squat", instructions: ["Stand with feet hip-width apart. Use a stable surface for support if needed.", "Bend your knees and hips a little, keeping your knees facing forward.", "Only lower as far as comfortable. Slowly return to standing."]),
        .init(id: "heel-raise", title: "Heel raises", subtitle: "Calves · Ankles", punches: ["Lift", "Pause", "Lower"], durationSeconds: 20, category: "Strength", assetName: "heel-raise", instructions: ["Stand with feet hip-width apart near a stable surface for support.", "Slowly lift both heels, keeping the balls of your feet on the floor.", "Lower your heels gently. Use a small, comfortable range."]),
        .init(id: "arm-raise", title: "Gentle arm raises", subtitle: "Shoulders · Upper back", punches: ["Raise", "Pause", "Lower"], durationSeconds: 20, category: "Mobility", assetName: "arm-raise", instructions: ["Stand comfortably with your arms relaxed by your sides.", "With soft elbows, lift both arms out to the sides, no higher than your shoulders.", "Lower slowly. Keep the movement small if that feels better."])
    ]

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
        guard let p = joints[key], p.confidence.isFinite, p.confidence >= 0.45, p.x.isFinite, p.y.isFinite else { return nil }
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
