import SwiftUI
import LumaCore
import LumaKit

/// Today: how recovered you are, what the day is good for, and the day so far.
struct TodayScreen: View {
    @EnvironmentObject private var env: LumaEnv
    @EnvironmentObject private var router: LumaRouter
    @State private var ring: DayRing?
    @State private var stress: LStressDay?

    private var a: LumaAnalysis { env.analysis }
    private var greeting: String { env.profile.name.isEmpty ? LumaText.greeting() : "\(LumaText.greeting()), \(env.profile.name)" }
    /// This morning's recovery, which is how full the firefly's lantern is.
    private var light: Double? { a.lastNight?.day == a.today ? a.lastNight?.recovery : nil }
    /// What the four wings stand for, as shares of the day's own targets.
    private var wings: [WingFigures.Wing] {
        let night = a.sleep.last.flatMap { $0.day == a.today && !$0.partial ? $0.needMetPct : nil }
        let aim = a.call.strainTarget.map { ($0.lowerBound + $0.upperBound) / 2 }
        let strain = a.day?.strain.map(LScale.strain21)
        let eaten = env.fuelTotals(on: env.today), target = env.fuelTargets(on: env.today)
        return [WingFigures.Wing(title: "Sleep", done: night),
                WingFigures.Wing(title: "Training", done: aim.flatMap { t in t > 0 ? (strain ?? 0) / t * 100 : nil }),
                WingFigures.Wing(title: "Food", done: target.kcal > 0 ? eaten.kcal / target.kcal * 100 : nil),
                WingFigures.Wing(title: "Water", done: target.waterMl > 0 ? eaten.waterMl / target.waterMl * 100 : nil)]
    }
    private var dateLine: String { Date().formatted(.dateTime.weekday(.wide).day().month(.wide)) }

    var body: some View {
        LumaTabScreen(title: light.map { "Your light is at \(LNum.int($0.rounded())) today" } ?? greeting,
                      subtitle: light == nil ? dateLine : "\(greeting). \(dateLine)", scene: .today(light: light, wings: wings.map { min(1, ($0.done ?? 0) / 100) }), onFirefly: { router.push(.recovery) }) {
            HStack(spacing: 8) {
                WeatherChip(weather: env.weather)
                StrapChip()
                LumaIconButton(symbol: "person.fill") { router.sheet = .you }
            }
        } content: {
            WingFigures(wings: wings)
            TodayCall(call: a.call, strain21: a.day?.strain.map(LScale.strain21), on21: env.profile.strainOn21)
            TodayFigures(analysis: a, strainOn21: env.profile.strainOn21)
            DayRingHero(analysis: a, ring: ring)
            Group {
                SwitchedOffNote()
                NewBuildNote()
                if a.watch.level >= .watch, a.lastNight?.day == a.today { WatchBanner(watch: a.watch) }
                DataNoticeCard()
                EaseOfferCard()
            }
            Group {
                ReviewPrompt()
                CoachBriefCard()
            }
            Group {
                SuggestedSessionPrompt()
                PlanCard()
            }
            TodayVitals(analysis: a, stress: stress)
            FuelGlance()
            CheckInPrompt()
        }
        // Redrawn when a day is added and as the record grows, so the line keeps up with the strap.
        .task(id: "\(env.days.count)|\(env.sleeps.count)|\(LNum.int((env.recordEnd ?? 0) / 300))") {
            let now = Date().timeIntervalSince1970
            let points = await env.source.heartRate(from: now - 86_400, to: now, bucketSeconds: 300)
            ring = DayRing.build(points, sleeps: env.sleeps, now: now)
            stress = await env.source.stress(day: a.today)
        }
    }
}

/// What each of the firefly's wings says, written out: how much of the day's sleep, training, food and
/// water is done.
struct WingFigures: View {
    struct Wing: Identifiable {
        let title: String
        /// Per cent of the day's target; nil when there is none to set it against.
        let done: Double?
        var id: String { title }
    }
    let wings: [Wing]

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            ForEach(wings) { w in
                VStack(alignment: .leading, spacing: 1) {
                    LumaFigure(value: w.done.map { min(999, $0) }, unit: w.done == nil ? "" : "%", size: 28, color: Luma.volt)
                    LumaLabel(w.title)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
            }
        }
    }
}

// MARK: - Header chip

/// Strap state at a glance: a status light and the battery.
struct StrapChip: View {
    @EnvironmentObject private var live: LumaLive
    @EnvironmentObject private var router: LumaRouter

    var body: some View {
        let s = live.strap
        Button {
            router.sheet = nil
            router.open(.today, .devices)
        } label: {
            HStack(spacing: 6) {
                Circle().fill(s.connected ? (s.secure ? Luma.volt : Luma.amber) : Luma.smoke).frame(width: 7, height: 7)
                if let b = s.battery {
                    // Dimmed while the strap is away: the figure is then the last one it sent.
                    Text("\(LNum.int(b.rounded()))%").font(LumaFont.numeral(15, .semibold)).foregroundStyle(s.connected ? Luma.frost : Luma.mist)
                    Image(systemName: s.charging ? "battery.100.bolt" : (b > 60 ? "battery.75" : b > 25 ? "battery.50" : "battery.25"))
                        .font(.system(size: 12, weight: .medium)).foregroundStyle(b <= 20 ? Luma.coral : Luma.mist)
                } else {
                    Text(s.connected ? "Strap" : "Offline").font(LumaFont.body(12, .semibold)).foregroundStyle(Luma.mist)
                }
            }
            .padding(.horizontal, 12)
            .frame(height: 42)
            .background(RoundedRectangle(cornerRadius: Luma.radiusControl, style: .continuous).fill(Luma.night))
            .overlay(RoundedRectangle(cornerRadius: Luma.radiusControl, style: .continuous).strokeBorder(Luma.volt.opacity(0.7), lineWidth: 1.5))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Hero

/// What today is good for, set straight on the sky, with the strain it suggests and how far along the
/// day is.
struct TodayCall: View {
    let call: DayCall
    let strain21: Double?
    var on21: Bool = true

    private var targetText: String? {
        guard let t = call.strainTarget else { return nil }
        let lo = LNum.int(LScale.shownFrom21(t.lowerBound, on21: on21).rounded()), hi = LNum.int(LScale.shownFrom21(t.upperBound, on21: on21).rounded())
        return "Aim for strain \(lo)–\(hi)"
    }

    private var color: Color {
        switch call.level {
        case .push: return Luma.mint
        case .build, .steady: return Luma.volt
        case .easy, .rest: return Luma.coral
        case .unknown: return Luma.mist
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(call.title).font(LumaFont.title(32)).foregroundStyle(Luma.frost).fixedSize(horizontal: false, vertical: true)
            Text(call.body).font(LumaFont.body(16)).foregroundStyle(Luma.frost.opacity(0.86)).lineSpacing(2).fixedSize(horizontal: false, vertical: true)
            if let t = call.strainTarget {
                StrainTrack(target: t, current: strain21, color: color).padding(.top, 6)
                HStack(alignment: .firstTextBaseline) {
                    if let targetText { Text(targetText).font(LumaFont.body(13.5, .semibold)).foregroundStyle(color) }
                    Spacer()
                }
            }
            if !call.reasons.isEmpty {
                Text(call.reasons.joined(separator: ", ")).font(LumaFont.body(13)).foregroundStyle(Luma.mist).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.top, 4)
    }
}

/// The day's three other headline figures, side by side in one pane.
struct TodayFigures: View {
    let analysis: LumaAnalysis
    let strainOn21: Bool
    @EnvironmentObject private var router: LumaRouter

    /// Today's row, when last night left one. It may have no score.
    private var tonight: LDay? { analysis.lastNight?.day == analysis.today ? analysis.lastNight : nil }
    /// What to put under a night figure when the record behind it is not whole.
    private var nightNote: String? { LumaWords.nightNote(analysis.night) }

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            figure("Strain", value: analysis.day?.strain.map { LScale.shown($0, on21: strainOn21) }, decimals: strainOn21 ? 1 : 0, unit: "", tone: .strain, dest: .strain, note: nil)
            figure("Sleep", value: analysis.sleep.last.flatMap { $0.day == analysis.today ? $0.asleepMin / 60 : nil }, decimals: 1, unit: "h", tone: .sleep, dest: .sleep, note: nightNote)
            figure("HRV", value: tonight?.hrv, decimals: 0, unit: "ms", tone: .hrv, dest: .heart, note: nightNote == nil || tonight?.hrv == nil ? nil : "part night")
        }
        .padding(.vertical, 6)
        .background(LumaPanel())
    }

    /// `note` qualifies a figure the record does not fully back ("to 02:00").
    private func figure(_ label: String, value: Double?, decimals: Int, unit: String, tone: LumaTone, dest: LumaDest, note: String?) -> some View {
        Button { router.push(dest, from: "hero." + label) } label: {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Capsule().fill(tone.color).frame(width: 3, height: 12)
                    Text(label).font(LumaFont.body(13, .medium)).foregroundStyle(Luma.mist)
                }
                LumaFigure(value: value, decimals: decimals, unit: unit, size: 38)
                if nightNote != nil {
                    Text(note ?? " ").font(LumaFont.body(11, .semibold)).foregroundStyle(Luma.amber).lineLimit(1).minimumScaleFactor(0.8)
                }
            }
            .padding(.leading, 18).padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(LumaSinkStyle())
        .lumaZoomSource("hero." + label)
    }
}

// MARK: - Carried over

/// After an update from an earlier version of the app: what that version had been left doing on its
/// own (an alarm, a reminder) and this one switched off, because nothing here could manage it.
struct SwitchedOffNote: View {
    @EnvironmentObject private var live: LumaLive

    var body: some View {
        if !live.switchedOff.isEmpty {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "bell.slash.fill").font(.system(size: 15, weight: .bold)).foregroundStyle(Luma.sky)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Switched off after the update").font(LumaFont.heading(15)).foregroundStyle(Luma.frost)
                    Text("These were set up in the earlier version and Luma has no screen for them, so they have been switched off: \(live.switchedOff.joined(separator: ", ")).")
                        .font(LumaFont.body(13.5)).foregroundStyle(Luma.mist).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Button { withAnimation(LumaMotion.quick) { live.switchedOff = [] } } label: {
                    Image(systemName: "xmark").font(.system(size: 12, weight: .bold)).foregroundStyle(Luma.mist)
                        .frame(width: 30, height: 30).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Dismiss")
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(LumaPanel(tint: Luma.sky))
        }
    }
}

/// A pointer on Today to a session the strap saw and nobody recorded. The choice is made on Train.
struct SuggestedSessionPrompt: View {
    @EnvironmentObject private var env: LumaEnv
    @EnvironmentObject private var router: LumaRouter

    var body: some View {
        if let s = env.suggestions.first {
            Button { router.tab = .train } label: {
                HStack(spacing: 12) {
                    Image(systemName: "waveform.path.ecg").font(.system(size: 15, weight: .bold)).foregroundStyle(Luma.ink)
                        .frame(width: 40, height: 40).background(Circle().fill(Luma.volt))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Looks like a session").font(LumaFont.heading(15)).foregroundStyle(Luma.frost).lineLimit(1).minimumScaleFactor(0.85)
                        Text(LumaText.line(["\(LumaText.dayTitle(s.day, today: env.today)) \(LumaText.time(s.start))",
                                            "\(LNum.int((s.durationS / 60).rounded())) min", "\(LNum.int(s.avgHR.rounded())) bpm"]))
                            .font(LumaFont.body(12.5)).foregroundStyle(Luma.mist).fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 6)
                    Image(systemName: "chevron.right").font(.system(size: 11, weight: .bold)).foregroundStyle(Luma.volt)
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(LumaPanel(tint: Luma.sky.opacity(0.4)))
            }
            .buttonStyle(.plain)
        }
    }
}

// MARK: - Warning banner

struct WatchBanner: View {
    let watch: BodyWatch

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 16, weight: .bold))
                .foregroundStyle(watch.level == .alert ? Luma.coral : Luma.amber)
            VStack(alignment: .leading, spacing: 4) {
                Text(watch.title).font(LumaFont.heading(15)).foregroundStyle(Luma.frost)
                Text(watch.detail).font(LumaFont.body(13.5)).foregroundStyle(Luma.mist).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(LumaPanel(tint: watch.level == .alert ? Luma.coral : Luma.amber))
    }
}

// MARK: - The call

/// The 0–21 strain scale with today's target range lit and a marker for strain so far.
struct StrainTrack: View {
    let target: ClosedRange<Double>
    let current: Double?
    let color: Color
    @State private var shown: Double = 0

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            ZStack(alignment: .leading) {
                Capsule().fill(Luma.night.opacity(0.7)).frame(height: 8)
                Capsule().fill(color.opacity(0.45))
                    .frame(width: w * CGFloat((target.upperBound - target.lowerBound) / 21), height: 8)
                    .offset(x: w * CGFloat(target.lowerBound / 21))
                if current != nil {
                    Circle().fill(Luma.frost).frame(width: 14, height: 14)
                        .overlay(Circle().stroke(Luma.glass, lineWidth: 3))
                        .shadow(color: .white.opacity(0.5), radius: 5)
                        .offset(x: max(0, min(w - 14, w * CGFloat(shown / 21) - 7)))
                }
            }
            .frame(height: 14)
        }
        .frame(height: 14)
        .onAppear { withAnimation(LumaMotion.settle) { shown = current ?? 0 } }
        .onChange(of: current) { _, new in withAnimation(LumaMotion.resettle) { shown = new ?? 0 } }
    }
}

// MARK: - Plan

/// Today's planned sessions and whether they are done, or a way to add one.
struct PlanCard: View {
    @EnvironmentObject private var env: LumaEnv
    @EnvironmentObject private var router: LumaRouter

    var body: some View {
        let day = env.scheduleDays([env.today]).first
        let planned = day?.planned.filter { $0.status != .skipped } ?? []
        let extra = day?.unplannedWorkouts ?? []
        LumaCard {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    LumaLabel("Today's training")
                    Spacer()
                    Button { router.tab = .train } label: {
                        Text("Calendar").font(LumaFont.body(13, .medium)).foregroundStyle(Luma.mist)
                    }
                    .buttonStyle(.plain)
                }
                if planned.isEmpty && extra.isEmpty {
                    Text("Nothing planned").font(LumaFont.heading(17)).foregroundStyle(Luma.frost)
                    Text("Add a session, or start one now and it will appear here.").font(LumaFont.body(14)).foregroundStyle(Luma.mist)
                    Button { router.sheet = .makeWorkout(env.today) } label: { Label("Make me a workout", systemImage: "sparkles") }.buttonStyle(LumaPrimaryButtonStyle(compact: true))
                    HStack(spacing: 10) {
                        Button("Add session") { router.sheet = .plan(nil, env.today) }.buttonStyle(LumaSecondaryButtonStyle(compact: true))
                        Button("Start now") { router.sheet = .go }.buttonStyle(LumaSecondaryButtonStyle(compact: true))
                    }
                }
                ForEach(planned) { p in
                    let done = env.sheet(for: p)?.isOver ?? day?.isDone(p) ?? false
                    HStack(spacing: 12) {
                        Image(systemName: done ? "checkmark" : p.kind.sport.symbol)
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(done ? Luma.ink : Luma.frost)
                            .frame(width: 40, height: 40)
                            .background(Circle().fill(done ? Luma.volt : Color.white.opacity(0.08)))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(p.title).font(LumaFont.heading(16)).foregroundStyle(Luma.frost)
                            Text(planLine(p, done: done)).font(LumaFont.body(13)).foregroundStyle(Luma.mist)
                        }
                        Spacer(minLength: 6)
                        if let s = env.sheet(for: p), !s.isOver {
                            Button(s.isUnderWay ? "Carry on" : "Open") { router.cover = .sheet(s.id) }.buttonStyle(LumaPrimaryButtonStyle(compact: true))
                        } else if !done {
                            Button("Start") { router.sheet = .go }.buttonStyle(LumaPrimaryButtonStyle(compact: true))
                        }
                    }
                }
                ForEach(extra) { w in
                    Button { router.open(.train, .workout(w.id)) } label: {
                        HStack(spacing: 12) {
                            Image(systemName: w.kind.symbol).font(.system(size: 15, weight: .bold)).foregroundStyle(Luma.ink)
                                .frame(width: 40, height: 40).background(Circle().fill(Luma.volt))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(w.sport).font(LumaFont.heading(16)).foregroundStyle(Luma.frost)
                                Text("\(LumaText.time(w.start)) · \(LumaText.duration(w.durationS))").font(LumaFont.body(13)).foregroundStyle(Luma.mist)
                            }
                            Spacer()
                            Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundStyle(Luma.smoke)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func planLine(_ p: PlannedSession, done: Bool) -> String {
        var parts: [String] = []
        if let m = p.startMinutes { parts.append(LFormat.timeOfDay(minutes: Double(m))) }
        parts.append("\(p.durationMin) min")
        parts.append(done ? "Done" : p.intensity.title)
        return parts.joined(separator: " · ")
    }
}

// MARK: - A line with gaps

/// A small line over evenly spaced slots that breaks where a slot has no reading, so missing time
/// looks missing instead of being bridged.
struct GappedSparkline: View {
    var values: [Double?]
    var color: Color

    var body: some View {
        GappedLine(values: values)
            .stroke(color, style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
            .accessibilityHidden(true)
    }
}

struct GappedLine: Shape {
    var values: [Double?]

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let present: [Double] = values.compactMap { $0 }
        guard values.count > 1, let lo = present.min(), let hi = present.max() else { return path }
        let span: Double = max(1, hi - lo)
        let stepX: CGFloat = rect.width / CGFloat(values.count - 1)
        var drawing = false
        for (i, value) in values.enumerated() {
            guard let value else { drawing = false; continue }
            let x: CGFloat = rect.minX + CGFloat(i) * stepX
            let y: CGFloat = rect.maxY - CGFloat((value - lo) / span) * rect.height
            let point = CGPoint(x: x, y: y)
            if drawing {
                path.addLine(to: point)
            } else {
                // A reading on its own still shows: a line of no length with a round cap is a dot.
                path.move(to: point)
                path.addLine(to: point)
                drawing = true
            }
        }
        return path
    }
}

// MARK: - Vitals grid

struct TodayVitals: View {
    let analysis: LumaAnalysis
    let stress: LStressDay?
    @EnvironmentObject private var router: LumaRouter

    private var night: LDay? { analysis.lastNight }

    /// Which night a night-derived figure is from, said under it: never "today" for an older night, and
    /// never unqualified for a night the record only partly holds.
    private var nightLabel: String {
        guard let night else { return "today" }
        guard night.day == analysis.today else { return LumaText.dayTitle(night.day, today: analysis.today).lowercased() + "'s night" }
        switch analysis.night {
        case .cutOff, .stillGoing: return "part of last night"
        case .none, .unjudged, .complete: return "last night"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            LumaSection(title: "Body", action: "Trends") { router.push(.trends) }
            let columns = [GridItem(.flexible(), spacing: 0), GridItem(.flexible(), spacing: 0)]
            LazyVGrid(columns: columns, spacing: 0) {
                tile("Resting heart rate", night?.restingHR, 0, "bpm", .heart, "heart.fill", baseline: analysis.baselines.restingHR, better: false, dest: .heart, from: nightLabel)
                tile("Respiratory rate", night?.respRate, 1, "rpm", .stress, "lungs.fill", baseline: analysis.baselines.respRate, better: nil, dest: .vitals, from: nightLabel)
                tile("Skin temperature", night?.skinTempDev, 1, "°C", .stress, "thermometer.medium", baseline: nil, better: nil, dest: .vitals, signed: true)
                stressTile
                tile("Steps", analysis.day?.steps.map(Double.init), 0, "", .strain, "figure.walk", baseline: nil, better: nil, dest: .strain, grouped: true)
                tile("Active energy", analysis.day?.activeKcal, 0, "kcal", .strain, "flame.fill", baseline: nil, better: nil, dest: .strain, grouped: true)
            }
            .padding(6)
            .background(LumaPanel())
        }
    }

    /// `from` says which night a figure belongs to. A figure from a night the record only partly holds
    /// is not set against the athlete's usual: the comparison would be of unlike things.
    private func tile(_ label: String, _ value: Double?, _ decimals: Int, _ unit: String, _ tone: LumaTone, _ symbol: String,
                      baseline: LBaseline?, better: Bool?, dest: LumaDest, signed: Bool = false, grouped: Bool = false,
                      from: String? = nil) -> some View {
        let partial = from != nil && night?.day == analysis.today && analysis.night.isPartial
        let usual: LBaseline? = partial ? nil : baseline
        return tileBody(label, value, decimals, unit, tone, symbol, baseline: usual, better: better, dest: dest, signed: signed,
                        grouped: grouped, caption: value == nil ? "No reading" : (from ?? (signed ? "from your baseline" : "today")),
                        warn: partial && value != nil)
    }

    private func tileBody(_ label: String, _ value: Double?, _ decimals: Int, _ unit: String, _ tone: LumaTone, _ symbol: String,
                          baseline: LBaseline?, better: Bool?, dest: LumaDest, signed: Bool, grouped: Bool, caption: String,
                          warn: Bool) -> some View {
        Button { router.push(dest, from: "body." + label) } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: symbol).font(.system(size: 11, weight: .bold)).foregroundStyle(tone.color)
                    LumaLabel(label)
                    Spacer(minLength: 0)
                }
                LumaFigure(value: value, decimals: decimals, unit: unit, size: 34, signed: signed, grouped: grouped)
                if let value, let baseline {
                    DeltaBadge(delta: value - baseline.center, decimals: decimals, higherIsBetter: better, suffix: "vs usual")
                } else {
                    Text(caption).font(LumaFont.body(12)).foregroundStyle(warn ? Luma.amber : Luma.smoke)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 104, alignment: .topLeading)
            .contentShape(Rectangle())
        }
        .buttonStyle(LumaSinkStyle())
        .lumaZoomSource("body." + label)
    }

    private var stressTile: some View {
        Button { router.push(.stress, from: "body.stress") } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: "waveform.path.ecg").font(.system(size: 11, weight: .bold)).foregroundStyle(Luma.amber)
                    LumaLabel("Stress")
                    Spacer(minLength: 0)
                }
                if let mean = stress?.mean {
                    Text(LStressDay.band(mean)).font(LumaFont.numeral(34)).foregroundStyle(Luma.frost)
                    LumaSparkline(values: (stress?.hours ?? []).compactMap { $0.level }, color: Luma.amber, fill: false).frame(height: 16)
                } else {
                    Text("–").font(LumaFont.numeral(34)).foregroundStyle(Luma.smoke)
                    Text("Builds through the day").font(LumaFont.body(12)).foregroundStyle(Luma.smoke)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 104, alignment: .topLeading)
            .contentShape(Rectangle())
        }
        .buttonStyle(LumaSinkStyle())
        .lumaZoomSource("body.stress")
    }
}

// MARK: - Fuel glance

struct FuelGlance: View {
    @EnvironmentObject private var env: LumaEnv
    @EnvironmentObject private var router: LumaRouter

    var body: some View {
        let totals = env.fuelTotals(on: env.today)
        let target = env.fuelTargets(on: env.today)
        VStack(alignment: .leading, spacing: 12) {
            LumaSection(title: "Fuel", action: "Open") { router.tab = .fuel }
            LumaCard {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(alignment: .firstTextBaseline) {
                        LumaFigure(value: totals.kcal, unit: "kcal", size: 38, grouped: true)
                        Spacer()
                        Text("of \(LFormat.grouped(target.kcal)) · \(target.dayClass.title.lowercased())").font(LumaFont.body(13)).foregroundStyle(Luma.mist)
                    }
                    LumaBar(value: totals.kcal, total: target.kcal, color: Luma.mint)
                    HStack(spacing: 14) {
                        macro("Protein", totals.proteinG, target.proteinG, Luma.coral)
                        macro("Carbs", totals.carbsG, target.carbsG, Luma.amber)
                        macro("Water", totals.waterMl / 1000, target.waterMl / 1000, Luma.sky, decimals: 1, unit: "L")
                    }
                    HStack(spacing: 8) {
                        LumaQuickAction(symbol: "camera.fill", title: "Photo", tint: Luma.volt) { router.sheet = .fuelAdd(.photo) }
                        LumaQuickAction(symbol: "square.and.pencil", title: "Type", tint: Luma.volt) { router.sheet = .fuelAdd(.meal) }
                        LumaQuickAction(symbol: "drop.fill", title: "250 ml", tint: Luma.volt) { env.logWater(250); LumaHaptics.success() }
                    }
                }
            }
        }
    }

    private func macro(_ label: String, _ value: Double, _ target: Double, _ color: Color, decimals: Int = 0, unit: String = "g") -> some View {
        VStack(alignment: .leading, spacing: 6) {
            LumaLabel(label)
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(String(format: "%.\(decimals)f", value)).font(LumaFont.numeral(22)).foregroundStyle(Luma.frost)
                Text("/ \(String(format: "%.\(decimals)f", target)) \(unit)").font(LumaFont.body(11.5)).foregroundStyle(Luma.smoke)
            }
            LumaBar(value: value, total: target, color: color, height: 5)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Check-in

/// The evening check-in: what happened today that might shape tonight and tomorrow.
struct CheckInPrompt: View {
    @EnvironmentObject private var env: LumaEnv
    @EnvironmentObject private var router: LumaRouter

    var body: some View {
        let existing = env.checkIn(on: env.today)
        Button { router.sheet = .checkIn(env.today) } label: {
            HStack(spacing: 14) {
                Image(systemName: existing == nil ? "square.and.pencil" : "checkmark.circle.fill")
                    .font(.system(size: 18, weight: .semibold)).foregroundStyle(existing == nil ? Luma.frost : Luma.volt)
                    .frame(width: 44, height: 44).background(Circle().fill(Luma.night.opacity(0.7)))
                VStack(alignment: .leading, spacing: 2) {
                    Text(existing == nil ? "Log today" : "Today is logged").font(LumaFont.heading(16)).foregroundStyle(Luma.frost)
                    Text(existing.map { $0.tags.isEmpty ? "Nothing unusual noted" : $0.tags.map { $0.title }.joined(separator: ", ") }
                         ?? "Alcohol, late caffeine, sauna… Luma learns what moves your recovery.")
                        .font(LumaFont.body(13)).foregroundStyle(Luma.mist).multilineTextAlignment(.leading)
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundStyle(Luma.smoke)
            }
            .padding(16)
            .background(LumaPanel())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Coach brief

/// The coach's morning read of the day. Written once a day, and only when the coach is connected
/// and allowed to see health data.
struct CoachBriefCard: View {
    @EnvironmentObject private var env: LumaEnv

    var body: some View { CoachBriefBody(coach: env.coach) }
}

private struct CoachBriefBody: View {
    @ObservedObject var coach: CoachEngine
    @EnvironmentObject private var env: LumaEnv
    @EnvironmentObject private var router: LumaRouter

    private var enabled: Bool { env.profile.morningBrief && coach.hasKey && env.profile.shareHealthWithCoach }

    var body: some View {
        Group {
            if enabled, let brief = coach.brief, coach.briefDay == env.today {
                LumaCard(tint: Luma.sky.opacity(0.4)) {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 6) {
                            Image(systemName: "sparkles").font(.system(size: 12, weight: .bold)).foregroundStyle(Luma.volt)
                            LumaLabel("Coach's read of today")
                            Spacer()
                            Button {
                                Task { await coach.loadBrief(force: true) }
                            } label: {
                                Image(systemName: "arrow.clockwise").font(.system(size: 12, weight: .semibold)).foregroundStyle(Luma.smoke).frame(width: 28, height: 28).contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Write the read again")
                        }
                        Text(brief).font(LumaFont.body(15)).foregroundStyle(Luma.frost).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
                        Button("Talk it through") { router.tab = .coach }
                            .font(LumaFont.body(14, .semibold)).foregroundStyle(Luma.volt).buttonStyle(.plain)
                    }
                }
            } else if enabled, coach.briefLoading {
                LumaCard {
                    HStack(spacing: 10) {
                        ProgressView().controlSize(.small).tint(Luma.volt)
                        Text("Writing this morning's read").font(LumaFont.body(14)).foregroundStyle(Luma.mist)
                    }
                }
            }
        }
        .task(id: env.analysis.lastNight?.day) { if enabled { await coach.loadBrief() } }
        .onChange(of: coach.brief) { _, _ in env.onGlanceChange?() }
    }
}
