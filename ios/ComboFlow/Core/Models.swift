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

    static let catalog: [Technique] = [
        .init(id: "jab", title: "The jab", subtitle: "Find your range. Set your rhythm.", punches: ["1"], durationSeconds: 20, category: "FOUNDATION", assetName: "jab", instructions: ["Keep your rear hand by your cheek.", "Send your lead hand straight out.", "Bring it straight back to your guard."]),
        .init(id: "cross", title: "The cross", subtitle: "Turn your body. Let the hand follow.", punches: ["2"], durationSeconds: 20, category: "FOUNDATION", assetName: "cross", instructions: ["Start in a balanced guard.", "Turn your rear heel and hip together.", "Extend without locking your elbow. Reset."]),
        .init(id: "hook", title: "The hook", subtitle: "A short arc. A strong connection.", punches: ["3"], durationSeconds: 20, category: "FOUNDATION", assetName: "hook", instructions: ["Keep your elbow softly bent.", "Turn your lead foot, hip, and shoulder.", "Keep the arc short. Return to guard."]),
        .init(id: "one-two", title: "The one–two", subtitle: "Two movements. One smooth flow.", punches: ["1", "2"], durationSeconds: 25, category: "COMBINATION", assetName: "one-two", instructions: ["Send the jab out and back.", "Follow with your cross as the jab returns.", "Reset your stance before repeating."]),
        .init(id: "one-two-hook", title: "Jab · cross · hook", subtitle: "Build the sequence. Own the rhythm.", punches: ["1", "2", "3"], durationSeconds: 30, category: "COMBINATION", assetName: "one-two-hook", instructions: ["Start slowly with a jab, then a cross.", "Turn back into a compact lead hook.", "Keep your free hand up throughout."]),
        .init(id: "slip-cross", title: "Slip · cross", subtitle: "Move off the line. Come back sharp.", punches: ["S", "2"], durationSeconds: 25, category: "COMBINATION", assetName: "slip-cross", instructions: ["Bend your knees slightly in guard.", "Move your head a little off the center line.", "Return with a controlled cross. Reset."])
    ]
    static func find(_ id: String) -> Technique { catalog.first { $0.id == id } ?? catalog[0] }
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
        guard let p = joints[key], p.confidence >= 0.45 else { return nil }
        return p
    }
}

/// A transparent 2D heuristic, not a validated boxing classifier or a measurement of force.
/// No score is returned without visible movement, adequate tracking, and a full torso.
enum PoseFeedback {
    static func evaluate(frames: [PoseFrame], sampledFrames: Int, techniqueID: String, stance: String = "Orthodox") -> TrainingResult {
        let note = "Experimental 2D form estimate. Camera angle affects results. This does not measure power, muscle activation, or verify a combination's order."
        let usable = frames.filter { frame in
            ["leftShoulder", "rightShoulder", "leftHip", "rightHip", "leftWrist", "rightWrist"].allSatisfy { frame.reliable($0) != nil }
        }
        let coverage = Double(usable.count) / Double(max(sampledFrames, 1))
        guard usable.count >= 8, coverage >= 0.6,
              let first = usable.first, let last = usable.last, last.time - first.time >= 2 else {
            return TrainingResult(techniqueID: techniqueID, score: nil, cues: ["Step back so your hands and hips stay in frame.", "Use brighter light. Try a slower repetition."], metrics: [], analysisNote: "Not enough clear movement to give feedback. " + note)
        }
        var guards: [Double] = [], angles: [Double] = [], relativeWrists: [(Double, Double, Double, Double)] = []
        for f in usable {
            guard let ls = f.reliable("leftShoulder"), let rs = f.reliable("rightShoulder"), let lh = f.reliable("leftHip"), let rh = f.reliable("rightHip"), let lw = f.reliable("leftWrist"), let rw = f.reliable("rightWrist") else { continue }
            let torso = max(0.08, hypot((ls.x + rs.x - lh.x - rh.x) / 2, (ls.y + rs.y - lh.y - rh.y) / 2))
            let centerX = (ls.x + rs.x) / 2, centerY = (ls.y + rs.y) / 2
            relativeWrists.append(((lw.x-centerX)/torso, (lw.y-centerY)/torso, (rw.x-centerX)/torso, (rw.y-centerY)/torso))
            // At least one hand should stay near the face while the other punches.
            let leftGuarded = lw.y - ls.y >= -0.12 * torso && abs(lw.x - ls.x) <= 0.5 * torso
            let rightGuarded = rw.y - rs.y >= -0.12 * torso && abs(rw.x - rs.x) <= 0.5 * torso
            let guarded = leftGuarded || rightGuarded
            guards.append(guarded ? 1 : 0)
            for side in ["left", "right"] {
                if let shoulder = f.reliable(side + "Shoulder"), let elbow = f.reliable(side + "Elbow"), let wrist = f.reliable(side + "Wrist") {
                    angles.append(angle(shoulder, elbow, wrist))
                }
            }
        }
        let motion = maximumTravel(relativeWrists)
        guard motion >= 0.35 else {
            return TrainingResult(techniqueID: techniqueID, score: nil, cues: ["We couldn't see a clear repetition.", "Show your full movement, then return to guard."], metrics: [.init(id: "coverage", title: "Clear tracking", value: coverage * 100, unit: "%")], analysisNote: note)
        }
        let guardRate = guards.reduce(0, +) / Double(max(guards.count, 1))
        let guardScore = Int((guardRate * 100).rounded())
        let evidence = TechniqueEvidence.evaluate(frames: usable, techniqueID: techniqueID, stance: stance)
        guard evidence.matched else {
            return TrainingResult(techniqueID: techniqueID, score: nil, cues: evidence.cues,
                metrics: [.init(id: "coverage", title: "Clear tracking", value: coverage * 100, unit: "%")] + evidence.metrics,
                analysisNote: "The selected movement wasn't clear enough to score. " + note)
        }
        let cues = [guardRate < 0.8 ? "Keep your free hand beside your cheek." : "Good guard height. Keep your free hand there."] + evidence.cues
        return TrainingResult(techniqueID: techniqueID, score: guardScore, cues: cues, metrics: [
            .init(id: "guard", title: "Visible guard", value: guardRate * 100, unit: "%"),
            .init(id: "coverage", title: "Clear tracking", value: coverage * 100, unit: "%")
        ] + evidence.metrics, analysisNote: "Score shows the share of tracked frames with at least one wrist close to its shoulder and at guard height. " + note)
    }
    private static func maximumTravel(_ values: [(Double, Double, Double, Double)]) -> Double {
        guard values.count > 1 else { return 0 }
        let leftX = values.map { $0.0 }, leftY = values.map { $0.1 }, rightX = values.map { $0.2 }, rightY = values.map { $0.3 }
        func range(_ a: [Double]) -> Double { (a.max() ?? 0) - (a.min() ?? 0) }
        return max(hypot(range(leftX), range(leftY)), hypot(range(rightX), range(rightY)))
    }
    private static func angle(_ a: PosePoint, _ b: PosePoint, _ c: PosePoint) -> Double {
        let x1 = a.x-b.x, y1 = a.y-b.y, x2 = c.x-b.x, y2 = c.y-b.y
        let denominator = hypot(x1,y1) * hypot(x2,y2)
        guard denominator > 0.0001 else { return 0 }
        return acos(max(-1, min(1, (x1*x2+y1*y2)/denominator))) * 180 / .pi
    }
}
