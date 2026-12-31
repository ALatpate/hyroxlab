import CLuma
import Foundation
@testable import LumaCore

/// Runs one piece both ways over many made-up inputs. Two answers are the same only when every bit is.
struct Match { var compared = 0, answered = 0, different = 0, first = "" }
var table: [(name: String, match: Match)] = []

func same(_ a: [Double]?, _ b: [Double]?) -> Bool {
    guard let a, let b else { return a == nil && b == nil }
    return a.count == b.count && zip(a, b).allSatisfy { $0.bitPattern == $1.bitPattern || ($0.isNaN && $1.isNaN) }
}

func compare(_ name: String, times: Int, _ one: (Int, inout SeededRNG) -> ([Double]?, [Double]?)) {
    var rng = SeededRNG(seed: 0x4C55 &+ UInt64(table.count)), m = Match()
    for i in 0..<times {
        let (swift, blood) = one(i, &rng)
        m.compared += 1
        if let swift, swift.contains(where: { $0 != 0 }) { m.answered += 1 }
        if !same(swift, blood) {
            m.different += 1
            if m.first.isEmpty { m.first = "case \(i): Swift \(swift?.prefix(4).description ?? "none"), Blood \(blood?.prefix(4).description ?? "none")" }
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

func asked(_ n: Int, _ f: (inout [Double]) -> Int32) -> [Double]? {
    var out = [Double](repeating: 0, count: n)
    return f(&out) == 1 ? out : nil
}

func judgeParts() {
    compare("Percentile", times: 4000) { i, r in
        let x = series(i, &r), p = r.range(-0.1, 1.1)
        return (LStat.percentile(x, p).map { [$0] }, asked(1) { luma_percentile(x, x.count, p, &$0, 1) })
    }
    compare("Robust spread", times: 4000) { i, r in
        let x = series(i, &r); return (LStat.robustSD(x).map { [$0] }, asked(1) { luma_robust_sd(x, x.count, &$0, 1) })
    }
    compare("Standard deviation", times: 4000) { i, r in
        let x = series(i, &r); return (LStat.sd(x).map { [$0] }, asked(1) { luma_sd(x, x.count, &$0, 1) })
    }
    compare("Personal baseline", times: 4000) { i, r in
        let x = series(i, &r); return (LBaseline(x).map { [$0.center, $0.spread, Double($0.count)] }, asked(3) { luma_baseline(x, x.count, 60, 5, &$0, 3) })
    }
    compare("Fitness and fatigue average", times: 4000) { i, r in
        let x = series(i, &r), tau = i % 9 == 0 ? 0 : r.range(1, 60)
        var out = x; luma_ewma(x, x.count, tau, &out, out.count)
        return (LStat.ewma(x, tau: tau), out)
    }
    compare("Trend slope", times: 1500) { i, r in
        let x = series(i, &r, upTo: 70); return (LStat.theilSen(x).map { [$0.slope, $0.intercept] }, asked(2) { luma_theil_sen(x, x.count, &$0, 2) })
    }
    compare("Trend test", times: 3000) { i, r in
        let x = series(i, &r); return (LStat.mannKendall(x).map { [$0.tau, $0.z, $0.p] }, asked(3) { luma_mann_kendall(x, x.count, &$0, 3) })
    }
    compare("Straight-line fit", times: 4000) { i, r in
        let x = series(i, &r), y = series(i, &r)
        return (LStat.linearFit(x, y).map { [$0.slope, $0.intercept, $0.r2] }, asked(3) { luma_linear_fit(x, x.count, y, y.count, &$0, 3) })
    }
    compare("Student's t", times: 20000) { i, r in
        let t = r.gauss() * 4, df = r.range(-1, 200); return ([LStat.studentTCDF(t, df: df)], [luma_student_cdf(t, df)])
    }
    compare("Student's t, backwards", times: 2000) { i, r in
        let p = i == 0 ? 0.5 : r.range(-0.02, 1.02), df = r.range(0.5, 200)
        return ([LStat.studentTQuantile(p, df: df)], [luma_student_quantile(p, df)])
    }
    compare("Correlation", times: 4000) { i, r in
        let x = series(i, &r), y = i % 5 == 0 ? x.map { $0 * 2 + 1 } : series(i, &r)
        return (LStat.pearson(x, y).map { [$0.r, $0.p] }, asked(2) { luma_pearson(x, x.count, y, y.count, &$0, 2) })
    }
    compare("Rank correlation", times: 4000) { i, r in
        let x = series(i, &r), y = series(i, &r)
        return (LStat.spearman(x, y).map { [$0.r, $0.p] }, asked(2) { luma_spearman(x, x.count, y, y.count, &$0, 2) })
    }
    compare("Two groups", times: 4000) { i, r in
        let x = series(i, &r), y = series(i, &r)
        return (LStat.welch(x, y).map { [$0.meanA, $0.meanB, $0.delta, $0.g, $0.p] }, asked(5) { luma_welch(x, x.count, y, y.count, &$0, 5) })
    }
    compare("Many tests at once", times: 3000) { i, r in
        let p = (0..<(i % 40)).map { _ in let u = r.unit(); return i % 2 == 0 ? u * u * u : (u * 20).rounded() / 20 }
        var keep = p; luma_benjamini_hochberg(p, p.count, 0.1, &keep, keep.count)
        return (LStat.benjaminiHochberg(p).map { $0 ? 1 : 0 }, keep)
    }
    compare("Day-to-day memory", times: 4000) { i, r in
        let x = series(i, &r); return (LStat.serialCorrelation(x).map { [$0] }, asked(1) { luma_serial(x, x.count, &$0, 1) })
    }
    compare("Matrix inverse", times: 4000) { i, r in
        let n = 1 + i % 5; var m = (0..<n).map { _ in (0..<n).map { _ in i % 7 == 0 ? (r.gauss() * 2).rounded() : r.gauss() * 5 } }
        if i % 11 == 0, n > 1 { m[1] = m[0] }
        let flat = m.flatMap { $0 }
        return (LStat.invert(m)?.flatMap { $0 }, asked(n * n) { luma_invert(flat, n * n, UInt64(n), &$0, n * n) })
    }
    compare("Regression", times: 2500) { i, r in
        let w = 1 + i % 4, y = series(i, &r, upTo: 80), rows = y.map { _ in (0..<w).map { _ in i % 13 == 0 ? 1 : r.gauss() * 3 } }, k = w + 1
        let flat = rows.flatMap { $0 }
        return (LStat.regress(y: y, rows: rows).map { $0.coefficients + $0.standardErrors + $0.p + [$0.r2, $0.leftOutR2, $0.residualSD] },
                asked(3 * k + 3) { luma_regress(y, y.count, flat, flat.count, UInt64(w), &$0, 3 * k + 3) })
    }
    compare("Cloud of nights", times: 4000) { i, r in
        let n = 1 + i % 4, a = (0..<n).map { _ in (0..<n).map { _ in r.gauss() } }
        let m = (0..<n).map { x in (0..<n).map { y in (0..<n).reduce(i % 5 == 0 ? -0.5 : 0) { $0 + a[x][$1] * a[y][$1] } } }, flat = m.flatMap { $0 }
        return (NightCloudModel.cholesky(m)?.flatMap { $0 }, asked(n * n) { luma_cholesky(flat, n * n, UInt64(n), &$0, n * n) })
    }
    compare("Recovery landscape", times: 6000) { i, r in
        let n = i % 200, nights = (0..<n).map { _ in RecoveryLandscape.Night(sleepH: r.range(4, 10), strain21: r.range(0, 21), recovery: r.range(1, 99)) }
        let h = r.range(4, 10), s = r.range(0, 21), w = (r.range(0.15, 1), r.range(0.4, 4)), out = i % 3 == 0 && n > 0 ? i % n : nil
        let a = nights.map { $0.sleepH }, b = nights.map { $0.strain21 }, c = nights.map { $0.recovery }
        return (RecoveryLandscapeModel.levelNear(nights, sleepH: h, strain21: s, widths: w, leaving: out).map { [$0] },
                asked(1) { luma_level_near(a, n, b, n, c, n, h, s, w.0, w.1, UInt64(out ?? 1_000_000), 2.5, &$0, 1) })
    }
    compare("Turning points", times: 500) { i, r in
        let n = i < 30 ? i : 30 + Int(r.unit() * 100), at = Int(r.unit() * Double(n)), by = i % 3 == 0 ? 0 : r.range(0.5, 4)
        let x = (0..<n).map { ($0 >= at ? by : 0) + r.gauss() }
        return (TurningPointModel.step(x).map { [Double($0.at), $0.p] }, asked(2) { luma_step(x, n, &$0, 2) })
    }
    compare("Beat-to-beat variation", times: 4000) { i, r in
        let mid = r.range(400, 1200), x = (0..<(i % 90)).map { _ in mid * (1 + r.gauss() * 0.08) * (r.unit() < 0.05 ? 2 : 1) }
        return (LiveHRV.rmssd(x).map { [$0] }, asked(1) { luma_rmssd(x, x.count, 20, &$0, 1) })
    }
    compare("Session load", times: 20000) { i, r in
        let m = r.range(-5, 180), a = r.range(40, 210), rest = r.range(35, 90), top = r.range(80, 210), f = i % 2 == 0, s = r.range(-1, 22)
        return (SessionLoad.trimp(minutes: m, avgHR: a, restHR: rest, maxHR: top, sex: f ? .female : .male).map { [$0, SessionLoad.fromStrain21(s)] },
                asked(1) { luma_trimp(m, a, rest, top, f ? 1 : 0, &$0, 1) }.map { $0 + [luma_load_from_strain(s)] })
    }
    compare("Race time from another race", times: 20000) { i, r in
        let a = r.range(400, 22000), t = r.range(60, 9000), b = r.range(400, 43000), k = r.range(1.02, 1.15)
        return ([RunPredictor.predict(fromDistanceM: a, timeS: t, toDistanceM: b, exponent: k)], [luma_riegel(a, t, b, k)])
    }
    compare("Distance on the map", times: 20000) { i, r in
        let a = LCoord(lat: r.range(-89, 89), lon: r.range(-179, 179)), b = LCoord(lat: a.lat + r.gauss() * 0.01, lon: a.lon + r.gauss() * 0.01)
        return ([GPX.metres(a, b)], [luma_metres(a.lat, a.lon, b.lat, b.lon)])
    }
    compare("Fastest stretch and climb", times: 1500) { i, r in
        var t = 0.0, d = 0.0, h = 50.0
        let run = (0..<(i < 5 ? i : Int(r.unit() * 1500))).map { _ in
            t += r.range(0.5, 3); d += max(0, 3 + r.gauss() * 2); h += r.gauss()
            return RunSample(tS: t, distanceM: d, hr: nil, altitudeM: h)
        }
        let ts = run.map { $0.tS }, ds = run.map { $0.distanceM }, hs = run.map { $0.altitudeM ?? 0 }, want = r.range(100, 3000)
        return ([RunAnalytics.fastest(run, distanceM: want) ?? -1, RunAnalytics.elevationGainM(run)],
                [asked(1) { luma_fastest(ts, ts.count, ds, ds.count, want, &$0, 1) }?[0] ?? -1, luma_climb(hs, hs.count)])
    }
    compare("Beats in the heart trace", times: 400) { i, r in
        let x = heartTrace(seconds: Double(i % 25), &r), fs = 125.0
        let a = ECGReader.beats(in: x, perSecond: fs)
        var at = [Double](repeating: 0, count: max(1, x.count)), stand = [0.0]
        let n = Int(luma_beats(x, x.count, fs, &at, at.count, &stand, 1))
        return (a.at + [a.stand], Array(at.prefix(n)) + stand)
    }
    let kinds: [MotionKind] = [.run, .walk, .lunges, .skiErg, .row, .wallBalls, .burpees, .sledPull, .work]
    compare("Reps, strokes and strides", times: 450) { i, r in
        let kind = kinds[i % kinds.count], s = wrist(seconds: 4 + Double(i % 80), &r), band = kind.band!
        var track = MotionTrack(); track.stretches = [s]
        let from = 100.0, to = from + Double(s.x.count) / 100
        guard let p = MotionCounter.Piece(s, from: from, to: to, longest: 60 / band.lowerBound) else { return (nil, nil) }
        let a = MotionCounter.tally(p, band: band, byFootfall: kind.byFootfall)
        var out = [0.0, 0, 0, 0], rates = [Double](repeating: 0, count: s.x.count)
        let n = Int(luma_tally(s.x, s.x.count, s.y, s.y.count, s.z, s.z.count, 0, UInt64(s.x.count), band.lowerBound, band.upperBound, kind.byFootfall ? 1 : 0, &out, 4, &rates, rates.count))
        return ([a.count, a.covered, a.moving, a.beating] + a.rates, out + rates.prefix(n))
    }
}

/// A made-up heart trace with drift, noise and a beat that wavers.
func heartTrace(seconds: Double, _ r: inout SeededRNG) -> [Double] {
    let n = Int(seconds * 125), tall = r.range(50, 900) * (r.unit() < 0.3 ? -1 : 1), noise = r.range(0, 40), gap = r.range(0.45, 1.2)
    var x = (0..<n).map { Double($0) }.map { 200 * sin($0 / 300) + noise * r.gauss() }, t = 0.3
    while t < seconds {
        let c = t * 125
        for k in max(0, Int(c) - 8)..<min(n, max(0, Int(c) + 8)) where k >= 0 { let u = (Double(k) - c) / 1.8; x[k] += tall * exp(-u * u) }
        t += gap * (1 + 0.05 * r.gauss())
    }
    return x
}

/// A made-up wrist: a repeat, its overtone, pauses and shake.
func wrist(seconds: Double, _ r: inout SeededRNG) -> MotionStretch {
    let n = Int(seconds * 100), rate = r.range(20, 200) / 60, big = r.range(0.02, 1.2), noise = r.range(0, 0.15), pause = r.range(3, 40)
    var x: [Float] = [], y: [Float] = [], z: [Float] = []
    for i in 0..<n {
        let t = Double(i) / 100, on = Int(t / pause) % 3 == 2 ? 0.0 : 1.0, a = 2 * Double.pi * rate * t
        x.append(Float(on * big * sin(a) + noise * r.gauss()))
        y.append(Float(on * big * 0.4 * sin(2 * a + 1) + noise * r.gauss()))
        z.append(Float(1 + on * big * 0.3 * cos(a) + noise * r.gauss()))
    }
    return MotionStretch(start: 100, x: x, y: y, z: z)
}
