import SwiftUI
import LumaCore
import LumaKit
import SpriteKit

// The animals on the screen. Each is a body in the round (`Creature`), moved and drawn off the main thread into
// a small picture, which the scene then shows where the animal stands. Its place changes together with its
// picture, so that a foot on the ground stays on the ground.

/// The bodies, read once each. Used only on `queue`.
enum CreatureBodies {
    static let queue = DispatchQueue(label: "luma.creatures", qos: .userInitiated)
    private static var kept: [String: CreatureModel] = [:]

    static func model(_ name: String) -> CreatureModel? {
        dispatchPrecondition(condition: .onQueue(queue))
        if let m = kept[name] { return m }
        guard let folder = LumaFiles.folder("Creatures"), let body = try? Data(contentsOf: folder.appendingPathComponent(name + ".lcr")),
              let art = try? Data(contentsOf: folder.appendingPathComponent(name + ".webp")), let image = UIImage(data: art)?.cgImage else { return nil }
        let wide = image.width
        var skin = [UInt8](repeating: 0, count: wide * wide * 4)
        let drawn = skin.withUnsafeMutableBytes { b -> Bool in
            guard let c = CGContext(data: b.baseAddress, width: wide, height: wide, bitsPerComponent: 8, bytesPerRow: wide * 4, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            c.draw(image, in: CGRect(x: 0, y: 0, width: wide, height: wide))
            return true
        }
        guard drawn, let m = CreatureModel(body: body, skin: skin, wide: wide) else { return nil }
        kept[name] = m
        return m
    }

    private static let space = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()

    static func image(_ pixels: [UInt8], side: Int) -> CGImage? { image(pixels, wide: side, high: side) }
    static func image(_ pixels: [UInt8], wide: Int, high: Int) -> CGImage? {
        guard wide > 0, high > 0, pixels.count == wide * high * 4, let from = CGDataProvider(data: Data(pixels) as CFData) else { return nil }
        return CGImage(width: wide, height: high, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: wide * 4, space: space, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                       provider: from, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }

    /// One of them on its own, a moment into something it does.
    static func still(_ name: String, _ act: CreatureDrive.Act, heading: Double = 0.6, side: Int = 260) -> CGImage? {
        queue.sync {
            guard let m = model(name), let c = Creature(m, seed: 4) else { return nil }
            var d = CreatureDrive()
            d.act = act; d.heading = heading
            if act == .fly { d.high = 1 }
            for _ in 0..<100 { c.step(d, 1.0 / 60) }
            return image(c.drawn(side: side, x: Double(side) / 2, y: Double(side) * 0.7, scale: Double(side) / 2 / m.reach), side: side)
        }
    }
}

/// One animal in a scene. Its own place is where its feet are, or would be if it came down.
final class CreatureNode: SKNode {
    /// The body itself, which belongs to `CreatureBodies.queue`.
    private final class Body: @unchecked Sendable { var creature: Creature?; var isMissing = false }

    /// How many points one of its own lengths is, close up.
    private static let lengths: [String: Double] = ["nami": 26, "hana": 26, "kiko": 26, "mochi": 26, "taro": 24, "pippa": 19, "momo": 20, "yume": 20, "sakura": 20, "oro": 24, "nova": 25,
                                                    "zephy": 18, "pyra": 27, "astra": 27, "aeri": 28, "kai": 25]
    let kind: String
    let length: Double
    private let body = Body()
    private let picture = SKSpriteNode()
    private let shadow = SKSpriteNode(texture: NamiArt.softSpot)
    /// What it has still to be told: ground covered and time gone by since its last picture was asked for.
    private var across = 0.0, near = 0.0, time = 0.0
    private var was: (spot: PetSpot, high: Double)?
    private var isDrawing = false, turn = 0, seed: UInt32
    private var throwsShadow = true
    /// Whether it can be seen yet.
    private(set) var isThere = false

    init(_ who: String) {
        kind = who
        length = CreatureNode.lengths[who] ?? 24
        seed = UInt32.random(in: 1...UInt32.max / 2)
        super.init()
        picture.anchorPoint = CGPoint(x: 0.5, y: 0.3)
        // On the grass behind it, and under what grows before it.
        shadow.zPosition = -0.005
        shadow.alpha = 0
        addChild(shadow); addChild(picture)
    }

    required init?(coder: NSCoder) { nil }

    /// `size` is how large things are where it stands, `unit` how many points of the screen one of the picture's
    /// is, and `up` how high it is shown above `place`, its spot on the ground.
    func show(_ d: CreatureDrive, spot: PetSpot, size: Double, unit: CGFloat, place: CGPoint, up: Double, dusk: Double, shade: CGFloat, dt: Double, busy: Bool) {
        let own = max(1, size * length)
        if let was {
            across += (spot.x - was.spot.x) / own
            near += (spot.y - was.spot.y) / PetField.lean / own
        }
        let rising = was.map { dt > 0 ? (up - $0.high) / dt / own : 0 } ?? 0
        was = (spot, up)
        time += dt
        turn += 1
        // Sitting about, half as often will do.
        guard !isDrawing, !body.isMissing, busy || turn % 2 == 0 || !isThere else { return }
        var drive = d
        drive.across = across; drive.near = near; drive.rising = rising
        let gone = max(1.0 / 240, time), body = body, name = kind, length = length, seed = seed, wide = abs(sin(d.heading))
        across = 0; near = 0; time = 0
        isDrawing = true
        CreatureBodies.queue.async { [weak self] in
            if body.creature == nil {
                body.creature = CreatureBodies.model(name).flatMap { Creature($0, seed: seed) }
                guard body.creature != nil else { body.isMissing = true; return }
                // It has been here a while: not a statue that comes to life.
                var still = drive
                still.across = 0; still.near = 0
                for _ in 0..<40 { body.creature?.step(still, 1.0 / 30) }
            }
            guard let creature = body.creature else { return }
            creature.step(drive, gone)
            // A little short of the sharpest screens: next to the prints behind it, sharper would look cut out.
            let points = creature.model.reach * length * 2 * Double(unit), side = min(480, max(48, Int(points * 2.5)))
            let image = CreatureBodies.image(creature.drawn(side: side, x: Double(side) / 2, y: Double(side) * 0.7, scale: Double(side) / points * own * Double(unit), dusk: dusk), side: side)
            DispatchQueue.main.async {
                guard let self else { return }
                self.isDrawing = false
                guard let image else { return }
                self.picture.texture = SKTexture(cgImage: image)
                self.picture.size = CGSize(width: points, height: points)
                self.position = place
                self.picture.position = CGPoint(x: 0, y: CGFloat(up) * unit)
                self.isThere = true
                let k = CGFloat(own) * unit, high = min(1, CGFloat(up) / 120), broad = CGFloat(1 + 0.75 * wide)
                self.shadow.size = CGSize(width: k * broad * (1 - high * 0.4), height: k * 0.42)
                self.shadow.alpha = shade * (1 - high * 0.8)
            }
        }
    }
}

/// Something in the scene that is not an animal: a fruit that has come off its tree, or a shooting star.
final class ThingNode: SKNode {
    private let main = SKSpriteNode()
    private let shadow = SKSpriteNode(texture: NamiArt.softSpot)

    init(_ g: PetGuest) {
        super.init()
        if g.kind == .star {
            main.texture = PaintedScenery.lightSpot
            main.color = UIColor(red: 1, green: 0.91, blue: 0.62, alpha: 1); main.colorBlendFactor = 1
            main.size = CGSize(width: 74, height: 3.5)
            shadow.isHidden = true
        } else if let t = PaintedArt.image("fruit").map({ SKTexture(image: $0) }) {
            main.texture = t
            main.size = CGSize(width: 12, height: 12 * t.size().height / max(1, t.size().width))
        }
        shadow.zPosition = -0.005
        addChild(shadow); addChild(main)
    }

    required init?(coder: NSCoder) { nil }

    func draw(_ g: PetGuest, size: CGFloat, unit: CGFloat, dt: Double) {
        main.setScale(size)
        main.position = CGPoint(x: 0, y: (CGFloat(g.high) + (g.kind == .fruit ? 5 * size / unit : 0)) * unit)
        let up = min(1, CGFloat(g.high) / 120)
        shadow.size = CGSize(width: 10 * size * (1 - up * 0.4), height: 4 * size)
        shadow.alpha = 0.42 * (1 - up * 0.8)
        if g.kind == .star {
            main.zRotation = CGFloat(atan2(-g.vy, g.vx))
            alpha = CGFloat(max(0, sin(min(1, g.age / 0.9) * .pi)))
        } else {
            main.zRotation -= CGFloat(g.vx * dt / 6)
            alpha = CGFloat(min(1, max(0, (26 - g.age) / 1.2)))
        }
    }
}

extension PetGuest {
    /// Whether it is shown in the round.
    var hasBody: Bool { kind != .fruit && kind != .star }

    /// What its body is doing.
    var act: CreatureDrive.Act {
        let rests = mood == .resting || mood == .perched
        switch kind {
        case .flutterer: return rests && high < 60 && (mood == .perched || high < 2) ? .sit : .fly
        case .bird: return high > 3.5 || !rests ? .fly : Int(age * 0.8 + Double(id)) % 3 == 1 ? .peck : .sit
        case .runner: return !rests ? .stand : who == .hana && Int(age / 2.5 + Double(id)) % 3 == 1 ? .sniff : .sit
        case .stroller: return !rests ? .stand : who == .mochi ? .sit : who == .taro && Int(age / 3) % 3 == 1 ? .sniff : .stand
        case .leaper, .soarer: return .fly
        case .fruit, .star: return .stand
        }
    }
}
