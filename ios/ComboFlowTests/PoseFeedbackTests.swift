import XCTest
@testable import ComboFlow

final class PoseFeedbackTests: XCTestCase {
    private let exercises = [
        "weight-shift", "side-step", "mini-squat", "heel-raise", "march", "arm-raise",
        "seated-march", "knee-extension", "sit-to-stand", "seated-side-bend", "seated-reach", "seated-row",
        "bicep-curl", "front-raise", "shoulder-shrug", "side-leg-raise", "hamstring-curl",
        "side-tap", "forward-tap", "supported-knee-lift"
    ]

    func testCatalogCoversEveryDemonstrationAndSetup() {
        XCTAssertEqual(Technique.catalog.count, exercises.count)
        XCTAssertEqual(Set(Technique.catalog.map(\.id)), Set(exercises))
        XCTAssertEqual(Set(Technique.catalog.map(\.category)), ["Balance", "Strength", "Mobility", "Chair"])
        XCTAssertEqual(Set(Technique.catalog.filter(\.requiresChair).map(\.id)),
                       ["seated-march", "knee-extension", "sit-to-stand", "seated-side-bend", "seated-reach", "seated-row"])
        XCTAssertEqual(Set(Technique.catalog.filter(\.usesSupport).map(\.id)),
                       ["side-leg-raise", "hamstring-curl", "side-tap", "forward-tap", "supported-knee-lift"])
        XCTAssertTrue(Technique.catalog.allSatisfy {
            (20...30).contains($0.durationSeconds) && $0.instructions.count == 3 && $0.assetName == $0.id
            && !$0.cameraGuidance.isEmpty && !TechniqueEvidence.requiredJoints(for: $0.id).isEmpty
        })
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

    /// Sample complete loops at the camera's review rate, covering at least two seconds of motion.
    /// These ideal joint projections do not simulate Vision uncertainty or camera occlusion.
    func testRigMovementMatchesOnlyTheDemonstratedExercise() {
        let rig = ComboTechniqueRig()
        for technique in Technique.catalog {
            let cycle = rig.cycleDuration(for: technique.id)
            let duration = cycle * ceil((2 + 1.0 / 6) / cycle)
            let count = Int((duration * 6).rounded())
            let yaw: Double = technique.prefersAngledCamera ? 0.60 : 0
            let frames = (0..<count).map { i -> PoseFrame in
                let time = (Double(i) + 0.5) * duration / Double(count)
                rig.pose(techniqueID: technique.id, time: time)
                let projected = rig.currentJoints.mapValues { point -> PosePoint in
                    let horizontal = Double(point.x) * cos(yaw) - Double(point.z) * sin(yaw)
                    return .init(x: 0.28 + horizontal * 0.30, y: 0.12 + Double(point.y) * 0.30, confidence: 1)
                }
                return .init(time: time, joints: projected)
            }
            let matches = exercises.filter {
                PoseFeedback.evaluate(frames: frames, sampledFrames: count, techniqueID: $0).score != nil
            }
            XCTAssertEqual(matches, [technique.id], technique.title)
        }
    }

    func testNoPoseAndStaticPosesNeverInventGrades() {
        for id in exercises {
            XCTAssertNil(PoseFeedback.evaluate(frames: [], sampledFrames: 60, techniqueID: id).score)
            let neutral = samples(for: id)[0]
            let frames = (0..<61).map { PoseFrame(time: Double($0) * 0.2, joints: neutral.joints) }
            XCTAssertNil(PoseFeedback.evaluate(frames: frames, sampledFrames: frames.count, techniqueID: id).score, id)
        }
    }

    func testOneTrackingGlitchCannotCountAsARepetition() {
        for id in exercises {
            let sample = samples(for: id)
            let frames = sample.enumerated().map { index, frame in
                PoseFrame(time: frame.time, joints: index == 15 ? frame.joints : sample[0].joints)
            }
            XCTAssertNil(PoseFeedback.evaluate(frames: frames, sampledFrames: frames.count, techniqueID: id).score, id)
        }
    }

    func testMissingFramesCannotCreateTheAppearanceOfAHeldKneeLift() {
        let id = "supported-knee-lift"
        let original = samples(for: id)
        let sampled = original.enumerated().compactMap { index, frame in
            (6...8).contains(index % 15) ? nil : frame
        }
        XCTAssertNil(PoseFeedback.evaluate(frames: sampled, sampledFrames: original.count, techniqueID: id).score)
    }

    func testAboveShoulderArmLiftReceivesLowerRangeCue() {
        for id in ["front-raise", "arm-raise"] {
            let frames = samples(for: id, raiseDegrees: 110)
            let result = PoseFeedback.evaluate(frames: frames, sampledFrames: frames.count, techniqueID: id)
            XCTAssertTrue(result.cues.joined().contains("no higher than shoulder level"), id)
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

    func testBothSidesAreRequiredForBilateralExercise() {
        for id in ["arm-raise", "march", "seated-march", "knee-extension", "seated-reach", "seated-row",
                   "bicep-curl", "front-raise", "shoulder-shrug", "side-leg-raise", "hamstring-curl",
                   "side-tap", "forward-tap", "supported-knee-lift"] {
            let neutral = samples(for: id)[0]
            let frames = samples(for: id).map { frame -> PoseFrame in
                var joints = frame.joints
                for key in neutral.joints.keys where key.hasPrefix("right") { joints[key] = neutral.joints[key] }
                return .init(time: frame.time, joints: joints)
            }
            XCTAssertNil(PoseFeedback.evaluate(frames: frames, sampledFrames: frames.count, techniqueID: id).score, id)
        }
    }

    func testUnchangedRelativeBodyPoseDoesNotCountAsMovement() {
        let frames = (0..<61).map { index -> PoseFrame in
            let base = baseFrame(index: index)
            let shift = 0.06 * sin(Double(index) * .pi / 15)
            return .init(time: base.time, joints: base.joints.mapValues { .init(x: $0.x + shift, y: $0.y, confidence: $0.confidence) })
        }
        for id in exercises {
            XCTAssertNil(PoseFeedback.evaluate(frames: frames, sampledFrames: frames.count, techniqueID: id).score, id)
        }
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

    private func samples(for id: String, raiseDegrees: Double = 70) -> [PoseFrame] {
        (0..<61).map { index in
            var frame = baseFrame(index: index)
            var joints = frame.joints
            let phase = Double(index) * .pi / 15
            let progress = (1 - cos(phase)) / 2
            func move(_ key: String, x: Double = 0, y: Double = 0) {
                let p = joints[key]!
                joints[key] = .init(x: p.x + x, y: p.y + y, confidence: p.confidence)
            }
            // Project a seated thigh at a slight angle to the camera. A stand starts and ends seated.
            if Technique.find(id).requiresChair {
                let seated = id == "sit-to-stand" ? 1 - progress : 1
                for key in joints.keys where !key.contains("Ankle") && !key.contains("Knee") {
                    move(key, x: -0.11 * seated, y: -0.20 * seated)
                }
            }
            let sides = [("left", -1.0), ("right", 1.0)]
            let alternating = [("left", max(0, sin(phase))), ("right", max(0, -sin(phase)))]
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
            case "march", "seated-march", "supported-knee-lift":
                for (side, motion) in alternating {
                    let lift = id == "supported-knee-lift" ? min(1, motion * 1.6) : motion
                    move(side + "Knee", y: 0.075 * lift)
                    move(side + "Ankle", y: 0.06 * lift)
                }
            case "arm-raise", "front-raise":
                let angle = progress * raiseDegrees * .pi / 180
                for (side, direction) in sides {
                    let sign = id == "front-raise" ? 0.65 : direction
                    move(side + "Elbow", x: sign * 0.14 * sin(angle), y: 0.14 * (1 - cos(angle)))
                    move(side + "Wrist", x: sign * 0.28 * sin(angle), y: 0.28 * (1 - cos(angle)))
                }
            case "knee-extension":
                for (side, lift) in alternating {
                    move(side + "Ankle", x: 0.11 * lift, y: 0.15 * lift)
                }
            case "seated-side-bend":
                for (side, sign) in sides {
                    move(side + "Shoulder", x: 0.06 * sin(phase), y: -sign * 0.02 * sin(phase))
                }
            case "seated-reach":
                for (side, lift) in alternating {
                    let sign = side == "left" ? -1.0 : 1.0
                    move(side + "Elbow", x: sign * 0.08 * lift, y: 0.11 * lift)
                    move(side + "Wrist", x: sign * 0.16 * lift, y: 0.22 * lift)
                }
            case "seated-row":
                for (side, _) in sides {
                    move(side + "Elbow", x: 0.10 * progress, y: 0.12 * progress)
                    move(side + "Wrist", x: 0.09 + 0.11 * progress, y: 0.14 + 0.10 * progress)
                }
            case "bicep-curl":
                let bend = progress * 130 * .pi / 180
                for (side, _) in sides {
                    move(side + "Wrist", x: 0.09 * sin(bend), y: 0.14 * (1 - cos(bend)))
                }
            case "shoulder-shrug":
                for (side, _) in sides {
                    for part in ["Shoulder", "Elbow", "Wrist"] { move(side + part, y: 0.024 * progress) }
                }
            case "side-leg-raise", "side-tap", "forward-tap":
                for (side, lift) in alternating {
                    let direction = side == "left" && id != "forward-tap" ? -1.0 : 1.0
                    let height = id == "side-leg-raise" ? 0.04 * lift : 0.012 * sin(lift * .pi)
                    move(side + "Knee", x: direction * 0.07 * lift, y: height / 2)
                    move(side + "Ankle", x: direction * 0.14 * lift, y: height)
                }
            case "hamstring-curl":
                for (side, lift) in alternating {
                    move(side + "Ankle", x: -0.11 * lift, y: 0.10 * lift)
                }
            default: break
            }
            frame = .init(time: frame.time, joints: joints)
            return frame
        }
    }
}
