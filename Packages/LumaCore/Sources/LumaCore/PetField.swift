import Foundation

// Where Nami lives: the painted scenes, as ground, water, things worth a look, and the odd visitor. All of
// it is measured on a scene 390 wide, x to the right and y downwards. A spot is where feet are: further up
// the picture is further away, and smaller.

public struct PetSpot: Equatable, Sendable {
    public var x: Double, y: Double
    public init(_ x: Double, _ y: Double) { self.x = x; self.y = y }
    func far(_ o: PetSpot) -> Double { ((x - o.x) * (x - o.x) + (y - o.y) * (y - o.y)).squareRoot() }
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
    /// Something that stands on the ground: it is walked in front of, never through.
    struct Solid: Equatable, Sendable { let from: Double, to: Double, base: Double }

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

    func top(_ x: Double) -> Double { PetField.line(skyline, x) + 5 }
    func bottom(_ x: Double) -> Double { max(top(x) + 1, PetField.line(floor, x)) }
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
        for o in solids where x > o.from && x < o.to && y < o.base { y = min(bottom(x), o.base) }
        return PetSpot(x, y)
    }

    private static func each(_ make: (Double) -> Double) -> [Double] { (0...39).map { make(Double($0) * 10) } }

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
                            visitors: [.momo, .momo, .sakura, .oro, .hana, .pippa, .taro, .pyra], fruit: [PetSpot(352, 412)], sizes: (0.56, 1))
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
            return PetField(place: place, skyline: sky, floor: floor, shore: sea.map { $0 + 1 }, solids: [Solid(from: 240, to: 390, base: 418)],
                            things: [PetThing(kind: .door, at: PetSpot(306, 330), from: PetSpot(236, 408)), PetThing(kind: .sky, at: PetSpot(140, 150), from: PetSpot(112, 330)),
                                     PetThing(kind: .tree, at: PetSpot(66, 306), from: PetSpot(74, 330))],
                            visitors: [.yume, .yume, .nova, .kai, .kai, .mochi, .astra, .star, .star], fruit: [], sizes: (0.62, 1))
        case .train:
            let sky: [Double] = [258, 246, 246, 244, 239, 239, 238, 238, 238, 238, 238, 244, 244, 253, 259, 266, 274, 284, 296, 311,
                                 310, 305, 293, 282, 274, 267, 257, 256, 248, 248, 247, 244, 244, 244, 244, 245, 247, 247, 253, 256]
            return PetField(place: place, skyline: sky, floor: each { _ in 430 }, shore: nil, solids: [Solid(from: 150, to: 236, base: 430)],
                            things: [PetThing(kind: .runner, at: PetSpot(196, 340), from: PetSpot(138, 420)), PetThing(kind: .runner, at: PetSpot(196, 340), from: PetSpot(250, 424)),
                                     PetThing(kind: .sky, at: PetSpot(300, 180), from: PetSpot(306, 262)), PetThing(kind: .tree, at: PetSpot(54, 376), from: PetSpot(82, 410)),
                                     PetThing(kind: .fruitTree, at: PetSpot(300, 404), from: PetSpot(322, 424)), PetThing(kind: .tiles, at: PetSpot(140, 370), from: PetSpot(136, 372))],
                            visitors: [.momo, .sakura, .hana, .kiko, .kiko, .aeri, .pippa], fruit: [PetSpot(300, 402)], sizes: (0.46, 1))
        case .fuel:
            let sky: [Double] = [346, 343, 341, 339, 337, 335, 333, 332, 331, 330, 330, 330, 330, 331, 332, 333, 335, 337, 339, 341,
                                 344, 346, 349, 353, 357, 361, 366, 372, 377, 376, 374, 372, 371, 370, 370, 371, 372, 374, 376, 379]
            let sea: [Double] = [465, 465, 462, 462, 462, 460, 460, 460, 468, 468, 468, 477, 475, 475, 470, 470, 469, 469, 465, 465,
                                 465, 467, 472, 472, 478, 481, 481, 479, 476, 476, 470, 466, 466, 466, 466, 471, 471, 471, 471, 471]
            let shore = sea.map { $0 - 4 }
            return PetField(place: place, skyline: sky, floor: shore.map { min(476, $0 + 14) }, shore: shore,
                            solids: [Solid(from: 84, to: 136, base: 394), Solid(from: 244, to: 390, base: 410)],
                            things: [PetThing(kind: .jug, at: PetSpot(318, 340), from: PetSpot(262, 420)), PetThing(kind: .fruitTree, at: PetSpot(110, 260), from: PetSpot(146, 402)),
                                     PetThing(kind: .fruitTree, at: PetSpot(110, 260), from: PetSpot(66, 398)), PetThing(kind: .tree, at: PetSpot(208, 336), from: PetSpot(198, 366))],
                            visitors: [.zephy, .zephy, .taro, .kiko, .mochi, .sakura, .fruit, .fruit], fruit: [PetSpot(58, 176), PetSpot(140, 160), PetSpot(170, 206), PetSpot(74, 276), PetSpot(146, 262)],
                            sizes: (0.6, 1))
        case .lab:
            // Two low hills at the foot of the frame, and the frame itself between them.
            let sky = each { x in
                func hill(_ c: Double) -> Double { let f = (x - c) / 138; return abs(f) < 1 ? 320 - 60 * (1 - f * f).squareRoot() : 320 }
                return min(311, hill(40), hill(360))
            }
            return PetField(place: place, skyline: sky, floor: each { _ in 316 }, shore: nil, solids: [],
                            things: [PetThing(kind: .sky, at: PetSpot(195, 150), from: PetSpot(150, 312)), PetThing(kind: .sky, at: PetSpot(195, 150), from: PetSpot(250, 312))],
                            visitors: [.yume, .astra, .star], fruit: [], sizes: (0.62, 0.78))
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
    /// Seconds since it turned up.
    public internal(set) var age = 0.0
    /// How fast it is going: across, down the picture, and up from the ground.
    public internal(set) var vx = 0.0, vy = 0.0, vh = 0.0
    var goal: PetSpot
    var goalHigh = 0.0
    var left = 0.0
    var stay = 30.0

    public var flies: Bool { kind == .flutterer }
}
