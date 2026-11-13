import Foundation

/// Technique-specific visibility checks. These screen out obvious mismatches, but are not
/// a trained technique classifier. They use normalized image geometry, never inferred force.
enum TechniqueEvidence {
    struct Assessment {
        let matched: Bool
        let cues: [String]
        let metrics: [MovementMetric]
    }
    private struct ArmSample {
        let time: Double
        let x: Double
        let y: Double
        let angle: Double
        let reach: Double
    }
    static func evaluate(frames: [PoseFrame], techniqueID: String, stance: String = "Orthodox") -> Assessment {
        let left = track(frames, side: "left"), right = track(frames, side: "right")
        let arms = [left, right]
        let straight = arms.map(straightEvidence)
        let hook = arms.map(hookEvidence)
        let returned = arms.contains { returnedToGuard($0) }
        let straightCount = straight.filter { $0 }.count
        let lead = stance == "Southpaw" ? 1 : 0
        let rear = 1 - lead
        let maxAngle = arms.flatMap { $0 }.map(\.angle).max() ?? 0
        let metrics = [MovementMetric(id: "elbow", title: "Largest visible elbow angle", value: maxAngle, unit: "°")]
        switch techniqueID {
        case "jab", "cross":
            let expectedArm = techniqueID == "jab" ? lead : rear
            guard straight[expectedArm] else {
                return .init(matched: false, cues: ["We couldn't see a clear straight punch.", techniqueID == "jab" ? "Use your lead hand. Punch forward at shoulder height." : "Use your rear hand. Punch forward at shoulder height.", "Extend gently, then bring your hand back."], metrics: metrics)
            }
            return .init(matched: true, cues: [returned ? "Your hand returned toward guard. Keep that reset." : "Bring your punching hand back to your cheek.", "Keep your elbow soft at the end of the punch."], metrics: metrics)
        case "hook":
            guard hook[lead] else {
                return .init(matched: false, cues: ["We couldn't see a clear bent-arm arc.", "Keep your elbow bent. Turn through a short, level arc.", "Try a slight side view so your arm stays visible."], metrics: metrics)
            }
            return .init(matched: true, cues: ["Keep your hook compact and your wrist aligned.", returned ? "Reset your guard before the next hook." : "Return your hand beside your cheek."], metrics: metrics)
        case "one-two":
            guard straightCount == 2 else {
                return .init(matched: false, cues: ["Show a straight punch with each hand.", "Slow down the jab and cross so both arms stay visible.", "Return each hand to guard."], metrics: metrics)
            }
            return .init(matched: true, cues: ["Both arms showed straight-punch movement.", "Let the jab return as the cross goes out."], metrics: metrics)
        case "one-two-hook":
            guard straightCount == 2, hook[lead] else {
                return .init(matched: false, cues: ["Show two straight punches, then a bent-arm hook.", "Separate the three movements and slow down.", "Keep your full arms in view."], metrics: metrics)
            }
            return .init(matched: true, cues: ["Straight and bent-arm movements were visible.", "Reset your guard after the third punch."], metrics: metrics)
        case "slip-cross":
            let heads = frames.compactMap { f -> Double? in
                guard let nose = f.reliable("nose"), let ls = f.reliable("leftShoulder"), let rs = f.reliable("rightShoulder"), let lh = f.reliable("leftHip"), let rh = f.reliable("rightHip") else { return nil }
                let torso = max(0.08, abs((ls.y + rs.y - lh.y - rh.y)/2))
                return (nose.x - (ls.x+rs.x)/2)/torso
            }
            let headTravel = (heads.max() ?? 0) - (heads.min() ?? 0)
            guard straight[rear], heads.count >= 8, headTravel > 0.16 else {
                return .init(matched: false, cues: ["Keep your face and arms visible.", "Move your head a little off the line, then throw a cross.", "Stay balanced. Avoid a deep bend."], metrics: metrics)
            }
            return .init(matched: true, cues: ["Head movement and a straight punch were visible.", "Keep the slip small, then return to guard."], metrics: metrics)
        default: return .init(matched: false, cues: ["Choose a supported technique and try again."], metrics: [])
        }
    }
    private static func track(_ frames: [PoseFrame], side: String) -> [ArmSample] {
        frames.compactMap { f in
            guard let s = f.reliable(side+"Shoulder"), let e = f.reliable(side+"Elbow"), let w = f.reliable(side+"Wrist"), let h = f.reliable(side+"Hip") else { return nil }
            let torso = max(0.08, s.distance(to: h))
            let a = hypot(s.x-e.x,s.y-e.y), b = hypot(w.x-e.x,w.y-e.y)
            guard a*b > 0.0001 else { return nil }
            let cosine = ((s.x-e.x)*(w.x-e.x)+(s.y-e.y)*(w.y-e.y))/(a*b)
            return ArmSample(time: f.time, x: (w.x-s.x)/torso, y: (w.y-s.y)/torso, angle: acos(max(-1,min(1,cosine)))*180 / .pi, reach: s.distance(to: w)/torso)
        }
    }
    private static func straightEvidence(_ samples: [ArmSample]) -> Bool {
        guard samples.count >= 8, let peak = samples.max(by: { $0.reach < $1.reach }), let minAngle = samples.map(\.angle).min(), let minReach = samples.map(\.reach).min() else { return false }
        // A visible outward movement, near shoulder height, with elbow extension.
        return peak.angle >= 140 && peak.angle-minAngle >= 20 && peak.reach-minReach >= 0.3 && abs(peak.y) <= 0.65
    }
    private static func hookEvidence(_ samples: [ArmSample]) -> Bool {
        let bent = samples.filter { $0.angle >= 55 && $0.angle <= 125 && abs($0.y) <= 0.65 }
        guard bent.count >= 4 else { return false }
        let horizontalSpan = (bent.map(\.x).max() ?? 0) - (bent.map(\.x).min() ?? 0)
        return horizontalSpan > 0.35
    }
    private static func returnedToGuard(_ samples: [ArmSample]) -> Bool {
        guard let peakIndex = samples.indices.max(by: { samples[$0].reach < samples[$1].reach }), peakIndex < samples.count-2 else { return false }
        let peak = samples[peakIndex]
        return samples[(peakIndex+1)...].contains { $0.reach < peak.reach-0.3 && $0.reach < 0.65 && $0.y > -0.15 }
    }
}
