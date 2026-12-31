import Foundation
@testable import LumaCore

/// The odds for an athlete with a time at every station, and for a few with one missing.
func raceOdds(_ r: inout SeededRNG) -> RaceOdds? {
    var b = Benchmarks()
    let share = r.range(0.7, 1.6)
    for s in Station.allCases where r.unit() > 0.01 {
        let load = s.loadKg(format: .openSingles, sex: .male)
        b.stationBests[Benchmarks.loadKey(s, loadKg: load)] = .init(seconds: s.typicalSeconds * share * r.range(0.9, 1.1), date: Date(timeIntervalSince1970: 0), sessionID: UUID(), loadKg: load)
    }
    b.bestRun1kS = .init(seconds: 285 * share, date: Date(timeIntervalSince1970: 0), sessionID: UUID())
    return RaceOddsModel.run(benchmarks: b, sessions: [], sex: .male, format: .openSingles, fresh1kS: nil)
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
