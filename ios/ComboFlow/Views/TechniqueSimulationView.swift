import SwiftUI
import SceneKit
import simd

/// A local, deterministic 3D movement illustration. Uses the same rig in card and replay modes.
/// Geometry and timings are inspectable; qualified coaching review is still required before release.
struct TechniqueSimulationView: UIViewRepresentable {
    let techniqueID: String
    var animated: Bool = true
    var mirrored: Bool = false

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> SCNView {
        let view = SCNView()
        view.backgroundColor = UIColor(red: 0.055, green: 0.058, blue: 0.052, alpha: 1)
        view.scene = context.coordinator.rig.scene
        view.pointOfView = context.coordinator.rig.camera
        view.delegate = context.coordinator
        view.antialiasingMode = .multisampling4X
        view.preferredFramesPerSecond = 30
        view.autoenablesDefaultLighting = false
        view.allowsCameraControl = false
        view.isUserInteractionEnabled = false
        view.accessibilityLabel = "Three-dimensional \(techniqueID.replacingOccurrences(of: "-", with: " ")) movement illustration"
        context.coordinator.configure(techniqueID: techniqueID, animated: animated, mirrored: mirrored)
        view.isPlaying = animated
        return view
    }

    func updateUIView(_ uiView: SCNView, context: Context) {
        context.coordinator.configure(techniqueID: techniqueID, animated: animated, mirrored: mirrored)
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
        private var configuration = (id: "jab", animated: true, mirrored: false)
        private var origin: TimeInterval?
        private var configured = false
        private var lastElapsed: TimeInterval = 0
        private var resumeOffset: TimeInterval = 0

        func configure(techniqueID: String, animated: Bool, mirrored: Bool) {
            lock.lock()
            let first = !configured
            let techniqueChanged = configuration.id != techniqueID
            let mirrorChanged = configuration.mirrored != mirrored
            if first || techniqueChanged {
                origin = nil
                lastElapsed = 0
                resumeOffset = 0
            } else if configuration.animated != animated {
                origin = nil
                resumeOffset = lastElapsed
            }
            configuration = (techniqueID, animated, mirrored)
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
            let elapsed = resumeOffset + time - (origin ?? time)
            lastElapsed = elapsed
            lock.unlock()
            rig.pose(techniqueID: config.id, time: elapsed, mirrored: config.mirrored)
        }
    }
}

/// Two-bone inverse kinematics keeps limb lengths constant through every punch.
/// The reusable scene is also suitable for snapshot/export tooling.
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
    private var gloves: [String: SCNNode] = [:]
    private var shoes: [String: SCNNode] = [:]

    private let yellow: SCNMaterial = {
        let material = SCNMaterial()
        material.diffuse.contents = UIColor(red: 0.97, green: 0.76, blue: 0.12, alpha: 1)
        material.emission.contents = UIColor(red: 0.065, green: 0.045, blue: 0.005, alpha: 1)
        material.lightingModel = .blinn
        material.specular.contents = UIColor(white: 0.12, alpha: 1)
        material.shininess = 0.2
        material.roughness.contents = 0.78
        material.metalness.contents = 0.02
        return material
    }()
    private let black: SCNMaterial = {
        let material = SCNMaterial()
        material.diffuse.contents = UIColor(red: 0.10, green: 0.11, blue: 0.10, alpha: 1)
        material.lightingModel = .blinn
        material.specular.contents = UIColor(white: 0.10, alpha: 1)
        material.shininess = 0.2
        material.roughness.contents = 0.7
        material.metalness.contents = 0.1
        return material
    }()

    init() {
        scene.background.contents = UIColor(red: 0.055, green: 0.058, blue: 0.052, alpha: 1)
        scene.rootNode.addChildNode(athlete)
        buildStudio()
        buildAthlete()
        pose(techniqueID: "jab", time: 0, mirrored: false)
    }

    func posterTime(for techniqueID: String) -> TimeInterval {
        switch techniqueID {
        case "jab", "cross", "hook": return 1.32
        case "one-two": return 2.55
        case "one-two-hook": return 3.8
        case "slip-cross": return 0.95
        default: return 0
        }
    }

    private func buildStudio() {
        let floor = SCNFloor()
        floor.reflectivity = 0
        let ground = SCNMaterial()
        ground.diffuse.contents = UIColor(red: 0.055, green: 0.058, blue: 0.052, alpha: 1)
        ground.roughness.contents = 0.95
        floor.materials = [ground]
        scene.rootNode.addChildNode(SCNNode(geometry: floor))

        for radius: CGFloat in [0.89, 1.02] {
            let ring = SCNTorus(ringRadius: radius, pipeRadius: radius == 0.89 ? 0.006 : 0.002)
            let material = SCNMaterial()
            material.diffuse.contents = UIColor(red: 0.72, green: 0.61, blue: 0.15, alpha: 1)
            material.emission.contents = UIColor(red: 0.12, green: 0.10, blue: 0.015, alpha: 1)
            ring.materials = [material]
            let node = SCNNode(geometry: ring)
            node.position.y = 0.008
            scene.rootNode.addChildNode(node)
        }

        camera.camera = SCNCamera()
        camera.camera?.usesOrthographicProjection = true
        camera.camera?.orthographicScale = 1.30
        camera.camera?.zNear = 0.1
        camera.camera?.zFar = 30
        camera.camera?.wantsHDR = true
        camera.camera?.wantsExposureAdaptation = false
        camera.camera?.exposureOffset = 0.25
        camera.position = SCNVector3(4.2, 2.2, 4.3)
        camera.look(at: SCNVector3(0, 1.02, 0))
        scene.rootNode.addChildNode(camera)

        let key = SCNNode()
        key.light = SCNLight()
        key.light?.type = .spot
        key.light?.intensity = 1000
        key.light?.color = UIColor(red: 1, green: 0.96, blue: 0.85, alpha: 1)
        key.light?.spotInnerAngle = 35
        key.light?.spotOuterAngle = 75
        key.light?.castsShadow = true
        key.light?.shadowRadius = 7
        key.light?.shadowMapSize = CGSize(width: 1024, height: 1024)
        key.light?.shadowColor = UIColor.black.withAlphaComponent(0.65)
        key.position = SCNVector3(-2, 5, 4)
        key.look(at: SCNVector3(0, 1, 0))
        scene.rootNode.addChildNode(key)

        let rim = SCNNode()
        rim.light = SCNLight()
        rim.light?.type = .omni
        rim.light?.intensity = 400
        rim.light?.color = UIColor(red: 1, green: 0.81, blue: 0.28, alpha: 1)
        rim.position = SCNVector3(2, 3, -2)
        scene.rootNode.addChildNode(rim)

        let fill = SCNNode()
        fill.light = SCNLight()
        fill.light?.type = .ambient
        fill.light?.intensity = 800
        fill.light?.color = UIColor(red: 0.75, green: 0.78, blue: 0.83, alpha: 1)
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

        let chest = add(SCNCone(topRadius: 0.26, bottomRadius: 0.175, height: 0.40), material: yellow, parent: torso)
        chest.scale.z = 0.69
        chest.position.y = 0.08
        let abdomen = add(SCNCapsule(capRadius: 0.18, height: 0.32), material: yellow, parent: torso)
        abdomen.scale.z = 0.72
        abdomen.position.y = -0.16
        for side: Float in [-1, 1] {
            let pectoral = add(SCNSphere(radius: 0.13), material: yellow, parent: torso)
            pectoral.scale = SCNVector3(1.05, 0.63, 0.3)
            pectoral.position = SCNVector3(side * 0.12, 0.14, 0.135)
            for row in 0..<3 {
                let muscle = add(SCNSphere(radius: 0.061), material: yellow, parent: torso)
                muscle.scale = SCNVector3(1, 0.65, 0.15)
                muscle.position = SCNVector3(side * 0.054, -0.055 - Float(row) * 0.073, 0.123)
            }
        }

        let skull = add(SCNSphere(radius: 0.155), material: yellow, parent: head)
        skull.scale = SCNVector3(0.8, 1.1, 0.9)
        let neckShape = SCNCapsule(capRadius: 0.068, height: 0.16)
        neckShape.materials = [yellow]
        neck.geometry = neckShape
        let shorts = add(SCNBox(width: 0.40, height: 0.24, length: 0.30, chamferRadius: 0.07), material: black, parent: pelvis)
        shorts.position.y = -0.055
        let waistband = add(SCNBox(width: 0.38, height: 0.035, length: 0.29, chamferRadius: 0.02), material: black, parent: pelvis)
        waistband.position.y = 0.064

        for side in ["left", "right"] {
            for (part, radius) in [("upperArm", CGFloat(0.077)), ("forearm", 0.058), ("thigh", 0.108), ("shin", 0.068)] {
                let shape = SCNCapsule(capRadius: radius, height: 1)
                let node = add(shape, material: part == "thigh" ? black : yellow)
                bones[side + part] = node
            }
            for (part, radius) in [("shoulder", CGFloat(0.098)), ("elbow", 0.063), ("knee", 0.075)] {
                joints[side + part] = add(SCNSphere(radius: radius), material: yellow)
            }
            let glove = add(SCNSphere(radius: 0.11), material: black)
            glove.scale = SCNVector3(0.95, 1.2, 1.05)
            gloves[side] = glove
            let shoe = add(SCNBox(width: 0.15, height: 0.15, length: 0.29, chamferRadius: 0.055), material: black)
            shoes[side] = shoe
        }
    }

    private func rotate(_ point: SIMD3<Float>, yaw: Float) -> SIMD3<Float> {
        SIMD3(point.x * cos(yaw) + point.z * sin(yaw), point.y, -point.x * sin(yaw) + point.z * cos(yaw))
    }

    private func mix(_ start: SIMD3<Float>, _ end: SIMD3<Float>, _ amount: Float) -> SIMD3<Float> {
        start + (end - start) * amount
    }

    private func pulse(_ time: Double, start: Double, duration: Double = 1.25) -> Float {
        let phase = (time - start) / duration
        guard phase > 0, phase < 1 else { return 0 }
        if phase < 0.42 { return Float(0.5 - 0.5 * cos(.pi * phase / 0.42)) }
        if phase < 0.54 { return 1 }
        return Float(0.5 + 0.5 * cos(.pi * (phase - 0.54) / 0.46))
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
        let cycle: Double = techniqueID == "one-two-hook" ? 5.6 : (techniqueID == "one-two" || techniqueID == "slip-cross" ? 4.5 : 3.6)
        let t = time.truncatingRemainder(dividingBy: cycle)
        var jab: Float = 0, cross: Float = 0, hook: Float = 0, slip: Float = 0
        switch techniqueID {
        case "cross": cross = pulse(t, start: 0.7)
        case "hook": hook = pulse(t, start: 0.7)
        case "one-two": jab = pulse(t, start: 0.7); cross = pulse(t, start: 1.95)
        case "one-two-hook": jab = pulse(t, start: 0.7); cross = pulse(t, start: 1.95); hook = pulse(t, start: 3.2)
        case "slip-cross": slip = pulse(t, start: 0.45, duration: 1.35); cross = pulse(t, start: 1.85)
        default: jab = pulse(t, start: 0.7)
        }

        SCNTransaction.begin()
        SCNTransaction.disableActions = true
        athlete.scale.x = mirrored ? -1 : 1
        let yaw: Float = -0.20 + cross * 0.52 - hook * 0.45
        let shift = SIMD3<Float>(-slip * 0.12, -slip * 0.09, 0)
        torso.simdPosition = SIMD3(0, 1.30, 0) + shift
        torso.eulerAngles = SCNVector3(0, yaw, slip * 0.07)
        pelvis.simdPosition = SIMD3(0, 0.98, 0) + shift
        pelvis.simdEulerAngles.y = yaw * 0.7
        head.simdPosition = SIMD3(-slip * 0.08, 1.81, 0.045) + shift
        head.eulerAngles = SCNVector3(-0.06, yaw * 0.65, slip * 0.06)
        neck.simdPosition = SIMD3(0, 1.60, 0.01) + shift
        neck.simdEulerAngles.y = yaw

        for (side, sign) in [("left", Float(1)), ("right", Float(-1))] {
            let shoulder = rotate(SIMD3(sign * 0.265, 1.48, 0), yaw: yaw) + shift
            let guardHand = SIMD3<Float>(sign * 0.23, 1.61, side == "left" ? 0.18 : 0.15)
            var hand = guardHand
            var armPole = SIMD3<Float>(sign * 0.50, 1.12, 0.12)
            if side == "left" {
                hand = mix(hand, SIMD3(0.22, 1.61, 0.61), jab)
                if hook > 0 {
                    hand = SIMD3(0.23 - hook * 0.34, 1.61, 0.18 + sin(hook * .pi * 0.65) * 0.28)
                    armPole = mix(armPole, SIMD3(0.67, 1.57, 0.10), hook)
                }
            } else {
                hand = mix(hand, SIMD3(-0.19, 1.61, 0.61), cross)
            }
            let target = rotate(hand, yaw: yaw) + shift
            let pole = rotate(armPole, yaw: yaw) + shift
            let (joint, wrist) = elbow(from: shoulder, to: target, pole: pole, upper: 0.325, lower: 0.305)
            joints[side + "shoulder"]?.simdPosition = shoulder
            joints[side + "elbow"]?.simdPosition = joint
            bone(side + "upperArm", from: shoulder, to: joint)
            bone(side + "forearm", from: joint, to: wrist)
            gloves[side]?.simdPosition = wrist + simd_normalize(wrist - joint) * 0.045
            gloves[side]?.simdOrientation = simd_quatf(from: SIMD3<Float>(0, 1, 0), to: simd_normalize(wrist - joint))

            let hip = rotate(SIMD3(sign * 0.13, 0.94, 0), yaw: yaw * 0.7) + shift
            let ankle = SIMD3<Float>(sign * 0.25, 0.13 + (side == "right" ? cross * 0.035 : hook * 0.015), side == "left" ? 0.22 : -0.23)
            let (knee, _) = elbow(from: hip, to: ankle, pole: SIMD3(sign * 0.26, 0.5, 0.6), upper: 0.43, lower: 0.43)
            joints[side + "knee"]?.simdPosition = knee
            bone(side + "thigh", from: hip, to: knee)
            bone(side + "shin", from: knee, to: ankle)
            shoes[side]?.simdPosition = ankle + SIMD3(0, -0.055, 0.065)
            shoes[side]?.eulerAngles = SCNVector3(side == "right" ? -cross * 0.18 : 0, side == "right" ? -0.25 + cross * 0.5 : 0.08 - hook * 0.25, 0)
        }
        SCNTransaction.commit()
    }
}
