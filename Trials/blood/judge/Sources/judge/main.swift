import CLuma
import Foundation
@testable import LumaCore

/// The race loop of `RaceOddsModel.run`, on the same generator.
func original(_ means: [Double], _ spreads: [Double], _ daySpread: Double, _ seed: UInt64, _ races: Int) -> [Double] {
    var rng = SeededRNG(seed: seed)
    var totals: [Double] = []
    totals.reserveCapacity(races)
    for _ in 0..<races {
        let day = 1 + daySpread * rng.gauss()
        var sum = 0.0
        for p in means.indices { sum += means[p] * max(0.6, day + spreads[p] * rng.gauss()) }
        totals.append(sum)
    }
    return totals
}

func inBlood(_ means: [Double], _ spreads: [Double], _ daySpread: Double, _ seed: UInt64, _ races: Int) -> [Double] {
    var totals = [Double](repeating: 0, count: races)
    luma_race_totals(means, means.count, spreads, spreads.count, daySpread, seed, &totals, races)
    return totals
}

var wrong = 0
var dice = SeededRNG(seed: 2026)
var compared = 0
for trial in 0..<300 {
    let parts = 1 + Int(dice.unit() * 40)
    let means = (0..<parts).map { _ in dice.range(20, 600) }, spreads = (0..<parts).map { _ in dice.range(0, 0.6) }
    let seed = trial == 0 ? 0x4859_524F : trial == 1 ? 0 : trial == 2 ? UInt64.max : dice.next()
    let day = dice.range(0, 0.3), races = trial == 3 ? 0 : 1 + Int(dice.unit() * 500)
    let a = original(means, spreads, day, seed, races), b = inBlood(means, spreads, day, seed, races)
    compared += races
    wrong += zip(a, b).filter { $0.bitPattern != $1.bitPattern }.count
}
print("race: \(compared) races compared, \(wrong) different")

var gusts = 0
for i in 0..<400_000 {
    let t = Double(i) * 0.0371 + dice.unit(), x = dice.range(-60, 460)
    if PaintedWind.at(t, x: x).bitPattern != luma_wind(t, x).bitPattern { gusts += 1 }
}
print("wind: 400000 moments compared, \(gusts) different")

let means = (0..<31).map { 60 + Double($0 * 13 % 270) }, spreads = [Double](repeating: 0.05, count: 31)
func time(_ f: () -> [Double]) -> Double {
    var best = Double.infinity, keep = 0.0
    for _ in 0..<40 { let s = Date(); keep += f()[7]; best = min(best, Date().timeIntervalSince(s)) }
    return keep == 0 ? .nan : best * 1000
}
let s = time { original(means, spreads, 0.02, 9, 4000) }, z = time { inBlood(means, spreads, 0.02, 9, 4000) }
print(String(format: "4,000 races: Swift %.2f ms, Blood %.2f ms", s, z))
judgeParts()
var off = 0
for (name, m) in table {
    off += m.different
    print("\(m.different == 0 ? "same" : "DIFF")  \(name): \(m.compared) compared, \(m.answered) with an answer, \(m.different) different\(m.first.isEmpty ? "" : "  " + m.first)")
}
var clock = SeededRNG(seed: 5)
let long = wrist(seconds: 600, &clock), band = 130.0...220.0
let piece = { MotionCounter.Piece(long, from: 100, to: 700, longest: 60 / 130)! }
let s1 = time { let t = MotionCounter.tally(piece(), band: band, byFootfall: true); return [Double](repeating: t.covered, count: 8) }
let b1 = time { var o = [0.0, 0, 0, 0], q = [Double](repeating: 0, count: 5000); _ = luma_tally(long.x, long.x.count, long.y, long.y.count, long.z, long.z.count, 0, 60000, 130, 220, 1, &o, 4, &q, 5000); return [Double](repeating: o[1], count: 8) }
print(String(format: "Counting ten minutes of running: Swift %.2f ms, Blood %.2f ms", s1, b1))
let nights = (0..<120).map { ($0 > 70 ? 2.0 : 0) + clock.gauss() }
let s2 = time { [Double](repeating: Double(TurningPointModel.step(nights)?.at ?? 1), count: 8) }
let b2 = time { var o = [1.0, 0]; _ = luma_step(nights, 120, &o, 2); return [Double](repeating: o[0], count: 8) }
print(String(format: "Finding a turning point: Swift %.2f ms, Blood %.2f ms", s2, b2))
exit(wrong + gusts + off == 0 ? 0 : 1)
