import CLumaEngine
import Foundation

/// A solid made from the athlete's own figures: corners, the way each faces, its colour, and the
/// triangles between them. Plain numbers, so the shapes are built and checked without a screen.
public struct LMesh: Equatable, Sendable {
    public var positions: [SIMD3<Float>] = []
    public var normals: [SIMD3<Float>] = []
    public var colors: [SIMD4<Float>] = []
    public var indices: [UInt32] = []

    public init() {}
    public var isEmpty: Bool { indices.isEmpty }
    public var triangles: Int { indices.count / 3 }

    /// Each corner faces the average of the triangles that meet at it, larger ones counting for more.
    public mutating func shade() {
        var sums = [SIMD3<Float>](repeating: .zero, count: positions.count)
        var i = 0
        while i + 2 < indices.count {
            let a = Int(indices[i]), b = Int(indices[i + 1]), c = Int(indices[i + 2])
            let n = LMesh.cross(positions[b] - positions[a], positions[c] - positions[a])
            sums[a] += n; sums[b] += n; sums[c] += n
            i += 3
        }
        normals = sums.map { LMesh.unit($0) }
    }

    public mutating func append(_ other: LMesh) {
        let base = UInt32(positions.count)
        positions += other.positions; normals += other.normals; colors += other.colors
        indices += other.indices.map { $0 + base }
    }

    public static func cross(_ a: SIMD3<Float>, _ b: SIMD3<Float>) -> SIMD3<Float> {
        SIMD3<Float>(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x)
    }
    public static func length(_ v: SIMD3<Float>) -> Float { (v * v).sum().squareRoot() }
    static func unit(_ v: SIMD3<Float>) -> SIMD3<Float> {
        let l = length(v)
        return l > 1e-12 ? v / l : SIMD3<Float>(0, 1, 0)
    }
}

/// A point of a shape before it is joined to its neighbours.
public struct LMeshPoint: Equatable, Sendable {
    public var at: SIMD3<Float>
    public var color: SIMD4<Float>
    public init(_ at: SIMD3<Float>, _ color: SIMD4<Float>) { self.at = at; self.color = color }
}

public enum LMeshes {
    /// A sheet of points joined to their neighbours. A nil point is a hole: every square that would
    /// touch it is left out, so missing figures leave missing ground. `wrap` joins the last column to
    /// the first. Seen from above, columns run along x and rows along z.
    public static func sheet(rows: Int, columns: Int, wrap: Bool = false, point: (Int, Int) -> LMeshPoint?) -> LMesh {
        var mesh = LMesh()
        guard rows > 1, columns > 1 else { return mesh }
        var index = [Int32](repeating: -1, count: rows * columns)
        for r in 0..<rows {
            for c in 0..<columns {
                guard let p = point(r, c), p.at.x.isFinite, p.at.y.isFinite, p.at.z.isFinite else { continue }
                index[r * columns + c] = Int32(mesh.positions.count)
                mesh.positions.append(p.at)
                mesh.colors.append(p.color)
            }
        }
        let last = wrap ? columns : columns - 1
        for r in 0..<(rows - 1) {
            for c in 0..<last {
                let d = (c + 1) % columns
                let a = index[r * columns + c], b = index[r * columns + d]
                let e = index[(r + 1) * columns + c], f = index[(r + 1) * columns + d]
                guard a >= 0, b >= 0, e >= 0, f >= 0 else { continue }
                mesh.indices += [UInt32(a), UInt32(e), UInt32(b), UInt32(b), UInt32(e), UInt32(f)]
            }
        }
        mesh.shade()
        return mesh
    }

    /// A range of hills round a ring: `heights` go round it once from the front, anticlockwise as
    /// seen from above, and each rises to its own height in the middle of the band. A nil height is
    /// flat ground at `flat`, so a gap in the record is a gap in the range.
    public static func range(heights: [Float?], inner: Float, outer: Float, steps: Int = 14, colour: (Int, Float) -> SIMD4<Float>) -> LMesh {
        let n = heights.count
        guard n > 8, steps > 2 else { return LMesh() }
        return sheet(rows: steps + 1, columns: n, wrap: true) { r, c in
            let across = Float(r) / Float(steps)
            // A ridge: steep near the crest and easing out at the foot, on both sides.
            let side = 1 - abs(across * 2 - 1)
            let lift = side * side * (3 - 2 * side)
            let h = (heights[c] ?? 0) * lift
            let radius = inner + (outer - inner) * across
            let angle = Float(c) / Float(n) * 2 * .pi
            return LMeshPoint(SIMD3<Float>(sin(angle) * radius, h, cos(angle) * radius), colour(c, lift))
        }
    }

    /// The shape a unit sphere takes under a 3 by 3 matrix given by rows, about a centre.
    public static func blob(_ m: [Double], centre: SIMD3<Float> = .zero, scale: Float = 1, rings: Int = 28, color: (SIMD3<Float>) -> SIMD4<Float>) -> LMesh {
        guard m.count == 9 else { return LMesh() }
        let k = m.map { Float($0) }
        return sheet(rows: rings + 1, columns: rings * 2, wrap: true) { r, c in
            let up = Float(r) / Float(rings) * .pi, round = Float(c) / Float(rings * 2) * 2 * .pi
            let u = SIMD3<Float>(sin(up) * sin(round), cos(up), sin(up) * cos(round))
            let v = SIMD3<Float>(k[0] * u.x + k[1] * u.y + k[2] * u.z, k[3] * u.x + k[4] * u.y + k[5] * u.z, k[6] * u.x + k[7] * u.y + k[8] * u.z)
            return LMeshPoint(centre + v * scale, color(u))
        }
    }

    /// A box standing on the ground, one colour, sharp edges.
    public static func box(centre: SIMD3<Float>, size: SIMD3<Float>, color: SIMD4<Float>, top: SIMD4<Float>? = nil) -> LMesh {
        var mesh = LMesh()
        let h = size / 2
        let faces: [(SIMD3<Float>, SIMD3<Float>, SIMD3<Float>)] = [
            (SIMD3(0, 1, 0), SIMD3(1, 0, 0), SIMD3(0, 0, -1)), (SIMD3(0, -1, 0), SIMD3(1, 0, 0), SIMD3(0, 0, 1)),
            (SIMD3(0, 0, 1), SIMD3(1, 0, 0), SIMD3(0, 1, 0)), (SIMD3(0, 0, -1), SIMD3(-1, 0, 0), SIMD3(0, 1, 0)),
            (SIMD3(1, 0, 0), SIMD3(0, 0, -1), SIMD3(0, 1, 0)), (SIMD3(-1, 0, 0), SIMD3(0, 0, 1), SIMD3(0, 1, 0)),
        ]
        for (n, u, v) in faces {
            let base = UInt32(mesh.positions.count)
            for (a, b) in [(Float(-1), Float(-1)), (1, -1), (1, 1), (-1, 1)] {
                let corner: SIMD3<Float> = n + u * a + v * b
                mesh.positions.append(centre + corner * h)
                mesh.normals.append(n)
                mesh.colors.append(n.y > 0 || b > 0 && n.y == 0 ? (top ?? color) : color)
            }
            mesh.indices += [base, base + 1, base + 2, base, base + 2, base + 3]
        }
        return mesh
    }

    /// Readings smoothed a little along the way, wrapping round, with gaps left as gaps.
    public static func eased(_ values: [Double?], over reach: Int, wrap: Bool = true) -> [Double?] {
        if reach > 0, let v = LumaEngine.gaps(values), let a = LumaEngine.fill(v.count, { luma_eased(v, v.count, UInt64(reach), wrap ? 1 : 0, $0, $1) }) {
            return LumaEngine.gapped(a)
        }
        let n = values.count
        guard reach > 0, n > 0 else { return values }
        return (0..<n).map { i -> Double? in
            guard values[i] != nil else { return nil }
            var sum = 0.0, weight = 0.0
            for d in -reach...reach {
                var j = i + d
                if wrap { j = (j % n + n) % n } else if j < 0 || j >= n { continue }
                guard let v = values[j] else { continue }
                let w = Double(reach + 1 - abs(d))
                sum += v * w; weight += w
            }
            return weight > 0 ? sum / weight : nil
        }
    }
}
