import CLumaEngine
import Foundation

/// The last twenty-four hours of heart rate in five-minute steps, going back from now: what the ring on
/// Today is made of. A step with no reading is nil and stays a gap.
public struct DayRing: Equatable, Sendable {
    public static let count = 288
    public static let step: Double = 300

    public struct Moment: Equatable, Sendable {
        public let bpm: Double?
        public let asleep: Bool
    }

    /// When step 0 ends, on a five-minute mark.
    public let end: Double
    /// Step 0 is the latest.
    public let moments: [Moment]
    /// What the lowest and the highest ground stand for.
    public let low: Double
    public let high: Double
    public var asleep: Int { moments.filter { $0.asleep }.count }
    public var recorded: Int { moments.filter { $0.bpm != nil }.count }

    /// `points` are five-minute averages, or finer. Nil when there is less than an hour of them.
    public static func build(_ points: [LHRPoint], sleeps: [LSleep], now: Double) -> DayRing? {
        guard now.isFinite else { return nil }
        let end = (now / step).rounded(.up) * step
        var sum = [Double](repeating: 0, count: count), n = [Int](repeating: 0, count: count)
        let at = points.map { $0.t }, bpm = points.map { $0.bpm }
        let asked = LumaEngine.fill(count) { luma_ring(at, at.count, bpm, bpm.count, end, step, $0, $1) }
        for p in points where asked == nil && p.bpm.isFinite && p.bpm > 0 {
            let i = LNum.int(((end - p.t - 0.5) / step).rounded(.down))
            guard p.t <= end, i >= 0, i < count else { continue }
            sum[i] += p.bpm; n[i] += 1
        }
        let raw: [Double?] = asked.map { LumaEngine.gapped($0) } ?? (0..<count).map { n[$0] > 0 ? sum[$0] / Double(n[$0]) : nil }
        let present = raw.compactMap { $0 }
        guard present.count >= 12, let lo = present.min(), let hi = present.max() else { return nil }
        let moments = (0..<count).map { i -> Moment in
            let middle = end - (Double(i) + 0.5) * step
            return Moment(bpm: raw[i], asleep: sleeps.contains { $0.start <= middle && $0.end >= middle })
        }
        // A quiet day keeps low hills: the scale never spans less than seventy beats.
        return DayRing(end: end, moments: moments, low: lo, high: max(hi, lo + 70))
    }

    /// The middle of a step, in seconds since 1970.
    public func time(of index: Int) -> Double { end - (Double(index) + 0.5) * DayRing.step }

    /// Which step stands at the front once the ring has been turned by `angle` radians. Turning it to the
    /// right goes back in time.
    public static func front(turned angle: Double) -> Int {
        guard angle.isFinite else { return 0 }
        let share = angle / (2 * .pi)
        let i = LNum.int(((share - share.rounded(.down)) * Double(count)).rounded(.down))
        return min(count - 1, max(0, i))
    }

    /// How high each step stands, 0 to 1; nil where nothing was recorded.
    public func heights() -> [Double?] {
        LMeshes.eased(moments.map(\.bpm), over: 2, wrap: false).map { $0.map { min(1, max(0, ($0 - low) / (high - low))) } }
    }
}
