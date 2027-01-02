import SwiftUI
import LumaCore
import LumaKit
import SpriteKit

// The weather in a painted scene: printed rain in two inks, paper snow that settles, mist in bands, a bolt of
// gold, more or fewer clouds, and evening when the sun has really set. `SkyLook` says how much of each.

/// The weather over every scene, and the wind that comes with it.
@MainActor
enum PaintedAir {
    /// The scenes' own sky until the real one is known.
    static var look = SkyLook()

    static func at(_ t: Double, x: Double = 195) -> Double { look.wind(PaintedWind.at(t, x: x)) }
}

@MainActor
final class PaintedWeather {
    private struct Drop { let node: SKSpriteNode; var x = 0.0, y = 0.0, end = 0.0, size = 1.0, speed = 0.0; var near = false, far = false, isFalling = false }
    private struct Flake { let node: SKSpriteNode; var x = 0.0, y = 0.0, end = 0.0, size = 1.0, phase = 0.0, lying = 0.0; var isFalling = false }
    private struct Ring { let node: SKSpriteNode; var age = 9.0, size = 1.0 }
    private struct Bank { let node: SKSpriteNode; var x: Double; let pace: Double, most: CGFloat }

    private unowned let root: SKNode
    private let place: PetField.Place
    private let field: PetField
    private let foot: Double, top: Double
    private var drops: [Drop] = [], flakes: [Flake] = [], rings: [Ring] = [], mist: [Bank] = [], banks: [Bank] = []
    private var stars: [(node: SKSpriteNode, rate: Double, phase: Double)] = []
    private var nextRing = 0
    private let gloom = SKSpriteNode(color: UIColor(red: 0.20, green: 0.27, blue: 0.38, alpha: 1), size: .zero)
    private let dusk = SKSpriteNode(color: .white, size: .zero)
    private let haze = SKSpriteNode(color: UIColor(red: 0.84, green: 0.88, blue: 0.91, alpha: 1), size: .zero)
    private let flash = SKSpriteNode(color: UIColor(red: 1, green: 0.96, blue: 0.84, alpha: 1), size: .zero)
    private var lamp: SKSpriteNode?
    private var boltIn = 5.0
    private var isSet = false
    /// What is shown now, on its way to what is so.
    private(set) var shown = SkyLook()
    /// How much snow lies, 0 to 1.
    private(set) var lying = 0.0

    init(root: SKNode, place: PetField.Place, field: PetField, foot: CGFloat, top: CGFloat) {
        self.root = root; self.place = place; self.field = field; self.foot = Double(foot); self.top = Double(top)
    }

    private func at(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: x, y: foot - y) }

    /// Made the first time there is weather to show.
    private func build() {
        isSet = true
        let all = CGSize(width: 420, height: foot - top + 60), middle = at(195, (foot + top) / 2)
        for (n, z) in [(gloom, 1.6), (haze, 693), (dusk, 782), (flash, 786)] as [(SKSpriteNode, CGFloat)] {
            n.size = all; n.position = middle; n.zPosition = z; n.alpha = 0
            root.addChild(n)
        }
        dusk.blendMode = .multiply
        dusk.alpha = 1
        // More clouds than the scene's own, for a sky that closes over.
        let art = PaintedArt.image("cloud").map { SKTexture(image: $0) }
        for (i, c) in [(1.30, 0.10, 0.6), (1.05, 0.30, 1.1), (1.55, 0.02, 0.45), (0.90, 0.22, 0.9), (1.20, 0.36, 0.7), (1.45, 0.16, 0.55)].enumerated() {
            let n = SKSpriteNode(texture: art, size: CGSize(width: 130 * c.0, height: 80 * c.0))
            n.zPosition = 3.6 + CGFloat(i) * 0.05
            n.alpha = 0
            let x = Double((i * 97) % 390)
            n.position = at(x, top + 34 + (foot - top) * c.1)
            root.addChild(n)
            banks.append(Bank(node: n, x: x, pace: c.2, most: 0.95))
        }
        for i in 0..<5 {
            let n = SKSpriteNode(texture: PaintedScenery.lightSpot, size: CGSize(width: 520, height: 120 + CGFloat(i % 3) * 34))
            n.color = UIColor(red: 0.86, green: 0.89, blue: 0.91, alpha: 1); n.colorBlendFactor = 1
            let y = field.top(195) - 60 + Double(i) * 42, x = Double((i * 151) % 420)
            n.position = at(x, y)
            // Two lie behind the hills, the rest before all that grows on them.
            n.zPosition = i < 2 ? 9 : 692
            n.alpha = 0
            root.addChild(n)
            mist.append(Bank(node: n, x: x, pace: 0.5 + Double(i % 3) * 0.3, most: 0.95))
        }
        guard place != .sleep else { return }
        for _ in 0..<26 {
            let x = Double.random(in: 8...382)
            let n = SKSpriteNode(texture: PaintedArt.image("glint").map { SKTexture(image: $0) }, size: CGSize(width: 12, height: 12))
            n.setScale(CGFloat.random(in: 0.45...1))
            n.position = at(x, Double.random(in: top + 8...max(top + 9, field.top(x) - 34)))
            // Behind the tree, the sun and the firefly.
            n.zPosition = 2.4; n.blendMode = .add; n.alpha = 0
            root.addChild(n)
            stars.append((n, Double.random(in: 0.5...1.7), Double.random(in: 0...6.28)))
        }
        if place == .today {
            // The lantern is what lights the evening.
            let n = SKSpriteNode(texture: PaintedScenery.lightSpot, size: CGSize(width: 300, height: 300))
            n.color = UIColor(red: 1, green: 0.78, blue: 0.34, alpha: 1); n.colorBlendFactor = 1
            n.blendMode = .add; n.zPosition = 784; n.alpha = 0
            n.position = at(195, 292)
            root.addChild(n)
            lamp = n
        }
    }

    // MARK: Every frame

    /// `light` is how full the lantern is, 0 to 1.
    func step(_ t: Double, _ dt: Double, wind: Double, light: Double, still: Bool) {
        let to = PaintedAir.look
        guard to.isReal || isSet else { return }
        let first = !isSet
        if first { build() }
        ease(to, first || still ? 1 : min(1, dt * 0.7))
        let s = shown, calm = place == .today ? 0.72 : 1.0
        let grey = max(s.rain * 0.9, s.snow * 0.45, s.fog * 0.45, max(0, s.cover - 0.6) * 0.7)
        gloom.alpha = CGFloat(min(0.62, grey * 0.72) * calm)
        let n = place == .sleep ? 0 : s.night, soak = 1 - 0.16 * max(s.rain, s.storm ? 0.8 : 0)
        dusk.color = UIColor(red: CGFloat((1 - 0.56 * n) * soak), green: CGFloat((1 - 0.48 * n) * soak), blue: CGFloat((1 - 0.24 * n) * (1 - 0.08 * s.rain)), alpha: 1)
        lamp?.alpha = CGFloat(n * (0.18 + 0.5 * light) * (0.9 + 0.1 * sin(t * 1.9)))
        let clear = n * max(0, 1 - s.cover * 1.15)
        for st in stars { st.node.alpha = CGFloat(clear * (0.35 + 0.65 * pow(0.5 + 0.5 * sin((still ? 0 : t) * st.rate + st.phase), 2))) }

        let more = max(0, (s.cover - 0.45) / 0.55) * Double(banks.count)
        for i in banks.indices {
            var b = banks[i]
            b.x = drift(b.x, by: (2 + wind * 16) * b.pace * dt, half: Double(b.node.size.width) / 2)
            b.node.position.x = b.x
            b.node.alpha = b.most * CGFloat(LStat.clamp(more - Double(i), 0, 1))
            b.node.color = UIColor(red: 0.46, green: 0.52, blue: 0.62, alpha: 1)
            b.node.colorBlendFactor = CGFloat(min(0.75, grey * 0.9))
            banks[i] = b
        }
        haze.alpha = CGFloat(0.30 * s.fog)
        for i in mist.indices {
            var b = mist[i]
            b.x = drift(b.x, by: (3 + wind * 10) * b.pace * dt, half: 240)
            b.node.position.x = b.x
            b.node.alpha = b.most * CGFloat(max(s.fog, s.rain > 0.85 ? 0.22 : 0) * (0.82 + 0.18 * sin(t * 0.3 + Double(i) * 1.7)))
            mist[i] = b
        }
        lying += ((s.snow > 0.1 ? 0.35 + 0.6 * s.snow : 0) - lying) * (first || still ? 1 : min(1, dt * 0.05))
        guard !still else { hideAll(); return }
        rain(s.rain, t, dt, wind)
        snow(s.snow, t, dt, wind)
        rings(dt)
        storm(s.storm, dt)
    }

    private func ease(_ to: SkyLook, _ k: Double) {
        let was = shown
        var s = to
        func mix(_ a: Double, _ b: Double) -> Double { a + (b - a) * k }
        s.cover = mix(was.cover, to.cover); s.rain = mix(was.rain, to.rain); s.snow = mix(was.snow, to.snow); s.fog = mix(was.fog, to.fog); s.night = mix(was.night, to.night)
        shown = s
    }

    private func drift(_ x: Double, by d: Double, half: Double) -> Double {
        let to = x + d
        return to > 395 + half ? -5 - half : to < -5 - half ? 395 + half : to
    }

    private func hideAll() {
        for d in drops { d.node.isHidden = true }
        for f in flakes { f.node.isHidden = true }
        for r in rings { r.node.isHidden = true }
    }

    // MARK: Rain

    /// Long straight strokes, as rain is printed: some in ink, some left the colour of the paper. Each comes down
    /// at a spot of its own on the ground; some fall far off, behind the hills.
    private func rain(_ much: Double, _ t: Double, _ dt: Double, _ wind: Double) {
        let want = much < 0.02 ? 0 : 18 + LNum.int(much * 118)
        while drops.count < want {
            let ink = drops.count % 5 < 2
            let n = SKSpriteNode(texture: PaintedWeather.stroke)
            n.color = ink ? UIColor(red: 0.08, green: 0.15, blue: 0.30, alpha: 1) : UIColor(red: 0.93, green: 0.96, blue: 1, alpha: 1)
            n.colorBlendFactor = 1
            n.alpha = ink ? 0.42 : 0.62
            n.isHidden = true
            root.addChild(n)
            drops.append(Drop(node: n, near: drops.count % 7 == 0, far: drops.count % 4 == 1))
        }
        for i in drops.indices {
            var d = drops[i]
            if !d.isFalling {
                guard i < want else { d.node.isHidden = true; continue }
                // It starts anywhere, so that a shower does not come in waves.
                land(&d, wind)
                d.y = top - Double.random(in: 0...(foot - top))
            }
            let slant = wind * 210
            d.y += d.speed * dt; d.x += slant * d.size * dt
            if d.y >= d.end {
                if !d.near, !d.far { ring(d.x, d.end, d.size) }
                d.isFalling = false
                if i < want { land(&d, wind); d.y = top - Double.random(in: 10...90) }
            }
            d.node.isHidden = d.y < top - 30 || !d.isFalling
            d.node.position = at(d.x, d.y)
            d.node.zRotation = CGFloat(atan2(slant * d.size, d.speed))
            drops[i] = d
        }
    }

    private func land(_ d: inout Drop, _ wind: Double) {
        d.isFalling = true
        if d.near { d.end = foot + 60; d.size = 1.5 } else {
            // Towards the foot of the picture there is more ground to land on.
            let x = Double.random(in: 0...390), crest = field.top(x)
            d.end = crest + (foot - crest) * pow(Double.random(in: 0...1), 0.8)
            d.size = 0.62 + 0.5 * (d.end - crest) / max(1, foot - crest)
            d.x = x
            if d.far { d.end = crest + 8; d.size = 0.5 }
        }
        d.speed = 620 * d.size
        let fall = (d.end - top) / d.speed
        d.x = (d.near ? Double.random(in: -20...410) : d.x) - wind * 210 * d.size * fall
        d.node.size = CGSize(width: 1.7 * d.size, height: 34 * d.size)
        // The blades nearest the reader are drawn over everything that has a place on the hill.
        d.node.zPosition = d.near ? 781 : d.far ? 9.5 : 690
    }

    /// Where a drop lands: a ring that opens and is gone.
    private func ring(_ x: Double, _ y: Double, _ size: Double) {
        guard x > 0, x < 390, y < foot - 4 else { return }
        if rings.count < 26 {
            let n = SKSpriteNode(texture: PaintedWeather.hoop)
            n.isHidden = true
            root.addChild(n)
            rings.append(Ring(node: n))
        }
        nextRing = (nextRing + 1) % rings.count
        rings[nextRing].age = 0; rings[nextRing].size = size
        let n = rings[nextRing].node
        n.position = at(x, y); n.zPosition = 691
    }

    private func rings(_ dt: Double) {
        for i in rings.indices where rings[i].age < 0.4 {
            rings[i].age += dt
            let k = rings[i].age / 0.4, n = rings[i].node
            n.isHidden = k >= 1
            n.size = CGSize(width: (3 + 11 * k) * rings[i].size, height: (1.2 + 4 * k) * rings[i].size)
            n.alpha = CGFloat(0.75 * (1 - k))
        }
    }

    // MARK: Snow

    private func snow(_ much: Double, _ t: Double, _ dt: Double, _ wind: Double) {
        let want = much < 0.02 ? 0 : 24 + LNum.int(much * 92)
        while flakes.count < want {
            let n = SKSpriteNode(texture: flakes.count % 4 == 0 ? PaintedWeather.crystal : PaintedWeather.dot)
            n.isHidden = true
            root.addChild(n)
            flakes.append(Flake(node: n, phase: Double.random(in: 0...6.28)))
        }
        for i in flakes.indices {
            var f = flakes[i]
            if !f.isFalling {
                guard i < want else { f.node.isHidden = true; continue }
                settle(&f); f.y = Double.random(in: top - 40...f.end)
            }
            if f.lying > 0 {
                f.lying -= dt
                f.node.alpha = CGFloat(min(1, f.lying / 0.7))
                if f.lying <= 0 { f.isFalling = false; if i < want { settle(&f); f.y = top - Double.random(in: 6...60) } }
            } else {
                f.y += (26 + 26 * f.size) * dt
                f.x += (wind * 95 + sin(t * (0.9 + f.size * 0.4) + f.phase) * 16) * dt
                if f.x > 400 { f.x = -8 } else if f.x < -10 { f.x = 398 }
                if f.y >= f.end { f.y = f.end; f.lying = 0.7 }
                f.node.alpha = 1
            }
            f.node.isHidden = !f.isFalling
            f.node.position = at(f.x, f.y)
            f.node.zRotation = CGFloat(t * 0.5 + f.phase)
            flakes[i] = f
        }
    }

    private func settle(_ f: inout Flake) {
        f.isFalling = true; f.lying = 0
        f.x = Double.random(in: 0...390)
        let crest = field.top(f.x), near = pow(Double.random(in: 0...1), 0.9)
        f.end = crest + (foot - crest) * near
        f.size = 0.5 + 0.9 * near
        let wide = (f.node.texture === PaintedWeather.crystal ? 9.0 : 4.6) * f.size
        f.node.size = CGSize(width: wide, height: wide)
        f.node.zPosition = near < 0.16 ? 9.5 : 690
    }

    // MARK: Storm

    /// A bolt of gold leaf somewhere behind the hills, and its light. It is soft, and never comes quickly again.
    private func storm(_ on: Bool, _ dt: Double) {
        guard on else { return }
        boltIn -= dt
        guard boltIn <= 0 else { return }
        boltIn = Double.random(in: 8...19)
        let x = Double.random(in: 50...340), low = field.top(x) + 6, high = top + 20
        let path = CGMutablePath()
        var px = x + Double.random(in: -26...26), py = high
        path.move(to: at(px, py))
        while py < low - 8 {
            py = min(low, py + Double.random(in: 16...34))
            px += Double.random(in: -17...17) + (x - px) * 0.18
            path.addLine(to: at(px, py))
        }
        let bolt = SKShapeNode(path: path)
        bolt.strokeColor = UIColor(red: 1, green: 0.88, blue: 0.52, alpha: 1)
        bolt.lineWidth = 2.2; bolt.glowWidth = 2.5; bolt.lineJoin = .miter
        bolt.zPosition = 3.9; bolt.alpha = 0
        root.addChild(bolt)
        bolt.run(.sequence([.fadeAlpha(to: 1, duration: 0.05), .wait(forDuration: 0.16), .fadeOut(withDuration: 0.5), .removeFromParent()]))
        flash.removeAllActions()
        flash.run(.sequence([.fadeAlpha(to: 0.20, duration: 0.08), .fadeOut(withDuration: 0.7)]))
    }

    // MARK: What it is drawn with

    private static func drawn(_ w: CGFloat, _ h: CGFloat, _ make: (CGContext) -> Void) -> SKTexture {
        SKTexture(image: UIGraphicsImageRenderer(size: CGSize(width: w, height: h)).image { make($0.cgContext) })
    }

    /// A stroke of the brush, thin where it starts.
    static let stroke = drawn(6, 96) { c in
        c.setFillColor(UIColor.white.cgColor)
        c.move(to: CGPoint(x: 2.6, y: 0)); c.addLine(to: CGPoint(x: 3.4, y: 0))
        c.addLine(to: CGPoint(x: 5.4, y: 90)); c.addQuadCurve(to: CGPoint(x: 0.6, y: 90), control: CGPoint(x: 3, y: 99))
        c.closePath(); c.fillPath()
    }
    static let hoop = drawn(42, 18) { c in
        c.setStrokeColor(UIColor(red: 0.95, green: 0.97, blue: 1, alpha: 1).cgColor); c.setLineWidth(3)
        c.strokeEllipse(in: CGRect(x: 2, y: 2, width: 38, height: 14))
    }
    static let dot = drawn(18, 18) { c in
        c.setFillColor(UIColor(red: 0.06, green: 0.14, blue: 0.27, alpha: 0.28).cgColor); c.fillEllipse(in: CGRect(x: 1, y: 1, width: 16, height: 16))
        c.setFillColor(UIColor(red: 0.99, green: 0.98, blue: 0.94, alpha: 1).cgColor); c.fillEllipse(in: CGRect(x: 2.4, y: 2, width: 13.2, height: 13.2))
    }
    /// Six arms, cut out of paper.
    static let crystal = drawn(54, 54) { c in
        c.translateBy(x: 27, y: 27); c.setLineCap(.round)
        for (ink, wide) in [(UIColor(red: 0.06, green: 0.14, blue: 0.27, alpha: 0.35), 6.5), (UIColor(red: 0.99, green: 0.98, blue: 0.94, alpha: 1), 4)] as [(UIColor, CGFloat)] {
            c.setStrokeColor(ink.cgColor); c.setLineWidth(wide)
            for i in 0..<6 {
                let a = CGFloat(i) * .pi / 3
                func p(_ r: CGFloat, _ off: CGFloat) -> CGPoint { CGPoint(x: cos(a + off) * r, y: sin(a + off) * r) }
                c.move(to: .zero); c.addLine(to: p(23, 0))
                c.move(to: p(13, 0)); c.addLine(to: p(20, 0.42))
                c.move(to: p(13, 0)); c.addLine(to: p(20, -0.42))
            }
            c.strokePath()
        }
    }
}
