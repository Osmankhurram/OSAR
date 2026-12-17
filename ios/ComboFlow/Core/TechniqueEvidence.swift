import Foundation

/// Exercise-specific observations from the same Vision joint samples as the original app.
/// These heuristics reject obvious mismatches; they do not certify form or fall risk.
enum TechniqueEvidence {
    struct Assessment {
        let matched: Bool
        let cues: [String]
        let metrics: [MovementMetric]
    }

    static func requiredJoints(for techniqueID: String) -> [String] {
        let torso = ["leftShoulder", "rightShoulder", "leftHip", "rightHip"]
        switch techniqueID {
        case "arm-raise": return torso + ["leftElbow", "rightElbow", "leftWrist", "rightWrist"]
        case "weight-shift", "side-step", "mini-squat", "heel-raise", "march":
            return torso + ["leftKnee", "rightKnee", "leftAnkle", "rightAnkle"]
        default: return []
        }
    }

    static func evaluate(frames: [PoseFrame], techniqueID: String, stance: String = "Orthodox") -> Assessment {
        let required = requiredJoints(for: techniqueID)
        let visible = frames.filter { frame in !required.isEmpty && required.allSatisfy { frame.reliable($0) != nil } }
        guard visible.count >= 8 else { return uncertain("Keep your whole body in view, including your feet.") }
        let scales = visible.map { frame -> Double in
            let shoulders = midpoint(frame.joints["leftShoulder"]!, frame.joints["rightShoulder"]!)
            let hips = midpoint(frame.joints["leftHip"]!, frame.joints["rightHip"]!)
            return shoulders.distance(to: hips)
        }.sorted()
        let scale = scales[scales.count / 2]
        guard scale > 0.08 else { return uncertain("Move the phone so your full body is clearly visible.") }
        func values(_ body: (PoseFrame) -> Double) -> [Double] { visible.map(body) }
        func point(_ frame: PoseFrame, _ key: String) -> PosePoint { frame.joints[key]! }
        func hip(_ frame: PoseFrame) -> PosePoint { midpoint(point(frame, "leftHip"), point(frame, "rightHip")) }
        func shoulder(_ frame: PoseFrame) -> PosePoint { midpoint(point(frame, "leftShoulder"), point(frame, "rightShoulder")) }
        let lean = values { abs(shoulder($0).x - hip($0).x) / scale }.reduce(0, +) / Double(visible.count)
        let posture = lean > 0.35 ? "Keep your upper body comfortably upright." : "Your upper body stayed fairly upright in this view."

        if techniqueID == "arm-raise" {
            let elevations = ["left", "right"].map { side in
                values { frame in
                    let s = point(frame, side + "Shoulder"), w = point(frame, side + "Wrist")
                    return atan2(abs(w.x - s.x), s.y - w.y) * 180 / .pi
                }
            }
            let elbowAngles = ["left", "right"].map { side in
                values { angle(point($0, side + "Shoulder"), point($0, side + "Elbow"), point($0, side + "Wrist")) }
            }
            let matched = elevations.allSatisfy { excursion($0, minimum: 30) && ($0.min() ?? 180) < 40 }
                && elbowAngles.allSatisfy { ($0.max() ?? 0) > 130 }
            let peak = elevations.flatMap { $0 }.max() ?? 0
            return .init(matched: matched,
                cues: matched ? ["Both arms showed a raise-and-lower movement.", peak > 105 ? "Try a lower lift, no higher than shoulder level." : "Keep the range comfortable and lower slowly.", posture]
                    : ["We couldn't clearly see both arms raise and lower.", "Face the camera with room on each side. Use a small, comfortable lift."],
                metrics: [.init(id: "arm-elevation", title: "Visible arm lift", value: peak, unit: "°")])
        }

        let leftX = values { point($0, "leftAnkle").x / scale }
        let rightX = values { point($0, "rightAnkle").x / scale }
        let leftY = values { point($0, "leftAnkle").y / scale }
        let rightY = values { point($0, "rightAnkle").y / scale }
        let footWidth = values { abs(point($0, "leftAnkle").x - point($0, "rightAnkle").x) / scale }
        let hipHeight = values { (hip($0).y - (point($0, "leftAnkle").y + point($0, "rightAnkle").y) / 2) / scale }
        let kneeAngles = ["left", "right"].map { side in
            values { angle(point($0, side + "Hip"), point($0, side + "Knee"), point($0, side + "Ankle")) }
        }
        let feetStay = range(leftX) < 0.13 && range(rightX) < 0.13 && range(leftY) < 0.10 && range(rightY) < 0.10

        switch techniqueID {
        case "weight-shift":
            let shifts = values { (hip($0).x - (point($0, "leftAnkle").x + point($0, "rightAnkle").x) / 2) / scale }
            let matched = feetStay && excursion(shifts, minimum: 0.14) && range(hipHeight) < 0.16
            return .init(matched: matched,
                cues: matched ? ["Side-to-side movement was visible with your feet in place.", "Keep each shift small and a stable support within reach.", posture]
                    : ["We couldn't clearly see a weight shift with feet in place.", "Keep both feet down and gently shift side to side. Don't lean farther to get a score."], metrics: [])
        case "side-step":
            let matched = excursion(footWidth, minimum: 0.22) && range(leftX) > 0.15 && range(rightX) > 0.15
                && range(leftY) < 0.25 && range(rightY) < 0.25
            return .init(matched: matched,
                cues: matched ? ["Both feet showed sideways stepping movement.", "Bring the second foot toward the first without crossing your feet.", posture]
                    : ["We couldn't clearly see both feet step sideways.", "Take one small side step, then bring the other foot toward it. Keep your feet in view."], metrics: [])
        case "mini-squat":
            let bend = kneeAngles.map { range($0) }.min() ?? 0
            let matched = feetStay && excursion(hipHeight, minimum: 0.12) && bend >= 8
                && kneeAngles.allSatisfy { ($0.max() ?? 0) >= 155 }
            return .init(matched: matched,
                cues: matched ? ["A small lower-and-rise movement was visible.", "Keep your knees facing forward and use only a comfortable bend."]
                    : ["We couldn't clearly see a small knee bend and return.", "Try a slight side view with both knees and feet visible. Don't squat deeper for the camera."],
                metrics: [.init(id: "knee-bend", title: "Visible knee-angle change", value: bend, unit: "°")])
        case "heel-raise":
            // Vision provides ankles, not toe/heel contact. Observe a synchronized rise only.
            let ankleDifference = zip(leftY, rightY).map { $0 - $1 }
            let bothRise = excursion(leftY, minimum: 0.04) && excursion(rightY, minimum: 0.04)
            let matched = bothRise && range(ankleDifference) < 0.07 && range(hipHeight) < 0.12
                && range(leftX) < 0.13 && range(rightX) < 0.13
                && kneeAngles.allSatisfy { ($0.min() ?? 0) > 150 && range($0) < 15 }
            return .init(matched: matched,
                cues: matched ? ["A small rise-and-lower movement was visible.", "The camera cannot confirm heel or toe contact. Keep the balls of your feet down and lower gently.", "Use a stable surface for support if needed."]
                    : ["We couldn't clearly see a small rise and return.", "Keep both feet visible and the phone still. A small lift is enough; don't lift higher for feedback."], metrics: [])
        case "march":
            let kneeLifts = ["left", "right"].map { side in
                values { (point($0, side + "Knee").y - point($0, side + "Hip").y) / scale }
            }
            let ankleDifference = zip(leftY, rightY).map { $0 - $1 }
            let alternates = (ankleDifference.min() ?? 0) < -0.08 && (ankleDifference.max() ?? 0) > 0.08
            let matched = alternates && kneeLifts.allSatisfy { excursion($0, minimum: 0.12) }
                && range(footWidth) < 0.3
            return .init(matched: matched,
                cues: matched ? ["Alternating leg lifts were visible.", "Set each foot down gently before lifting the other.", posture]
                    : ["We couldn't clearly see alternating steps.", "Keep both knees and feet in view. Lift a little, lower, then change legs."], metrics: [])
        default: return uncertain("Choose an exercise from the current programs.")
        }
    }

    private static func uncertain(_ cue: String) -> Assessment { .init(matched: false, cues: [cue], metrics: []) }
    private static func midpoint(_ a: PosePoint, _ b: PosePoint) -> PosePoint {
        .init(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2, confidence: min(a.confidence, b.confidence))
    }
    private static func range(_ values: [Double]) -> Double { (values.max() ?? 0) - (values.min() ?? 0) }
    /// Require movement out and back. A static pose or one-way drift cannot satisfy a set.
    private static func excursion(_ values: [Double], minimum: Double) -> Bool {
        guard values.count >= 8, range(values) >= minimum else { return false }
        for sign in [1.0, -1.0] {
            let samples = values.map { $0 * sign }
            guard let peak = samples.indices.max(by: { samples[$0] < samples[$1] }), peak > 0, peak < samples.count - 1 else { continue }
            let threshold = samples[peak] - minimum * 0.7
            if samples[..<peak].contains(where: { $0 <= threshold }) && samples[(peak + 1)...].contains(where: { $0 <= threshold }) { return true }
        }
        return false
    }
    private static func angle(_ a: PosePoint, _ b: PosePoint, _ c: PosePoint) -> Double {
        let dx1 = a.x - b.x, dy1 = a.y - b.y, dx2 = c.x - b.x, dy2 = c.y - b.y
        let magnitude = hypot(dx1, dy1) * hypot(dx2, dy2)
        guard magnitude > 0.0001 else { return 0 }
        return acos(max(-1, min(1, (dx1 * dx2 + dy1 * dy2) / magnitude))) * 180 / .pi
    }
}
