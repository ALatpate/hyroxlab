import Foundation

/// Nami: a small fox that lives in the app's pictures. It has no words, wants nothing and knows none of
/// the athlete's figures. This is its mind: what it does next, left to itself, and how it takes being
/// touched. How any of it looks is the screen's business.
public enum PetAct: String, Codable, CaseIterable, Sendable {
    /// Sitting about, blinking and looking round.
    case sit
    /// Off somewhere else.
    case wander
    /// Gone to look at something that has caught its eye.
    case explore
    /// In the water, where there is any.
    case swim
    case wave, hop, stretch, lift, drink
    /// Asleep until it has had enough or is woken.
    case sleep
    /// Pleased: eyes shut, leaning into the hand.
    case glad
    /// Hugging its heart.
    case cuddle
}

public struct PetMind: Equatable, Sendable {
    public private(set) var act: PetAct = .sit
    /// 0 to 1. Rises with being stroked and settles over a few minutes. Nothing lowers it below its usual.
    public private(set) var warmth = 0.3
    /// 0 to 1: how long since anything happened.
    public private(set) var idle = 0.0
    /// What it is like. A new nature takes over at its next thought.
    public var nature = PetNature() { didSet { if nature.scenes != oldValue.scenes { coming = [] } } }
    /// The rest of the scene it is in the middle of.
    public private(set) var coming: [PetMove] = []
    private var lastScene = -1
    private var pokes: [Double] = []
    private var stroked = 0.0
    private var seed: UInt64

    public init(seed: UInt64) { self.seed = seed | 1 }

    private mutating func chance() -> Double {
        seed ^= seed << 13; seed ^= seed >> 7; seed ^= seed << 17
        return Double(seed >> 11) / Double(1 << 53)
    }

    /// The hours it sleeps through, as its own habit.
    public static func isNight(_ hour: Double) -> Bool { hour >= 23 || hour < 6.5 }

    /// Seconds an act lasts before it thinks again.
    private mutating func length(_ a: PetAct) -> Double {
        let r = chance()
        switch a {
        case .sit: return 3.5 + r * 7
        case .wander, .explore, .swim: return 20
        case .wave: return 1.9
        case .hop: return 1.3
        case .stretch: return 2.8
        case .lift: return 5 + r * 3
        case .drink: return 3.4 + r * 2
        case .sleep: return 40 + r * 60
        case .glad: return 1.6
        case .cuddle: return 3.6
        }
    }

    /// Starts a scene that suits, now and then: not the one it has just played.
    private mutating func scene(_ whens: Set<PetScene.When>, _ likely: Double) -> PetMove? {
        let fit = nature.scenes.indices.filter { whens.contains(nature.scenes[$0].when) && $0 != lastScene && !nature.scenes[$0].steps.isEmpty }
        guard !fit.isEmpty, chance() < likely else { return nil }
        lastScene = fit[min(fit.count - 1, LNum.int(chance() * Double(fit.count)))]
        coming = nature.scenes[lastScene].steps
        return follow()
    }

    private mutating func follow() -> PetMove? {
        guard !coming.isEmpty else { return nil }
        let m = coming.removeFirst()
        act = m.act
        return m
    }

    /// Left to itself: what now, and for how long. `busy` is a session being recorded, which it joins in.
    public mutating func next(hour: Double, busy: Bool = false) -> PetMove {
        warmth = max(0.3, warmth - 0.02)
        idle = min(1, idle + 0.08)
        stroked = 0
        let night = PetMind.isNight(hour)
        if !night || busy {
            if let m = follow() { return m }
            if act != .sleep {
                var whens: Set<PetScene.When> = busy ? [.session] : [hour < 11 ? .morning : hour < 18 ? .day : .evening]
                if idle > 0.7, !busy { whens.insert(.alone) }
                if let m = scene(whens, 0.42) { return m }
            }
        } else {
            coming = []
        }
        // Each taste runs from half to one and a half times its usual.
        func taste(_ t: Double) -> Double { 0.5 + t }
        var choices: [(PetAct, Double)]
        if act == .sleep, !night {
            // It wakes the way anything does.
            choices = [(.stretch, 1)]
        } else if night, !busy {
            choices = act == .sleep ? [(.sleep, 1)] : [(.sleep, 0.75), (.sit, 0.2), (.stretch, 0.05)]
        } else if busy {
            choices = [(.lift, 4), (.hop, 1.5), (.wander, 2), (.drink, 1), (.sit, 1)]
        } else {
            let morning = hour < 10 ? 1.0 : 0
            choices = [(.sit, 5), (.wander, 1.9 * taste(nature.playful)), (.explore, 2.4 * taste(nature.curious)), (.swim, 0.9 * taste(nature.playful)), (.hop, 0.7 * taste(nature.playful)), (.wave, (0.4 + warmth * 0.6) * taste(1 - nature.shy)),
                       (.stretch, 0.5 + morning), (.lift, 0.6 * taste(nature.playful)), (.drink, 0.5),
                       (.cuddle, max(0, warmth - 0.5) * taste(nature.cuddly)), (.sleep, idle > 0.6 ? 0.9 * taste(nature.sleepy) : 0)]
            choices = choices.map { $0.0 == nature.favourite && $0.0 != .sleep && $0.0 != .sit ? ($0.0, $0.1 * 1.8) : $0 }
        }
        // Not the same trick twice running; sitting and sleeping are not tricks.
        if act != .sit, act != .sleep { choices = choices.map { $0.0 == act ? ($0.0, 0) : $0 } }
        let total = choices.reduce(0) { $0 + $1.1 }
        var pick = chance() * total
        var chosen = PetAct.sit
        for (a, w) in choices where w > 0 {
            chosen = a
            pick -= w
            if pick <= 0 { break }
        }
        act = chosen
        return PetMove(chosen, length(chosen))
    }

    /// Tapped, at a time in seconds.
    public mutating func poked(at t: Double) -> PetMove {
        let asleep = act == .sleep
        pokes = pokes.filter { t - $0 < 2.5 } + [t]
        idle = 0
        coming = []
        if asleep {
            // Woken: a long stretch before anything else.
            act = .stretch
        } else if pokes.count >= (nature.shy > 0.6 ? 4 : nature.playful > 0.7 ? 7 : 5) {
            // Enough of that. It takes itself off.
            pokes = []
            act = .wander
        } else {
            warmth = min(1, warmth + 0.03)
            if let m = scene([.touched], 0.45) { return m }
            let r = chance() * (1 + nature.playful + nature.cuddly)
            act = r < 0.5 + nature.playful * 0.6 ? .hop : r < 0.9 + nature.playful * 0.6 ? .wave : .glad
        }
        return PetMove(act, length(act))
    }

    /// Stroked for another `seconds`. Asleep, it sleeps on. Nil while nothing changes.
    public mutating func stroke(_ seconds: Double) -> PetMove? {
        idle = 0
        coming = []
        warmth = min(1, warmth + seconds * 0.12)
        stroked += seconds
        if act == .sleep || act == .cuddle { return nil }
        if stroked > 3.4 - nature.cuddly * 2.4 {
            stroked = 0
            act = .cuddle
            return PetMove(act, length(act))
        }
        if act == .glad { return nil }
        act = .glad
        return PetMove(act, length(act))
    }

    /// Put down after being carried.
    public mutating func landed() -> PetMove {
        idle = 0
        coming = []
        act = chance() < 0.5 ? .glad : .sit
        return PetMove(act, 1.4)
    }

    /// Something near it moved: it looks up, unless it is asleep or in the middle of something.
    public mutating func notices() -> Bool {
        idle = max(0, idle - 0.3)
        return act == .sit
    }
}
