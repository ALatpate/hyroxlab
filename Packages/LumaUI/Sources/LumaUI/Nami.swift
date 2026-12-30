import SwiftUI
import LumaCore
import LumaKit
import SpriteKit

// Nami, the creature that lives in the painted scenes. It says nothing and shows no figure. What it does is
// `PetLife`'s to choose; this draws it, with the visitors it watches and chases, and passes on a hand.

/// Its pictures, and its visitors', read once from the package's own bundle.
@MainActor
enum NamiArt {
    private static var kept: [String: SKTexture] = [:]
    private static let folder: URL? = LumaFiles.folder("Fox")

    private static func read(_ file: String) -> UIImage? {
        guard let url = folder?.appendingPathComponent(file + ".webp"), let data = try? Data(contentsOf: url), let raw = UIImage(data: data) else { return nil }
        return raw.preparingForDisplay() ?? raw
    }

    static func image(_ name: String) -> UIImage? { read("fox-" + name) }

    private static func texture(file: String) -> SKTexture? {
        if let t = kept[file] { return t }
        guard let image = read(file) else { return nil }
        let t = SKTexture(image: image)
        t.filteringMode = .linear
        t.usesMipmaps = true
        kept[file] = t
        return t
    }

    static func texture(_ name: String) -> SKTexture? { texture(file: "fox-" + (stands[name] ?? name)) }
    static func guest(_ name: String) -> SKTexture? { texture(file: "guest-" + name) }

    static let poses = ["sit", "wave", "run", "lift", "stretch", "sleep"]
    static let guests = PetVisitor.allCases.filter { $0 != .star }.map(\.rawValue) + ["foam"]
    static let blinks: Set<String> = ["sit", "wave", "run", "lift"]
    /// Acts that have no picture of their own, and the one that stands for each.
    static let stands = ["jump": "wave", "drink": "sit-glad", "heart": "sit-glad"]
    /// Drawn facing left, where the rest face the reader.
    static let leftward: Set<String> = ["run", "run-glad"]

    static let softSpot: SKTexture = {
        let s = CGSize(width: 96, height: 24)
        return SKTexture(image: UIGraphicsImageRenderer(size: s).image { ctx in
            let c = [UIColor(red: 0.02, green: 0.08, blue: 0.14, alpha: 0.75).cgColor, UIColor(red: 0.02, green: 0.08, blue: 0.14, alpha: 0).cgColor] as CFArray
            guard let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: c, locations: [0, 1]) else { return }
            ctx.cgContext.scaleBy(x: 1, y: 0.25)
            ctx.cgContext.drawRadialGradient(g, startCenter: CGPoint(x: 48, y: 48), startRadius: 0, endCenter: CGPoint(x: 48, y: 48), endRadius: 48, options: [])
        })
    }()
}

/// One visitor, drawn: a single picture of it, always facing right, made to move the way it would.
private final class GuestNode: SKNode {
    private let main = SKSpriteNode()
    let shadow = SKSpriteNode(texture: NamiArt.softSpot)
    /// How wide each is, close up.
    private static let widths: [PetVisitor: CGFloat] = [.momo: 34, .yume: 34, .zephy: 34, .sakura: 34, .oro: 36, .nova: 44, .hana: 40, .kiko: 42, .taro: 38, .pippa: 24,
                                                        .mochi: 42, .kai: 52, .pyra: 62, .astra: 66, .aeri: 64, .fruit: 12]
    let wide: CGFloat
    /// The wind as it meets it.
    private let blow = SKUniform(name: "u_blow", float: 0)

    init(_ g: PetGuest, _ clock: PaintedShader.Clock) {
        wide = GuestNode.widths[g.who] ?? 34
        super.init()
        addChild(main)
        if g.kind == .star {
            main.texture = PaintedScenery.lightSpot
            main.color = UIColor(red: 1, green: 0.91, blue: 0.62, alpha: 1); main.colorBlendFactor = 1
            main.size = CGSize(width: 74, height: 3.5)
        } else if let t = NamiArt.guest(g.who.rawValue) {
            main.texture = t
            main.size = CGSize(width: wide, height: wide * t.size().height / max(1, t.size().width))
        }
        if [.runner, .stroller, .bird].contains(g.kind) { main.anchorPoint = CGPoint(x: 0.5, y: 0.03) }
        if g.kind != .star, g.kind != .fruit { main.shader = PaintedShader.fur(clock, blow: blow) }
        shadow.isHidden = [.leaper, .star, .soarer].contains(g.kind)
    }

    required init?(coder: NSCoder) { nil }

    func draw(_ g: PetGuest, size: CGFloat, dt: Double, wind: Double) {
        let way = CGFloat(g.facing), t = g.age
        // Going fast is a wind of its own.
        blow.floatValue = Float(max(-1.2, min(1.2, wind - g.vx / 130)) * g.facing)
        var x: CGFloat = 1, y: CGFloat = 1, turn: CGFloat = 0
        switch g.kind {
        case .flutterer:
            // Shut and opened slowly at rest; a quick uneven beat in the air.
            let calm = g.mood == .resting || g.mood == .perched
            x = calm ? 0.86 + 0.14 * CGFloat(sin(t * 2.2)) : 0.74 + 0.26 * CGFloat(sin(t * (g.who == .zephy ? 34 : 19) + sin(t * 3)))
            y = 2 - x > 1.12 ? 1.06 : 1
            turn = max(-0.35, min(0.35, CGFloat(g.vy) / 80)) * -way + CGFloat(sin(t * 2.6)) * 0.07
        case .bird:
            if g.mood == .resting {
                let peck = sin(t * 3.1) > 0.8
                y = peck ? 0.92 : 1 + 0.02 * CGFloat(sin(t * 4)); turn = peck ? -0.22 * way : 0
            } else { y = 0.93 + 0.12 * CGFloat(sin(t * 17)); turn = CGFloat(sin(t * 3)) * 0.05 }
        case .runner:
            if g.mood == .resting { y = 1 + 0.02 * CGFloat(sin(t * 3)) } else {
                let beat = t * (g.mood == .fleeing ? 9.5 : 6.5)
                y = 0.94 + 0.12 * CGFloat(abs(sin(beat))); x = 2 - y
                turn = CGFloat(cos(beat * 2)) * 0.10 * way
            }
        case .stroller:
            y = 1 + 0.016 * CGFloat(sin(t * 2.4))
            if g.mood != .resting { turn = CGFloat(sin(t * 6)) * 0.05 }
        case .leaper: turn = CGFloat(atan2(g.vh, abs(g.vx) * 3.4)) * 0.62 * way
        case .soarer:
            y = 0.94 + 0.09 * CGFloat(sin(t * 5.2)); turn = CGFloat(g.vh / 13) * 0.12 * way
        case .fruit: main.zRotation -= CGFloat(g.vx * dt / 6)
        case .star:
            turn = CGFloat(atan2(-g.vy, g.vx))
        }
        main.xScale = size * x * (g.kind == .star || g.kind == .fruit ? 1 : way)
        main.yScale = size * y
        if g.kind != .fruit { main.zRotation = turn }
        switch g.kind {
        case .star: alpha = CGFloat(max(0, sin(min(1, t / 0.9) * .pi)))
        case .fruit: alpha = CGFloat(min(1, max(0, (26 - t) / 1.2)))
        case .leaper: alpha = 1
        default: alpha = CGFloat(min(1, t * 3))
        }
    }
}

final class NamiScene: SKScene {
    private var life: PetLife
    /// The picture itself. In the Lab it hangs behind the solid, and Nami in front of it in a scene of its own.
    private let scenery: PaintedScenery
    private let painted: Bool, inhabited: Bool
    /// Seconds the wind has been blowing for. Each scene starts at another moment of it.
    private var airTime = Double.random(in: 100...160)
    private let blow = SKUniform(name: "u_blow", float: 0)
    /// The height in the picture that the bottom of this view stands at.
    private let foot: CGFloat
    private var unit: CGFloat { size.width / 390 }

    private let holder = SKCropNode()
    private let body = SKNode()
    private let skin = SKSpriteNode()
    private let shadow = SKSpriteNode(texture: NamiArt.softSpot)
    private let foam = SKSpriteNode()
    /// Everything above the waterline.
    private let dry = SKSpriteNode(color: .white, size: CGSize(width: 200, height: 200))
    private var guests: [Int: GuestNode] = [:]
    /// The side of the square its pictures are drawn in, close up. The creature fills about four fifths.
    private let side: CGFloat = 62

    var hour: () -> Double = { LumaSky.hour() }
    /// Told how it is being treated.
    var felt: (PetTouch) -> Void = { _ in }
    /// A tap on the picture itself. True when the screen has a use of its own for it.
    var tapped: (PetSpot) -> Bool = { _ in false }
    var busy: () -> Bool = { false }
    private var strokedFor = 0.0
    private var metSession = false

    private var pose = ""
    private var clock = 0.0
    private var last: TimeInterval = 0
    private var stride = 0.0
    // Springs: how far it leans, how squashed it is, and how far it cranes to look up.
    private var lean: CGFloat = 0, leanSpeed: CGFloat = 0, leanTo: CGFloat = 0
    private var squash: CGFloat = 0, squashSpeed: CGFloat = 0
    private var crane: CGFloat = 0, tilt: CGFloat = 0, sunk: CGFloat = 0
    private var blinkIn = 2.0, blinkFor = 0.0
    private var glanceIn = 3.0, glance: CGFloat = 0
    private var shaking = 0.0

    // The hand.
    private var hand: CGPoint?
    private var onIt = false
    private var handAt = 0.0
    private var handMoved: CGFloat = 0
    private var throwSpeed = CGVector.zero
    private var lastStroke = 0.0
    private var held: [UIScrollView] = []

    init(kind: PaintedScene.Kind, top: CGFloat, foot: CGFloat, nature: PetNature, painted: Bool, inhabited: Bool) {
        self.painted = painted; self.inhabited = inhabited
        scenery = PaintedScenery(kind, foot: foot, top: top, built: painted)
        life = PetLife(field: kind.field, nature: nature, seed: UInt64(bitPattern: Int64(Date().timeIntervalSince1970 * 1000)))
        self.foot = foot
        super.init(size: CGSize(width: 390, height: 440))
        scaleMode = .resizeFill
        backgroundColor = .clear
        anchorPoint = .zero
    }

    required init?(coder: NSCoder) { nil }

    var nature: PetNature {
        get { life.nature }
        set { life.nature = newValue }
    }

    func set(_ kind: PaintedScene.Kind) {
        if painted { scenery.set(kind) }
        if case .sleep = kind { life.move(to: kind.field) }
    }
    func show(_ nami: Bool) {
        guard inhabited else { return }
        for n in [holder, shadow, foam] { n.isHidden = !nami }
        isEmpty = !nami
        if isEmpty { for n in guests.values { n.shadow.removeFromParent(); n.removeFromParent() }; guests = [:] }
    }
    private var isEmpty = false
    func stir(_ kind: PetThing.Kind) { life.stir(kind) }

    override func didMove(to view: SKView) {
        if painted, scenery.root.parent == nil { addChild(scenery.root) }
        scenery.root.setScale(unit)
        guard inhabited, holder.parent == nil else { return }
        skin.shader = PaintedShader.fur(scenery.clock, blow: blow)
        skin.size = CGSize(width: side, height: side)
        skin.anchorPoint = CGPoint(x: 0.5, y: 20.7 / 448)
        dry.anchorPoint = CGPoint(x: 0.5, y: 0)
        foam.texture = NamiArt.guest("foam")
        foam.size = CGSize(width: 50, height: 17)
        foam.alpha = 0
        body.addChild(skin)
        holder.addChild(body)
        addChild(shadow); addChild(holder); addChild(foam)
        wear("sit")
        draw(0)
    }

    private func place(_ s: PetSpot, up: Double = 0) -> CGPoint { CGPoint(x: CGFloat(s.x) * unit, y: (foot - CGFloat(s.y) + CGFloat(up)) * unit) }
    private func spot(_ p: CGPoint) -> PetSpot { PetSpot(Double(p.x / unit), Double(foot - p.y / unit)) }

    override func didChangeSize(_ oldSize: CGSize) { scenery.root.setScale(unit) }

    // MARK: How it looks

    private func wear(_ name: String) {
        guard name != pose, let t = NamiArt.texture(name) else { return }
        let first = pose.isEmpty
        pose = name
        skin.texture = t
        blinkFor = 0
        // A change of pose is a small jelly wobble, so it reads as the creature moving and not as a
        // picture being swapped.
        if !first { squashSpeed += 2.6 }
    }

    private func dress() {
        if life.isHeld || life.isFalling { wear("jump"); return }
        if life.isMoving { wear(life.isChasing && life.pace > 0.5 ? "run-glad" : "run"); return }
        switch life.act {
        case .sit, .wander, .explore, .swim: wear("sit")
        case .wave: wear("wave")
        case .hop: wear("jump")
        case .stretch: wear("stretch")
        case .lift: wear("lift")
        case .drink: wear("drink")
        case .sleep: wear("sleep")
        case .glad: wear("sit-glad")
        case .cuddle: wear("heart")
        }
    }

    // MARK: Every frame

    override func update(_ now: TimeInterval) {
        let dt = last == 0 ? 1.0 / 30 : min(0.06, now - last)
        last = now
        clock += dt
        airTime += dt
        let still = LumaMotion.reduced, here = inhabited && !isEmpty
        let tipped = still ? 0 : CGFloat(LumaTilt.shared.lean().x)
        scenery.step(airTime, dt, lean: tipped, someone: here && life.isMoving ? (life.at, life.facing) : nil)
        guard here else { return }
        let wind = still ? 0 : PaintedWind.at(airTime, x: life.at.x)
        let on = busy()
        life.step(dt, hour: hour(), busy: on, wind: wind, still: still)
        // Running makes a wind of its own, and so does being thrown.
        let rush = life.isHeld ? Double(throwSpeed.dx / unit) / 220 : dt > 0 ? life.stepped.x / dt / 120 : 0
        blow.floatValue += (Float(max(-1.3, min(1.3, wind - rush)) * life.facing * (pose.hasPrefix("run") ? -1 : 1)) - blow.floatValue) * Float(min(1, dt * 7))
        // It was there for a session: once for each.
        if on, !metSession { felt(.session) }
        metSession = on
        for e in life.happened() { react(e) }
        dress()
        if let hand, life.isHeld { follow(hand, dt) }
        glances(dt)
        blinks(dt)
        shaking = max(0, shaking - dt)
        if life.isMoving {
            let rate = 2.1 + 2.0 * life.pace, before = stride
            stride += dt * rate
            if stride.rounded(.down) != before.rounded(.down), !life.isWet { squashSpeed += 1.4 }
        }
        // Where it looks is where it leans: towards what has its eye, and up at what is overhead.
        var want = glance, up: CGFloat = 0
        if let g = life.gaze, !life.isMoving {
            want = max(-0.16, min(0.16, CGFloat(g.x - life.at.x) / 420))
            up = max(0, min(0.075, CGFloat(life.at.y - g.y - 40) / 1400))
        } else if life.isMoving { want = 0.07 * CGFloat(life.facing) }
        if !life.isHeld { leanTo = want }
        crane += (up - crane) * CGFloat(min(1, dt * 5))
        // Uphill it leans back, downhill it tips forward.
        let step = life.stepped, going = life.isMoving && (step.x != 0 || step.y != 0)
        let slope = going ? CGFloat(atan2(-step.y, max(0.4, abs(step.x)))) * 0.34 * CGFloat(life.facing) : 0
        tilt += (max(-0.42, min(0.42, slope)) - tilt) * CGFloat(min(1, dt * 7))
        // Springs, in small steps so that a slow frame cannot throw them.
        for _ in 0..<2 {
            let h = CGFloat(dt / 2)
            leanSpeed += ((leanTo - lean) * 95 - leanSpeed * 9) * h
            lean += leanSpeed * h
            squashSpeed += (-squash * 260 - squashSpeed * 13) * h
            squash += squashSpeed * h
        }
        lean = min(0.6, max(-0.6, lean)); squash = min(0.35, max(-0.35, squash))
        draw(dt)
        drawGuests(dt)
    }

    private func react(_ e: PetLife.Event) {
        switch e {
        case .splash(let s): splash(s)
        case .shake: shaking = 0.8; splash(life.at, drops: 5)
        case .pounce: squashSpeed -= 5; leanSpeed += 3 * CGFloat(life.facing)
        case .landed(let hit):
            squashSpeed += min(8, CGFloat(hit) / 38)
            if hit > 170 { if held.isEmpty { LumaHaptics.tap() }; dust() }
        // It pricks up, or shoots off.
        case .caughtEye: squashSpeed -= 3.2
        case .startled: squashSpeed += 4
        }
    }

    private func glances(_ dt: Double) {
        guard pose == "sit", life.gaze == nil, hand == nil else { glance = 0; return }
        glanceIn -= dt
        guard glanceIn <= 0 else { return }
        glanceIn = Double.random(in: 1.6...4.5) * (1.5 - life.pace)
        glance = [0, 0.09, -0.09, 0.05, -0.05].randomElement() ?? 0
    }

    private func blinks(_ dt: Double) {
        guard NamiArt.blinks.contains(pose) else { return }
        if blinkFor > 0 {
            blinkFor -= dt
            if blinkFor <= 0, let t = NamiArt.texture(pose) { skin.texture = t }
            return
        }
        blinkIn -= dt
        guard blinkIn <= 0 else { return }
        // Sometimes twice in a row.
        blinkIn = Double.random(in: 0...1) < 0.22 ? 0.16 : Double.random(in: 1.8...5.5)
        blinkFor = 0.13
        if let t = NamiArt.texture(pose + "-blink") { skin.texture = t }
    }

    /// Puts it where it is and bends it: a breath that fills the middle, a lean that grows with height,
    /// and the squash of whatever just happened to it.
    private func draw(_ dt: Double) {
        let asleep = pose == "sleep", still = LumaMotion.reduced
        let big = CGFloat(life.field.size(life.at.y)) * unit
        let rate = asleep ? 0.21 : pose == "lift" ? 0.8 : 0.36
        let breath = still ? 0 : CGFloat(sin(clock * rate * 2 * .pi)) * (asleep ? 0.030 : 0.017)
        // On land it bounds along; in the water it bobs, and only what is above the surface shows.
        let bound: CGFloat = life.isMoving && !life.isWet && life.high <= 0 ? abs(sin(stride * .pi)) * CGFloat(3 + 6 * life.pace) : 0
        let bob: CGFloat = life.isWet && !still ? CGFloat(sin(clock * 2.1)) * 1.6 : 0
        let deep: CGFloat = life.isWet && life.high <= 0 && !life.isHeld ? (asleep ? 0.12 : pose.hasPrefix("run") ? 0.30 : 0.24) : 0
        sunk += (deep - sunk) * CGFloat(min(1, dt * 8 + (dt == 0 ? 1 : 0)))
        var at = place(life.at, up: life.high)
        at.y += (bound + bob) * big
        holder.position = at
        holder.zPosition = CGFloat(life.at.y)
        body.setScale(big)
        body.position = CGPoint(x: 0, y: -sunk * side * big)
        if sunk > 0.02 {
            dry.position = CGPoint(x: 0, y: 1)
            if holder.maskNode == nil { holder.maskNode = dry }
        } else if holder.maskNode != nil { holder.maskNode = nil }
        foam.position = CGPoint(x: at.x, y: at.y + 1)
        foam.zPosition = holder.zPosition + 0.5
        foam.setScale(big * (1 + 0.05 * CGFloat(sin(clock * 3))))
        foam.alpha = min(1, sunk * 7)

        let facing = CGFloat(life.facing), way = NamiArt.leftward.contains(pose) ? -facing : facing
        skin.xScale = way
        // Working at the dumbbell and drinking have a rhythm of their own.
        let rhythm: CGFloat = still ? 0 : pose == "lift" ? CGFloat(sin(clock * 5.2)) * 0.035 : life.act == .drink ? CGFloat(sin(clock * 7)) * 0.012 : pose == "wave" ? CGFloat(sin(clock * 11)) * 0.02 : 0
        var sway: CGFloat = still ? 0 : pose == "wave" || pose == "heart" || pose == "sit-glad" ? CGFloat(sin(clock * 3.6)) * 0.05 : 0
        if shaking > 0 { sway += CGFloat(sin(clock * 46)) * 0.16 * CGFloat(shaking) }
        let tall = 1 + breath - squash + rhythm + crane, wide = 1 - breath * 0.4 + squash * 0.75 - rhythm * 0.5 - crane * 0.4
        let bend = (lean + sway) * way
        var to: [SIMD2<Float>] = []
        for r in 0...4 {
            let v = CGFloat(r) / 4
            for c in 0...3 {
                let u = CGFloat(c) / 3
                // The belly takes most of the breath; the feet stay where they are.
                let belly = sin(min(1, v * 1.35) * .pi) * breath * 0.9
                let nx = 0.5 + (u - 0.5) * (wide + belly) + bend * v * v
                let foot: CGFloat = 0.0462
                let ny = foot + (v - foot) * tall - abs(bend) * v * v * 0.25
                to.append(SIMD2(Float(nx), Float(ny)))
            }
        }
        skin.warpGeometry = SKWarpGeometryGrid(columns: 3, rows: 4, sourcePositions: NamiScene.rest, destinationPositions: to)
        skin.zRotation = life.isHeld || life.isFalling ? -lean * 0.5 : tilt
        let up = min(1, CGFloat(life.high) / 70)
        shadow.position = place(life.at)
        shadow.zPosition = holder.zPosition - 0.5
        shadow.size = CGSize(width: side * 0.72 * big * (1 - up * 0.5) * (1 + squash * 0.5), height: 9 * big)
        shadow.alpha = life.isWet ? 0 : 0.5 * (1 - up * 0.75)
    }

    private static let rest: [SIMD2<Float>] = (0...4).flatMap { r in (0...3).map { SIMD2(Float($0) / 3, Float(r) / 4) } }

    private func drawGuests(_ dt: Double) {
        var here = Set<Int>()
        for g in life.guests {
            here.insert(g.id)
            let n: GuestNode
            if let old = guests[g.id] { n = old } else {
                n = GuestNode(g, scenery.clock)
                guests[g.id] = n
                addChild(n); addChild(n.shadow)
            }
            let big = CGFloat(g.kind == .star ? 1 : g.kind == .soarer ? 0.8 : life.field.size(g.at.y)) * unit
            n.position = place(g.at, up: g.high)
            // The great ones pass behind everything on the ground.
            n.zPosition = g.kind == .soarer || g.kind == .star ? 5 : CGFloat(g.at.y) + (g.mood == .perched ? 1 : 0)
            n.draw(g, size: big, dt: dt, wind: LumaMotion.reduced ? 0 : PaintedWind.at(airTime, x: g.at.x))
            let up = min(1, CGFloat(g.high) / 120)
            n.shadow.position = place(g.at)
            n.shadow.zPosition = n.zPosition - 0.6
            n.shadow.size = CGSize(width: n.wide * 0.7 * big * (1 - up * 0.4), height: 5 * big)
            n.shadow.alpha = g.mood == .perched || life.field.isWet(g.at) ? 0 : 0.42 * (1 - up * 0.8) * n.alpha
        }
        for (id, n) in guests where !here.contains(id) {
            n.shadow.removeFromParent()
            n.removeFromParent()
            guests[id] = nil
        }
    }

    // MARK: Water and dust

    private func bead(_ r: CGFloat, _ at: CGPoint, _ z: CGFloat) -> SKShapeNode {
        let p = SKShapeNode(circleOfRadius: r)
        p.fillColor = UIColor(red: 0.98, green: 0.96, blue: 0.90, alpha: 1)
        p.strokeColor = UIColor(red: 0.08, green: 0.15, blue: 0.25, alpha: 1)
        p.lineWidth = 0.6
        p.position = at
        p.zPosition = z
        return p
    }

    /// Beads of foam thrown up, the way the printed sea throws them.
    private func splash(_ s: PetSpot, drops: Int = 9) {
        guard !LumaMotion.reduced else { return }
        let big = CGFloat(life.field.size(s.y)) * unit, at = place(s)
        for i in 0..<drops {
            let a = CGFloat(i) / CGFloat(max(1, drops - 1)) * 2 - 1
            let p = bead(CGFloat.random(in: 1.1...2.6) * big, CGPoint(x: at.x + a * 9 * big, y: at.y + 3 * big), CGFloat(s.y) + 2)
            addChild(p)
            let up = CGFloat.random(in: 9...22) * big * (1.2 - abs(a) * 0.6), out = a * CGFloat.random(in: 8...18) * big
            let rise = SKAction.moveBy(x: out * 0.5, y: up, duration: 0.22), drop = SKAction.moveBy(x: out * 0.5, y: -up * 1.25, duration: 0.30)
            rise.timingMode = .easeOut; drop.timingMode = .easeIn
            p.run(.sequence([rise, drop, .fadeOut(withDuration: 0.08), .removeFromParent()]))
        }
    }

    /// A little puff where it came down.
    private func dust() {
        guard !LumaMotion.reduced, !life.isWet else { return }
        let big = CGFloat(life.field.size(life.at.y)) * unit, at = place(life.at)
        for i in 0..<6 {
            let p = SKShapeNode(circleOfRadius: CGFloat.random(in: 0.9...2) * big)
            p.fillColor = UIColor(red: 0.93, green: 0.88, blue: 0.68, alpha: 0.8)
            p.strokeColor = .clear
            p.position = CGPoint(x: at.x + CGFloat(i - 3) * 5 * big, y: at.y + 2)
            p.zPosition = CGFloat(life.at.y) + 1
            addChild(p)
            let away = SKAction.group([.moveBy(x: CGFloat(i * 2 - 5) * 4 * big, y: CGFloat.random(in: 3...9) * big, duration: 0.45), .fadeOut(withDuration: 0.45), .scale(to: 0.4, duration: 0.45)])
            away.timingMode = .easeOut
            p.run(.sequence([away, .removeFromParent()]))
        }
    }

    /// Where the picture was tapped: a ring of gold, which is what Nami comes to look at.
    private func ring(_ p: CGPoint) {
        let r = SKShapeNode(circleOfRadius: 7)
        r.strokeColor = UIColor(Luma.volt)
        r.lineWidth = 2
        r.fillColor = .clear
        r.position = p
        r.zPosition = 900
        addChild(r)
        r.run(.sequence([.group([.scale(to: 2.4, duration: 0.45), .fadeOut(withDuration: 0.45)]), .removeFromParent()]))
    }

    // MARK: The hand

    /// Whether a point of the view is on the creature. It is smaller than a fingertip, so the place that
    /// answers is a little larger than it is.
    func isOn(_ p: CGPoint) -> Bool {
        guard inhabited, !isEmpty else { return false }
        let at = holder.position, big = CGFloat(life.field.size(life.at.y)) * unit
        return abs(p.x - at.x) < max(22, 26 * big) && p.y > at.y - 10 && p.y < at.y + max(38, 54 * big)
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let t = touches.first, hand == nil else { return }
        let p = t.location(in: self)
        hand = p
        onIt = isOn(p)
        handAt = clock
        handMoved = 0
        lastStroke = clock
        guard onIt else { return }
        squashSpeed += 1.6
        // A hand on Nami is not a hand on the page.
        var v: UIView? = view
        while let up = v?.superview {
            if let s = up as? UIScrollView, s.isScrollEnabled { s.isScrollEnabled = false; held.append(s) }
            v = up
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let t = touches.first, let from = hand else { return }
        let p = t.location(in: self), far = hypot(p.x - from.x, p.y - from.y)
        handMoved += far
        hand = p
        guard onIt, !life.isHeld else { return }
        // Held for a moment and then moved, or pulled well up: it is lifted. Rubbed: it is stroked.
        if (clock - handAt > 0.28 && handMoved < 14 + far) || p.y > holder.position.y + 72 {
            throwSpeed = .zero
            life.carry(to: life.at)
            LumaHaptics.select()
            return
        }
        guard handMoved > 10 else { return }
        leanTo = min(0.22, max(-0.22, (p.x - holder.position.x) / 88))
        let long = min(0.2, clock - lastStroke)
        lastStroke = clock
        strokedFor += long
        if life.stroke(long) { LumaHaptics.select() }
    }

    private func follow(_ h: CGPoint, _ dt: Double) {
        let was = holder.position
        // It hangs from the hand by the scruff.
        let want = CGPoint(x: h.x, y: h.y - side * 0.62 * unit), k = CGFloat(min(1, dt * 16))
        let next = CGPoint(x: was.x + (want.x - was.x) * k, y: max(0, was.y + (want.y - was.y) * k))
        throwSpeed = CGVector(dx: throwSpeed.dx * 0.6 + (next.x - was.x) / CGFloat(dt) * 0.4, dy: throwSpeed.dy * 0.6 + (next.y - was.y) / CGFloat(dt) * 0.4)
        life.carry(to: spot(next))
        leanTo = min(0.4, max(-0.4, -throwSpeed.dx / 900)) + CGFloat(sin(clock * 5)) * 0.04
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) { letGo(tap: true) }
    /// The page was scrolled from here.
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { letGo(tap: false) }

    func letGo(tap: Bool) {
        for s in held { s.isScrollEnabled = true }
        held = []
        guard let p = hand else { return }
        hand = nil
        defer { onIt = false; strokedFor = 0 }
        if life.isHeld {
            felt(life.drop(across: Double(throwSpeed.dx / unit), up: Double(throwSpeed.dy / unit)))
        } else if tap, handMoved < 10, onIt {
            LumaHaptics.tap()
            felt(life.poke(at: clock))
        } else if tap, handMoved < 10, clock - handAt < 0.6 {
            let s = spot(p)
            guard !tapped(s), inhabited, !isEmpty else { return }
            ring(p)
            life.call(to: s)
        }
        if strokedFor > 0.4 { felt(.stroke(strokedFor)) }
    }
}

// MARK: - On the screen

private final class NamiSKView: SKView {
    /// Whether taps beside the creature are the picture's too. In the Lab they belong to the solid.
    var wide = true

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        guard bounds.contains(point), let scene = scene as? NamiScene else { return false }
        // The last of it is under the cut of the paper.
        return wide ? point.y < bounds.height - 24 : scene.isOn(convert(point, to: scene))
    }
}

/// Nami and its visitors, over a picture as wide as this view. `foot` is the height in the picture that the
/// view's bottom edge stands at.
struct NamiField: UIViewRepresentable {
    let kind: PaintedScene.Kind
    /// The heights in the picture that its top and bottom edges stand at.
    let top: CGFloat, foot: CGFloat
    let running: Bool
    /// Whether it draws the picture, and whether Nami and the others are in it.
    var painted = true, inhabited = true
    /// Nami can be sent away.
    var present = true
    var wide = true
    let nature: PetNature
    let busy: () -> Bool
    let felt: (PetTouch) -> Void
    var tapped: (PetSpot) -> Bool = { _ in false }

    final class Memory { var amount: Double? }
    func makeCoordinator() -> Memory { Memory() }

    func makeUIView(context: Context) -> SKView {
        let v = NamiSKView(frame: .zero)
        v.wide = wide
        v.allowsTransparency = true
        v.backgroundColor = .clear
        v.isOpaque = false
        v.preferredFramesPerSecond = 60
        v.ignoresSiblingOrder = true
        v.isMultipleTouchEnabled = false
        v.clipsToBounds = true
        v.isUserInteractionEnabled = inhabited
        let scene = NamiScene(kind: kind, top: top, foot: foot, nature: nature, painted: painted, inhabited: inhabited)
        scene.busy = busy
        scene.felt = felt
        scene.tapped = tapped
        v.presentScene(scene)
        v.isAccessibilityElement = inhabited
        v.accessibilityLabel = "Nami, the small fox that lives here"
        v.accessibilityTraits = .image
        return v
    }

    func updateUIView(_ v: SKView, context: Context) {
        guard let scene = v.scene as? NamiScene else { return }
        scene.nature = nature
        scene.tapped = tapped
        scene.set(kind)
        scene.show(present)
        if v.isPaused == running { v.isPaused = !running }
        // Only a change worth looking up for: a day's strain creeps up all the time.
        guard let (about, amount) = kind.news else { return }
        let before = context.coordinator.amount ?? amount
        if amount > before + 0.03 { scene.stir(about); context.coordinator.amount = amount } else { context.coordinator.amount = min(before, amount) }
    }

    static func dismantleUIView(_ v: SKView, coordinator: Memory) {
        (v.scene as? NamiScene)?.letGo(tap: false)
        v.isPaused = true
        v.presentScene(nil)
    }
}

/// Development only: every pose and every visitor, to check the cutting-out.
struct DevNamiSheet: View {
    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 4), spacing: 14) {
            ForEach(NamiArt.poses + ["sit-blink", "sit-glad", "run-glad"], id: \.self) { n in cell(n, NamiArt.image(n)) }
            ForEach(NamiArt.guests, id: \.self) { n in cell(n, NamiArt.guest(n).map { UIImage(cgImage: $0.cgImage()) }) }
        }
        .padding(.horizontal, 16)
    }

    private func cell(_ name: String, _ image: UIImage?) -> some View {
        VStack(spacing: 2) {
            if let image { Image(uiImage: image).resizable().scaledToFit().frame(height: 70) } else { Text("missing") }
            Text(name).font(LumaFont.label(10)).foregroundStyle(Luma.mist)
        }
    }
}
