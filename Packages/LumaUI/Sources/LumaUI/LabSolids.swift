import SwiftUI
import LumaCore
import LumaKit
import SceneKit

/// The solids of the Lab, each built from figures the screen under it also gives in words. Nothing is
/// drawn that was not recorded: a gap in the record is a hole or a gap in the solid.
enum LabSolid {
    private static func line(from a: SIMD3<Float>, to b: SIMD3<Float>, color: UIColor, thickness: CGFloat = 0.012) -> SCNNode {
        let d = b - a
        let length = LMesh.length(d)
        guard length > 0.001 else { return SCNNode() }
        let tube = SCNCylinder(radius: thickness, height: CGFloat(length))
        tube.radialSegmentCount = 8
        let m = SCNMaterial()
        m.lightingModel = .constant
        m.diffuse.contents = color
        tube.materials = [m]
        let node = SCNNode(geometry: tube)
        let mid = (a + b) / 2
        node.position = SCNVector3(mid.x, mid.y, mid.z)
        node.look(at: SCNVector3(b.x, b.y, b.z), up: abs(d.z) > length * 0.8 ? SCNVector3(1, 0, 0) : SCNVector3(0, 0, 1), localFront: SCNVector3(0, 1, 0))
        return node
    }

    private static func word(_ text: String, at p: SIMD3<Float>, height: CGFloat = 0.17) -> SCNNode {
        let n = LumaStageArt.word(text, height: height)
        n.position = SCNVector3(p.x, p.y, p.z)
        return n
    }

    /// Many small dots of one colour, drawn as one.
    private static func dots(_ points: [SIMD3<Float>], radius: Float, color: SIMD4<Float>) -> SCNNode {
        var all = LMesh()
        for p in points { all.append(LMeshes.blob([1, 0, 0, 0, 1, 0, 0, 0, 1], centre: p, scale: radius, rings: 6) { _ in color }) }
        return all.node(glow: 0.55, shine: 0.1)
    }

    // MARK: Last night's shape

    static func night(_ cloud: NightCloud) -> SCNNode {
        let k: Float = 0.42
        // Across is resting heart rate, up is HRV, towards the reader is breathing.
        func place(_ z: [Double]) -> SIMD3<Float> { SIMD3(Float(z[1]) * k, Float(z[0]) * k, Float(z[2]) * k) }
        let s = cloud.shell
        let turned = [s[4], s[3], s[5], s[1], s[0], s[2], s[7], s[6], s[8]]
        let root = SCNNode()
        let glass = LMeshes.blob(turned, scale: k, rings: 30) { u in lumaBlend(lumaLight(0x2F74A8), lumaLight(0x9FD0E6), (u.y + 1) / 2) }
        let shell = glass.node(glow: 0.10, shine: 0.9, alpha: 0.30, twoSided: false, rim: 1.6)
        shell.renderingOrder = 5
        root.addChildNode(shell)

        let nights = cloud.nights
        let recent = nights.suffix(14), before = nights.dropLast(14)
        root.addChildNode(dots(before.map { place($0.z) }, radius: 0.034, color: lumaLight(0xE6B852, 0.65)))
        root.addChildNode(dots(recent.map { place($0.z) }, radius: 0.044, color: lumaLight(0xFFFFFF, 0.95)))

        let reach: Float = 1.75
        let faint = UIColor(white: 1, alpha: 0.28)
        root.addChildNode(line(from: SIMD3(-reach, 0, 0), to: SIMD3(reach, 0, 0), color: faint, thickness: 0.006))
        root.addChildNode(line(from: SIMD3(0, -reach, 0), to: SIMD3(0, reach, 0), color: faint, thickness: 0.006))
        root.addChildNode(line(from: SIMD3(0, 0, -reach), to: SIMD3(0, 0, reach), color: faint, thickness: 0.006))
        root.addChildNode(word("HRV higher", at: SIMD3(0, reach + 0.14, 0)))
        root.addChildNode(word("Pulse faster", at: SIMD3(reach + 0.1, 0.16, 0)))
        root.addChildNode(word("Breath faster", at: SIMD3(0, 0.16, reach + 0.1)))

        let at = place(cloud.last.z)
        let color = cloud.unusual ? UIColor(Luma.coral) : cloud.fartherThan >= 0.7 ? UIColor(Luma.amber) : UIColor(Luma.volt)
        root.addChildNode(line(from: .zero, to: at, color: color.withAlphaComponent(0.8), thickness: 0.012))
        let bead = lumaBead(color, radius: 0.10, halo: 6)
        bead.position = SCNVector3(at.x, at.y, at.z)
        bead.renderingOrder = 10
        root.addChildNode(bead)
        return root
    }

    // MARK: Sleep against strain

    private static let half: Float = 1.65
    private static func rise(_ recovery: Double) -> Float { Float(recovery / 100) * 1.7 }

    static func spot(_ land: RecoveryLandscape, sleepH: Double, strain21: Double, recovery: Double) -> SIMD3<Float> {
        let x = (strain21 - land.strain.lowerBound) / max(0.1, land.strain.upperBound - land.strain.lowerBound)
        let z = (sleepH - land.sleep.lowerBound) / max(0.1, land.sleep.upperBound - land.sleep.lowerBound)
        return SIMD3(Float(x * 2 - 1) * half, rise(recovery), Float(1 - z * 2) * half)
    }

    static func landscape(_ land: RecoveryLandscape) -> SCNNode {
        let rows = land.grid.count, columns = land.grid.first?.count ?? 0
        let root = SCNNode()
        root.addChildNode(floor(half + 0.12, half + 0.12))
        // Most sleep at the back, so the high ground does not hide the low.
        let ground = LMeshes.sheet(rows: rows, columns: columns) { r, c in
            guard let v = land.grid[rows - 1 - r][c] else { return nil }
            let x = Float(c) / Float(columns - 1) * 2 - 1, z = Float(r) / Float(rows - 1) * 2 - 1
            return LMeshPoint(SIMD3(x * half, rise(v), z * half), LumaPaint.recovery(v))
        }
        root.addChildNode(ground.node(glow: 0.22, shine: 0.45, alpha: 0.94, twoSided: true, rim: 0.3))
        root.addChildNode(dots(land.nights.map { spot(land, sleepH: $0.sleepH, strain21: $0.strain21, recovery: $0.recovery) }, radius: 0.028, color: lumaLight(0xFFFFFF, 0.8)))
        root.addChildNode(word("harder day", at: SIMD3(half - 0.35, -0.10, half + 0.34)))
        root.addChildNode(word("easier", at: SIMD3(-half + 0.2, -0.10, half + 0.34)))
        root.addChildNode(word("more sleep", at: SIMD3(-half - 0.42, 0.05, -half + 0.2)))
        let bead = lumaBead(.white, radius: 0.085, halo: 6)
        bead.name = "spot"
        bead.renderingOrder = 10
        root.addChildNode(bead)
        return root
    }

    private static func floor(_ x: Float, _ z: Float) -> SCNNode {
        let plate = LMeshes.sheet(rows: 2, columns: 2) { r, c in
            LMeshPoint(SIMD3(c == 0 ? -x : x, -0.02, r == 0 ? -z : z), lumaLight(0x2C5488, 0.55))
        }
        return plate.node(glow: 0.1, shine: 0, alpha: 0.35, twoSided: true)
    }

    // MARK: The month

    static func month(_ r: HeartRelief) -> SCNNode {
        let rows = r.rows.count, columns = HeartRelief.slots
        let w: Float = 1.95, d: Float = 1.55, span = max(20, r.high - r.low)
        let root = SCNNode()
        root.addChildNode(floor(w + 0.06, d + 0.06))
        let ground = LMeshes.sheet(rows: rows, columns: columns) { day, slot in
            guard let v = r.rows[day][slot] else { return nil }
            let t = min(1, max(0, (v - r.low) / span))
            return LMeshPoint(SIMD3((Float(slot) / Float(columns - 1) * 2 - 1) * w, Float(t) * 1.25, (Float(day) / Float(rows - 1) * 2 - 1) * d),
                              lumaScale(LumaPaint.effort, t * 1.05))
        }
        root.addChildNode(ground.node(glow: 0.22, shine: 0.4, twoSided: true, rim: 0.2))
        for (i, hour) in ["00", "06", "12", "18", "24"].enumerated() {
            root.addChildNode(word(hour, at: SIMD3((Float(i) / 2 - 1) * w, -0.08, d + 0.28)))
        }
        root.addChildNode(word("today", at: SIMD3(w + 0.36, 0.02, d - 0.05)))
        root.addChildNode(word("4 weeks ago", at: SIMD3(-w + 0.45, 0.35, -d - 0.05)))
        return root
    }

    // MARK: The body clock

    static func clock(_ c: BodyClock) -> SCNNode {
        let n = 144
        let present = c.hours.compactMap { $0 }
        let low = present.min() ?? 0, span = max(12, (present.max() ?? 1) - low)
        func value(_ i: Int) -> Double? {
            let h = Double(i) / 6 - 0.5
            let a = (LNum.int(h.rounded(.down)) + 24) % 24, b = (a + 1) % 24
            guard let x = c.hours[a], let y = c.hours[b] else { return nil }
            let t = h - h.rounded(.down)
            return x + (y - x) * t * t * (3 - 2 * t)
        }
        let heights: [Float?] = (0..<n).map { i in value(i).map { 0.08 + 1.0 * Float(($0 - low) / span) } }
        let ring = LMeshes.range(heights: heights, inner: DayRingSolid.inner, outer: DayRingSolid.outer, steps: 12) { i, lift in
            guard let v = value(i) else { return LumaPaint.ground * SIMD4(0.35, 0.35, 0.35, 1) }
            let crest = lumaBlend(lumaLight(0x3F74CC), lumaLight(0xE6B852), Float((v - low) / span))
            return lumaBlend(crest * SIMD4(0.25, 0.25, 0.35, 1), crest, 0.15 + 0.85 * lift)
        }
        let root = SCNNode()
        root.addChildNode(ring.node(glow: 0.28, shine: 0.45, twoSided: true, rim: 0.25))
        let r = DayRingSolid.outer + 0.34
        for h in [0, 6, 12, 18] {
            let a = Float(h) / 24 * 2 * .pi
            root.addChildNode(word(String(format: "%02d", h), at: SIMD3(sin(a) * r, 0.06, cos(a) * r)))
        }
        func mark(_ minutes: Double, _ color: UIColor) {
            let a = Float(minutes / 1440) * 2 * .pi
            let v = value(LNum.int(minutes / 10) % n).map { Float(($0 - low) / span) } ?? 0
            let m = (DayRingSolid.inner + DayRingSolid.outer) / 2
            let bead = lumaBead(color, radius: 0.075, halo: 6)
            bead.position = SCNVector3(sin(a) * m, 0.08 + v + 0.16, cos(a) * m)
            root.addChildNode(bead)
        }
        mark(c.lowAt, UIColor(Luma.dusk))
        mark(c.highAt, UIColor(Luma.amber))
        return root
    }

    // MARK: The next two weeks

    static func form(_ plans: [FormOutlook], chosen: FormOutlook.Plan) -> SCNNode {
        let root = SCNNode()
        let most = max(8, plans.flatMap { $0.days.map { abs($0.form) } }.max() ?? 8)
        let w: Float = 1.9
        // The chosen plan stands in front.
        let order = plans.filter { $0.plan != chosen } + plans.filter { $0.plan == chosen }
        for (row, plan) in order.enumerated() {
            let front = plan.plan == chosen
            let z = Float(row - 2) * 0.72 + 0.75
            var mesh = LMesh()
            for (i, day) in plan.days.enumerated() {
                let h = max(0.03, Float(abs(day.form) / most) * 1.15)
                let x = (Float(i) / Float(max(1, plan.days.count - 1)) * 2 - 1) * w
                let up = day.form >= 0
                let color = up ? lumaLight(0x7DB857) : lumaLight(0xE0703A)
                let c = front ? color : color * SIMD4(0.42, 0.42, 0.55, 1)
                mesh.append(LMeshes.box(centre: SIMD3(x, up ? h / 2 : -h / 2, z), size: SIMD3(0.17, h, 0.24), color: c * SIMD4(0.45, 0.45, 0.5, 1), top: c))
            }
            root.addChildNode(mesh.node(glow: front ? 0.30 : 0.08, shine: 0.3, alpha: front ? 1 : 0.62))
            root.addChildNode(word(plan.plan.title, at: SIMD3(-w - 0.55, 0.06, z), height: 0.14))
        }
        let plate = LMeshes.sheet(rows: 2, columns: 2) { r, c in LMeshPoint(SIMD3(c == 0 ? -w - 0.15 : w + 0.15, 0, r == 0 ? -1.05 : 1.05), lumaLight(0x5F93C4, 0.7)) }
        root.addChildNode(plate.node(glow: 0.2, shine: 0, alpha: 0.22, twoSided: true))
        root.addChildNode(word("today", at: SIMD3(-w, 0.02, 1.28)))
        root.addChildNode(word("1 week", at: SIMD3(0, 0.02, 1.28)))
        root.addChildNode(word("2 weeks", at: SIMD3(w, 0.02, 1.28)))
        return root
    }

    // MARK: The race

    private static let raceWidth: Float = 1.95

    static func raceX(_ odds: RaceOdds, _ seconds: Double) -> Float {
        let share = (seconds - odds.from) / max(1, odds.width * Double(odds.bars.count))
        return (Float(min(1, max(0, share))) * 2 - 1) * raceWidth
    }

    static func race(_ odds: RaceOdds) -> SCNNode {
        let root = SCNNode()
        let most = Float(max(1, odds.bars.max() ?? 1))
        let step = raceWidth * 2 / Float(max(1, odds.bars.count))
        var mesh = LMesh()
        for (i, n) in odds.bars.enumerated() where n > 0 {
            let h = max(0.02, Float(n) / most * 1.7)
            let x = -raceWidth + (Float(i) + 0.5) * step
            let c = lumaScale([lumaLight(0xE6B852), lumaLight(0xF3E3B4), lumaLight(0x5B9CC4), lumaLight(0x1F5796)], Double(i) / Double(max(1, odds.bars.count - 1)))
            mesh.append(LMeshes.box(centre: SIMD3(x, h / 2, 0), size: SIMD3(step * 0.82, h, 0.62), color: c * SIMD4(0.35, 0.35, 0.42, 1), top: c))
        }
        root.addChildNode(floor(raceWidth + 0.12, 0.55))
        root.addChildNode(mesh.node(glow: 0.28, shine: 0.35))
        let gate = LMeshes.box(centre: SIMD3(0, 0.95, 0), size: SIMD3(0.018, 1.9, 0.95), color: lumaLight(0xFFFFFF))
        let g = gate.node(glow: 0.6, shine: 0, alpha: 0.55, twoSided: true)
        g.name = "gate"
        g.renderingOrder = 8
        root.addChildNode(g)
        let last = odds.from + odds.width * Double(odds.bars.count)
        root.addChildNode(word(LFormat.clock(minutes: odds.from / 60), at: SIMD3(-raceWidth, -0.06, 0.78)))
        root.addChildNode(word(LFormat.clock(minutes: last / 60), at: SIMD3(raceWidth, -0.06, 0.78)))
        return root
    }
}
