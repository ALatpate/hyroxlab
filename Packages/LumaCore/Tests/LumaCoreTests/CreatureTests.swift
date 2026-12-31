import XCTest
@testable import LumaCore

/// The bodies of the animals: that every one can be read, stays in its picture and keeps its feet on the ground.
final class CreatureTests: XCTestCase {
    private static let folder = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().appendingPathComponent("LumaUI/Sources/LumaUI/Creatures")
    private let plain = [UInt8](repeating: 200, count: 64 * 64 * 4)

    private func model(_ name: String) throws -> CreatureModel {
        let data = try Data(contentsOf: CreatureTests.folder.appendingPathComponent(name + ".lcr"))
        return try XCTUnwrap(CreatureModel(body: data, skin: plain, wide: 64), name)
    }

    func testEveryAnimalHasABodyThatStaysInItsPicture() throws {
        let names = ["nami"] + PetVisitor.allCases.filter { $0 != .fruit && $0 != .star }.map(\.rawValue)
        for name in names {
            let m = try model(name)
            XCTAssertTrue(m.tall > 0.6 && m.tall < 2.5 && m.reach >= m.tall * 0.7, name)
            for act in CreatureDrive.Act.allCases {
                let c = try XCTUnwrap(Creature(m, seed: 5)), side = 120, scale = Double(side) / 2 / m.reach
                var d = CreatureDrive()
                d.act = act; d.heading = 1.1; d.across = 0.02; d.wind = 0.5; d.sight = (1, 1, 1)
                if act == .fly || act == .held || act == .fall { d.high = 1.2 }
                for _ in 0..<90 { c.step(d, 1.0 / 60) }
                let p = c.drawn(side: side, x: 60, y: 84, scale: scale)
                var full = 0, edge = 0
                for y in 0..<side { for x in 0..<side where p[(y * side + x) * 4 + 3] > 40 { full += 1; if x < 1 || y < 1 || x > side - 2 || y > side - 2 { edge += 1 } } }
                XCTAssertGreaterThan(full, 300, "\(name) \(act): nothing there")
                XCTAssertLessThan(edge, 14, "\(name) \(act): cut off")
            }
        }
    }

    func testAFootThatIsDownStaysWhereItWasPut() throws {
        let c = try XCTUnwrap(Creature(try model("nami"), seed: 5))
        var d = CreatureDrive()
        for speed in [0.7, 1.6, 3.2] {
            d.heading = 1.2; d.across = sin(1.2) * speed / 60; d.near = cos(1.2) * speed / 60
            for _ in 0..<120 { c.step(d, 1.0 / 60) }
            var slid = 0.0, went = 0.0, steps = 0
            for _ in 0..<240 {
                let was = (0..<4).compactMap { c.foot($0) }
                c.step(d, 1.0 / 60)
                let now = (0..<4).compactMap { c.foot($0) }
                XCTAssertEqual(now.count, 4)
                went += speed / 60
                for (a, b) in zip(was, now) {
                    if a.isDown, b.isDown { slid += ((a.x - b.x) * (a.x - b.x) + (a.z - b.z) * (a.z - b.z)).squareRoot() } else if a.isDown { steps += 1 }
                }
            }
            XCTAssertLessThan(slid / 4, went * 0.03, "at \(speed)")
            XCTAssertGreaterThan(steps, 12, "at \(speed): it steps")
        }
    }

    func testRubbishIsNotABody() throws {
        XCTAssertNil(CreatureModel(body: Data(), skin: plain, wide: 64))
        XCTAssertNil(CreatureModel(body: Data(repeating: 7, count: 4000), skin: plain, wide: 64))
        var data = try Data(contentsOf: CreatureTests.folder.appendingPathComponent("hana.lcr"))
        XCTAssertNil(CreatureModel(body: data, skin: plain, wide: 32), "the skin is not that size")
        data.removeLast(data.count / 3)
        XCTAssertNil(CreatureModel(body: data, skin: plain, wide: 64), "cut short")
        // Nonsense asked of a good one does it no harm.
        let c = try XCTUnwrap(Creature(try model("hana"), seed: 1))
        var d = CreatureDrive()
        d.across = .nan; d.heading = .infinity; d.high = -.infinity; d.sight = (.nan, .nan, .nan)
        for _ in 0..<30 { c.step(d, .nan) }
        d = CreatureDrive()
        for _ in 0..<60 { c.step(d, 1.0 / 60) }
        XCTAssertGreaterThan(c.drawn(side: 100, x: 50, y: 70, scale: 30).filter { $0 > 0 }.count, 2000)
    }
}
