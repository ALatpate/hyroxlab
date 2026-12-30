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
        for _ in 0..<40 { _ = mind.next(hour: 23) }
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
