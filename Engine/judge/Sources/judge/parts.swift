import Foundation
@testable import LumaCore

/// One calculation asked both ways over many made-up inputs. Two answers are the same only when every bit is.
struct Match { var compared = 0, answered = 0, different = 0, first = "" }
var table: [(name: String, match: Match)] = []

func same(_ a: [Double]?, _ b: [Double]?) -> Bool {
    guard let a, let b else { return a == nil && b == nil }
    return a.count == b.count && zip(a, b).allSatisfy { $0.bitPattern == $1.bitPattern || ($0.isNaN && $1.isNaN) }
}

/// `one` is run twice with the same dice: first in Swift, then with the engine on.
func compare(_ name: String, times: Int, _ one: (Int, inout SeededRNG) -> [Double]?) {
    var rng = SeededRNG(seed: 0x4C55 &+ UInt64(table.count)), m = Match()
    for i in 0..<times {
        var again = rng
        LumaEngine.on = false
        let swift = one(i, &rng)
        LumaEngine.on = true
        let blood = one(i, &again)
        m.compared += 1
        if let swift, swift.contains(where: { $0 != 0 }) { m.answered += 1 }
        if !same(swift, blood) || !LumaEngine.on {
            m.different += 1
            if m.first.isEmpty { m.first = "case \(i): Swift \(swift?.prefix(5).description ?? "none"), Blood \(LumaEngine.on ? blood?.prefix(5).description ?? "none" : "stopped")" }
        }
    }
    table.append((name, m))
}

/// A series of the kind the app holds: of any length from none, often with equal values, now and then flat.
func series(_ i: Int, _ rng: inout SeededRNG, upTo: Int = 120) -> [Double] {
    let n = i < 12 ? i : Int(rng.unit() * Double(upTo))
    let mid = rng.range(-50, 200), wide = i % 17 == 0 ? 0 : rng.range(0.01, 60), whole = i % 3 == 0
    return (0..<n).map { _ in let v = mid + wide * rng.gauss(); return whole ? v.rounded() : v }
}
func holed(_ x: [Double], _ rng: inout SeededRNG) -> [Double?] { x.map { rng.unit() < 0.15 ? nil : $0 } }
func flat(_ x: [Double?]) -> [Double] { x.map { $0 ?? .nan } }

func aRun(_ i: Int, _ r: inout SeededRNG) -> [RunSample] {
    var t = 0.0, d = 0.0, h = 50.0
    return (0..<(i < 5 ? i : Int(r.unit() * 1500))).map { _ in
        t += r.range(0.5, 3); d += max(0, 3 + r.gauss() * 2); h += r.gauss()
        return RunSample(tS: t, distanceM: d, hr: r.unit() < 0.1 ? nil : 140 + 12 * r.gauss(), altitudeM: r.unit() < 0.05 ? nil : h)
    }
}
let origin = 1_798_600_000.0

func judgeParts() {
    compare("Wind", times: 100_000) { i, r in [PaintedWind.at(Double(i) * 0.0371 + r.unit(), x: r.range(-60, 460))] }
    compare("Percentile", times: 4000) { i, r in let x = series(i, &r); return LStat.percentile(x, r.range(-0.1, 1.1)).map { [$0] } }
    compare("Robust spread", times: 4000) { i, r in LStat.robustSD(series(i, &r)).map { [$0] } }
    compare("Standard deviation", times: 4000) { i, r in LStat.sd(series(i, &r)).map { [$0] } }
    compare("Personal baseline", times: 4000) { i, r in LBaseline(series(i, &r)).map { [$0.center, $0.spread, Double($0.count)] } }
    compare("Smoothed series", times: 4000) { i, r in let x = series(i, &r); return LStat.ewma(x, tau: i % 9 == 0 ? 0 : r.range(1, 60)) }
    compare("Trailing mean", times: 3000) { i, r in
        let x = series(i, &r); return flat(LStat.rollingMean(holed(x, &r), window: 1 + i % 30, minCount: i % 6))
    }
    compare("Trend slope", times: 1500) { i, r in LStat.theilSen(series(i, &r, upTo: 70)).map { [$0.slope, $0.intercept] } }
    compare("Trend test", times: 3000) { i, r in LStat.mannKendall(series(i, &r)).map { [$0.tau, $0.z, $0.p] } }
    compare("Straight-line fit", times: 4000) { i, r in
        let x = series(i, &r), y = series(i, &r); return LStat.linearFit(x, y).map { [$0.slope, $0.intercept, $0.r2] }
    }
    compare("Student's t", times: 20000) { i, r in let t = r.gauss() * 4; return [LStat.studentTCDF(t, df: r.range(-1, 200))] }
    compare("Student's t, backwards", times: 2000) { i, r in let p = i == 0 ? 0.5 : r.range(-0.02, 1.02); return [LStat.studentTQuantile(p, df: r.range(0.5, 200))] }
    compare("Correlation", times: 4000) { i, r in
        let x = series(i, &r), y = i % 5 == 0 ? x.map { $0 * 2 + 1 } : series(i, &r); return LStat.pearson(x, y).map { [$0.r, Double($0.n), $0.p] }
    }
    compare("Rank correlation", times: 4000) { i, r in let x = series(i, &r), y = series(i, &r); return LStat.spearman(x, y).map { [$0.r, Double($0.n), $0.p] } }
    compare("Two groups", times: 4000) { i, r in
        let x = series(i, &r), y = series(i, &r); return LStat.welch(x, y).map { [$0.meanA, $0.meanB, $0.delta, $0.g, $0.p, Double($0.nA), Double($0.nB)] }
    }
    compare("Many tests at once", times: 3000) { i, r in
        let p = (0..<(i % 40)).map { _ in let u = r.unit(); return i % 2 == 0 ? u * u * u : (u * 20).rounded() / 20 }
        return LStat.benjaminiHochberg(p).map { $0 ? 1 : 0 }
    }
    compare("Day-to-day memory", times: 4000) { i, r in LStat.serialCorrelation(series(i, &r)).map { [$0] } }
    compare("Matrix inverse", times: 4000) { i, r in
        let n = 1 + i % 5; var m = (0..<n).map { _ in (0..<n).map { _ in i % 7 == 0 ? (r.gauss() * 2).rounded() : r.gauss() * 5 } }
        if i % 11 == 0, n > 1 { m[1] = m[0] }
        return LStat.invert(m)?.flatMap { $0 }
    }
    compare("Regression", times: 2500) { i, r in
        let w = 1 + i % 4, y = series(i, &r, upTo: 80), rows = y.map { _ in (0..<w).map { _ in i % 13 == 0 ? 1 : r.gauss() * 3 } }
        return LStat.regress(y: y, rows: rows).map { $0.coefficients + $0.standardErrors + $0.p + [$0.r2, $0.leftOutR2, $0.residualSD, Double($0.n)] }
    }
    compare("Race statistics", times: 4000) { i, r in
        let x = series(i, &r), y = i % 2 == 0 ? x.map { $0 + r.gauss() } : series(i, &r)
        let a = [HXStats.median(x), HXStats.mad(x), HXStats.stdDev(x), HXStats.cv(x)], l = HXStats.linearFit(x, y)
        return flat(a + [l?.slope, l?.intercept])
    }
    compare("Square root of a matrix", times: 4000) { i, r in
        let n = 1 + i % 4, a = (0..<n).map { _ in (0..<n).map { _ in r.gauss() } }
        return NightCloudModel.cholesky((0..<n).map { x in (0..<n).map { y in (0..<n).reduce(i % 5 == 0 ? -0.5 : 0) { $0 + a[x][$1] * a[y][$1] } } })?.flatMap { $0 }
    }
    compare("One spot of the landscape", times: 6000) { i, r in
        let n = i % 200, nights = (0..<n).map { _ in RecoveryLandscape.Night(sleepH: r.range(4, 10), strain21: r.range(0, 21), recovery: r.range(1, 99)) }
        return RecoveryLandscapeModel.levelNear(nights, sleepH: r.range(4, 10), strain21: r.range(0, 21), widths: (r.range(0.15, 1), r.range(0.4, 4)),
                                                leaving: i % 3 == 0 && n > 0 ? i % n : nil).map { [$0] }
    }
    compare("Turning points", times: 500) { i, r in
        let n = i < 30 ? i : 30 + Int(r.unit() * 100), at = Int(r.unit() * Double(n)), by = i % 3 == 0 ? 0 : r.range(0.5, 4)
        return TurningPointModel.step((0..<n).map { ($0 >= at ? by : 0) + r.gauss() }).map { [Double($0.at), $0.p] }
    }
    // Whole readings of the Lab, over made-up athletes.
    compare("The Lab, whole", times: 40) { i, r in
        let end = Date(timeIntervalSince1970: origin + Double(i) * 86400 * 3), cal = LDate.calendar, today = LDate.key(end, calendar: cal)
        let keys = LDate.range(ending: today, count: 60 + i * 5, calendar: cal)
        let days = keys.map { k in
            var d = LDay(day: k)
            d.hrv = r.unit() < 0.05 ? nil : 60 + 9 * r.gauss(); d.restingHR = 50 + 3 * r.gauss(); d.respRate = 15 + r.gauss() * 0.4
            d.recovery = r.range(5, 99); d.sleepMin = r.range(260, 560); d.strain = r.range(5, 95)
            return d
        }
        var out: [Double] = []
        if let c = NightCloudModel.read(days: days, today: today, calendar: cal) {
            out += c.nights.flatMap { $0.z + [$0.distance] } + c.last.z + [c.last.distance, c.fartherThan] + c.shell
        }
        if let l = RecoveryLandscapeModel.read(days: days, today: today, calendar: cal) {
            out += flat(l.grid.flatMap { $0 }) + [l.leftOutR2] + flat([l.hourAfterHard, l.hourAfterEasy, l.sleepNeeded(for: 60, strain21: 10)])
        }
        let beats = (0..<(48 * 14)).map { LHRPoint(t: end.timeIntervalSince1970 - Double($0) * 1800, bpm: 60 + 9 * sin(Double($0 + i) / 48 * 2 * .pi) + 3 * r.gauss()) }
        if let c = BodyClockModel.read(beats, calendar: cal) { out += [c.lowAt, c.highAt, c.swing, c.middle, c.fit] + flat(c.hours) }
        return out
    }
    compare("Race odds, whole", times: 60) { i, r in
        let odds = raceOdds(&r)
        guard let odds else { return nil }
        var out: [Double] = [odds.middle, odds.from] + odds.bars.map { Double($0) }
        for m in odds.marks { out += [m.seconds, m.chance] }
        return out
    }
    compare("Beat-to-beat variation", times: 4000) { i, r in
        let mid = r.range(400, 1200); return LiveHRV.rmssd((0..<(i % 90)).map { _ in mid * (1 + r.gauss() * 0.08) * (r.unit() < 0.05 ? 2 : 1) }).map { [$0] }
    }
    compare("Session load", times: 20000) { i, r in
        let t = SessionLoad.trimp(minutes: r.range(-5, 180), avgHR: r.range(40, 210), restHR: r.range(35, 90), maxHR: r.range(80, 210), sex: i % 2 == 0 ? .female : .male)
        return flat([t, SessionLoad.fromStrain21(r.range(-1, 22))])
    }
    compare("Fitness, fatigue and form", times: 1500) { i, r in
        let x = (0..<(i % 200)).map { _ in r.unit() < 0.3 ? 0 : r.range(0, 250) }, w = LoadModel.weeks(x)
        var out: [Double] = flat([w.week, w.before, w.monotony, w.usual])
        for d in LoadModel.series(x, fitness: r.range(0, 90), fatigue: r.range(0, 120)) { out += [d.fitness, d.fatigue, d.form] }
        return out
    }
    compare("Easy, moderate and hard", times: 3000) { i, r in
        LoadModel.polarization((0..<(i % 7)).map { _ in r.range(0, 3000) }).map { [$0.easy, $0.moderate, $0.hard] }
    }
    compare("Sleep need and score", times: 10000) { i, r in
        let need = SleepModel.need(baseMin: r.range(300, 540), priorStrain: i % 5 == 0 ? nil : r.range(0, 100), debtMin: r.range(-60, 400), napMin: r.range(0, 90))
        return flat([need, SleepModel.composite(asleep: r.range(-10, 600), need: need, efficiency: i % 4 == 0 ? nil : r.range(50, 100))])
    }
    compare("Fitness from a run", times: 20000) { i, r in
        let rest = r.range(28, 75), top = r.range(60, 210)
        return flat([FitnessModel.vo2max(distanceM: r.range(1500, 15000), seconds: r.range(600, 4500), avgHR: r.range(90, 200), restHR: rest, maxHR: top),
                     FitnessModel.vo2maxResting(restHR: rest, maxHR: top)])
    }
    compare("Critical speed", times: 5000) { i, r in
        let speed = r.range(1.2, 8), rest = r.range(-100, 700)
        let pbs = [400.0, 800, 1000, 1500, 3000, 5000].prefix(i % 7).map { PersonalBest(distanceM: $0, seconds: ($0 - rest * 0.3) / speed + r.gauss() * 5) }
        let a = FitnessModel.criticalSpeed(pbs), b = CriticalSpeedEfforts.fit(pbs)
        return flat([a?.cs, a?.dPrime, b?.cs, b?.dPrime])
    }
    compare("Small formulas", times: 20000) { i, r in
        [LiftMath.e1RM(kg: r.range(0, 250), reps: i % 15), FuelPlanner.restingEnergy(massKg: r.range(40, 130), heightCm: r.range(140, 210), age: i % 90, sex: i % 2 == 0 ? .male : .female),
         RunPredictor.predict(fromDistanceM: r.range(400, 22000), timeS: r.range(60, 9000), toDistanceM: r.range(400, 43000), exponent: r.range(1.02, 1.15))]
    }
    compare("Distance on the map", times: 20000) { i, r in
        let a = LCoord(lat: r.range(-89, 89), lon: r.range(-179, 179))
        return [GPX.metres(a, LCoord(lat: a.lat + r.gauss() * 0.01, lon: a.lon + r.gauss() * 0.01))]
    }
    compare("A run, whole", times: 1500) { i, r in
        let s = aRun(i, &r), z = HXZones.fromMaxHR(r.range(160, 205))
        var laps: [Double] = [], shares: [Double] = []
        for l in RunAnalytics.laps(s, lapM: i % 3 == 0 ? 1000 : r.range(80, 1200)) {
            laps += [Double(l.index), l.distanceM, l.seconds, l.paceSPerKm, l.avgHR ?? .nan, l.isPartial ? 1 : 0]
        }
        for z in RunAnalytics.zoneShares(s, zones: z) { shares += [z.seconds, z.fraction] }
        let secs = z.seconds(from: s.compactMap { p in p.hr.map { LHRPoint(t: p.tS, bpm: $0) } }, spacing: 5)
        return laps + shares + secs + flat([RunAnalytics.fastest(s, distanceM: r.range(100, 3000)), RunAnalytics.decouplingPercent(s), RunAnalytics.elevationGainM(s)])
    }
    compare("Durability", times: 5000) { i, r in
        Durability.read(costs: (0..<(i % 11)).map { 40 + Double($0) * r.range(-0.2, 1) + r.gauss() }).map { [$0.ratio, Double($0.onsetRun ?? 0)] + $0.perRun }
    }
    compare("The heart's ring", times: 800) { i, r in
        let n = i % 400, points = (0..<n).map { _ in LHRPoint(t: origin - r.range(-500, 90000), bpm: r.unit() < 0.02 ? 0 : 65 + 20 * r.gauss()) }
        return DayRing.build(points, sleeps: [], now: origin).map { flat($0.moments.map(\.bpm)) + flat($0.heights()) + [$0.low, $0.high, $0.end] }
    }
    compare("Eased values", times: 3000) { i, r in let x = series(i, &r, upTo: 60); return flat(LMeshes.eased(holed(x, &r), over: 1 + i % 5, wrap: i % 2 == 0)) }
    compare("What the strap recorded", times: 3000) { i, r in
        let t = (0..<(i % 150)).map { _ in origin - (r.range(0, 200) as Double).rounded() * 300 }
        let s = RecordCheck.stretches(readingsAt: t, spacing: 300), a = origin - r.range(20000, 60000)
        var out: [Double] = []
        for p in s { out += [p.start, p.end] }
        for h in RecordCheck.hourly(s, endingAt: origin, hours: 12) { out += [h.hourStart, h.seconds] }
        for g in RecordCheck.gaps(s, from: a, to: origin, minimum: 1200) { out += [g.start, g.end] }
        return out
    }
    compare("Weight, food and energy", times: 60) { i, r in
        let end = Date(timeIntervalSince1970: origin), cal = LDate.calendar, today = LDate.key(end, calendar: cal)
        var kg = r.range(60, 100)
        let entries = LDate.range(ending: today, count: 60, calendar: cal).compactMap { k -> WeightEntry? in
            kg += r.gauss() * 0.3; return r.unit() < 0.4 ? nil : WeightEntry(at: LDate.startOfDay(k, calendar: cal) ?? end, kg: kg)
        }
        let w = BodyWeight.read(entries, today: today, calendar: cal)
        return w.points.map { $0.trend } + flat([w.current, w.change28])
    }
    compare("Beats in the heart trace", times: 400) { i, r in
        let a = ECGReader.beats(in: heartTrace(seconds: Double(i % 25), &r), perSecond: 125); return a.at + [a.stand]
    }
    compare("The heart trace's pace and parts", times: 3000) { i, r in
        var runs: [[(count: Int, at: Double)]] = [], n = 0, t = 0.0
        for _ in 0..<(i % 5) { runs.append((0..<Int(r.unit() * 30)).map { _ in n += 25; t += 0.2 + r.gauss() * 0.05; return (n, t) }) }
        let run = (0..<(i % 90)).map { _ in r.unit() < 0.7 ? Int(r.gauss() * 30) : 0 }
        var out: [Double] = flat([ECGReader.perSecond(runs)])
        for s in ECGReader.stretches(of: run, zeroRun: 1 + i % 4) { out += [Double(s.lowerBound), Double(s.upperBound)] }
        return out
    }
    let kinds: [MotionKind] = [.run, .walk, .lunges, .skiErg, .row, .wallBalls, .burpees, .sledPull, .work]
    compare("Reps, strokes and strides", times: 450) { i, r in
        var track = MotionTrack(); track.stretches = [wrist(seconds: 4 + Double(i % 80), &r)]
        if i % 3 == 0 { var b = wrist(seconds: 30, &r); b.start = 220; track.stretches.append(b) }
        let from = 100 + r.range(-3, 6)
        return MotionCounter.count(track, from: from, to: from + r.range(10, 170), kind: kinds[i % kinds.count]).map { [Double($0.count), $0.perMinute ?? .nan, $0.steady, $0.coveredS] }
    }
    compare("A session split by its motion", times: 80) { i, r in
        var track = MotionTrack(); track.stretches = [wrist(seconds: 5 + Double(i) * 6, &r)]
        let place: [MotionKind: Double] = [.run: 1, .work: 2, .rest: 3]
        return MotionSplit.spans(track, from: 100, to: 1000).flatMap { [place[$0.kind] ?? 0, $0.start, $0.end] }
    }
}
