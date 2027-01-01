import SwiftUI
import LumaCore
import LumaKit
import SpriteKit

// What a painted scene is made of, set out in depth and moved by one wind. Trees, grass and flowers are
// springs that the wind pushes; water, cloth, fur and fields are bent where they are drawn, by the shaders
// below. Everything is placed on a picture 390 wide, y downwards, as the art is.

/// The small programs that bend a picture as it is drawn. `u_t` is seconds, `u_wind` -1 to 1, `u_flow` how
/// far the wind has travelled.
@MainActor
enum PaintedShader {
    /// Shared by everything in one scene.
    final class Clock {
        let t = SKUniform(name: "u_t", float: 0), wind = SKUniform(name: "u_wind", float: 0), flow = SKUniform(name: "u_flow", float: 0)
        /// How much snow lies.
        let snow = SKUniform(name: "u_snow", float: 0)
    }

    private static func make(_ body: String, _ uniforms: [SKUniform]) -> SKShader {
        SKShader(source: "void main() {\n vec2 p = v_tex_coord;\n" + body + "\n}", uniforms: uniforms)
    }

    /// A swell: it travels, heaves and catches the light. `reach` is the height of the heave, as a share of
    /// the picture's own.
    static func water(_ c: Clock, reach: CGFloat, waves: CGFloat = 1) -> SKShader {
        make("""
         float k = 6.2832 * u_waves;
         float blow = 0.75 + 0.55 * abs(u_wind);
         float a = p.x * k * 1.7 - u_t * 1.15 + p.y * 2.4;
         float b = p.x * k * 3.1 - u_t * 1.9 + 1.3;
         float c = p.x * k * 0.8 + u_t * 0.55 + p.y * 3.0;
         p.y += (sin(a) * 0.55 + sin(b) * 0.25 + sin(c) * 0.40) * u_reach * blow;
         p.x += (cos(a) * 0.0060 + cos(b) * 0.0032 + cos(c) * 0.0050) * blow;
         p.x = clamp(p.x, 0.002, 0.998);
         p.y = clamp(p.y, 0.004, 0.996);
         vec4 col = texture2D(u_texture, p);
         float shine = sin(p.x * k * 5.0 - u_t * 1.6 + sin(p.y * 26.0 + u_t * 0.8) * 1.8);
         col.rgb *= 1.0 + 0.10 * smoothstep(0.55, 1.0, shine) - 0.05 * smoothstep(0.4, 1.0, -shine);
         gl_FragColor = col * v_color_mix.a;
        """, [c.t, c.wind, SKUniform(name: "u_reach", float: Float(reach)), SKUniform(name: "u_waves", float: Float(waves))])
    }

    /// Ploughed land: the wind runs over it in bands, and a cloud's shadow crosses now and then.
    static func land(_ c: Clock) -> SKShader {
        make("""
         vec4 col = texture2D(u_texture, p);
         float band = sin(p.x * 9.0 + p.y * 5.0 - u_flow * 1.7 + 1.2 * sin(p.y * 8.0 + u_t * 0.35));
         float shade = sin(p.x * 3.0 - u_flow * 0.32 + 1.3 * sin(p.y * 2.2 + 0.7));
         col.rgb *= 1.0 + (0.05 + 0.17 * abs(u_wind)) * smoothstep(0.45, 1.0, band) - 0.20 * smoothstep(0.30, 0.95, shade);
         float lit = dot(col.rgb, vec3(0.30, 0.59, 0.11));
         col.rgb = mix(col.rgb, vec3(0.84, 0.89, 0.97) * (0.50 + 0.72 * lit) * col.a, u_snow * (0.74 + 0.16 * sin(p.x * 31.0 + sin(p.y * 23.0) * 2.0)));
         gl_FragColor = col * v_color_mix.a;
        """, [c.t, c.wind, c.flow, c.snow])
    }

    /// Snow on what grows: on the upper side of a tree, and on the ends of the grass.
    static func frost(_ c: Clock, from low: CGFloat) -> SKShader {
        make("""
         vec4 col = texture2D(u_texture, p);
         float lit = dot(col.rgb, vec3(0.30, 0.59, 0.11));
         float k = u_snow * smoothstep(u_low, u_low + 0.45, p.y + 0.05 * sin(p.x * 40.0));
         col.rgb = mix(col.rgb, vec3(0.90, 0.94, 1.0) * (0.55 + 0.6 * lit) * col.a, k * 0.86);
         gl_FragColor = col * v_color_mix.a;
        """, [c.snow, SKUniform(name: "u_low", float: Float(low))])
    }

    /// Long curling branches, held at the two sides of the picture and free in the middle.
    static func branches(_ c: Clock) -> SKShader {
        make("""
         float hold = smoothstep(0.0, 0.26, p.x) * smoothstep(0.0, 0.26, 1.0 - p.x);
         float h = 0.25 + 0.75 * p.y;
         float give = hold * h;
         p.x -= give * (u_wind * 0.034 + 0.0045 * sin(u_t * 1.4 + p.y * 9.0) + 0.006 * u_wind * sin(u_t * 3.1 + p.y * 14.0 + p.x * 9.0));
         p.y += give * (0.0050 * sin(u_t * 1.1 + p.x * 8.0) + abs(u_wind) * 0.006);
         gl_FragColor = texture2D(u_texture, p) * v_color_mix.a;
        """, [c.t, c.wind])
    }

    /// A cloud, which never keeps quite the same edge.
    static func cloud(_ c: Clock, seed: CGFloat) -> SKShader {
        make("""
         p.x += 0.016 * sin(p.y * 8.0 + u_t * 0.55 + u_seed) - u_wind * 0.03 * p.y * (1.0 - p.y);
         p.y += 0.022 * sin(p.x * 7.0 - u_t * 0.42 + u_seed * 2.0);
         gl_FragColor = texture2D(u_texture, clamp(p, 0.0, 1.0)) * v_color_mix.a;
        """, [c.t, c.wind, SKUniform(name: "u_seed", float: Float(seed))])
    }

    /// Wings that beat slowly from the body out, and lift on one side in a wind.
    static func wings(_ c: Clock) -> SKShader {
        make("""
         float s = (p.x - 0.5) * 2.0;
         float e = s * s;
         p.y -= e * (0.026 * sin(u_t * 2.3) + 0.010 * sin(u_t * 5.7 + abs(s) * 3.0) * (0.4 + abs(u_wind)) + 0.020 * u_wind * sign(s));
         p.x += s * e * 0.012 * sin(u_t * 2.3 + 0.6);
         gl_FragColor = texture2D(u_texture, clamp(p, 0.0, 1.0)) * v_color_mix.a;
        """, [c.t, c.wind])
    }

    /// The lantern, filled to a height whose surface moves.
    static func lantern(_ c: Clock, level: SKUniform) -> SKShader {
        make("""
         float s = (p.x - 0.5) * 2.0;
         float e = s * s;
         p.y -= e * 0.026 * sin(u_t * 2.3);
         float top = u_level + 0.0045 * sin(p.x * 70.0 + u_t * 2.6);
         vec4 col = texture2D(u_texture, p) * (1.0 - smoothstep(top - 0.004, top + 0.004, p.y));
         col.rgb *= 1.0 + 0.07 * sin(u_t * 1.9) + 0.03 * sin(u_t * 5.3);
         gl_FragColor = col * v_color_mix.a;
        """, [c.t, level])
    }
}

@MainActor
final class PaintedScenery {
    /// Scaled so that one unit in it is one unit of the picture.
    let root = SKNode()
    let clock = PaintedShader.Clock()

    /// Something rooted that the wind bends: a weight on a spring.
    private struct Plant {
        let node: SKSpriteNode
        let x: Double, y: Double, reach: Double
        /// How far a full wind bends it, how strongly it comes back, and how soon it settles.
        let give: Double, stiff: Double, damp: Double
        var bent = 0.0, speed = 0.0
    }
    private struct Cloud { let node: SKSpriteNode; let wide: CGFloat; let pace: CGFloat; let most: CGFloat; var x: CGFloat }
    /// A petal or a leaf of gold in the air.
    private struct Loose { let node: SKSpriteNode; var x: Double, y: Double, vx: Double, vy: Double, spin: Double, phase: Double }
    private struct Star { let node: SKSpriteNode; let rate: Double, phase: Double, most: CGFloat }
    private struct Afloat { let node: SKNode; let home: CGPoint; let lean: CGFloat, sway: CGFloat, pace: Double }

    private let foot: CGFloat
    private var kind: PaintedScene.Kind
    private var plants: [Plant] = [], clouds: [Cloud] = [], loose: [Loose] = [], stars: [Star] = [], afloat: [Afloat] = []
    private var glints: [Star] = []
    private var disc: SKNode?, halo: SKSpriteNode?, door: SKSpriteNode?, runner: SKSpriteNode?
    private var fly: SKNode?, flyBody: SKSpriteNode?, flyLight: SKSpriteNode?, flyGlow: SKSpriteNode?
    private let flyLevel = SKUniform(name: "u_level", float: 0)
    private var night: SKSpriteNode?, jugWater: SKSpriteNode?
    /// Heights that move to where they belong instead of jumping there: the sun, the jug and the lantern.
    private var level: CGFloat?
    private var gustIn = 3.0, wishIn = 5.0
    private let sky: ClosedRange<CGFloat>
    /// The real weather, where there is ground for it to fall on. The Lab's solid is read in front of its picture.
    private var weather: PaintedWeather?
    private var isWhite = false
    private lazy var snowy: SKShader = PaintedShader.frost(clock, from: 0.30)
    private lazy var snowyGrass: SKShader = PaintedShader.frost(clock, from: -0.4)
    /// What the blades are drawn with while snow lies.
    var frost: SKShader? { isWhite ? snowyGrass : nil }

    /// Not `built`, it is only the wind.
    init(_ kind: PaintedScene.Kind, foot: CGFloat, top: CGFloat, built: Bool = true) {
        self.kind = kind
        self.foot = foot
        sky = top...max(top + 1, top + (foot - top) * 0.62)
        guard built else { return }
        build()
        if kind != .lab { weather = PaintedWeather(root: root, place: kind.field.place, field: kind.field, foot: foot, top: top) }
        show()
    }

    // MARK: Setting it out

    private func texture(_ name: String) -> SKTexture? {
        guard let i = PaintedArt.image(name) else { return nil }
        let t = SKTexture(image: i)
        t.filteringMode = .linear
        return t
    }

    private func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: foot - y) }

    @discardableResult
    private func layer(_ name: String, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, z: CGFloat, shader: SKShader? = nil) -> SKSpriteNode {
        let n = SKSpriteNode(texture: texture(name), size: CGSize(width: w, height: h))
        n.position = at(x + w / 2, y + h / 2)
        n.zPosition = z
        n.shader = shader
        root.addChild(n)
        return n
    }

    private func sea(_ name: String, _ y: CGFloat, _ h: CGFloat, z: CGFloat, sway: CGFloat, pace: Double) {
        let n = layer(name, -30, y, 450, h, z: z, shader: PaintedShader.water(clock, reach: 5.5 / h, waves: 1.15))
        afloat.append(Afloat(node: n, home: n.position, lean: sway, sway: sway, pace: pace))
    }

    private func plant(_ name: String, _ x: CGFloat, _ y: CGFloat, height: CGFloat) {
        let tree = name.hasPrefix("tree"), big = name == "big-tree"
        let n = SKSpriteNode(texture: texture(name))
        let shape = n.texture?.size() ?? CGSize(width: 1, height: 1)
        n.size = CGSize(width: height * shape.width / max(1, shape.height), height: height)
        n.anchorPoint = big ? CGPoint(x: 110.0 / 230, y: 10.0 / 290) : CGPoint(x: 0.5, y: tree ? 0.03 : 0.01)
        n.position = at(x, y)
        n.zPosition = y
        root.addChild(n)
        let v = Double(plants.count % 5) * 0.12
        plants.append(Plant(node: n, x: Double(x), y: Double(y), reach: Double(height), give: big ? 0.035 : tree ? 0.17 : 0.62,
                            stiff: big ? 9 : tree ? 22 * (1 + v) : 34 * (1 + v), damp: big ? 1.1 : tree ? 2.0 : 2.6))
    }

    /// A ball tree with a crown of radius `r`.
    private func trees(_ all: [(CGFloat, CGFloat, CGFloat)], gold: Set<Int> = []) {
        for (i, t) in all.enumerated() { plant(gold.contains(i) ? "tree-gold" : "tree", t.0, t.1, height: 42 * t.2 / 14) }
    }

    private func cloud(_ size: CGFloat, y: CGFloat, x: CGFloat, pace: CGFloat, z: CGFloat = 4, alpha: CGFloat = 1) {
        let n = layer("cloud", x, y, 100 * size, 66 * size, z: z, shader: PaintedShader.cloud(clock, seed: x))
        n.alpha = alpha
        clouds.append(Cloud(node: n, wide: 100 * size, pace: pace, most: alpha, x: x + 50 * size))
    }

    private func blowing(_ names: [String], _ count: Int) {
        for i in 0..<count {
            let n = SKSpriteNode(texture: texture(names[i % names.count]), size: CGSize(width: 12, height: 10))
            n.setScale(CGFloat.random(in: 0.5...0.95))
            n.zPosition = 790
            root.addChild(n)
            loose.append(Loose(node: n, x: Double.random(in: 0...390), y: Double.random(in: Double(sky.lowerBound)...Double(foot) - 40), vx: 0, vy: 0, spin: Double.random(in: 0...6), phase: Double.random(in: 0...6)))
        }
    }

    private func starlight(_ count: Int, to low: CGFloat) {
        let glint = texture("glint")
        for _ in 0..<count {
            let n = SKSpriteNode(texture: glint, size: CGSize(width: 11, height: 11))
            let far = CGFloat.random(in: 0...1)
            n.setScale(0.32 + far * far * 0.9)
            n.position = at(CGFloat.random(in: 6...384), CGFloat.random(in: sky.lowerBound + 6...low))
            n.zPosition = 2
            n.blendMode = .add
            root.addChild(n)
            stars.append(Star(node: n, rate: Double.random(in: 0.5...1.9), phase: Double.random(in: 0...6.28), most: CGFloat.random(in: 0.6...1)))
        }
    }

    /// Light lying on the water, in short strokes that come and go.
    private func glitter(_ xs: ClosedRange<CGFloat>, _ ys: ClosedRange<CGFloat>, _ count: Int, z: CGFloat) {
        for _ in 0..<count {
            let n = SKSpriteNode(texture: PaintedScenery.lightSpot, size: CGSize(width: CGFloat.random(in: 12...30), height: 2.6))
            n.color = UIColor(red: 1, green: 0.90, blue: 0.62, alpha: 1); n.colorBlendFactor = 1
            n.position = at(CGFloat.random(in: xs), CGFloat.random(in: ys))
            n.zPosition = z
            n.blendMode = .add
            root.addChild(n)
            glints.append(Star(node: n, rate: Double.random(in: 0.7...2.2), phase: Double.random(in: 0...6.28), most: 0.85))
        }
    }

    private func glow(_ size: CGFloat, _ color: UIColor, z: CGFloat) -> SKSpriteNode {
        let n = SKSpriteNode(texture: PaintedScenery.lightSpot, size: CGSize(width: size, height: size))
        n.color = color; n.colorBlendFactor = 1
        n.blendMode = .add
        n.zPosition = z
        return n
    }

    static let lightSpot: SKTexture = {
        SKTexture(image: UIGraphicsImageRenderer(size: CGSize(width: 128, height: 128)).image { ctx in
            let c = [UIColor(white: 1, alpha: 0.9).cgColor, UIColor(white: 1, alpha: 0.28).cgColor, UIColor(white: 1, alpha: 0).cgColor] as CFArray
            guard let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: c, locations: [0, 0.4, 1]) else { return }
            ctx.cgContext.drawRadialGradient(g, startCenter: CGPoint(x: 64, y: 64), startRadius: 0, endCenter: CGPoint(x: 64, y: 64), endRadius: 64, options: [])
        })
    }()

    private func build() {
        let gold = UIColor(red: 1, green: 0.83, blue: 0.40, alpha: 1)
        switch kind {
        case .today:
            layer("today-back", -8, -12, 406, 583, z: 0)
            cloud(0.55, y: 296, x: 60, pace: 0.8, alpha: 0.92)
            cloud(0.42, y: 268, x: 270, pace: 0.55, alpha: 0.85)
            layer("today-swirls", -8, -6, 406, 583, z: 6, shader: PaintedShader.branches(clock))
            layer("today-hills", 0, 310, 390, 250, z: 10, shader: PaintedShader.land(clock))
            firefly()
            trees([(22, 346, 7), (42, 340, 8), (64, 338, 8.5), (88, 339, 8), (110, 344, 7), (282, 340, 8), (306, 334, 9), (332, 332, 9), (357, 335, 8),
                   (34, 428, 13), (66, 434, 10), (352, 426, 14), (318, 434, 10)], gold: [11])
            for p in [(12, 460, 26), (250, 448, 15), (136, 452, 17), (380, 464, 28)] as [(CGFloat, CGFloat, CGFloat)] { plant("grass", p.0, p.1, height: p.2) }
            for p in [(38, 466, 26), (228, 462, 18), (354, 468, 25)] as [(CGFloat, CGFloat, CGFloat)] { plant("flowers", p.0, p.1, height: p.2) }
            sea("today-sea-a", 440, 120, z: 700, sway: 9, pace: 0.42)
            sea("today-sea-b", 490, 70, z: 710, sway: 13, pace: 0.55)
            glitter(110...290, 482...500, 7, z: 705)
            blowing(["leaf", "leaf", "petal"], 8)
        case .sleep:
            layer("sleep-back", 0, 0, 390, 560, z: 0)
            starlight(34, to: 280)
            let moon = SKNode()
            moon.position = at(140, 150); moon.zPosition = 3
            let light = glow(330, gold, z: -1)
            moon.addChild(light)
            let face = SKSpriteNode(texture: texture("moon"), size: CGSize(width: 200, height: 200))
            moon.addChild(face)
            root.addChild(moon)
            disc = face; halo = light
            cloud(0.62, y: 96, x: 210, pace: 0.8)
            cloud(1.0, y: 226, x: 60, pace: 1.2, z: 12)
            layer("sleep-isle", 0, 280, 200, 130, z: 10, shader: PaintedShader.land(clock))
            trees([(20, 316, 7), (42, 311, 8), (66, 310, 8), (90, 313, 7)])
            for p in [(112, 338, 10), (32, 336, 12)] as [(CGFloat, CGFloat, CGFloat)] { plant("grass", p.0, p.1, height: p.2) }
            sea("sleep-sea-a", 336, 224, z: 20, sway: 6, pace: 0.36)
            glitter(96...190, 372...420, 12, z: 21)
            let d = layer("door", 254, 196, 136, 230, z: 404)
            door = d
            afloat.append(Afloat(node: d, home: d.position, lean: 9, sway: 0, pace: 0.6))
            let n = SKSpriteNode(color: .clear, size: CGSize(width: 390, height: 210))
            n.position = at(195, 471); n.zPosition = 700
            root.addChild(n)
            night = n
        case .train:
            layer("day-back", 0, 0, 390, 560, z: 0)
            cloud(1.05, y: 112, x: 40, pace: 1); cloud(0.7, y: 158, x: 230, pace: 0.7); cloud(0.5, y: 92, x: 330, pace: 0.5)
            let sun = SKNode()
            sun.position = at(300, 268); sun.zPosition = 3
            let light = glow(230, UIColor(red: 1, green: 0.88, blue: 0.55, alpha: 1), z: -1)
            let face = SKSpriteNode(texture: texture("sun"), size: CGSize(width: 132, height: 132))
            sun.addChild(light); sun.addChild(face)
            root.addChild(sun)
            disc = face; halo = light
            layer("train-land", 0, 200, 390, 360, z: 10, shader: PaintedShader.land(clock))
            trees([(16, 246, 8), (40, 240, 9), (66, 238, 9.5), (92, 240, 9), (118, 246, 8), (262, 262, 7), (286, 252, 8), (312, 246, 8.5), (340, 245, 8.5), (368, 249, 8),
                   (54, 402, 17), (100, 414, 12), (338, 408, 16), (300, 420, 11), (372, 428, 12)], gold: [13])
            for p in [(52, 436, 24), (110, 432, 17), (286, 432, 18), (376, 440, 28)] as [(CGFloat, CGFloat, CGFloat)] { plant("grass", p.0, p.1, height: p.2) }
            for p in [(22, 434, 30), (346, 438, 24)] as [(CGFloat, CGFloat, CGFloat)] { plant("flowers", p.0, p.1, height: p.2) }
            let r = layer("runner", 120, 258, 140, 170, z: 428)
            r.anchorPoint = CGPoint(x: 0.5, y: 0); r.position = at(190, 428)
            runner = r
            blowing(["petal", "leaf"], 7)
        case .fuel:
            layer("day-back", 0, 0, 390, 560, z: 0)
            cloud(0.9, y: 176, x: 210, pace: 1); cloud(0.6, y: 236, x: 300, pace: 0.7); cloud(0.75, y: 112, x: 60, pace: 0.8)
            layer("fuel-land", 0, 110, 390, 390, z: 10, shader: PaintedShader.land(clock))
            plant("big-tree", 110, 390, height: 290)
            trees([(196, 344, 8), (220, 350, 9), (372, 382, 8)])
            for p in [(18, 444, 26), (180, 420, 16), (214, 446, 22), (378, 438, 24)] as [(CGFloat, CGFloat, CGFloat)] { plant("grass", p.0, p.1, height: p.2) }
            for p in [(48, 450, 25), (236, 444, 20)] as [(CGFloat, CGFloat, CGFloat)] { plant("flowers", p.0, p.1, height: p.2) }
            layer("jug", 250, 216, 140, 200, z: 404)
            let crop = SKCropNode()
            crop.zPosition = 404.5
            crop.position = at(320, 316)
            crop.maskNode = SKSpriteNode(texture: texture("jug-mask"), size: CGSize(width: 140, height: 200))
            let w = SKSpriteNode(texture: texture("jug-sea"), size: CGSize(width: 150, height: 210))
            w.shader = PaintedShader.water(clock, reach: 0.018, waves: 0.7)
            crop.addChild(w)
            root.addChild(crop)
            jugWater = w
            sea("fuel-sea", 430, 130, z: 700, sway: 11, pace: 0.45)
            glitter(60...330, 468...484, 6, z: 705)
            blowing(["petal", "leaf"], 7)
        case .lab:
            layer("lab-back", 0, -100, 390, 420, z: 0)
            starlight(18, to: 190)
            // Faint, and at the sides: the solid and its labels have to be read in front of it.
            layer("lab-swirls", 0, -100, 390, 420, z: 6, shader: PaintedShader.branches(clock)).alpha = 0.09
            layer("lab-hills", 0, 240, 390, 80, z: 10, shader: PaintedShader.land(clock))
            for p in [(14, 314, 20), (372, 314, 21)] as [(CGFloat, CGFloat, CGFloat)] { plant("grass", p.0, p.1, height: p.2) }
            for p in [(52, 316, 17), (338, 316, 18)] as [(CGFloat, CGFloat, CGFloat)] { plant("flowers", p.0, p.1, height: p.2) }
        }
    }

    private func firefly() {
        let n = SKNode()
        n.position = at(195, 236); n.zPosition = 200
        // The lantern hangs 0.665 of the way down the picture.
        let light = glow(250, UIColor(red: 1, green: 0.86, blue: 0.45, alpha: 1), z: 0)
        light.position = CGPoint(x: 0, y: (0.5 - 0.665) * 340)
        let body = SKSpriteNode(color: .clear, size: CGSize(width: 340, height: 340))
        body.zPosition = 1
        body.shader = PaintedShader.wings(clock)
        let full = SKSpriteNode(texture: texture("fly-light"), size: CGSize(width: 340, height: 340))
        full.zPosition = 2
        full.shader = PaintedShader.lantern(clock, level: flyLevel)
        n.addChild(light); n.addChild(body); n.addChild(full)
        root.addChild(n)
        fly = n; flyBody = body; flyLight = full; flyGlow = light
    }

    /// A drawing of ours as a texture.
    private func drawn<V: View>(_ v: V) -> SKTexture? {
        let r = ImageRenderer(content: v)
        r.scale = 3
        return r.uiImage.map { SKTexture(image: $0) }
    }

    /// The figures changed.
    func set(_ new: PaintedScene.Kind) {
        guard new != kind else { return }
        kind = new
        show()
    }

    /// What depends on the athlete's figures and is drawn once for them.
    private func show() {
        switch kind {
        case .today(let light, let wings):
            flyBody?.texture = drawn(PaintedFirefly(light: nil, wings: wings).frame(width: 340, height: 340))
            flyLight?.isHidden = light == nil
            flyGlow?.isHidden = light == nil
        case .sleep(let stages):
            guard let night else { return }
            if stages.count > 2 {
                night.size = CGSize(width: 390, height: 210); night.position = at(195, 471)
                night.texture = drawn(NightSea(stages: stages).frame(width: 390, height: 210))
                night.shader = PaintedShader.water(clock, reach: 0.017, waves: 1)
            } else {
                night.size = CGSize(width: 450, height: 120); night.position = at(195, 480)
                night.texture = texture("today-sea-a")
                night.shader = PaintedShader.water(clock, reach: 0.04, waves: 1.15)
            }
        case .train, .fuel, .lab: break
        }
    }

    // MARK: Every frame

    /// What the land is lit by: seconds, how far the wind has travelled, and the wind.
    var light: (t: Double, flow: Double, blow: Double) { (Double(clock.t.floatValue), Double(clock.flow.floatValue), Double(clock.wind.floatValue)) }

    /// `t` seconds since it was made, `dt` since the last. `someone` is where Nami is and which way it is
    /// going, if it is moving: it brushes past what grows there.
    func step(_ t: Double, _ dt: Double, lean: CGFloat, someone: (PetSpot, Double)?) {
        let still = LumaMotion.reduced
        let w = still ? 0 : PaintedAir.at(t)
        clock.t.floatValue = still ? 0 : Float(t)
        clock.wind.floatValue = Float(w)
        if !still { clock.flow.floatValue += Float((0.25 * (w < 0 ? -1 : 1) + w * 1.8) * dt) }

        for i in plants.indices {
            var p = plants[i]
            let push = still ? 0 : PaintedAir.at(t, x: p.x) * p.give
            p.speed += ((push - p.bent) * p.stiff - p.speed * p.damp) * dt
            if let (s, way) = someone, abs(s.x - p.x) < 5 + p.reach * 0.35, abs(s.y - p.y) < 12, p.reach < 40 { p.speed += way * 7 * dt * p.give / 0.6 }
            p.bent = min(1, max(-1, p.bent + p.speed * dt))
            p.node.zRotation = CGFloat(-p.bent)
            plants[i] = p
        }
        for i in clouds.indices {
            var c = clouds[i]
            c.x += (CGFloat(w < 0 ? -2 : 2) + CGFloat(w) * 15) * c.pace * CGFloat(dt)
            if c.x > 395 + c.wide / 2 { c.x = -5 - c.wide / 2 } else if c.x < -5 - c.wide / 2 { c.x = 395 + c.wide / 2 }
            c.node.position.x = c.x - lean * 4 * c.pace
            // Out of a clear sky all but the smallest go.
            if let s = weather?.shown { c.node.alpha = s.isReal ? c.most * CGFloat(min(1, (i == 0 ? 0.35 : 0) + s.cover * 2.2) * (1 - 0.35 * s.rain)) : c.most }
            clouds[i] = c
        }
        for i in loose.indices { drift(&loose[i], t, dt, still) }
        for s in stars { s.node.alpha = s.most * CGFloat(pow(0.5 + 0.5 * sin((still ? 0 : t) * s.rate + s.phase), 3)) }
        for s in glints { s.node.alpha = s.most * CGFloat(pow(max(0, sin((still ? 1 : t) * s.rate + s.phase)), 2)) }
        for a in afloat {
            let s = still ? 0 : CGFloat(sin(t * a.pace))
            a.node.position = CGPoint(x: a.home.x + s * a.sway + lean * a.lean, y: a.home.y + (still ? 0 : CGFloat(cos(t * a.pace * 1.4)) * 2.2))
        }
        weather?.step(t, dt, wind: w, light: Double(level ?? 0), still: still)
        whiten()
        figures(still ? 0 : t, dt, lean, still)
        guard !still else { return }
        // No lines are drawn across the Lab's solid.
        if kind != .lab { gust(w, dt) }
        if !stars.isEmpty { wish(dt) }
    }

    /// Snow lies on the land and on all that grows there.
    private func whiten() {
        let lies = weather?.lying ?? 0
        clock.snow.floatValue = Float(lies)
        guard isWhite != (lies > 0.02) else { return }
        isWhite.toggle()
        for p in plants { p.node.shader = isWhite ? snowy : nil }
    }

    private func figures(_ t: Double, _ dt: Double, _ lean: CGFloat, _ still: Bool) {
        func ease(_ to: CGFloat) -> CGFloat {
            let v = level.map { still ? to : $0 + (to - $0) * CGFloat(min(1, dt * 1.6)) } ?? to
            level = v
            return v
        }
        switch kind {
        case .today(let light, _):
            let full = ease(CGFloat(min(1, max(0, (light ?? 0) / 100))))
            flyLevel.floatValue = Float(0.196 + 0.294 * full)
            let flicker = 0.80 + 0.12 * sin(t * 1.9) + 0.05 * sin(t * 5.3)
            flyGlow?.alpha = (0.25 + 0.55 * full) * CGFloat(flicker)
            let w = CGFloat(clock.wind.floatValue)
            fly?.position = CGPoint(x: 195 + lean * 12 + w * 5 + CGFloat(sin(t * 0.6)) * 2.5, y: foot - 236 - CGFloat(sin(t * 1.1)) * 4)
            fly?.zRotation = -w * 0.05 + CGFloat(sin(t * 0.7)) * 0.014 - lean * 0.03
        case .sleep:
            disc?.zRotation = -CGFloat(t) * 0.028
            halo?.alpha = 0.40 + 0.08 * CGFloat(sin(t * 0.8))
            halo?.setScale(1 + 0.04 * CGFloat(sin(t * 0.8)))
        case .train(let done):
            let up = ease(CGFloat(min(1, max(0, done))))
            disc?.zRotation = -CGFloat(t) * 0.052
            disc?.parent?.position.y = foot - (268 - 118 * up)
            halo?.alpha = 0.42 + 0.08 * CGFloat(sin(t * 0.7))
            runner?.zRotation = -CGFloat(sin(t * 5.2)) * 0.023
            runner?.position = CGPoint(x: 190 + lean * 10, y: foot - 428 + CGFloat(abs(sin(t * 5.2))) * 6)
        case .fuel(let water):
            let drunk = ease(CGFloat(min(1, max(0, water))))
            jugWater?.isHidden = drunk < 0.01
            jugWater?.position = CGPoint(x: CGFloat(sin(t * 0.9)) * 2.5, y: -15 - 162 * (1 - drunk))
        case .lab: break
        }
    }

    /// Light enough to go wherever the air goes: lifted in a gust, falling and turning over in a lull.
    private func drift(_ l: inout Loose, _ t: Double, _ dt: Double, _ still: Bool) {
        guard !still else { l.node.isHidden = true; return }
        let w = PaintedAir.at(t, x: l.x)
        l.vx += (w * 105 + sin(t * 1.7 + l.phase) * 9 - l.vx) * min(1, dt * 1.8)
        l.vy += (13 - abs(w) * 26 + sin(t * 2.6 + l.phase * 2) * 13 - l.vy) * min(1, dt * 2.2)
        l.x += l.vx * dt; l.y += l.vy * dt
        l.spin += (1.1 + abs(l.vx) * 0.05) * dt * (l.vx < 0 ? 1 : -1)
        let low = Double(foot) - 24
        if l.x > 404 || l.x < -14 || l.y > low || l.y < Double(sky.lowerBound) - 20 {
            // In again on the side the wind comes from.
            l.x = w > 0 ? -10 : 400
            l.y = Double.random(in: Double(sky.lowerBound) + 40...low - 60)
            l.vx = w * 60; l.vy = 0
        }
        l.node.isHidden = false
        l.node.position = at(CGFloat(l.x), CGFloat(l.y))
        l.node.zRotation = CGFloat(l.spin)
        l.node.yScale = l.node.xScale * CGFloat(0.35 + 0.65 * abs(cos(t * 2.3 + l.phase)))
    }

    /// A strong gust can be seen: a line or two of it, drawn across the picture.
    private func gust(_ w: Double, _ dt: Double) {
        gustIn -= dt
        guard gustIn <= 0, abs(w) > 0.58 else { return }
        gustIn = Double.random(in: 6...10)
        let art = texture("gust"), way: CGFloat = w > 0 ? 1 : -1
        for i in 0..<Int.random(in: 1...2) {
            let n = SKSpriteNode(texture: art, size: CGSize(width: 170, height: 66))
            let s = CGFloat.random(in: 0.42...0.72)
            n.xScale = s * way; n.yScale = s
            n.position = at(way > 0 ? -20 : 410, CGFloat.random(in: sky.lowerBound + 50...sky.upperBound + 40))
            n.zPosition = 800
            n.alpha = 0
            root.addChild(n)
            let cross = SKAction.moveBy(x: way * 430, y: CGFloat.random(in: -18...18), duration: 2.3)
            cross.timingMode = .easeInEaseOut
            n.run(.sequence([.wait(forDuration: Double(i) * 0.35),
                             .group([cross, .sequence([.fadeAlpha(to: 0.62, duration: 0.6), .wait(forDuration: 0.9), .fadeOut(withDuration: 0.7)])]), .removeFromParent()]))
        }
    }

    /// A shooting star.
    private func wish(_ dt: Double) {
        wishIn -= dt
        guard wishIn <= 0 else { return }
        wishIn = Double.random(in: 7...16)
        let left = Bool.random(), way: CGFloat = left ? 1 : -1, long = CGFloat.random(in: 130...210)
        let n = SKSpriteNode(texture: texture("trail"), size: CGSize(width: 84, height: 7))
        n.anchorPoint = CGPoint(x: 1, y: 0.5)
        n.xScale = way * 0.3
        n.zRotation = -0.42 * way
        n.position = at(left ? CGFloat.random(in: 20...170) : CGFloat.random(in: 220...370), CGFloat.random(in: sky.lowerBound + 14...sky.lowerBound + 90))
        n.zPosition = 2.5
        n.alpha = 0
        n.blendMode = .add
        root.addChild(n)
        let go = SKAction.moveBy(x: way * long, y: -long * 0.446, duration: 0.95)
        go.timingMode = .easeOut
        n.run(.sequence([.group([go, .scaleX(to: way, duration: 0.3), .sequence([.fadeIn(withDuration: 0.12), .wait(forDuration: 0.35), .fadeOut(withDuration: 0.48)])]), .removeFromParent()]))
    }
}
