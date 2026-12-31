import CLumaEngine
import Foundation
@testable import LumaCore

guard LumaEngine.linked else { print("the engine is not linked in"); exit(2) }
guard LumaEngine.start() else { print("the engine did not pass the check the app makes when it starts"); exit(1) }
print("the app's own check at start: passed")

judgeParts()
var off = 0
for (name, m) in table {
    off += m.different
    print("\(m.different == 0 ? "same" : "DIFF")  \(name): \(m.compared) compared, \(m.answered) with an answer, \(m.different) different\(m.first.isEmpty ? "" : "  " + m.first)")
}
if !LumaEngine.on { print("DIFF  the engine stopped itself part way"); off += 1 }

// Many threads at once, as the app does it.
let loads = (0..<64).map { i -> [Double] in var r = SeededRNG(seed: UInt64(i)); return (0..<90).map { _ in 60 + 8 * r.gauss() } }
LumaEngine.on = false
let alone = loads.map { LStat.theilSen($0)!.slope + LStat.mannKendall($0)!.p }
LumaEngine.on = true
var together = [Double](repeating: 0, count: 64 * 20)
together.withUnsafeMutableBufferPointer { b in
    nonisolated(unsafe) let out = b
    DispatchQueue.concurrentPerform(iterations: 64 * 20) { i in let x = loads[i % 64]; out[i] = LStat.theilSen(x)!.slope + LStat.mannKendall(x)!.p }
}
let mixed = together.indices.filter { together[$0].bitPattern != alone[$0 % 64].bitPattern }.count
print("\(mixed == 0 ? "same" : "DIFF")  On many threads at once: 1280 compared, \(mixed) different")

// A call that goes wrong must stop itself, leave the app standing and hand over to Swift.
let few = [1.0, 2, 3]
let saved = LumaEngine.ask(1) { p, _ in luma_sd(few, 3, p, 0) }
let handed = saved == nil && !LumaEngine.on && LStat.sd(few) == 1
print(handed ? "same  A call made to fail: stopped, and Swift answered" : "DIFF  A call made to fail was not handed over")
LumaEngine.on = true

func time(_ f: () -> Void) -> Double {
    var best = Double.infinity
    for _ in 0..<30 { let s = Date(); f(); best = min(best, Date().timeIntervalSince(s)) }
    return best * 1000
}
func race(_ name: String, _ f: () -> Void) {
    LumaEngine.on = false; let a = time(f)
    LumaEngine.on = true; let b = time(f)
    print(String(format: "%@: Swift %.2f ms, Blood %.2f ms", name, a, b))
}
var clock = SeededRNG(seed: 5)
let long = wrist(seconds: 600, &clock), nights = (0..<120).map { ($0 > 70 ? 2.0 : 0) + clock.gauss() }
race("Counting ten minutes of running") { var t = MotionTrack(); t.stretches = [long]; _ = MotionCounter.count(t, from: 100, to: 700, kind: .run) }
race("Finding a turning point") { _ = TurningPointModel.step(nights) }
race("A frame of wind, 60 places") { for i in 0..<60 { _ = PaintedWind.at(100, x: Double(i)) } }
exit(mixed + off == 0 && handed ? 0 : 1)
