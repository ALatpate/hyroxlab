import SwiftUI
import LumaCore
import LumaKit
import SceneKit
import CoreMotion

/// A colour as the 3D corners carry it: linear light, not the sRGB a screen colour is written in.
func lumaLight(_ hex: UInt32, _ gain: Float = 1, alpha: Float = 1) -> SIMD4<Float> {
    func one(_ v: UInt32) -> Float {
        let c = Float(v & 0xFF) / 255
        return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
    }
    return SIMD4<Float>(one(hex >> 16) * gain, one(hex >> 8) * gain, one(hex) * gain, alpha)
}

func lumaBlend(_ a: SIMD4<Float>, _ b: SIMD4<Float>, _ t: Float) -> SIMD4<Float> { a + (b - a) * min(1, max(0, t)) }

/// A scale of colours from 0 to 1.
func lumaScale(_ stops: [SIMD4<Float>], _ t: Double) -> SIMD4<Float> {
    guard let first = stops.first, stops.count > 1, t.isFinite else { return stops.first ?? SIMD4(1, 1, 1, 1) }
    let x = min(0.99999, max(0, t)) * Double(stops.count - 1)
    let i = LNum.int(x)
    return i < 0 ? first : lumaBlend(stops[i], stops[i + 1], Float(x - Double(i)))
}

enum LumaPaint {
    /// Low to high heart rate, and little to much of anything else that is an effort.
    static let effort: [SIMD4<Float>] = [lumaLight(0x1F5796), lumaLight(0x4F97C8), lumaLight(0xCFE2DC), lumaLight(0xE6B852), lumaLight(0xE0703A), lumaLight(0xC23A28)]
    /// Low to high recovery, on the same cut-offs as the ring.
    static func recovery(_ score: Double) -> SIMD4<Float> {
        let coral = lumaLight(0xD9513F), amber = lumaLight(0xE6B852), volt = lumaLight(0x7DB857)
        if score < 34 { return lumaBlend(coral, amber, Float(max(0, score - 22) / 24)) }
        if score < 67 { return lumaBlend(amber, volt, Float(max(0, score - 52) / 30)) }
        return volt
    }
    /// The one colour the score has everywhere else.
    static func recoveryBand(_ score: Double) -> SIMD4<Float> { score >= 67 ? lumaLight(0x7DB857) : score >= 34 ? lumaLight(0xE6B852) : lumaLight(0xD9513F) }
    static let sleep = lumaLight(0x5C86DC)
    static let ground = lumaLight(0x3D6BA6, 0.45)
}

extension LMesh {
    /// The solid as SceneKit draws it: lit by the scene, in the colours its corners carry. `glow` is
    /// how much of its own colour it gives off whatever the light; `lines` how dark the contour lines are
    /// that run round it at every height, as on a printed wave.
    func node(glow: Double = 0.18, shine: Double = 0.35, alpha: Double = 1, twoSided: Bool = false, rim: Double = 0, lines: Double = 0.34) -> SCNNode {
        guard !isEmpty else { return SCNNode() }
        let v = positions.map { SCNVector3($0.x, $0.y, $0.z) }
        let n = normals.map { SCNVector3($0.x, $0.y, $0.z) }
        let packed = colors.withUnsafeBufferPointer { Data(buffer: $0) }
        let paint = SCNGeometrySource(data: packed, semantic: .color, vectorCount: colors.count, usesFloatComponents: true, componentsPerVector: 4,
                                      bytesPerComponent: MemoryLayout<Float>.size, dataOffset: 0, dataStride: MemoryLayout<SIMD4<Float>>.stride)
        let geometry = SCNGeometry(sources: [SCNGeometrySource(vertices: v), SCNGeometrySource(normals: n), paint],
                                   elements: [SCNGeometryElement(indices: indices, primitiveType: .triangles)])
        let m = SCNMaterial()
        m.lightingModel = .blinn
        m.diffuse.contents = UIColor.white
        m.specular.contents = UIColor(white: shine, alpha: 1)
        m.shininess = 0.35
        m.isDoubleSided = twoSided
        // The corner colours multiply the diffuse colour. The first line gives some of that back as light
        // of its own; the second lights the edges that turn away, as glass does; the rest draw the contours.
        m.shaderModifiers = [.fragment: """
        float edge = pow(1.0 - saturate(abs(dot(_surface.normal, _surface.view))), 2.4);
        _output.color.rgb += _surface.diffuse.rgb * \(String(format: "%.3f", glow));
        _output.color.rgb += _surface.diffuse.rgb * edge * \(String(format: "%.3f", rim));
        float rise = (scn_node.inverseModelViewTransform * float4(_surface.position, 1.0)).y * 11.0;
        float near = abs(fract(rise) - 0.5) * 2.0;
        float drawn = 1.0 - smoothstep(0.0, max(0.16, fwidth(rise) * 2.4), near);
        _output.color.rgb *= 1.0 - drawn * \(String(format: "%.3f", alpha < 1 ? 0 : lines)) * (1.0 - smoothstep(0.35, 0.9, fwidth(rise)));
        """]
        if alpha < 1 {
            m.transparency = CGFloat(alpha)
            m.blendMode = .alpha
            m.writesToDepthBuffer = false
        }
        geometry.materials = [m]
        return SCNNode(geometry: geometry)
    }
}

/// A small ball of light, for a point that matters.
func lumaBead(_ color: UIColor, radius: CGFloat, halo: CGFloat = 0) -> SCNNode {
    let ball = SCNSphere(radius: radius)
    ball.segmentCount = 24
    let m = SCNMaterial()
    m.lightingModel = .constant
    m.diffuse.contents = color
    ball.materials = [m]
    let node = SCNNode(geometry: ball)
    if halo > 0 {
        let size = radius * 2 * halo
        let plane = SCNPlane(width: size, height: size)
        let h = SCNMaterial()
        h.lightingModel = .constant
        h.diffuse.contents = LumaStageArt.halo
        h.multiply.contents = color
        h.blendMode = .alpha
        h.writesToDepthBuffer = false
        plane.materials = [h]
        let glow = SCNNode(geometry: plane)
        glow.constraints = [SCNBillboardConstraint()]
        node.addChildNode(glow)
    }
    return node
}

/// Pictures the solids share, drawn once.
enum LumaStageArt {
    static let halo: UIImage = {
        let size = CGSize(width: 128, height: 128)
        let format = UIGraphicsImageRendererFormat()
        format.opaque = false
        return UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            // Light by how solid it is, not by adding: the stage has nothing behind it to add to.
            let colors = [UIColor(white: 1, alpha: 0.85).cgColor, UIColor(white: 1, alpha: 0.24).cgColor, UIColor(white: 1, alpha: 0).cgColor] as CFArray
            if let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 0.32, 1]) {
                let c = CGPoint(x: 64, y: 64)
                ctx.cgContext.drawRadialGradient(g, startCenter: c, startRadius: 0, endCenter: c, endRadius: 64, options: [])
            }
        }
    }()
}

/// How the phone is held, for the solids to lean with. It runs only while one of them is on screen.
@MainActor
final class LumaTilt {
    static let shared = LumaTilt()
    private let motion = CMMotionManager()
    private var watchers = 0
    private var rest: (x: Double, y: Double)?

    func begin() {
        watchers += 1
        guard watchers == 1, motion.isDeviceMotionAvailable else { return }
        motion.deviceMotionUpdateInterval = 1.0 / 30
        motion.startDeviceMotionUpdates()
    }

    func end() {
        watchers = max(0, watchers - 1)
        guard watchers == 0 else { return }
        motion.stopDeviceMotionUpdates()
        rest = nil
    }

    /// How far the phone leans from how it has lately been held, each way, -1 to 1.
    func lean() -> (x: Float, y: Float) {
        guard let g = motion.deviceMotion?.gravity else { return (0, 0) }
        let last = rest ?? (g.x, g.y)
        // The resting hold follows slowly, so a phone read lying down is not leaning for ever.
        let next = (x: last.x + (g.x - last.x) * 0.012, y: last.y + (g.y - last.y) * 0.012)
        rest = next
        return (Float(max(-1, min(1, (g.x - next.x) * 2))), Float(max(-1, min(1, (g.y - next.y) * 2))))
    }
}

/// How a solid is looked at.
struct LumaView3D: Equatable {
    /// Radians round from the front, and up from the side.
    var turn: Float = 0
    var height: Float = 0.6
    var distance: Float = 5
    var lookAt = SIMD3<Float>(0, 0, 0)
    var fieldOfView: CGFloat = 34
    /// Turns by itself, radians a second; or sways to and fro by this much when it should keep its face
    /// to the reader.
    var spin: Float = 0
    var sway: Float = 0.10
    /// How far it can be turned either way by hand; nil for all the way round.
    var reach: Float?
}

/// A solid on the screen. It is turned with a sideways drag, so the page still scrolls under a finger
/// that moves up or down; it leans a little with the phone, and rests when it is out of sight. Under
/// Reduce Motion it is still until it is turned by hand.
struct LumaStage: UIViewRepresentable {
    /// The solid is built again when this changes.
    let id: AnyHashable
    var view = LumaView3D()
    /// Where it should turn to; changing it turns the solid there.
    var face: Float?
    /// Told how far the solid has been turned by hand, as it turns.
    var onTurn: ((Float) -> Void)?
    var onRelease: (() -> Void)?
    /// Told where the solid was tapped.
    var onTap: ((SCNHitTestResult) -> Void)?
    /// Moves parts of the solid without building it again; called whenever the screen changes.
    var pose: ((SCNNode) -> Void)?
    let build: () -> SCNNode

    func makeUIView(context: Context) -> LumaStageView {
        let v = LumaStageView()
        apply(v)
        return v
    }

    func updateUIView(_ v: LumaStageView, context: Context) { apply(v) }

    static func dismantleUIView(_ v: LumaStageView, coordinator: ()) { v.rest() }

    private func apply(_ v: LumaStageView) {
        v.onTurn = onTurn
        v.onRelease = onRelease
        v.onTap = onTap
        v.look(view)
        if v.shown != id {
            v.shown = id
            v.show(build())
        }
        if let pose { v.pose(pose) }
        if let face { v.turn(to: face) }
    }
}

final class LumaStageView: SCNView, UIGestureRecognizerDelegate {
    var shown: AnyHashable?
    var onTurn: ((Float) -> Void)?
    var onRelease: (() -> Void)?
    var onTap: ((SCNHitTestResult) -> Void)?

    private let pivot = SCNNode()
    private let eye = SCNNode()
    private let arm = SCNNode()
    private var how = LumaView3D()
    private var link: CADisplayLink?
    private var watching: Timer?
    private var tilting = false

    private var turned: Float = 0
    private var speed: Float = 0
    private var goal: Float?
    private var held = false
    private var from: Float = 0
    private var clock: Double = 0
    private var last: CFTimeInterval = 0
    private var leanX: Float = 0, leanY: Float = 0
    private var arrival: Float = 0

    init() {
        super.init(frame: .zero, options: nil)
        backgroundColor = .clear
        isOpaque = false
        antialiasingMode = .multisampling4X
        preferredFramesPerSecond = 30
        rendersContinuously = false
        let scene = SCNScene()
        scene.background.contents = UIColor.clear
        self.scene = scene
        scene.rootNode.addChildNode(pivot)

        let camera = SCNCamera()
        camera.zNear = 0.1
        camera.zFar = 60
        eye.camera = camera
        arm.addChildNode(eye)
        scene.rootNode.addChildNode(arm)
        pointOfView = eye

        // A high key light from the left, a cool fill from the right, and a rim from behind.
        func lamp(_ kind: SCNLight.LightType, _ color: UIColor, _ strength: CGFloat, _ angles: SCNVector3) {
            let n = SCNNode()
            let l = SCNLight()
            l.type = kind
            l.color = color
            l.intensity = strength
            n.light = l
            n.eulerAngles = angles
            scene.rootNode.addChildNode(n)
        }
        lamp(.ambient, UIColor(red: 0.80, green: 0.84, blue: 1, alpha: 1), 360, SCNVector3Zero)
        lamp(.directional, UIColor(red: 1, green: 0.94, blue: 0.82, alpha: 1), 820, SCNVector3(-0.95, -0.7, 0))
        lamp(.directional, UIColor(red: 0.55, green: 0.65, blue: 1, alpha: 1), 330, SCNVector3(-0.35, 1.25, 0))
        lamp(.directional, UIColor(red: 1, green: 0.86, blue: 0.6, alpha: 1), 420, SCNVector3(-0.4, 2.84, 0))

        let pan = UIPanGestureRecognizer(target: self, action: #selector(dragged))
        pan.delegate = self
        addGestureRecognizer(pan)
        addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tapped)))
        isAccessibilityElement = false
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not used") }

    // MARK: What is shown

    func show(_ node: SCNNode) {
        for old in pivot.childNodes { old.removeFromParentNode() }
        pivot.addChildNode(node)
        if arrival >= 1 || LumaMotion.reduced { arrival = 1 } else { arrival = 0 }
        place()
        setNeedsDisplay()
    }

    func pose(_ change: (SCNNode) -> Void) {
        SCNTransaction.begin()
        SCNTransaction.animationDuration = LumaMotion.reduced ? 0 : 0.25
        change(pivot)
        SCNTransaction.commit()
    }

    func look(_ v: LumaView3D) {
        guard v != how else { return }
        how = v
        eye.camera?.fieldOfView = v.fieldOfView
        place()
    }

    func turn(to angle: Float) {
        guard !held else { return }
        // The short way round.
        let gap = remainder(angle - turned, 2 * .pi)
        guard abs(gap) > 0.001 else { return }
        if LumaMotion.reduced {
            turned += gap
            place()
        } else {
            goal = turned + gap
        }
    }

    private func place() {
        let sway = held || LumaMotion.reduced || how.spin != 0 ? 0 : sin(Float(clock) * 0.55) * how.sway
        // It rises and turns into place the first time it is seen.
        let settle = 1 - pow(1 - min(1, arrival), 3)
        let yaw = how.turn + turned + sway + leanX * 0.16 - (1 - settle) * 0.9
        pivot.eulerAngles = SCNVector3(0, yaw, 0)
        pivot.scale = SCNVector3(1, 0.12 + 0.88 * settle, 1)
        let h = min(1.5, max(-0.2, how.height + leanY * 0.10))
        arm.position = SCNVector3(how.lookAt.x, how.lookAt.y, how.lookAt.z)
        arm.eulerAngles = SCNVector3(-h, 0, 0)
        eye.position = SCNVector3(0, 0, how.distance)
    }

    // MARK: Running and resting

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil { rest() } else { wake() }
    }

    private func wake() {
        guard watching == nil else { return }
        let t = Timer(timeInterval: 0.25, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.look() }
        }
        RunLoop.main.add(t, forMode: .common)
        watching = t
        look()
    }

    func rest() {
        watching?.invalidate()
        watching = nil
        stop()
    }

    /// Runs only while some of it can be seen.
    private func look() {
        guard let window, UIApplication.shared.applicationState == .active, !isHidden, bounds.width > 1,
              convert(bounds, to: window).intersects(window.bounds) else { return stop() }
        start()
    }

    private func start() {
        guard link == nil else { return }
        if !tilting, !LumaMotion.reduced { tilting = true; LumaTilt.shared.begin() }
        last = 0
        let l = CADisplayLink(target: self, selector: #selector(tick))
        l.preferredFrameRateRange = CAFrameRateRange(minimum: 24, maximum: 60, preferred: 30)
        l.add(to: .main, forMode: .common)
        link = l
    }

    private func stop() {
        link?.invalidate()
        link = nil
        if tilting { tilting = false; LumaTilt.shared.end() }
    }

    @objc private func tick(_ l: CADisplayLink) {
        let dt = Float(last == 0 ? 1.0 / 30 : min(0.1, l.timestamp - last))
        last = l.timestamp
        let still = LumaMotion.reduced
        if still, arrival >= 1, !held, abs(speed) < 0.01, goal == nil { return }
        clock += Double(dt)
        arrival = still ? 1 : min(1.0, arrival + dt / 1.1)
        if !held {
            if let g = goal {
                let step = (g - turned) * min(1, dt * 7)
                turned += step
                if abs(g - turned) < 0.002 { turned = g; goal = nil }
            } else if abs(speed) > 0.01 {
                turned += speed * dt
                speed *= pow(0.06, dt)
                keepInReach()
                onTurn?(turned)
                if abs(speed) <= 0.01 { speed = 0; onRelease?() }
            } else if how.spin != 0, !still {
                turned += how.spin * dt
            }
        }
        let lean = still ? (x: Float(0), y: Float(0)) : LumaTilt.shared.lean()
        leanX += (lean.x - leanX) * min(1, dt * 6)
        leanY += (lean.y - leanY) * min(1, dt * 6)
        place()
    }

    private func keepInReach() {
        guard let r = how.reach else { return }
        if turned > r { turned = r; speed = 0 }
        if turned < -r { turned = -r; speed = 0 }
    }

    // MARK: By hand

    override func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool {
        guard let pan = g as? UIPanGestureRecognizer else { return super.gestureRecognizerShouldBegin(g) }
        let v = pan.velocity(in: self)
        // The left edge belongs to the swipe back.
        return abs(v.x) > abs(v.y) * 1.2 && (pan.location(in: window).x > 24)
    }

    @objc private func dragged(_ g: UIPanGestureRecognizer) {
        let perPoint = Float(2.6 / max(120, bounds.width))
        switch g.state {
        case .began:
            held = true; goal = nil; speed = 0; from = turned
        case .changed:
            turned = from + Float(g.translation(in: self).x) * perPoint
            keepInReach()
            place()
            onTurn?(turned)
        case .ended, .cancelled, .failed:
            held = false
            speed = LumaMotion.reduced ? 0 : max(-6, min(6, Float(g.velocity(in: self).x) * perPoint))
            if abs(speed) <= 0.05 { speed = 0; onRelease?() }
        default: break
        }
    }

    @objc private func tapped(_ g: UITapGestureRecognizer) {
        guard let onTap else { return }
        let hits = hitTest(g.location(in: self), options: [.searchMode: SCNHitTestSearchMode.closest.rawValue])
        if let hit = hits.first { onTap(hit) }
    }
}
