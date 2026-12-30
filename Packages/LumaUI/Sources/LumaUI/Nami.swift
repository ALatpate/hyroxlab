import SwiftUI
import LumaCore
import LumaKit
import SpriteKit

// Nami, the creature that lives along the top of the tab bar. It says nothing and shows no figure. It
// breathes, blinks, wanders, naps, plays and answers a hand; what it does next is `PetMind`'s to choose.

/// Its pictures, read once from the package's own bundle.
@MainActor
enum NamiArt {
    private static var kept: [String: SKTexture] = [:]
    private static let folder: URL? = LumaFiles.folder("Fox")

    static func image(_ name: String) -> UIImage? {
        guard let url = folder?.appendingPathComponent("fox-\(name).webp"), let data = try? Data(contentsOf: url), let raw = UIImage(data: data) else { return nil }
        return raw.preparingForDisplay() ?? raw
    }

    static func texture(_ name: String) -> SKTexture? {
        let name = stands[name] ?? name
        if let t = kept[name] { return t }
        guard let image = image(name) else { return nil }
        let t = SKTexture(image: image)
        t.filteringMode = .linear
        t.usesMipmaps = true
        kept[name] = t
        return t
    }

    static let poses = ["sit", "wave", "run", "lift", "stretch", "sleep"]
    static let blinks: Set<String> = ["sit", "wave", "run", "lift"]
    /// Acts that have no picture of their own, and the one that stands for each.
    static let stands = ["jump": "wave", "drink": "sit-glad", "heart": "sit-glad"]
    /// Drawn facing left, where the rest face the reader.
    static let leftward: Set<String> = ["run", "run-glad"]
}

final class NamiScene: SKScene {
    private let body = SKNode()
    private let skin = SKSpriteNode()
    private let shadow = SKSpriteNode()
    /// The side of the square its pictures are drawn in. The creature itself fills about four fifths.
    private let side: CGFloat = 96 * NamiScene.scale
    private let ground: CGFloat = 3
    /// Its size against the one its movements were first drawn for. How high it bounds and how fast it
    /// goes shrink with it, so that it still moves like itself.
    private static let scale: CGFloat = 0.54
    private var k: CGFloat { NamiScene.scale }

    private var mind = PetMind(seed: UInt64(bitPattern: Int64(Date().timeIntervalSince1970 * 1000)))
    var hour: () -> Double = { LumaSky.hour() }
    /// Told how it is being treated.
    var felt: (PetTouch) -> Void = { _ in }
    /// What it is like. Taken up at its next thought.
    var nature: PetNature {
        get { mind.nature }
        set { if newValue != mind.nature { mind.nature = newValue } }
    }
    private var pace: CGFloat = 0.5
    private var strokedFor = 0.0
    private var metSession = false
    var busy: () -> Bool = { false }

    private var pose = ""
    private var left = 1.0
    private var clock = 0.0
    private var last: TimeInterval = 0
    private var facing: CGFloat = 1

    // Place and motion.
    private var x: CGFloat = 0, y: CGFloat = 0
    private var vx: CGFloat = 0, vy: CGFloat = 0
    private var goal: CGFloat?
    private var stride = 0.0
    // Two springs: how far it leans, and how squashed it is.
    private var lean: CGFloat = 0, leanSpeed: CGFloat = 0, leanTo: CGFloat = 0
    private var squash: CGFloat = 0, squashSpeed: CGFloat = 0
    private var blinkIn = 2.0, blinkFor = 0.0
    private var glanceIn = 3.0
    private var sunk: CGFloat = 0

    // The hand.
    private var hand: CGPoint?
    private var handAt = 0.0
    private var handMoved: CGFloat = 0
    private var carried = false
    private var falling = false
    private var throwSpeed = CGVector.zero
    private var lastStroke = 0.0

    var present = true

    override func didMove(to view: SKView) {
        guard body.parent == nil else { return }
        backgroundColor = .clear
        scaleMode = .resizeFill
        anchorPoint = .zero
        skin.size = CGSize(width: side, height: side)
        skin.anchorPoint = CGPoint(x: 0.5, y: 20.7 / 448)
        shadow.texture = SKTexture(image: NamiScene.softSpot)
        shadow.size = CGSize(width: side * 0.72, height: 12 * k)
        shadow.alpha = 0.5
        addChild(shadow)
        body.addChild(skin)
        addChild(body)
        x = size.width * 0.78
        wear("sit")
        if PetMind.isNight(hour()) { begin(PetMove(.sleep, 60)) } else { left = 2.5 }
        draw(0)
    }

    override func didChangeSize(_ oldSize: CGSize) {
        guard size.width > 1 else { return }
        if x <= 0 { x = size.width * 0.78 }
        x = min(size.width - side * 0.42, max(side * 0.42, x))
    }

    private static let softSpot: UIImage = {
        let s = CGSize(width: 96, height: 24)
        return UIGraphicsImageRenderer(size: s).image { ctx in
            let c = [UIColor(white: 0, alpha: 0.75).cgColor, UIColor(white: 0, alpha: 0).cgColor] as CFArray
            guard let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: c, locations: [0, 1]) else { return }
            ctx.cgContext.scaleBy(x: 1, y: 0.25)
            ctx.cgContext.drawRadialGradient(g, startCenter: CGPoint(x: 48, y: 48), startRadius: 0, endCenter: CGPoint(x: 48, y: 48), endRadius: 48, options: [])
        }
    }()

    // MARK: Doing things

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

    private func begin(_ next: PetMove) {
        left = next.seconds
        pace = CGFloat(next.pace)
        goal = nil
        leanTo = 0
        switch next.act {
        case .sit: wear("sit")
        case .wander:
            let room = side * 0.45...max(side * 0.46, size.width - side * 0.45)
            var to = CGFloat.random(in: room)
            switch next.to {
            case .left?: to = room.lowerBound + CGFloat.random(in: 0...30)
            case .right?: to = room.upperBound - CGFloat.random(in: 0...30)
            case .middle?: to = size.width / 2 + CGFloat.random(in: -30...30)
            case .far?: to = x < size.width / 2 ? room.upperBound - CGFloat.random(in: 0...24) : room.lowerBound + CGFloat.random(in: 0...24)
            case .near?: to = min(room.upperBound, max(room.lowerBound, x + (Bool.random() ? 1 : -1) * CGFloat.random(in: 30...70)))
            case nil: if abs(to - x) < 60 { to = x < size.width / 2 ? room.upperBound - 20 : room.lowerBound + 20 }
            }
            goal = to
            facing = to > x ? 1 : -1
            stride = 0
            wear("run")
        case .wave: wear("wave")
        case .hop:
            wear("jump")
            vy = (150 + 80 * pace) * k
        case .stretch: wear("stretch")
        case .lift: wear("lift")
        case .drink: wear("drink")
        case .sleep: wear("sleep")
        case .glad: wear("sit-glad")
        case .cuddle: wear("heart")
        }
    }

    /// Something happened along the bar: it looks that way, and now and then goes to see.
    func notice(at place: CGFloat) {
        guard present, mind.notices(), !carried, !falling else { return }
        leanTo = place > x ? 0.10 : -0.10
        facing = place > x ? 1 : -1
        glanceIn = 1.4
        squashSpeed += 1.2
        if abs(place - x) > 90, Double.random(in: 0...1) < 0.4 {
            begin(PetMove(.wander, 20, pace: 0.6))
            goal = min(size.width - side * 0.45, max(side * 0.45, place))
            facing = place > x ? 1 : -1
        }
    }

    // MARK: Every frame

    override func update(_ now: TimeInterval) {
        let dt = last == 0 ? 1.0 / 30 : min(0.06, now - last)
        last = now
        clock += dt
        let still = LumaMotion.reduced
        if carried {
            follow(dt)
        } else if falling {
            fall(dt)
        } else {
            left -= dt
            if let g = goal { walk(to: g, dt, still) }
            if vy != 0 || y > 0 { hop(dt) }
            if left <= 0, goal == nil, y <= 0, hand == nil {
                // Under Reduce Motion it stays where it is and only changes how it sits.
                var n = mind.next(hour: hour(), busy: busy())
                if still, n.act == .wander || n.act == .hop { n = PetMove(.sit, 6) }
                begin(n)
                // It was there for a session: once for each.
                let on = busy()
                if on, !metSession { felt(.session) }
                metSession = on
            }
        }
        glances(dt)
        blinks(dt)
        // Springs, in small steps so that a slow frame cannot throw them.
        for _ in 0..<2 {
            let h = CGFloat(dt / 2)
            leanSpeed += ((leanTo - lean) * 95 - leanSpeed * 9) * h
            lean += leanSpeed * h
            squashSpeed += (-squash * 260 - squashSpeed * 13) * h
            squash += squashSpeed * h
        }
        lean = min(0.6, max(-0.6, lean)); squash = min(0.35, max(-0.35, squash))
        sunk += ((present ? 0 : 1) - sunk) * CGFloat(min(1, dt * 9))
        draw(dt)
    }

    private func walk(to g: CGFloat, _ dt: Double, _ still: Bool) {
        // It bounds along: a push, a moment in the air, a landing.
        let speed: CGFloat = (40 + 92 * pace) * 0.6
        let beatRate = 2.1 + 2.0 * Double(pace)
        stride += dt * beatRate
        let beat = abs(sin(stride * .pi / 1.0))
        let step = facing * speed * CGFloat(dt) * CGFloat(0.45 + beat * 0.9)
        if stride.truncatingRemainder(dividingBy: 1) < dt * beatRate { squashSpeed += 1.5 }
        x += step
        y = CGFloat(beat) * (5 + 8 * pace) * k
        leanTo = 0.07 * facing
        if (facing > 0 && x >= g) || (facing < 0 && x <= g) {
            x = g; y = 0; goal = nil; leanTo = 0
            leanSpeed += facing * 2.2
            squashSpeed += 2.4
            left = 0.2
            wear("sit")
        }
    }

    private func hop(_ dt: Double) {
        vy -= 620 * k * CGFloat(dt)
        y += vy * CGFloat(dt)
        if y <= 0 {
            y = 0
            squashSpeed += min(5, abs(vy) / (48 * k))
            let again = pose == "jump" && left > 0.35
            vy = again ? 150 * k : 0
        }
    }

    private func follow(_ dt: Double) {
        guard let h = hand else { return }
        let nx = x + (h.x - x) * CGFloat(min(1, dt * 16)), ny = y + (max(0, h.y - side * 0.62) - y) * CGFloat(min(1, dt * 16))
        throwSpeed = CGVector(dx: throwSpeed.dx * 0.6 + (nx - x) / CGFloat(dt) * 0.4, dy: throwSpeed.dy * 0.6 + (ny - y) / CGFloat(dt) * 0.4)
        x = nx; y = ny
        // It swings from the hand.
        leanTo = min(0.4, max(-0.4, -throwSpeed.dx / 900)) + CGFloat(sin(clock * 5)) * 0.04
    }

    private func fall(_ dt: Double) {
        vy -= 1150 * CGFloat(dt)
        x += vx * CGFloat(dt); y += vy * CGFloat(dt)
        let edge = side * 0.42
        if x < edge { x = edge; vx = -vx * 0.5; leanSpeed += 3 }
        if x > size.width - edge { x = size.width - edge; vx = -vx * 0.5; leanSpeed -= 3 }
        if y <= 0 {
            y = 0
            let hit = abs(vy)
            squashSpeed += min(8, hit / 70)
            if hit > 260 { LumaHaptics.tap() }
            vx *= 0.45
            if hit > 170 { vy = hit * 0.32 } else {
                vy = 0; vx = 0; falling = false
                dust()
                begin(mind.landed())
            }
        }
    }

    private func glances(_ dt: Double) {
        guard pose == "sit", goal == nil, hand == nil else { return }
        glanceIn -= dt
        guard glanceIn <= 0 else { return }
        glanceIn = Double.random(in: 1.6...4.5) * Double(1.5 - pace)
        // A tilt of the head one way or the other, or back to the middle; now and then it turns round.
        leanTo = [0, 0.09, -0.09, 0.05, -0.05].randomElement() ?? 0
        if Double.random(in: 0...1) < 0.18 { facing = -facing; squashSpeed += 1.8 }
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
        let asleep = pose == "sleep"
        let still = LumaMotion.reduced
        let rate = asleep ? 0.21 : pose == "lift" ? 0.8 : 0.36
        let breath = still ? 0 : CGFloat(sin(clock * rate * 2 * .pi)) * (asleep ? 0.030 : 0.017)
        body.position = CGPoint(x: x, y: ground + y - sunk * side)
        let way = NamiArt.leftward.contains(pose) ? -facing : facing
        skin.xScale = way
        // Working at the dumbbell and drinking have a rhythm of their own.
        let rhythm: CGFloat = still ? 0 : pose == "lift" ? CGFloat(sin(clock * 5.2)) * 0.035 : pose == "drink" ? CGFloat(sin(clock * 7)) * 0.010 : pose == "wave" ? CGFloat(sin(clock * 11)) * 0.02 : 0
        let sway: CGFloat = still ? 0 : pose == "wave" || pose == "heart" || pose == "sit-glad" ? CGFloat(sin(clock * 3.6)) * 0.05 : 0
        let tall = 1 + breath - squash + rhythm, wide = 1 - breath * 0.4 + squash * 0.75 - rhythm * 0.5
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
        skin.zRotation = carried || falling ? -lean * 0.5 : 0
        let high = min(1, y / (120 * k))
        shadow.position = CGPoint(x: x, y: ground + 1)
        shadow.xScale = (1 - high * 0.5) * (1 + squash * 0.5)
        shadow.alpha = 0.5 * (1 - high * 0.75) * (1 - sunk)
    }

    private static let rest: [SIMD2<Float>] = (0...4).flatMap { r in (0...3).map { SIMD2(Float($0) / 3, Float(r) / 4) } }

    /// A little puff where it came down.
    private func dust() {
        guard !LumaMotion.reduced else { return }
        for i in 0..<6 {
            let p = SKShapeNode(circleOfRadius: CGFloat.random(in: 1.5...3.5) * 0.6)
            p.fillColor = UIColor(white: 1, alpha: 0.5)
            p.strokeColor = .clear
            p.position = CGPoint(x: x + CGFloat(i - 3) * 9 * k, y: ground + 3)
            addChild(p)
            let away = SKAction.group([.moveBy(x: CGFloat(i * 2 - 5) * 7 * k, y: CGFloat.random(in: 6...16) * k, duration: 0.45), .fadeOut(withDuration: 0.45), .scale(to: 0.4, duration: 0.45)])
            away.timingMode = .easeOut
            p.run(.sequence([away, .removeFromParent()]))
        }
    }

    // MARK: The hand

    /// Whether a point of the view is on the creature.
    func isOn(_ p: CGPoint) -> Bool {
        guard present else { return false }
        // It is smaller than a fingertip, so the place that answers is a little larger than it is.
        return abs(p.x - x) < 22 && p.y > ground + y - 8 && p.y < ground + y + 40
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let t = touches.first, hand == nil else { return }
        hand = t.location(in: self)
        handAt = clock
        handMoved = 0
        lastStroke = clock
        squashSpeed += 1.6
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let t = touches.first, let from = hand else { return }
        let p = t.location(in: self)
        let far = hypot(p.x - from.x, p.y - from.y)
        handMoved += far
        hand = p
        if carried { return }
        // Held for a moment and then moved, or pulled well up: it is lifted. Rubbed: it is stroked.
        if (clock - handAt > 0.28 && handMoved < 14 + far) || p.y > ground + y + 54 {
            carried = true
            goal = nil; vy = 0
            throwSpeed = .zero
            wear("jump")
            LumaHaptics.select()
            return
        }
        guard handMoved > 10 else { return }
        leanTo = min(0.22, max(-0.22, (p.x - x) / 44 * 0.5))
        let long = min(0.2, clock - lastStroke)
        lastStroke = clock
        strokedFor += long
        if goal == nil, y <= 0, let n = mind.stroke(long) {
            begin(n)
            LumaHaptics.select()
        } else if pose == "sit-glad" || pose == "heart" {
            left = max(left, 1.0)
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) { letGo() }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { letGo() }

    private func letGo() {
        guard hand != nil else { return }
        hand = nil
        leanTo = 0
        if carried {
            carried = false
            falling = true
            felt(hypot(throwSpeed.dx, throwSpeed.dy) > 240 ? .thrown : .carried)
            vx = min(700, max(-700, throwSpeed.dx)); vy = min(620, max(-300, throwSpeed.dy))
        } else if handMoved < 10 {
            LumaHaptics.tap()
            let slept = pose == "sleep"
            let n = mind.poked(at: clock)
            felt(slept ? .woken : n.act == .wander && mind.coming.isEmpty ? .pestered : .tap)
            begin(n)
            if pose == "jump" { squashSpeed -= 2 }
        }
        if strokedFor > 0.4 { felt(.stroke(strokedFor)) }
        strokedFor = 0
    }
}

// MARK: - On the screen

private final class NamiSKView: SKView {
    /// Only the creature itself takes a touch; everything round it goes to what is behind.
    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        guard let scene = scene as? NamiScene else { return false }
        return scene.isOn(convert(point, to: scene))
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        isPaused = window == nil
    }
}

/// Nami on its ledge: the strip above the tab bar, whose bottom edge it stands on.
struct NamiLedge: UIViewRepresentable {
    /// False sends it down behind the bar.
    let present: Bool
    let tab: LumaTab
    let running: Bool
    let busy: () -> Bool
    let nature: PetNature
    let felt: (PetTouch) -> Void

    final class Memory { var tab: LumaTab? }
    func makeCoordinator() -> Memory { Memory() }

    func makeUIView(context: Context) -> SKView {
        let v = NamiSKView(frame: .zero)
        v.allowsTransparency = true
        v.backgroundColor = .clear
        v.isOpaque = false
        v.preferredFramesPerSecond = 30
        v.ignoresSiblingOrder = true
        v.isMultipleTouchEnabled = false
        v.clipsToBounds = true
        let scene = NamiScene(size: CGSize(width: 390, height: 260))
        scene.scaleMode = .resizeFill
        scene.backgroundColor = .clear
        scene.busy = busy
        scene.felt = felt
        scene.nature = nature
        v.presentScene(scene)
        v.isAccessibilityElement = true
        v.accessibilityLabel = "Nami, the small fox that lives here"
        v.accessibilityTraits = .image
        return v
    }

    func updateUIView(_ v: SKView, context: Context) {
        guard let scene = v.scene as? NamiScene else { return }
        scene.present = present
        scene.nature = nature
        v.isPaused = !running
        if let before = context.coordinator.tab, before != tab, let i = LumaTab.allCases.firstIndex(of: tab) {
            // The bar's five places take up all but the start button's share of its width.
            let bar = v.bounds.width - 98
            scene.notice(at: 14 + bar * (CGFloat(i) + 0.5) / CGFloat(LumaTab.allCases.count))
        }
        context.coordinator.tab = tab
    }

    static func dismantleUIView(_ v: SKView, coordinator: Memory) {
        v.isPaused = true
        v.presentScene(nil)
    }
}

/// Development only: every pose on the sky, to check the cutting-out.
struct DevNamiSheet: View {
    private let names = NamiArt.poses + ["sit-blink", "sit-glad", "run-glad"]
    var body: some View {
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 14) {
            ForEach(names, id: \.self) { n in
                VStack(spacing: 2) {
                    if let i = NamiArt.image(n) { Image(uiImage: i).resizable().scaledToFit() } else { Text("missing") }
                    Text(n).font(LumaFont.label(10)).foregroundStyle(Luma.mist)
                }
            }
        }
        .padding(.horizontal, 16)
    }
}
