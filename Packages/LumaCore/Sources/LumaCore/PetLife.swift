import Foundation

/// Nami out in a picture: where it is, what has caught its eye, and what it does about it. `PetMind` has
/// the moods; this has the legs and the eyes. It wanders the hills, swims, goes to look at what is there,
/// and watches, stalks and chases whoever turns up, who always get away.
public struct PetLife: Equatable, Sendable {
    public enum Event: Equatable, Sendable { case splash(PetSpot), shake, pounce, landed(Double), startled, caughtEye }

    enum Doing: Equatable, Sendable {
        case resting
        case going(PetSpot, look: PetThing?)
        case watching(Int)
        case chasing(Int)
    }

    public private(set) var field: PetField
    public private(set) var mind: PetMind
    public private(set) var at: PetSpot
    /// Off the ground: a hop, a pounce, or being carried.
    public private(set) var high = 0.0
    /// 1 to the right, -1 to the left.
    public private(set) var facing = 1.0
    /// The way its body points: 0 is towards the reader, a quarter turn is to the right.
    public var heading: Double { stride.heading }
    private var stride = PetStride()
    public private(set) var act: PetAct = .sit
    public private(set) var pace = 0.5
    /// How far it went in the last step, across and down.
    public private(set) var stepped = PetSpot(0, 0)
    /// What it is looking at, if anything has its eye.
    public private(set) var gaze: PetSpot?
    private var gazeAt: Int?
    public private(set) var guests: [PetGuest] = []
    public private(set) var isHeld = false
    public private(set) var isFalling = false
    public private(set) var isWet = false

    private var doing: Doing = .resting
    private var queue: [PetMove] = []
    private var left = 2.0
    private var vh = 0.0, vx = 0.0
    private var clock = 0.0
    private var gazeFor = 0.0
    /// When each thing here was last gone to see.
    private var seen: [Int: Double] = [:]
    private var pounces = 0
    /// Seconds before it will run after anything again.
    private var tired = 0.0
    private var noticeIn = 1.0
    private var wetFor = 0.0
    private var guestIn = 4.0
    private var wind = 0.0
    /// The weather it is out in.
    public var sky = SkyLook()
    /// How much rain its coat has taken since it last shook itself.
    private var rained = 0.0
    /// Seconds before it will stop to enjoy a gust again.
    private var aired = 6.0
    private var made = 0
    private var lastGuest: PetVisitor?
    private var events: [Event] = []
    private var seed: UInt64

    public init(field: PetField, nature: PetNature, seed: UInt64) {
        self.field = field
        self.seed = seed | 1
        mind = PetMind(seed: seed &* 31 &+ 7)
        mind.nature = nature
        at = PetSpot(0, 0)
        for _ in 0..<4 { _ = chance() }
        at = field.hold(PetSpot(40 + chance() * 310, 0))
        at = somewhere()
        isWet = field.isWet(at)
        guestIn = 3 + chance() * 4
        left = 0.8 + chance() * 2
        facing = chance() < 0.5 ? -1 : 1
        stride.heading = facing * 0.6
    }

    public var nature: PetNature {
        get { mind.nature }
        set { if newValue != mind.nature { mind.nature = newValue } }
    }

    public var isMoving: Bool {
        switch doing {
        case .going, .chasing: return !isHeld && !isFalling
        default: return false
        }
    }
    public var isChasing: Bool { if case .chasing = doing { return true }; return false }

    /// Where what it is looking at is from its own feet, close up: across, up, and towards the reader.
    public var sight: (x: Double, up: Double, z: Double)? {
        guard let gaze else { return nil }
        let k = field.size(at.y)
        if let g = guests.first(where: { $0.id == gazeAt }) { return ((g.at.x - at.x) / k, (g.high + 14 * field.size(g.at.y)) / k, (g.at.y - at.y) / PetField.lean / k) }
        // Above the hills it is in the sky; below their crest it lies on the ground.
        let crest = field.top(gaze.x)
        return ((gaze.x - at.x) / k, max(0, crest - gaze.y) / k, (max(crest, gaze.y) - at.y) / PetField.lean / k - (gaze.y < crest ? 30 : 0))
    }
    /// 0 on land to 1 afloat.
    public var afloat: Double { high > 0 || isHeld || isFalling ? 0 : field.depth(at) }

    /// What happened since this was last asked.
    public mutating func happened() -> [Event] { defer { events = [] }; return events }

    /// The picture itself changed: another night is being looked at.
    public mutating func move(to f: PetField) {
        guard f != field else { return }
        field = f
        at = f.hold(at)
        stride.speed = 0
        guests = []
        doing = .resting; left = 0.5
    }

    private mutating func chance() -> Double {
        seed ^= seed << 13; seed ^= seed >> 7; seed ^= seed << 17
        return Double(seed >> 11) / Double(1 << 53)
    }

    /// Anywhere on dry land, or in the water when there is hardly any land.
    private mutating func somewhere(from a: Double = 24, to b: Double = 366) -> PetSpot {
        var s = at
        for _ in 0..<8 {
            let x = a + chance() * (b - a), t = field.top(x)
            s = field.hold(PetSpot(x, t + chance() * (field.bottom(x) - t)))
            if !field.isWet(s), !field.hides(s) { return s }
        }
        return s
    }

    private mutating func water() -> PetSpot? {
        guard field.shore != nil else { return nil }
        for _ in 0..<12 {
            let x = 24 + chance() * 342
            guard let y = field.shoreline(x) else { return nil }
            let low = field.bottom(x)
            guard low > y + 4 else { continue }
            let s = field.hold(PetSpot(x, y + 4 + chance() * (low - y - 4)))
            if field.isWet(s) { return s }
        }
        return nil
    }

    // MARK: Making up its mind

    private mutating func think(_ hour: Double, _ busy: Bool, _ still: Bool) {
        var m = queue.isEmpty ? mind.next(hour: hour, busy: busy) : queue.removeFirst()
        if still, [.wander, .hop, .explore, .swim].contains(m.act) { m = PetMove(.sit, 6) }
        if !still, !busy, queue.isEmpty, sky.isHard, !isWet, chance() < (sky.storm ? 0.85 : 0.6), let s = shelter() {
            // Under a tree until it has passed, but never for good.
            act = .wander; pace = 0.85; left = 10
            go(s, look: nil)
            queue = [PetMove(.sit, 9 + chance() * 10)] + (chance() < 0.4 ? [PetMove(.sleep, 12)] : [])
            return
        }
        // Snow is to be jumped in.
        if !still, sky.snow > 0.25, !isWet, m.act == .sit || m.act == .wander, chance() < 0.3 { m = PetMove(.hop, 1.2, pace: 0.9); queue.append(PetMove(.glad, 1.6)) }
        // The sea is no place for a dumbbell.
        if isWet, m.act == .lift || m.act == .stretch { m.act = .wave }
        // It does not lie about in the water for ever, unless there is little else.
        if isWet, wetFor > 14, queue.isEmpty, m.act != .sleep, field.place != .sleep { m = PetMove(.wander, 14, pace: 0.6) }
        begin(m)
    }

    private mutating func begin(_ m: PetMove) {
        act = m.act
        pace = m.pace
        left = m.seconds
        doing = .resting
        switch m.act {
        case .wander:
            var to: PetSpot
            switch m.to {
            case .left?: to = somewhere(from: 20, to: 110)
            case .middle?: to = somewhere(from: 140, to: 250)
            case .right?: to = somewhere(from: 280, to: 370)
            case .far?: to = at.x < 195 ? somewhere(from: 260, to: 370) : somewhere(from: 20, to: 130)
            case .near?: to = somewhere(from: max(20, at.x - 60), to: min(370, at.x + 60))
            case nil: to = somewhere()
            }
            if to.far(at) < 24 { to = somewhere() }
            go(to, look: nil)
        case .explore:
            guard let i = curiosity() else { act = .sit; left = 3; return }
            seen[i] = clock
            go(field.hold(field.things[i].from), look: field.things[i])
        case .swim:
            guard let s = water() else { begin(PetMove(.explore, 14, pace: m.pace)); return }
            go(s, look: nil)
            if queue.isEmpty { queue = [PetMove(.glad, 1.8), PetMove(.swim, 14, pace: 0.4)] + (chance() < 0.5 ? [PetMove(.wave, 2)] : []) }
            // A swim is a few lengths and out again.
            if wetFor > 9 { queue = [] }
        case .hop:
            vh = 78 + 44 * m.pace
        default: break
        }
    }

    private mutating func go(_ to: PetSpot, look: PetThing?) {
        doing = .going(to, look: look)
        left = 26
        if abs(to.x - at.x) > 2 { facing = to.x > at.x ? 1 : -1 }
    }

    /// The nearest tree to sit under.
    private func shelter() -> PetSpot? {
        let all = field.things.filter { $0.kind == .tree || $0.kind == .fruitTree || $0.kind == .door }.map(\.from)
        return all.min { $0.far(at) < $1.far(at) }.map { field.hold($0) }
    }

    /// Which thing here it would most like to see: something near, that it has not seen for a while.
    private mutating func curiosity() -> Int? {
        var best: (Int, Double)?
        for i in field.things.indices {
            let fresh = seen[i].map { min(1, (clock - $0) / 90) } ?? 1
            let score = (0.15 + fresh) * (1 - field.things[i].from.far(at) / 700) * (0.4 + chance())
            if score > (best?.1 ?? 0) { best = (i, score) }
        }
        return best?.0
    }

    /// Got to something: what it does there.
    private mutating func meet(_ t: PetThing) {
        gaze = t.at; gazeAt = nil; gazeFor = 9
        if abs(t.at.x - at.x) > 3 { facing = t.at.x > at.x ? 1 : -1 }
        let r = chance()
        switch t.kind {
        case .tree: queue = r < 0.5 ? [PetMove(.stretch, 2.6), PetMove(.sit, 2)] : [PetMove(.sit, 2.5), PetMove(.glad, 1.6)]
        case .fruitTree: queue = r < 0.5 ? [PetMove(.sit, 1.6), PetMove(.hop, 1.2, pace: 1), PetMove(.hop, 1.2, pace: 1), PetMove(.sit, 2)] : [PetMove(.stretch, 2.8), PetMove(.sleep, 12)]
        case .jug: queue = [PetMove(.sit, 1.2), PetMove(.drink, 4), PetMove(.glad, 1.6)]
        case .door: queue = [PetMove(.sit, 4), PetMove(.wave, 2)]
        case .runner: queue = r < 0.6 ? [PetMove(.lift, 5, pace: 0.8), PetMove(.hop, 1.2)] : [PetMove(.hop, 1.1, pace: 0.6), PetMove(.hop, 1.1, pace: 0.8), PetMove(.wave, 2)]
        case .firefly: queue = [PetMove(.sit, 2.2), PetMove(.hop, 1.2, pace: 1), PetMove(.sit, 1), PetMove(.hop, 1.2, pace: 1), PetMove(.glad, 1.8)]
        case .sky: queue = [PetMove(.sit, 4), r < 0.4 ? PetMove(.wave, 2) : PetMove(.sit, 2)]
        case .tiles: queue = [PetMove(.hop, 1, pace: 0.4), PetMove(.hop, 1, pace: 0.4), PetMove(.glad, 1.6)]
        }
        doing = .resting
        act = .sit
        left = 0.5
    }

    // MARK: Time

    /// `wind` is the wind where it stands, -1 to 1. `still` is Reduce Motion: it stays put, and nobody comes.
    public mutating func step(_ dt: Double, hour: Double, busy: Bool = false, wind: Double = 0, still: Bool = false) {
        guard dt > 0, dt.isFinite else { return }
        let dt = min(0.1, dt)
        clock += dt
        self.wind = wind
        aired = max(0, aired - dt)
        let was = at
        if still { guests = [] } else { 
            visit(dt, hour)
            for i in guests.indices {
                var g = guests[i]
                move(&g, dt)
                guests[i] = g
            }
        }
        guests.removeAll { $0.mood == .gone }
        tired = max(0, tired - dt)
        if gazeFor > 0 { gazeFor -= dt; if gazeFor <= 0 { gaze = nil; gazeAt = nil } }
        if isHeld || isFalling { stride.face(facing * 0.9, dt) }
        if isHeld { stepped = PetSpot(0, 0); return }
        if isFalling { fall(dt); stepped = PetSpot(0, 0); return }
        if high > 0 || vh > 0 {
            vh -= 330 * dt
            high += vh * dt
            if high <= 0 {
                events.append(.landed(-vh)); high = 0; vh = 0
                if isWet { events.append(.splash(at)) }
            }
        }
        left -= dt
        if !still { notice(dt) }
        switch doing {
        case .resting:
            if abs(wind) > 0.66, aired <= 0, act == .sit, high <= 0, !still {
                // Nose into the wind, eyes shut.
                aired = 22
                facing = wind > 0 ? -1 : 1
                act = .glad; left = 1.8
            }
            if left <= 0, high <= 0 { think(hour, busy, still) }
        case .going(let to, let look):
            let there = walk(to, dt)
            if there || left <= 0 {
                if let look, there { meet(look) } else { doing = .resting; act = .sit; left = 0.2 + chance() * 0.8 }
            }
        case .watching(let id):
            guard let g = guests.first(where: { $0.id == id }) else { doing = .resting; left = 0.6; break }
            look(at: g)
            if left <= 0 { decide(g) }
        case .chasing(let id):
            guard let i = guests.firstIndex(where: { $0.id == id }), left > 0 else { enough(); break }
            chase(i, dt)
        }
        if !isMoving, act != .sleep, !still { turnTo(dt) }
        if !still { keepApart(dt) }
        // A wet coat is shaken out now and then.
        if !still, sky.rain > 0.1, !isWet, high <= 0 {
            rained += sky.rain * dt
            if rained > 7, !isMoving, act != .sleep { rained = 0; events.append(.shake) }
        }
        let wet = field.isWet(at)
        wetFor = wet ? wetFor + dt : 0
        if wet != isWet {
            isWet = wet
            events.append(wet ? .splash(at) : .shake)
        }
        stepped = PetSpot(at.x - was.x, at.y - was.y)
    }

    /// One step towards a spot. True once it is there.
    private mutating func walk(_ to: PetSpot, _ dt: Double) -> Bool {
        // From a stroll, through a trot, to flat out.
        let top = (15 + 85 * pow(max(0, pace), 1.6)) * (isWet ? 0.6 : 1)
        let there = stride.go(&at, to: to, top: top, in: field, dt)
        if abs(sin(stride.heading)) > 0.2 { facing = stride.heading > 0 ? 1 : -1 }
        return there
    }

    /// Standing about, it comes round towards what has its eye, but never quite turns its back.
    private mutating func turnTo(_ dt: Double) {
        var want = facing * 0.6
        if let s = sight { want = max(-1.25, min(1.25, atan2(s.x, max(4, s.z + 30)))) }
        guard abs(PetStride.round(want - stride.heading)) > (gaze == nil ? 0.05 : 0.35) || abs(stride.turning) > 0.1 else { stride.speed = 0; return }
        stride.face(want, dt)
    }

    /// Nobody walks through anybody: too near, they make room.
    private mutating func keepApart(_ dt: Double) {
        guard high < 12 else { return }
        for i in guests.indices {
            guard let girth = guests[i].girth, guests[i].at.x > 14, guests[i].at.x < 376 else { continue }
            let k = field.size(at.y), need = 17 + girth
            var x = (guests[i].at.x - at.x) / k, z = (guests[i].at.y - at.y) / PetField.lean / k
            var d = (x * x + z * z).squareRoot()
            guard d < need else { continue }
            if d < 0.5 { x = facing; z = 0; d = 1 }
            let by = min(need - d, 95 * dt), mine = act == .sleep || !isMoving ? 0.0 : 0.4
            let to = PetSpot(guests[i].at.x + x / d * by * (1 - mine) * k, guests[i].at.y + z / d * by * (1 - mine) * k * PetField.lean)
            let on = field.hold(to)
            // With a wall at its back it is the other who gives way.
            if abs(on.x - to.x) + abs(on.y - to.y) < 3 { guests[i].at = on }
            let me = field.hold(PetSpot(at.x - x / d * by * mine * k, at.y - z / d * by * mine * k * PetField.lean))
            if abs(me.y - at.y) < 3 { at = me }
        }
    }

    // MARK: Whoever turns up

    private mutating func look(at g: PetGuest) {
        gaze = PetSpot(g.at.x, g.at.y - g.high); gazeAt = g.id; gazeFor = 0.6
        if abs(g.at.x - at.x) > 6 { facing = g.at.x > at.x ? 1 : -1 }
    }

    private mutating func notice(_ dt: Double) {
        noticeIn -= dt
        guard noticeIn <= 0 else { return }
        noticeIn = 0.6 + chance() * 0.7
        guard high <= 0, act != .sleep, !guests.isEmpty else { return }
        switch doing {
        case .watching, .chasing: return
        case .going(_, let look): if look != nil, chance() < 0.6 { return }
        case .resting: break
        }
        let near = guests.filter { $0.mood != .leaving && $0.mood != .perched && $0.at.x > 6 && $0.at.x < 384 }.min { $0.at.far(at) < $1.at.far(at) }
        guard let g = near else { return }
        // A shooting star is gone before it can be thought about.
        guard g.kind == .star || g.kind == .leaper || g.kind == .soarer || chance() < (tired > 0 ? 0.12 : 0.35 + 0.5 * nature.curious) else { return }
        queue = []
        act = .sit
        doing = .watching(g.id)
        left = 0.6 + chance() * 1.4 + nature.shy
        look(at: g)
        events.append(.caughtEye)
        if g.kind == .star { queue = [PetMove(.hop, 1.2, pace: 1), PetMove(.wave, 2)]; gazeFor = 2.5; doing = .resting; left = 0.9 }
    }

    private mutating func decide(_ g: PetGuest) {
        if g.kind == .stroller {
            // Someone slow is someone to go and sit with.
            if chance() < 0.8 {
                act = .wander; pace = 0.55; queue = [PetMove(.glad, 2.4), PetMove(.wave, 1.9), PetMove(.sit, 3)]
                go(field.hold(PetSpot(g.at.x + (at.x < g.at.x ? -40 : 40) * field.size(g.at.y), g.at.y + 2)), look: nil)
                return
            }
        } else if g.kind == .soarer {
            // It runs along underneath for as long as it can.
            act = .wander; pace = 0.9; queue = [PetMove(.hop, 1.2, pace: 1), PetMove(.wave, 2)]
            go(field.hold(PetSpot(at.x + g.facing * 130, at.y)), look: nil)
            gazeFor = 3
            return
        } else if g.kind == .leaper {
            // To the water's edge, to see where it went.
            if chance() < 0.7, let y = field.shoreline(g.at.x) { act = .wander; pace = 0.7; queue = [PetMove(.sit, 2.4), PetMove(.wave, 1.8)]; go(field.hold(PetSpot(g.at.x, y - 4)), look: nil); return }
        } else if tired <= 0, chance() < 0.40 + 0.55 * nature.playful {
            doing = .chasing(g.id)
            act = .wander
            pounces = 0
            // It creeps up first, then goes.
            pace = 0.2
            left = 7 + chance() * 5
            return
        }
        tired = max(tired, 3)
        doing = .resting; act = .sit; left = 1 + chance() * 2
    }

    private mutating func chase(_ i: Int, _ dt: Double) {
        let g = guests[i], k = field.size(at.y), d = PetStride.gap(g.at, at, k) * k
        look(at: g)
        if g.mood == .leaving || g.mood == .perched { enough(); return }
        if high > 0 {
            // Through the air, the way it was going.
            let on = field.hold(PetSpot(at.x + sin(stride.heading) * 52 * k * dt, at.y + cos(stride.heading) * 52 * k * PetField.lean * dt))
            if abs(on.y - at.y) < 3 { at = on }
            return
        }
        if pace < 0.5, d < 84 || left < 6 { pace = 0.95; events.append(.startled) }
        _ = walk(field.hold(g.at), dt)
        let reach = 38 * k + 4
        guard d < reach, g.high < 70 else { return }
        pounces += 1
        events.append(.pounce)
        vh = g.kind == .fruit ? 40 : 92
        if g.kind == .fruit {
            // Batted along.
            guests[i].vx = facing * (46 + chance() * 40); guests[i].vh = 46 + chance() * 26; guests[i].left = 9
        } else {
            var got = guests[i]
            flee(&got)
            guests[i] = got
        }
        if Double(pounces) >= 1.5 + nature.playful * 3 { left = min(left, 1.2) }
    }

    /// The chase is over. It never minds.
    private mutating func enough() {
        tired = 9 + chance() * 12
        doing = .resting
        act = pounces > 0 ? .glad : .sit
        queue = pounces > 0 && chance() < 0.4 ? [PetMove(.wave, 1.9)] : []
        left = 1.6
        pounces = 0
    }

    private mutating func flee(_ g: inout PetGuest) {
        g.mood = .fleeing
        g.left = 1.8 + chance()
        let away = g.at.x > at.x ? 1.0 : -1.0
        var x = g.at.x + away * (70 + chance() * 60)
        // Cornered, it doubles back.
        if x < 16 || x > 374 { x = g.at.x - away * (90 + chance() * 60) }
        let s = field.hold(PetSpot(x, g.at.y + (chance() - 0.5) * 90))
        g.goal = field.hides(s) ? field.hold(PetSpot(x, 420)) : s
        g.goalHigh = g.flies ? 56 + chance() * 36 : 0
        if g.kind == .bird { g.mood = .leaving; g.goal = PetSpot(away > 0 ? 440 : -50, s.y); g.goalHigh = 170 }
    }

    /// Now and then someone comes by. Never more than two at once.
    private mutating func visit(_ dt: Double, _ hour: Double) {
        guestIn -= dt
        guard guestIn <= 0 else { return }
        guestIn = 9 + chance() * 17
        guard guests.count < 2 else { return }
        var kinds = field.visitors
        if PetMind.isNight(hour) { kinds = kinds.map { $0 == .momo ? .yume : $0 }.filter(\.isUpAtNight) }
        kinds = kinds.filter { k in !guests.contains { $0.kind == k.kind } }
        // In rain, snow or a gale nobody with thin wings comes by.
        if sky.keepsWingsHome { kinds.removeAll { [.flutterer, .bird, .star].contains($0.kind) } }
        // The great ones are a rare sight.
        if chance() > 0.3 { kinds.removeAll { $0.kind == .soarer } }
        if let lastGuest, Set(kinds).count > 1 { kinds.removeAll { $0 == lastGuest } }
        guard !kinds.isEmpty else { return }
        let who = kinds[min(kinds.count - 1, LNum.int(chance() * Double(kinds.count)))]
        lastGuest = who
        made += 1
        let side = chance() < 0.5
        let edge = side ? -18.0 : 408.0
        let to = somewhere()
        var g = PetGuest(id: made, who: who, at: PetSpot(edge, to.y), high: 0, goal: to)
        g.facing = side ? 1 : -1
        g.stride.heading = g.facing * 1.4
        switch who.kind {
        case .flutterer: g.high = 50 + chance() * 50; g.goalHigh = 24 + chance() * 30; g.stay = 26 + chance() * 22; g.left = 5
        case .bird: g.high = 120 + chance() * 40; g.stay = 14 + chance() * 12; g.left = 12
        case .runner: g.at.y = field.hold(PetSpot(edge, to.y)).y; g.stay = 24 + chance() * 18; g.left = 14
        case .stroller: g.at.y = field.hold(PetSpot(edge, to.y)).y; g.stay = 40 + chance() * 24; g.left = 24
        case .soarer: g.at.y = field.hold(PetSpot(195, 0)).y; g.at.x = side ? -40 : 430; g.high = field.place == .lab ? 150 : 120 + chance() * 40; g.stay = 30
        case .leaper:
            guard let s = water() else { return }
            let y = field.bottom(s.x)
            g.at = PetSpot(s.x, y + 6); g.goal = g.at; g.stay = 6; g.vh = 128 + chance() * 34
            g.vx = (s.x < 195 ? 1 : -1) * (26 + chance() * 20)
            events.append(.splash(g.at))
        case .fruit:
            guard !field.fruit.isEmpty else { return }
            let f = field.fruit[min(field.fruit.count - 1, LNum.int(chance() * Double(field.fruit.count)))]
            fall(from: f)
            return
        case .star:
            g.at = PetSpot(side ? 60 + chance() * 80 : 250 + chance() * 80, 70 + chance() * 60); g.vx = side ? 230 : -230; g.vy = 90; g.stay = 0.9
        }
        guests.append(g)
    }

    /// A fruit lets go of its tree.
    private mutating func fall(from f: PetSpot) {
        made += 1
        let ground = field.hold(PetSpot(f.x, max(f.y + 20, field.place == .fuel ? 396 : f.y + 24)))
        var g = PetGuest(id: made, who: .fruit, at: ground, high: max(0, ground.y - f.y), goal: ground)
        g.stay = 26; g.vx = (chance() - 0.3) * 26; g.left = 9
        guests.append(g)
    }

    private mutating func move(_ g: inout PetGuest, _ dt: Double) {
        g.age += dt
        g.left -= dt
        defer { point(&g, dt) }
        switch g.kind {
        case .flutterer: flutter(&g, dt)
        case .bird: fly(&g, dt)
        case .runner: lope(&g, dt)
        case .stroller: stroll(&g, dt)
        case .soarer:
            g.vx = g.facing * 46
            g.at.x += g.vx * dt
            g.vh = cos(g.age * 0.9) * 13
            g.high += g.vh * dt
            if g.at.x < -44 || g.at.x > 434 { g.mood = .gone }
        case .leaper:
            g.vh -= 210 * dt; g.high += g.vh * dt; g.at.x += g.vx * dt
            g.facing = g.vx < 0 ? -1 : 1
            if g.high < 0, g.vh < 0 {
                events.append(.splash(g.at))
                // Up again, or away.
                if g.age < 3, g.at.x > 40, g.at.x < 350, chance() < 0.6 { g.high = 0; g.vh = 96 + chance() * 40; g.at.y = field.bottom(g.at.x) + 6 } else { g.mood = .gone }
            }
        case .fruit:
            g.vh -= 330 * dt; g.high += g.vh * dt
            if g.high <= 0 { g.high = 0; g.vh = g.vh < -40 ? -g.vh * 0.38 : 0 }
            // It rolls downhill and slows.
            let s = PetSpot(g.at.x + g.vx * dt, g.at.y + (g.high > 0 ? 0 : min(16, abs(g.vx) * 0.25) * dt)), on = field.hold(s)
            if on.x != s.x { g.vx = -g.vx * 0.6 }
            g.at = on
            g.vx *= 1 - min(1, dt * (g.high > 0 ? 0.1 : 0.7))
            if field.isWet(g.at) { events.append(.splash(g.at)); g.mood = .gone }
            if g.age > g.stay || g.left < 0 { g.mood = .gone }
        case .star:
            g.at.x += g.vx * dt; g.at.y += g.vy * dt
            if g.age > g.stay { g.mood = .gone }
        }
        if !(g.at.x.isFinite && g.at.y.isFinite && g.high.isFinite) { g.mood = .gone }
    }

    /// Which way its body points, for those that do not go by their feet.
    private func point(_ g: inout PetGuest, _ dt: Double) {
        let calm = g.mood == .resting || g.mood == .perched
        switch g.kind {
        case .runner, .stroller: if calm { g.stride.face(g.facing * 0.55, dt) }
        case .flutterer: g.stride.face(calm ? g.facing * 0.6 : max(-1.3, min(1.3, atan2(g.vx, 12 + max(-6, g.vy)))), dt, quick: 5)
        case .bird: g.stride.face(calm ? g.facing * 0.75 : g.facing * 1.35, dt, quick: calm ? 9 : 4)
        case .leaper, .soarer: g.stride.face(g.facing * 1.25, dt, quick: 6)
        case .fruit, .star: break
        }
    }

    private mutating func flutter(_ g: inout PetGuest, _ dt: Double) {
        if g.mood == .perched {
            guard !isHeld, !isFalling, !isMoving, g.left > 0 else { g.mood = .fleeing; flee(&g); return }
            // Between its ears.
            let k = field.size(at.y)
            g.at = PetSpot(at.x + sin(stride.heading) * 9 * k, at.y + 0.5 + max(0, cos(stride.heading)) * 9 * k * PetField.lean)
            g.high = (act == .sleep ? 21 : 36) * k + high; g.vx = 0
            return
        }
        if g.mood == .resting, g.left <= 0 || (at.far(g.at) < 34 && isMoving && !isChasing) { g.mood = .about; g.goal = somewhere(); g.goalHigh = 30 + chance() * 34; g.left = 5 }
        if g.mood == .resting { g.high = max(0, g.high - 40 * dt); g.vx = 0; return }
        if g.age > g.stay, g.mood == .about { g.mood = .leaving; g.goal = PetSpot(g.at.x < 195 ? -40 : 430, g.at.y); g.goalHigh = 120 }
        let dx = g.goal.x - g.at.x, dy = g.goal.y - g.at.y, d = max(1, (dx * dx + dy * dy).squareRoot())
        let speed = g.mood == .fleeing ? 78.0 : g.mood == .leaving ? 44 : 27
        // It never flies straight at anything.
        let drift = sin(g.age * 2.3 + Double(g.id)) * 20, bob = sin(g.age * 5.1) * 15
        g.vx += (dx / d * speed + drift - g.vx) * min(1, dt * 3.5)
        g.vy += (dy / d * speed * 0.7 - g.vy) * min(1, dt * 3)
        // Something so light goes partly where the wind goes.
        g.at.x += (g.vx + (g.mood == .leaving ? 0 : wind * 17)) * dt; g.at.y += g.vy * dt
        g.high = max(2, g.high + ((g.goalHigh - g.high) * 1.6 + bob) * dt)
        if abs(g.vx) > 4 { g.facing = g.vx > 0 ? 1 : -1 }
        if g.mood == .leaving { if g.at.x < -30 || g.at.x > 420 { g.mood = .gone }; return }
        guard d < 12 || g.left <= 0 else { return }
        let r = chance()
        if g.mood == .about, r < 0.30, !isMoving, high <= 0, !isWet, [.sit, .sleep, .glad].contains(act), at.far(g.at) < 130 {
            // On its nose.
            g.mood = .perched; g.left = 2.6 + chance() * 2
            if act != .sleep { act = .glad; doing = .resting; queue = [PetMove(.wave, 1.8)]; left = g.left }
        } else if g.mood == .about, r < 0.62 {
            g.mood = .resting; g.left = 2.5 + chance() * 3
        } else {
            g.mood = .about; g.goal = somewhere(); g.goalHigh = 22 + chance() * 40; g.left = 4 + chance() * 3
        }
    }

    private mutating func fly(_ g: inout PetGuest, _ dt: Double) {
        if g.mood == .resting {
            // Pecking about, until it is time to go or someone runs up.
            if at.far(g.at) < 42, isMoving || isHeld { flee(&g); return }
            if g.left <= 0 {
                if g.age > g.stay { g.mood = .leaving; g.goal = PetSpot(g.facing > 0 ? 440 : -50, g.at.y); g.goalHigh = 170; return }
                g.left = 0.7 + chance() * 1.6
                if chance() < 0.35 { g.facing = -g.facing }
                g.vh = 34
                g.vx = g.facing * 16
            }
            g.vh -= 260 * dt; g.high = max(0, g.high + g.vh * dt)
            if g.high <= 0 { g.vh = 0; g.vx = 0 }
            let s = field.hold(PetSpot(g.at.x + g.vx * dt, g.at.y))
            g.at = field.isWet(s) ? g.at : s
            return
        }
        let dx = g.goal.x - g.at.x, away = g.mood == .leaving || g.mood == .fleeing
        if abs(dx) > 1 { g.facing = dx > 0 ? 1 : -1 }
        let speed = away ? 120.0 : min(95, 30 + abs(dx))
        g.vx = g.facing * speed
        g.at.x += abs(dx) < speed * dt ? dx : g.vx * dt
        g.at.y += (g.goal.y - g.at.y) * min(1, dt * 1.5)
        // It comes down as it comes near.
        let want = away ? g.goalHigh : min(150, abs(dx) * 0.75)
        g.high += (want - g.high) * min(1, dt * (away ? 1.4 : 3))
        if away { if g.at.x < -40 || g.at.x > 430 { g.mood = .gone }; return }
        if abs(dx) < 2, g.high < 4 { g.high = 0; g.mood = .resting; g.left = 1; g.vh = 0; g.vx = 0 }
    }

    private mutating func lope(_ g: inout PetGuest, _ dt: Double) {
        if g.mood == .resting {
            g.high = 0
            if PetStride.gap(at, g.at, field.size(at.y)) < 44, isMoving { flee(&g); return }
            guard g.left <= 0 else { return }
            if g.age > g.stay { g.mood = .leaving; g.goal = PetSpot(g.at.x < 195 ? -30 : 420, g.at.y) } else { g.mood = .about; g.goal = somewhere(); g.left = 14 }
        }
        if g.mood == .leaving { if leave(&g, 58, dt) { g.mood = .gone }; return }
        if amble(&g, g.mood == .fleeing ? 108 : 48, dt) || g.left <= 0 { g.mood = .resting; g.left = 2.4 + chance() * 5 }
    }

    /// On its way somewhere on its own feet. True once it is there.
    private func amble(_ g: inout PetGuest, _ top: Double, _ dt: Double) -> Bool {
        g.high = 0
        let x = g.at.x
        // It comes in from beyond the edge, where there is no ground to speak of.
        guard x >= 14, x <= 376 else {
            g.stride.speed = top; g.stride.face(g.facing * 1.4, dt); g.stride.speed = top
            g.vx = g.facing * top * field.size(g.at.y)
            g.at.x += g.vx * dt
            if g.at.x >= 14, g.at.x <= 376 { g.at = field.hold(g.at) }
            return false
        }
        let there = g.stride.go(&g.at, to: g.goal, top: top, in: field, dt)
        g.vx = (g.at.x - x) / dt
        if abs(sin(g.stride.heading)) > 0.2 { g.facing = g.stride.heading > 0 ? 1 : -1 }
        return there
    }

    /// Off out of the picture. True once it has gone.
    private func leave(_ g: inout PetGuest, _ top: Double, _ dt: Double) -> Bool {
        let way = g.goal.x < g.at.x ? -1.0 : 1.0, edge = way < 0 ? 15.0 : 375
        if g.at.x > 15.5, g.at.x < 374.5 {
            g.goal = PetSpot(way < 0 ? -34 : 424, g.goal.y)
            let to = g.goal
            g.goal = field.hold(PetSpot(edge, g.at.y))
            _ = amble(&g, top, dt)
            g.goal = to
            if PetStride.gap(g.at, field.hold(PetSpot(edge, g.at.y)), 1) < 6 { g.at.x = edge - way * -0.6 }
            return false
        }
        g.facing = way
        g.stride.face(way * 1.4, dt); g.stride.speed = top
        g.vx = way * top * field.size(g.at.y)
        g.at.x += g.vx * dt
        return g.at.x < -28 || g.at.x > 418
    }

    /// A slow walk with a good many stops, untroubled by anyone.
    private mutating func stroll(_ g: inout PetGuest, _ dt: Double) {
        if g.mood == .resting {
            g.vx = 0
            if abs(at.x - g.at.x) > 4, at.far(g.at) < 60 { g.facing = at.x > g.at.x ? 1 : -1 }
            guard g.left <= 0 else { return }
            if g.age > g.stay { g.mood = .leaving; g.goal = PetSpot(g.at.x < 195 ? -34 : 424, g.at.y) } else { g.mood = .about; g.goal = somewhere(from: max(20, g.at.x - 110), to: min(370, g.at.x + 110)); g.left = 20 }
        }
        if g.mood == .leaving { if leave(&g, 26, dt) { g.mood = .gone }; return }
        if amble(&g, 17, dt) || g.left <= 0 { g.mood = .resting; g.left = 4 + chance() * 6 }
    }

    // MARK: A hand

    /// Tapped, at `t` seconds.
    public mutating func poke(at t: Double) -> PetTouch {
        let slept = act == .sleep
        let m = mind.poked(at: t)
        queue = slept ? [PetMove(.glad, 1.4)] : []
        gaze = nil
        begin(m)
        return slept ? .woken : m.act == .wander && mind.coming.isEmpty ? .pestered : .tap
    }

    /// Stroked for another moment. True when it does something new about it.
    public mutating func stroke(_ seconds: Double) -> Bool {
        guard high <= 0 else { return false }
        if let m = mind.stroke(seconds) { queue = []; begin(m); return true }
        if act == .glad || act == .cuddle { left = max(left, 1) }
        return false
    }

    /// Somewhere else in the picture was tapped: it looks, and comes to see what that was.
    public mutating func call(to p: PetSpot) {
        guard !isHeld, !isFalling else { return }
        for i in guests.indices where guests[i].at.far(p) < 60 || PetSpot(guests[i].at.x, guests[i].at.y - guests[i].high).far(p) < 44 {
            var g = guests[i]
            guard g.flies || g.kind == .bird || g.kind == .runner, g.mood != .leaving else { continue }
            flee(&g)
            guests[i] = g
        }
        // Tap the fruit and it comes down.
        if guests.count < 2, let f = field.fruit.first(where: { $0.far(p) < 20 }) { fall(from: f) }
        let slept = act == .sleep
        noticeIn = 5
        if slept { _ = mind.poked(at: clock) } else { _ = mind.notices() }
        let to = field.hold(p), above = p.y < field.top(to.x) - 14
        queue = (slept ? [] : above ? [PetMove(.hop, 1.2, pace: 1), PetMove(.sit, 2)] : [PetMove(.sit, 1.4), PetMove(.wave, 1.9)])
        gaze = p; gazeAt = nil; gazeFor = 4
        if abs(p.x - at.x) > 4 { facing = p.x > at.x ? 1 : -1 }
        events.append(.caughtEye)
        if slept { act = .stretch; doing = .resting; left = 2.4; return }
        act = .wander
        pace = 0.55 + nature.playful * 0.4
        go(to, look: nil)
    }

    /// Something in the picture has just changed: it goes to see.
    public mutating func stir(_ kind: PetThing.Kind) {
        guard act != .sleep, !isHeld, !isFalling, high <= 0, let i = field.things.firstIndex(where: { $0.kind == kind }) else { return }
        seen[i] = clock
        queue = []
        act = .explore; pace = 0.85
        gaze = field.things[i].at; gazeAt = nil; gazeFor = 4
        events.append(.caughtEye)
        go(field.hold(field.things[i].from), look: field.things[i])
    }

    /// Picked up, or carried on. `p` is where its feet hang.
    public mutating func carry(to p: PetSpot) {
        isHeld = true; isFalling = false
        doing = .resting; queue = []; gaze = nil; act = .hop
        at.x = min(376, max(14, p.x))
        at = field.hold(PetSpot(at.x, max(at.y, p.y)))
        high = max(0, at.y - p.y)
    }

    /// Let go of, at a speed across and upwards.
    public mutating func drop(across: Double, up: Double) -> PetTouch {
        isHeld = false; isFalling = true
        vx = min(420, max(-420, across)); vh = min(300, max(-240, up))
        return (across * across + up * up).squareRoot() > 240 ? .thrown : .carried
    }

    private mutating func fall(_ dt: Double) {
        vh -= 720 * dt
        high += vh * dt
        let x = at.x + vx * dt
        if x < 14 || x > 376 { vx = -vx * 0.5 }
        let on = field.hold(PetSpot(x, at.y))
        // Higher or lower ground beneath it does not move it in the air.
        high += on.y - at.y
        at = on
        guard high <= 0 else { return }
        let hit = -vh
        high = 0
        events.append(.landed(hit))
        vx *= 0.45
        if hit > 130, !field.isWet(at) { vh = hit * 0.32; return }
        vh = 0; vx = 0; isFalling = false
        isWet = field.isWet(at)
        if isWet { events.append(.splash(at)) }
        begin(mind.landed())
    }
}
