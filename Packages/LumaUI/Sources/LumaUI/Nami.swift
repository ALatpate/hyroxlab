import SwiftUI
import LumaCore
import LumaKit
import SpriteKit

// Nami, the creature that lives in the painted scenes. It says nothing and shows no figure. What it does is
// `PetLife`'s to choose; this draws it, with the visitors it watches and chases, and passes on a hand.

/// What is drawn beside the animals.
@MainActor
enum NamiArt {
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

final class NamiScene: SKScene {
    private var life: PetLife
    /// The picture itself. In the Lab it hangs behind the solid, and Nami in front of it in a scene of its own.
    private let scenery: PaintedScenery
    private let painted: Bool, inhabited: Bool
    /// Seconds the wind has been blowing for. Each scene starts at another moment of it.
    private var airTime = Double.random(in: 100...160)
    /// The height in the picture that the bottom of this view stands at.
    private let foot: CGFloat
    private var unit: CGFloat { size.width / 390 }

    private let nami = CreatureNode("nami")
    private let foam = SKSpriteNode()
    private var animals: [Int: CreatureNode] = [:], things: [Int: ThingNode] = [:]
    private let grass: GrassNode
    /// Who stands where in the order of things once the grass has made room, and what goes through it.
    private var places: [(SKNode, CGFloat)] = [], treads: [MeadowTread] = []
    private var fingerWas: CGPoint?
    /// How dark it is, and in front of which water someone swims.
    private let dusk: Double, sea: CGFloat?

    var hour: () -> Double = { LumaSky.hour() }
    /// Told how it is being treated.
    var felt: (PetTouch) -> Void = { _ in }
    /// A tap on the picture itself. True when the screen has a use of its own for it.
    var tapped: (PetSpot) -> Bool = { _ in false }
    var busy: () -> Bool = { false }
    private var strokedFor = 0.0
    private var metSession = false

    private var clock = 0.0
    private var last: TimeInterval = 0
    private var shaking = 0.0
    /// How long it has been standing about: it sits down once it means to stay.
    private var idle = 0.0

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
        grass = GrassNode(kind.field.place, foot: foot)
        switch kind {
        case .today, .fuel: dusk = 0; sea = 702
        case .train: dusk = 0; sea = nil
        case .sleep: dusk = 0.5; sea = nil
        case .lab: dusk = 0.42; sea = nil
        }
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
        self.nami.isHidden = !nami
        foam.isHidden = !nami
        isEmpty = !nami
        if isEmpty { for n in animals.values { n.removeFromParent() }; for n in things.values { n.removeFromParent() }; animals = [:]; things = [:] }
    }
    private var isEmpty = false
    func stir(_ kind: PetThing.Kind) { life.stir(kind) }

    override func didMove(to view: SKView) {
        if painted, scenery.root.parent == nil { addChild(scenery.root) }
        scenery.root.setScale(unit)
        // In the Lab the animals have a scene of their own, and the grass is with them.
        if inhabited, grass.parent == nil { addChild(grass) }
        guard inhabited, nami.parent == nil else { return }
        foam.texture = PaintedArt.image("foam").map { SKTexture(image: $0) }
        foam.size = CGSize(width: 50, height: 17)
        foam.alpha = 0
        addChild(nami); addChild(foam)
        draw(0, wind: 0)
    }

    private func place(_ s: PetSpot, up: Double = 0) -> CGPoint { CGPoint(x: CGFloat(s.x) * unit, y: (foot - CGFloat(s.y) + CGFloat(up)) * unit) }
    private func spot(_ p: CGPoint) -> PetSpot { PetSpot(Double(p.x / unit), Double(foot - p.y / unit)) }

    override func didChangeSize(_ oldSize: CGSize) { scenery.root.setScale(unit) }

    // MARK: How it looks

    private var act: CreatureDrive.Act {
        if life.isHeld { return .held }
        if life.isFalling { return .fall }
        // Nose down, creeping up on someone.
        if life.isMoving { return life.isChasing && life.pace < 0.5 ? .sniff : .stand }
        if shaking > 0 { return .shake }
        if life.high > 0 { return .stand }
        switch life.act {
        case .sit, .wander, .explore, .swim, .hop: return idle < 0.9 ? .stand : .sit
        case .wave: return .wave
        case .stretch: return .stretch
        case .lift: return .lift
        case .drink: return .drink
        case .sleep: return .sleep
        case .glad: return .glad
        case .cuddle: return .hug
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
        places = []; treads = []
        defer { if inhabited { grow(dt, still) } }
        guard here else { return }
        let wind = still ? 0 : PaintedAir.at(airTime, x: life.at.x)
        let on = busy()
        life.sky = PaintedAir.look
        life.step(dt, hour: hour(), busy: on, wind: wind, still: still)
        // It was there for a session: once for each.
        if on, !metSession { felt(.session) }
        metSession = on
        for e in life.happened() { react(e) }
        if let hand, life.isHeld { follow(hand, dt) }
        shaking = max(0, shaking - dt)
        idle = life.isMoving || life.isHeld || life.isFalling || life.high > 0 ? 0 : idle + dt
        draw(dt, wind: wind)
        drawGuests(dt)
    }

    private func react(_ e: PetLife.Event) {
        switch e {
        case .splash(let s): splash(s)
        case .shake: shaking = 0.8; splash(life.at, drops: 5)
        case .landed(let hit): if hit > 170 { if held.isEmpty { LumaHaptics.tap() }; dust() }
        case .pounce, .caughtEye, .startled: break
        }
    }

    private func draw(_ dt: Double, wind: Double) {
        let k = life.field.size(life.at.y), own = k * nami.length
        var d = CreatureDrive()
        d.act = act
        d.heading = life.heading
        d.high = life.high / own
        d.pace = life.pace
        if life.act != .sleep, let s = life.sight { d.sight = (s.x / nami.length, s.up / nami.length, s.z / nami.length) }
        d.wind = wind
        d.afloat = life.afloat
        d.happy = max(0, (life.mind.warmth - 0.3) / 0.7)
        let wet = life.afloat > 0.5
        stand(nami, (wet ? sea : nil) ?? CGFloat(life.at.y))
        if life.high < 3, life.afloat < 0.3, !life.isHeld { treads.append(tread(life.at, life.heading, own, across: dt > 0 ? life.stepped.x / dt : 0)) }
        nami.show(d, spot: life.at, size: k, unit: unit, place: place(life.at), up: life.high, dusk: dusk, shade: wet ? 0 : 0.5, dt: dt, busy: life.isMoving || life.isHeld || life.isFalling || life.high > 0 || shaking > 0)
        // The water it lies in closes round it.
        let at = place(life.at), big = CGFloat(k) * unit
        foam.position = CGPoint(x: at.x, y: at.y - big)
        foam.zPosition = (wet ? sea : nil).map { $0 + 0.5 } ?? 0.5
        let lap: CGFloat = LumaMotion.reduced ? 0 : 0.05 * CGFloat(sin(clock * 3))
        foam.setScale(big * (1 + lap))
        foam.alpha += (CGFloat(life.afloat) * 0.9 - foam.alpha) * CGFloat(min(1, dt * 6))
    }

    /// Its place in the order of things: at once while there is no grass, and otherwise when the grass is cut there.
    private func stand(_ n: SKNode, _ z: CGFloat) { if grass.isUp, n.zPosition != 0 { places.append((n, z)) } else { n.zPosition = z } }

    /// What an animal does to the grass: it lies flat under it, along the way it faces.
    private func tread(_ at: PetSpot, _ heading: Double, _ own: Double, across: Double) -> MeadowTread {
        MeadowTread(at: at, wide: own * (0.42 + 0.32 * abs(sin(heading))), deep: own * 0.26, across: across)
    }

    private func grow(_ dt: Double, _ still: Bool) {
        // A finger goes through it as well.
        if let hand, !onIt {
            let s = spot(hand), was = fingerWas ?? hand
            treads.append(MeadowTread(at: s, wide: 17, deep: 10, across: dt > 0 ? Double((hand.x - was.x) / unit) / dt : 0, weight: 0.85))
            fingerWas = hand
        } else { fingerWas = nil }
        let now = airTime, places = places
        grass.frost = scenery.frost
        grass.grow(dt, wind: { still ? 0 : PaintedAir.at(now, x: $0) }, light: scenery.light, treads: still ? [] : treads, cuts: places.map { Double($0.1) }.filter { $0 < 600 }, unit: unit, still: still) {
            for (n, z) in places { n.zPosition = z }
        }
        // Drawn less often than they move, but never left without a place.
        for (n, z) in places where n.zPosition == 0 { n.zPosition = z }
    }

    private func drawGuests(_ dt: Double) {
        var here = Set<Int>()
        let still = LumaMotion.reduced
        for g in life.guests {
            here.insert(g.id)
            // The great ones pass behind everything on the ground.
            let aloft = g.kind == .soarer || g.kind == .star
            let z: CGFloat = aloft ? 5 : CGFloat(g.at.y) + (g.mood == .perched ? 1 : 0)
            let k: Double = g.kind == .star ? 1 : aloft ? 0.85 : life.field.size(g.at.y)
            guard g.hasBody else {
                let n = things[g.id] ?? ThingNode(g)
                if n.parent == nil { addChild(n); things[g.id] = n }
                n.position = place(g.at)
                if g.kind == .fruit { stand(n, z) } else { n.zPosition = z }
                n.draw(g, size: CGFloat(k) * unit, unit: unit, dt: dt)
                continue
            }
            let n = animals[g.id] ?? CreatureNode(g.who.rawValue)
            if n.parent == nil { addChild(n); animals[g.id] = n }
            let own = k * n.length, act = g.act
            if g.kind == .leaper || aloft { n.zPosition = g.kind == .leaper ? sea ?? z : z } else { stand(n, z) }
            if g.high < 3, !aloft, g.kind != .leaper, g.mood != .perched, !life.field.isWet(g.at) { treads.append(tread(g.at, g.heading, own, across: g.vx)) }
            var d = CreatureDrive()
            d.act = act
            d.heading = g.heading
            // Settled, it is not flying, however high it sits.
            d.high = act == .sit || act == .peck ? min(0.2, g.high / own) : max(act == .fly ? 0.4 : 0, g.high / own)
            d.pace = g.mood == .fleeing ? 1 : 0.4
            d.wind = still ? 0 : PaintedAir.at(airTime, x: g.at.x)
            // Now and then it looks at Nami, too.
            if act != .peck, act != .sniff, g.at.far(life.at) < 150, Int(g.age / 3 + Double(g.id)) % 2 == 0 {
                d.sight = ((life.at.x - g.at.x) / own, (life.high + 24 * life.field.size(life.at.y) - g.high) / own, (life.at.y - g.at.y) / PetField.lean / own)
            }
            let flat = g.kind == .leaper || g.kind == .soarer || g.mood == .perched || life.field.isWet(g.at)
            n.show(d, spot: g.at, size: k, unit: unit, place: place(g.at), up: g.high, dusk: dusk, shade: flat ? 0 : 0.42, dt: dt, busy: act != .sit)
            n.alpha = g.kind == .leaper ? 1 : CGFloat(min(1, g.age * 3))
        }
        for (id, n) in animals where !here.contains(id) { n.removeFromParent(); animals[id] = nil }
        for (id, n) in things where !here.contains(id) { n.removeFromParent(); things[id] = nil }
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
            let p = bead(CGFloat.random(in: 1.1...2.6) * big, CGPoint(x: at.x + a * 9 * big, y: at.y + 3 * big), life.field.isWet(s) ? sea.map { $0 + 1 } ?? CGFloat(s.y) + 2 : CGFloat(s.y) + 2)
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

    /// Where its feet are on the screen.
    private var shown: CGPoint { place(life.at, up: life.high) }

    /// Whether a point of the view is on the creature. It is smaller than a fingertip, so the place that
    /// answers is a little larger than it is.
    func isOn(_ p: CGPoint) -> Bool {
        guard inhabited, !isEmpty else { return false }
        let at = shown, big = CGFloat(life.field.size(life.at.y)) * unit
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
        if (clock - handAt > 0.28 && handMoved < 14 + far) || p.y > shown.y + 72 {
            throwSpeed = .zero
            life.carry(to: life.at)
            LumaHaptics.select()
            return
        }
        guard handMoved > 10 else { return }
        let long = min(0.2, clock - lastStroke)
        lastStroke = clock
        strokedFor += long
        if life.stroke(long) { LumaHaptics.select() }
    }

    private func follow(_ h: CGPoint, _ dt: Double) {
        let was = shown
        // It hangs from the hand by the scruff.
        let want = CGPoint(x: h.x, y: h.y - CGFloat(1.05 * nami.length * life.field.size(life.at.y)) * unit), k = CGFloat(min(1, dt * 16))
        let next = CGPoint(x: was.x + (want.x - was.x) * k, y: max(0, was.y + (want.y - was.y) * k))
        throwSpeed = CGVector(dx: throwSpeed.dx * 0.6 + (next.x - was.x) / CGFloat(dt) * 0.4, dy: throwSpeed.dy * 0.6 + (next.y - was.y) / CGFloat(dt) * 0.4)
        life.carry(to: spot(next))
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

/// Development only: every animal, and all that Nami does.
struct DevNamiSheet: View {
    private let acts: [CreatureDrive.Act] = [.stand, .sit, .wave, .stretch, .lift, .drink, .sleep, .glad, .hug]

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 3), spacing: 10) {
            ForEach(acts, id: \.self) { a in cell("\(a)", CreatureBodies.still("nami", a)) }
            ForEach(PetVisitor.allCases.filter { $0 != .fruit && $0 != .star }, id: \.self) { g in
                cell(g.rawValue, CreatureBodies.still(g.rawValue, [.leaper, .soarer, .flutterer].contains(g.kind) ? .fly : .sit))
            }
        }
        .padding(.horizontal, 16)
    }

    private func cell(_ name: String, _ image: CGImage?) -> some View {
        VStack(spacing: 2) {
            if let image { Image(decorative: image, scale: 2).resizable().scaledToFit().frame(height: 110) } else { Text("missing") }
            Text(name).font(LumaFont.label(10)).foregroundStyle(Luma.mist)
        }
    }
}
