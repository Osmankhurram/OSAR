import AVFoundation
import SceneKit
import XCTest
@testable import ComboFlow

final class SimulationTests: XCTestCase {
    func testEveryCardMovieContainsOneCompleteRepetition() async throws {
        let rig = ComboTechniqueRig()
        for exercise in Technique.catalog {
            let url = try XCTUnwrap(Media.url("\(exercise.id)-preview", ext: "mp4"), exercise.id)
            let duration = try await AVURLAsset(url: url).load(.duration)
            XCTAssertEqual(duration.seconds, rig.cycleDuration(for: exercise.id), accuracy: 1.0 / 30, exercise.id)
        }
    }

    func testExpressionChangesWithEffortAndRecoversAcrossTheLoop() throws {
        let rig = ComboTechniqueRig()
        func node(_ name: String) throws -> SCNNode {
            try XCTUnwrap(rig.scene.rootNode.childNode(withName: name, recursively: true))
        }
        let smile = try XCTUnwrap(node("Smile").childNodes.compactMap(\.morpher).first)
        let eyelid = try XCTUnwrap(node("leftEye").childNodes.compactMap(\.morpher).first)
        let brow = try node("leftBrow")
        let id = "arm-raise"
        func pose(_ fraction: Double) {
            rig.pose(techniqueID: id, time: fraction * rig.cycleDuration(for: id))
        }
        pose(0)
        let rest = smile.weight(forTargetAt: 0)
        let relaxedBrow = brow.simdPosition.y
        pose(0.2)
        XCTAssertGreaterThan(brow.simdPosition.y, relaxedBrow)
        pose(0.5)
        XCTAssertLessThan(smile.weight(forTargetAt: 0), rest - 0.25)
        XCTAssertEqual(eyelid.weight(forTargetAt: 0), 0)
        pose(0.71)
        XCTAssertGreaterThan(eyelid.weight(forTargetAt: 0), 0.98)
        pose(0.82)
        XCTAssertEqual(eyelid.weight(forTargetAt: 0), 0)
        XCTAssertGreaterThan(smile.weight(forTargetAt: 0), rest)
        pose(0.99999)
        XCTAssertEqual(smile.weight(forTargetAt: 0), rest, accuracy: 0.001)
        for exercise in Technique.catalog {
            for step in ExerciseTutorial(id: exercise.id).steps {
                rig.pose(techniqueID: exercise.id, time: step.preview * rig.cycleDuration(for: exercise.id))
                XCTAssertLessThan(eyelid.weight(forTargetAt: 0), 0.03, "\(exercise.id) \(step.title)")
            }
        }
    }

    func testPreviewKeepsTheEntireActionInOneStableFrame() throws {
        let rig = ComboTechniqueRig()
        let camera = try XCTUnwrap(rig.camera.camera)
        let root = rig.scene.rootNode
        let upperBody = ["arm-raise", "front-raise", "bicep-curl", "seated-reach", "seated-row", "seated-side-bend"]
        let sides = try ["left", "right"].map { side in
            (side, try XCTUnwrap(root.childNode(withName: side + "Hand", recursively: true)),
             try XCTUnwrap(root.childNode(withName: side + "Shoe", recursively: true)))
        }
        for exercise in Technique.catalog {
            let id = exercise.id
            rig.pose(techniqueID: id, time: 0)
            let fullScale = camera.orthographicScale
            for aspect: Float in [578.0 / 518, ComboTechniqueRig.playerAspect, 1.25, 4.0 / 3] {
                rig.pose(techniqueID: id, time: 0, preview: true, aspect: aspect)
                let center = rig.camera.simdPosition
                let scale = Float(camera.orthographicScale)
                XCTAssertLessThan(Double(scale), fullScale, id)
                func check(_ point: SIMD3<Float>, from node: SCNNode? = nil, line: UInt = #line) {
                    let p = rig.camera.simdConvertPosition(point, from: node)
                    XCTAssertLessThan(max(abs(p.x) / aspect, abs(p.y)), 0.96 * scale, id, line: line)
                }
                for i in 0...32 {
                    let time = Double(i) / 32 * rig.cycleDuration(for: id)
                    rig.pose(techniqueID: id, time: time, preview: true, aspect: aspect)
                    XCTAssertEqual(rig.camera.simdPosition, center, id)
                    XCTAssertEqual(Float(camera.orthographicScale), scale, id)
                    let joints = rig.currentJoints
                    for (side, hand, shoe) in sides {
                        if id == "shoulder-shrug" {
                            check(try XCTUnwrap(joints[side + "Shoulder"]))
                            continue
                        }
                        if id != "heel-raise" { check(try XCTUnwrap(joints[side + "Hip"])) }
                        if upperBody.contains(id) || ["sit-to-stand", "mini-squat"].contains(id) {
                            check(try XCTUnwrap(joints[side + "Shoulder"]))
                            check(try XCTUnwrap(joints[side + "Elbow"]))
                            check(SIMD3(0, -0.145, 0), from: hand) // fingertips
                        }
                        if !upperBody.contains(id) {
                            if id != "heel-raise" { check(try XCTUnwrap(joints[side + "Knee"])) }
                            check(SIMD3(0, -0.10, -0.085), from: shoe)
                            check(SIMD3(0, -0.10, 0.18), from: shoe)
                        }
                        if exercise.usesSupport && side == "right" { check(.zero, from: hand) }
                    }
                }
            }
        }
    }

    @MainActor
    func testGuidedLoopZoomsInAndRestoresContextOnDragAndSteps() throws {
        let player = TechniqueSimulationView.Coordinator()
        let scene = SCNView()
        let camera = try XCTUnwrap(player.rig.camera.camera)
        let setup = ExerciseTutorial(id: "heel-raise").steps.first
        var view = TechniqueSimulationView(techniqueID: "heel-raise", step: setup)
        player.configure(view, reduceMotion: false)
        player.renderer(scene, updateAtTime: 0)
        let full = camera.orthographicScale
        view.step = nil
        player.configure(view, reduceMotion: false)
        player.renderer(scene, updateAtTime: 1)
        player.renderer(scene, updateAtTime: 1.24)
        let halfway = camera.orthographicScale
        player.renderer(scene, updateAtTime: 1.5)
        let close = camera.orthographicScale
        XCTAssertLessThan(close, full / 2)
        XCTAssertGreaterThan(halfway, close)
        XCTAssertLessThan(halfway, full)
        player.drag(.began, widthFraction: 0)
        player.drag(.ended, widthFraction: 0.1)
        player.renderer(scene, updateAtTime: 2)
        XCTAssertEqual(camera.orthographicScale, full)
        view.angle = .front
        player.configure(view, reduceMotion: true)
        view.angle = .guided
        player.configure(view, reduceMotion: true)
        player.renderer(scene, updateAtTime: 2)
        XCTAssertEqual(camera.orthographicScale, close)
        view.step = setup
        view.animated = false
        player.configure(view, reduceMotion: false)
        player.renderer(scene, updateAtTime: 2)
        XCTAssertEqual(camera.orthographicScale, full)
    }

    @MainActor
    func testTutorialHoldsSetupThenStopsAtTheEndOfEachAction() {
        let coordinator = TechniqueSimulationView.Coordinator()
        let scene = SCNView()
        let reference = ComboTechniqueRig()
        for exercise in Technique.catalog {
            let cycle = reference.cycleDuration(for: exercise.id)
            for step in ExerciseTutorial(id: exercise.id).steps {
                let view = TechniqueSimulationView(techniqueID: exercise.id, step: step)
                coordinator.configure(view, reduceMotion: false)
                coordinator.renderer(scene, updateAtTime: 0)
                for elapsed in [0.25, 0.75, 1.25, 4.8, 10.0] {
                    coordinator.renderer(scene, updateAtTime: elapsed)
                    let start = step.range.lowerBound * cycle
                    let end = step.range.upperBound * cycle
                    let time = min(end, start + max(0, elapsed - 0.55))
                    reference.pose(techniqueID: exercise.id, time: time, restingTime: step.isSetup ? elapsed : nil)
                    XCTAssertEqual(coordinator.rig.currentJoints, reference.currentJoints, "\(exercise.id) \(step.title)")
                }
            }
        }
    }

    @MainActor
    func testPausedStepPreviewAndReplayPreserveSpeedAndView() {
        let coordinator = TechniqueSimulationView.Coordinator()
        let scene = SCNView()
        let reference = ComboTechniqueRig()
        let steps = ExerciseTutorial(id: "arm-raise").steps
        var player = TechniqueSimulationView(techniqueID: "arm-raise", animated: false, speed: 0.5, angle: .side)
        func tick(_ time: Double, phase: Double) {
            coordinator.configure(player, reduceMotion: true)
            coordinator.renderer(scene, updateAtTime: time)
            reference.pose(techniqueID: "arm-raise", time: phase * 3)
            XCTAssertEqual(coordinator.rig.viewYaw, Float.pi / 2, accuracy: 0.001)
            XCTAssertEqual(coordinator.rig.currentJoints, reference.currentJoints)
        }
        player.step = steps[1]
        tick(0, phase: 0.5)
        player.step = steps[2]
        tick(1, phase: 0.75)
        player.animated = true
        tick(2, phase: 0.5)
        tick(4.05, phase: 0.75)
        player.animated = false
        tick(9, phase: 0.75)
        player.animated = true
        tick(22, phase: 0.75)
        tick(32, phase: 1)
        player.sequence += 1
        tick(33, phase: 0.5)
        player.step = nil
        tick(34, phase: 0)
        tick(41.5, phase: 0.25)
    }

    func testRealTimeExerciseCadence() {
        let rig = ComboTechniqueRig()
        for technique in Technique.catalog {
            let id = technique.id
            let cycle = rig.cycleDuration(for: id)
            switch id {
            case "march", "seated-march":
                XCTAssertTrue((0.7...0.9).contains(cycle / 2), id)
            case "side-step":
                XCTAssertTrue((0.7...1.0).contains(cycle / 4), id)
            case "supported-knee-lift":
                XCTAssertTrue((3...3.5).contains(cycle / 2), id)
            case "seated-side-bend", "knee-extension", "seated-reach", "side-leg-raise", "hamstring-curl",
                 "weight-shift", "side-tap", "forward-tap":
                XCTAssertTrue((1.3...2.5).contains(cycle / 2), id)
            case "sit-to-stand":
                XCTAssertTrue((3.5...4.5).contains(cycle), id)
            default:
                XCTAssertTrue((2...3).contains(cycle), id)
            }
        }
    }

    @MainActor
    func testPlaybackFollowsElapsedTimeAcrossDroppedFramesSpeedChangesAndPause() {
        let view = SCNView()
        let coordinator = TechniqueSimulationView.Coordinator()
        let reference = ComboTechniqueRig()
        var player = TechniqueSimulationView(techniqueID: "march")
        coordinator.configure(player, reduceMotion: false)
        var now = 12.0
        coordinator.renderer(view, updateAtTime: now)
        var elapsed = 0.0
        for speed in [DemonstrationSpeed.normal] + DemonstrationSpeed.allCases {
            player.speed = speed.rawValue
            coordinator.configure(player, reduceMotion: false)
            for interval in [0.25, 0.125, 0.0625] {
                now += interval
                elapsed += interval * speed.rawValue
                coordinator.renderer(view, updateAtTime: now)
                reference.pose(techniqueID: "march", time: elapsed)
                XCTAssertEqual(coordinator.rig.currentJoints, reference.currentJoints, speed.label)
            }
        }
        player.animated = false
        coordinator.configure(player, reduceMotion: false)
        coordinator.renderer(view, updateAtTime: now + 3)
        player.animated = true
        coordinator.configure(player, reduceMotion: false)
        coordinator.renderer(view, updateAtTime: now + 10)
        XCTAssertEqual(coordinator.rig.currentJoints, reference.currentJoints)
        coordinator.renderer(view, updateAtTime: now + 10.125)
        reference.pose(techniqueID: "march", time: elapsed + 0.125 * player.speed)
        XCTAssertEqual(coordinator.rig.currentJoints, reference.currentJoints)
    }

    @MainActor
    func testAngleChangesEaseDuringPlaybackAndSnapWhenPausedOrReducingMotion() {
        let view = SCNView()
        let coordinator = TechniqueSimulationView.Coordinator()
        var player = TechniqueSimulationView(techniqueID: "march", speed: 0.25, angle: .front)
        coordinator.configure(player, reduceMotion: false)
        coordinator.renderer(view, updateAtTime: 0)
        player.angle = .side
        coordinator.configure(player, reduceMotion: false)
        let target = StudioAngle.side.yaw!
        for frame in 1...30 {
            coordinator.renderer(view, updateAtTime: Double(frame) / 60)
            if frame == 12 {
                XCTAssertGreaterThan(coordinator.rig.viewYaw, 0)
                XCTAssertLessThan(coordinator.rig.viewYaw, target)
            }
        }
        XCTAssertEqual(coordinator.rig.viewYaw, target, accuracy: 0.001)
        let held = coordinator.rig.currentJoints
        player.animated = false
        player.angle = .front
        coordinator.configure(player, reduceMotion: false)
        coordinator.renderer(view, updateAtTime: 1)
        XCTAssertEqual(coordinator.rig.viewYaw, 0)
        XCTAssertEqual(coordinator.rig.currentJoints, held)
        player.animated = true
        coordinator.configure(player, reduceMotion: true)
        player.angle = .side
        coordinator.configure(player, reduceMotion: true)
        coordinator.renderer(view, updateAtTime: 2)
        XCTAssertEqual(coordinator.rig.viewYaw, target)
    }

    @MainActor
    func testDragTurnsThroughBothSidesAndBackWithoutMovingAPausedPose() {
        let renderer = SCNView()
        let player = TechniqueSimulationView.Coordinator()
        var scene = TechniqueSimulationView(techniqueID: "seated-march", animated: false, angle: .front)
        player.configure(scene, reduceMotion: true)
        player.renderer(renderer, updateAtTime: 0)
        let held = player.rig.currentJoints
        for (turn, expected) in [(-0.25, StudioAngle.side), (-0.5, .back), (-0.75, .otherSide),
                                 (-1, .front), (0.25, .otherSide)] {
            scene.angle = .rotating(from: 0, widthFraction: Float(turn))
            player.configure(scene, reduceMotion: true)
            player.renderer(renderer, updateAtTime: 1)
            XCTAssertEqual(player.rig.viewYaw, expected.yaw!, accuracy: 0.001)
            XCTAssertEqual(player.rig.currentJoints, held)
            XCTAssertTrue(scene.angle.label.hasPrefix(expected.label))
        }
    }

    @MainActor
    func testRapidDragsOnlyPoseOncePerFrameAndKeepPlaybackMoving() {
        let scene = SCNView()
        let player = TechniqueSimulationView.Coordinator()
        let reference = ComboTechniqueRig()
        var view = TechniqueSimulationView(techniqueID: "march", angle: .front)
        player.configure(view, reduceMotion: false)
        player.renderer(scene, updateAtTime: 0)
        for frame in 1...60 {
            let start = player.rig.viewYaw
            // Multiple touch events can arrive before the next display refresh.
            for sample in 1...4 {
                view.angle = .rotating(from: start, widthFraction: Float(sample) / 160)
                player.configure(view, reduceMotion: false)
            }
            XCTAssertEqual(player.rig.viewYaw, start, "Touch handling must not mutate the live scene")
            let time = Double(frame) / 60
            player.renderer(scene, updateAtTime: time)
            XCTAssertEqual(player.rig.viewYaw, view.angle.yaw!, accuracy: 0.001)
            reference.pose(techniqueID: "march", time: time)
            XCTAssertEqual(player.rig.currentJoints, reference.currentJoints)
        }
    }

    @MainActor
    func testDragTakesOverAPresetWithoutPublishingEveryTouchAndSurvivesCancellation() {
        let scene = SCNView()
        let player = TechniqueSimulationView.Coordinator()
        var published = [StudioAngle]()
        var view = TechniqueSimulationView(techniqueID: "march", angle: .front, onRotate: { published.append($0) })
        player.configure(view, reduceMotion: false)
        player.renderer(scene, updateAtTime: 0)
        view.angle = .side
        player.configure(view, reduceMotion: false)
        player.renderer(scene, updateAtTime: 0.24)
        let start = player.rig.viewYaw
        player.drag(.began, widthFraction: 0)
        for i in 1...30 { player.drag(.changed, widthFraction: -Float(i) / 120) }
        XCTAssertEqual(published, [.dragged(start)])
        XCTAssertEqual(player.rig.viewYaw, start)
        // SwiftUI can acknowledge the initial angle after the finger has already moved.
        view.angle = published.first ?? .guided
        player.configure(view, reduceMotion: false)
        player.renderer(scene, updateAtTime: 0.26)
        let turned = player.rig.viewYaw
        XCTAssertEqual(turned, start + .pi / 2, accuracy: 0.001)
        player.drag(.cancelled, widthFraction: 0)
        XCTAssertEqual(published, [.dragged(start), .dragged(turned)])
        player.renderer(scene, updateAtTime: 0.6)
        XCTAssertEqual(player.rig.viewYaw, turned)
    }

    @MainActor
    func testDragTakesOverMovingCameraAndPresetUsesShortRouteAcrossBack() {
        let scene = SCNView()
        let player = TechniqueSimulationView.Coordinator()
        var view = TechniqueSimulationView(techniqueID: "march", angle: .front)
        player.configure(view, reduceMotion: false)
        player.renderer(scene, updateAtTime: 0)
        view.angle = .side
        player.configure(view, reduceMotion: false)
        player.renderer(scene, updateAtTime: 0.24)
        view.angle = .rotating(from: player.rig.viewYaw, widthFraction: -0.25)
        player.configure(view, reduceMotion: false)
        player.renderer(scene, updateAtTime: 0.24)
        XCTAssertEqual(player.rig.viewYaw, 3 * .pi / 4, accuracy: 0.001)
        view.angle = .otherSide
        player.configure(view, reduceMotion: false)
        player.renderer(scene, updateAtTime: 0.48)
        XCTAssertLessThan(player.rig.camera.simdPosition.z, -5)
        player.renderer(scene, updateAtTime: 0.74)
        XCTAssertEqual(player.rig.camera.simdPosition.x, -6, accuracy: 0.001)
    }

    func testEachLimbHasOneSkinSpanningItsHinge() throws {
        let rig = ComboTechniqueRig()
        let shoe = try XCTUnwrap(rig.scene.rootNode.childNode(withName: "leftShoe", recursively: true))
        let skins = try XCTUnwrap(shoe.parent).childNodes.compactMap(\.skinner)
        for side in ["left", "right"] {
            for chain in [["Upper", "Elbow", "Lower"], ["Thigh", "Knee", "Shin"]] {
                let names = Set(chain.map { side + $0 })
                let matches = skins.filter { names.isSubset(of: $0.bones.compactMap(\.name)) }
                XCTAssertEqual(matches.count, 1, "\(side) \(chain)")
            }
        }
    }

    func testBonesRetainLengthAndJointsMeetAtLoopBoundary() throws {
        let rig = ComboTechniqueRig()
        let segments = [("Shoulder", "Elbow"), ("Elbow", "Wrist"), ("Hip", "Knee"), ("Knee", "Ankle")]
        let rest = rig.currentJoints
        for id in Technique.catalog.map(\.id) + ["welcome"] {
            let duration = rig.cycleDuration(for: id)
            for frame in 0..<60 {
                rig.pose(techniqueID: id, time: duration * Double(frame) / 60)
                let joints = rig.currentJoints
                for side in ["left", "right"] {
                    for (a, b) in segments {
                        let from = side + a, to = side + b
                        let target = simd_distance(try XCTUnwrap(rest[from]), try XCTUnwrap(rest[to]))
                        let length = simd_distance(try XCTUnwrap(joints[from]), try XCTUnwrap(joints[to]))
                        XCTAssertEqual(length, target, accuracy: 0.001, "\(id) \(from) to \(to)")
                    }
                }
            }
            // Straddle the wrap. Evaluating at exactly one cycle just replays frame zero.
            rig.pose(techniqueID: id, time: duration - 0.001)
            let last = rig.currentJoints
            rig.pose(techniqueID: id, time: duration + 0.001)
            let first = rig.currentJoints
            for (name, point) in last {
                XCTAssertLessThan(simd_distance(point, try XCTUnwrap(first[name])), 0.002, "\(id) \(name)")
            }
        }
    }

    func testHeelRaisePivotsOnToesAndTapsReachTheFloor() throws {
        let rig = ComboTechniqueRig()
        for (side, tapPhase) in [("left", 0.25), ("right", 0.75)] {
            let shoe = try XCTUnwrap(rig.scene.rootNode.childNode(withName: side + "Shoe", recursively: true))
            func toe(_ id: String, _ phase: Double) -> SIMD3<Float> {
                rig.pose(techniqueID: id, time: rig.cycleDuration(for: id) * phase)
                return shoe.simdPosition + shoe.simdOrientation.act(SIMD3(0, -0.10, 0.17))
            }
            let start = toe("heel-raise", 0)
            for i in 1...24 {
                XCTAssertLessThan(simd_distance(start, toe("heel-raise", Double(i) / 24)), 0.001, side)
            }
            for id in ["side-tap", "forward-tap"] {
                let tap = toe(id, tapPhase)
                XCTAssertEqual(tap.y, 0, accuracy: 0.001, "\(id) \(side)")
                XCTAssertGreaterThan(simd_distance(start, tap), 0.1, "\(id) \(side)")
            }
        }
    }

    func testWaveRotationsStayContinuousThroughVerticalAndAcrossWrap() throws {
        let rig = ComboTechniqueRig()
        let arm = try ["leftUpper", "leftElbow", "leftLower", "leftHand"].map {
            try XCTUnwrap(rig.scene.rootNode.childNode(withName: $0, recursively: true))
        }
        rig.pose(techniqueID: "welcome", time: 0)
        var previous = arm.map(\.simdOrientation)
        for frame in 1...Int(rig.cycleDuration(for: "welcome") * 60) {
            rig.pose(techniqueID: "welcome", time: Double(frame) / 60)
            for (i, node) in arm.enumerated() {
                let rotation = node.simdOrientation
                // Opposite quaternion signs represent the same physical rotation.
                let agreement = abs(simd_dot(previous[i].vector, rotation.vector))
                XCTAssertGreaterThan(agreement, cos(Float.pi / 36), "\(node.name ?? "") at frame \(frame)")
                previous[i] = rotation
            }
        }
    }

    func testEveryExerciseHasAVisibleContinuousLoopAndPoster() throws {
        let rig = ComboTechniqueRig()
        let athlete = try XCTUnwrap(rig.scene.rootNode.childNodes.first { $0.childNode(withName: "leftShoe", recursively: false) != nil })
        let parts = athlete.childNodes.filter { !($0.name ?? "").contains("Eye") }
        XCTAssertGreaterThan(parts.count, 10)
        for technique in Technique.catalog {
            let id = technique.id
            XCTAssertNotNil(Media.poster(id), id)
            let duration = rig.cycleDuration(for: id)
            func positions(_ time: Double) -> [SIMD3<Float>] {
                rig.pose(techniqueID: id, time: time)
                return parts.map(\.simdPosition)
            }
            let neutral = positions(0)
            let poster = positions(rig.posterTime(for: id))
            XCTAssertTrue(zip(neutral, poster).contains { simd_distance($0, $1) > 0.03 }, id)
            var previous = neutral
            for frame in 1...120 {
                let current = positions(duration * Double(frame) / 120)
                XCTAssertTrue(zip(previous, current).allSatisfy { simd_distance($0, $1) < 0.13 }, id)
                previous = current
            }
            XCTAssertEqual(neutral, previous, id)
        }
    }

    func testSupportHandAndPlantedFeetDoNotDrift() throws {
        let rig = ComboTechniqueRig()
        func part(_ name: String) throws -> SCNNode {
            try XCTUnwrap(rig.scene.rootNode.childNode(withName: name, recursively: true))
        }
        let hand = try part("rightHand"), left = try part("leftShoe"), right = try part("rightShoe")
        for exercise in Technique.catalog {
            let id = exercise.id
            rig.pose(techniqueID: id, time: 0)
            let grip = hand.simdPosition, l = left.simdPosition, r = right.simdPosition
            for i in 1...24 {
                rig.pose(techniqueID: id, time: Double(i) * rig.cycleDuration(for: id) / 24)
                if exercise.usesSupport { XCTAssertEqual(hand.simdPosition, grip, id) }
                if ["weight-shift", "mini-squat", "sit-to-stand", "seated-side-bend"].contains(id) {
                    XCTAssertEqual(left.simdPosition, l, id)
                    XCTAssertEqual(right.simdPosition, r, id)
                }
            }
        }
    }
}

extension SimulationTests {
    func testTutorialStepsCoverTheMovementsDescribedByEachInstruction() {
        for technique in Technique.catalog {
            let id = technique.id
            let tutorial = ExerciseTutorial(id: id)
            XCTAssertEqual(tutorial.steps.count, technique.instructions.count, id)
            XCTAssertFalse(tutorial.summary.isEmpty, id)
            let split: Double
            switch id {
            case "seated-row": split = 1
            case "march", "side-step", "arm-raise", "front-raise", "heel-raise", "mini-squat",
                 "sit-to-stand", "bicep-curl", "shoulder-shrug": split = 0.5
            case "seated-march": split = 0.245
            case "supported-knee-lift": split = 0.335
            default: split = 0.25
            }
            let start = id == "seated-row" ? 0.5 : 0
            let recovery = id == "seated-row" ? 0 : split
            let finish = id == "march" ? 1.5 : (id == "seated-reach" ? 0.5 : 1)
            XCTAssertEqual(tutorial.steps.map(\.range), [start...start, start...split, recovery...finish], id)
            for step in tutorial.steps {
                XCTAssertFalse(step.title.isEmpty, id)
                XCTAssertTrue(step.range.contains(step.preview), id)
            }
        }
    }

    func testTutorialPreviewsShowTheInstructedJointsMoving() throws {
        let rig = ComboTechniqueRig()
        for technique in Technique.catalog {
            let id = technique.id
            let steps = ExerciseTutorial(id: id).steps
            guard steps.count == 3 else { return XCTFail("Missing tutorial steps for \(id)") }
            func pose(_ phase: Double) -> [String: SIMD3<Float>] {
                rig.pose(techniqueID: id, time: phase * rig.cycleDuration(for: id))
                return rig.currentJoints
            }
            let setup = pose(steps[0].preview)
            let action = pose(steps[1].preview)
            let recovery = pose(steps[2].preview)
            func change(_ joint: String, in frame: [String: SIMD3<Float>]) throws -> SIMD3<Float> {
                try XCTUnwrap(frame[joint]) - XCTUnwrap(setup[joint])
            }
            switch id {
            case "arm-raise", "front-raise", "bicep-curl": XCTAssertGreaterThan(try change("leftWrist", in: action).y, 0.3, id)
            case "shoulder-shrug": XCTAssertGreaterThan(try change("leftShoulder", in: action).y, 0.045, id)
            case "heel-raise": XCTAssertGreaterThan(try change("leftAnkle", in: action).y, 0.04, id)
            case "mini-squat": XCTAssertLessThan(try change("leftHip", in: action).y, -0.1, id)
            case "sit-to-stand": XCTAssertGreaterThan(try change("leftHip", in: action).y, 0.3, id)
            case "seated-row": XCTAssertGreaterThan(try change("leftWrist", in: action).z, 0.25, id)
            case "seated-reach":
                let raised = try change("leftWrist", in: action).y
                let lowering = try change("leftWrist", in: recovery).y
                XCTAssertGreaterThan(raised, 0.4)
                XCTAssertGreaterThan(lowering, 0.2 * raised)
                XCTAssertLessThan(lowering, 0.8 * raised)
                // Throughout Lower, the same arm returns and the other arm stays down.
                var height = raised
                for i in 1...60 {
                    let span = steps[2].range
                    let frame = pose(span.lowerBound + (span.upperBound - span.lowerBound) * Double(i) / 60)
                    let next = try change("leftWrist", in: frame).y
                    XCTAssertLessThanOrEqual(next, height + 0.001)
                    XCTAssertEqual(try change("rightWrist", in: frame).y, 0, accuracy: 0.015)
                    height = next
                }
                XCTAssertEqual(height, 0, accuracy: 0.015)
                XCTAssertGreaterThan(try change("rightWrist", in: pose(0.75)).y, 0.4)
            case "side-step":
                for ankle in ["leftAnkle", "rightAnkle"] {
                    XCTAssertGreaterThan(try change(ankle, in: pose(steps[1].range.upperBound)).x, 0.2, id)
                    XCTAssertEqual(try change(ankle, in: pose(steps[2].range.upperBound)).x, 0, accuracy: 0.001, id)
                }
            case "weight-shift", "seated-side-bend":
                XCTAssertGreaterThan(try change("leftShoulder", in: action).x, 0.075, id)
                XCTAssertLessThan(try change("leftShoulder", in: recovery).x, -0.075, id)
            default:
                XCTAssertGreaterThan(simd_length(try change("leftAnkle", in: action)), 0.1, id)
                XCTAssertGreaterThan(simd_length(try change("rightAnkle", in: recovery)), 0.1, id)
            }
        }
    }
}
