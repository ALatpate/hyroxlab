import Foundation

/// Plum: a small furry creature that lives in the app. It has no words, wants nothing and knows none of
/// the athlete's figures. This is its mind: what it does next, left to itself, and how it takes being
/// touched. How any of it looks is the screen's business.
public enum PetAct: String, CaseIterable, Sendable {
    /// Sitting about, blinking and looking round.
    case sit
    /// Off somewhere else along the ledge.
    case wander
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
    private var pokes: [Double] = []
    private var stroked = 0.0
    private var seed: UInt64

    public init(seed: UInt64) { self.seed = seed | 1 }

    private mutating func chance() -> Double {
        seed ^= seed << 13; seed ^= seed >> 7; seed ^= seed << 17
        return Double(seed >> 11) / Double(1 << 53)
    }

    /// The hours it sleeps through, as its own habit.
    public static func isNight(_ hour: Double) -> Bool { hour >= 22 || hour < 6.5 }

    /// Seconds an act lasts before it thinks again.
    private mutating func length(_ a: PetAct) -> Double {
        let r = chance()
        switch a {
        case .sit: return 3.5 + r * 7
        case .wander: return 20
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

    /// Left to itself: what now, and for how long. `busy` is a session being recorded, which it joins in.
    public mutating func next(hour: Double, busy: Bool = false) -> (act: PetAct, seconds: Double) {
        warmth = max(0.3, warmth - 0.02)
        idle = min(1, idle + 0.08)
        stroked = 0
        let night = PetMind.isNight(hour)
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
            choices = [(.sit, 5), (.wander, 2.6), (.hop, 0.7), (.wave, 0.4 + warmth * 0.6), (.stretch, 0.5 + morning), (.lift, 0.6), (.drink, 0.5),
                       (.cuddle, max(0, warmth - 0.5)), (.sleep, idle > 0.6 ? 0.9 : 0)]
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
        return (chosen, length(chosen))
    }

    /// Tapped, at a time in seconds.
    public mutating func poked(at t: Double) -> (act: PetAct, seconds: Double) {
        let asleep = act == .sleep
        pokes = pokes.filter { t - $0 < 2.5 } + [t]
        idle = 0
        if asleep {
            // Woken: a long stretch before anything else.
            act = .stretch
        } else if pokes.count >= 5 {
            // Enough of that. It takes itself off.
            pokes = []
            act = .wander
        } else {
            warmth = min(1, warmth + 0.03)
            let r = chance()
            act = r < 0.5 ? .hop : r < 0.8 ? .wave : .glad
        }
        return (act, length(act))
    }

    /// Stroked for another `seconds`. Asleep, it sleeps on. Nil while nothing changes.
    public mutating func stroke(_ seconds: Double) -> (act: PetAct, seconds: Double)? {
        idle = 0
        warmth = min(1, warmth + seconds * 0.12)
        stroked += seconds
        if act == .sleep || act == .cuddle { return nil }
        if stroked > 2.2 {
            stroked = 0
            act = .cuddle
            return (act, length(act))
        }
        if act == .glad { return nil }
        act = .glad
        return (act, length(act))
    }

    /// Put down after being carried.
    public mutating func landed() -> (act: PetAct, seconds: Double) {
        idle = 0
        act = chance() < 0.5 ? .glad : .sit
        return (act, 1.4)
    }

    /// Something near it moved: it looks up, unless it is asleep or in the middle of something.
    public mutating func notices() -> Bool {
        idle = max(0, idle - 0.3)
        return act == .sit
    }
}
