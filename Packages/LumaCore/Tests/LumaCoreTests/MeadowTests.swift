import XCTest
@testable import LumaCore

/// The grass: that it bends, gives way and comes back.
final class MeadowTests: XCTestCase {
    private static let folder = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().appendingPathComponent("LumaUI/Sources/LumaUI/Painted")
    private func meadow(_ name: String) throws -> Meadow { try XCTUnwrap(Meadow(Data(contentsOf: MeadowTests.folder.appendingPathComponent(name + ".lgr"))), name) }
    private func calm(_ m: Meadow, _ seconds: Double, wind: Double = 0, treads: [MeadowTread] = []) {
        for _ in 0..<LNum.int(seconds * 60) { m.step(1.0 / 60, wind: [wind, wind], treads: treads, t: 3, flow: 1, blow: wind) }
    }
    private func lean(_ m: Meadow, near x: Double, _ y: Double, within r: Double = 5) -> (lean: Double, flat: Double, n: Int) {
        let all = (0..<m.count).map { m.blade($0) }.filter { abs($0.at.x - x) < r && abs($0.at.y - y) < r }
        return (all.map(\.lean).reduce(0, +) / Double(max(1, all.count)), all.map(\.flat).reduce(0, +) / Double(max(1, all.count)), all.count)
    }

    func testEveryHillIsSown() throws {
        for place in PetField.Place.allCases {
            let m = try meadow(place.rawValue), field = PetField.of(place)
            XCTAssertGreaterThan(m.count, 1000, place.rawValue)
            XCTAssertTrue(m.tall > 4 && m.tall < 20 && m.bottom > m.top, place.rawValue)
            var astray = 0
            for i in 0..<m.count where m.blade(i).at.y < field.top(min(376, max(14, m.blade(i).at.x))) - 26 { astray += 1 }
            XCTAssertLessThan(astray, m.count / 50, "\(place.rawValue): grass in the sky")
        }
    }

    func testItLeansWithTheWindAndComesBackPastUpright() throws {
        let m = try meadow("fuel")
        calm(m, 3)
        XCTAssertEqual(lean(m, near: 200, 440, within: 60).lean, 0, accuracy: 0.03)
        calm(m, 3, wind: 0.8)
        let blown = lean(m, near: 200, 440, within: 60).lean
        XCTAssertGreaterThan(blown, 0.12)
        var least = 1.0
        for _ in 0..<60 { calm(m, 1.0 / 30); least = min(least, lean(m, near: 200, 440, within: 12).lean) }
        XCTAssertLessThan(least, -0.02, "let go, it swings past upright")
        calm(m, 4)
        XCTAssertEqual(lean(m, near: 200, 440, within: 60).lean, 0, accuracy: 0.03)
        calm(m, 3, wind: -0.8)
        XCTAssertLessThan(lean(m, near: 200, 440, within: 60).lean, -0.12)
    }

    func testItPartsRoundWhatStandsInItAndRisesAgain() throws {
        let m = try meadow("fuel"), foot = MeadowTread(at: PetSpot(200, 440), wide: 14, deep: 7)
        calm(m, 1, treads: [foot])
        XCTAssertGreaterThan(lean(m, near: 200, 440).flat, 0.6)
        XCTAssertLessThan(lean(m, near: 186, 440, within: 4).lean, -0.2)
        XCTAssertGreaterThan(lean(m, near: 214, 440, within: 4).lean, 0.2)
        XCTAssertEqual(lean(m, near: 120, 440).flat, 0, accuracy: 0.001, "only where it stands")
        calm(m, 0.5)
        XCTAssertGreaterThan(lean(m, near: 200, 440).flat, 0.3, "a trail stays for a moment")
        calm(m, 6)
        XCTAssertLessThan(lean(m, near: 200, 440).flat, 0.05)
    }

    func testItIsDrawnInOrderAndNonsenseDoesItNoHarm() throws {
        let m = try meadow("lab"), nan = Double.nan
        m.step(nan, wind: [nan], treads: [MeadowTread(at: PetSpot(nan, 3), wide: nan, deep: 0)], t: nan, flow: .infinity, blow: nan)
        m.step(0.02, wind: [nan, .infinity], treads: [MeadowTread(at: PetSpot(60, 300), wide: 1e30, deep: 1e30, across: 1e30, weight: 1e30)], t: 1e30, flow: -1e30, blow: 9)
        for i in 0..<m.count { XCTAssertTrue(m.blade(i).lean.isFinite) }
        let high = Int((m.bottom - m.top + m.tall + 2) * 2), whole = m.drawn(wide: 780, high: high, scale: 2, top: m.top - m.tall, from: 0, to: 999)
        XCTAssertGreaterThan(whole.filter { $0 > 0 }.count, 50_000)
        XCTAssertEqual(m.drawn(wide: 780, high: high, scale: 2, top: m.top - m.tall, from: 0, to: m.top - 1).filter { $0 > 0 }.count, 0)
        XCTAssertNil(Meadow(Data())); XCTAssertNil(Meadow(Data(repeating: 9, count: 900)))
        var cut = try Data(contentsOf: MeadowTests.folder.appendingPathComponent("lab.lgr")); cut.removeLast(40)
        XCTAssertNil(Meadow(cut))
    }
}
