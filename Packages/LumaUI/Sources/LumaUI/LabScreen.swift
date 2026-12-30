import SwiftUI
import LumaCore
import LumaKit
import SceneKit

// MARK: - What the Lab works out

/// The Lab's readings, worked out away from the screen each time the record grows.
@MainActor
final class LabModel: ObservableObject {
    @Published private(set) var read = LabRead()
    @Published private(set) var ready = false
    private var key = ""

    func load(_ env: LumaEnv) async {
        let today = env.today
        let now = "\(today)|\(env.days.count)|\(env.days.last?.recovery ?? -1)|\(env.days.last?.strain ?? -1)|\(env.workouts.count)|\(env.sessions.count)"
        guard now != key else { return }
        let days = env.days, load = env.analysis.load
        let partial = Set(env.nightMarks.map { $0.day })
        let benchmarks = env.benchmarks, sessions = env.sessions, sex = env.profile.sex
        let fresh = env.runPBs.first { $0.distanceM == 1000 }?.seconds
        let end = Date().timeIntervalSince1970
        let points = await env.source.heartRate(from: end - 29 * 86_400, to: end, bucketSeconds: 1800)
        let busy = env.workouts.filter { $0.end > end - 30 * 86_400 }.map { ($0.start - 900, $0.end + 3600) }
        let found = await Task.detached(priority: .userInitiated) { () -> LabRead in
            var r = LabRead()
            r.night = NightCloudModel.read(days: days, today: today, skipping: partial)
            r.land = RecoveryLandscapeModel.read(days: days, today: today, skipping: partial)
            r.form = FormOutlook.Plan.allCases.compactMap { FormOutlookModel.project(load, plan: $0) }
            r.turns = TurningPointModel.read(days: days, today: today, skipping: partial)
            r.month = HeartRelief.build(points, ending: today)
            // The clock is read from quiet hours: a session and the hour after it are not the body's own rhythm.
            let quiet = points.filter { p in !busy.contains { p.t + 1800 > $0.0 && p.t < $0.1 } }
            let half = end - 14 * 86_400
            if let c = BodyClockModel.read(quiet.filter { $0.t >= half }) {
                r.clock = BodyClockModel.compare(c, with: BodyClockModel.read(quiet.filter { $0.t < half }))
            }
            r.race = RaceOddsModel.run(benchmarks: benchmarks, sessions: sessions, sex: sex, format: .openSingles, fresh1kS: fresh)
            return r
        }.value
        guard !Task.isCancelled else { return }
        key = now
        read = found
        ready = true
    }
}

struct LabRead: Equatable, Sendable {
    var night: NightCloud?
    var land: RecoveryLandscape?
    var form: [FormOutlook] = []
    var turns: [TurningPoint] = []
    var month: HeartRelief?
    var clock: BodyClock?
    var race: RaceOdds?
}

/// What can stand on the bench.
enum LabBench: String, CaseIterable, Identifiable {
    case night, land, month, clock, form, race
    var id: String { rawValue }

    var title: String {
        switch self {
        case .night: return "Last night"
        case .land: return "Sleep and strain"
        case .month: return "Your month"
        case .clock: return "Body clock"
        case .form: return "Next two weeks"
        case .race: return "Race odds"
        }
    }
    var symbol: String {
        switch self {
        case .night: return "moon.stars.fill"
        case .land: return "mountain.2.fill"
        case .month: return "square.stack.3d.up.fill"
        case .clock: return "clock.fill"
        case .form: return "chart.bar.fill"
        case .race: return "flag.checkered"
        }
    }
    var view: LumaView3D {
        switch self {
        case .night: return LumaView3D(turn: -0.6, height: 0.26, distance: 7.6, lookAt: SIMD3(0, 0.05, 0), spin: 0.12)
        case .land: return LumaView3D(turn: -0.45, height: 0.62, distance: 7.8, lookAt: SIMD3(0, 0.45, 0), sway: 0.16)
        case .month: return LumaView3D(turn: -0.35, height: 0.66, distance: 8.3, lookAt: SIMD3(0, 0.2, 0), sway: 0.14)
        case .clock: return LumaView3D(height: 0.62, distance: 8.2, lookAt: SIMD3(0, 0.2, 0), sway: 0.12)
        case .form: return LumaView3D(turn: 0.26, height: 0.40, distance: 8.5, lookAt: SIMD3(-0.1, 0.05, 0), sway: 0.10)
        case .race: return LumaView3D(turn: 0.30, height: 0.32, distance: 7.6, lookAt: SIMD3(0, 0.65, 0), sway: 0.12)
        }
    }
}

// MARK: - The screen

/// The Lab: one reading at a time as a solid that can be turned, with what it says under it.
struct LabScreen: View {
    @EnvironmentObject private var env: LumaEnv
    @EnvironmentObject private var router: LumaRouter
    @StateObject private var model = LabModel()
    @State private var plan: FormOutlook.Plan = .usual
    @State private var sleepH = 7.5
    @State private var strain21 = 12.0
    @State private var goal: Double = 0

    @Environment(\.scenePhase) private var phase
    @State private var open = false
    private static let ground = PetField.of(.lab)

    private var bench: LabBench { router.bench }

    var body: some View {
        LumaTabScreen(title: "Lab", subtitle: "Your own numbers, looked at together") {
            EmptyView()
        } content: {
            picker
            stage
            reading
                .id(bench)
                .transition(.opacity)
            turns
            more
        }
        .task(id: "\(env.days.count)|\(env.loaded)|\(LNum.int((env.recordEnd ?? 0) / 3600))") {
            guard env.loaded else { return }
            await model.load(env)
            settle()
        }
    }

    /// The sliders start from the athlete's own day.
    private func settle() {
        if let land = model.read.land {
            if let s = env.analysis.day?.strain { strain21 = LScale.strain21(s) }
            if let avg = env.analysis.sleep.avg7Min { sleepH = avg / 60 }
            strain21 = min(land.strain.upperBound, max(land.strain.lowerBound, strain21))
            sleepH = min(land.sleep.upperBound, max(land.sleep.lowerBound, sleepH))
        }
        if goal == 0, let race = model.read.race { goal = (race.middle / 60).rounded() * 60 }
    }

    private var picker: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(LabBench.allCases) { b in
                        LumaChip(title: b.title, symbol: b.symbol, isOn: b == bench, tint: Luma.volt) {
                            withAnimation(LumaMotion.quick) { router.bench = b }
                        }
                        .id(b)
                    }
                }
                .padding(.horizontal, Luma.gutter)
            }
            .scrollIndicators(.hidden)
            .padding(.horizontal, -Luma.gutter)
            .onAppear { proxy.scrollTo(bench, anchor: .center) }
            .onChange(of: bench) { _, b in withAnimation(LumaMotion.quick) { proxy.scrollTo(b, anchor: .center) } }
        }
    }

    // MARK: The bench

    @ViewBuilder
    private var stage: some View {
        let r = model.read
        ZStack {
            // Dusk between two gold trees, for the solid to stand in.
            if let i = PaintedArt.image("lab-back") {
                Image(uiImage: i).resizable().scaledToFill().frame(height: 330, alignment: .bottom).clipped()
                    // Dimmer in the middle, where the solid and its labels have to be read.
                    .overlay(RadialGradient(stops: [.init(color: Luma.deep.opacity(0.92), location: 0), .init(color: Luma.deep.opacity(0.80), location: 0.62),
                                                    .init(color: Luma.deep.opacity(0.30), location: 1)], center: UnitPoint(x: 0.5, y: 0.42), startRadius: 0, endRadius: 236))
                    .allowsHitTesting(false)
            }
            switch bench {
            case .night: if let c = r.night { solid("night\(c.last.day)\(c.nights.count)", build: { LabSolid.night(c) }) } else { missing }
            case .land: if let l = r.land { solid("land\(l.nights.count)", build: { LabSolid.landscape(l) }, pose: { place($0, l) }) } else { missing }
            case .month: if let m = r.month { solid("month\(m.days.last ?? "")", build: { LabSolid.month(m) }) } else { missing }
            case .clock: if let c = r.clock { solid("clock\(c.days)", build: { LabSolid.clock(c) }) } else { missing }
            case .form: if !r.form.isEmpty { solid("form\(plan.rawValue)", build: { LabSolid.form(r.form, chosen: plan) }) } else { missing }
            case .race: if let o = r.race { solid("race\(o.middle)", build: { LabSolid.race(o) }, pose: { gate($0, o) }) } else { missing }
            }
            // Nami keeps to the hills at the foot of it, and everything else still turns the solid.
            if env.extras.plum {
                NamiField(field: LabScreen.ground, foot: 320, running: open && phase == .active, wide: false, nature: env.pet.nature,
                          busy: { [weak env = env] in env?.recorder?.isRunning ?? false }, felt: { [weak env = env] in env?.petFelt($0) })
            }
        }
        .frame(height: 330)
        .clipped()
        .onAppear { open = true }
        .onDisappear { open = false }
        .overlay(alignment: .top) { Rectangle().fill(Luma.volt).frame(height: 2) }
        .overlay(alignment: .bottom) { Rectangle().fill(Luma.volt).frame(height: 2) }
        .padding(.horizontal, -Luma.gutter)
    }

    private func solid(_ id: String, build: @escaping () -> SCNNode, pose: ((SCNNode) -> Void)? = nil) -> some View {
        LumaStage(id: id, view: bench.view, pose: pose, build: build)
            .id(bench)
            .transition(.opacity)
            .accessibilityElement()
            .accessibilityLabel("\(bench.title), as a solid. What it shows is written below.")
    }

    private func place(_ root: SCNNode, _ land: RecoveryLandscape) {
        guard let spot = root.childNode(withName: "spot", recursively: true) else { return }
        let v = land.value(sleepH: sleepH, strain21: strain21)
        spot.isHidden = v == nil
        let p = LabSolid.spot(land, sleepH: sleepH, strain21: strain21, recovery: v ?? 0)
        spot.position = SCNVector3(p.x, p.y + 0.07, p.z)
    }

    private func gate(_ root: SCNNode, _ odds: RaceOdds) {
        root.childNode(withName: "gate", recursively: true)?.position = SCNVector3(LabSolid.raceX(odds, goal), 0, 0)
    }

    @ViewBuilder
    private var missing: some View {
        if model.ready {
            LumaEmpty(symbol: bench.symbol, title: "Not enough yet", message: need)
        } else {
            ProgressView().tint(Luma.frost)
        }
    }

    private var need: String {
        switch bench {
        case .night: return "This needs \(NightCloudModel.minimum) nights with HRV, resting heart rate and breathing, and last night's too."
        case .land: return "This needs more scored nights that followed days of different strain."
        case .month: return "This needs a few days of heart rate on this phone."
        case .clock: return "This needs about a week of heart rate through the day and the night."
        case .form: return "This needs four weeks of training on this phone."
        case .race: return "This needs a time for all eight stations and a running best. Add them under HYROX, or record a simulation."
        }
    }

    // MARK: What it says

    @ViewBuilder
    private var reading: some View {
        let r = model.read
        VStack(alignment: .leading, spacing: 14) {
            switch bench {
            case .night: if let c = r.night { NightReading(cloud: c) }
            case .land: if let l = r.land { LandReading(land: l, sleepH: $sleepH, strain21: $strain21) }
            case .month: if let m = r.month { MonthReading(relief: m) }
            case .clock: if let c = r.clock { ClockReading(clock: c, usualBed: env.analysis.sleep.typicalBedtime) }
            case .form: if let f = r.form.first(where: { $0.plan == plan }) { FormReading(outlook: f, plan: $plan) }
            case .race: if let o = r.race { RaceReading(odds: o, goal: $goal) }
            }
        }
    }

    @ViewBuilder
    private var turns: some View {
        if model.ready, !model.read.turns.isEmpty {
            LumaSection(title: "Lasting changes")
            LumaNote("Points where a figure settled at a new level and stayed. Each was checked against shuffled copies of your own nights, so an ordinary wobble does not make the list.")
            LumaGroup {
                ForEach(model.read.turns) { t in TurnRow(turn: t) }
            }
        }
    }

    private var more: some View {
        VStack(alignment: .leading, spacing: 12) {
            LumaSection(title: "More to look into")
            LumaGroup {
                link("function", Luma.volt, "What moves your recovery", "Strain, sleep, bedtime and food, fitted together", .drivers)
                link("chart.xyaxis.line", Luma.volt, "Trends", "Every figure over weeks and months", .trends)
                link("lightbulb.fill", Luma.volt, "Insights", "Patterns found in your days", .insights)
                link("cup.and.saucer.fill", Luma.volt, "How much and how late", "Caffeine, alcohol, meals and bedtime", .dose)
                link("scalemass.fill", Luma.volt, "Training load", "Fitness, fatigue and form", .load)
                link("stethoscope", Luma.volt, "Luma Doctor", "The weekly check of your numbers", .doctor)
            }
        }
    }

    private func link(_ symbol: String, _ color: Color, _ title: String, _ detail: String, _ dest: LumaDest) -> some View {
        Button { router.push(dest) } label: { LumaRow(symbol: symbol, symbolColor: color, title: title, subtitle: detail, chevron: true) }.buttonStyle(.plain)
    }
}

// MARK: - Readings

/// The words under a solid: what it shows in one line, then why.
private struct LabWords: View {
    let title: String
    let text: String
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(LumaFont.title(25)).foregroundStyle(Luma.frost).fixedSize(horizontal: false, vertical: true)
            Text(text).font(LumaFont.body(15.5)).foregroundStyle(Luma.mist).lineSpacing(2).fixedSize(horizontal: false, vertical: true)
        }
    }
}

private struct NightReading: View {
    let cloud: NightCloud

    var body: some View {
        LabWords(title: cloud.headline, text: cloud.detail)
        LumaCard {
            VStack(spacing: 14) {
                ForEach(Array(NightCloudModel.metrics.enumerated()), id: \.offset) { i, m in SpreadRow(metric: m, z: cloud.last.z[i]) }
            }
        }
        LumaNote("Each dot is one of your nights, the white ones the last two weeks. The glass holds nine in ten of them. The three figures move together, so a night can be odd as a combination while each figure alone looks normal.")
    }
}

/// Where one figure of last night sits in the athlete's own spread.
private struct SpreadRow: View {
    let metric: LMetric
    let z: Double
    @State private var shown = 0.0

    private var words: String {
        let a = abs(z)
        if a < 0.7 { return "usual" }
        return (a < 1.5 ? "a little " : a < 2.5 ? "" : "very ") + (z > 0 ? "high" : "low")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                Text(metric.title).font(LumaFont.body(14, .medium)).foregroundStyle(Luma.frost)
                Spacer()
                Text(words).font(LumaFont.body(13)).foregroundStyle(Luma.mist)
            }
            GeometryReader { geo in
                let w = geo.size.width
                ZStack(alignment: .leading) {
                    Capsule().fill(Luma.night).frame(height: 6)
                    Capsule().fill(Luma.raised).frame(width: w * 2 / 8, height: 6).offset(x: w * 3 / 8)
                    Circle().fill(metric.tone.color).frame(width: 14, height: 14)
                        .offset(x: w * CGFloat((min(4, max(-4, shown)) + 4) / 8) - 7)
                }
                .frame(height: 14)
            }
            .frame(height: 14)
        }
        .onAppear { withAnimation(LumaMotion.settle) { shown = z } }
        .onChange(of: z) { _, new in withAnimation(LumaMotion.resettle) { shown = new } }
        .accessibilityElement(children: .combine)
    }
}

private struct LandReading: View {
    let land: RecoveryLandscape
    @Binding var sleepH: Double
    @Binding var strain21: Double
    @EnvironmentObject private var env: LumaEnv

    private var title: String {
        guard let v = land.value(sleepH: sleepH, strain21: strain21) else { return "You have not been there yet" }
        return "Mornings like that came in near \(LNum.int(v.rounded()))%"
    }

    private var hour: String? {
        guard let hard = land.hourAfterHard, let easy = land.hourAfterEasy else { return nil }
        return "An extra hour asleep went with \(LFormat.signed(hard)) points after a hard day and \(LFormat.signed(easy)) after an easy one."
    }

    var body: some View {
        LabWords(title: title, text: "Height is the recovery that followed, averaged over the nights nearest to each point. Move the white marker with the sliders.")
        LumaCard {
            VStack(spacing: 18) {
                slide("Sleep", LFormat.clock(minutes: sleepH * 60) + " h", $sleepH, land.sleep, Luma.dusk)
                slide("Strain of the day before", LScale.shownFrom21(strain21, on21: env.profile.strainOn21).formatted(.number.precision(.fractionLength(env.profile.strainOn21 ? 1 : 0))), $strain21, land.strain, Luma.ember)
                if let need = land.sleepNeeded(for: 67, strain21: strain21) {
                    HStack(alignment: .firstTextBaseline) {
                        Text("Least sleep that has gone with a green morning").font(LumaFont.body(14)).foregroundStyle(Luma.mist).fixedSize(horizontal: false, vertical: true)
                        Spacer()
                        Text(LFormat.clock(minutes: need * 60) + " h").font(LumaFont.numeral(24)).foregroundStyle(Luma.volt)
                    }
                }
            }
        }
        if land.useful, let hour { LumaNote(hour) }
        LumaNote(land.useful
                 ? "Built from \(land.nights.count) nights. Tried on nights it had not seen, it accounts for about \(LNum.int((land.leftOutR2 * 100).rounded()))% of how your recovery varies; the rest is everything it cannot see. Holes are combinations you have not lived."
                 : "Built from \(land.nights.count) nights, and so far these two alone do not predict your mornings any better than your average does. Treat it as a map of where you have been, not a forecast.")
    }

    private func slide(_ name: String, _ value: String, _ binding: Binding<Double>, _ range: ClosedRange<Double>, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text(name).font(LumaFont.body(14, .medium)).foregroundStyle(Luma.frost)
                Spacer()
                Text(value).font(LumaFont.numeral(22)).foregroundStyle(Luma.frost)
            }
            Slider(value: binding, in: range).tint(color)
        }
    }
}

private struct MonthReading: View {
    let relief: HeartRelief

    /// The hour of the day whose average is highest, over the days shown.
    private var peak: String? {
        var best: (slot: Int, bpm: Double)?
        for s in 0..<HeartRelief.slots {
            let v = relief.rows.compactMap { $0[s] }
            guard v.count >= 7 else { continue }
            let m = v.reduce(0, +) / Double(v.count)
            if best.map({ m > $0.bpm }) ?? true { best = (s, m) }
        }
        return best.map { "Your heart works hardest around \(LFormat.timeOfDay(minutes: Double($0.slot * 30))), averaging \(LNum.int($0.bpm.rounded())) bpm." }
    }

    var body: some View {
        LabWords(title: "Four weeks of heartbeat", text: "Each strip is a day, midnight to midnight, with today at the front. Valleys are sleep, ridges are training. A ridge that runs from back to front is a habit.")
        if let peak { LumaNote(peak) }
    }
}

private struct ClockReading: View {
    let clock: BodyClock
    let usualBed: Double?

    private var shift: String? {
        guard let s = clock.shift else { return nil }
        if abs(s) < 20 { return "It is where it was two weeks ago." }
        return "That is \(LNum.int(abs(s).rounded())) minutes \(s > 0 ? "later" : "earlier") than two weeks ago."
    }

    var body: some View {
        LabWords(title: "Your low point is about \(LFormat.timeOfDay(minutes: clock.lowAt))",
                 text: "Heart rate away from training rises and falls once a day. Yours is lowest at the violet light and highest at the amber one. " + (shift ?? ""))
        LumaCard {
            HStack(alignment: .top) {
                figure("Lowest", LFormat.timeOfDay(minutes: clock.lowAt))
                figure("Highest", LFormat.timeOfDay(minutes: clock.highAt))
                figure("Swing", "\(LNum.int((clock.swing * 2).rounded())) bpm")
            }
        }
        LumaNote("Read from \(clock.days) days of heart rate with your sessions left out. The low point follows your body's night, so one that drifts later usually means later nights or late light. Meals and stress move it as well.")
    }

    private func figure(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            LumaLabel(label)
            Text(value).font(LumaFont.numeral(27)).foregroundStyle(Luma.frost).lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct FormReading: View {
    let outlook: FormOutlook
    @Binding var plan: FormOutlook.Plan
    @EnvironmentObject private var env: LumaEnv

    private var title: String {
        if let fresh = outlook.freshOn {
            return fresh == outlook.days.first?.day ? "You are fresh now" : "Fresh from \(LumaText.dayTitle(fresh, today: env.today).lowercasedFirst)"
        }
        return "Not fresh within two weeks"
    }

    var body: some View {
        LumaSegmented(selection: $plan, options: FormOutlook.Plan.allCases.map { ($0, $0.title) })
        LabWords(title: title, text: outlook.plan.explanation + " Bars above the glass are days you start fresher than you are fit; below it, tired.")
        LumaCard {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    LumaLabel("Freshest day")
                    Text(LumaText.shortDay(outlook.peak.day)).font(LumaFont.numeral(27)).foregroundStyle(Luma.frost)
                }
                Spacer()
                VStack(alignment: .leading, spacing: 4) {
                    LumaLabel("Fitness given up by then")
                    Text("\(LNum.int((max(0, outlook.fitnessCost) * 100).rounded()))%").font(LumaFont.numeral(27)).foregroundStyle(outlook.fitnessCost > 0.12 ? Luma.amber : Luma.frost)
                }
            }
        }
        LumaNote("From your own load: fitness fades over about six weeks, tiredness over about one. It is arithmetic on training, and knows nothing of sleep, illness or how you feel.")
    }
}

private extension String {
    /// "Tomorrow" inside a sentence, with weekday names left as they are.
    var lowercasedFirst: String { self == "Today" || self == "Tomorrow" ? lowercased() : self }
}

private struct RaceReading: View {
    let odds: RaceOdds
    @Binding var goal: Double

    private var chance: Double { odds.chance(under: goal) }
    private var range: ClosedRange<Double> {
        let last = odds.from + odds.width * Double(max(1, odds.bars.count))
        return odds.from...max(odds.from + 60, last)
    }
    private var percent: String {
        let p = chance * 100
        return p >= 99.5 ? "over 99%" : p < 0.5 ? "under 1%" : "\(LNum.int(p.rounded()))%"
    }

    var body: some View {
        LabWords(title: "Under \(LumaText.duration(goal)): \(percent)", text: "Your race, run \(odds.races.formatted()) times from your own station and running times, each part varying by as much as it does from day to day.")
        LumaCard {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Goal").font(LumaFont.body(14, .medium)).foregroundStyle(Luma.frost)
                    Spacer()
                    Text(LumaText.duration(goal)).font(LumaFont.numeral(24)).foregroundStyle(Luma.volt)
                }
                Slider(value: $goal, in: range, step: 30).tint(Luma.volt)
            }
        }
        LumaSection(title: "Where 5% faster buys the most")
        LumaCard {
            VStack(spacing: 13) {
                let most = max(1, odds.levers.first?.saved ?? 1)
                ForEach(odds.levers.prefix(5)) { l in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(l.title).font(LumaFont.body(14, .medium)).foregroundStyle(Luma.frost)
                            Spacer()
                            Text("−\(LNum.int(l.saved.rounded())) s").font(LumaFont.numeral(19)).foregroundStyle(Luma.frost)
                        }
                        LumaBar(value: l.saved, total: most, color: Luma.aqua, height: 6)
                    }
                }
            }
        }
        LumaNote("Open singles. The most likely finish and its range are under HYROX; this shows how wide the field of your own races is around them.")
    }
}

private struct TurnRow: View {
    let turn: TurningPoint
    var body: some View {
        let color: Color = turn.improved.map { $0 ? Luma.mint : Luma.coral } ?? Luma.mist
        HStack(alignment: .top, spacing: 13) {
            Image(systemName: turn.change > 0 ? "arrow.up.right" : "arrow.down.right").font(.system(size: 13, weight: .bold)).foregroundStyle(color)
                .frame(width: 32, height: 32).background(Circle().fill(color.opacity(0.16)))
            VStack(alignment: .leading, spacing: 3) {
                Text(turn.sentence).font(LumaFont.body(14.5)).foregroundStyle(Luma.frost).fixedSize(horizontal: false, vertical: true)
                Text("Since \(LumaText.shortDay(turn.day))").font(LumaFont.body(12.5)).foregroundStyle(Luma.mist)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16).padding(.vertical, 13)
    }
}
