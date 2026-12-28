import SwiftUI
import LumaCore
import LumaKit
import SceneKit

// MARK: - The solid

enum DayRingSolid {
    static let inner: Float = 1.42, outer: Float = 2.12

    /// The day as a range of hills round a ring. Now is at the front; the past goes round to the left.
    static func node(_ ring: DayRing, resting: Double, top: Double) -> SCNNode {
        let n = DayRing.count
        let heights = ring.heights()
        // Laid so that a turn to the right brings the past to the front.
        func step(_ c: Int) -> Int { (n - c) % n }
        let raised: [Float?] = (0..<n).map { c in heights[step(c)].map { 0.07 + 1.05 * Float($0) } }
        let span = max(30, top - resting)
        let hills = LMeshes.range(heights: raised, inner: inner, outer: outer, steps: 12) { c, lift in
            let m = ring.moments[step(c)]
            guard let bpm = m.bpm else { return LumaPaint.ground * SIMD4(0.35, 0.35, 0.35, 1) }
            let crest = m.asleep ? LumaPaint.sleep : lumaScale(LumaPaint.effort, (bpm - resting) / span)
            return lumaBlend(crest * SIMD4(0.22, 0.22, 0.34, 1), crest, 0.15 + 0.85 * lift)
        }
        let root = SCNNode()
        root.addChildNode(hills.node(glow: 0.30, shine: 0.4, twoSided: true, rim: 0.25))
        root.addChildNode(hours(ring))
        // Now.
        let now = lumaBead(.white, radius: 0.055, halo: 4.5)
        now.position = SCNVector3(0, 0.06, outer + 0.10)
        now.name = "now"
        root.addChildNode(now)
        return root
    }

    /// A mark for every hour round the outside, and the hour written at midnight, six, noon and six.
    private static func hours(_ ring: DayRing) -> SCNNode {
        let node = SCNNode()
        let calendar = LDate.calendar
        guard let first = calendar.dateInterval(of: .hour, for: Date(timeIntervalSince1970: ring.end))?.start else { return node }
        for k in 0..<24 {
            guard let at = calendar.date(byAdding: .hour, value: -k, to: first) else { continue }
            let back = (ring.end - at.timeIntervalSince1970) / 86_400
            guard back >= 0, back < 0.985 else { continue }
            let angle = -Float(back) * 2 * .pi
            let hour = calendar.component(.hour, from: at)
            let main = hour % 6 == 0
            let dot = lumaBead(UIColor(white: 1, alpha: main ? 0.9 : 0.35), radius: main ? 0.03 : 0.016)
            let r = outer + 0.10
            dot.position = SCNVector3(sin(angle) * r, 0.01, cos(angle) * r)
            node.addChildNode(dot)
            if main {
                let word = LumaStageArt.word(String(format: "%02d", hour))
                word.position = SCNVector3(sin(angle) * (r + 0.24), 0.06, cos(angle) * (r + 0.24))
                node.addChildNode(word)
            }
        }
        return node
    }
}

extension LumaStageArt {
    /// A word that always faces the reader.
    static func word(_ text: String, height: CGFloat = 0.19, color: UIColor = UIColor(white: 1, alpha: 0.75)) -> SCNNode {
        let font = UIFont.systemFont(ofSize: 44, weight: .semibold)
        let s = NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: color])
        let size = CGSize(width: ceil(s.size().width) + 4, height: ceil(s.size().height))
        let format = UIGraphicsImageRendererFormat()
        format.opaque = false
        format.scale = 2
        let image = UIGraphicsImageRenderer(size: size, format: format).image { _ in s.draw(at: CGPoint(x: 2, y: 0)) }
        let plane = SCNPlane(width: height * 1.2 * size.width / size.height, height: height * 1.2)
        let m = SCNMaterial()
        m.lightingModel = .constant
        m.diffuse.contents = image
        m.isDoubleSided = true
        m.writesToDepthBuffer = false
        plane.materials = [m]
        let node = SCNNode(geometry: plane)
        node.constraints = [SCNBillboardConstraint()]
        return node
    }
}

// MARK: - On Today

/// The day so far as a ring of hills with this morning's recovery in the middle of it. Turning the ring
/// goes back through the day: the middle then reads the time at the front and the heart rate there.
struct DayRingHero: View {
    let analysis: LumaAnalysis
    let ring: DayRing?
    @EnvironmentObject private var env: LumaEnv
    @EnvironmentObject private var router: LumaRouter
    @State private var shown: Double = 0
    @State private var index: Int?
    @State private var home = 0
    @State private var away = false

    private var tonight: LDay? { analysis.lastNight?.day == analysis.today ? analysis.lastNight : nil }

    var body: some View {
        let score = tonight?.recovery
        let color = Luma.recovery(score)
        VStack(spacing: 0) {
            ZStack {
                // The ball of light in the middle, in the colour of the score.
                Circle().fill(RadialGradient(colors: [color.opacity(score == nil ? 0.08 : 0.42), color.opacity(0.10), color.opacity(0)],
                                             center: .center, startRadius: 0, endRadius: 150))
                    .frame(width: 300, height: 300)
                    .offset(y: 8)
                    .allowsHitTesting(false)
                if let ring {
                    LumaStage(id: "\(ring.end)|\(ring.recorded)|\(ring.asleep)|\(analysis.today)", view: LumaView3D(height: 0.62, distance: 7.9, lookAt: SIMD3(0, 0.10, 0), sway: 0.05),
                              face: away ? nil : 0, onTurn: turned, onRelease: released, build: {
                        DayRingSolid.node(ring, resting: analysis.baselines.restingHR?.center ?? ring.low, top: env.profile.resolvedMaxHR())
                    })
                    .accessibilityElement()
                    .accessibilityLabel("The last day's heart rate as a ring")
                    .accessibilityHint("Drag sideways to look back through the day")
                } else {
                    Circle().strokeBorder(Color.white.opacity(0.14), lineWidth: 1.5).frame(width: 250, height: 250)
                        .rotation3DEffect(.degrees(52), axis: (x: 1, y: 0, z: 0))
                }
                middle(score)
                    .offset(y: 4)
            }
            .frame(height: 304)
            foot(score)
        }
        .onAppear { withAnimation(LumaMotion.reveal) { shown = score ?? 0 } }
        .onChange(of: score) { _, new in withAnimation(LumaMotion.update) { shown = new ?? 0 } }
        .task(id: home) {
            guard home > 0 else { return }
            try? await Task.sleep(nanoseconds: 2_600_000_000)
            guard !Task.isCancelled else { return }
            away = false
            withAnimation(LumaMotion.quick) { index = nil }
        }
    }

    @ViewBuilder
    private func middle(_ score: Double?) -> some View {
        if let index, let ring {
            let m = ring.moments[index]
            VStack(spacing: -2) {
                Text(LumaText.time(ring.time(of: index))).font(LumaFont.heading(17)).foregroundStyle(Luma.mist)
                Text(m.bpm.map { String(format: "%.0f", $0) } ?? "–").font(LumaFont.numeral(76, .heavy)).foregroundStyle(m.asleep ? Luma.dusk : Luma.frost)
                    .contentTransition(.numericText())
                Text(m.bpm == nil ? "no reading" : m.asleep ? "bpm, asleep" : "bpm").font(LumaFont.label(12)).foregroundStyle(Luma.mist)
            }
            .shadow(color: .black.opacity(0.45), radius: 12)
            .allowsHitTesting(false)
        } else {
            Button { router.push(.recovery) } label: {
                VStack(spacing: -4) {
                    if score != nil {
                        HStack(alignment: .firstTextBaseline, spacing: 1) {
                            RollingNumber(value: shown) { String(format: "%.0f", $0) }.font(LumaFont.numeral(88, .heavy))
                            Text("%").font(LumaFont.numeral(30, .bold)).foregroundStyle(Luma.frost.opacity(0.75))
                        }
                        .foregroundStyle(Luma.frost)
                    } else {
                        Text("–").font(LumaFont.numeral(88, .heavy)).foregroundStyle(Luma.mist)
                    }
                    Text("Recovery").font(LumaFont.label(13)).foregroundStyle(Luma.frost.opacity(0.85))
                }
                .shadow(color: .black.opacity(0.45), radius: 12)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }

    /// The live heart, and how to use the ring.
    private func foot(_ score: Double?) -> some View {
        VStack(spacing: 8) {
            LiveHeartLine(turning: index != nil)
            if score == nil {
                VStack(spacing: 2) {
                    Text(LumaWords.gapLine(analysis.gap))
                    if let last = analysis.lastScored, let earlier = last.recovery {
                        Text("Last score: \(LumaText.dayTitle(last.day, today: analysis.today).lowercased()), \(LNum.int(earlier.rounded()))%")
                    }
                }
                .font(LumaFont.body(13)).foregroundStyle(Luma.mist).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            } else if case .cutOff(let at, _) = analysis.night {
                Text("Scored from a night whose record stops at \(LumaText.time(at)).")
                    .font(LumaFont.body(13)).foregroundStyle(Luma.amber).multilineTextAlignment(.center)
            }
        }
    }

    private func turned(_ angle: Float) {
        away = true
        let i = DayRing.front(turned: Double(angle))
        guard i != index else { return }
        // A tick at every hour gone past.
        if let index, index / 12 != i / 12 { LumaHaptics.select() }
        index = i
    }

    private func released() { home += 1 }
}

/// The heart as it is being read, or when it last was. Opens the day's heart rate.
struct LiveHeartLine: View {
    var turning = false
    @EnvironmentObject private var live: LumaLive
    @EnvironmentObject private var router: LumaRouter

    var body: some View {
        let now = live.strap.liveHeartRate()
        Button { router.push(.heart) } label: {
            HStack(spacing: 7) {
                // Beats at the rate being read. With no live reading it is still.
                BeatingHeart(bpm: now)
                if let bpm = now {
                    Text("\(bpm)").font(LumaFont.numeral(20)).foregroundStyle(Luma.frost).contentTransition(.numericText())
                    Text("bpm now").font(LumaFont.body(13)).foregroundStyle(Luma.mist)
                } else if let last = live.strap.heartRate, let at = live.strap.heartRateAt {
                    Text("\(last)").font(LumaFont.numeral(20)).foregroundStyle(Luma.mist)
                    Text("bpm, \(at.formatted(.relative(presentation: .named)))").font(LumaFont.body(13)).foregroundStyle(Luma.mist)
                } else {
                    Text("No live heart rate").font(LumaFont.body(13)).foregroundStyle(Luma.mist)
                }
            }
            .padding(.horizontal, 14).padding(.vertical, 7)
            .background(Capsule().fill(Luma.glass.opacity(0.35)))
        }
        .buttonStyle(.plain)
        .opacity(turning ? 0.4 : 1)
    }
}
