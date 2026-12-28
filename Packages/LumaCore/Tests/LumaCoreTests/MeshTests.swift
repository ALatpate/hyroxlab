import XCTest
@testable import LumaCore

/// The solids drawn from the athlete's figures: they face the right way, stand as high as the figure
/// says, and leave a hole where a figure is missing.
final class MeshTests: XCTestCase {
    private let white = SIMD4<Float>(1, 1, 1, 1)

    func testASheetFacesUpAndLeavesHolesWhereFiguresAreMissing() {
        let full = LMeshes.sheet(rows: 5, columns: 6) { r, c in LMeshPoint(SIMD3(Float(c), 0, Float(r)), self.white) }
        XCTAssertEqual(full.triangles, 4 * 5 * 2)
        XCTAssertTrue(full.normals.allSatisfy { $0.y > 0.999 })
        let holed = LMeshes.sheet(rows: 5, columns: 6) { r, c in
            r == 2 && c == 2 ? nil : LMeshPoint(SIMD3(Float(c), 0, Float(r)), self.white)
        }
        XCTAssertEqual(holed.triangles, full.triangles - 8, "the four squares that touch the missing point")
        XCTAssertTrue(LMeshes.sheet(rows: 1, columns: 6) { _, _ in nil }.isEmpty)
    }

    func testARangeStandsAsHighAsItsFiguresAndIsFlatWhereThereAreNone() {
        var heights = [Float?](repeating: 0.5, count: 48)
        heights[10] = 1.25
        for i in 20..<30 { heights[i] = nil }
        let mesh = LMeshes.range(heights: heights, inner: 1, outer: 2, steps: 14) { _, _ in self.white }
        XCTAssertEqual(mesh.positions.map(\.y).max() ?? 0, 1.25, accuracy: 1e-5)
        // The point at the front of the ring is the first figure's.
        XCTAssertEqual(mesh.positions[0].x, 0, accuracy: 1e-5)
        XCTAssertEqual(mesh.positions[0].z, 1, accuracy: 1e-5)
        let crest = 7 * 48
        XCTAssertEqual(mesh.positions[crest].y, 0.5, accuracy: 1e-5)
        XCTAssertEqual(mesh.positions[crest + 25].y, 0, accuracy: 1e-5)
        XCTAssertTrue(mesh.normals.allSatisfy { $0.y > -0.001 }, "nothing faces down")
        XCTAssertEqual(mesh.triangles, 48 * 14 * 2)
    }

    func testABlobFacesOutwardAndTakesItsMatrixsShape() {
        let mesh = LMeshes.blob([2, 0, 0, 0, 1, 0, 0, 0, 3], rings: 20) { _ in self.white }
        XCTAssertEqual(mesh.positions.map(\.x).max() ?? 0, 2, accuracy: 0.02)
        XCTAssertEqual(mesh.positions.map(\.y).max() ?? 0, 1, accuracy: 1e-5)
        XCTAssertEqual(mesh.positions.map(\.z).max() ?? 0, 3, accuracy: 0.02)
        for (p, n) in zip(mesh.positions, mesh.normals) where LMesh.length(p) > 0.1 && abs(p.y) < 0.98 {
            XCTAssertGreaterThan((p * n).sum(), 0)
        }
    }

    func testABoxIsClosedAndFacesOutward() {
        let mesh = LMeshes.box(centre: SIMD3(1, 2, 3), size: SIMD3(2, 4, 6), color: white)
        XCTAssertEqual(mesh.triangles, 12)
        for t in stride(from: 0, to: mesh.indices.count, by: 3) {
            let a = Int(mesh.indices[t]), b = Int(mesh.indices[t + 1]), c = Int(mesh.indices[t + 2])
            let turn = LMesh.cross(mesh.positions[b] - mesh.positions[a], mesh.positions[c] - mesh.positions[a])
            XCTAssertGreaterThan((turn * mesh.normals[a]).sum(), 0)
        }
        XCTAssertEqual(mesh.positions.map(\.y).max() ?? 0, 4, accuracy: 1e-5)
    }

    func testEasingKeepsGapsAndLevels() {
        var v = [Double?](repeating: 60, count: 24)
        v[5] = nil
        let out = LMeshes.eased(v, over: 2)
        XCTAssertNil(out[5])
        XCTAssertTrue(out.compactMap { $0 }.allSatisfy { abs($0 - 60) < 1e-9 })
        XCTAssertEqual(LMeshes.eased([0, 9, 0], over: 1, wrap: false)[1] ?? 0, 4.5, accuracy: 1e-9)
    }
}
