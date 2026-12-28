import XCTest
@testable import LumaCore

/// The ring on Today: every step is the right time of day, gaps stay gaps, and the reading at the front
/// is the one the ring has been turned to.
final class DayRingTests: XCTestCase {
    private let now = 1_795_000_020.0

    func testEachStepHoldsItsOwnTimeAndGapsStayGaps() throws {
        // A reading every five minutes, whose rate says when it was; nothing between six and seven hours ago.
        let points = (0..<288).compactMap { i -> LHRPoint? in
            let ago = Double(i) * 300 + 60
            if ago > 6 * 3600 && ago < 7 * 3600 { return nil }
            return LHRPoint(t: now - ago, bpm: 50 + Double(i) / 4)
        }
        let sleep = LSleep(start: now - 10 * 3600, end: now - 3 * 3600, day: "2026-11-18")
        let ring = try XCTUnwrap(DayRing.build(points, sleeps: [sleep], now: now))
        XCTAssertEqual(ring.moments.count, 288)
        for i in [0, 5, 40, 100, 200, 280] {
            let bpm = try XCTUnwrap(ring.moments[i].bpm)
            let ago = now - ring.time(of: i)
            XCTAssertEqual((bpm - 50) * 4 * 300, ago, accuracy: 460, "step \(i)")
        }
        XCTAssertNil(ring.moments[78].bpm)
        XCTAssertNil(ring.heights()[78])
        XCTAssertFalse(ring.moments[12].asleep)
        XCTAssertTrue(ring.moments[60].asleep)
        XCTAssertFalse(ring.moments[130].asleep)
        XCTAssertLessThanOrEqual(abs(ring.recorded - 276), 2)
    }

    func testTheFrontFollowsTheTurn() {
        XCTAssertEqual(DayRing.front(turned: 0), 0)
        XCTAssertEqual(DayRing.front(turned: .pi / 2 + 0.001), 72)
        XCTAssertEqual(DayRing.front(turned: .pi + 0.001), 144)
        XCTAssertEqual(DayRing.front(turned: -0.001), 287, "forwards from now is a day ago")
        XCTAssertEqual(DayRing.front(turned: 2 * .pi + 0.001), 0)
        XCTAssertEqual(DayRing.front(turned: .nan), 0)
    }

    func testTooLittleIsNoRingAndAQuietDayIsLow() throws {
        XCTAssertNil(DayRing.build((0..<8).map { LHRPoint(t: now - Double($0) * 300, bpm: 60) }, sleeps: [], now: now))
        let quiet = try XCTUnwrap(DayRing.build((0..<200).map { LHRPoint(t: now - Double($0) * 300, bpm: 60 + Double($0 % 5)) }, sleeps: [], now: now))
        XCTAssertLessThan(quiet.heights().compactMap { $0 }.max() ?? 1, 0.1)
    }
}
