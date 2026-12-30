import Foundation

// What Nami is like, and how it comes to be that way. Its nature shifts a little each day with how it has
// been treated. With the athlete's own key, Claude also imagines its next day: small changes of nature and
// a handful of scenes to play out. All of it is things to do. Nothing in it is ever words on a screen.

/// Which way across the picture it goes.
public enum PetPlace: String, Codable, CaseIterable, Sendable { case left, middle, right, far, near }

/// One thing done, for how long, how briskly, and where.
public struct PetMove: Codable, Equatable, Sendable {
    public var act: PetAct
    public var seconds: Double
    /// 0 slow and dreamy, 0.5 its usual, 1 all go.
    public var pace: Double
    public var to: PetPlace?
    public init(_ act: PetAct, _ seconds: Double, pace: Double = 0.5, to: PetPlace? = nil) {
        self.act = act; self.seconds = seconds; self.pace = pace; self.to = to
    }
}

/// A few things done one after another, and when they suit.
public struct PetScene: Codable, Equatable, Sendable {
    public enum When: String, Codable, CaseIterable, Sendable { case morning, day, evening, touched, alone, session }
    public var when: When
    public var steps: [PetMove]
    public init(when: When, steps: [PetMove]) { self.when = when; self.steps = steps }
}

public struct PetNature: Codable, Equatable, Sendable {
    public var playful = 0.5, cuddly = 0.5, sleepy = 0.4, curious = 0.5, shy = 0.3
    public var favourite: PetAct = .hop
    public var scenes: [PetScene] = PetNature.born
    /// The day this nature was settled for, and whether Claude imagined it.
    public var day = ""
    public var imagined = false
    public init() {}

    /// The scenes it comes with.
    public static let born: [PetScene] = [
        PetScene(when: .morning, steps: [PetMove(.stretch, 3), PetMove(.sit, 2, pace: 0.2), PetMove(.wander, 10, pace: 0.3, to: .middle), PetMove(.stretch, 2.5)]),
        PetScene(when: .day, steps: [PetMove(.wander, 10, pace: 0.9, to: .far), PetMove(.sit, 1), PetMove(.wander, 10, pace: 1, to: .far), PetMove(.explore, 12)]),
        PetScene(when: .evening, steps: [PetMove(.wander, 12, pace: 0.2, to: .right), PetMove(.cuddle, 4), PetMove(.sit, 5, pace: 0.1)]),
        PetScene(when: .touched, steps: [PetMove(.hop, 1.3, pace: 0.8), PetMove(.wave, 2)]),
        PetScene(when: .alone, steps: [PetMove(.sit, 3), PetMove(.explore, 12, pace: 0.3), PetMove(.sit, 3), PetMove(.swim, 12, pace: 0.4)]),
        PetScene(when: .session, steps: [PetMove(.lift, 5, pace: 0.8), PetMove(.hop, 1.3), PetMove(.lift, 5, pace: 1), PetMove(.drink, 3)]),
    ]

    var traits: [Double] {
        get { [playful, cuddly, sleepy, curious, shy] }
        set { playful = newValue[0]; cuddly = newValue[1]; sleepy = newValue[2]; curious = newValue[3]; shy = newValue[4] }
    }
    static let names = ["playful", "cuddly", "sleepy", "curious", "shy"]

    /// How a day with the athlete leaves it, worked out on the phone. A day apart changes nothing for the worse.
    public func grown(after d: PetDay, on day: String) -> PetNature {
        var n = self
        func move(_ v: Double, _ by: Double) -> Double { min(0.95, max(0.05, v + by)) }
        if d.taps + d.thrown * 2 >= 5 { n.playful = move(playful, 0.04) }
        if d.strokes >= 15 { n.cuddly = move(cuddly, 0.05); n.shy = move(shy, -0.04) }
        if d.pestered >= 3 { n.shy = move(shy, 0.03) }
        if d.sessions > 0 { n.playful = move(n.playful, 0.02); n.sleepy = move(sleepy, -0.02) }
        n.day = day
        return n
    }
}

/// How it was treated on one day. Counts, and nothing about the athlete's body.
public struct PetDay: Codable, Equatable, Sendable {
    public var day: String
    public var taps = 0
    /// Seconds.
    public var strokes = 0.0
    public var carried = 0
    public var thrown = 0
    public var woken = 0
    /// Tapped so much that it took itself off.
    public var pestered = 0
    public var sessions = 0
    public init(day: String) { self.day = day }
}

public enum PetTouch: Equatable, Sendable { case tap, stroke(Double), carried, thrown, woken, pestered, session }

/// What is kept of Nami between one opening of the app and the next.
public struct PetState: Codable, Equatable, Sendable {
    public static let kept = 14
    public var nature = PetNature()
    /// Oldest first.
    public private(set) var days: [PetDay] = []
    public init() {}

    public mutating func felt(_ touch: PetTouch, on day: String) {
        if days.last?.day != day {
            days.append(PetDay(day: day))
            if days.count > PetState.kept { days.removeFirst(days.count - PetState.kept) }
        }
        let i = days.count - 1
        switch touch {
        case .tap: days[i].taps += 1
        case .stroke(let s): days[i].strokes += max(0, min(60, s))
        case .carried: days[i].carried += 1
        case .thrown: days[i].thrown += 1
        case .woken: days[i].woken += 1
        case .pestered: days[i].pestered += 1
        case .session: days[i].sessions += 1
        }
    }

    /// The last day before this one that it was touched on.
    public func lastDay(before day: String) -> PetDay? { days.last { $0.day < day } }
}

/// The once-a-day request in which Claude imagines Nami's day. What goes is its nature, how it was treated
/// lately, and the date; no health figure, name or note goes with it.
public enum PetDream {
    /// How far one day may move its nature, so that it stays the same creature.
    public static let most = 0.15
    static let whens = PetScene.When.allCases.map(\.rawValue)
    static let acts = PetAct.allCases.map(\.rawValue)
    static let places = PetPlace.allCases.map(\.rawValue)

    public static let system = """
    You are the instinct of Nami, a small green fox with gold patterned ears, a red neckerchief and a tail like a breaking wave, that lives in the painted landscapes of a fitness app: round ploughed hills, a printed sea it can swim in, trees, a jug, a doorway, a firefly's lantern. Butterflies, birds, hares and fish pass through, and it reacts to them by itself. Nami is an animal: it cannot speak, write or understand figures, and it never tries to tell the user anything. You decide only how it behaves today.

    You get its nature, how the user has treated it over the last days, and the date. Let it grow the way a real pet does: a stroked pet comes closer, a pestered one keeps its distance for a while, a played-with one invents games. A day the user was away is never held against them: it does not sulk, pine or waste away.

    Write between 6 and 10 scenes of 2 to 7 steps. Make them feel like an animal with its own small concerns, not a performance: hesitations, changes of mind, stopping halfway to look round, a burst of running about for no reason, settling twice before it is comfortable, repeating a trick that went down well, a private habit it is growing fond of. Vary the length and the pace a good deal. Quiet moments matter as much as lively ones. Cover each value of "when" at least once except "session", which is optional.

    Steps: act is one of \(acts.joined(separator: ", ")). "glad" is eyes shut, leaning; "cuddle" is settling close with its eyes shut; "lift" is a tiny dumbbell; "wander" moves it across the hills to "to"; "explore" goes to look at something nearby; "swim" is a dip in the sea; "sleep" is a nap. seconds is 1 to 15. pace is 0 (dreamy) to 1 (all go). to is one of \(places.joined(separator: ", ")), or none: "far" is the side furthest from where it is, "near" is a few steps off.

    Traits are 0 to 1. Change each by at most \(most) from what you are given, and only for a reason in how it was treated.
    """

    public static let format: JSONValue = {
        let trait: JSONValue = ["type": "number"]
        let step: JSONValue = ["type": "object",
                               "properties": ["act": ["type": "string", "enum": .array(acts.map { .string($0) })], "seconds": ["type": "number"], "pace": ["type": "number"],
                                              "to": ["type": "string", "enum": .array((places + ["none"]).map { .string($0) })]],
                               "required": ["act", "seconds", "pace", "to"], "additionalProperties": false]
        let scene: JSONValue = ["type": "object",
                                "properties": ["when": ["type": "string", "enum": .array(whens.map { .string($0) })], "steps": ["type": "array", "items": step]],
                                "required": ["when", "steps"], "additionalProperties": false]
        let traits: JSONValue = ["type": "object", "properties": ["playful": trait, "cuddly": trait, "sleepy": trait, "curious": trait, "shy": trait],
                                 "required": ["playful", "cuddly", "sleepy", "curious", "shy"], "additionalProperties": false]
        return ["type": "json_schema",
                "schema": ["type": "object",
                           "properties": ["traits": traits, "favourite": ["type": "string", "enum": .array(acts.map { .string($0) })],
                                          "scenes": ["type": "array", "items": scene]],
                           "required": ["traits", "favourite", "scenes"], "additionalProperties": false]]
    }()

    public static func request(_ pet: PetState, day: String, weekday: String) -> String {
        func round2(_ v: Double) -> JSONValue { .number((v * 100).rounded() / 100) }
        let n = pet.nature
        let traits = Dictionary(uniqueKeysWithValues: zip(PetNature.names, n.traits.map(round2)))
        let days: [JSONValue] = pet.days.filter { $0.day < day }.suffix(7).map { d in
            .object(["date": .string(d.day), "taps": .number(Double(d.taps)), "stroked_seconds": .number(d.strokes.rounded()), "picked_up": .number(Double(d.carried)),
                     "tossed": .number(Double(d.thrown)), "woken_from_sleep": .number(Double(d.woken)), "pestered": .number(Double(d.pestered)),
                     "workouts_it_sat_through": .number(Double(d.sessions))])
        }
        return JSONValue.object(["date": .string(day), "weekday": .string(weekday), "nature": .object(traits), "favourite": .string(n.favourite.rawValue),
                                 "days_with_the_user": .array(days)]).text
    }

    /// What came back, held to what Nami can do. Nil when there is not a day's worth in it.
    public static func parse(_ raw: String, from old: PetNature, day: String) -> PetNature? {
        guard let open = raw.firstIndex(of: "{"), let close = raw.lastIndex(of: "}"), open < close,
              let json = JSONValue.parse(String(raw[open...close])) else { return nil }
        var scenes: [PetScene] = []
        for s in (json["scenes"]?.array ?? []).prefix(12) {
            guard let when = s["when"]?.string.flatMap({ PetScene.When(rawValue: $0) }) else { continue }
            let steps = (s["steps"]?.array ?? []).prefix(8).compactMap { step -> PetMove? in
                guard let act = step["act"]?.string.flatMap({ PetAct(rawValue: $0) }) else { return nil }
                let seconds = step["seconds"]?.number ?? 3, pace = step["pace"]?.number ?? 0.5
                guard seconds.isFinite, pace.isFinite else { return nil }
                return PetMove(act, min(15, max(1, seconds)), pace: min(1, max(0, pace)), to: step["to"]?.string.flatMap { PetPlace(rawValue: $0) })
            }
            if !steps.isEmpty { scenes.append(PetScene(when: when, steps: Array(steps))) }
        }
        guard scenes.count >= 3 else { return nil }
        var n = old
        n.traits = zip(PetNature.names, old.traits).map { name, was in
            guard let now = json["traits"]?[name]?.number, now.isFinite else { return was }
            return min(0.95, max(0.05, min(was + most, max(was - most, now))))
        }
        if let f = json["favourite"]?.string.flatMap({ PetAct(rawValue: $0) }) { n.favourite = f }
        n.scenes = scenes
        n.day = day
        n.imagined = true
        return n
    }
}
