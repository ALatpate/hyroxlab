import XCTest
@testable import LumaCore

/// Nami left alone, touched, stroked and pestered.
final class PetTests: XCTestCase {
    private func day(_ hour: Double, busy: Bool = false, seed: UInt64 = 7, turns: Int = 4000) -> [PetAct: Int] {
        var mind = PetMind(seed: seed), seen: [PetAct: Int] = [:]
        // Its own choices alone: the scenes have a test of their own.
        mind.nature.scenes = []
        for _ in 0..<turns {
            let n = mind.next(hour: hour, busy: busy)
            XCTAssertGreaterThanOrEqual(n.seconds, 1)
            seen[n.act, default: 0] += 1
        }
        return seen
    }

    func testByDayItDoesABitOfEverythingAndMostlySits() {
        let seen = day(14)
        for act in PetAct.allCases where act != .glad && act != .cuddle { XCTAssertGreaterThan(seen[act] ?? 0, 0, act.rawValue) }
        XCTAssertEqual(seen.max { $0.value < $1.value }?.key, .sit)
        XCTAssertNil(seen[.glad], "only a hand makes it lean into a hand")
    }

    func testItSleepsAtNightAndWakesWithAStretch() {
        var mind = PetMind(seed: 3)
        for _ in 0..<40 { _ = mind.next(hour: 23.5) }
        XCTAssertEqual(mind.act, .sleep)
        XCTAssertEqual(mind.next(hour: 2).act, .sleep)
        XCTAssertEqual(mind.next(hour: 7).act, .stretch)
        XCTAssertTrue(PetMind.isNight(3)); XCTAssertFalse(PetMind.isNight(12))
    }

    func testItJoinsInWithASession() {
        let seen = day(23, busy: true)
        XCTAssertEqual(seen.max { $0.value < $1.value }?.key, .lift)
        XCTAssertNil(seen[.sleep])
    }

    func testBeingTouched() {
        var mind = PetMind(seed: 11)
        mind.nature.scenes = []
        XCTAssertTrue([.hop, .wave, .glad].contains(mind.poked(at: 100).act))
        // Pestered, it leaves.
        var last = PetAct.sit
        for i in 1...4 { last = mind.poked(at: 100 + Double(i) * 0.3).act }
        XCTAssertEqual(last, .wander)
        // Stroked, it is pleased, and stroked for long it hugs its heart.
        var pet = PetMind(seed: 5)
        XCTAssertEqual(pet.stroke(0.4)?.act, .glad)
        XCTAssertNil(pet.stroke(0.4))
        for _ in 0..<5 { _ = pet.stroke(0.4) }
        XCTAssertEqual(pet.act, .cuddle)
        XCTAssertGreaterThan(pet.warmth, 0.3)
        // Neglect costs it nothing: it goes back to its usual self and no lower.
        for _ in 0..<500 { _ = pet.next(hour: 12) }
        XCTAssertEqual(pet.warmth, 0.3, accuracy: 1e-9)
    }

    func testAsleepItSleepsThroughAHandAndWakesToATap() {
        var mind = PetMind(seed: 9)
        while mind.act != .sleep { _ = mind.next(hour: 1) }
        XCTAssertNil(mind.stroke(1))
        XCTAssertEqual(mind.act, .sleep)
        XCTAssertFalse(mind.notices())
        XCTAssertEqual(mind.poked(at: 5).act, .stretch)
    }

    // MARK: Out in the pictures

    private func crests() -> [Double] { (0..<96).map { 0.5 + 0.5 * sin(Double($0) / 7) } }

    func testItKeepsToThePictureAndNeverHasMoreThanTwoVisitors() {
        for place in PetField.Place.allCases {
            let field = PetField.of(place, crests: crests())
            for seed in 1...6 as ClosedRange<UInt64> {
                var pet = PetLife(field: field, nature: PetNature(), seed: seed &* 977)
                for _ in 0..<(30 * 240) {
                    pet.step(1.0 / 30, hour: 14)
                    XCTAssertEqual(field.hold(pet.at), pet.at, "\(place.rawValue) \(seed): off the ground it can stand on")
                    XCTAssertTrue(pet.high >= 0 && pet.high < 60, "\(place.rawValue): \(pet.high)")
                    XCTAssertLessThanOrEqual(pet.guests.count, 2)
                    for g in pet.guests { XCTAssertTrue(abs(g.at.x) < 460 && g.high > -20 && g.high < 260, "\(place.rawValue) \(g.who.rawValue) \(g.at) \(g.high)") }
                    if pet.at != field.hold(pet.at) || pet.guests.count > 2 { return }
                }
            }
        }
    }

    func testItSeesTheSightsSwimsAndChases() {
        for place in PetField.Place.allCases {
            let field = PetField.of(place, crests: crests())
            var swam = 0, chased = 0, far = Set<Int>(), kinds = Set<PetVisitor>(), visited = 0
            for seed in 1...5 as ClosedRange<UInt64> {
                var pet = PetLife(field: field, nature: PetNature(), seed: seed &* 1231)
                var sights = Set<Int>()
                for _ in 0..<(30 * 900) {
                    pet.step(1.0 / 30, hour: 14)
                    if pet.isWet { swam += 1 }
                    if pet.isChasing { chased += 1 }
                    far.insert(LNum.int(pet.at.x / 78))
                    kinds.formUnion(pet.guests.map(\.who))
                    for (i, t) in field.things.enumerated() where field.hold(t.from) == pet.at { sights.insert(i) }
                }
                visited += sights.count
            }
            XCTAssertEqual(far.count, 5, "\(place.rawValue): it goes everywhere")
            XCTAssertGreaterThan(chased, 100, place.rawValue)
            XCTAssertGreaterThan(visited, field.things.count * 2, place.rawValue)
            XCTAssertEqual(kinds.union(field.visitors.filter { $0.kind == .soarer }), Set(field.visitors), place.rawValue)
            if place == .today || place == .sleep || place == .fuel { XCTAssertGreaterThan(swam, 200, place.rawValue) } else { XCTAssertEqual(swam, 0) }
        }
    }

    func testItComesWhenThePictureIsTapped() {
        let field = PetField.of(.train)
        var pet = PetLife(field: field, nature: PetNature(), seed: 40)
        for _ in 0..<60 { pet.step(1.0 / 30, hour: 14) }
        let to = pet.at.x < 195 ? PetSpot(340, 400) : PetSpot(40, 400)
        pet.call(to: to)
        XCTAssertEqual(pet.gaze, to, "it looks before it goes")
        var nearest = 999.0
        for _ in 0..<(30 * 12) { pet.step(1.0 / 30, hour: 14); nearest = min(nearest, pet.at.far(to)) }
        XCTAssertLessThan(nearest, 60)
    }

    func testCarriedAndDroppedItLandsOnItsFeet() {
        var pet = PetLife(field: .of(.today), nature: PetNature(), seed: 12)
        pet.carry(to: PetSpot(200, 200))
        XCTAssertGreaterThan(pet.high, 100)
        XCTAssertEqual(pet.drop(across: 300, up: 100), .thrown)
        for _ in 0..<150 { pet.step(1.0 / 30, hour: 14) }
        XCTAssertFalse(pet.isFalling)
        XCTAssertEqual(pet.field.hold(pet.at), pet.at)
    }

    func testUnderReduceMotionItStaysPutAndNobodyComes() {
        var pet = PetLife(field: .of(.today), nature: PetNature(), seed: 8)
        let start = pet.at
        for _ in 0..<(30 * 120) { pet.step(1.0 / 30, hour: 14, still: true) }
        XCTAssertEqual(pet.at, start)
        XCTAssertTrue(pet.guests.isEmpty)
    }

    func testItTurnsToGoAnotherWayAndNeverSlidesOrJumps() {
        for place in PetField.Place.allCases {
            let field = PetField.of(place, crests: crests())
            var pet = PetLife(field: field, nature: PetNature(), seed: 51)
            var was = pet.at, heading = pet.heading, backwards = 0, moved = 0, together = 0
            for _ in 0..<(60 * 600) {
                pet.step(1.0 / 60, hour: 14)
                XCTAssertLessThan(abs(PetStride.round(pet.heading - heading)), 0.10, "\(place.rawValue): it spins")
                let x = pet.at.x - was.x, z = (pet.at.y - was.y) / PetField.lean, d = (x * x + z * z).squareRoot()
                XCTAssertLessThan(abs(x) + abs(pet.at.y - was.y), 5.5, "\(place.rawValue): it jumps")
                if d > 0.35 { moved += 1; if cos(atan2(x, z) - pet.heading) < 0.5 { backwards += 1 } }
                for g in pet.guests { if let girth = g.girth, g.at.x > 20, g.at.x < 370, pet.high < 1, PetStride.gap(g.at, pet.at, field.size(pet.at.y)) < 10 + girth { together += 1 } }
                was = pet.at; heading = pet.heading
            }
            XCTAssertGreaterThan(moved, 1000, place.rawValue)
            XCTAssertLessThan(Double(backwards), Double(moved) * 0.06, "\(place.rawValue): it goes the way it faces")
            XCTAssertLessThan(together, 60 * 6, "\(place.rawValue): nobody walks through anybody")
        }
    }

    func testItGoesRoundTheTreeAndKeepsToTheHills() {
        let field = PetField.of(.fuel)
        var at = PetSpot(60, 372), stride = PetStride(), steps = 0
        let to = PetSpot(170, 376)
        while steps < 60 * 30, !stride.go(&at, to: to, top: 60, in: field, 1.0 / 60) {
            steps += 1
            XCTAssertFalse(at.x > 92 && at.x < 130 && at.y < 393.9 && at.y > 382.1, "through the trunk at \(at)")
        }
        XCTAssertEqual(at, field.hold(to)); XCTAssertLessThan(steps, 60 * 8)
        // Along the foot of the door in Sleep, whatever the night's sea is like under it.
        for turn in 0..<12 {
            let night = PetField.of(.sleep, crests: (0..<96).map { 0.5 + 0.5 * sin(Double($0) / 5 + Double(turn)) })
            at = night.hold(PetSpot(60, 330)); stride = PetStride(); steps = 0
            let far = night.hold(PetSpot(350, 440))
            while steps < 60 * 40, !stride.go(&at, to: far, top: 60, in: night, 1.0 / 60) { steps += 1 }
            XCTAssertLessThan(at.far(far), 12, "night \(turn): stuck at \(at)")
        }
        // In the Lab there is ground to either side of it, not only under its middle.
        let lab = PetField.of(.lab)
        for x in stride_(from: 20, to: 370, by: 5) { XCTAssertGreaterThanOrEqual(lab.top(x), max(lab.top(x - 6), lab.top(x + 6)) - 12) }
    }
    private func stride_(from a: Double, to b: Double, by c: Double) -> StrideTo<Double> { Swift.stride(from: a, to: b, by: c) }

    func testTheWindIsOneWindThatGustsTurnsAndNeverJumps() {
        var most = 0.0, least = 1.0, left = false, right = false
        for i in 0..<(60 * 400) {
            let t = Double(i) / 60, w = PaintedWind.at(t)
            XCTAssertLessThanOrEqual(abs(w), 1)
            XCTAssertLessThan(abs(PaintedWind.at(t + 1.0 / 60) - w), 0.12, "at \(t)")
            most = max(most, abs(w)); least = min(least, abs(w))
            if w > 0.2 { right = true }; if w < -0.2 { left = true }
        }
        XCTAssertGreaterThan(most, 0.75)
        XCTAssertLessThan(least, 0.1)
        XCTAssertTrue(left && right)
        XCTAssertEqual(PaintedWind.at(.nan), 0)
    }

    // MARK: Its nature

    func testAScenePlaysThroughInOrderAndATouchEndsIt() {
        var mind = PetMind(seed: 21)
        let steps = [PetMove(.wander, 5, pace: 0.9, to: .far), PetMove(.sit, 2), PetMove(.drink, 3)]
        mind.nature.scenes = [PetScene(when: .day, steps: steps)]
        var played = false
        for _ in 0..<60 where !played {
            if mind.next(hour: 14) == steps[0], mind.coming == Array(steps.dropFirst()) {
                XCTAssertEqual(mind.next(hour: 14), steps[1])
                XCTAssertFalse(mind.coming.isEmpty)
                _ = mind.poked(at: 1)
                XCTAssertTrue(mind.coming.isEmpty)
                played = true
            }
        }
        XCTAssertTrue(played)
    }

    func testItsNatureShowsInWhatItDoes() {
        func hops(_ playful: Double) -> Int {
            var mind = PetMind(seed: 4), n = 0
            mind.nature.scenes = []
            mind.nature.playful = playful
            mind.nature.favourite = .sit
            for _ in 0..<4000 where mind.next(hour: 14).act == .hop { n += 1 }
            return n
        }
        XCTAssertGreaterThan(Double(hops(0.95)), Double(hops(0.05)) * 1.6)
    }

    func testADayWithSomeoneChangesItALittleAndADayApartDoesNot() {
        let born = PetNature()
        var pet = PetState()
        for _ in 0..<8 { pet.felt(.tap, on: "2026-12-27") }
        pet.felt(.stroke(20), on: "2026-12-27")
        let after = born.grown(after: pet.days[0], on: "2026-12-28")
        XCTAssertGreaterThan(after.playful, born.playful)
        XCTAssertGreaterThan(after.cuddly, born.cuddly)
        XCTAssertLessThan(after.shy, born.shy)
        var alone = born.grown(after: PetDay(day: "2026-12-27"), on: "")
        alone.day = born.day
        XCTAssertEqual(alone, born)
        for i in 0..<30 { pet.felt(.tap, on: String(format: "2027-01-%02d", i + 1)) }
        XCTAssertEqual(pet.days.count, PetState.kept)
        XCTAssertEqual(try JSONDecoder().decode(PetState.self, from: JSONEncoder().encode(pet)), pet)
    }

    func testWhatIsAskedCarriesOnlyItsOwnLife() throws {
        var pet = PetState()
        pet.felt(.stroke(12.4), on: "2026-12-27")
        pet.felt(.session, on: "2026-12-27")
        pet.felt(.tap, on: "2026-12-28")
        let json = try XCTUnwrap(JSONValue.parse(PetDream.request(pet, day: "2026-12-28", weekday: "Monday")))
        XCTAssertEqual(Set(json.object?.keys.map { $0 } ?? []), ["date", "weekday", "nature", "favourite", "days_with_the_user"])
        XCTAssertEqual(json["days_with_the_user"]?.array?.count, 1, "today is not over")
        XCTAssertEqual(json["days_with_the_user"]?.array?.first?["stroked_seconds"]?.number, 12)
        XCTAssertTrue(PetDream.system.contains("never held against them"))
        XCTAssertEqual(PetDream.format["schema"]?["additionalProperties"]?.bool, false)
    }

    func testWhatIsImaginedIsHeldToWhatItCanDo() throws {
        let old = PetNature()
        let raw = """
        Here: {"traits":{"playful":1.0,"cuddly":0.45,"sleepy":0.4,"curious":0.5,"shy":"very"},"favourite":"cuddle","scenes":[
        {"when":"day","steps":[{"act":"wander","seconds":400,"pace":3,"to":"far"},{"act":"speak","seconds":2,"pace":0.5,"to":"none"}]},
        {"when":"touched","steps":[{"act":"hop","seconds":1.3,"pace":0.8,"to":"none"}]},
        {"when":"never","steps":[{"act":"hop","seconds":1.3,"pace":0.8,"to":"none"}]},
        {"when":"alone","steps":[{"act":"sit","seconds":0,"pace":0.1,"to":"none"},{"act":"sleep","seconds":12,"pace":0,"to":"none"}]}]}
        """
        let n = try XCTUnwrap(PetDream.parse(raw, from: old, day: "2026-12-28"))
        XCTAssertEqual(n.playful, old.playful + PetDream.most, accuracy: 1e-9, "it stays the same creature")
        XCTAssertEqual(n.cuddly, 0.45, accuracy: 1e-9)
        XCTAssertEqual(n.shy, old.shy)
        XCTAssertEqual(n.favourite, .cuddle)
        XCTAssertEqual(n.scenes.count, 3)
        XCTAssertEqual(n.scenes[0].steps, [PetMove(.wander, 15, pace: 1, to: .far)])
        XCTAssertEqual(n.scenes[2].steps[0].seconds, 1)
        XCTAssertTrue(n.imagined)
        XCTAssertNil(PetDream.parse("I would rather not.", from: old, day: "2026-12-28"))
        XCTAssertNil(PetDream.parse(#"{"scenes":[]}"#, from: old, day: "2026-12-28"))
    }
}
