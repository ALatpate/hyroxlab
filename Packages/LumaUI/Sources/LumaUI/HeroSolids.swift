import SwiftUI
import LumaCore
import LumaKit
import SceneKit

/// The solids that open the Recovery and Sleep screens.
enum HeroSolid {
    /// A glass globe filled with light as high as the score, its surface still moving.
    static func globe(_ score: Double?) -> SCNNode {
        let root = SCNNode()
        let r: Float = 1.12
        if let score {
            let level = Float(min(0.97, max(0.03, score / 100)) * 2 - 1)
            let deep = LumaPaint.recoveryBand(score)
            // The bowl of light: the globe up to the level, and its surface.
            let up = acos(level)
            let bowl = LMeshes.sheet(rows: 26, columns: 56, wrap: true) { row, c in
                let a = up + (Float.pi - up) * Float(row) / 25, b = Float(c) / 56 * 2 * .pi
                let p = SIMD3<Float>(sin(a) * sin(b), cos(a), sin(a) * cos(b))
                return LMeshPoint(p * r * 0.94, lumaBlend(deep * SIMD4(0.10, 0.13, 0.20, 1), deep * SIMD4(0.8, 0.8, 0.8, 1), pow(Float(1) - Float(row) / 25, 1.7)))
            }
            let edge = (1 - level * level).squareRoot()
            let top = LMeshes.sheet(rows: 16, columns: 56, wrap: true) { row, c in
                let q = edge * max(0.001, Float(row) / 15), b = Float(c) / 56 * 2 * .pi
                return LMeshPoint(SIMD3(sin(b) * q, level, cos(b) * q) * r * 0.94, lumaBlend(SIMD4(1, 1, 1, 1), deep, 0.78 + 0.22 * Float(row) / 15))
            }
            for (mesh, glow) in [(bowl, 0.18), (top, 0.22)] {
                let n = mesh.node(glow: glow, shine: 0.5, twoSided: true, rim: 0.5)
                let still = LumaMotion.reduced
                let line = String(format: "%.3f", level * r * 0.94)
                if !still, let m = n.geometry?.firstMaterial {
                    var mods = m.shaderModifiers ?? [:]
                    // Two slow waves cross the surface; the bowl below the line does not move.
                    mods[.geometry] = """
                    float near = smoothstep(\(line) - 0.10, \(line), _geometry.position.y);
                    _geometry.position.y += near * (0.028 * sin(_geometry.position.x * 4.1 + scn_frame.time * 2.1) + 0.022 * sin(_geometry.position.z * 5.3 - scn_frame.time * 1.6));
                    """
                    m.shaderModifiers = mods
                }
                root.addChildNode(n)
            }
        }
        let glass = LMeshes.blob([1, 0, 0, 0, 1, 0, 0, 0, 1], scale: r, rings: 36) { _ in lumaLight(0xBFD0FF) }
        let shell = glass.node(glow: 0.02, shine: 1, alpha: 0.20, rim: 2.6)
        shell.renderingOrder = 6
        root.addChildNode(shell)
        return root
    }

    /// The night as steps: each stage as long as it lasted, standing higher the nearer it is to waking.
    static func night(_ stages: [LStage]) -> SCNNode {
        let root = SCNNode()
        guard let from = stages.map(\.start).min(), let to = stages.map(\.end).max(), to > from else { return root }
        let w: Float = 3.7
        var mesh = LMesh()
        for s in stages where s.end > s.start {
            let a = Float((s.start - from) / (to - from)) * w - w / 2, b = Float((s.end - from) / (to - from)) * w - w / 2
            let (h, c): (Float, SIMD4<Float>) = {
                switch s.kind {
                case .awake: return (1.15, lumaLight(0xFFB45C))
                case .rem: return (0.84, lumaLight(0x6CB8FF))
                case .light: return (0.54, lumaLight(0xA08FFF))
                case .deep: return (0.24, lumaLight(0x5B48F0))
                }
            }()
            mesh.append(LMeshes.box(centre: SIMD3((a + b) / 2, h / 2, 0), size: SIMD3(max(0.012, b - a - 0.006), h, 0.85), color: c * SIMD4(0.30, 0.30, 0.42, 1), top: c))
        }
        root.addChildNode(mesh.node(glow: 0.26, shine: 0.4))
        for (t, x) in [(from, -w / 2), (to, w / 2)] {
            let n = LumaStageArt.word(LumaText.time(t), height: 0.15)
            n.position = SCNVector3(x, -0.10, 0.62)
            root.addChildNode(n)
        }
        return root
    }
}
