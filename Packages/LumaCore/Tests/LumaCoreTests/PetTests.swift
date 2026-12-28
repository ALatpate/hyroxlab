import XCTest
@testable import LumaCore

/// Plum left alone, touched, stroked and pestered.
final class PetTests: XCTestCase {
    private func day(_ hour: Double, busy: Bool = false, seed: UInt64 = 7, turns: Int = 4000) -> [PetAct: Int] {
        var mind = PetMind(seed: seed), seen: [PetAct: Int] = [:]
        for _ in 0..<turns {
            let n = mind.next(hour: hour, busy: busy)
            XCTAssertGreaterThan(n.seconds, 1)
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
}
