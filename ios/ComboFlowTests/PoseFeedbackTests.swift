import XCTest
@testable import ComboFlow

final class PoseFeedbackTests: XCTestCase {
    private let exercises = ["weight-shift", "side-step", "mini-squat", "heel-raise", "march", "arm-raise"]

    func testCatalogContainsOnlyEquipmentFreeSeniorPrograms() {
        XCTAssertEqual(Set(Technique.catalog.map(\.id)), Set(exercises))
        XCTAssertEqual(Set(Technique.catalog.map(\.category)), ["Balance", "Strength", "Mobility"])
        XCTAssertTrue(Technique.catalog.allSatisfy { (20...30).contains($0.durationSeconds) && $0.instructions.count == 3 })
    }

    func testClearExerciseMovementReturnsTrackingCoverageNotAccuracyGrade() {
        for id in exercises {
            let frames = samples(for: id)
            let result = PoseFeedback.evaluate(frames: frames, sampledFrames: frames.count, techniqueID: id)
            XCTAssertEqual(result.score, 100, "Expected observable movement for \(id): \(result.cues)")
            XCTAssertEqual(result.metrics.first?.id, "coverage")
            XCTAssertTrue(result.analysisNote.contains("not exercise accuracy"))
            XCTAssertFalse(result.cues.joined().contains("guard"))
        }
    }

    func testNoPoseAndStaticPosesNeverInventGrades() {
        for id in exercises {
            XCTAssertNil(PoseFeedback.evaluate(frames: [], sampledFrames: 60, techniqueID: id).score)
            let frames = (0..<61).map { baseFrame(index: $0) }
            XCTAssertNil(PoseFeedback.evaluate(frames: frames, sampledFrames: frames.count, techniqueID: id).score, id)
        }
    }

    func testLowConfidenceAndIncompleteCoverageNeverGrade() {
        for id in exercises {
            let frames = samples(for: id)
            let lowConfidence = frames.map { frame in
                PoseFrame(time: frame.time, joints: frame.joints.mapValues { .init(x: $0.x, y: $0.y, confidence: 0.2) })
            }
            XCTAssertNil(PoseFeedback.evaluate(frames: lowConfidence, sampledFrames: frames.count, techniqueID: id).score, id)
            XCTAssertNil(PoseFeedback.evaluate(frames: frames, sampledFrames: 160, techniqueID: id).score, id)
        }
    }

    func testEveryRequiredJointIsNecessaryForFeedback() {
        for id in exercises {
            for missing in TechniqueEvidence.requiredJoints(for: id) {
                let frames = samples(for: id).map { frame -> PoseFrame in
                    var joints = frame.joints
                    joints.removeValue(forKey: missing)
                    return .init(time: frame.time, joints: joints)
                }
                XCTAssertNil(PoseFeedback.evaluate(frames: frames, sampledFrames: frames.count, techniqueID: id).score, "\(id) without \(missing)")
            }
        }
    }

    func testDifferentExercisePatternsAreNotGradedAsSelectedExercise() {
        for performed in exercises {
            let frames = samples(for: performed)
            for selected in exercises where selected != performed {
                XCTAssertNil(PoseFeedback.evaluate(frames: frames, sampledFrames: frames.count, techniqueID: selected).score,
                    "\(performed) must not match \(selected)")
            }
        }
    }

    func testOneArmRaiseAndOneLegMarchDoNotMatchBilateralMovement() {
        for id in ["arm-raise", "march"] {
            let frames = samples(for: id).map { frame -> PoseFrame in
                var joints = frame.joints
                let neutral = baseFrame(index: 0)
                for key in neutral.joints.keys where key.hasPrefix("right") { joints[key] = neutral.joints[key] }
                return .init(time: frame.time, joints: joints)
            }
            XCTAssertNil(PoseFeedback.evaluate(frames: frames, sampledFrames: frames.count, techniqueID: id).score, id)
        }
    }

    func testUnchangedRelativeBodyPoseDoesNotCountAsWeightShift() {
        let frames = (0..<61).map { index -> PoseFrame in
            let base = baseFrame(index: index)
            let shift = 0.06 * sin(Double(index) * .pi / 15)
            return .init(time: base.time, joints: base.joints.mapValues { .init(x: $0.x + shift, y: $0.y, confidence: $0.confidence) })
        }
        XCTAssertNil(PoseFeedback.evaluate(frames: frames, sampledFrames: frames.count, techniqueID: "weight-shift").score)
    }

    func testTooShortAndOneWayMovementDoNotGrade() {
        let short = Array(samples(for: "arm-raise").prefix(6))
        XCTAssertNil(PoseFeedback.evaluate(frames: short, sampledFrames: short.count, techniqueID: "arm-raise").score)
        // The first half of a raise contains movement, but no return.
        let oneWay = Array(samples(for: "arm-raise").prefix(16))
        XCTAssertNil(PoseFeedback.evaluate(frames: oneWay, sampledFrames: oneWay.count, techniqueID: "arm-raise").score)
    }

    func testExerciseEvidenceIsIndependentOfBoxingStanceAndMirror() {
        for id in exercises {
            let frames = samples(for: id).map { frame in
                PoseFrame(time: frame.time, joints: frame.joints.mapValues { .init(x: 1 - $0.x, y: $0.y, confidence: $0.confidence) })
            }
            XCTAssertNotNil(PoseFeedback.evaluate(frames: frames, sampledFrames: frames.count, techniqueID: id, stance: "Southpaw").score, id)
        }
    }

    func testHeelRaiseFeedbackAcknowledgesUnavailableFootContact() {
        let frames = samples(for: "heel-raise")
        let result = PoseFeedback.evaluate(frames: frames, sampledFrames: frames.count, techniqueID: "heel-raise")
        XCTAssertTrue(result.cues.joined().contains("cannot confirm heel or toe contact"))
    }

    func testTrackingPercentageReflectsMissingFrames() {
        let frames = samples(for: "march")
        let result = PoseFeedback.evaluate(frames: frames, sampledFrames: 80, techniqueID: "march")
        XCTAssertEqual(result.score, 76)
    }

    func testNonFiniteJointCoordinatesAreRejected() {
        let frames = samples(for: "march").map { frame -> PoseFrame in
            var joints = frame.joints
            joints["leftKnee"] = .init(x: .nan, y: .infinity, confidence: 0.99)
            return .init(time: frame.time, joints: joints)
        }
        XCTAssertNil(PoseFeedback.evaluate(frames: frames, sampledFrames: frames.count, techniqueID: "march").score)
    }

    func testLegacyHistoryKeepsItsOriginalIdentityAndUnknownHistoryIsNotRelabeled() throws {
        let original = TrainingResult(techniqueID: "jab", score: 85, cues: ["Original cue"], metrics: [], analysisNote: "Original analysis")
        let decoded = try JSONDecoder().decode(TrainingResult.self, from: JSONEncoder().encode(original))
        XCTAssertEqual(decoded, original)
        XCTAssertEqual(decoded.technique.title, "The jab")
        XCTAssertEqual(Technique.find("cross").id, "cross")
        XCTAssertEqual(Technique.find("removed-exercise").id, "removed-exercise")
        XCTAssertEqual(Technique.find("removed-exercise").title, "Previous exercise")
        XCTAssertFalse(Technique.catalog.contains { $0.id == "jab" })
    }

    func testUncertainResultRoundTripsWithoutScore() throws {
        let original = PoseFeedback.evaluate(frames: [], sampledFrames: 0, techniqueID: "march")
        let decoded = try JSONDecoder().decode(TrainingResult.self, from: JSONEncoder().encode(original))
        XCTAssertEqual(decoded, original)
        XCTAssertNil(decoded.score)
    }

    private func baseFrame(index: Int) -> PoseFrame {
        func p(_ x: Double, _ y: Double) -> PosePoint { .init(x: x, y: y, confidence: 0.95) }
        return .init(time: Double(index) * 0.2, joints: [
            "leftShoulder": p(0.4, 0.78), "rightShoulder": p(0.6, 0.78),
            "leftHip": p(0.4, 0.48), "rightHip": p(0.6, 0.48),
            "leftKnee": p(0.4, 0.28), "rightKnee": p(0.6, 0.28),
            "leftAnkle": p(0.4, 0.08), "rightAnkle": p(0.6, 0.08),
            "leftElbow": p(0.4, 0.64), "rightElbow": p(0.6, 0.64),
            "leftWrist": p(0.4, 0.50), "rightWrist": p(0.6, 0.50)
        ])
    }

    private func samples(for id: String) -> [PoseFrame] {
        (0..<61).map { index in
            var frame = baseFrame(index: index)
            var joints = frame.joints
            let phase = Double(index) * .pi / 15
            let progress = (1 - cos(phase)) / 2
            func move(_ key: String, x: Double = 0, y: Double = 0) {
                let p = joints[key]!
                joints[key] = .init(x: p.x + x, y: p.y + y, confidence: p.confidence)
            }
            switch id {
            case "weight-shift":
                for key in joints.keys where !key.contains("Ankle") { move(key, x: 0.055 * sin(phase) * (key.contains("Knee") ? 0.5 : 1)) }
            case "side-step":
                let left = 0.10 * sin(phase), right = 0.10 * sin(phase - 0.8)
                for key in joints.keys {
                    let shift = key.contains("Ankle") || key.contains("Knee") ? (key.hasPrefix("left") ? left : right) : (left + right) / 2
                    move(key, x: shift)
                }
            case "mini-squat":
                for key in joints.keys where !key.contains("Ankle") {
                    if key.contains("Knee") { move(key, x: (key.hasPrefix("left") ? -1 : 1) * 0.045 * progress, y: -0.02 * progress) }
                    else { move(key, y: -0.06 * progress) }
                }
            case "heel-raise":
                for key in joints.keys { move(key, y: 0.025 * progress) }
            case "march":
                for (side, lift) in [("left", max(0, sin(phase))), ("right", max(0, -sin(phase)))] {
                    move(side + "Knee", y: 0.075 * lift)
                    move(side + "Ankle", y: 0.06 * lift)
                }
            case "arm-raise":
                let angle = progress * 70 * .pi / 180
                for (side, sign) in [("left", -1.0), ("right", 1.0)] {
                    move(side + "Elbow", x: sign * 0.14 * sin(angle), y: 0.14 * (1 - cos(angle)))
                    move(side + "Wrist", x: sign * 0.28 * sin(angle), y: 0.28 * (1 - cos(angle)))
                }
            default: break
            }
            frame = .init(time: frame.time, joints: joints)
            return frame
        }
    }
}
