import SwiftUI
import SceneKit
import simd

enum StudioAngle: Hashable {
    case guided, front, side, back, otherSide, dragged(Float)

    static let presets: [StudioAngle] = [.guided, .front, .side, .back, .otherSide]

    var label: String {
        switch self {
        case .guided: return "Best view"
        case .front: return "Front"
        case .side: return "Side"
        case .back: return "Back"
        case .otherSide: return "Other side"
        case .dragged(let yaw):
            let degrees = (Int((yaw * 180 / .pi).rounded()) + 360) % 360
            return "\(nearestView.label), \(degrees)°"
        }
    }

    var yaw: Float? {
        switch self {
        case .guided: return nil
        case .front: return 0
        case .side: return .pi / 2
        case .back: return .pi
        case .otherSide: return -.pi / 2
        case .dragged(let yaw): return yaw
        }
    }

    private var nearestView: StudioAngle {
        guard case .dragged(let yaw) = self else { return self }
        let turns = Int((yaw / (.pi / 2)).rounded())
        return Self.presets[1 + (turns + 4) % 4]
    }

    func adjusted(by step: Int) -> StudioAngle {
        let index = Self.presets.firstIndex(of: nearestView) ?? 0
        return Self.presets[(index + step + Self.presets.count) % Self.presets.count]
    }

    /// Dragging half the width of the demonstration turns the camera halfway around Flo.
    static func rotating(from yaw: Float, widthFraction: Float) -> StudioAngle {
        .dragged((yaw - widthFraction * 2 * .pi).remainder(dividingBy: 2 * .pi))
    }
}

struct TechniqueSimulationView: UIViewRepresentable {
    let techniqueID: String
    var animated = true
    var speed: Double = 1
    var angle: StudioAngle = .guided
    var step: TutorialStep?
    var focusMovement: Bool?
    var sequence = 0
    var onFinish: (() -> Void)?
    var onRotate: ((StudioAngle) -> Void)?

    private var showsCloseUp: Bool {
        angle == .guided && techniqueID != "welcome" && (focusMovement ?? (step == nil))
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> SCNView {
        // Pose before attaching the renderer. Otherwise a cold launch can
        // briefly show the rig's standing reference pose instead of the wave.
        let rig = context.coordinator.rig
        let start = step.map { (animated ? $0.range.lowerBound : $0.preview) * rig.cycleDuration(for: techniqueID) }
        rig.pose(techniqueID: techniqueID, time: start ?? initialTime(in: rig), yaw: angle.yaw, preview: showsCloseUp)
        let view = SCNView()
        view.backgroundColor = .clear
        view.isOpaque = false
        view.scene = context.coordinator.rig.scene
        view.pointOfView = context.coordinator.rig.camera
        view.delegate = context.coordinator
        view.antialiasingMode = .multisampling4X
        view.preferredFramesPerSecond = techniqueID == "welcome" ? 30 : 60
        // The greeting on Home stays passive. Only the exercise player accepts drags.
        view.isUserInteractionEnabled = onRotate != nil
        if onRotate != nil {
            let pan = UIPanGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.rotate(_:)))
            pan.maximumNumberOfTouches = 1
            pan.delegate = context.coordinator
            view.addGestureRecognizer(pan)
        }
        updateUIView(view, context: context)
        return view
    }

    private func initialTime(in rig: ComboTechniqueRig) -> TimeInterval {
        techniqueID == "welcome" || !animated ? rig.posterTime(for: techniqueID) : 0
    }

    func updateUIView(_ view: SCNView, context: Context) {
        context.coordinator.configure(self, reduceMotion: context.environment.accessibilityReduceMotion)
        if view.isPlaying != animated { view.isPlaying = animated }
        if !animated { view.setNeedsDisplay() }
    }

    static func dismantleUIView(_ view: SCNView, coordinator: Coordinator) {
        view.isPlaying = false
        view.delegate = nil
        view.scene = nil
    }

    final class Coordinator: NSObject, SCNSceneRendererDelegate {
        let rig = ComboTechniqueRig()
        @MainActor private var config: TechniqueSimulationView?
        @MainActor private var dragOrigin: Float?

        // Only playback values cross threads. Never call SceneKit or SwiftUI under
        // this lock: the render callback may already hold SceneKit's scene lock.
        private let lock = NSLock()
        private var techniqueID: String?
        private var animated = false
        private var speed: Double = 1
        private var previous: TimeInterval?
        private var elapsed: TimeInterval = 0
        private var step: TutorialStep?
        private var cycle: TimeInterval = 1
        private var leadIn: TimeInterval = 0
        private var sequence = 0
        private var showingPreview = false
        private var finished = false
        private var yaw: Float = 0
        private var needsFrame = false
        private var orbit: (from: Float, to: Float, elapsed: TimeInterval)?
        private var closeUp = false
        private var zoom: Float = 0
        private var reduceMotion = false

        @MainActor @objc func rotate(_ pan: UIPanGestureRecognizer) {
            guard let view = pan.view, view.bounds.width > 0 else { return }
            drag(pan.state, widthFraction: Float(pan.translation(in: view).x / view.bounds.width))
            if config?.animated == false { view.setNeedsDisplay() }
        }

        @MainActor func drag(_ state: UIGestureRecognizer.State, widthFraction: Float) {
            guard let config, state == .began || dragOrigin != nil else { return }
            // Follow the finger directly, including when taking over a preset mid-turn.
            lock.lock()
            if state == .began { dragOrigin = yaw }
            if let dragOrigin, state != .cancelled && state != .failed {
                yaw = StudioAngle.rotating(from: dragOrigin, widthFraction: widthFraction).yaw ?? yaw
            }
            let angle = StudioAngle.dragged(yaw)
            orbit = nil
            closeUp = false
            needsFrame = true
            lock.unlock()

            // Update the accessible angle on contact and release without rebuilding
            // the SwiftUI menu on every move.
            if state == .ended || state == .cancelled || state == .failed { dragOrigin = nil }
            if state != .changed { config.onRotate?(angle) }
        }

        @MainActor func configure(_ next: TechniqueSimulationView, reduceMotion: Bool) {
            let reset = next.techniqueID != config?.techniqueID
            let restart = reset || next.step != config?.step || next.sequence != config?.sequence
            let preview = next.showsCloseUp
            let changedAngle = config?.angle != next.angle || config?.showsCloseUp != preview
            let target = next.angle.yaw ?? rig.preferredYaw(for: next.techniqueID, preview: preview)
            let duration = rig.cycleDuration(for: next.techniqueID)
            let start = restart && next.step == nil ? next.initialTime(in: rig) : 0
            if reset { dragOrigin = nil }
            config = next

            lock.lock()
            defer { lock.unlock() }
            let wasPlaying = animated
            self.reduceMotion = reduceMotion
            techniqueID = next.techniqueID
            speed = next.speed
            animated = next.animated
            if restart {
                step = next.step
                sequence = next.sequence
                cycle = duration
                leadIn = step?.isSetup == false ? 0.55 : 0
                elapsed = start
                showingPreview = !animated && step != nil
                finished = false
                needsFrame = true
            }
            if animated { showingPreview = false }
            if restart || wasPlaying != animated { previous = nil }
            guard dragOrigin == nil else { return }
            let snap = reset || !animated || !wasPlaying || reduceMotion
            closeUp = preview
            if snap && zoom != (preview ? 1 : 0) {
                zoom = preview ? 1 : 0
                needsFrame = true
            }
            guard reset || changedAngle || (snap && orbit != nil) else { return }
            if !snap && StudioAngle.presets.contains(next.angle) {
                let distance = (target - yaw).remainder(dividingBy: 2 * .pi)
                orbit = (yaw, yaw + distance, 0)
            } else {
                yaw = target
                orbit = nil
                needsFrame = true
            }
        }

        func renderer(_ renderer: SCNSceneRenderer, updateAtTime time: TimeInterval) {
            guard let frame = nextFrame(at: time) else { return }
            rig.pose(techniqueID: frame.id, time: frame.time, yaw: frame.yaw,
                     restingTime: frame.restingTime, zoom: frame.zoom)
            if let completed = frame.completion {
                // A fast tap on Next or Replay may already have started another clip.
                Task { @MainActor [weak self] in
                    guard let config = self?.config, config.sequence == completed,
                          config.techniqueID == frame.id else { return }
                    config.onFinish?()
                }
            }
        }

        private struct Frame {
            let id: String
            let time: TimeInterval
            let yaw: Float
            let zoom: Float
            var restingTime: TimeInterval?
            var completion: Int?
        }

        private func nextFrame(at time: TimeInterval) -> Frame? {
            lock.lock()
            defer { lock.unlock() }
            guard let techniqueID, animated || needsFrame else { return nil }
            needsFrame = false
            // A paused drag redraws the camera without advancing the exercise clock.
            let dt = animated ? previous.map { max(0, time - $0) } ?? 0 : 0
            if animated {
                previous = time
                // Slow motion changes Flo's pace without lengthening the opening hold.
                let wait = min(dt, leadIn)
                leadIn -= wait
                elapsed += (dt - wait) * speed
            }
            // Camera travel keeps a consistent pace even at quarter-speed.
            if var move = orbit {
                move.elapsed += dt
                let t = Float(min(1, move.elapsed / 0.48))
                yaw = move.from + (move.to - move.from) * (t * t * (3 - 2 * t))
                orbit = t < 1 ? move : nil
            }
            // Best view shows the action up close. Pull back to the whole body
            // on a drag, an angle preset or a return to the step instructions.
            let change: Float = animated && !reduceMotion ? Float(dt / 0.48) : 1
            zoom = closeUp ? min(1, zoom + change) : max(0, zoom - change)
            guard let step else { return Frame(id: techniqueID, time: elapsed, yaw: yaw, zoom: zoom) }
            let start = step.range.lowerBound * cycle
            if step.isSetup {
                return Frame(id: techniqueID, time: start, yaw: yaw, zoom: zoom, restingTime: elapsed)
            }
            if showingPreview {
                return Frame(id: techniqueID, time: step.preview * cycle, yaw: yaw, zoom: zoom)
            }
            // Show only the forward motion described by this step and hold the finish.
            let end = step.range.upperBound * cycle
            let position = min(end, start + elapsed)
            var frame = Frame(id: techniqueID, time: position, yaw: yaw, zoom: zoom)
            if position >= end && !finished {
                finished = true
                frame.completion = sequence
            }
            return frame
        }
    }
}

extension TechniqueSimulationView.Coordinator: UIGestureRecognizerDelegate {
    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        guard let pan = gestureRecognizer as? UIPanGestureRecognizer else { return false }
        let velocity = pan.velocity(in: pan.view)
        return abs(velocity.x) > abs(velocity.y)
    }

    // Reject vertical gestures promptly so the surrounding instructions still scroll.
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                           shouldBeRequiredToFailBy otherGestureRecognizer: UIGestureRecognizer) -> Bool {
        guard let scroll = otherGestureRecognizer.view as? UIScrollView else { return false }
        return otherGestureRecognizer === scroll.panGestureRecognizer
    }
}

// The macOS exporter compiles this exact rig with AppKit.
final class ComboTechniqueRig {
    typealias V = SIMD3<Float>
    static let playerAspect: Float = 1.1
    let scene = SCNScene()
    let camera = SCNNode()
    private let athlete = SCNNode()
    private let torso = SCNNode()
    private let head = SCNNode()
    private let pelvis = SCNNode()
    private let chair = SCNNode()
    private let support = SCNNode()
    private let studio = SCNNode()
    private let lights = SCNNode()
    private var parts: [String: SCNNode] = [:]

    // MARK: - Materials

    private static func paint(_ hex: Int) -> SCNMaterial {
        let material = SCNMaterial()
        material.diffuse.contents = UIColor(red: CGFloat(hex >> 16) / 255, green: CGFloat((hex >> 8) & 255) / 255,
                                            blue: CGFloat(hex & 255) / 255, alpha: 1)
        material.lightingModel = .blinn
        material.specular.contents = UIColor(white: 0.095, alpha: 1)
        material.shininess = 0.32
        return material
    }

    private let jade = paint(0x11796F), cuff = paint(0x124746), mint = paint(0x9BE8C7)
    private let skin = paint(0xE5A588), cheek = paint(0xC16558), smile = paint(0x531C25)
    private let hair = paint(0xE4E3E6), silver = paint(0xADAFC1), brow = paint(0x58464B)
    private let denim = paint(0x2E4364), ink = paint(0x242B3C)
    private let white = paint(0xFFFCF1), gold = paint(0xF6B951), wood = paint(0xB6754D)

    // A tiny, deterministic knit tile follows the cloth through deformation.
    // Mipmaps let it resolve to a uniform hue on small exercise cards.
    private static let knit: CGImage? = {
        let size = 128
        var yarn = [UInt8]()
        yarn.reserveCapacity(size * size * 4)
        var seed: UInt32 = 234
        for row in 0..<size {
            for column in 0..<size {
                seed = seed &* 1664525 &+ 1013904223
                let stitch = (column + row / 2) % 4 == 0 ? 13 : 0
                let value = UInt8(230 - stitch + Int(seed >> 24) % 26)
                yarn.append(contentsOf: [value, value, value, 255])
            }
        }
        guard let provider = CGDataProvider(data: Data(yarn) as CFData) else { return nil }
        return CGImage(width: size, height: size, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: size * 4,
                       space: CGColorSpaceCreateDeviceRGB(),
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                       provider: provider, decode: nil,
                       shouldInterpolate: true, intent: .defaultIntent)
    }()

    private let sleeve = paint(0x128C83)
    private let jacketCloth = paint(0x149682)
    private let joggers = paint(0x344762)

    init() {
        scene.background.contents = UIColor.clear
        [athlete, chair, support, studio, lights, camera].forEach { scene.rootNode.addChildNode($0) }
        for cloth in [jacketCloth, sleeve, joggers] {
            cloth.multiply.contents = Self.knit
            cloth.multiply.wrapS = .repeat
            cloth.multiply.wrapT = .repeat
            cloth.multiply.mipFilter = .linear
            cloth.shininess = 0.095
            cloth.specular.contents = UIColor(white: 0.17, alpha: 1)
            cloth.shaderModifiers = [.surface: """
                #pragma body
                float edge = 1.0 - saturate(dot(_surface.normal, _surface.view));
                _surface.diffuse.rgb += float3(0.048, 0.073, 0.09) * edge * edge;
                """]
        }
        gold.shininess = 0.6
        gold.specular.contents = UIColor(white: 0.64, alpha: 1)
        // A warm, soft fill on skin keeps small features readable under the key light.
        skin.specular.contents = UIColor(white: 0.15, alpha: 1)
        skin.shininess = 0.14
        skin.shaderModifiers = [.surface: """
            #pragma body
            float edge = 1.0 - saturate(dot(_surface.normal, _surface.view));
            _surface.emission.rgb += _surface.diffuse.rgb * float3(0.054, 0.022, 0.02);
            _surface.emission.rgb += float3(0.225, 0.134, 0.095) * edge * edge;
            """,
            .lightingModel: """
            #pragma body
            float facing = dot(_surface.normal, _light.direction);
            float3 wrap = float3(0.149, 0.085, 0.060);
            float3 diffuse = 0.484 * (facing + sqrt(facing * facing + wrap));
            _lightingContribution.diffuse += diffuse * _light.intensity.rgb;
            float3 halfVector = normalize(_surface.view + _light.direction);
            float gloss = pow(saturate(dot(halfVector, _surface.normal)), 19.0);
            _lightingContribution.specular += 0.85 * gloss * _light.intensity.rgb;
            """]
        buildStudio()
        buildFlo()
        pose(techniqueID: "march", time: 0)
    }

    // MARK: - Geometry and skinning

    @discardableResult
    private func add(_ shape: SCNGeometry, _ material: SCNMaterial, _ parent: SCNNode,
                     _ center: V = .zero) -> SCNNode {
        shape.materials = [material]
        let node = SCNNode(geometry: shape)
        node.simdPosition = center
        parent.addChildNode(node)
        return node
    }

    @discardableResult
    private func oval(_ parent: SCNNode, _ mat: SCNMaterial, _ center: V, _ radii: V) -> SCNNode {
        let sphere = SCNSphere(radius: 1)
        // Detail assemblies use millimetres, the body and studio use metres.
        let radius = max(radii.x, radii.y, radii.z)
        let mm = radius < 1 ? radius * 1_000 : radius
        sphere.segmentCount = mm <= 8 ? 12 : (mm <= 16 ? 20 : 32)
        let result = add(sphere, mat, parent, center)
        result.simdScale = radii
        return result
    }

    @discardableResult
    private func box(_ parent: SCNNode, _ mat: SCNMaterial, _ center: V, _ size: V, _ rounding: CGFloat) -> SCNNode {
        add(SCNBox(width: CGFloat(size.x), height: CGFloat(size.y), length: CGFloat(size.z),
                   chamferRadius: rounding), mat, parent, center)
    }

    // Rings run from low to high along local Y. The same surface builder supports
    // soft cloth, ridged trim, and asymmetric lasts for the trainers.
    private struct Ring {
        let y, width, depth, z, shade: Float
        init(_ y: Float, _ width: Float, _ depth: Float, _ z: Float = 0, shade: Float = 1) {
            self.y = y
            self.width = width
            self.depth = depth
            self.z = z
            self.shade = shade
        }
    }

    private func vectors<T: SIMDScalar>(_ values: [SIMD4<T>], _ semantic: SCNGeometrySource.Semantic) -> SCNGeometrySource {
        SCNGeometrySource(data: values.withUnsafeBytes { Data($0) }, semantic: semantic,
                          vectorCount: values.count, usesFloatComponents: T.self == Float.self,
                          componentsPerVector: 4, bytesPerComponent: MemoryLayout<T>.size,
                          dataOffset: 0, dataStride: MemoryLayout<SIMD4<T>>.stride)
    }

    private let garmentColumns = 48

    @discardableResult
    private func loft(_ parent: SCNNode, _ material: SCNMaterial, _ rings: [Ring],
                      pleat: Float = 0, shoe: Float = 0, side: Float = 0, columns: Int = 32) -> SCNNode {
        let leg = material === joggers && side != 0
        let sleeveFold = material === sleeve && side != 0
        var uv = [CGPoint]()
        var points: [V] = [], colors: [SIMD4<Float>] = []
        var normals: [SCNVector3] = [], indices: [UInt16] = []
        for ring in rings {
            // The sleeve continues inward over the shoulder to meet the raglan seam.
            let inset = sleeveFold ? side * 0.08 * pow(max(0, (ring.y - 0.242) / 0.132), 3.6) : 0
            for i in 0..<columns {
                let a = Float(i) * 2 * .pi / Float(columns)
                let fold = pleat * sin(7 * a + 12 * ring.y)
                // Let the fabric gather in oblique folds near each ribbed cuff.
                let drape = leg ? ring.y + 0.274 : ring.y + 0.095
                let weight: Float = leg || sleeveFold ? exp(-pow(drape / 0.044, 2)) : 0
                let crease = weight * sin(143 * drape + 1.6 * cos(a) + 1.1 * sin(3 * a))
                let toe = sin(a)
                let taper: Float = shoe == 0 ? 1 : 1 + 0.21 * toe + 0.28 * toe * toe
                let x = ring.width * (cos(a) * taper - shoe * 0.075 * max(0, toe))
                let radius = 1 + fold + 0.033 * crease
                points.append(V(x * radius - inset, ring.y, ring.z + ring.depth * toe * radius))
                let span: Float = material === jacketCloth ? 3 : 1.25
                let u = abs(Float(i - columns / 2)) * span / Float(columns / 2)
                uv.append(CGPoint(x: CGFloat(u), y: CGFloat(ring.y * 5)))
                let underarm = material === jacketCloth ? 0.38 * pow(abs(cos(a)), 6) * smooth(ring.y / 0.39) : 0
                var tint = V(repeating: (1 - underarm) * ring.shade * (1 + fold + 0.13 * crease))
                if leg || sleeveFold {
                    // Tonal inset and piping run down the outside of each skinned panel.
                    let outside = side * cos(a)
                    let seam = max(0, 1 - abs(outside - 0.924) * 23)
                    let inner = smooth(-outside) * smooth(ring.y / (leg ? 0.4 : 0.27))
                    tint *= 1 - (leg ? 0.48 : 0.39) * inner
                    let panel = 1 - smooth((ring.y - (leg ? 0.22 : 0.23)) / 0.122)
                    if outside > 0.94 { tint *= 1 - panel * (leg ? V(0.26, 0.18, 0.14) : V(0.22, 0.17, 0.14)) }
                    tint += (leg ? V(0.24, 0.37, 0.33) : V(0.35, 0.32, 0.31)) * (seam * panel)
                }
                colors.append(SIMD4(tint, 1))
            }
        }
        for row in rings.indices {
            for i in 0..<columns {
                let j = row * columns + i, k = row * columns + (i + 1) % columns
                let around = points[k] - points[row * columns + (i + columns - 1) % columns]
                let up = points[min(row + 1, rings.count - 1) * columns + i]
                       - points[max(0, row - 1) * columns + i]
                normals.append(SCNVector3(simd_normalize(simd_cross(up, around))))
                if row > 0 {
                    indices += [j - columns, j, k, j - columns, k, k - columns].map { UInt16($0) }
                }
            }
        }
        let shape = SCNGeometry(sources: [.init(textureCoordinates: uv), .init(vertices: points.map { SCNVector3($0) }),
                                          .init(normals: normals), vectors(colors, .color)],
                                elements: [.init(indices: indices, primitiveType: .triangles)])
        return add(shape, material, parent)
    }

    // The sleeve or trouser leg is one continuous skin. The joint itself
    // bisects the two bone rotations to keep volume on deep bends.
    private func garment(_ material: SCNMaterial, _ rings: [Ring], bones: [SCNNode],
                         lengths: SIMD2<Float>, blend: Float, side: Float) {
        let node = loft(athlete, material, rings, pleat: 0.009, side: side, columns: garmentColumns)
        var bind = [-lengths.x / 2, 0, lengths.y / 2].map { y -> NSValue in
            var transform = matrix_identity_float4x4
            transform.columns.3.y = y
            return NSValue(scnMatrix4: SCNMatrix4(transform))
        }
        // Sew the top of each garment to the existing body transform. This keeps
        // the raised thigh under the jacket and the shoulder inside the armhole.
        let arm = material === sleeve
        var socket = matrix_identity_float4x4
        socket.columns.3 = SIMD4(side * (arm ? 0.21 : 0.1), (arm ? 0.459 : 0) - lengths.x, 0, 1)
        bind.append(NSValue(scnMatrix4: SCNMatrix4(socket)))
        var joints = bones + [arm ? torso : pelvis]
        if arm {
            // These two offsets cancel in the bind pose. As the upper arm
            // rotates they lift the cloth between the deltoid and clavicle.
            for (base, offset, bindIndex) in [(bones[0], side, 0), (torso, -side, 3)] {
                let anchor = SCNNode()
                anchor.simdPosition.x = offset * 0.100
                base.addChildNode(anchor)
                joints.append(anchor)
                bind.append(bind[bindIndex])
            }
        }
        var ids: [SIMD4<UInt16>] = []
        var weights: [SIMD4<Float>] = []
        ids.reserveCapacity(rings.count * garmentColumns)
        weights.reserveCapacity(rings.count * garmentColumns)
        for ring in rings {
            let x = min(1, abs(ring.y) / blend)
            let influence = sin(x * .pi / 2)
            let upper: Float = ring.y > 0 ? influence : 0
            // Anchor the inner edge of the sleeve to the chest. Keep its outer
            // edge mobile so a shrug still lifts the top of the shoulder.
            let anchor = arm ? smooth((ring.y - 0.258) / 0.116) : smooth((ring.y - 0.248) / 0.224)
            if arm && anchor > 0 {
                let roll = smooth((ring.y - 0.267) / 0.110)
                for column in 0..<garmentColumns {
                    let outside = side * cos(Float(column) * 2 * .pi / Float(garmentColumns))
                    let join = anchor * (1 - 0.375 * (1 + outside) * min(1, ring.width / 0.074))
                    let lift = min(0.38, join, 1 - join) * roll
                    ids.append(SIMD4(0, 3, 4, 5))
                    weights.append(SIMD4(1 - join - lift, join - lift, lift, lift))
                }
            } else {
                let weight = SIMD4(upper - anchor, 1 - influence, influence - upper, anchor)
                ids.append(contentsOf: repeatElement(SIMD4(0, 1, 2, 3), count: garmentColumns))
                weights.append(contentsOf: repeatElement(weight, count: garmentColumns))
            }
        }
        node.skinner = SCNSkinner(baseGeometry: node.geometry, bones: joints,
                                  boneInverseBindTransforms: bind,
                                  boneWeights: vectors(weights, .boneWeights), boneIndices: vectors(ids, .boneIndices))
        node.skinner?.skeleton = athlete
    }

    // MARK: - Studio

    private func buildStudio() {
        camera.camera = SCNCamera()
        camera.camera?.usesOrthographicProjection = true
        camera.camera?.zNear = 0.05
        camera.camera?.zFar = 16

        func light(_ type: SCNLight.LightType, _ pos: V, _ power: CGFloat, _ color: UIColor) -> SCNLight {
            let node = SCNNode()
            let light = SCNLight()
            light.type = type
            light.intensity = power
            light.color = color
            node.light = light
            node.simdPosition = pos
            node.look(at: SCNVector3(0, 0.9, 0))
            lights.addChildNode(node)
            return light
        }
        let key = light(.spot, V(-3.7, 4.75, 3.6), 1410, UIColor(red: 1, green: 0.945, blue: 0.875, alpha: 1))
        key.spotInnerAngle = 34
        key.spotOuterAngle = 65
        key.castsShadow = true
        key.shadowRadius = 13
        key.shadowSampleCount = 16
        key.shadowMapSize = CGSize(width: 1024, height: 1024)
        key.shadowColor = UIColor(red: 0.11, green: 0.19, blue: 0.22, alpha: 0.39)
        _ = light(.directional, V(2.75, 3.1, -4.0), 1860, UIColor(red: 0.80, green: 0.965, blue: 1, alpha: 1))
        _ = light(.directional, V(2.6, 1.6, 4), 235, UIColor(red: 1, green: 0.94, blue: 0.9, alpha: 1))
        _ = light(.ambient, V(0, 3, 1), 218, UIColor(red: 0.88, green: 0.94, blue: 1, alpha: 1))
        buildSweep()

        // Fixed furniture is independent of both Flo's skeleton and the camera.
        let oak = Self.paint(0xDCA678)
        let trim = Self.paint(0xC58453)
        let cushion = Self.paint(0x276260)
        for x: Float in [-0.217, 0.217] {
            for z: Float in [-0.55, -0.17] {
                let leg = loft(chair, wood, [.init(0.006, 0.018, 0.018), .init(0.025, 0.018, 0.018),
                                              .init(0.36, 0.028, 0.028), .init(0.406, 0.029, 0.029)])
                leg.simdPosition = V(x, 0, z)
                leg.simdEulerAngles.z = x * 0.23
                oval(chair, cuff, V(x, 0.008, z), V(0.019, 0.01, 0.019))
                shadow(on: chair, at: V(x, 0.001, z), size: V(0.093, 1, 0.093))
            }
            box(chair, wood, V(x, 0.635, -0.575), V(0.044, 0.48, 0.05), 0.019).simdEulerAngles.x = -0.105
        }
        box(chair, wood, V(0, 0.391, -0.36), V(0.53, 0.053, 0.45), 0.024)
        box(chair, oak, V(0, 0.41, -0.36), V(0.537, 0.022, 0.462), 0.011)
        box(chair, cushion, V(0, 0.439, -0.36), V(0.535, 0.052, 0.46), 0.026)
        box(chair, oak, V(0, 0.84, -0.596), V(0.535, 0.19, 0.07), 0.035).simdEulerAngles.x = -0.105
        box(chair, trim, V(0, 0.758, -0.589), V(0.50, 0.025, 0.064), 0.012).simdEulerAngles.x = -0.105
        shadow(on: chair, at: V(0, 0.001, -0.36), size: V(0.72, 1, 0.65), opacity: 0.13)

        for z: Float in [0.295, 0.584] {
            add(SCNCylinder(radius: 0.024, height: 0.978), cuff, support, V(-0.47, 0.49, z))
            for y: Float in [0.064, 0.937] {
                add(SCNCylinder(radius: 0.026, height: 0.017), oak, support, V(-0.47, y, z))
            }
            box(support, cuff, V(-0.47, 0.014, z), V(0.192, 0.028, 0.107), 0.014)
            shadow(on: support, at: V(-0.47, 0.001, z), size: V(0.225, 1, 0.135))
        }
        box(support, wood, V(-0.47, 1.00, 0.38), V(0.073, 0.066, 0.60), 0.033)
    }

    // A continuous studio sweep catches the key light. Gently tinted edges
    // and a warm pool of light are baked into the vertices, with no texture I/O.
    private func buildSweep() {
        var positions: [SCNVector3] = [], normals: [SCNVector3] = []
        var colors: [SIMD4<Float>] = [], indices: [UInt16] = []
        for row in 0...36 {
            let t = Float(row) / 36
            let a = min(1, max(0, (t - 0.44) / 0.22)) * .pi / 2
            let y = 0.8 * (1 - cos(a)) + max(0, t - 0.66) * 9
            let z = -1.15 - 0.8 * sin(a) + max(0, 0.44 - t) * 9
            for i in 0...32 {
                let x = Float(i - 16) / 5
                let pool = exp(-0.76 * (x + 0.32) * (x + 0.32) - 0.8 * (y - 1) * (y - 1))
                let daylight = x + 0.54 * y + 0.18 * z
                let window = exp(-9 * daylight * daylight) + 0.64 * exp(-11 * pow(daylight + 0.73, 2))
                let back = sin(a)
                let base = SIMD4<Float>(0.365, 0.446, 0.447, 1)
                let warm = SIMD4<Float>(0.289, 0.222, 0.155, 0)
                let wall = SIMD4<Float>(0.023, 0.134, 0.16, 0)
                let diffuse = base + warm * (0.84 * pool + 0.46 * window) + wall * back
                colors.append(diffuse)
                positions.append(SCNVector3(V(x, y - 0.001, z)))
                normals.append(SCNVector3(V(0, cos(a), sin(a))))
                if i > 0 && row > 0 {
                    let j = UInt16(positions.count - 1)
                    indices += [j - 34, j - 33, j, j - 34, j, j - 1]
                }
            }
        }
        let shape = SCNGeometry(sources: [.init(vertices: positions), .init(normals: normals), vectors(colors, .color)],
                                elements: [.init(indices: indices, primitiveType: .triangles)])
        let finish = Self.paint(0xF9FEFD)
        finish.specular.contents = UIColor.black
        add(shape, finish, studio).castsShadow = false
    }

    @discardableResult
    private func shadow(on parent: SCNNode, at center: V, size: V, opacity: CGFloat = 0.5) -> SCNNode {
        var points = [SCNVector3](), colors = [SIMD4<Float>](), faces = [UInt16]()
        for step in 0...8 {
            let r = Float(step) / 8
            for col in 0..<24 {
                let a = 2 * Float.pi * Float(col) / 24
                points.append(SCNVector3(V(r * cos(a), 0, r * sin(a))))
                colors.append(SIMD4(1, 1, 1, exp(-5.5 * r * r) * (1 - r * r)))
                if step > 0 {
                    let j = UInt16(step * 24 + col), k = UInt16(step * 24 + (col + 1) % 24)
                    faces += [j - 24, k, j, j - 24, k - 24, k]
                }
            }
        }
        let shape = SCNGeometry(sources: [.init(vertices: points), vectors(colors, .color)],
                                elements: [.init(indices: faces, primitiveType: .triangles)])
        let material = Self.paint(0x1F3C41)
        material.lightingModel = .constant
        material.transparency = opacity
        material.writesToDepthBuffer = false
        let node = add(shape, material, parent, center)
        node.castsShadow = false
        node.simdScale = size
        return node
    }

    private func contact(_ side: String, ankle: V, pitch: Float) {
        let node = parts[side + "Contact"]!
        let lift = max(0, ankle.y - 0.1)
        let toe = max(0, sin(pitch))
        node.simdPosition = V(ankle.x, 0.001, ankle.z + 0.049 + 0.22 * toe)
        node.opacity = CGFloat(min(1, exp(-lift * 12 + min(0.62, toe * 2))))
        node.simdScale = V(0.164 + lift * 0.42, 1, 0.336 - toe * 0.23)
    }

    // MARK: - Character

    private func buildFlo() {
        [torso, pelvis, head].forEach { athlete.addChildNode($0) }
        loft(pelvis, joggers, [
            Ring(-0.069, 0.004, 0.004, shade: 0.40), Ring(-0.058, 0.121, 0.08, shade: 0.48),
            Ring(-0.042, 0.164, 0.101, shade: 0.68), Ring(-0.009, 0.19, 0.125, shade: 0.84),
            Ring(0.017, 0.195, 0.139), Ring(0.062, 0.185, 0.136, shade: 0.75)
        ])
        loft(torso, skin, [
            Ring(0.480, 0.084, 0.08), Ring(0.522, 0.067, 0.068, shade: 0.58),
            Ring(0.555, 0.059, 0.061, shade: 0.77), Ring(0.581, 0.057, 0.060, shade: 0.72),
            Ring(0.610, 0.059, 0.062, 0.003, shade: 0.55), Ring(0.637, 0.065, 0.062, 0.008, shade: 0.59),
            Ring(0.671, 0.061, 0.056, 0.012, shade: 0.67), Ring(0.693, 0.045, 0.039, 0.016)
        ])
        buildJacket()
        buildFace()
        for (side, s) in [("left", Float(1)), ("right", Float(-1))] {
            func part(_ label: String) -> SCNNode {
                let node = SCNNode()
                node.name = side + label
                parts[side + label] = node
                athlete.addChildNode(node)
                return node
            }
            let shin = part("Shin")
            garment(joggers, [
                Ring(-0.374, 0.043, 0.045), Ring(-0.364, 0.048, 0.05),
                Ring(-0.313, 0.052, 0.055), Ring(-0.30, 0.055, 0.057, shade: 0.84),
                Ring(-0.292, 0.055, 0.058), Ring(-0.281, 0.056, 0.060),
                Ring(-0.270, 0.056, 0.061), Ring(-0.256, 0.057, 0.062, -0.002),
                Ring(-0.235, 0.058, 0.064, -0.005), Ring(-0.215, 0.060, 0.067, -0.007),
                Ring(-0.172, 0.066, 0.074, -0.010), Ring(-0.133, 0.069, 0.078, -0.011),
                Ring(-0.102, 0.069, 0.078, -0.010), Ring(-0.077, 0.068, 0.075, -0.008),
                Ring(-0.055, 0.067, 0.072, -0.004), Ring(-0.034, 0.066, 0.070),
                Ring(-0.017, 0.066, 0.071, 0.003), Ring(0, 0.067, 0.072, 0.004),
                Ring(0.017, 0.068, 0.073, 0.004), Ring(0.034, 0.069, 0.074, 0.003),
                Ring(0.055, 0.070, 0.075, 0.002), Ring(0.077, 0.071, 0.076),
                Ring(0.10, 0.073, 0.078), Ring(0.13, 0.077, 0.082),
                Ring(0.16, 0.081, 0.088), Ring(0.22, 0.088, 0.099),
                Ring(0.264, 0.094, 0.106), Ring(0.29, 0.097, 0.109), Ring(0.32, 0.100, 0.113),
                Ring(0.353, 0.101, 0.115, shade: 0.93), Ring(0.382, 0.100, 0.112, shade: 0.85),
                Ring(0.415, 0.094, 0.101, shade: 0.68),
                Ring(0.456, 0.086, 0.088, shade: 0.6), Ring(0.486, 0.051, 0.057), Ring(0.496, 0.002, 0.002)
            ], bones: [part("Thigh"), part("Knee"), shin], lengths: SIMD2(0.42, 0.41), blend: 0.145, side: s)
            loft(shin, denim, [Ring(-0.166, 0.046, 0.048), Ring(-0.161, 0.049, 0.052),
                                Ring(-0.119, 0.054, 0.056), Ring(-0.114, 0.052, 0.055)])
            oval(shin, mint, V(0, -0.197, 0), V(0.044, 0.094, 0.046))
            buildTrainer(part("Shoe"), s)
            parts[side + "Contact"] = shadow(on: athlete, at: .zero, size: .zero, opacity: 0.68)

            _ = part("Shoulder")
            let forearm = part("Lower")
            garment(sleeve, [
                Ring(-0.169, 0.047, 0.048), Ring(-0.152, 0.051, 0.052, shade: 0.80),
                Ring(-0.140, 0.053, 0.055), Ring(-0.126, 0.055, 0.057), Ring(-0.112, 0.056, 0.058),
                Ring(-0.099, 0.057, 0.059), Ring(-0.086, 0.058, 0.060), Ring(-0.073, 0.058, 0.060),
                Ring(-0.060, 0.057, 0.059), Ring(-0.044, 0.056, 0.058), Ring(-0.028, 0.055, 0.057),
                Ring(-0.014, 0.054, 0.057, -0.001), Ring(0, 0.054, 0.058, -0.002),
                Ring(0.014, 0.055, 0.058, -0.001), Ring(0.028, 0.056, 0.059),
                Ring(0.044, 0.057, 0.060), Ring(0.065, 0.058, 0.061),
                Ring(0.086, 0.060, 0.063), Ring(0.107, 0.062, 0.066),
                Ring(0.13, 0.064, 0.069), Ring(0.172, 0.067, 0.073), Ring(0.213, 0.070, 0.076),
                Ring(0.242, 0.073, 0.080), Ring(0.266, 0.075, 0.083), Ring(0.285, 0.076, 0.084),
                Ring(0.300, 0.076, 0.084), Ring(0.316, 0.076, 0.083), Ring(0.332, 0.073, 0.079),
                Ring(0.346, 0.071, 0.071), Ring(0.358, 0.067, 0.060), Ring(0.362, 0.063, 0.054),
                Ring(0.367, 0.053, 0.046), Ring(0.372, 0.025, 0.025), Ring(0.374, 0.001, 0.001)
            ], bones: [part("Upper"), part("Elbow"), forearm], lengths: SIMD2(0.304, 0.269), blend: 0.122, side: s)
            buildCuff(forearm, s)
            buildHand(part("Hand"), s)
        }
    }

    private func buildJacket() {
        let jacket = SCNNode()
        // Small gathers just above the waistband, softening toward the waist.
        let body = [
            Ring(0.020, 0.194, 0.142, shade: 0.64), Ring(0.031, 0.202, 0.151, shade: 0.86),
            Ring(0.045, 0.204, 0.153), Ring(0.061, 0.202, 0.151),
            Ring(0.072, 0.198, 0.150, shade: 0.92), Ring(0.084, 0.197, 0.149),
            Ring(0.115, 0.191, 0.146), Ring(0.155, 0.182, 0.140),
            Ring(0.202, 0.176, 0.135), Ring(0.246, 0.179, 0.138, 0.003),
            Ring(0.285, 0.189, 0.145, 0.006), Ring(0.322, 0.199, 0.153, 0.009),
            Ring(0.360, 0.207, 0.158, 0.008), Ring(0.385, 0.209, 0.156, 0.007),
            Ring(0.42, 0.210, 0.146, 0.004), Ring(0.443, 0.218, 0.138),
            Ring(0.458, 0.222, 0.132), Ring(0.474, 0.220, 0.123), Ring(0.49, 0.209, 0.114),
            Ring(0.502, 0.193, 0.106), Ring(0.516, 0.162, 0.095, shade: 0.94),
            Ring(0.530, 0.120, 0.085, shade: 0.85), Ring(0.537, 0.077, 0.072, shade: 0.68)
        ]
        loft(jacket, jacketCloth, body, pleat: 0.005, columns: garmentColumns)

        // Each side insert follows the same pattern as the body, including
        // the gathers. The seam curves toward the collar above the armhole.
        func surface(_ ring: Ring, _ angle: Float, _ lift: Float) -> V {
            let fold = 1 + 0.005 * sin(7 * (Float.pi / 2 - angle) + 12 * ring.y)
            let x = (ring.width * fold + lift) * sin(angle)
            let z = (ring.depth * fold + lift) * cos(angle)
            return V(x, ring.y, ring.z + z)
        }
        func section(at y: Float) -> Ring {
            guard let upper = body.firstIndex(where: { $0.y >= y }), upper > 0 else { return body[0] }
            let a = body[upper - 1], b = body[upper]
            let t = (y - a.y) / (b.y - a.y)
            return Ring(y, a.width + (b.width - a.width) * t, a.depth + (b.depth - a.depth) * t,
                        a.z + (b.z - a.z) * t, shade: a.shade + (b.shade - a.shade) * t)
        }
        let piping = Self.paint(0x68CEB9)
        // Keep the side seam samples aligned with the loft at abrupt folds.
        let pattern = body.dropLast().enumerated().flatMap { i, a -> [Ring] in
            let length = body[i + 1].y - a.y
            let count = Int(ceil(length / 0.014))
            return (0..<count).map { section(at: a.y + length * Float($0) / Float(count)) }
        }
        for s: Float in [-1, 1] {
            let rows = pattern.count - 1
            func panel(_ mat: SCNMaterial, _ columns: Int, _ point: (Ring, Float, Float) -> V) {
                portraitPatch(jacket, mat, columns, rows, closed: false, tint: { p, _, t in
                    let shade = pattern[Int((t * Float(rows)).rounded())].shade
                    let armhole = exp(-pow((p.y - 0.39) / 0.09, 2)) * pow(abs(p.x / 0.24), 4)
                    return V(repeating: shade * (1 - 0.42 * armhole))
                }) { u, v in
                    let r = pattern[Int((v * Float(rows)).rounded())]
                    let waist = smooth((r.y - 0.17) / 0.20)
                    let raglan = smooth((r.y - 0.345) / 0.23)
                    let edge = 0.79 + 0.19 * waist - 0.58 * raglan
                    return point(r, edge, s > 0 ? u : 1 - u)
                }
            }
            panel(jade, 16) { r, edge, u in
                surface(r, s * (edge + (Float.pi - 2 * edge) * u), 0.0017)
            }
            for back in [false, true] {
                panel(piping, 5) { r, edge, u in
                    let angle = back ? Float.pi - edge : edge
                    let width = 0.0035 + 0.0045 * smooth((r.y - 0.345) / 0.09)
                    let a = angle + (u - 0.5) * width / r.width
                    return surface(r, s * a, 0.001 + 0.0025 * sin(Float.pi * u))
                }
            }
            // Tucked pocket opening with a narrow rolled edge.
            portraitPatch(jacket, cuff, 8, 16, closed: false, tint: { _, u, v in
                let highlight = max(0, sin(Float.pi * (s * (u - 0.5) * 2)))
                return V(repeating: 0.72 + 1.6 * highlight + 0.1 * v)
            }) { u, v in
                let r = section(at: 0.087 + 0.145 * v)
                let angle = s * (0.675 - 0.22 * v - 0.018 * sin(Float.pi * v))
                let lip = 0.002 * (1 + sin(Float.pi * 2 * (s * (u - 0.5))))
                return surface(r, angle + (u - 0.5) * 0.086, lip)
            }
        }
        loft(jacket, cuff, [
            Ring(-0.017, 0.145, 0.12, shade: 0.53), Ring(-0.015, 0.194, 0.148),
            Ring(-0.009, 0.203, 0.154), Ring(0.018, 0.202, 0.153),
            Ring(0.025, 0.200, 0.152), Ring(0.028, 0.193, 0.146)
        ])
        loft(jacket, piping, [Ring(0.010, 0.204, 0.155), Ring(0.014, 0.204, 0.155)])
        loft(jacket, cuff, [
            Ring(0.505, 0.095, 0.087), Ring(0.521, 0.108, 0.098, shade: 0.82),
            Ring(0.536, 0.104, 0.096), Ring(0.549, 0.101, 0.093),
            Ring(0.555, 0.097, 0.090), Ring(0.557, 0.091, 0.084),
            Ring(0.550, 0.073, 0.068, shade: 0.52), Ring(0.535, 0.057, 0.059, shade: 0.43)
        ])
        loft(jacket, mint, [Ring(0.540, 0.104, 0.0965), Ring(0.545, 0.103, 0.0955)])

        // Recessed placket, narrow zip chain, and rounded brass pull tab.
        let zip = body.filter { $0.y >= 0.36 && $0.y <= 0.525 }
            + [Ring(0.521, 0.108, 0.098), Ring(0.536, 0.104, 0.096), Ring(0.551, 0.100, 0.092)]
        portraitPatch(jacket, cuff, 6, zip.count - 1, closed: false) { u, v in
            let r = zip[Int((v * Float(zip.count - 1)).rounded())]
            return surface(r, 0.021 * (u - 0.5) / r.width, 0.001 + 0.002 * sin(Float.pi * u))
        }
        portraitPatch(jacket, piping, 4, 52, closed: false, tint: { _, _, v in
            V(repeating: 0.62 + 0.48 * cos(v * 52 * Float.pi))
        }) { u, v in
            let r = section(at: 0.364 + 0.155 * v)
            return surface(r, 0.006 * (u - 0.5) / r.width, 0.004 + 0.001 * sin(Float.pi * u))
        }
        box(jacket, cuff, V(0, 0.361, 0.167), V(0.022, 0.010, 0.01), 0.004)
        box(jacket, gold, V(0, 0.536, 0.101), V(0.022, 0.018, 0.012), 0.005)
        let pull = box(jacket, gold, V(0, 0.510, 0.115), V(0.016, 0.043, 0.008), 0.004)
        pull.simdEulerAngles.x = -0.46
        oval(jacket, cuff, V(0, 0.50, 0.124), V(0.004, 0.005, 0.003))

        // Embroidered leaves. Each side of a leaf slopes away from a raised vein.
        for s: Float in [-1, 1] {
            portraitPatch(jacket, s > 0 ? mint : gold, 10, 16, closed: false, tint: { _, u, t in
                V(repeating: 0.78 + 0.26 * t + 0.14 * (1 - u))
            }) { u, t in
                let span = sin(Float.pi * t)
                let lateral = (2 * u - 1) * pow(max(0, span), 0.76)
                let x = 0.1 + s * (0.002 + 0.034 * t) + 0.014 * lateral
                let y = 0.375 + (s > 0 ? 0.048 : 0.039) * t - s * 0.010 * lateral
                let r = section(at: y)
                let bulge = 0.003 + 0.005 * span * (1 - abs(lateral))
                return surface(r, asin(x / r.width), bulge)
            }
        }
        torso.addChildNode(jacket.flattenedClone())
    }

    private func buildCuff(_ node: SCNNode, _ s: Float) {
        loft(node, skin, [
            Ring(-0.158, 0.015, 0.014), Ring(-0.149, 0.026, 0.025), Ring(-0.139, 0.029, 0.029),
            Ring(-0.127, 0.030, 0.030), Ring(-0.107, 0.030, 0.031), Ring(-0.083, 0.032, 0.033),
            Ring(-0.061, 0.036, 0.037, shade: 0.93), Ring(-0.049, 0.039, 0.040, shade: 0.75),
            Ring(-0.023, 0.042, 0.044, shade: 0.57)
        ])
        loft(node, cuff, [
            Ring(-0.053, 0.035, 0.036, shade: 0.6), Ring(-0.052, 0.044, 0.045),
            Ring(-0.047, 0.048, 0.049), Ring(-0.026, 0.051, 0.052),
            Ring(-0.015, 0.053, 0.054), Ring(-0.007, 0.049, 0.050, shade: 0.7)
        ])
        loft(node, mint, [Ring(-0.041, 0.050, 0.051), Ring(-0.036, 0.051, 0.052)])
        if s > 0 {
            // Leather strap with rolled edges and a recessed analog dial.
            let strap = Self.paint(0xDE8C36)
            loft(node, strap, [
                Ring(-0.119, 0.029, 0.030), Ring(-0.117, 0.034, 0.035),
                Ring(-0.114, 0.035, 0.036), Ring(-0.111, 0.034, 0.035),
                Ring(-0.096, 0.035, 0.036), Ring(-0.093, 0.036, 0.037),
                Ring(-0.090, 0.035, 0.036), Ring(-0.089, 0.030, 0.031)
            ])
            let watch = SCNNode()
            watch.simdPosition = V(0.029, -0.104, 0.016)
            watch.simdScale = V(repeating: 0.88)
            watch.simdEulerAngles.y = 1.10
            oval(watch, gold, .zero, V(0.030, 0.03, 0.013))
            oval(watch, ink, V(0, 0, 0.007), V(0.025, 0.025, 0.008))
            for i in 0...4 {
                let a = Float(i) * Float.pi / 2
                let dot = SCNSphere(radius: i == 4 ? 0.0025 : 0.002)
                dot.segmentCount = 8
                add(dot, gold, watch, i == 4 ? V(0, 0, 0.017) : V(0.020 * sin(a), 0.020 * cos(a), 0.012))
            }
            box(watch, white, V(-0.004, 0.006, 0.016), V(0.003, 0.016, 0.003), 0.001).simdEulerAngles.z = 0.64
            box(watch, mint, V(0.005, 0.003, 0.016), V(0.003, 0.013, 0.003), 0.001).simdEulerAngles.z = -1.01
            node.addChildNode(watch.flattenedClone())
        }
    }

    private func buildHand(_ node: SCNNode, _ s: Float) {
        let palm = SCNNode()
        // Round at the wrist, flatter across the knuckles, with a raised pad
        // blending the thumb into the palm. The surface coordinates are millimetres.
        let sections = [
            Ring(-79, 0.1, 0.1), Ring(-78, 20, 8), Ring(-76, 32, 12), Ring(-72, 39, 15),
            Ring(-65, 42, 18), Ring(-56, 41, 20), Ring(-44, 39, 22),
            Ring(-33, 36, 23), Ring(-22, 32, 26), Ring(-12, 30, 28),
            Ring(-5, 29.8, 29), Ring(0, 29.6, 29.4), Ring(6, 29.4, 29.3),
            Ring(12, 28.4, 28.2), Ring(19, 22, 22), Ring(23, 0.1, 0.1)
        ]
        portraitPatch(palm, skin, 32, sections.count - 1, tint: { p, _, _ in
            let flush = self.smooth((-p.y - 46) / 35)
            return V(1, 1 - 0.08 * flush, 1 - 0.052 * flush)
        }) { u, v in
            let r = sections[Int((v * Float(sections.count - 1)).rounded())]
            let x = sin(2 * Float.pi * u), z = cos(2 * Float.pi * u)
            let knuckle = smooth((-r.y - 21) / 43)
            let along = (r.y + 35) / 23
            let pad = exp(-along * along) * pow(max(0, -0.72 * s * x - 0.69 * z), 4)
            let px = r.width * x * (1 + 0.34 * z * z * knuckle) - 7 * s * pad
            let pz = r.depth * z * (1 + 0.33 * x * x * knuckle) - 8 * pad
            return V(px, r.y + 5 * knuckle * max(0, x * s), pz)
        }
        let nail = Self.paint(0xF7C5A4)
        let thumb = loft(palm, skin, [
            Ring(-72, 0.2, 0.2, -13), Ring(-71, 5, 5, -13), Ring(-68, 9, 9, -12),
            Ring(-63, 12, 12, -11), Ring(-58, 13, 13, -10), Ring(-48, 12.5, 13, -8),
            Ring(-40, 14, 14, -6), Ring(-32, 16, 16, -4), Ring(-22, 18, 18, -3),
            Ring(-14, 19, 19), Ring(-5, 17, 17), Ring(8, 10, 12)
        ], columns: 20)
        thumb.simdPosition = V(-12.5 * s, -22, -5)
        thumb.simdEulerAngles.z = -s * 0.80
        thumb.simdScale = V(0.93, 1.08, 0.93)
        oval(thumb, nail, V(-11.6 * s, -59, -7), V(1.5, 7.3, 6.3)).simdEulerAngles.y = s * 0.34
        palm.simdScale = V(repeating: 0.001)
        node.addChildNode(palm.flattenedClone())

        let fingers = SCNNode()
        fingers.simdPosition.y = -0.065
        node.addChildNode(fingers)
        for (i, length) in [Float(73), 81, 75, 60].enumerated() {
            let digit = SCNNode()
            let k = Float(i) - 1.5
            let finger = loft(digit, skin, [
                Ring(-length, 0.1, 0.1, -14), Ring(1 - length, 4.4, 4.5, -14),
                Ring(3 - length, 6.8, 7.2, -13.5), Ring(6 - length, 8.4, 8.7, -12.3),
                Ring(10 - length, 9, 9.7, -10.5), Ring(17 - length, 9, 9.8, -8),
                Ring(20 - length, 9.6, 10.4, -7), Ring(-length * 0.56, 9.7, 11, -3.3),
                Ring(-length * 0.45, 10.4, 11.8, -1.5), Ring(-length * 0.38, 10.2, 11.5, -1),
                Ring(-13, 10.7, 12, -0.5), Ring(-6, 11.2, 13), Ring(2, 11, 13), Ring(10, 7, 7)
            ], columns: 16)
            oval(finger, nail, V(0, 11 - length, -1), V(5.8, 7.5, 1.3)).simdEulerAngles.x = 0.38
            let copy = digit.flattenedClone()
            // A relaxed hand rolls inward progressively from index to pinky.
            copy.simdEulerAngles.x = 0.058 * Float(i)
            let width: Float = i == 3 ? 0.84 : 1
            copy.simdScale = V(width, 1, width) * 0.001
            copy.simdPosition = V(k * s * 0.0205, i == 3 ? 0.006 : 0, -0.0015 * k * k)
            fingers.addChildNode(copy)
        }
        parts[s > 0 ? "leftFingers" : "rightFingers"] = fingers
    }

    private func buildTrainer(_ node: SCNNode, _ s: Float) {
        let detail = SCNNode()
        detail.simdScale = V(repeating: 0.001)

        // The toe box, heel counter and laces use the same asymmetric last
        // as the knit upper. Surface coordinates and trim are millimetres.
        let upper = [
            Ring(-64, 64, 132, 50, shade: 0.68), Ring(-53, 64, 133, 50),
            Ring(-42, 63, 131, 49), Ring(-31, 61, 118, 39),
            Ring(-23, 60, 95, 22), Ring(-13, 58, 84, 9),
            Ring(-2, 56, 74, -1), Ring(12, 55, 68, -4),
            Ring(25, 55, 64, -6), Ring(30, 48, 53, -6), Ring(11, 36, 44, -6, shade: 0.42)
        ]
        func point(_ r: Ring, _ a: Float) -> V {
            let toe = cos(a)
            let taper = 1 + 0.21 * toe + 0.28 * toe * toe
            let x = sin(a) * taper - s * 0.075 * max(0, toe)
            return V(r.width * x, r.y, r.z + r.depth * toe)
        }
        func surface(_ angle: Float, _ row: Float, _ lift: Float = 0) -> V {
            let i = min(Int(row), upper.count - 2)
            let a = point(upper[i], angle), b = point(upper[i + 1], angle)
            let normal = V(sin(angle), max(0, cos(angle)) * 0.58, cos(angle))
            return a + (b - a) * (row - Float(i)) + normal * lift
        }
        loft(node, sleeve, upper.map {
            Ring($0.y * 0.001, $0.width * 0.001, $0.depth * 0.001, $0.z * 0.001, shade: $0.shade)
        }, shoe: s, columns: 48)

        // Rounded outsole and curved foam midsole. Keep the ground plane
        // at the same -100 mm as the foot-contact model.
        func sole(_ mat: SCNMaterial, _ rings: [Ring]) {
            portraitPatch(detail, mat, 48, rings.count - 1) { u, v in
                let a = 2 * Float.pi * u
                let r = rings[Int((v * Float(rings.count - 1)).rounded())]
                var p = point(r, a)
                let toe = max(0, (cos(a) - 0.45) / 0.55)
                p.y += (r.y + 100) * (0.24 * toe * toe + 0.15 * max(0, -cos(a)))
                return p
            }
        }
        sole(cuff, [Ring(-100, 0.1, 0.2, 49), Ring(-100, 53, 123, 47), Ring(-99, 59, 129, 48),
                    Ring(-96, 63, 133, 49), Ring(-91, 65, 134, 49), Ring(-87, 62, 130, 49)])
        sole(white, [Ring(-93, 62, 131, 49), Ring(-91, 66, 135, 49), Ring(-87, 67, 136, 49),
                     Ring(-81, 67, 137, 49), Ring(-78, 66, 135, 49), Ring(-75, 67, 137, 49),
                     Ring(-67, 68, 137, 49), Ring(-62, 67, 136, 49),
                     Ring(-60, 65, 134, 49), Ring(-59, 58, 122, 50)])
        // A low protective wrap sweeps up into a structured heel.
        portraitPatch(detail, cuff, 64, 9) { u, v in
            let a = 2 * Float.pi * u
            let toe = pow(max(0, cos(a)), 3)
            let heel = pow(max(0, -cos(a)), 2)
            let height: Float = 1.1 + 2.0 * toe + 4.5 * heel
            return surface(a, v * height, 1.65 + 0.65 * sin(.pi * v))
        }
        portraitPatch(detail, jade, 48, 5) { u, v in
            surface(2 * .pi * u, 7.7 + 2.3 * v, 1.2)
        }
        for side: Float in [-1, 1] {
            portraitPatch(detail, mint, 28, 4, closed: false) { u, v in
                let t = side > 0 ? u : 1 - u
                let a = side * (0.89 + (.pi - 0.89) * t)
                let rise = smooth((t - 0.15) / 0.74)
                let width = sqrt(max(0, sin(.pi * t))) * 0.86 + 0.52 * t
                return surface(a, 1.56 + 2.86 * rise + (v - 0.5) * width * 1.3, 3.35)
            }
            portraitPatch(detail, jade, 5, 10, closed: false) { u, v in
                surface(side * 0.39 + (u - 0.5) * 0.22, 3.5 + 4.4 * v, 1.9)
            }
            for n in 0..<4 {
                let center = surface(side * 0.39, 4 + Float(n) * 1.08, 2.4)
                let eyelet = SCNSphere(radius: 5)
                eyelet.segmentCount = 12
                add(eyelet, n == 3 ? gold : cuff, detail, center)
            }
            for n in 0..<3 {
                portraitSweep(detail, white, 10, radii: { _ in (3.2, 3.2) }) { t in
                    let row = 4 + (Float(n) + t) * 1.08
                    let arch: Float = (side > 0 ? 6 : 1) * sin(.pi * t)
                    return surface(side * 0.39 * (1 - 2 * t), row, 3.5 + arch)
                }
            }
        }
        // Rounded heel loop, with both ends tucked into the padding.
        portraitPatch(detail, gold, 12, 16) { u, t in
            let a = 2 * Float.pi * u
            let fold = sin(.pi * t)
            let y = -19 + 40 * t + 38 * fold
            let z = -74 + 24 * t - 19 * fold
            let dy = 40 + 38 * Float.pi * cos(.pi * t)
            let dz = 24 - 19 * Float.pi * cos(.pi * t)
            return V(11 * sin(a), y, z) + simd_normalize(V(0, -dz, dy)) * (3.7 * cos(a))
        }
        node.addChildNode(detail.flattenedClone())
    }

    // MARK: - Portrait

    // In millimetres. Author expression targets only at construction time.
    // The render loop changes weights, never rebuilds a mesh.
    private var portraitEyes: [(eye: SCNNode, iris: SCNNode, brow: SCNNode)] = []
    private var smileShapes = [SCNMorpher]()
    private var blinkShapes = [SCNMorpher]()
    private var lastBlink: Float = 0

    private func animateFace(blink: Float, smile: Float, attention: Float, gaze: SIMD2<Float>) {
        for shape in smileShapes { shape.setWeight(CGFloat(smile), forTargetAt: 0) }
        if lastBlink != blink {
            for shape in blinkShapes { shape.setWeight(CGFloat(blink), forTargetAt: 0) }
            lastBlink = blink
        }
        for (eye, iris, brow) in portraitEyes {
            let side: Float = eye.simdPosition.x > 0 ? 1 : -1
            // The lower lids rise as the cheeks lift. Track the movement with
            // both pupils while the upper lids close independently over them.
            eye.simdPosition.y = 1.5 + 1.6 * smile
            eye.simdScale.y = 1.02 - 0.16 * smile + 0.042 * attention
            iris.simdPosition = V(5.4 * gaze.x - side * 2.4, 2.7 * gaze.y + 0.6 - 0.6 * smile, -2.3 * blink)
            iris.isHidden = blink > 0.94
            let lift = 7.5 * attention + 2.2 * smile - 2.4 * blink + side * 1.3 * attention
            brow.simdPosition = V(0, lift, -0.29 * lift)
        }
    }

    // Sample a parametric patch once. Vertex tints soften the cheeks and
    // deepen the grooves in the hair without extra decals or textures.
    @discardableResult
    private func portraitPatch(_ parent: SCNNode, _ mat: SCNMaterial, _ columns: Int, _ rows: Int,
                               closed: Bool = true, tint: ((V, Float, Float) -> V)? = nil,
                               opacity: ((V) -> Float)? = nil, point: (Float, Float) -> V) -> SCNNode {
        var points = [V](), colors = [SIMD4<Float>](), normals = [SCNVector3](), indices = [UInt16]()
        let count = (rows + 1) * (columns + 1)
        points.reserveCapacity(count)
        normals.reserveCapacity(count)
        indices.reserveCapacity(rows * columns * 6)
        if tint != nil || opacity != nil { colors.reserveCapacity(count) }
        for j in 0...rows {
            for i in 0...columns {
                let u = Float(i) / Float(columns), v = Float(j) / Float(rows)
                let p = point(u, v)
                points.append(p)
                if tint != nil || opacity != nil {
                    colors.append(SIMD4<Float>(tint?(p, u, v) ?? V(repeating: 1), opacity?(p) ?? 1))
                }
            }
        }
        let stride = columns + 1
        for k in points.indices {
            let i = k % stride, j = k / stride
            let left = i > 0 ? k - 1 : (closed ? k + columns - 1 : k)
            let right = i < columns ? k + 1 : (closed ? k - columns + 1 : k)
            let across = points[right] - points[left]
            let up = points[j < rows ? k + stride : k] - points[j > 0 ? k - stride : k]
            let n = simd_cross(across, up)
            normals.append(SCNVector3(simd_length_squared(n) > 1e-20 ? simd_normalize(n) : V(0, 0, 1)))
            if i > 0 && j > 0 {
                let a = UInt16(k - stride - 1), b = UInt16(k)
                indices += [a, a + 1, b, a, b, b - 1]
            }
        }
        var sources = [SCNGeometrySource(vertices: points.map { SCNVector3($0) }), SCNGeometrySource(normals: normals)]
        if !colors.isEmpty { sources.append(vectors(colors, .color)) }
        return add(SCNGeometry(sources: sources, elements: [.init(indices: indices, primitiveType: .triangles)]), mat, parent)
    }

    // Both poses sample the same grid, including normals, so highlights
    // travel with the smile and the eyelids in side views as well.
    private func expression(_ parent: SCNNode, _ mat: SCNMaterial, _ columns: Int, _ rows: Int,
                            blink: Bool = false, closed: Bool = false,
                            tint: ((V, Float, Float) -> V)? = nil,
                            point: (Float, Float, Float) -> V) {
        let source = portraitPatch(parent, mat, columns, rows, closed: closed, tint: tint) { point($0, $1, 0) }
        let target = portraitPatch(SCNNode(), mat, columns, rows, closed: closed, tint: tint) { point($0, $1, 1) }
        let shape = SCNMorpher()
        shape.targets = [target.geometry!]
        source.morpher = shape
        if blink { blinkShapes.append(shape) } else { smileShapes.append(shape) }
    }

    // A tapered sweep, oriented either toward the viewer or along the scalp.
    private func portraitSweep(_ parent: SCNNode, _ mat: SCNMaterial, _ steps: Int = 24,
                               lock: Bool = false, radii: (Float) -> (Float, Float),
                               path: (Float) -> V) {
        let silverTint: (V, Float, Float) -> V = { _, u, v in
            let a = 2 * Float.pi * u
            let wave = 6 * a + 2.5 * v + 0.55 * sin(a * 3)
            let light = 0.66 + 0.17 * cos(wave) + 0.105 * cos(3 * wave + 1.3)
            let sheen = 0.18 * sin(.pi * v) + 0.09 * cos(18 * v + 2 * sin(a))
            let value = max(0.22, light + sheen - 0.22 * v)
            return V(value, value + 0.018, value + 0.082)
        }
        // Evaluate the curve and its tangent once per cross section.
        let frames = (0...steps).map { j -> (V, V, V) in
            let t = Float(j) / Float(steps)
            let p = path(t)
            let tangent = simd_normalize(path(min(1, t + 0.001)) - path(max(0, t - 0.001)))
            let axis = lock ? simd_normalize(p) : V(0, 0, 1)
            let side = simd_normalize(simd_cross(axis, tangent))
            let out = simd_cross(tangent, side)
            let (w, h) = radii(t)
            return (p, side * w, out * h)
        }
        portraitPatch(parent, mat, lock ? 46 : 8, steps, tint: lock ? silverTint : nil) { u, t in
            let (p, side, out) = frames[Int((t * Float(steps)).rounded())]
            let a = u * 2 * .pi
            let ridge: Float = lock ? 1 + 0.027 * cos(6 * a + t * 2.5 + 0.55 * sin(a * 3)) : 1
            return p + side * cos(a) + out * (sin(a) * ridge)
        }
    }

    // Both the head and its fitted features sample this surface, so the lips and
    // brow follow the cheeks as the user rotates all the way into profile.
    private struct Portrait {
        static func bell(_ x: Float, _ y: Float) -> Float { exp(-x * x - y * y) }

        static func width(at y: Float) -> Float {
            let jaw = min(1, max(0, (-y - 34) / 106))
            let r: Float = y < 0 ? 158 : 174
            let cheekbone = 3 * bell(0, (y + 34) / 29)
            let taper = 22 * jaw * jaw * (3 - 2 * jaw)
            return (144 + cheekbone - taper) * sqrt(max(0, 1 - y * y / (r * r)))
        }

        static func depth(_ x: Float, _ y: Float, _ cosine: Float, joy: Float = 0) -> Float {
            let r: Float = y < 0 ? 158 : 174
            let curve = sqrt(max(0, 1 - y * y / (r * r)))
            let skull = 140 * curve * cosine + (y < 0 ? 81 * (1 - curve) : 0)
            guard cosine > 0 else { return skull }
            let a = abs(x)
            let cheek = (9 + 5 * joy) * bell((a - 76) / 39, (y + 52 - 12 * joy) / 30)
            let orbit = 9 * bell((a - 53) / 36, (y - 2) / 24)
            let brow = 4 * bell((a - 49) / 39, (y - 32) / 18)
            let bridge = 15 * bell(a / 15, (y + 10) / 40)
            let tip = 23 * bell(a / 16, (y + 34) / 15)
            let wing = 11 * bell((a - 16) / 9, (y + 40) / 9)
            let lip = 6 * bell(a / 36, (y + 76) / 18)
            let chin = 9 * bell(a / 38, (y + 124) / 24)
            let corner = bell((a - 45) / 10, (y + 75 - 9 * joy) / 10)
            let fold = bell((a - 39 + 0.72 * (y + 58)) / 5.8, (y + 56) / 15)
            let tissue = cheek + brow - orbit + lip + chin - (1 + 2 * joy) * (corner + 0.6 * fold)
            return skull + cosine * (tissue + bridge + tip + wing)
        }

        static func front(_ x: Float, _ y: Float, joy: Float = 0) -> Float {
            let a = x / max(1, width(at: y))
            return depth(x, y, sqrt(max(0, 1 - a * a)), joy: joy)
        }

        static func complexion(_ p: V) -> V {
            let x = abs(p.x), y = p.y
            let cheek = bell((x - 80) / 38, (y + 42) / 27)
            let nose = bell(x / 23, (y + 38) / 18)
            let mouth = bell(x / 41, (y + 80) / 17)
            let flush = 0.88 * cheek + 0.46 * nose + 0.40 * mouth
            let socket = bell((x - 54) / 39, (y - 10) / 23)
            let chin = bell(x / 32, (y + 104) / 8)
            let dimple = bell((x - 45) / 8, (y + 68) / 7)
            let nostril = bell((x - 12) / 5.4, (y + 45) / 3.2)
            let frame = hypot((x - 60) * 0.90, y + 7)
            let rim = bell((frame - 40) / 6, 0)
            let fringe = 109 - (p.x > -38 ? 0.44 : 0.68) * abs(p.x + 38)
            let roots = bell((y - fringe) / 20, 0)
            let crease = bell((x - 38 + 0.72 * (y + 58)) / 4.4, (y + 56) / 15)
            let line = bell((x - 91) / 12, (y + 4 + 0.32 * (x - 91)) / 2.3)
            let underEye = bell((x - 61) / 19, (y + 20 - 0.012 * (x - 59) * (x - 59)) / 2.5)
            let ao = 0.42 * socket + 0.30 * chin + 0.22 * dimple + 0.50 * nostril
                   + 0.13 * rim + 0.32 * roots + 0.24 * crease + 0.29 * line + 0.25 * underEye
            let tint = V(1 + 0.13 * flush, 1 - 0.35 * flush, 1 - 0.26 * flush)
            let mask = max(0, min(1, p.z / 85))
            let collar = 0.31 * bell((y + 154) / 21, 0)
            let temple = 0.24 * bell((x - 141) / 17, (y + 8) / 50)
            return (V(repeating: 1 - mask) + mask * tint * (1 - ao)) * (1 - collar - temple)
        }
    }

    private func buildFace() {
        let root = SCNNode(), fixed = SCNNode()
        root.simdScale = V(repeating: 0.00091)
        head.name = "Flo"
        head.addChildNode(root)
        // Concentrate the samples toward the eyes, nose and lips.
        expression(root, skin, 164, 96, closed: true, tint: { p, _, _ in Portrait.complexion(p) }) { u, v, joy in
            let longitude = (u - 0.5) * 2 * Float.pi
            let a = longitude - 0.56 * sin(longitude)
            let b = (v - 0.5) * 3.138
            let y = (b < 0 ? 158 : 174) * sin(b)
            let x = Portrait.width(at: y) * sin(a)
            return V(x, y, Portrait.depth(x, y, cos(a), joy: joy))
        }
        portraitHair(fixed)
        let pupil = Self.paint(0x261D28)
        pupil.specular.contents = UIColor(white: 0.035, alpha: 1)
        let iris = Self.paint(0xB46A34)
        let porcelain = Self.paint(0xFFF9EF)
        let eyelid = Self.paint(0xC37B66)
        let crease = Self.paint(0xCE8A76)
        for s: Float in [-1, 1] {
            // Fine smile lines fan out from the outer corners of the eyes.
            for slope: Float in [0.12, -0.32] {
                portraitSweep(fixed, crease, 15, radii: { t in
                    let r = sin(.pi * t)
                    return (0.95 * r, 0.53 * r)
                }) { t in
                    let x = s * (84 + 16 * t)
                    let y = 1 + slope * (6 + 16 * t) - 2 * t * t
                    return V(x, y, Portrait.front(x, y) + 0.15)
                }
            }
            let ear = SCNNode()
            ear.simdPosition = V(142 * s, -23, 1)
            ear.simdEulerAngles.y = s * 0.73
            root.addChildNode(ear)
            oval(ear, skin, .zero, V(23, 36, 16))
            oval(ear, cheek, V(2 * s, 2, 10), V(14, 23, 7))
            portraitSweep(ear, skin, 14, radii: { t in (0.6 + 3 * sin(t * .pi), 2) }) { t in
                V(s * (2 + 6 * sin(t * .pi)), 14 - 25 * t, 15.8)
            }
            oval(ear, gold, V(s, -24, 14), V(12, 12, 8))
            oval(ear, porcelain, V(s, -24, 19), V(repeating: 8.8))
            buildEye(root, side: s, pupil: pupil, hazel: iris, ivory: porcelain, lidTone: eyelid)
        }
        spectacles(fixed, root: root)
        buildSmile(root, enamel: porcelain)
        root.addChildNode(fixed.flattenedClone())
    }

    private func buildEye(_ root: SCNNode, side s: Float, pupil: SCNMaterial, hazel: SCNMaterial,
                          ivory: SCNMaterial, lidTone: SCNMaterial) {
        let eye = SCNNode(), iris = SCNNode(), eyebrow = SCNNode()
        let x = s * 52
        eye.name = s > 0 ? "leftEye" : "rightEye"
        eyebrow.name = s > 0 ? "leftBrow" : "rightBrow"
        eye.simdPosition = V(x, 1.5, Portrait.front(x, 1.5) + 1.4)
        eye.simdEulerAngles.y = s * 0.36
        eye.addChildNode(iris)
        [eye, eyebrow].forEach(root.addChildNode)
        portraitEyes.append((eye, iris, eyebrow))

        // Both lids sweep across the same convex cornea. The iris stays
        // round and disappears under the lid rather than squashing flat.
        func point(_ u: Float, _ y: Float, offset: Float = 0) -> V {
            let x = 27.5 * sin((u - 0.5) * .pi)
            let z = 11.6 - 0.009 * x * x - 0.010 * y * y
            return V(x, y + s * 0.075 * x, z + offset)
        }
        func edge(_ u: Float, upper: Bool, blink: Float) -> Float {
            let arc = sin(.pi * u)
            let open: Float = upper ? 16.8 : -12.9
            return (open * (1 - blink) - blink * 5) * arc
        }
        expression(eye, ivory, 36, 16, blink: true, tint: { _, u, v in
            V(repeating: (1 - 0.48 * pow(v, 4)) * (0.72 + 0.28 * sin(u * .pi)))
        }) { u, v, blink in
            let y = (29.7 * v - 12.9) * (1 - blink) - 5 * blink
            return point(u, y * sin(.pi * u))
        }
        portraitPatch(iris, hazel, 56, 14, tint: { p, u, v in
            let grain = 0.15 * sin(u * 50 * .pi) + 0.09 * cos(u * 78 * .pi)
            let radial = 1 - pow(1 - v, 6)
            let amber = max(0, 0.57 - p.y * 0.032 + grain) * radial
            return V(0.07 + amber, 0.095 + amber, 0.22 + 0.88 * amber)
        }) { u, v in
            let a = u * 2 * Float.pi, r = 1 - 0.999 * v
            return V(15.9 * r * cos(a), 0.8 + 15.4 * r * sin(a), 14.3 - 3.1 * r * r)
        }
        oval(iris, pupil, V(0, 1.5, 12.8), V(11.1, 11.5, 2.7))
        let glint = Self.paint(0xFFFFFF)
        glint.lightingModel = .constant
        oval(iris, glint, V(-5.0, 7.6, 15.4), V(4.0, 4.4, 1.2))
        oval(iris, glint, V(6, -4.5, 15.1), V(1.85, 1.85, 0.85))

        for upper in [true, false] {
            let direction: Float = upper ? 1 : -1
            expression(eye, skin, 40, 10, blink: true, tint: { _, _, v in
                V(0.99, 0.79, 0.77) + V(0.01, 0.21, 0.23) * (upper ? v : 1 - v)
            }) { u, v, blink in
                let away = upper ? v : 1 - v
                let arc = sin(.pi * u)
                let limit = direction * (8 + (upper ? 26 : 23) * arc)
                let y = (1 - away) * edge(u, upper: upper, blink: blink) + away * limit
                let cover = (1 - away * away) * (0.8 + (upper ? 5.9 : 4.1) * arc)
                var p = point(u, y, offset: cover)
                p.x *= 1 + 0.62 * away
                // Feather the outside edge into the orbital surface.
                let wx = x + p.x * cos(0.36) + s * p.z * sin(0.36)
                let depth = Portrait.front(wx, p.y + 2) - eye.simdPosition.z
                let skinZ = (depth + p.x * s * sin(0.36)) / cos(0.36)
                let blend = upper ? away * away * (3 - 2 * away) : away
                p.z += (skinZ - 0.8 - p.z) * blend
                p.z += blink * arc * sin(away * .pi) * (upper ? 6.5 : 3.8)
                return p
            }
            expression(eye, upper ? pupil : lidTone, 40, 4, blink: true) { u, v, blink in
                let width: Float = upper ? 5.5 : 1.3
                let y = edge(u, upper: upper, blink: blink) + (v - 0.3) * width * sin(.pi * u)
                return point(u, y, offset: (upper ? 2.8 : 1.8) + (upper ? 6.0 : 4.7) * sin(.pi * u))
            }
        }
        // A short tapered lash at the outer corner keeps the eye shape
        // readable when the face occupies only a few points on a card.
        portraitSweep(eye, pupil, 10, radii: { t in ((1 - t) * 1.9, (1 - t) * 1.6) }) { t in
            V(s * (25 + 8 * t), 7 - 5 * t + 7 * t * t, 9 - 4 * t)
        }
        portraitSweep(eyebrow, brow, radii: { t in
            let taper = sin(pow(t, 0.70) * Float.pi)
            return (0.4 + 4.2 * sqrt(max(0, taper)), 0.4 + 2.4 * taper)
        }) { t in
            let bx = s * (21 + 66 * t), by = 47 + 10 * sin(.pi * t) - 5 * t
            return V(bx, by, Portrait.front(bx, by) + 1)
        }
    }

    private func spectacles(_ fixed: SCNNode, root: SCNNode) {
        // Fade the pale reflection to clear over the eyes.
        let glass = Self.paint(0xDEFCFF)
        glass.lightingModel = .constant
        glass.writesToDepthBuffer = false
        glass.transparency = 0.036
        let lenses = SCNNode()
        root.addChildNode(lenses)
        let acetate = Self.paint(0x105955)
        acetate.shininess = 0.56
        acetate.specular.contents = UIColor(white: 0.72, alpha: 1)
        for s: Float in [-1, 1] {
            func lens(_ dx: Float, _ y: Float, _ rise: Float) -> V {
                let z = 150 - s * dx * 0.33 - 0.0015 * dx * dx
                return V(60 * s + dx, y + 0.055 * s * dx, z + rise)
            }
            portraitPatch(lenses, glass, 48, 15, opacity: { p in
                let x = p.x - s * 60
                let sheen = self.smooth((p.y - x * 0.25 - 14) / 19)
                return 0.017 + 0.78 * sheen + 0.36 * self.smooth((-p.y + x * 0.2 - 24) / 24)
            }) { u, v in
                let a = 2 * Float.pi * u, r = 1 - 0.999 * v
                return lens(48.5 * r * cos(a), 39 * r * sin(a), 5 * (1 - r * r))
            }
            // Bevelled green acetate. The lighter lower edge catches studio fill.
            portraitPatch(fixed, acetate, 16, 76, closed: true, tint: { _, u, v in
                let y = sin(v * 2 * Float.pi)
                let light = 1.0 - 0.38 * y + 0.17 * cos(u * 4 * .pi)
                return V(light, light, light + 0.12)
            }) { u, v in
                let a = 2 * Float.pi * v, b = 2 * Float.pi * u
                let rim: Float = 3.15 + 1.25 * sin(a)
                let dx = (48.5 + rim * cos(b)) * cos(a)
                return lens(dx, (39 + rim * cos(b)) * sin(a), -3.5 * sin(b))
            }
            portraitSweep(fixed, acetate, radii: { t in (4.2 - 1.9 * t, 3.3 - 1.4 * t) }) { t in
                V(s * (108 + 44 * sin(t * 1.57)), 10 + 5 * sin(t * .pi) - 13 * pow(t, 6), 131 - 137 * t)
            }
            box(fixed, gold, V(s * 111, 9, 130), V(8, 9, 10), 2).simdEulerAngles.y = 0.58 * s
            oval(fixed, gold, V(108 * s, 9, 136), V(3.8, 3.6, 3))
        }
        lenses.childNodes.forEach { $0.castsShadow = false }
        portraitSweep(fixed, gold, 16, radii: { _ in (3.1, 3.0) }) { t in
            V(27 * t - 13.5, 2 + 5 * sin(.pi * t), 165 + 2.5 * sin(.pi * t))
        }
    }

    private func buildSmile(_ root: SCNNode, enamel: SCNMaterial) {
        let upperLip = Self.paint(0xAE4F4A)
        let lowerLip = Self.paint(0xD36A62)
        lowerLip.shininess = 0.22
        lowerLip.specular.contents = UIColor(white: 0.38, alpha: 1)
        let mouth = SCNNode()
        mouth.name = "Smile"
        root.addChildNode(mouth)
        // The corners widen and lift before the centre opens. Curved lip
        // surfaces and a narrow strip of enamel follow the moving cheeks.
        func band(_ mat: SCNMaterial, _ bottom: Float, _ top: Float, _ depth: Float, _ volume: Float) {
            expression(mouth, mat, 48, 8, tint: { _, _, v in
                V(repeating: 1 - (mat === enamel ? 0.27 : 0.10) * v * v)
            }) { u, v, joy in
                let t = 2 * u - 1
                let x = (34 + 12 * joy) * t
                let shape = pow(max(0, 1 - t * t), 0.92)
                let corner = (5 + 8.8 * joy) * t * t + joy * t
                let bow = 1.8 * Portrait.bell((abs(x) - 9) / 6, 0)
                let aperture: Float = 0.025 + 0.975 * joy
                let h = bottom + v * (top - bottom)
                let lip = mat === upperLip ? (5.7 + bow) * v : (mat === lowerLip ? -7.7 * (1 - v) : 0)
                let y = -81 + corner + shape * (aperture * h + lip)
                let z = Portrait.front(x, y, joy: joy) + depth + shape * volume * sin(v * .pi)
                return V(x, y, z)
            }
        }
        band(smile, -13.5, 6, 1.4, 0.25)
        band(enamel, -6.8, 5.7, 2.0, 0.85)
        band(lowerLip, -13.1, -12.2, 2.2, 2.7)
        band(upperLip, 5.4, 6.2, 2.4, 2.3)
    }

    private func portraitHair(_ parent: SCNNode) {
        // Each lock travels from the hairline towards the same tilted knot.
        // Vary the spacing of the ridges to avoid evenly spaced scallops.
        let up = simd_quatf(angle: -0.61, axis: V(1, 0, 0))
        let axis = up.act(V(0, 1, 0))
        let pewter = Self.paint(0xBDC0CC)
        for mat in [pewter, silver, hair] {
            mat.shininess = 0.36
            mat.specular.contents = UIColor(white: 0.26, alpha: 1)
        }
        func strand(_ a: Float, _ t: Float) -> Float {
            15 * a + 0.7 * sin(4 * a) + 0.44 * cos(7 * a + 2 * t)
        }
        portraitPatch(parent, silver, 160, 28, tint: { _, u, t in
            let phase = strand((u - 0.5) * 2 * .pi, t)
            let streak = 0.07 * cos(3 * phase) + 0.045 * cos(5 * phase + 1)
            let value = 0.56 + 0.26 * cos(phase) + streak + 0.18 * sin(5 * .pi * t)
            let shade = max(0.18, value) * (0.56 + 0.62 * sin(t * .pi))
            return V(shade, shade + 0.02, shade + 0.09)
        }) { u, t in
            let a = (u - 0.5) * 2 * Float.pi
            let b = 0.63 * cos(a) + 0.05 + 0.016 * sin(5 * a)
            let edge = V(sin(a) * cos(b), sin(b), cos(a) * cos(b))
            let swept = simd_normalize(edge * (1 - t) + axis * t)
            let curve = simd_quatf(angle: -0.34 * sin(t * .pi), axis: axis)
            let r = 1 + 0.020 * cos(strand(a, t)) - 0.51 * exp(-t * 26)
            return V(0, 4, -9) + curve.act(swept) * V(162, 184, 162) * r
        }

        // Wrap the bun into a spiral with a tucked centre and a soft ribbed tie.
        let knot = V(-9, 173, -119)
        func coil(_ u: Float, _ v: Float) -> Float {
            let a = 2 * Float.pi * u
            return 8 * a + 13.5 * v + 0.8 * sin(a * 3 + 3 * v)
        }
        portraitPatch(parent, hair, 136, 40, tint: { _, u, v in
            let phase = coil(u, v)
            let edge = 0.16 * cos(phase) + 0.092 * cos(2 * phase + 0.9) + 0.040 * cos(4 * phase)
            let shine = 0.15 * cos(13 * v - 5 * sin(2 * .pi * u))
            let light = 0.22 + (0.46 + edge + shine) * sin(v * .pi)
            return V(light, light + 0.025, light + 0.103)
        }) { u, v in
            let a = 2 * Float.pi * u, b = (v - 0.5) * 3.139
            let fluting = 1 + 0.036 * cos(coil(u, v))
            let r = cos(b) * fluting
            let height = 91 * sin(b) - 34 * exp(-24 * r * r)
            return knot + up.act(V(106 * r * sin(a), height, 101 * r * cos(a)))
        }
        let tie = Self.paint(0x0B615A)
        portraitPatch(parent, tie, 72, 16, tint: { _, u, v in
            let shade = 0.58 + 0.21 * cos(u * 64 * .pi) + 0.15 * sin(v * .pi)
            let trim = max(0, 1 - abs(v - 0.4375) * 16)
            return V(repeating: shade) + V(4.5, 2, 1.75) * trim
        }) { u, v in
            let a = 2 * Float.pi * u, b = (v - 0.5) * 4.5
            let r = 88 + 15 * cos(b) + 1.4 * cos(11 * a)
            return knot + up.act(V((r + 3) * sin(a), 17 * sin(b) - 42, (r - 4) * cos(a)))
        }

        func lock(_ mat: SCNMaterial, _ width: Float, _ p: V, _ q: V, _ r: V, _ s: V) {
            portraitSweep(parent, mat, width > 20 ? 26 : 18, lock: true, radii: { t in
                let amount = 0.012 + 0.988 * pow(max(0, sin(.pi * t)), 0.63)
                return (width * amount, 0.60 * width * amount)
            }) { t in
                let k = 1 - t
                return p * (k * k * k) + q * (3 * k * k * t) + r * (3 * k * t * t) + s * (t * t * t)
            }
        }
        // Asymmetric side part, with smaller locks curving around the temples.
        lock(pewter, 39, V(-54, 119, 85), V(21, 215, 94), V(172, 160, 7), V(148, 19, -12))
        lock(hair, 34, V(-55, 116, 92), V(7, 182, 154), V(159, 122, 91), V(144, -4, 12))
        lock(hair, 22, V(-46, 116, 90), V(-8, 150, 163), V(96, 66, 145), V(145, 31, 9))
        lock(pewter, 39, V(-29, 126, 88), V(-103, 176, 105), V(-161, 86, 66), V(-147, -11, 12))
        lock(hair, 26, V(-29, 113, 93), V(-70, 141, 155), V(-127, 53, 125), V(-147, 26, 6))
        lock(hair, 13, V(-45, 116, 102), V(0, 105, 170), V(110, 50, 117), V(139, 36, 43))
        lock(hair, 3.7, V(-56, 115, 88), V(-86, 127, 144), V(-130, 43, 118), V(-138, 25, 39))
        lock(pewter, 4, V(-53, 118, 88), V(-92, 139, 147), V(-126, 49, 116), V(-140, 9, 34))
        for s: Float in [-1, 1] {
            lock(pewter, 11, V(126 * s, 72, 43), V(156 * s, 33, 61),
                 V(124 * s, 5, 79), V(141 * s, -23, 43))
            lock(hair, 3.6, V(126 * s, 69, 45), V(151 * s, 33, 81),
                 V(119 * s, 6, 91), V(139 * s, -29, 54))
        }
    }

    // MARK: - Playback and posing

    /// Seconds at 1×. Alternating movements include both sides in a full loop.
    func cycleDuration(for id: String) -> TimeInterval {
        switch id {
        case "march", "seated-march": return 1.6
        case "heel-raise", "shoulder-shrug": return 2.4
        case "side-tap", "forward-tap": return 2.8
        case "arm-raise", "front-raise", "mini-squat", "seated-row", "bicep-curl": return 3
        case "side-step": return 3.2 // Four footfalls.
        case "weight-shift": return 3.6
        case "sit-to-stand", "knee-extension", "side-leg-raise", "hamstring-curl", "seated-reach": return 4
        case "seated-side-bend": return 5
        case "supported-knee-lift": return 6.5
        default: return 6
        }
    }

    func posterTime(for id: String) -> TimeInterval {
        let duration = cycleDuration(for: id)
        switch id {
        case "seated-row": return duration * 5 / 24
        case "sit-to-stand": return duration * 0.265
        case "arm-raise", "mini-squat", "heel-raise", "bicep-curl", "front-raise", "shoulder-shrug":
            return duration * 0.5
        default: return duration * 0.25
        }
    }

    private func smooth(_ t: Float) -> Float {
        let x = min(1, max(0, t))
        return x * x * x * (x * (6 * x - 15) + 10)
    }

    private func poseLimb(_ side: String, _ start: V, _ pivot: V, _ end: V, arm: Bool) {
        let root = parts[side + (arm ? "Upper" : "Thigh")]!
        let joint = parts[side + (arm ? "Elbow" : "Knee")]!
        let tip = parts[side + (arm ? "Lower" : "Shin")]!
        let up = V(0, 1, 0)
        let first = simd_quatf(from: up, to: simd_normalize(start - pivot))
        // Transport the upper bone's frame across the joint. A fresh rotation
        // from world Y would spin the watch as the waving arm passes vertical.
        let second = simd_quatf(from: simd_normalize(start - pivot), to: simd_normalize(pivot - end)) * first
        root.simdPosition = (start + pivot) / 2
        root.simdOrientation = first
        joint.simdPosition = pivot
        joint.simdOrientation = simd_slerp(first, second, 0.5)
        tip.simdPosition = (pivot + end) / 2
        tip.simdOrientation = second
    }

    // Locate the middle joint in the bend plane without scaling the bones.
    private func hinge(_ a: V, _ b: V, _ pole: V, _ first: Float, _ second: Float) -> V {
        let distance = simd_length(b - a)
        let axis = (b - a) / distance
        let along = (first * first - second * second + distance * distance) / (2 * distance)
        let height = sqrt(max(0, first * first - along * along))
        return a + axis * along + simd_normalize(pole - axis * simd_dot(pole, axis)) * height
    }

    // An orthographic camera shows 2 * scale metres vertically. Compose one
    // frame for the whole repetition so the camera never follows a moving limb.
    private func previewShot(_ id: String, aspect: Float) -> (center: V, scale: Float, rise: Float) {
        func shot(_ y: Float, _ scale: Float, z: Float = 0, x: Float = 0,
                  rise: Float = 0.77, halfWidth: Float = 0) -> (V, Float, Float) {
            (V(x, y, z), max(scale, halfWidth / aspect), rise)
        }
        switch id {
        case "heel-raise": return shot(0.235, 0.315, z: 0.051, rise: 0.92, halfWidth: 0.36)
        case "side-step", "weight-shift": return shot(0.51, 0.62, rise: 1.02)
        case "march": return shot(0.51, 0.62, z: 0.065)
        case "side-leg-raise", "side-tap": return shot(0.55, 0.675, x: -0.10)
        case "supported-knee-lift": return shot(0.55, 0.685, z: 0.15, x: -0.1)
        case "forward-tap": return shot(0.545, 0.675, z: 0.27, x: -0.095, rise: 1.13)
        case "hamstring-curl": return shot(0.55, 0.685, z: 0.08, x: -0.07)
        case "seated-march": return shot(0.365, 0.49, z: -0.17, rise: 1.05)
        case "knee-extension": return shot(0.365, 0.535, z: -0.035, halfWidth: 0.735)
        case "seated-side-bend": return shot(0.855, 0.745, z: -0.39)
        case "seated-row": return shot(0.95, 0.645, z: -0.18, halfWidth: 0.661)
        case "seated-reach": return shot(0.87, 0.75, z: -0.24, halfWidth: 0.818)
        case "arm-raise": return shot(1.17, 0.8, rise: 0.61, halfWidth: 1.01)
        case "front-raise": return shot(1.25, 0.725, z: 0.25)
        case "bicep-curl": return shot(1.25, 0.725, z: 0.12)
        case "shoulder-shrug": return shot(1.539, 0.432, rise: 0.33)
        case "sit-to-stand": return shot(0.94, 1.04, z: -0.09)
        case "mini-squat": return shot(0.94, 1.04, z: 0.092)
        default: return shot(0.945, 1.085)
        }
    }

    private func frame(_ id: String, seated: Bool, yaw: Float?, focus: Float, aspect: Float) {
        if id == "welcome" {
            viewYaw = 0
            lights.simdEulerAngles.y = 0
            camera.camera?.orthographicScale = 0.503
            camera.simdPosition = V(0.58, 1.72, 5.4)
            camera.simdLook(at: V(0.126, 1.493, 0), up: V(0, 1, 0), localFront: V(0, 0, -1))
            return
        }
        let angle = yaw ?? preferredYaw(for: id, preview: focus > 0)
        viewYaw = angle
        studio.simdEulerAngles.y = angle
        // Mirror the original light offset around the sides so the two rear views meet.
        lights.simdEulerAngles.y = abs(angle) <= .pi / 2 ? angle * 0.86 : angle - 0.14 * asin(sin(angle))
        let short = seated && id != "sit-to-stand"
        let center = V(0, short ? 0.745 : 0.945, short ? -0.15 : 0)
        let scale: Float = short ? 0.915 : 1.085
        let shot = previewShot(id, aspect: aspect)
        let target = center + (shot.center - center) * focus
        let rise = 0.77 + (shot.rise - 0.77) * focus
        camera.camera?.orthographicScale = Double(scale + (shot.scale - scale) * focus)
        camera.simdPosition = target + V(6 * sin(angle), rise, 6 * cos(angle))
        camera.simdLook(at: target, up: V(0, 1, 0), localFront: V(0, 0, -1))
    }

    private(set) var viewYaw: Float = 0

    func preferredYaw(for id: String, preview: Bool = false) -> Float {
        switch id {
        // A rear three-quarter close-up separates the heels without hiding the toes.
        case "heel-raise": return preview ? 2.52 : 0.98
        case "hamstring-curl": return 1.28
        case "knee-extension", "seated-row", "front-raise",
             "sit-to-stand", "mini-squat": return 0.98
        case "forward-tap": return 1.43
        case "supported-knee-lift", "march": return 0.325
        case "seated-reach": return -0.10
        case "side-leg-raise", "side-tap": return 0.47
        case "weight-shift", "side-step", "arm-raise",
             "shoulder-shrug", "seated-side-bend": return 0.055
        default: return 0.54
        }
    }

    /// Model-space landmarks for testing the animation against the camera review rules.
    var currentJoints: [String: V] {
        var result = [String: V]()
        for (side, sign) in [("left", Float(1)), ("right", Float(-1))] {
            result[side + "Hip"] = pelvis.simdPosition + V(sign * 0.10, 0, 0)
            for (key, name) in [("Shoulder", "Shoulder"), ("Elbow", "Elbow"), ("Wrist", "Hand"),
                                ("Knee", "Knee"), ("Ankle", "Shoe")] {
                result[side + key] = parts[side + name]?.simdPosition
            }
        }
        return result
    }

    private var framing: (id: String, yaw: Float?, zoom: Float, aspect: Float)?

    /// Give each action its own preparation, peak, hold and recovery. Outside
    /// that window the value and its first two derivatives return to zero.
    private func gesture(_ t: Float, _ start: Float, _ peak: Float, _ release: Float, _ end: Float) -> Float {
        smooth((t - start) / (peak - start)) - smooth((t - release) / (end - release))
    }

    func pose(
        techniqueID id: String, time: TimeInterval, yaw: Float? = nil, restingTime: TimeInterval? = nil,
        preview: Bool = false, aspect: Float = ComboTechniqueRig.playerAspect
    ) {
        pose(techniqueID: id, time: time, yaw: yaw, restingTime: restingTime, zoom: preview ? 1 : 0, aspect: aspect)
    }

    fileprivate func pose(
        techniqueID id: String, time: TimeInterval, yaw: Float?, restingTime: TimeInterval?,
        zoom: Float, aspect: Float = ComboTechniqueRig.playerAspect
    ) {
        SCNTransaction.begin()
        SCNTransaction.disableActions = true
        defer { SCNTransaction.commit() }
        if framing?.id != id {
            let technique = Technique.find(id)
            chair.isHidden = !technique.requiresChair
            support.isHidden = !technique.usesSupport
            studio.isHidden = id == "welcome"
        }
        if framing?.id != id || framing?.yaw != yaw || framing?.zoom != zoom || framing?.aspect != aspect {
            frame(id, seated: !chair.isHidden, yaw: yaw, focus: smooth(zoom), aspect: aspect)
            framing = (id, yaw, zoom, aspect)
        }
        let duration = cycleDuration(for: id)
        let p = Float(time.truncatingRemainder(dividingBy: duration) / duration)
        let rep = gesture(p, 0.035, 0.435, 0.52, 0.985)
        let seated = !chair.isHidden
        let supported = !support.isHidden
        let walking = id == "march"
        let greeting = id == "welcome"
        let standingUp = id == "sit-to-stand"

        // Load the standing leg before toe-off and release it after landing.
        func load(_ t: Float) -> Float { gesture(t, 0, 0.32, 0.65, 1) }
        func step(_ t: Float) -> Float {
            switch id {
            case "march", "seated-march": return gesture(t, 0.12, 0.49, 0.49, 0.90)
            // Hold for just over a second on each side, distinct from marching.
            case "supported-knee-lift": return gesture(t, 0.12, 0.32, 0.67, 0.89)
            case "side-tap", "forward-tap": return gesture(t, 0.14, 0.465, 0.535, 0.88)
            default: return gesture(t, supported ? 0.13 : 0.035, 0.45, 0.51, supported ? 0.90 : 0.985)
            }
        }
        let lifts = SIMD2(step(2 * p), step(2 * p - 1))
        let alternating = lifts.x - lifts.y
        let loadShift = load(2 * p) - load(2 * p - 1)
        let brace = standingUp ? gesture(p, 0.025, 0.20, 0.82, 0.986) : 0
        let rise = standingUp ? gesture(p, 0.145, 0.445, 0.55, 0.855) : 0
        let lean = brace - rise
        let sit: Float = seated ? 1 - rise : 0
        let squat: Float = id == "mini-squat" ? rep : 0
        let heel = id == "heel-raise" ? 0.34 * rep : 0
        let salute = greeting ? gesture(p, 0.025, 0.225, 0.655, 0.925) : 0
        // Avoid doubling the breathing and blinking rate on short loops.
        // During setup, keep Flo breathing and blinking without starting the movement.
        let naturalDuration = restingTime == nil ? duration : 4
        let naturalPhase = restingTime.map { Float($0.truncatingRemainder(dividingBy: 4) / 4) } ?? p
        let longLoop = naturalDuration >= 5
        let breath = sin((longLoop ? 4 : 2) * Float.pi * naturalPhase - 0.9)
        let sway = sin(2 * Float.pi * p)
        var hip = V(0, 0.919 - sit * 0.363 - squat * 0.135, -0.402 * sit - squat * 0.133)
        if standingUp {
            // Hips stay still on the seat during the hinge, then travel
            // forward on an arc as the knees extend.
            hip.z += 0.174 * sin(rise * .pi) * sit
        }
        var tilt: Float = 0, turn: Float = 0
        var pitch = 0.30 * squat + 0.49 * lean + 0.08 * heel
        var steps = SIMD2<Float>.zero, clearance = SIMD2<Float>.zero
        switch id {
        case "welcome":
            hip.x = 0.016 * sway
            tilt = 0.042 * salute
            turn = 0.08 * salute
            pitch = 0.037 * salute
        case "seated-side-bend": tilt = -0.22 * alternating
        case "seated-reach": turn = -0.084 * alternating
        case "seated-row": pitch = 0.035 * (1 - rep)
        case "weight-shift":
            hip.x = 0.118 * alternating
            hip.y -= 0.017 * abs(alternating)
            tilt = -0.023 * alternating
        case "side-step":
            // Each foot has two flight windows. Center the weight transfer
            // on the interval where both soles are on the floor.
            let t = p * 4
            func stride(_ t: Float) -> Float { smooth((t - 0.18) / 0.64) }
            func arc(_ t: Float) -> Float { gesture(t, 0.12, 0.48, 0.48, 0.875) }
            steps = SIMD2(stride(t) - stride(t - 3), stride(t - 1) - stride(t - 2)) * 0.225
            steps -= SIMD2(repeating: 0.1125)
            clearance = SIMD2(arc(t) + arc(t - 3), arc(t - 1) + arc(t - 2)) * 0.056
            let weight = gesture(t, 0, 0.31, 0.68, 1.32) + gesture(t, 2.68, 3.32, 3.69, 4)
                - gesture(t, 0.68, 1.32, 2.68, 3.32)
            hip.x = (steps.x + steps.y) * 0.5 - 0.043 * weight
            hip.y -= 0.022 * (steps.x - steps.y) / 0.225
            tilt = 0.047 * weight
        default:
            if walking || supported {
                hip.x = -0.093 * loadShift
                hip.y -= 0.012 * abs(loadShift)
                tilt = 0.032 * loadShift
                if walking { turn = 0.085 * alternating }
                if id == "side-tap" { hip.y -= 0.034 * abs(alternating) }
            }
        }
        // Rotate about the front of the sole rather than lifting the whole foot.
        let heelOffset = V(0, 0.10 * (cos(heel) - 1) + 0.17 * sin(heel),
                           0.17 * (1 - cos(heel)) + 0.10 * sin(heel))
        hip += heelOffset
        let spine = simd_quatf(angle: tilt, axis: V(0, 0, 1))
            * simd_quatf(angle: turn, axis: V(0, 1, 0))
            * simd_quatf(angle: pitch, axis: V(1, 0, 0))
        let chest = hip + V(0, id == "shoulder-shrug" ? 0 : 0.0045 * breath, 0)
        pelvis.simdPosition = hip
        torso.simdPosition = chest
        torso.simdOrientation = spine
        head.simdPosition = chest + spine.act(V(0, 0.721, 0.017))
        let nod = greeting ? 0.091 * gesture(p, 0.075, 0.159, 0.16, 0.29) : 0
        let look: Float = greeting ? 0.085 - 0.061 * sway : (id == "seated-reach" ? 0.19 * alternating : 0)
        let bob: Float = id == "shoulder-shrug" ? 0 : 0.009 * breath
        head.eulerAngles = SCNVector3(pitch * 0.38 + nod + bob, look, tilt * 0.72 + 0.049 * salute)
        // Blink timing is measured in seconds, independent of the exercise length.
        func blink(_ at: Float) -> Float {
            gesture((naturalPhase - at) * Float(naturalDuration), -0.08, -0.01, 0, 0.126)
        }
        // Lift the brows in anticipation, soften the smile through the
        // effort, then let the cheeks rise on release. Each cue is periodic.
        let effort: Float
        switch id {
        case "march", "seated-reach", "seated-march", "knee-extension", "seated-side-bend",
             "weight-shift", "side-step", "forward-tap", "side-tap", "supported-knee-lift",
             "side-leg-raise", "hamstring-curl": effort = abs(alternating)
        case "sit-to-stand": effort = lean
        default: effort = rep
        }
        let brighten = gesture(naturalPhase, 0.54, 0.79, 0.85, 1)
        let attention = gesture(naturalPhase, 0.015, 0.16, 0.24, 0.46)
        let joy = greeting ? 0.43 + 0.56 * salute : 0.76 + 0.21 * brighten - 0.46 * effort
        let gaze: Float = id == "seated-reach" ? 0.83 * loadShift : (greeting ? 0.27 * sway : 0.12 * breath)
        let down: Float = standingUp ? -0.94 * lean : (id == "seated-reach" ? -0.18 * effort : 0)
        // Finish blinking before the paused Switch / Lower key pose.
        animateFace(blink: (longLoop ? blink(0.145) : 0) + blink(naturalDuration < 3 ? 0.62 : 0.71),
                    smile: min(1, joy + 0.06 * breath), attention: attention,
                    gaze: SIMD2(gaze, down + 0.18 * attention))

        for (index, side) in ["left", "right"].enumerated() {
            let s: Float = index == 0 ? 1 : -1
            let lift = lifts[index]
            let socket = hip + V(s * 0.10, 0, 0)
            var ankle = V(s * 0.153 + steps[index], 0.10 + clearance[index], id == "knee-extension" ? 0.03 : 0) + heelOffset
            var shoePitch = heel
            let forward = V(0, 0, 1)
            let joint: V
            switch id {
            case "knee-extension", "hamstring-curl":
                joint = hinge(socket, ankle, forward, 0.42, 0.41)
                let bend = lift * (id == "knee-extension" ? -1.28 : 1.04)
                ankle = joint + simd_quatf(angle: bend, axis: V(1, 0, 0)).act(ankle - joint)
                shoePitch = bend * (id == "knee-extension" ? 0.80 * lift : 0.25 + 0.48 * lift)
            case "side-leg-raise":
                let knee = hinge(socket, ankle, forward, 0.42, 0.41)
                let rotation = simd_quatf(angle: s * lift * 0.35, axis: forward)
                joint = socket + rotation.act(knee - socket)
                ankle = socket + rotation.act(ankle - socket)
            default:
                if id == "side-tap" || id == "forward-tap" {
                    if id == "side-tap" { ankle.x += s * 0.209 * lift }
                    else { ankle.z += 0.265 * lift }
                    shoePitch = lift * 0.235
                    ankle.y += 0.17 * sin(shoePitch) + 0.10 * (cos(shoePitch) - 1) + 0.044 * sin(.pi * lift)
                }
                if id == "seated-march" { ankle += V(0, 0.114, -0.024) * lift }
                if walking || id == "supported-knee-lift" {
                    ankle += V(0, 0.155, 0.184) * lift
                    ankle.z -= 0.044 * sin(.pi * lift)
                    shoePitch = 0.11 * lift + 0.07 * sin(.pi * lift)
                }
                if id == "side-step" { shoePitch = 1.28 * clearance[index] }
                joint = hinge(socket, ankle, forward, 0.42, 0.41)
            }
            poseLimb(side, socket, joint, ankle, arm: false)
            parts[side + "Shoe"]?.simdPosition = ankle
            parts[side + "Shoe"]?.eulerAngles = SCNVector3(shoePitch, 0, 0)

            contact(side, ankle: ankle, pitch: shoePitch)
            let shoulder = chest + spine.act(V(s * 0.21, 0.459, 0))
            arm(id: id, side: side, sign: s, origin: shoulder, p: p, rep: rep, lift: lift,
                swing: -s * alternating, sit: sit, lean: lean, salute: salute, breath: breath)
        }
    }

    private func arm(id: String, side: String, sign s: Float, origin: V, p: Float, rep: Float,
                     lift: Float, swing: Float, sit: Float, lean: Float, salute: Float, breath: Float) {
        var shoulder = origin
        let follow = gesture(p, 0.055, 0.46, 0.54, 0.998)
        var spread: Float = 0.126 + 0.087 * sit
        var reach: Float = -0.095 + 0.018 * breath, bend: Float = 0.26 - 0.014 * breath
        var palm: Float = s * 1.37
        switch id {
        case "arm-raise":
            spread += 1.34 * rep
            bend -= 0.055 * follow
            palm -= s * 0.17 * follow
            shoulder.y += 0.012 * rep
        case "front-raise":
            reach += 1.46 * rep
            bend -= 0.065 * follow
            palm -= s * 1.21 * follow
            shoulder.z += 0.016 * rep
        case "bicep-curl":
            reach = 0.043 * rep
            bend = 0.12 + 2.1 * follow
            palm = s * (.pi - 0.09)
        case "shoulder-shrug":
            shoulder += V(-s * 0.012, 0.06, -0.011) * rep
            spread += 0.039 * follow
            bend -= 0.06 * follow
        case "march":
            reach += 0.31 * swing
            bend += 0.22 * max(0, swing)
        case "side-step", "weight-shift":
            spread += 0.041 * abs(swing)
            bend += 0.092 * max(0, swing)
        case "mini-squat":
            reach += 0.89 * gesture(p, 0.016, 0.41, 0.49, 0.96)
            bend += 0.36 * follow
            palm -= s * 0.32 * follow
        case "sit-to-stand":
            spread = 0.126 - 0.028 * sit
            reach = -0.095 + 0.12 * sit + 0.88 * lean
            bend = 0.26 + 0.93 * sit - 0.53 * lean
            palm *= 1 - 0.94 * sit + 0.34 * lean
        case "seated-side-bend":
            spread += 0.206 * max(0, swing)
            bend += 0.24 * max(0, swing)
        case "seated-reach":
            reach += 1.45 * lift
            shoulder.z += 0.021 * lift
        case "seated-row":
            shoulder.z += 0.021 - 0.04 * rep
            // Clear the chair back on the pull, then return beside the ribs.
            spread += 0.31 * rep
            reach = 1.19 - 1.65 * rep
            // Keep the hands near the lower ribs as the elbows draw back.
            bend = 0.24 + 2.02 * rep + 0.29 * sin(.pi * rep)
        default:
            if !support.isHidden { spread += 0.047 + 0.067 * lift }
        }
        let plane = simd_quatf(angle: s * spread, axis: V(0, 0, 1))
        func direction(_ angle: Float) -> V { plane.act(V(0, -cos(angle), sin(angle))) }
        var upper = direction(reach), lower = direction(reach + bend)
        if id == "seated-reach" {
            let diagonal = simd_quatf(angle: s * 0.73, axis: V(0, 1, 0))
            upper = simd_normalize(diagonal.act(V(0, -cos(reach), sin(reach))) + V(s * 0.25 * (1 - lift), 0, 0))
            lower = simd_normalize(diagonal.act(V(0, -cos(reach + bend), sin(reach + bend))) + V(s * 0.13 * (1 - lift), 0, 0))
        }
        if id == "seated-row" {
            lower.x -= s * 0.135 * rep
            lower = simd_normalize(lower)
        }
        if id == "sit-to-stand" {
            lower.x -= s * 0.341 * (sit - lean)
            lower = simd_normalize(lower)
        }

        var wavePose: simd_quatf?
        if id == "welcome", s > 0 {
            // Establish the raise first. The wrist follows the elbow with a
            // short delay and a wider arc. This frame remains stable at vertical.
            let envelope = gesture(p, 0.17, 0.29, 0.58, 0.704)
            let beat = 10 * Float.pi * (p - 0.20)
            let arc = 0.27 * sin(beat) * envelope
            upper = simd_normalize(V(0.22 + 0.51 * salute, -0.96 + 0.37 * salute, 0.20 + 0.17 * salute))
            let liftAngle = -0.46 - 2.53 * salute
            let turn = simd_quatf(angle: -arc, axis: V(0, 0, 1))
            lower = (turn * simd_quatf(angle: liftAngle, axis: V(1, 0, 0))).act(V(0, -1, 0))
            let flutter = 0.145 * sin(beat - 0.43) * envelope
            wavePose = simd_quatf(angle: -arc - flutter, axis: V(0, 0, 1))
                * simd_quatf(angle: liftAngle - 0.074 * salute, axis: V(1, 0, 0))
                * simd_quatf(angle: 1.37 * (1 - salute), axis: V(0, 1, 0))
        }
        var elbow = shoulder + upper * 0.304
        var wrist = elbow + lower * 0.269
        var handDirection = lower
        let holdingSeat = id == "seated-march" || id == "knee-extension"
        if !support.isHidden && s < 0 {
            wrist = V(-0.462, 1.062, 0.20)
            elbow = hinge(shoulder, wrist, V(-0.4, -0.4, -1), 0.304, 0.269)
            handDirection = V(0, -0.075, 1)
            palm = 0
        } else if holdingSeat {
            // Rest the thumb on the cushion with the fingers outside its edge.
            wrist = V(s * 0.299, 0.533, -0.274)
            elbow = hinge(shoulder, wrist, V(0.9 * s, 0, -0.68), 0.304, 0.269)
            handDirection = V(0, -1, 0.19)
            palm = s * .pi / 2
        }
        parts[side + "Shoulder"]?.simdPosition = shoulder
        poseLimb(side, shoulder, elbow, wrist, arm: true)
        let hand = parts[side + "Hand"]!
        hand.simdPosition = wrist
        let aim = simd_quatf(from: V(0, -1, 0), to: simd_normalize(handDirection))
        hand.simdOrientation = wavePose ?? (aim * simd_quatf(angle: palm, axis: V(0, 1, 0)))
        let fingers = parts[side + "Fingers"]!
        let wave: Float = s > 0 ? salute : 0
        if holdingSeat { fingers.simdEulerAngles.x = 0.21 }
        else if !support.isHidden && s < 0 { fingers.simdEulerAngles.x = 0.52 }
        else { fingers.simdEulerAngles.x = id == "bicep-curl" ? 0.36 + 0.27 * rep : 0.15 - 0.16 * wave }
        for (i, finger) in fingers.childNodes.enumerated() {
            finger.simdEulerAngles.z = s * (Float(i) - 1.5) * (0.018 + 0.10 * wave)
        }
    }
}
