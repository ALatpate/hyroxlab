import XCTest
@testable import LumaCore

/// Each reading is given days in which the answer is known, at more than one value, and has to find it.
final class LabTests: XCTestCase {
    private let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Dublin")!
        return c
    }()
    private let today = "2026-06-30"
    private func keys(_ n: Int) -> [String] { LDate.range(ending: today, count: n, calendar: calendar) }

    // MARK: Last night among all nights

    /// Nights in which HRV and resting heart rate move against each other, as they do.
    private func nights(_ n: Int, last: (hrv: Double, rhr: Double, resp: Double)) -> [LDay] {
        var rng = SeededRNG(seed: 11)
        var out = keys(n + 1).map { key -> LDay in
            let shared = rng.gauss()
            return LDay(day: key, restingHR: 52 - 2 * shared + 0.6 * rng.gauss(), hrv: 60 * exp(0.12 * shared + 0.04 * rng.gauss()), respRate: 14.4 + 0.3 * rng.gauss())
        }
        out[n].hrv = last.hrv; out[n].restingHR = last.rhr; out[n].respRate = last.resp
        return out
    }

    func testAnOrdinaryNightSitsInTheMiddleAndAStrainedOneFarOut() throws {
        let plain = try XCTUnwrap(NightCloudModel.read(days: nights(80, last: (60, 52, 14.4)), today: today, calendar: calendar))
        XCTAssertLessThan(plain.fartherThan, 0.3)
        XCTAssertFalse(plain.unusual)
        XCTAssertEqual(plain.headline, "An ordinary night")
        let rough = try XCTUnwrap(NightCloudModel.read(days: nights(80, last: (38, 60, 16)), today: today, calendar: calendar))
        XCTAssertTrue(rough.unusual)
        XCTAssertTrue(rough.headline.contains("strained"))
        XCTAssertFalse(rough.nights.contains { $0.day == today })
    }

    /// High HRV with high resting heart rate: each is inside its own range, together they are not usual.
    func testACombinationCanBeUnusualWhenNoFigureIs() throws {
        let odd = try XCTUnwrap(NightCloudModel.read(days: nights(80, last: (70, 55.2, 14.4)), today: today, calendar: calendar))
        for z in odd.last.z { XCTAssertLessThan(abs(z), 2.2) }
        XCTAssertGreaterThan(odd.fartherThan, 0.95)
        // The same two distances the usual way round are nothing special.
        let usual = try XCTUnwrap(NightCloudModel.read(days: nights(80, last: (70, 48.8, 14.4)), today: today, calendar: calendar))
        XCTAssertLessThan(usual.last.distance, odd.last.distance * 0.6)
    }

    func testTheShellHoldsAboutNineNightsInTenAndShortHistoriesGiveNothing() throws {
        let days = nights(85, last: (60, 52, 14.4))
        let c = try XCTUnwrap(NightCloudModel.read(days: days, today: today, calendar: calendar))
        let inside = Double(c.nights.filter { $0.distance <= NightCloudModel.shellSquared.squareRoot() }.count) / Double(c.nights.count)
        XCTAssertEqual(inside, 0.9, accuracy: 0.09)
        XCTAssertEqual(c.shell.count, 9)
        XCTAssertNil(NightCloudModel.read(days: Array(days.suffix(20)), today: today, calendar: calendar))
        XCTAssertNil(NightCloudModel.read(days: days, today: today, skipping: [today], calendar: calendar))
    }

    // MARK: The recovery landscape

    private func lived(_ n: Int, noise: Double, _ rule: (Double, Double) -> Double) -> [LDay] {
        var rng = SeededRNG(seed: 5)
        var before = 50.0
        return keys(n).map { key in
            let sleep = 7.2 + 0.9 * rng.gauss()
            let r = LStat.clamp(rule(sleep, LScale.strain21(before)) + noise * rng.gauss(), 1, 99)
            before = LStat.clamp(50 + 18 * rng.gauss(), 5, 98)
            return LDay(day: key, sleepMin: sleep * 60, recovery: r, strain: before)
        }
    }

    func testTheLandscapeRecoversTheRuleItWasMadeWith() throws {
        // Sleep matters more after a hard day.
        let rule: (Double, Double) -> Double = { h, s in 60 + (h - 7) * (4 + 0.8 * (s - 10)) - 1.5 * (s - 10) }
        let l = try XCTUnwrap(RecoveryLandscapeModel.read(days: lived(200, noise: 3, rule), today: today, calendar: calendar))
        for (h, s) in [(7.0, 10.0), (7.8, 12.0), (6.6, 9.0)] {
            XCTAssertEqual(try XCTUnwrap(l.value(sleepH: h, strain21: s)), rule(h, s), accuracy: 5, "\(h) h after \(s)")
        }
        XCTAssertTrue(l.useful)
        XCTAssertGreaterThan(l.leftOutR2, 0.4)
        XCTAssertGreaterThan(try XCTUnwrap(l.hourAfterHard), try XCTUnwrap(l.hourAfterEasy))
        let little = try XCTUnwrap(l.sleepNeeded(for: 60, strain21: 9)), much = try XCTUnwrap(l.sleepNeeded(for: 60, strain21: 13))
        XCTAssertGreaterThan(much, little)
    }

    func testGroundNobodyWalkedIsLeftOutAndChanceIsNotCalledUseful() throws {
        let l = try XCTUnwrap(RecoveryLandscapeModel.read(days: lived(120, noise: 14) { _, _ in 55 }, today: today, calendar: calendar))
        XCTAssertNil(l.value(sleepH: 12, strain21: 20))
        XCTAssertFalse(l.useful)
        XCTAssertNil(RecoveryLandscapeModel.read(days: lived(30, noise: 3) { h, _ in h * 8 }, today: today, calendar: calendar))
    }

    // MARK: The weeks ahead

    func testRestFreshensSoonestAndCostsMost() throws {
        var loads: [String: Double] = [:]
        for k in keys(90) { loads[k] = LDate.weekday(k, calendar: calendar) == 7 ? 0 : 90 }
        // A hard last week, so that form starts below zero.
        for k in keys(6) { loads[k] = 150 }
        let state = LoadModel.compute(loads: loads, today: today, calendar: calendar)
        let usual = try XCTUnwrap(FormOutlookModel.project(state, plan: .usual, calendar: calendar))
        let taper = try XCTUnwrap(FormOutlookModel.project(state, plan: .lighter, calendar: calendar))
        let rest = try XCTUnwrap(FormOutlookModel.project(state, plan: .rest, calendar: calendar))
        XCTAssertEqual(usual.days.count, 14)
        XCTAssertGreaterThan(rest.peak.form, taper.peak.form)
        XCTAssertGreaterThan(taper.peak.form, usual.peak.form)
        XCTAssertGreaterThan(rest.fitnessCost, taper.fitnessCost)
        XCTAssertLessThanOrEqual(try XCTUnwrap(rest.freshOn), try XCTUnwrap(taper.freshOn))
        // The first day follows on from the load model's own figures.
        let now = try XCTUnwrap(state.today)
        XCTAssertEqual(usual.days[0].form, now.fitness - now.fatigue, accuracy: 0.001)
        XCTAssertEqual(rest.days[13].fitness, now.fitness * pow(1 - 1.0 / 42, 14), accuracy: 0.001)
    }

    // MARK: Turning points

    private func series(_ n: Int, step: (at: Int, by: Double)?, seed: UInt64) -> [LDay] {
        var rng = SeededRNG(seed: seed)
        return keys(n).enumerated().map { i, k in
            LDay(day: k, restingHR: 52 + 1.4 * rng.gauss() + (step.map { i >= $0.at ? $0.by : 0 } ?? 0))
        }
    }

    func testAStepIsFoundWhereItWasPut() throws {
        for (at, by) in [(40, -4.0), (70, 5.0), (90, -3.5)] {
            let days = series(110, step: (at, by), seed: UInt64(at))
            let t = try XCTUnwrap(TurningPointModel.read(days: days, today: today, calendar: calendar).first { $0.metric == .restingHR }, "at \(at)")
            XCTAssertLessThanOrEqual(abs(LDate.daysBetween(days[at].day, t.day, calendar: calendar)), 3)
            XCTAssertEqual(t.change, by, accuracy: 1.3)
            XCTAssertEqual(t.improved, by < 0)
        }
    }

    func testSteadyFiguresSeldomShowAStep() {
        let found = (1...30).filter { !TurningPointModel.read(days: series(110, step: nil, seed: UInt64($0 * 77)), today: today, calendar: calendar).isEmpty }
        XCTAssertLessThanOrEqual(found.count, 3)
    }

    // MARK: The body clock

    private func waves(low: Double, swing: Double, days: Int = 14) -> [LHRPoint] {
        var rng = SeededRNG(seed: 9)
        return keys(days).flatMap { key -> [LHRPoint] in
            let start = LDate.startOfDay(key, calendar: calendar)!.timeIntervalSince1970
            return (0..<48).map { s in
                let minute = Double(s) * 30
                return LHRPoint(t: start + minute * 60, bpm: 62 - swing * cos(2 * Double.pi * (minute - low) / 1440) + 2 * rng.gauss())
            }
        }
    }

    func testTheClockFindsTheLowPointItWasGiven() throws {
        for (low, swing) in [(180.0, 8.0), (270.0, 12.0), (1400.0, 6.0)] {
            let c = try XCTUnwrap(BodyClockModel.read(waves(low: low, swing: swing), calendar: calendar))
            XCTAssertEqual(c.lowAt, low, accuracy: 15)
            XCTAssertEqual(c.swing, swing, accuracy: 0.6)
        }
        let a = try XCTUnwrap(BodyClockModel.read(waves(low: 1420, swing: 9), calendar: calendar))
        let b = try XCTUnwrap(BodyClockModel.read(waves(low: 30, swing: 9), calendar: calendar))
        XCTAssertEqual(try XCTUnwrap(BodyClockModel.compare(b, with: a).shift), 50, accuracy: 20)
        XCTAssertNil(BodyClockModel.read(waves(low: 200, swing: 0.3), calendar: calendar))
        XCTAssertNil(BodyClockModel.read(waves(low: 200, swing: 9, days: 4), calendar: calendar))
    }

    // MARK: Race odds

    private func bests(_ share: Double = 1) -> Benchmarks {
        var b = Benchmarks()
        for s in Station.allCases {
            let load = s.loadKg(format: .openSingles, sex: .male)
            b.stationBests[Benchmarks.loadKey(s, loadKg: load)] = .init(seconds: s.typicalSeconds * share, date: Date(), sessionID: UUID(), loadKg: load)
        }
        b.bestRun1kS = .init(seconds: 285 * share, date: Date(), sessionID: UUID())
        return b
    }

    func testTheMiddleRaceIsTheOnePredicted() throws {
        for share in [0.8, 1.0, 1.2] {
            let b = bests(share)
            let odds = try XCTUnwrap(RaceOddsModel.run(benchmarks: b, sessions: [], sex: .male, format: .openSingles, fresh1kS: nil))
            let read = RaceReadiness.assess(format: .openSingles, benchmarks: b, sessions: [], sex: .male, fresh1kS: nil)
            let predicted = (try XCTUnwrap(read.predictedLowS) + (try XCTUnwrap(read.predictedHighS))) / 2
            XCTAssertEqual(odds.middle, predicted, accuracy: predicted * 0.01)
            XCTAssertEqual(odds.bars.reduce(0, +), odds.races)
            XCTAssertEqual(odds.chance(under: odds.middle), 0.5, accuracy: 0.03)
            XCTAssertEqual(odds.marks.map { $0.chance }, odds.marks.map { $0.chance }.sorted())
            XCTAssertEqual(odds.levers.first?.title, "The eight runs")
        }
    }

    func testNoOddsWithoutATimeForEveryStation() {
        var b = bests()
        b.stationBests.removeValue(forKey: Benchmarks.loadKey(.sledPush, loadKg: Station.sledPush.loadKg(format: .openSingles, sex: .male)))
        XCTAssertNil(RaceOddsModel.run(benchmarks: b, sessions: [], sex: .male, format: .openSingles, fresh1kS: nil))
    }

    // MARK: The month in relief

    func testReliefLeavesMissingTimeMissing() throws {
        let all = waves(low: 240, swing: 10, days: 28)
        let gap = LDate.startOfDay(keys(28)[10], calendar: calendar)!.timeIntervalSince1970
        let r = try XCTUnwrap(HeartRelief.build(all.filter { $0.t < gap || $0.t >= gap + 6 * 3600 }, ending: today, calendar: calendar))
        XCTAssertEqual(r.rows.count, 28)
        XCTAssertTrue(r.rows[10][0..<12].allSatisfy { $0 == nil })
        XCTAssertNotNil(r.rows[10][12])
        XCTAssertNotNil(r.rows[11][0])
        XCTAssertNil(HeartRelief.build([], ending: today, calendar: calendar))
    }

    // MARK: On the demo athlete

    func testTheDemoAthleteHasEveryReading() async {
        let source = LumaDemoSource()
        XCTAssertNotNil(NightCloudModel.read(days: source.days, today: source.today))
        XCTAssertNotNil(RecoveryLandscapeModel.read(days: source.days, today: source.today))
    }
}
