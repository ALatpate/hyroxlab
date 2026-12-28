import SwiftUI
import LumaCore
import LumaKit
import SceneKit

/// Files the package carries, found without stopping the app when one is not there.
enum LumaFiles {
    static func folder(_ name: String) -> URL? {
        let main = Bundle.main
        for root in [main.resourceURL, main.bundleURL].compactMap({ $0 }) {
            guard let bundle = Bundle(url: root.appendingPathComponent("LumaUI_LumaUI.bundle")), let base = bundle.resourceURL else { continue }
            let url = base.appendingPathComponent(name, isDirectory: true)
            if FileManager.default.fileExists(atPath: url.path) { return url }
        }
        return nil
    }
}

/// The body in the round: the flat figure's own outlines sculpted (`Tools/luma_body`), every corner
/// knowing which muscle it belongs to and how far inside it.
struct BodySolid {
    static let shared = BodySolid.load()
    /// The body where a muscle has nothing to show.
    static let bare = Color(hex: 0x5C659B)

    let mesh: LMesh
    let muscle: [UInt8]
    let inside: [Float]

    private static func load() -> BodySolid? {
        guard let url = LumaFiles.folder("Solids")?.appendingPathComponent("body.lmesh"), let data = try? Data(contentsOf: url) else { return nil }
        return read(data)
    }

    static func read(_ data: Data) -> BodySolid? {
        let b = [UInt8](data)
        func number(_ i: Int) -> Int { Int(b[i]) | Int(b[i + 1]) << 8 | Int(b[i + 2]) << 16 | Int(b[i + 3]) << 24 }
        guard b.count > 12, b[0] == 0x4C, b[1] == 0x4D, b[2] == 0x42, b[3] == 0x31 else { return nil }
        let n = number(4), f = number(8)
        guard n > 0, n <= 65_535, f > 0, f < 400_000, b.count == 12 + n * 11 + f * 6 else { return nil }
        var mesh = LMesh()
        mesh.positions.reserveCapacity(n); mesh.normals.reserveCapacity(n); mesh.indices.reserveCapacity(f * 3)
        let scale: Float = 1 / 64 / 108
        for i in 0..<n {
            let at = 12 + i * 6
            func one(_ k: Int) -> Float { Float(Int16(bitPattern: UInt16(b[at + k]) | UInt16(b[at + k + 1]) << 8)) * scale }
            mesh.positions.append(SIMD3(one(0), one(2), one(4)))
            let m = 12 + n * 6 + i * 3
            mesh.normals.append(SIMD3(Float(Int8(bitPattern: b[m])) / 127, Float(Int8(bitPattern: b[m + 1])) / 127, Float(Int8(bitPattern: b[m + 2])) / 127))
        }
        let labels = 12 + n * 9, weights = labels + n, faces = weights + n
        for i in 0..<(f * 3) {
            let v = UInt32(b[faces + i * 2]) | UInt32(b[faces + i * 2 + 1]) << 8
            guard v < n else { return nil }
            mesh.indices.append(v)
        }
        return BodySolid(mesh: mesh, muscle: Array(b[labels..<weights]), inside: b[weights..<faces].map { Float($0) / 255 })
    }

    /// The order the muscles are numbered in, from 1.
    static let order: [Muscle] = [.chest, .shoulders, .biceps, .triceps, .forearms, .traps, .upperBack, .lats, .abs, .obliques, .lowerBack, .glutes, .quads,
                                  .hamstrings, .adductors, .calves]

    func node(selected: Muscle?, tint: (Muscle) -> Color?) -> SCNNode {
        func light(_ c: Color) -> SIMD4<Float> {
            var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
            UIColor(c).getRed(&r, green: &g, blue: &b, alpha: &a)
            func one(_ v: CGFloat) -> UInt32 { UInt32(min(255, max(0, v * 255))) }
            // A see-through colour is that much of itself over the body.
            let own = lumaLight(one(r) << 16 | one(g) << 8 | one(b))
            return lumaBlend(lumaLight(0x5C659B, 0.8), own, Float(a))
        }
        let bare = lumaLight(0x5C659B, 0.8)
        let paint: [SIMD4<Float>] = [bare] + BodySolid.order.map { (m: Muscle) -> SIMD4<Float> in
            let c = tint(m).map(light) ?? bare
            guard let selected else { return c }
            return m == selected ? lumaBlend(c, SIMD4(1, 1, 1, 1), 0.28) : lumaBlend(c, bare * SIMD4(0.7, 0.7, 0.7, 1), 0.62)
        }
        var m = mesh
        m.colors = (0..<muscle.count).map { i in lumaBlend(bare, paint[min(paint.count - 1, Int(muscle[i]))], inside[i]) }
        return m.node(glow: 0.12, shine: 0.32, rim: 0.55)
    }

    /// The muscle a triangle belongs to.
    func muscle(ofTriangle t: Int) -> Muscle? {
        guard t >= 0, t * 3 + 2 < mesh.indices.count else { return nil }
        let corners = (0..<3).map { Int(mesh.indices[t * 3 + $0]) }
        guard let best = corners.max(by: { inside[$0] < inside[$1] }), inside[best] > 0.15, muscle[best] > 0 else { return nil }
        return BodySolid.order[Int(muscle[best]) - 1]
    }
}

/// The body on the Progress screen: turned with a finger, and any muscle on it tapped for its facts.
struct BodyStage: View {
    let progress: TrainingProgress
    let mode: BodyMode
    @Binding var selected: Muscle?
    @State private var face: Float?
    @State private var isBack = false

    var body: some View {
        ZStack(alignment: .bottom) {
            Ellipse().fill(RadialGradient(colors: [Luma.dusk.opacity(0.35), Luma.dusk.opacity(0)], center: .center, startRadius: 0, endRadius: 150))
                .frame(width: 300, height: 60).offset(y: 6)
            if let solid = BodySolid.shared {
                LumaStage(id: "\(mode.rawValue)|\(selected?.rawValue ?? "")|\(signature)", view: LumaView3D(turn: -0.35, height: 0.07, distance: 7.1, sway: 0.16),
                          face: face, onTurn: { angle in
                              face = nil
                              let back = cos(Double(angle)) < 0
                              if back != isBack { isBack = back }
                          }, onTap: { hit in
                              guard let m = solid.muscle(ofTriangle: hit.faceIndex) else { return }
                              LumaHaptics.tap()
                              selected = selected == m ? nil : m
                          }, build: {
                              solid.node(selected: selected) { BodyColors.tint(progress.state($0), mode: mode) }
                          })
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("The body")
                .accessibilityChildren {
                    ForEach(BodySolid.order) { m in
                        Button(BodyColors.words(progress.state(m), mode: mode)) { selected = m }
                    }
                }
            }
            HStack {
                Spacer()
                Button {
                    LumaHaptics.select()
                    isBack.toggle()
                    face = isBack ? .pi : 0
                } label: {
                    Label(isBack ? "Front" : "Back", systemImage: "arrow.triangle.2.circlepath").font(LumaFont.body(13, .semibold)).foregroundStyle(Luma.frost)
                        .padding(.horizontal, 13).padding(.vertical, 8)
                        .background(Capsule().fill(Color.white.opacity(0.14)))
                }
                .buttonStyle(LumaSinkStyle())
                .accessibilityLabel(isBack ? "Turn to the front" : "Turn to the back")
            }
        }
        .frame(height: 430)
        .onChange(of: selected) { _, m in
            // A muscle that only shows behind is brought round.
            guard let m else { return }
            let front = BodyMap.muscles(on: .front).contains(m), back = BodyMap.muscles(on: .back).contains(m)
            if isBack ? !back : !front { isBack.toggle(); face = isBack ? .pi : 0 }
        }
    }

    /// Changes when any colour would.
    private var signature: String {
        BodySolid.order.map { (m: Muscle) -> String in
            let s = progress.state(m)
            return "\(s.level.map { LNum.int($0 * 10) } ?? -1),\(s.trend.map { "\($0)" } ?? "-"),\(LNum.int(s.weekSets * 2))"
        }.joined(separator: ";")
    }
}
