import Foundation

// Where Nami lives: the painted scenes, as ground, water, things worth a look, and the odd visitor. All of
// it is measured on a scene 390 wide, x to the right and y downwards. A spot is where feet are: further up
// the picture is further away, and smaller.

public struct PetSpot: Equatable, Sendable {
    public var x: Double, y: Double
    public init(_ x: Double, _ y: Double) { self.x = x; self.y = y }
    public func far(_ o: PetSpot) -> Double { ((x - o.x) * (x - o.x) + (y - o.y) * (y - o.y)).squareRoot() }
}

/// Something in the picture that Nami can go and see.
public struct PetThing: Equatable, Sendable {
    public enum Kind: String, CaseIterable, Sendable { case tree, fruitTree, jug, door, runner, firefly, sky, tiles }
    public let kind: Kind
    /// The thing itself, and where to stand to look at it.
    public let at: PetSpot, from: PetSpot
}

public struct PetField: Equatable, Sendable {
    public enum Place: String, CaseIterable, Sendable { case today, sleep, train, fuel, lab }
    /// Something that stands on the ground: it is walked round, never through. `depth` is how far back it
    /// reaches; what is narrow can be passed behind.
    struct Solid: Equatable, Sendable { let from: Double, to: Double, base: Double; var depth = 999.0 }

    /// How far up the picture one step straight away from the reader goes. The reader looks a little down on it all.
    public static let lean = 0.408

    public let place: Place
    /// Every 10 across: where the land begins, how far down one can go, and where the water begins.
    let skyline: [Double], floor: [Double], shore: [Double]?
    let solids: [Solid]
    public let things: [PetThing]
    /// Who may turn up here; the more often they are named, the likelier.
    public let visitors: [PetVisitor]
    /// Where fruit hangs.
    let fruit: [PetSpot]
    /// The smallest and the largest anything is drawn.
    let sizes: (Double, Double)

    public static func == (a: PetField, b: PetField) -> Bool { a.place == b.place && a.floor == b.floor }

    private static func line(_ t: [Double], _ x: Double) -> Double {
        let f = min(Double(t.count - 1), max(0, x / 10)), i = min(t.count - 2, LNum.int(f.rounded(.down)))
        return t[i] + (t[i + 1] - t[i]) * (f - Double(i))
    }

    /// There is ground under the whole of a body, not only under its middle.
    public func top(_ x: Double) -> Double { max(PetField.line(skyline, x - 15), PetField.line(skyline, x), PetField.line(skyline, x + 15)) + 5 }
    func bottom(_ x: Double) -> Double { max(top(x) + 1, PetField.line(floor, x)) }
    /// 0 on land to 1 where it swims.
    public func depth(_ s: PetSpot) -> Double { shore.map { min(1, max(0, (s.y - PetField.line($0, s.x)) / 8)) } ?? 0 }
    public func isWet(_ s: PetSpot) -> Bool { shore.map { s.y > PetField.line($0, s.x) + 2 } ?? false }
    func shoreline(_ x: Double) -> Double? { shore.map { PetField.line($0, x) } }

    /// How large a thing standing at a height in the picture is.
    public func size(_ y: Double) -> Double {
        let near = floor.max() ?? 1, far = skyline.min() ?? 0
        let f = near > far ? min(1, max(0, (y - far) / (near - far))) : 1
        return sizes.0 + (sizes.1 - sizes.0) * f
    }

    /// The nearest place to a spot that can be stood on.
    public func hold(_ s: PetSpot) -> PetSpot {
        let x = min(376, max(14, s.x))
        var y = min(bottom(x), max(top(x), s.y))
        for o in solids where x > o.from && x < o.to && y < o.base && y > o.base - o.depth {
            let back = o.base - o.depth
            y = y < o.base - o.depth / 2 && back > top(x) ? back : min(bottom(x), o.base)
        }
        return PetSpot(x, y)
    }

    /// Whether someone standing here would be out of sight.
    func hides(_ s: PetSpot) -> Bool { solids.contains { s.x > $0.from - 12 && s.x < $0.to + 12 && s.y < min(bottom(s.x), $0.base) - 4 } }

    /// Where to head for on the way from one spot to another: the spot itself, or the corner of what stands between.
    func way(_ a: PetSpot, _ b: PetSpot) -> PetSpot {
        for o in solids {
            let back = o.base - o.depth
            func isIn(_ s: PetSpot) -> Bool { s.x > o.from && s.x < o.to && s.y < min(bottom(s.x), o.base) - 4 && s.y > back + (o.depth < 99 ? 1 : 0) }
            guard (1...15).contains(where: { i in let f = Double(i) / 16; return isIn(PetSpot(a.x + (b.x - a.x) * f, a.y + (b.y - a.y) * f)) }) else { continue }
            // Behind it or in front, whichever is nearer to where this is going.
            let middle = o.base - o.depth / 2, canPass = back - 2 > top((o.from + o.to) / 2)
            let behind = canPass && (b.x > o.from && b.x < o.to ? b.y : (a.y + b.y) / 2) < middle, y = behind ? back - 2 : o.base + 2
            let edge = (a.x < (o.from + o.to) / 2 && o.from - 6 >= 14) || o.to + 6 > 376 ? o.from - 6 : o.to + 6
            let along = hold(PetSpot(a.x + max(-24, min(24, b.x - a.x)), y))
            if a.x > o.from - 1, a.x < o.to + 1 {
                // On the wrong side of it: out at the end first.
                return (canPass && a.y < middle) == behind ? along : hold(PetSpot(edge, behind ? o.base + 2 : back - 2))
            }
            let near = hold(PetSpot(edge, y))
            return (behind ? a.y <= near.y + 3 : a.y >= near.y - 3) ? along : near
        }
        return b
    }

    private static func each(_ make: (Double) -> Double) -> [Double] { (0...39).map { make(Double($0) * 10) } }

    /// The same edge without its cliffs, and never beyond it.
    private static func gentle(_ t: [Double]) -> [Double] {
        func near(_ i: Int, _ a: [Double]) -> ArraySlice<Double> { a[max(0, i - 2)...min(a.count - 1, i + 2)] }
        let low = t.indices.map { near($0, t).min() ?? t[$0] }
        return low.indices.map { let n = near($0, low); return n.reduce(0, +) / Double(n.count) }
    }

    /// One of the five. `crests` is how high last night stood across the picture, 0 deep to 1 awake; the
    /// sea of Sleep is that high.
    public static func of(_ place: Place, crests: [Double] = []) -> PetField {
        switch place {
        case .today:
            let sky: [Double] = [350, 344, 336, 336, 331, 331, 331, 331, 331, 331, 333, 334, 340, 345, 351, 358, 367, 376, 375, 375,
                                 375, 375, 370, 360, 352, 345, 339, 334, 327, 327, 325, 325, 325, 325, 325, 326, 326, 333, 337, 342]
            let sea: [Double] = [471, 471, 470, 470, 472, 478, 482, 487, 494, 494, 495, 504, 504, 504, 495, 495, 494, 490, 490, 490,
                                 493, 497, 503, 503, 503, 502, 499, 499, 498, 490, 482, 482, 476, 476, 476, 480, 484, 482, 482, 483]
            let shore = sea.map { $0 - 4 }
            return PetField(place: place, skyline: sky, floor: shore.map { min(484, $0 + 14) }, shore: shore, solids: [],
                            things: [PetThing(kind: .firefly, at: PetSpot(195, 290), from: PetSpot(192, 392)), PetThing(kind: .tiles, at: PetSpot(196, 440), from: PetSpot(210, 426)),
                                     PetThing(kind: .tree, at: PetSpot(34, 424), from: PetSpot(56, 446)), PetThing(kind: .fruitTree, at: PetSpot(352, 420), from: PetSpot(328, 446)),
                                     PetThing(kind: .tree, at: PetSpot(332, 330), from: PetSpot(318, 350)), PetThing(kind: .tree, at: PetSpot(64, 336), from: PetSpot(76, 352))],
                            visitors: [.momo, .momo, .sakura, .oro, .hana, .pippa, .taro, .pyra], fruit: [PetSpot(352, 412)], sizes: (0.48, 1.04))
        case .sleep:
            let sea: [Double] = [360, 355, 355, 355, 355, 358, 364, 367, 369, 369, 364, 364, 363, 363, 361, 361, 361, 363, 365, 372,
                                 374, 373, 371, 368, 366, 363, 362, 360, 360, 360, 364, 369, 371, 372, 373, 373, 371, 369, 369, 368]
            let isle: [Double] = [320, 316, 311, 311, 309, 309, 309, 309, 309, 309, 313, 316, 321, 326, 332, 340, 351]
            let sky = sea.indices.map { $0 < isle.count ? min(isle[$0], sea[$0]) : sea[$0] }
            let floor = each { x in
                guard crests.count > 1 else { return 436 }
                let f = min(1, max(0, x / 390)) * Double(crests.count - 1), i = min(crests.count - 2, LNum.int(f.rounded(.down)))
                return min(444, 458 - 82 * (crests[i] + (crests[i + 1] - crests[i]) * (f - Double(i))) + 13)
            }
            return PetField(place: place, skyline: sky, floor: gentle(floor), shore: sea.map { $0 + 1 }, solids: [Solid(from: 240, to: 390, base: 418)],
                            things: [PetThing(kind: .door, at: PetSpot(306, 330), from: PetSpot(236, 408)), PetThing(kind: .sky, at: PetSpot(140, 150), from: PetSpot(112, 330)),
                                     PetThing(kind: .tree, at: PetSpot(66, 306), from: PetSpot(74, 330))],
                            visitors: [.yume, .yume, .nova, .kai, .kai, .mochi, .astra, .star, .star], fruit: [], sizes: (0.54, 1.02))
        case .train:
            let sky: [Double] = [258, 246, 246, 244, 239, 239, 238, 238, 238, 238, 238, 244, 244, 253, 259, 266, 274, 284, 296, 311,
                                 310, 305, 293, 282, 274, 267, 257, 256, 248, 248, 247, 244, 244, 244, 244, 245, 247, 247, 253, 256]
            return PetField(place: place, skyline: sky, floor: each { _ in 430 }, shore: nil, solids: [Solid(from: 150, to: 236, base: 430)],
                            things: [PetThing(kind: .runner, at: PetSpot(196, 340), from: PetSpot(138, 420)), PetThing(kind: .runner, at: PetSpot(196, 340), from: PetSpot(250, 424)),
                                     PetThing(kind: .sky, at: PetSpot(300, 180), from: PetSpot(306, 262)), PetThing(kind: .tree, at: PetSpot(54, 376), from: PetSpot(82, 410)),
                                     PetThing(kind: .fruitTree, at: PetSpot(300, 404), from: PetSpot(322, 424)), PetThing(kind: .tiles, at: PetSpot(140, 370), from: PetSpot(136, 372))],
                            visitors: [.momo, .sakura, .hana, .kiko, .kiko, .aeri, .pippa], fruit: [PetSpot(300, 402)], sizes: (0.40, 1.04))
        case .fuel:
            let sky: [Double] = [346, 343, 341, 339, 337, 335, 333, 332, 331, 330, 330, 330, 330, 331, 332, 333, 335, 337, 339, 341,
                                 344, 346, 349, 353, 357, 361, 366, 372, 377, 376, 374, 372, 371, 370, 370, 371, 372, 374, 376, 379]
            let sea: [Double] = [465, 465, 462, 462, 462, 460, 460, 460, 468, 468, 468, 477, 475, 475, 470, 470, 469, 469, 465, 465,
                                 465, 467, 472, 472, 478, 481, 481, 479, 476, 476, 470, 466, 466, 466, 466, 471, 471, 471, 471, 471]
            let shore = sea.map { $0 - 4 }
            return PetField(place: place, skyline: sky, floor: shore.map { min(476, $0 + 14) }, shore: shore,
                            solids: [Solid(from: 92, to: 130, base: 394, depth: 12), Solid(from: 244, to: 390, base: 410)],
                            things: [PetThing(kind: .jug, at: PetSpot(318, 340), from: PetSpot(262, 420)), PetThing(kind: .fruitTree, at: PetSpot(110, 260), from: PetSpot(146, 402)),
                                     PetThing(kind: .fruitTree, at: PetSpot(110, 260), from: PetSpot(66, 398)), PetThing(kind: .tree, at: PetSpot(208, 336), from: PetSpot(198, 366))],
                            visitors: [.zephy, .zephy, .taro, .kiko, .mochi, .sakura, .fruit, .fruit], fruit: [PetSpot(58, 176), PetSpot(140, 160), PetSpot(170, 206), PetSpot(74, 276), PetSpot(146, 262)],
                            sizes: (0.50, 1.04))
        case .lab:
            // Two low hills at the foot of the frame, and the frame itself between them.
            let sky = each { x in
                func hill(_ c: Double) -> Double { let f = (x - c) / 138; return abs(f) < 1 ? 320 - 60 * (1 - f * f).squareRoot() : 320 }
                return min(311, hill(40), hill(360))
            }
            return PetField(place: place, skyline: sky, floor: each { _ in 316 }, shore: nil, solids: [],
                            things: [PetThing(kind: .sky, at: PetSpot(195, 150), from: PetSpot(150, 312)), PetThing(kind: .sky, at: PetSpot(195, 150), from: PetSpot(250, 312))],
                            visitors: [.yume], fruit: [], sizes: (0.66, 0.84))
        }
    }
}

/// Everyone and everything that may turn up. The friends are the athlete's own drawings.
public enum PetVisitor: String, CaseIterable, Sendable {
    /// Butterflies, and a hummingbird that behaves like one.
    case momo, yume, zephy
    /// A songbird and two owls: they fly in, hop about and fly off.
    case sakura, oro, nova
    /// A rabbit and a red panda, who like to be chased.
    case hana, kiko
    /// A turtle, a ladybird and an otter, in no hurry at all.
    case taro, pippa, mochi
    /// A sea horse, who leaps.
    case kai
    /// A phoenix, a dragon and a winged horse, who cross the sky once in a while.
    case pyra, astra, aeri
    case fruit, star

    public var kind: PetGuest.Kind {
        switch self {
        case .momo, .yume, .zephy: return .flutterer
        case .sakura, .oro, .nova: return .bird
        case .hana, .kiko: return .runner
        case .taro, .pippa, .mochi: return .stroller
        case .kai: return .leaper
        case .pyra, .astra, .aeri: return .soarer
        case .fruit: return .fruit
        case .star: return .star
        }
    }
    /// Who is about after dark, where there is a night to be about in.
    var isUpAtNight: Bool { ![.momo, .zephy, .sakura, .pippa].contains(self) }
}

/// Someone passing through.
public struct PetGuest: Equatable, Identifiable, Sendable {
    public enum Kind: String, CaseIterable, Sendable { case flutterer, bird, runner, stroller, leaper, soarer, fruit, star }
    public enum Mood: Equatable, Sendable { case about, resting, fleeing, perched, leaving, gone }
    public let id: Int
    public let who: PetVisitor
    public var kind: Kind { who.kind }
    public internal(set) var at: PetSpot
    /// How far off the ground.
    public internal(set) var high: Double
    public internal(set) var mood: Mood = .about
    public internal(set) var facing: Double = 1
    /// The way its body points: 0 is towards the reader, a quarter turn is to the right.
    public var heading: Double { stride.heading }
    var stride = PetStride()
    /// Seconds since it turned up.
    public internal(set) var age = 0.0
    /// How fast it is going: across, down the picture, and up from the ground.
    public internal(set) var vx = 0.0, vy = 0.0, vh = 0.0
    var goal: PetSpot
    var goalHigh = 0.0
    var left = 0.0
    var stay = 30.0

    public var flies: Bool { kind == .flutterer }
    /// How much ground its body takes up, or nil when it is in the air.
    var girth: Double? {
        switch kind {
        case .runner: return 13
        case .stroller: return who == .pippa ? 9 : 14
        case .bird: return high < 3 ? 8 : nil
        case .flutterer, .leaper, .soarer, .fruit, .star: return nil
        }
    }
}

/// How something with a body gets about: it goes the way it faces, and to go another way it has to turn.
/// Distances are over the ground, which the picture shows foreshortened.
public struct PetStride: Equatable, Sendable {
    public internal(set) var heading = 1.2
    /// How fast it is going, close up, and how fast it is turning.
    public internal(set) var speed = 0.0, turning = 0.0
    /// How long it has been getting nowhere.
    private var held = 0.0

    static func round(_ a: Double) -> Double { atan2(sin(a), cos(a)) }
    /// How far apart two spots are over the ground.
    static func gap(_ a: PetSpot, _ b: PetSpot, _ size: Double) -> Double {
        let x = (a.x - b.x) / size, z = (a.y - b.y) / PetField.lean / size
        return (x * x + z * z).squareRoot()
    }

    /// Standing still, it comes round to face something.
    mutating func face(_ want: Double, _ dt: Double, quick: Double = 2.4) {
        speed = 0
        let off = PetStride.round(want - heading), rate = abs(off) < 0.03 ? 0 : max(-quick, min(quick, off * 4))
        turning += (rate - turning) * min(1, dt * 8)
        heading = PetStride.round(heading + (abs(turning * dt) > abs(off) && off * turning > 0 ? off : turning * dt))
    }

    /// One step over the ground of a field. True once it is there, or can get no nearer.
    mutating func go(_ at: inout PetSpot, to goal: PetSpot, top: Double, in field: PetField, _ dt: Double) -> Bool {
        let size = field.size(at.y), end = field.hold(goal), left = PetStride.gap(at, end, size)
        if left < 0.4 { at = end; speed = 0; return true }
        let to = field.way(at, end), last = to == end
        let x = (to.x - at.x) / size, z = (to.y - at.y) / PetField.lean / size, d = max(0.01, (x * x + z * z).squareRoot())
        let off = PetStride.round(atan2(x, z) - heading)
        let rate = max(-1, min(1, off * 2.4)) * (top > 80 ? 4.2 : top > 45 ? 3.4 : 2.8)
        turning += (rate - turning) * min(1, dt * 9)
        // It slows into a turn, and as it comes near.
        var want = top * max(0.16, cos(min(1.45, abs(off))))
        if last { want *= min(1, 0.28 + d / 38) }
        speed += max(-top * 3.4 * dt, min(top * 2.4 * dt, want - speed))
        var next: PetSpot
        if last, d < 5 {
            // The last of it, sideways if need be.
            let by = min(d, max(6, min(speed, d * 7)) * dt)
            next = PetSpot(at.x + x / d * by * size, at.y + z / d * by * size * PetField.lean)
        } else {
            heading = PetStride.round(heading + turning * dt)
            next = PetSpot(at.x + sin(heading) * speed * dt * size, at.y + cos(heading) * speed * dt * size * PetField.lean)
        }
        let on = field.hold(next), off2 = max(abs(on.x - next.x), abs(on.y - next.y))
        guard off2 < 1.8 else {
            // Something stands there: along its foot, until there is a way on.
            let by = max(8, speed) * dt * size, along = field.hold(PetSpot(at.x, at.y + max(-by, min(by, on.y - at.y)))), slid = abs(along.y - at.y)
            if slid > 0.01, slid < 3 { at = along; return false }
            speed *= 0.6
            return tires(dt)
        }
        next = on
        // Along the foot of the sky, where it can get no nearer.
        let nowhere = last && abs(off) < 0.6 && PetStride.gap(next, at, size) < speed * dt * 0.05
        at = next
        if nowhere { return tires(dt) }
        held = 0
        return false
    }

    /// Getting nowhere for half a second, it lets it be: this will do.
    private mutating func tires(_ dt: Double) -> Bool {
        held += dt
        guard held > 0.5 else { return false }
        held = 0
        return true
    }
}
