import CLuma
import Foundation
import LumaCore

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
exit(wrong + gusts == 0 ? 0 : 1)
