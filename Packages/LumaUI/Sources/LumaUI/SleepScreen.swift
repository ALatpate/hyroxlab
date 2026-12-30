import SwiftUI
import LumaCore
import LumaKit

/// One night in detail, with the schedule, debt and history around it.
struct SleepScreen: View {
    @EnvironmentObject private var env: LumaEnv
    @EnvironmentObject private var router: LumaRouter
    @State private var day: String = ""
    @State private var nightHR: [LHRPoint] = []

    private var summary: SleepSummary { env.analysis.sleep }
    private var night: SleepNight? { summary.nights.last { $0.day == day } }
    /// The night's heart rate laid on the clock from lights-out to waking, so a stretch with no
    /// readings shows as a break in the line.
    private var nightGrid: TimeGrid {
        TimeGrid(nightHR, from: night?.main?.start ?? (nightHR.first?.t ?? 0), to: night?.main?.end, step: 300)
    }

    var body: some View {
        LumaDetailScreen(title: "Sleep") {
            // The night as a sea: a crest is lying awake, a trough is deep sleep, and the door is waking up.
            PaintedScene(kind: .sleep(night?.main?.stages ?? []))
                .id(night?.day)
                // Its sky comes out of the page's own, so it has no top edge under the title.
                .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.16)], startPoint: .top, endPoint: .bottom))
                .padding(.horizontal, -Luma.gutter).padding(.top, -4)
                .accessibilityHidden(true)
            if summary.nights.isEmpty {
                LumaCard {
                    LumaEmpty(symbol: "moon.zzz.fill", title: "No nights recorded yet",
                              message: "Wear the strap to bed and sync in the morning. Your first night appears here.")
                }
            } else {
                DayStepper(day: $day, earliest: summary.nights.first?.day, today: env.today)
                if let n = night {
                    if n.partial { NightRecordNote(night: env.nightRecord(on: n.day)) }
                    SleepHero(night: n)
                    if let main = n.main, !main.stages.isEmpty {
                        LumaCard {
                            VStack(alignment: .leading, spacing: 12) {
                                HStack {
                                    LumaLabel("Stages")
                                    Spacer()
                                    Text("\(LumaText.time(main.start)) – \(LumaText.time(main.end))").font(LumaFont.body(13, .medium)).foregroundStyle(Luma.mist)
                                }
                                LumaHypnogram(stages: main.stages).id(n.day)
                                if main.incomplete {
                                    LumaNote("The strap flagged this night's staging as possibly incomplete.")
                                }
                                LumaNote("Stages are a rough guide. A wrist strap agrees with a sleep lab on the stage of a given half minute only about six times in ten, so read the shape of the night, not the minutes. Time asleep is far more dependable.")
                            }
                        }
                    }
                    StageBreakdown(night: n).id("stages-\(n.day)")
                    StatGrid {
                        StatCell(label: "Efficiency", value: n.efficiency.map { String(format: "%.0f", $0) } ?? "–", unit: "%", note: "Asleep while in bed")
                        StatCell(label: "Time in bed", value: LFormat.clock(minutes: n.inBedMin), unit: "h")
                        StatCell(label: "Wake-ups", value: n.awakenings.map { String($0) } ?? "–", note: n.awakeMin.map { "\(LNum.int($0.rounded())) min awake" })
                        StatCell(label: "Restorative", value: n.restorativePct.map { String(format: "%.0f", $0) } ?? "–", unit: "%", note: "Deep + REM share")
                        StatCell(label: "Sleeping heart rate", value: env.day(n.day)?.restingHR.map { String(format: "%.0f", $0) } ?? "–", unit: "bpm")
                        StatCell(label: "HRV", value: env.day(n.day)?.hrv.map { String(format: "%.0f", $0) } ?? "–", unit: "ms")
                    }
                    if nightHR.count > 6 {
                        LumaCard {
                            VStack(alignment: .leading, spacing: 10) {
                                HStack {
                                    LumaLabel("Heart rate overnight")
                                    Spacer()
                                    if let low = nightHR.map({ $0.lo }).min() {
                                        Text("Lowest \(LNum.int(low.rounded())) bpm").font(LumaFont.body(13, .medium)).foregroundStyle(Luma.mist)
                                    }
                                }
                                LumaLineChart(values: nightGrid.values, labels: nightGrid.labels, color: Luma.coral,
                                              height: 150, replay: n.day, gaps: true)
                            }
                        }
                    }
                    if !n.naps.isEmpty {
                        LumaGroup {
                            ForEach(n.naps) { nap in
                                LumaRow(symbol: "moon.zzz.fill", symbolColor: Luma.dusk, title: "Nap",
                                        subtitle: "\(LumaText.time(nap.start)) – \(LumaText.time(nap.end))") {
                                    Text(LFormat.hm(minutes: nap.asleepMin)).font(LumaFont.numeral(18, .semibold)).foregroundStyle(Luma.frost)
                                }
                            }
                        }
                    }
                } else {
                    LumaCard {
                        LumaEmpty(symbol: "moon.zzz", title: "No sleep recorded", message: "Nothing was recorded for this night.")
                    }
                }

                LumaSection(title: "Tonight")
                TonightCard(summary: summary)

                LumaSection(title: "Schedule")
                ScheduleCard(summary: summary, regularity: env.analysis.regularity)

                LumaSection(title: "History")
                MetricHistoryCard(metric: .sleepHours, style: .bars, title: "Time asleep", goal: summary.tonightNeedMin / 60)
                MetricHistoryCard(metric: .deepMin, style: .bars, title: "Deep sleep", color: LStageKind.deep.color)
                MetricHistoryCard(metric: .remMin, style: .bars, title: "REM sleep", color: LStageKind.rem.color)
                Button { router.push(.dose) } label: {
                    LumaRow(symbol: "clock.badge.questionmark", symbolColor: Luma.volt, title: "How much and how late",
                            subtitle: "Caffeine, alcohol, your last meal and bedtime against the morning after", chevron: true)
                        .background(LumaPanel())
                }
                .buttonStyle(.plain)
            }
        }
        .onAppear { if day.isEmpty { day = summary.last?.day ?? env.today } }
        .task(id: day) {
            guard let main = night?.main else { nightHR = []; return }
            nightHR = await env.source.heartRate(from: main.start, to: main.end, bucketSeconds: 300)
        }
    }
}

/// Time asleep against the night's need, with the score ring.
struct SleepHero: View {
    let night: SleepNight

    var body: some View {
        let total = night.asleepMin + night.napMin
        VStack(alignment: .leading, spacing: 10) {
            if let main = night.main, main.stages.count > 2 {
                LumaStage(id: "night\(main.start)\(main.stages.count)", view: LumaView3D(turn: 0.34, height: 0.42, distance: 7.2, lookAt: SIMD3(0, 0.42, 0), fieldOfView: 26, sway: 0.13), build: { HeroSolid.night(main.stages) })
                .frame(height: 210)
                .padding(.horizontal, -Luma.gutter)
                .accessibilityHidden(true)
            }
            HStack(alignment: .bottom, spacing: 18) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Time asleep").font(LumaFont.body(14, .medium)).foregroundStyle(Luma.mist)
                    Text(LFormat.hm(minutes: night.asleepMin)).font(LumaFont.numeral(58, .heavy)).foregroundStyle(Luma.frost).lineLimit(1).minimumScaleFactor(0.7)
                }
                Spacer(minLength: 8)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Score").font(LumaFont.body(14, .medium)).foregroundStyle(Luma.mist)
                    LumaFigure(value: night.score, size: 58, color: Luma.dusk)
                }
            }
            if let main = night.main, main.stages.count > 2 {
                Text("In the picture, troughs are deep sleep, crests are lying awake, and the door is waking up.")
                    .font(LumaFont.body(13)).foregroundStyle(Luma.smoke).fixedSize(horizontal: false, vertical: true)
            }
            if night.partial {
                // A night cut short by missing data is not a short night: it is not set against the need.
                Text("In the part that was recorded").font(LumaFont.body(14)).foregroundStyle(Luma.amber).fixedSize(horizontal: false, vertical: true)
            } else {
                LumaBar(value: total, total: night.needMin, color: Luma.dusk, height: 8)
                Text("\(LNum.int(night.needMetPct.rounded()))% of the \(LFormat.hm(minutes: night.needMin)) you needed").font(LumaFont.body(14)).foregroundStyle(Luma.mist)
            }
            if night.napMin > 0 {
                Text("Includes \(LFormat.hm(minutes: night.napMin)) of naps").font(LumaFont.body(13)).foregroundStyle(Luma.mist)
            }
        }
    }
}

/// Minutes and share per stage, each against the typical range for healthy adults.
struct StageBreakdown: View {
    let night: SleepNight

    private var rows: [(kind: LStageKind, minutes: Double)] {
        let all: [(LStageKind, Double?)] = [(.deep, night.deepMin), (.rem, night.remMin), (.light, night.lightMin), (.awake, night.awakeMin)]
        var out: [(kind: LStageKind, minutes: Double)] = []
        for (kind, minutes) in all { if let m = minutes { out.append((kind, m)) } }
        return out
    }

    var body: some View {
        let rows = self.rows
        let asleep = max(1, night.asleepMin)
        if !rows.isEmpty {
            LumaCard {
                VStack(alignment: .leading, spacing: 14) {
                    LumaShareBar(shares: rows.map { LumaShareBar.Share(id: $0.kind.rawValue, value: $0.minutes, color: $0.kind.color) })
                    ForEach(rows, id: \.kind) { row in
                        let pct = row.minutes / asleep * 100
                        let typical = SleepModel.typicalShare(row.kind)
                        HStack(spacing: 12) {
                            RoundedRectangle(cornerRadius: 3).fill(row.kind.color).frame(width: 6, height: 34)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(row.kind.title).font(LumaFont.body(15, .semibold)).foregroundStyle(Luma.frost)
                                Text("Typical \(LNum.int(typical.lowerBound))–\(LNum.int(typical.upperBound))%").font(LumaFont.body(12)).foregroundStyle(Luma.smoke)
                            }
                            Spacer()
                            VStack(alignment: .trailing, spacing: 2) {
                                Text(LFormat.hm(minutes: row.minutes)).font(LumaFont.numeral(20, .semibold)).foregroundStyle(Luma.frost)
                                Text("\(LNum.int(pct.rounded()))%").font(LumaFont.body(12, .medium))
                                    .foregroundStyle(typical.contains(pct) || (row.kind != .awake && pct > typical.upperBound) ? Luma.mint : Luma.amber)
                            }
                        }
                    }
                }
            }
        }
    }
}

/// Tonight's need and when to be in bed to meet it.
struct TonightCard: View {
    let summary: SleepSummary

    var body: some View {
        LumaCard(tint: Luma.sky.opacity(0.4)) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 4) {
                        LumaLabel("Sleep needed tonight")
                        Text(LFormat.hm(minutes: summary.tonightNeedMin)).font(LumaFont.numeral(42)).foregroundStyle(Luma.frost)
                    }
                    Spacer()
                    if let bed = summary.recommendedBedtime {
                        VStack(alignment: .trailing, spacing: 4) {
                            LumaLabel("Lights out by")
                            Text(LFormat.timeOfDay(minutes: bed)).font(LumaFont.numeral(42)).foregroundStyle(Luma.dusk)
                        }
                    }
                }
                HStack {
                    Text("Sleep debt").font(LumaFont.body(14, .medium)).foregroundStyle(Luma.mist)
                    Spacer()
                    Text(summary.debtMin < 10 ? "None" : LFormat.hm(minutes: summary.debtMin))
                        .font(LumaFont.numeral(18, .semibold)).foregroundStyle(summary.debtMin >= 90 ? Luma.amber : Luma.frost)
                }
                LumaBar(value: summary.debtMin, total: 240, color: summary.debtMin >= 90 ? Luma.amber : Luma.dusk, height: 6)
                LumaNote(summary.debtMin >= 90
                         ? "You have slept less than you needed this week. Tonight's need includes part of that shortfall and extra for today's strain."
                         : "Need is your base requirement plus extra for today's strain. Bedtime assumes your usual wake time and sleep efficiency.")
            }
        }
    }
}

/// Bed and wake times for the last two weeks as floating bars, with the consistency score.
struct ScheduleCard: View {
    let summary: SleepSummary
    var regularity: SleepRegularity? = nil

    /// The clock range covering every bar, snapped out to whole hours.
    private func scheduleRange(_ nights: [SleepNight]) -> ClosedRange<Double> {
        let lo = nights.compactMap { $0.bedtime }.min() ?? -120
        let hi = nights.compactMap { $0.wake }.max() ?? 480
        return ((lo - 20) / 60).rounded(.down) * 60...((hi + 20) / 60).rounded(.up) * 60
    }

    private func scheduleTicks(_ nights: [SleepNight]) -> [Double] {
        let r = scheduleRange(nights)
        let step: Double = r.upperBound - r.lowerBound > 600 ? 180 : 120
        var out: [Double] = []
        var t = (r.lowerBound / step).rounded(.up) * step
        while t <= r.upperBound { out.append(t); t += step }
        return out
    }

    var body: some View {
        let nights = Array(summary.nights.suffix(14)).filter { $0.bedtime != nil && $0.wake != nil }
        LumaCard {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top) {
                    // One readout of how regular sleep is: the Sleep Regularity Index once there are
                    // enough nights for it, Luma's own figure only until then.
                    if let regular = regularity {
                        VStack(alignment: .leading, spacing: 3) {
                            LumaLabel("Regularity index")
                            HStack(alignment: .firstTextBaseline, spacing: 3) {
                                Text("\(LNum.int(regular.index.rounded()))").font(LumaFont.numeral(40)).foregroundStyle(Luma.frost)
                                Text("of 100").font(LumaFont.body(13, .semibold)).foregroundStyle(Luma.mist)
                            }
                        }
                    } else {
                        VStack(alignment: .leading, spacing: 3) {
                            LumaLabel("Consistency")
                            HStack(alignment: .firstTextBaseline, spacing: 3) {
                                Text(summary.consistency.map { String(format: "%.0f", $0) } ?? "–").font(LumaFont.numeral(40)).foregroundStyle(Luma.frost)
                                Text("%").font(LumaFont.body(13, .semibold)).foregroundStyle(Luma.mist)
                            }
                        }
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 3) {
                        LumaLabel("Usual night")
                        Text("\(summary.typicalBedtime.map { LFormat.timeOfDay(minutes: $0) } ?? "–") – \(summary.typicalWake.map { LFormat.timeOfDay(minutes: $0) } ?? "–")")
                            .font(LumaFont.numeral(22, .semibold)).foregroundStyle(Luma.frost)
                    }
                }
                if nights.count >= 3 {
                    LumaBarChart(bars: nights.enumerated().map { i, n in
                        LumaBarChart.Bar(id: i, value: n.wake, color: Luma.dusk, label: LumaText.weekdayLetter(n.day), low: n.bedtime)
                    }, yRange: scheduleRange(nights), height: 170, format: { LFormat.timeOfDay(minutes: $0) },
                    ticks: scheduleTicks(nights), axisWidth: 40)
                }
                if let regular = regularity {
                    LumaNote("\(regular.headline). The index is how often you are asleep or awake at the same clock time as the day before, over \(regular.pairs) pairs of days: 100 is the same pattern every day. It is the measure the large studies of sleep regularity use.")
                }
                if let j = summary.socialJetlagMin, abs(j) >= 30 {
                    LumaNote("Your sleep midpoint runs \(LFormat.hm(minutes: abs(j))) \(j > 0 ? "later" : "earlier") at weekends than on weekdays.")
                } else {
                    LumaNote("Each bar runs from lights-out to waking. Level bars mean a steady body clock.")
                }
            }
        }
    }
}
