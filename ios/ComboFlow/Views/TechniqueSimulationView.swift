import SwiftUI
import SceneKit
import simd

/// A local, deterministic 3D movement illustration. Uses the same rig in card and replay modes.
/// Geometry and timings are inspectable; qualified exercise-professional review is still required before release.
struct TechniqueSimulationView: UIViewRepresentable {
    let techniqueID: String
    var animated: Bool = true
    var mirrored: Bool = false
    var speed: Double = 1

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> SCNView {
        let view = SCNView()
        view.backgroundColor = UIColor(red: 0.94, green: 0.96, blue: 0.92, alpha: 1)
        view.scene = context.coordinator.rig.scene
        view.pointOfView = context.coordinator.rig.camera
        view.delegate = context.coordinator
        view.antialiasingMode = .multisampling4X
        view.preferredFramesPerSecond = 60
        view.autoenablesDefaultLighting = false
        view.allowsCameraControl = false
        view.isUserInteractionEnabled = false
        view.accessibilityLabel = "Three-dimensional \(techniqueID.replacingOccurrences(of: "-", with: " ")) movement illustration"
        context.coordinator.configure(techniqueID: techniqueID, animated: animated, mirrored: mirrored, speed: speed)
        view.isPlaying = animated
        return view
    }

    func updateUIView(_ uiView: SCNView, context: Context) {
        context.coordinator.configure(techniqueID: techniqueID, animated: animated, mirrored: mirrored, speed: speed)
        uiView.isPlaying = animated
        if !animated { uiView.setNeedsDisplay() }
    }

    static func dismantleUIView(_ uiView: SCNView, coordinator: Coordinator) {
        uiView.isPlaying = false
        uiView.delegate = nil
        uiView.scene = nil
    }

    final class Coordinator: NSObject, SCNSceneRendererDelegate {
        let rig = ComboTechniqueRig()
        private let lock = NSLock()
        private var configuration = (id: "march", animated: true, mirrored: false, speed: 1.0)
        private var origin: TimeInterval?
        private var configured = false
        private var lastElapsed: TimeInterval = 0
        private var resumeOffset: TimeInterval = 0

        func configure(techniqueID: String, animated: Bool, mirrored: Bool, speed: Double) {
            lock.lock()
            let first = !configured
            let techniqueChanged = configuration.id != techniqueID
            let mirrorChanged = configuration.mirrored != mirrored
            if first || techniqueChanged {
                origin = nil
                lastElapsed = 0
                resumeOffset = 0
            } else if configuration.animated != animated || configuration.speed != speed {
                origin = nil
                resumeOffset = lastElapsed
            }
            configuration = (techniqueID, animated, mirrored, speed)
            configured = true
            let showPoster = !animated && (first || techniqueChanged)
            if showPoster {
                lastElapsed = rig.posterTime(for: techniqueID)
                resumeOffset = lastElapsed
            }
            let frozenTime = lastElapsed
            lock.unlock()
            if showPoster || (!animated && mirrorChanged) {
                rig.pose(techniqueID: techniqueID, time: frozenTime, mirrored: mirrored)
            }
        }

        func renderer(_ renderer: SCNSceneRenderer, updateAtTime time: TimeInterval) {
            lock.lock()
            let config = configuration
            guard config.animated else { lock.unlock(); return }
            if origin == nil { origin = time }
            let elapsed = resumeOffset + (time - (origin ?? time)) * config.speed
            lastElapsed = elapsed
            lock.unlock()
            rig.pose(techniqueID: config.id, time: elapsed, mirrored: config.mirrored)
        }
    }
}

/// Two-bone inverse kinematics preserves limb lengths during gentle exercise.
/// The same deterministic rig drives in-app demonstrations and exported artwork.
final class ComboTechniqueRig {
    let scene = SCNScene()
    let camera = SCNNode()
    private let athlete = SCNNode()
    private let torso = SCNNode()
    private let head = SCNNode()
    private let pelvis = SCNNode()
    private let neck = SCNNode()
    private var bones: [String: SCNNode] = [:]
    private var joints: [String: SCNNode] = [:]
    private var hands: [String: SCNNode] = [:]
    private var shoes: [String: SCNNode] = [:]

    private static func material(_ color: UIColor) -> SCNMaterial {
        let material = SCNMaterial()
        material.diffuse.contents = color
        material.lightingModel = .blinn
        material.specular.contents = UIColor(white: 0.13, alpha: 1)
        material.shininess = 0.18
        material.roughness.contents = 0.85
        return material
    }
    private let yellow = material(UIColor(red: 0.21, green: 0.48, blue: 0.39, alpha: 1))
    private let skin = material(UIColor(red: 0.88, green: 0.82, blue: 0.65, alpha: 1))
    private let dark = material(UIColor(red: 0.15, green: 0.22, blue: 0.18, alpha: 1))
    private let sole = material(UIColor(red: 0.66, green: 0.72, blue: 0.61, alpha: 1))

    init() {
        scene.background.contents = UIColor(red: 0.94, green: 0.96, blue: 0.92, alpha: 1)
        scene.rootNode.addChildNode(athlete)
        buildStudio()
        buildAthlete()
        pose(techniqueID: "march", time: 0, mirrored: false)
    }

    func cycleDuration(for techniqueID: String) -> TimeInterval {
        switch techniqueID {
        case "weight-shift": return 8
        case "side-step": return 8
        case "march": return 6
        default: return 6
        }
    }

    func posterTime(for techniqueID: String) -> TimeInterval {
        switch techniqueID {
        case "weight-shift": return 2
        case "side-step": return 1.6
        case "mini-squat", "heel-raise", "arm-raise": return 2.7
        case "march": return 1.7
        default: return 0
        }
    }

    private func buildStudio() {
        let floor = SCNFloor()
        floor.reflectivity = 0
        floor.materials = [Self.material(UIColor(red: 0.94, green: 0.96, blue: 0.92, alpha: 1))]
        scene.rootNode.addChildNode(SCNNode(geometry: floor))

        // A quiet oval under the feet gives depth without competing with the movement.
        let ring = SCNTorus(ringRadius: 0.78, pipeRadius: 0.004)
        let ringMaterial = Self.material(UIColor(red: 0.70, green: 0.78, blue: 0.69, alpha: 1))
        ring.materials = [ringMaterial]
        let ringNode = SCNNode(geometry: ring)
        ringNode.position.y = 0.008
        scene.rootNode.addChildNode(ringNode)

        camera.camera = SCNCamera()
        camera.camera?.usesOrthographicProjection = true
        camera.camera?.orthographicScale = 1.16
        camera.camera?.zNear = 0.1
        camera.camera?.zFar = 30
        camera.camera?.wantsHDR = true
        camera.camera?.wantsExposureAdaptation = false
        camera.camera?.exposureOffset = 0.15
        camera.position = SCNVector3(2.4, 2.0, 6.0)
        camera.look(at: SCNVector3(0, 1.04, 0))
        scene.rootNode.addChildNode(camera)

        let key = SCNNode()
        key.light = SCNLight()
        key.light?.type = .spot
        key.light?.intensity = 1000
        key.light?.color = UIColor(red: 1, green: 0.97, blue: 0.88, alpha: 1)
        key.light?.spotInnerAngle = 35
        key.light?.spotOuterAngle = 75
        key.light?.castsShadow = true
        key.light?.shadowRadius = 7
        key.light?.shadowMapSize = CGSize(width: 1024, height: 1024)
        key.light?.shadowColor = UIColor.black.withAlphaComponent(0.16)
        key.position = SCNVector3(-2, 5, 4)
        key.look(at: SCNVector3(0, 1, 0))
        scene.rootNode.addChildNode(key)

        let rim = SCNNode()
        rim.light = SCNLight()
        rim.light?.type = .omni
        rim.light?.intensity = 550
        rim.light?.color = UIColor(red: 0.83, green: 0.92, blue: 0.77, alpha: 1)
        rim.position = SCNVector3(2, 3, -2)
        scene.rootNode.addChildNode(rim)

        let fill = SCNNode()
        fill.light = SCNLight()
        fill.light?.type = .ambient
        fill.light?.intensity = 750
        fill.light?.color = UIColor(red: 0.82, green: 0.85, blue: 0.83, alpha: 1)
        scene.rootNode.addChildNode(fill)
    }

    private func add(_ geometry: SCNGeometry, material: SCNMaterial, parent: SCNNode? = nil) -> SCNNode {
        geometry.materials = [material]
        let node = SCNNode(geometry: geometry)
        (parent ?? athlete).addChildNode(node)
        return node
    }

    private func buildAthlete() {
        athlete.addChildNode(torso)
        athlete.addChildNode(head)
        athlete.addChildNode(pelvis)
        athlete.addChildNode(neck)
        // A simple everyday silhouette; no facial features, gloves, or muscle detailing.
        let shirt = add(SCNCapsule(capRadius: 0.235, height: 0.59), material: yellow, parent: torso)
        shirt.scale = SCNVector3(1, 1, 0.66)
        shirt.position.y = -0.025
        let skull = add(SCNSphere(radius: 0.15), material: skin, parent: head)
        skull.scale = SCNVector3(0.84, 1.12, 0.9)
        let neckShape = SCNCapsule(capRadius: 0.065, height: 0.14)
        neckShape.materials = [skin]
        neck.geometry = neckShape
        let trousers = add(SCNBox(width: 0.37, height: 0.23, length: 0.28, chamferRadius: 0.075), material: dark, parent: pelvis)
        trousers.position.y = -0.035

        for side in ["left", "right"] {
            for (part, radius) in [("upperArm", CGFloat(0.073)), ("forearm", 0.052), ("thigh", 0.095), ("shin", 0.073)] {
                let shape = SCNCapsule(capRadius: radius, height: 1)
                let material = part == "upperArm" ? yellow : (part == "forearm" ? skin : dark)
                bones[side + part] = add(shape, material: material)
            }
            for (part, radius) in [("shoulder", CGFloat(0.084)), ("elbow", 0.054), ("knee", 0.076)] {
                joints[side + part] = add(SCNSphere(radius: radius), material: part == "knee" ? dark : (part == "shoulder" ? yellow : skin))
            }
            let hand = add(SCNCapsule(capRadius: 0.045, height: 0.14), material: skin)
            hand.scale.z = 0.6
            hands[side] = hand
            let shoe = add(SCNBox(width: 0.15, height: 0.12, length: 0.29, chamferRadius: 0.05), material: sole)
            shoes[side] = shoe
        }
    }

    private func mix(_ start: SIMD3<Float>, _ end: SIMD3<Float>, _ amount: Float) -> SIMD3<Float> {
        start + (end - start) * amount
    }

    private func smooth(_ value: Double) -> Float {
        let v = Float(min(1, max(0, value)))
        // Quintic easing has continuous acceleration at the start, hold, and return.
        return v * v * v * (v * (6 * v - 15) + 10)
    }

    /// A slow rise, a brief hold, and a slow return; the ends have zero velocity.
    private func pulse(_ time: Double, start: Double, duration: Double) -> Float {
        let phase = (time - start) / duration
        guard phase > 0, phase < 1 else { return 0 }
        if phase < 0.42 { return smooth(phase / 0.42) }
        if phase < 0.58 { return 1 }
        return 1 - smooth((phase - 0.58) / 0.42)
    }

    private func elbow(from start: SIMD3<Float>, to requestedEnd: SIMD3<Float>, pole: SIMD3<Float>, upper: Float, lower: Float) -> (SIMD3<Float>, SIMD3<Float>) {
        let delta = requestedEnd - start
        let distance = min(max(simd_length(delta), 0.05), upper + lower - 0.012)
        let direction = simd_normalize(delta)
        let end = start + direction * distance
        let along = (upper * upper - lower * lower + distance * distance) / (2 * distance)
        let height = sqrt(max(0, upper * upper - along * along))
        let poleOffset = pole - start
        var perpendicular = poleOffset - direction * simd_dot(poleOffset, direction)
        if simd_length(perpendicular) < 0.001 { perpendicular = SIMD3(0, 0, 1) }
        return (start + direction * along + simd_normalize(perpendicular) * height, end)
    }

    private func bone(_ name: String, from start: SIMD3<Float>, to end: SIMD3<Float>) {
        guard let node = bones[name] else { return }
        let vector = end - start
        node.simdPosition = (start + end) * 0.5
        node.simdOrientation = simd_quatf(from: SIMD3<Float>(0, 1, 0), to: simd_normalize(vector))
        (node.geometry as? SCNCapsule)?.height = CGFloat(simd_length(vector))
    }

    func pose(techniqueID: String, time: TimeInterval, mirrored: Bool) {
        let t = time.truncatingRemainder(dividingBy: cycleDuration(for: techniqueID))
        let repetition = pulse(t, start: 0.6, duration: 4.4)
        let squat: Float = techniqueID == "mini-squat" ? repetition : 0
        let heel: Float = techniqueID == "heel-raise" ? repetition : 0
        let arm: Float = techniqueID == "arm-raise" ? repetition : 0
        let leftMarch: Float = techniqueID == "march" ? pulse(t, start: 0.4, duration: 2.3) : 0
        let rightMarch: Float = techniqueID == "march" ? pulse(t, start: 3.3, duration: 2.3) : 0
        let sway: Float = techniqueID == "weight-shift" ? Float(sin(t * .pi / 4)) * 0.13 : 0

        // Side step: step out, bring the trailing foot closer, then return the same way.
        var leftStep: Float = 0, rightStep: Float = 0, stepShift: Float = 0
        var leftLift: Float = 0, rightLift: Float = 0
        if techniqueID == "side-step" {
            let phase = min(3, Int(t / 2))
            let progress = smooth(t / 2 - Double(phase))
            let lift = sin(progress * .pi) * 0.06
            switch phase {
            case 0: leftStep = progress * 0.28; stepShift = progress * 0.14; leftLift = lift
            case 1: leftStep = 0.28; rightStep = progress * 0.28; stepShift = 0.14 + progress * 0.14; rightLift = lift
            case 2: leftStep = 0.28; rightStep = (1 - progress) * 0.28; stepShift = 0.28 - progress * 0.14; rightLift = lift
            default: leftStep = (1 - progress) * 0.28; stepShift = (1 - progress) * 0.14; leftLift = lift
            }
        }

        SCNTransaction.begin()
        SCNTransaction.disableActions = true
        athlete.scale.x = mirrored ? -1 : 1
        let shift = SIMD3<Float>(sway + stepShift - leftMarch * 0.035 + rightMarch * 0.035, -squat * 0.15 + heel * 0.05, -squat * 0.10)
        let lean = SIMD3<Float>(0, 0, squat * 0.09)
        torso.simdPosition = SIMD3(0, 1.29, 0) + shift + lean
        torso.eulerAngles = SCNVector3(squat * 0.14, 0, 0)
        pelvis.simdPosition = SIMD3(0, 0.98, 0) + shift
        head.simdPosition = SIMD3(0, 1.81, 0.025) + shift + lean * 2
        head.eulerAngles = SCNVector3(0, 0, 0)
        neck.simdPosition = SIMD3(0, 1.60, 0.01) + shift + lean * 1.7
        neck.eulerAngles = SCNVector3(squat * 0.08, 0, 0)

        for (side, sign) in [("left", Float(1)), ("right", Float(-1))] {
            let shoulder = SIMD3<Float>(sign * 0.245, 1.48, 0) + shift + lean * 1.4
            let march = side == "left" ? leftMarch : rightMarch
            let otherMarch = side == "left" ? rightMarch : leftMarch
            var hand = SIMD3<Float>(sign * 0.31, 0.90, 0.035)
            // Arm raises end at shoulder height with soft elbows, never overhead.
            hand = mix(hand, SIMD3(sign * 0.79, 1.45, 0.045), arm)
            hand = mix(hand, SIMD3(sign * 0.29, 1.18, 0.42), squat)
            hand.z += otherMarch * 0.12 - march * 0.04
            hand.y += otherMarch * 0.035
            let target = hand + shift + lean
            let armPole = SIMD3<Float>(sign * (0.42 + arm * 0.1), 1.12, 0.13) + shift
            let (joint, wrist) = elbow(from: shoulder, to: target, pole: armPole, upper: 0.31, lower: 0.29)
            joints[side + "shoulder"]?.simdPosition = shoulder
            joints[side + "elbow"]?.simdPosition = joint
            bone(side + "upperArm", from: shoulder, to: joint)
            bone(side + "forearm", from: joint, to: wrist)
            hands[side]?.simdPosition = wrist + simd_normalize(wrist - joint) * 0.05
            hands[side]?.simdOrientation = simd_quatf(from: SIMD3<Float>(0, 1, 0), to: simd_normalize(wrist - joint))

            let hip = SIMD3<Float>(sign * 0.13, 0.94, 0) + shift
            let step = side == "left" ? leftStep : rightStep
            let lift = side == "left" ? leftLift : rightLift
            let ankle = SIMD3<Float>(sign * 0.21 + step, 0.12 + heel * 0.05 + march * 0.16 + lift, march * 0.17)
            let (knee, _) = elbow(from: hip, to: ankle, pole: SIMD3(sign * 0.24 + stepShift, 0.55, 0.65), upper: 0.43, lower: 0.43)
            joints[side + "knee"]?.simdPosition = knee
            bone(side + "thigh", from: hip, to: knee)
            bone(side + "shin", from: knee, to: ankle)
            shoes[side]?.simdPosition = ankle + SIMD3(0, -0.055, 0.055)
            shoes[side]?.eulerAngles = SCNVector3(heel * 0.40, sign * 0.04, 0)
        }
        SCNTransaction.commit()
    }
}
