import SwiftUI
import LumaCore
import LumaKit

// The painted world: gold leaf, ploughed hills, a printed sea and a calm sky, cut into layers so that they
// can drift, lean with the phone and follow the athlete's figures. Each scene says something true: what it
// shows is always written under it as well.

/// The layers, read from the package's own bundle and let go when memory is short.
@MainActor
enum PaintedArt {
    private static let kept = NSCache<NSString, UIImage>()
    private static let folder: URL? = LumaFiles.folder("Painted")

    static func image(_ name: String) -> UIImage? {
        if let i = kept.object(forKey: name as NSString) { return i }
        guard let url = folder?.appendingPathComponent(name + ".webp"), let data = try? Data(contentsOf: url), let raw = UIImage(data: data) else { return nil }
        let ready = raw.preparingForDisplay() ?? raw
        kept.setObject(ready, forKey: name as NSString)
        return ready
    }
}

/// One layer, placed on a scene that is drawn 390 points wide.
private struct PaintedLayer: View {
    let name: String
    let box: CGRect
    let s: CGFloat

    init(_ name: String, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ s: CGFloat) {
        self.name = name; box = CGRect(x: x, y: y, width: w, height: h); self.s = s
    }

    var body: some View {
        if let i = PaintedArt.image(name) {
            Image(uiImage: i).resizable()
                .frame(width: box.width * s, height: box.height * s)
                .position(x: box.midX * s, y: box.midY * s)
                .allowsHitTesting(false)
        }
    }
}

/// The foot of a scene: a wave cut out of paper.
struct PaperEdge: Shape {
    /// Only the edge itself, to be drawn as a line.
    var line = false

    func path(in r: CGRect) -> Path {
        let k = r.width / 390, y = r.maxY - 34
        func p(_ a: CGFloat, _ b: CGFloat) -> CGPoint { CGPoint(x: r.minX + a * k, y: y + b) }
        var path = Path()
        if line {
            path.move(to: p(0, 22))
        } else {
            path.move(to: CGPoint(x: r.maxX, y: r.minY))
            path.addLine(to: CGPoint(x: r.minX, y: r.minY))
            path.addLine(to: p(0, 22))
        }
        path.addCurve(to: p(136, 18), control1: p(44, 2), control2: p(84, 30))
        path.addCurve(to: p(288, 16), control1: p(188, 6), control2: p(232, 0))
        path.addCurve(to: p(390, 10), control1: p(344, 32), control2: p(356, 24))
        if !line { path.closeSubpath() }
        return path
    }
}

/// The firefly. Its lantern is as full as the score; its wings are windows, onto day for what is done and
/// onto night for what is not: the upper two first, then the lower two, left before right.
struct PaintedFirefly: View {
    let light: Double?
    var wings: [Double] = [1, 1, 1, 1]
    var time: Double = 0

    var body: some View {
        GeometryReader { geo in
            let d = min(geo.size.width, geo.size.height)
            let level = CGFloat(min(1, max(0, (light ?? 0) / 100)))
            let flicker = 0.5 + 0.5 * sin(time * 1.9) * 0.6 + 0.2 * sin(time * 5.3)
            ZStack {
                Circle().fill(RadialGradient(colors: [Color(hex: 0xFFE38A).opacity(0.75), Color(hex: 0xFFD45A).opacity(0.25), Color(hex: 0xFFD45A).opacity(0)],
                                             center: .center, startRadius: 0, endRadius: d * 0.34))
                    .frame(width: d * 0.68, height: d * 0.68)
                    .position(x: d * 0.5, y: d * 0.665)
                    .opacity(light == nil ? 0 : (0.35 + 0.65 * Double(level)) * (0.72 + 0.28 * flicker))
                art("fly-night", d)
                art("fly-day", d).mask { WingLight(wings: wings).frame(width: d, height: d) }
                art("fly-gold", d)
                art("fly-light", d)
                    .mask(alignment: .top) {
                        // The lantern runs from 0.510 to 0.804 of the picture.
                        Rectangle().frame(width: d, height: d)
                            .offset(y: d * (0.804 - 0.294 * level) + (light == nil ? d : CGFloat(sin(time * 1.4)) * d * 0.003))
                    }
                    .brightness(0.05 * flicker)
            }
            .frame(width: d, height: d)
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .accessibilityElement()
        .accessibilityLabel("The firefly")
    }

    @ViewBuilder
    private func art(_ name: String, _ d: CGFloat) -> some View {
        if let i = PaintedArt.image(name) { Image(uiImage: i).resizable().frame(width: d, height: d) }
    }
}

/// How far the day has spread along each wing, from the body out.
private struct WingLight: View {
    let wings: [Double]

    var body: some View {
        Canvas { ctx, size in
            let u = size.width / 1254
            for i in 0..<4 {
                let v = i < wings.count ? min(1, max(0, wings[i])) : 0
                guard v > 0.01 else { continue }
                let upper = i < 2, right = i % 2 == 1
                func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: (right ? 1254 - x : x) * u, y: y * u) }
                var area = Path()
                area.move(to: p(627, upper ? 0 : 1254))
                area.addLine(to: p(0, upper ? 0 : 1254))
                area.addLine(to: p(0, 640))
                area.addLine(to: p(320, 595))
                area.addLine(to: p(592, 505))
                area.addLine(to: p(627, 495))
                area.closeSubpath()
                if v >= 0.985 {
                    ctx.fill(area, with: .color(.white))
                } else {
                    let from = max(0, v - 0.05), to = min(1, max(from + 0.002, v + 0.05))
                    let fade = Gradient(stops: [.init(color: .white, location: from), .init(color: .white.opacity(0), location: to)])
                    ctx.fill(area, with: .radialGradient(fade, center: p(592, 490), startRadius: 0, endRadius: (upper ? 600 : 440) * u))
                }
            }
        }
    }
}

/// A fixed run of chance, so that a drawing is the same every time it is drawn.
private struct Dice {
    var state: UInt64
    mutating func next() -> CGFloat {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return CGFloat(Double((state >> 33) & 0xFFFFFF) / Double(0xFFFFFF))
    }
    mutating func next(_ a: CGFloat, _ b: CGFloat) -> CGFloat { a + (b - a) * next() }
}

/// Last night as a sea: a crest is lying awake, a trough is deep sleep.
struct NightSea: View, Equatable {
    let stages: [LStage]

    /// The night as heights from 0 (deep) to 1 (awake), evenly spaced and rounded off.
    var heights: [CGFloat] {
        guard let from = stages.map(\.start).min(), let to = stages.map(\.end).max(), to > from else { return [] }
        let n = 96
        let raw: [CGFloat] = (0..<n).map { i in
            let t = from + (to - from) * (Double(i) + 0.5) / Double(n)
            guard let s = stages.first(where: { t >= $0.start && t < $0.end }) else { return 0.5 }
            switch s.kind {
            case .awake: return 1
            case .rem: return 0.72
            case .light: return 0.46
            case .deep: return 0
            }
        }
        var out = raw
        for _ in 0..<3 {
            let last = out
            for i in 0..<n {
                let a = max(0, i - 2), b = min(n - 1, i + 2)
                out[i] = last[a...b].reduce(0, +) / CGFloat(b - a + 1)
            }
        }
        return out
    }

    var body: some View {
        Canvas { ctx, size in
            let hs = heights
            guard hs.count > 2 else { return }
            let s = size.width / 390
            func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x * s, y: y * s) }
            // The crest sits between 6 and 90 points down; the ends carry on past the sides.
            let crest: [CGPoint] = stride(from: CGFloat(-24), through: 414, by: 3).map { x in
                let f = min(1, max(0, x / 390)) * CGFloat(hs.count - 1)
                let i = min(hs.count - 2, Int(f))
                let v = hs[i] + (hs[i + 1] - hs[i]) * (f - CGFloat(i))
                return CGPoint(x: x, y: 92 - 82 * v)
            }
            let mean = crest.map(\.y).reduce(0, +) / CGFloat(crest.count)
            var body = Path()
            body.addLines(crest.map { pt($0.x, $0.y) })
            body.addLine(to: CGPoint(x: size.width + 30, y: size.height + 10))
            body.addLine(to: CGPoint(x: -30, y: size.height + 10))
            body.closeSubpath()
            ctx.fill(body, with: .color(Color(hex: 0x1C4F86)))
            let tints: [Color] = [Color(hex: 0x5B9CC4), Color(hex: 0x123A6B), Color(hex: 0x8FC0D8), Color(hex: 0x2F74A8)]
            for k in 0..<14 {
                let c = CGFloat(k)
                var stripe = Path()
                stripe.addLines(crest.map { p in
                    let settled = mean + (p.y - mean) * max(0.12, 1 - 0.085 * (c + 1))
                    return pt(p.x, settled + 10 + c * 7.5 * (1 + 0.28 * sin(p.x / 41 + c * 0.3)))
                })
                ctx.stroke(stripe, with: .color(tints[k % 4]), style: StrokeStyle(lineWidth: max(1, 3.6 - c * 0.2) * s, lineCap: .round, lineJoin: .round))
            }
            // The foam: hooked fingers, then beads over their roots.
            var dice = Dice(state: 77)
            let foam = Color(hex: 0xFBF6E6), ink = Color(hex: 0x14263F)
            var beads: [(CGPoint, CGFloat)] = []
            var i = 0
            while i < crest.count - 1 {
                let p = crest[i], slope = crest[i + 1].y - p.y
                beads.append((CGPoint(x: p.x, y: p.y + dice.next(-1, 2)), dice.next(1.8, 3.8)))
                if dice.next() < 0.75 { beads.append((CGPoint(x: p.x + dice.next(-3, 3), y: p.y + dice.next(4, 8)), dice.next(1.2, 2.4))) }
                if dice.next() < 0.5 {
                    let l = dice.next(10, 17), a = -1.75 - max(-1, min(1, slope / 4)) * 0.35 + dice.next(-0.2, 0.2)
                    let t = CGPoint(x: p.x + l * cos(a), y: p.y + l * sin(a))
                    var hook = Path()
                    hook.move(to: pt(p.x - 5, p.y + 2))
                    hook.addCurve(to: pt(t.x - 7.5, t.y + 5.5), control1: pt(p.x - 5, p.y - l * 0.6), control2: pt(t.x - 2, t.y - 3))
                    hook.addCurve(to: pt(t.x + 1, t.y + 9), control1: pt(t.x - 1, t.y + 3.5), control2: pt(t.x + 3, t.y + 4))
                    hook.addCurve(to: pt(p.x + 7, p.y + 2), control1: pt(t.x + 7, t.y + 6), control2: pt(p.x + 9, p.y - l * 0.2))
                    hook.closeSubpath()
                    ctx.fill(hook, with: .color(foam))
                    ctx.stroke(hook, with: .color(ink), lineWidth: 0.6 * s)
                }
                i += dice.next() < 0.4 ? 1 : 2
            }
            func bead(_ c: CGPoint, _ r: CGFloat) -> Path { Path(ellipseIn: CGRect(x: (c.x - r) * s, y: (c.y - r) * s, width: r * 2 * s, height: r * 2 * s)) }
            for (c, r) in beads { ctx.fill(bead(c, r + 0.8), with: .color(ink)) }
            for (c, r) in beads { ctx.fill(bead(c, r), with: .color(foam)) }
        }
    }
}

/// A scene at the head of a screen.
struct PaintedScene: View {
    enum Kind: Equatable {
        /// The score, and how much of sleep, training, food and water is done, each 0 to 1.
        case today(light: Double?, wings: [Double])
        case sleep([LStage])
        /// How much of the week's training is done, 0 to 1.
        case train(Double)
        /// How much of the day's water has been drunk, 0 to 1.
        case fuel(Double)
    }

    let kind: Kind
    /// What a tap on the firefly does.
    var onFirefly: (() -> Void)? = nil
    @EnvironmentObject private var env: LumaEnv
    @Environment(\.scenePhase) private var phase
    @State private var seen = true
    /// Its page is the one being looked at.
    @State private var open = false
    /// Where Nami can go in this one.
    @State private var field: PetField?

    /// Which part of the scene is shown: where it starts, and how tall it is.
    private var window: (top: CGFloat, height: CGFloat) {
        switch kind {
        case .today: return (34, 468)
        case .sleep: return (40, 424)
        case .train: return (74, 386)
        case .fuel: return (92, 404)
        }
    }

    var body: some View {
        GeometryReader { geo in
            let s = geo.size.width / 390
            TimelineView(.animation(minimumInterval: 1.0 / 24, paused: !seen || !open || phase != .active || LumaMotion.reduced)) { line in
                let t = LumaMotion.reduced ? 0 : line.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 36_000)
                let lean = LumaMotion.reduced ? (x: Float(0), y: Float(0)) : LumaTilt.shared.lean()
                layers(t, s, CGFloat(lean.x))
                    .frame(width: geo.size.width, height: 560 * s, alignment: .topLeading)
                    .offset(y: -window.top * s)
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .top)
            .clipShape(PaperEdge())
            .overlay { PaperEdge(line: true).stroke(Luma.volt, lineWidth: 2) }
            .onChange(of: geo.frame(in: .global).maxY > 0, initial: true) { _, on in seen = on }
        }
        .aspectRatio(390 / window.height, contentMode: .fit)
        .onAppear {
            open = true
            if field == nil { field = ground }
            if !LumaMotion.reduced { LumaTilt.shared.begin() }
        }
        .onDisappear {
            open = false
            if !LumaMotion.reduced { LumaTilt.shared.end() }
        }
        .onChange(of: kind) { _, _ in if case .sleep = kind { field = ground } }
    }

    private var ground: PetField {
        switch kind {
        case .today: return .of(.today)
        case .sleep(let stages): return .of(.sleep, crests: NightSea(stages: stages).heights.map { Double($0) })
        case .train: return .of(.train)
        case .fuel: return .of(.fuel)
        }
    }

    /// What Nami goes to look at when it changes, and how much of it there is.
    private var news: (PetThing.Kind, Double)? {
        switch kind {
        case .today(let light, let wings): return (.firefly, (light ?? 0) / 100 + wings.reduce(0, +))
        case .sleep: return nil
        case .train(let done): return (.runner, done)
        case .fuel(let water): return (.jug, water)
        }
    }

    /// Nami, who lives in the picture: in front of the hills, behind the nearest water.
    @ViewBuilder
    private func nami(_ s: CGFloat, _ lean: CGFloat) -> some View {
        if env.extras.plum, let field {
            // Down to where the paper is cut.
            let foot = window.top + window.height - 22
            NamiField(field: field, foot: foot, running: seen && open && phase == .active, about: news?.0, amount: news?.1 ?? 0, nature: env.pet.nature,
                      busy: { [weak env = env] in env?.recorder?.isRunning ?? false }, felt: { [weak env = env] in env?.petFelt($0) }, tapped: tapped)
                .frame(width: 390 * s, height: (foot - window.top) * s)
                .position(x: 195 * s, y: (foot + window.top) / 2 * s)
                .offset(x: lean * 6 * s)
        }
    }

    private func tapped(_ p: PetSpot) -> Bool {
        guard let onFirefly, abs(p.x - 195) < 46, p.y > 130, p.y < 316 else { return false }
        onFirefly()
        return true
    }

    /// Layers nearer the eye move further, as the phone leans and as the water runs.
    @ViewBuilder
    private func layers(_ t: Double, _ s: CGFloat, _ lean: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            switch kind {
            case .today(let light, let wings):
                PaintedLayer("today-back", 0, 0, 390, 560, s).scaleEffect(1.04).offset(x: -lean * 5 * s)
                PaintedLayer("today-hills", 0, 310, 390, 250, s).scaleEffect(x: 1.05).offset(x: lean * 6 * s)
                PaintedFirefly(light: light, wings: wings, time: t)
                    .frame(width: 340 * s, height: 340 * s)
                    .position(x: 195 * s, y: (236 + CGFloat(sin(t * 1.1)) * 4) * s)
                    .rotationEffect(.degrees(sin(t * 0.7) * 0.8 + Double(lean) * 2))
                    .offset(x: lean * 12 * s)
                    .allowsHitTesting(false)
                nami(s, lean)
                sea("today-sea-a", 440, 120, t, s, lean, 9, 0.42)
                sea("today-sea-b", 490, 70, t, s, lean, 13, 0.55)
            case .sleep(let stages):
                PaintedLayer("sleep-back", 0, 0, 390, 560, s)
                PaintedLayer("moon", 0, 0, 200, 200, s)
                    .frame(width: 200 * s, height: 200 * s)
                    .rotationEffect(.degrees(t * 1.6))
                    .shadow(color: Color(hex: 0xF6D987).opacity(0.45), radius: 34)
                    .position(x: 140 * s, y: 150 * s).offset(x: -lean * 4 * s)
                cloud(0.62, 96, 210, t, 2.2, s)
                PaintedLayer("sleep-isle", 0, 280, 200, 130, s).offset(x: lean * 3 * s)
                cloud(1.0, 226, 60, t, 3.4, s)
                sea("sleep-sea-a", 336, 224, t, s, lean, 6, 0.36)
                PaintedLayer("door", 254, 196, 136, 230, s).offset(x: lean * 9 * s, y: CGFloat(sin(t * 0.6)) * 2.5 * s)
                nami(s, 0)
                if stages.count > 2 {
                    NightSea(stages: stages).equatable()
                        .frame(width: 390 * s, height: 210 * s)
                        .position(x: 195 * s, y: (366 + 105 + CGFloat(sin(t * 0.5)) * 2) * s)
                        .allowsHitTesting(false)
                } else {
                    sea("today-sea-a", 420, 120, t, s, lean, 9, 0.42)
                }
            case .train(let done):
                PaintedLayer("day-back", 0, 0, 390, 560, s)
                cloud(1.05, 112, 40, t, 2.6, s)
                cloud(0.7, 158, 230, t, 1.8, s)
                PaintedLayer("sun", 0, 0, 132, 132, s)
                    .frame(width: 132 * s, height: 132 * s)
                    .rotationEffect(.degrees(t * 3))
                    .position(x: 300 * s, y: (268 - 118 * CGFloat(min(1, max(0, done)))) * s)
                PaintedLayer("train-land", 0, 200, 390, 360, s).scaleEffect(x: 1.04).offset(x: lean * 5 * s)
                PaintedLayer("runner", 0, 0, 140, 170, s)
                    .frame(width: 140 * s, height: 170 * s)
                    .rotationEffect(.degrees(sin(t * 5.2) * 1.3), anchor: .bottom)
                    .position(x: 190 * s, y: (343 - CGFloat(abs(sin(t * 5.2))) * 6) * s).offset(x: lean * 10 * s)
                nami(s, lean)
            case .fuel(let water):
                let drunk = CGFloat(min(1, max(0, water)))
                PaintedLayer("day-back", 0, 0, 390, 560, s)
                cloud(0.9, 176, 210, t, 2.4, s)
                cloud(0.6, 236, 300, t, 1.7, s)
                PaintedLayer("fuel-land", 0, 110, 390, 390, s).scaleEffect(x: 1.03).offset(x: lean * 4 * s)
                Group {
                    PaintedLayer("jug", 250, 216, 140, 200, s)
                    PaintedLayer("jug-sea", 250, 226 + 162 * (1 - drunk), 140, 210, s)
                        .offset(x: CGFloat(sin(t * 0.9)) * 3 * s, y: drunk < 0.01 ? 400 * s : CGFloat(sin(t * 1.3)) * 1.5 * s)
                        .mask { PaintedLayer("jug-mask", 250, 216, 140, 200, s) }
                }
                .offset(x: lean * 9 * s)
                nami(s, lean)
                sea("fuel-sea", 430, 130, t, s, lean, 11, 0.45)
            }
        }
    }

    private func sea(_ name: String, _ y: CGFloat, _ h: CGFloat, _ t: Double, _ s: CGFloat, _ lean: CGFloat, _ reach: CGFloat, _ pace: Double) -> some View {
        PaintedLayer(name, -30, y, 450, h, s)
            .offset(x: (CGFloat(sin(t * pace)) * reach + lean * reach) * s, y: CGFloat(cos(t * pace * 1.4)) * 2.5 * s)
    }

    /// A cloud crosses and comes round again.
    private func cloud(_ size: CGFloat, _ y: CGFloat, _ from: Double, _ t: Double, _ pace: Double, _ s: CGFloat) -> some View {
        let x = CGFloat((from + t * pace).truncatingRemainder(dividingBy: 520)) - 110
        return PaintedLayer("cloud", x, y, 100 * size, 66 * size, s)
    }
}

/// The clear space at the top of the phone, which a scene runs up behind.
@MainActor
enum LumaSafe {
    static var top: CGFloat {
        let windows = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.windows.first }
        return windows.map { $0.safeAreaInsets.top }.max() ?? 0
    }
}
