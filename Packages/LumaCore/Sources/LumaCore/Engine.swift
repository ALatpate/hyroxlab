import CLumaEngine
import Foundation

/// The Blood engine: the plain-number calculations of LumaCore, written in the Blood language (`Engine/blood`)
/// and linked into the release build as a library.
///
/// Every calculation it holds is here in Swift too, a line below the place that asks for it, and that one is
/// used wherever the engine is not: when the library is not linked in, on an iOS older than it was built for,
/// when it does not pass `start`'s check, and from the first call that stops short. The two are held to the
/// same answer, bit for bit, by `Engine/judge`.
public enum LumaEngine {
    /// The set of calculations LumaCore was written against.
    static let expected: Int32 = 3

    /// Whether the engine is asked. The environment turns it on for the tests; the app calls `start`.
    public internal(set) static var on = linked && ProcessInfo.processInfo.environment["LUMA_ENGINE"] == "1"

    /// Whether the library is part of this build.
    public static var linked: Bool { luma_engine_version() == expected }

    /// Turns the engine on when it is part of this build and gives the answers Swift gives to a few known cases.
    @discardableResult
    public static func start() -> Bool {
        guard linked else { return false }
        #if os(iOS)
        guard #available(iOS 17.4, *) else { return false }
        #endif
        on = false
        let swift = sample()
        on = true
        if sample().map(\.bitPattern) != swift.map(\.bitPattern) { on = false }
        return on
    }

    /// A few answers from each part of the engine.
    private static func sample() -> [Double] {
        var rng = SeededRNG(seed: 0x4C55_4D41)
        let x = (0..<60).map { _ in 60 + 9 * rng.gauss() }, y = x.map { 0.4 * $0 + rng.gauss() }
        var out: [Double] = [PaintedWind.at(12.5, x: 90), SessionLoad.fromStrain21(11)]
        if let b = LBaseline(x) { out += [b.center, b.spread] }
        if let p = LStat.pearson(x, y) { out += [p.r, p.p] }
        if let r = LStat.regress(y: y, rows: x.map { [$0] }) { out += r.coefficients + r.p }
        if let t = LStat.mannKendall(x) { out += [t.tau, t.p] }
        out += LStat.ewma(x, tau: 7).suffix(2)
        let trace = (0..<1000).map { i in 40 * sin(Double(i) / 90) + (i % 110 < 4 ? 600 : 0) }
        let beats = ECGReader.beats(in: trace, perSecond: 125)
        out += beats.at + [beats.stand]
        return out
    }

    /// Asks for `count` figures. The outer nil says the engine could not be used and Swift is to answer; the
    /// inner one is the engine saying there is no figure.
    @inline(__always)
    static func ask(_ count: Int, _ call: (UnsafeMutablePointer<Double>, Int) -> Int32) -> [Double]?? {
        guard on else { return nil }
        var out = [Double](repeating: 0, count: count)
        let answered = out.withUnsafeMutableBufferPointer { b in b.baseAddress.map { call($0, b.count) } ?? 0 }
        if answered == 0, stopped() { return nil }
        return .some(answered == 1 ? out : nil)
    }

    /// Asks for a list that is always given.
    static func fill(_ count: Int, _ call: (UnsafeMutablePointer<Double>, Int) -> Void) -> [Double]? {
        guard on, count > 0 else { return nil }
        var out = [Double](repeating: 0, count: count)
        out.withUnsafeMutableBufferPointer { b in if let p = b.baseAddress { call(p, b.count) } }
        return stopped() ? nil : out
    }

    /// Asks for a list whose length the engine decides, up to `room` figures at `each` a piece.
    static func list(_ room: Int, each: Int = 1, _ call: (UnsafeMutablePointer<Double>, Int) -> UInt64) -> [Double]? {
        guard on, room > 0 else { return nil }
        var out = [Double](repeating: 0, count: room * each)
        let n = out.withUnsafeMutableBufferPointer { b in b.baseAddress.map { call($0, b.count) } ?? 0 }
        if n == 0, stopped() { return nil }
        guard n <= UInt64(room) else { return nil }
        return Array(out.prefix(Int(n) * each))
    }

    /// Asks for one figure.
    @inline(__always)
    static func one(_ call: () -> Double) -> Double? {
        guard on else { return nil }
        let v = call()
        if v == 0, stopped() { return nil }
        return v
    }

    /// Whether the last call was cut short. The engine is not asked again after that.
    static func stopped() -> Bool {
        guard blood_last_trap_code() != 0 else { return false }
        on = false
        return true
    }

    /// Values with a not-a-number for each gap, which is how the engine is told of one. Nil when a value is
    /// itself not a number, since the two could not be told apart.
    static func gaps(_ x: [Double?]) -> [Double]? {
        guard on, !x.contains(where: { $0?.isNaN == true }) else { return nil }
        return x.map { $0 ?? .nan }
    }

    static func gapped(_ x: [Double]) -> [Double?] { x.map { $0.isNaN ? nil : $0 } }
}
