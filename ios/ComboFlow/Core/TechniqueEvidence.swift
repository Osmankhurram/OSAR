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
        let arms = ["leftElbow", "rightElbow", "leftWrist", "rightWrist"]
        let knees = ["leftKnee", "rightKnee"]
        switch techniqueID {
        case "arm-raise", "front-raise", "bicep-curl": return torso + arms
        case "seated-reach", "seated-row": return torso + arms + knees
        case "seated-side-bend": return torso + knees
        case "shoulder-shrug": return torso
        case "weight-shift", "side-step", "mini-squat", "heel-raise", "march",
             "seated-march", "knee-extension", "sit-to-stand", "side-leg-raise",
             "hamstring-curl", "side-tap", "forward-tap", "supported-knee-lift":
            return torso + knees + ["leftAnkle", "rightAnkle"]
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

        if techniqueID == "shoulder-shrug" {
            let lifts = ["left", "right"].map { side in
                values { (point($0, side + "Shoulder").y - point($0, side + "Hip").y) / scale }
            }
            let matched = range(values { hip($0).y / scale }) < 0.16
                && lifts.allSatisfy { excursion($0, minimum: 0.045) }
                && range(difference(lifts)) < 0.06
            return .init(matched: matched, cues: matched
                ? ["Both shoulders rose and relaxed together.", "Keep your head still and use a gentle movement."]
                : ["We couldn't clearly see both shoulders rise and relax.", "Face the camera with your shoulders and hips visible."], metrics: [])
        }

        // A short vertical hip-to-knee gap suggests a seated posture. It cannot show chair contact.
        let kneeHeights = required.contains("leftKnee") ? ["left", "right"].map { side in
            values { (point($0, side + "Knee").y - point($0, side + "Hip").y) / scale }
        } : []
        let seated = !kneeHeights.isEmpty && kneeHeights.allSatisfy { abs(median($0)) < 0.35 }
        if techniqueID == "seated-side-bend" {
            let tilt = values { (shoulder($0).x - hip($0).x) / scale }
            let slope = values { (point($0, "leftShoulder").y - point($0, "rightShoulder").y) / scale }
            let matched = seated && alternates(tilt, minimum: 0.07) && excursion(tilt, minimum: 0.13)
                && excursion(slope, minimum: 0.05) && range(values { hip($0).x / scale }) < 0.15
            return .init(matched: matched, cues: matched
                ? ["A tilt to each side was visible.", "Keep both hips on the seat and return to center each time."]
                : ["We couldn't clearly see the side bends.", "Face the camera with your shoulders, hips and knees in view."], metrics: [])
        }
        if required.contains("leftElbow") {
            return assessArms(visible, techniqueID: techniqueID, scale: scale, seated: seated, posture: posture)
        }

        let leftX = values { point($0, "leftAnkle").x / scale }
        let rightX = values { point($0, "rightAnkle").x / scale }
        let leftY = values { point($0, "leftAnkle").y / scale }
        let rightY = values { point($0, "rightAnkle").y / scale }
        let footWidth = values { abs(point($0, "leftAnkle").x - point($0, "rightAnkle").x) / scale }
        // The pelvis follows the feet when stepping sideways. With a tap, only one foot
        // reaches away from the body and the pelvis stays over the supporting foot.
        let hipOffset = values { (hip($0).x - (point($0, "leftAnkle").x + point($0, "rightAnkle").x) / 2) / scale }
        let hipHeight = values { (hip($0).y - (point($0, "leftAnkle").y + point($0, "rightAnkle").y) / 2) / scale }
        let kneeAngles = ["left", "right"].map { side in
            values { angle(point($0, side + "Hip"), point($0, side + "Knee"), point($0, side + "Ankle")) }
        }
        let feetStay = range(leftX) < 0.13 && range(rightX) < 0.13 && range(leftY) < 0.10 && range(rightY) < 0.10

        switch techniqueID {
        case "weight-shift":
            let matched = feetStay && excursion(hipOffset, minimum: 0.14) && range(hipHeight) < 0.16
            return .init(matched: matched,
                cues: matched ? ["Side-to-side movement was visible with your feet in place.", "Keep each shift small and a stable support within reach.", posture]
                    : ["We couldn't clearly see a weight shift with feet in place.", "Keep both feet down and gently shift side to side. Don't lean farther to get a score."], metrics: [])
        case "side-step":
            let matched = excursion(footWidth, minimum: 0.22) && range(leftX) > 0.15 && range(rightX) > 0.15
                && range(hipOffset) < 0.21 && excursion(values { hip($0).x / scale }, minimum: 0.15)
                && range(leftY) < 0.25 && range(rightY) < 0.25
            return .init(matched: matched,
                cues: matched ? ["Both feet showed sideways stepping movement.", "Bring the second foot toward the first without crossing your feet.", posture]
                    : ["We couldn't clearly see both feet step sideways.", "Take one small side step, then bring the other foot toward it. Keep your feet in view."], metrics: [])
        case "mini-squat":
            let bend = kneeAngles.map { range($0) }.min() ?? 0
            let matched = feetStay && excursion(hipHeight, minimum: 0.12) && range(hipHeight) < 0.46 && bend >= 8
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
        case "sit-to-stand":
            let matched = feetStay && excursion(hipHeight, minimum: 0.46)
                && kneeHeights.allSatisfy { ($0.max() ?? -1) > -0.33 && ($0.min() ?? 0) < -0.50 }
                && kneeAngles.allSatisfy { excursion($0, minimum: 25) }
            return .init(matched: matched, cues: matched
                ? ["Your hips rose and lowered as your knees straightened and bent.", "Use your hands as needed and sit down gently."]
                : ["We couldn't clearly see a rise and return.", "Keep the whole chair and both feet in view from a slight side angle."], metrics: [])
        case "march", "seated-march", "supported-knee-lift":
            let held = kneeHeights.allSatisfy { hasPauseNearPeak($0, frames: visible) }
            let seatedMarch = techniqueID == "seated-march"
            let supported = techniqueID == "supported-knee-lift"
            let matched = seated == seatedMarch && (seatedMarch || held == supported)
                && alternates(difference([leftY, rightY]), minimum: 0.08)
                && kneeHeights.allSatisfy { excursion($0, minimum: 0.10) } && range(footWidth) < 0.3
            let cue = supported ? "Keep holding on. The camera cannot check your support."
                : seatedMarch ? "Stay seated and set each foot down gently." : "Set each foot down gently before lifting the other."
            return .init(matched: matched,
                cues: matched ? [supported ? "A pause was visible on each knee lift." : "Alternating leg lifts were visible.", cue, posture]
                    : ["We couldn't clearly see the alternating lifts.", "Keep both knees and feet in view. Move at your own pace."], metrics: [])
        case "knee-extension", "hamstring-curl":
            let extensionExercise = techniqueID == "knee-extension"
            let matched = seated == extensionExercise && alternates(difference([leftY, rightY]), minimum: 0.15)
                && [leftY, rightY].allSatisfy { excursion($0, minimum: 0.16) }
                && kneeHeights.allSatisfy { range($0) < 0.18 }
                && kneeAngles.allSatisfy { excursion($0, minimum: 20) }
            let motion = extensionExercise ? "Both legs showed a straightening and return." : "Alternating knee bends were visible."
            let cue = extensionExercise ? "Keep your thighs on the seat and lower each foot slowly."
                : "Keep holding on and bring each heel back gently."
            return .init(matched: matched, cues: matched ? [motion, cue]
                : ["We couldn't clearly see both knees bend and straighten.", "Keep your knees and feet in view from a slight side angle."], metrics: [])
        case "side-leg-raise", "side-tap", "forward-tap":
            return assessFootTravel(techniqueID: techniqueID, leftX: leftX, rightX: rightX,
                                    leftY: leftY, rightY: rightY, standingReach: !seated && range(hipOffset) >= 0.21)
        default: return uncertain("Choose an exercise from the current programs.")
        }
    }

    /// Compare wrists relative to their own shoulders so ordinary torso movement is not an arm lift.
    private static func assessArms(_ frames: [PoseFrame], techniqueID: String, scale: Double, seated: Bool, posture: String) -> Assessment {
        let sides = ["left", "right"]
        let hipHeight = frames.map { ($0.joints["leftHip"]!.y + $0.joints["rightHip"]!.y) / (2 * scale) }
        guard range(hipHeight) < 0.18 else { return uncertain("Keep your phone steady and your arms and hips visible.") }
        let elbows = sides.map { side in
            frames.map { angle($0.joints[side + "Shoulder"]!, $0.joints[side + "Elbow"]!, $0.joints[side + "Wrist"]!) }
        }
        let height = sides.map { side in
            frames.map { ($0.joints[side + "Wrist"]!.y - $0.joints[side + "Shoulder"]!.y) / scale }
        }
        let horizontal = sides.map { side in
            frames.map { ($0.joints[side + "Wrist"]!.x - $0.joints[side + "Shoulder"]!.x) / scale }
        }
        let overhead = height.contains { ($0.max() ?? 0) > 0.10 }
        let cue = overhead ? "Try a lower lift, no higher than shoulder level." : "Keep the range comfortable and lower slowly."
        switch techniqueID {
        case "seated-reach":
            let matched = seated && alternates(difference(height), minimum: 0.22)
                && height.allSatisfy { excursion($0, minimum: 0.22) }
                && horizontal.allSatisfy { excursion($0, minimum: 0.11) }
            return .init(matched: matched, cues: matched ? ["Alternating arm reaches were visible.", cue]
                : ["We couldn't clearly see a reach on each side.", "Stay seated with room for both arms in the picture."], metrics: [])
        case "seated-row":
            let matched = seated && elbows.allSatisfy { excursion($0, minimum: 30) }
                && horizontal.allSatisfy { excursion($0, minimum: 0.12) }
                && height.allSatisfy { ($0.min() ?? -1) > -0.85 } && range(difference(height)) < 0.28
            return .init(matched: matched, cues: matched
                ? ["Both elbows bent and straightened during the reach.", "Draw your elbows back gently and keep your shoulders relaxed."]
                : ["We couldn't clearly see the rowing movement.", "Try a slight side view with both elbows and hands visible."], metrics: [])
        case "bicep-curl":
            let elbowHeights = sides.map { side in
                frames.map { ($0.joints[side + "Elbow"]!.y - $0.joints[side + "Shoulder"]!.y) / scale }
            }
            let matched = elbows.allSatisfy { excursion($0, minimum: 40) && ($0.max() ?? 0) > 135 }
                && height.allSatisfy { excursion($0, minimum: 0.23) } && range(difference(height)) < 0.30
                && elbowHeights.allSatisfy { range($0) < 0.20 }
            return .init(matched: matched, cues: matched
                ? ["Both elbows bent and straightened together.", "Keep your elbows close to your sides and lower slowly."]
                : ["We couldn't clearly see both arms curl and lower.", "Keep both hands and elbows visible from a slight side angle."], metrics: [])
        default:
            // Side raises widen the span between the wrists. Viewed obliquely, front raises
            // move both wrists in the same direction with little change in that span.
            let front = techniqueID == "front-raise"
            let span = difference(horizontal)
            let directionMatches = front
                ? range(span) < 0.36 && horizontal.allSatisfy { excursion($0, minimum: 0.11) }
                : excursion(span, minimum: 0.40)
            let elevations = sides.map { side in
                frames.map { frame -> Double in
                    let s = frame.joints[side + "Shoulder"]!, w = frame.joints[side + "Wrist"]!
                    return atan2(abs(w.x - s.x), s.y - w.y) * 180 / .pi
                }
            }
            let matched = directionMatches && range(difference(height)) < 0.32
                && height.allSatisfy { excursion($0, minimum: 0.13) }
                && elevations.allSatisfy { excursion($0, minimum: 25) && ($0.min() ?? 180) < 40 }
                && elbows.allSatisfy { ($0.min() ?? 0) > 95 }
            let angleCue = front ? "Try a slight side view with both arms visible." : "Face the camera with room on each side."
            let peak = elevations.flatMap { $0 }.max() ?? 0
            return .init(matched: matched,
                cues: matched ? ["Both arms showed a raise-and-lower movement.", cue, posture]
                    : ["We couldn't clearly see both arms raise and lower.", angleCue],
                metrics: [.init(id: "arm-elevation", title: "Visible arm lift", value: peak, unit: "°")])
        }
    }

    private static func assessFootTravel(techniqueID: String, leftX: [Double], rightX: [Double],
                                         leftY: [Double], rightY: [Double], standingReach: Bool) -> Assessment {
        // In an alternating tap, each foot spends most of the set near its resting position.
        // Compare ankle heights at the ends of the reaches, not during the step itself.
        func travel(_ x: [Double], _ y: [Double]) -> (offset: [Double], reach: Double, lift: Double) {
            let rest = median(x)
            let offset = x.map { $0 - rest }
            let reach = offset.max(by: { abs($0) < abs($1) }) ?? 0
            let far = offset.indices.filter { abs(offset[$0] - reach) <= 0.15 * abs(reach) }
            return (offset, reach, median(far.map { y[$0] }) - median(y))
        }
        let left = travel(leftX, leftY), right = travel(rightX, rightY)
        let forward = techniqueID == "forward-tap"
        let raised = techniqueID == "side-leg-raise"
        let directionMatches = forward ? left.reach * right.reach > 0 : left.reach * right.reach < 0
        let timing = zip(left.offset, right.offset).map { abs($0) - abs($1) }
        let matched = standingReach && directionMatches && alternates(timing, minimum: 0.12)
            && [left, right].allSatisfy { excursion($0.offset, minimum: 0.15) && (raised ? $0.lift > 0.11 : abs($0.lift) < 0.11) }
        let observed = raised ? "Both legs lifted out to the side and returned."
            : forward ? "Alternating reaches were visible from this angle." : "Both feet moved out to the side and back."
        let cue = raised ? "Keep holding on and keep your body upright." : "Keep holding on. The camera cannot confirm toe contact."
        let retry = forward ? "Try a slight side view with both feet visible." : "Face the camera with both feet in view."
        return .init(matched: matched, cues: matched ? [observed, cue]
            : ["We couldn't clearly see both feet move out and return.", retry], metrics: [])
    }

    /// Detect a brief plateau rather than using knee height as a target. Never bridge tracking gaps.
    private static func hasPauseNearPeak(_ heights: [Double], frames: [PoseFrame]) -> Bool {
        let threshold = (heights.max() ?? 0) - 0.08 * range(heights)
        var start: Double?
        for i in heights.indices {
            if i > 0 && frames[i].time - frames[i - 1].time > 0.45 { start = nil }
            guard heights[i] >= threshold else { start = nil; continue }
            if let start {
                if frames[i].time - start >= 1 { return true }
            } else { start = frames[i].time }
        }
        return false
    }

    private static func median(_ values: [Double]) -> Double { values.sorted()[values.count / 2] }
    private static func difference(_ pair: [[Double]]) -> [Double] { zip(pair[0], pair[1]).map { $0 - $1 } }
    private static func alternates(_ values: [Double], minimum: Double) -> Bool {
        (values.min() ?? 0) < -minimum && (values.max() ?? 0) > minimum
    }
    private static func uncertain(_ cue: String) -> Assessment { .init(matched: false, cues: [cue], metrics: []) }
    private static func midpoint(_ a: PosePoint, _ b: PosePoint) -> PosePoint {
        .init(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2, confidence: min(a.confidence, b.confidence))
    }
    private static func range(_ values: [Double]) -> Double { (values.max() ?? 0) - (values.min() ?? 0) }
    /// Require movement out and back. Use the lower value of two consecutive samples
    /// for the peak so one outlying joint estimate cannot create a repetition.
    private static func excursion(_ values: [Double], minimum: Double) -> Bool {
        guard values.count >= 8, range(values) >= minimum else { return false }
        for sign in [1.0, -1.0] {
            let samples = values.map { $0 * sign }
            let pairs = zip(samples, samples.dropFirst()).map { min($0, $1) }
            guard let peak = pairs.indices.max(by: { pairs[$0] < pairs[$1] }) else { continue }
            let threshold = pairs[peak] - minimum * 0.7
            if samples[..<peak].contains(where: { $0 <= threshold }) && samples[(peak + 2)...].contains(where: { $0 <= threshold }) { return true }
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
