import CLumaEngine
import Foundation

// MARK: - The Lab
//
// Five readings that look at several figures together, where the rest of Luma looks at one at a time.
// Each is drawn as a solid object in the app, and each is worked out only from the athlete's own days.
// None of them is a diagnosis, and each says how much it rests on.

// MARK: Last night among all nights

/// Last night set among the athlete's own nights in three figures at once: HRV, resting heart rate and
/// breathing rate. A night can sit inside the normal range of each figure and still be an unusual
/// combination of them; this is the reading that sees that.
public struct NightCloud: Equatable, Sendable {
    public struct Night: Equatable, Sendable, Identifiable {
        public var id: String { day }
        public let day: String
        /// Distances from the usual, in usual spreads: HRV (log), resting heart rate, breathing rate.
        public let z: [Double]
        /// How far out the night sits once the ways the three move together are allowed for.
        public let distance: Double
    }

    /// The nights the cloud is made of, oldest first. Last night is not one of them.
    public let nights: [Night]
    public let last: Night
    /// Turns a unit sphere into the shape that holds about nine nights in ten: a lower-triangular 3 by 3
    /// matrix, by rows, in the same units as `z`.
    public let shell: [Double]
    /// The share of the athlete's own nights that sat nearer the middle than last night did.
    public let fartherThan: Double
    /// The figure that puts last night where it is.
    public let leading: LMetric
    public let headline: String
    public let detail: String

    public var unusual: Bool { fartherThan >= 0.95 }
}

public enum NightCloudModel {
    public static let metrics: [LMetric] = [.hrv, .restingHR, .respRate]
    public static let window = 90
    public static let minimum = 30
    /// The square of the distance that holds nine nights in ten, for three figures (chi-squared, 3 df).
    static let shellSquared = 6.251
    /// The share of each off-diagonal term given up, so that a short history cannot make a flat cloud.
    static let shrink = 0.1

    private static func row(_ d: LDay) -> [Double]? {
        guard let h = d.hrv, h > 0, let r = d.restingHR, let b = d.respRate else { return nil }
        return [log(h), r, b]
    }

    /// `skipping` names days whose night was only partly recorded.
    public static func read(days: [LDay], today: String, skipping: Set<String> = [], calendar: Calendar = LDate.calendar) -> NightCloud? {
        guard let now = days.last(where: { $0.day == today }), !skipping.contains(today), let point = row(now) else { return nil }
        let from = LDate.adding(-window, to: today, calendar: calendar)
        var keys: [String] = [], rows: [[Double]] = []
        for d in days where d.day >= from && d.day < today && !skipping.contains(d.day) {
            if let r = row(d) { keys.append(d.day); rows.append(r) }
        }
        guard rows.count >= minimum else { return nil }
        let flat = rows.flatMap { $0 }, n = rows.count
        if let a = LumaEngine.ask(4 * n + 14, { luma_cloud(flat, flat.count, point, point.count, $0, $1) }) {
            return a.map { v in
                cloud(keys: keys, today: today, zs: (0..<n).map { Array(v[(3 * $0)..<(3 * $0 + 3)]) }, distances: Array(v[(3 * n)..<(4 * n)]),
                      z: Array(v[(4 * n)..<(4 * n + 3)]), distance: v[4 * n + 3], nearer: v[4 * n + 4], shell: Array(v[(4 * n + 5)...]))
            }
        }
        // Middle and spread are the robust ones, so that one feverish week does not widen "usual".
        var mid: [Double] = [], spread: [Double] = []
        for k in 0..<3 {
            let column = rows.map { $0[k] }
            guard let m = LStat.median(column), let s = LStat.robustSD(column) ?? LStat.sd(column), s > 1e-6 else { return nil }
            mid.append(m); spread.append(s)
        }
        func scaled(_ r: [Double]) -> [Double] { (0..<3).map { LStat.clamp((r[$0] - mid[$0]) / spread[$0], -6, 6) } }
        let zs = rows.map { scaled($0) }
        var cov = [[Double]](repeating: [0, 0, 0], count: 3)
        for a in 0..<3 {
            for b in 0..<3 {
                var sum = 0.0
                // Held to three spreads, so that a few wild nights do not tilt the whole cloud.
                for z in zs { sum += LStat.clamp(z[a], -3, 3) * LStat.clamp(z[b], -3, 3) }
                cov[a][b] = sum / Double(zs.count) * (a == b ? 1 : 1 - shrink)
            }
        }
        guard let inverse = LStat.invert(cov), let lower = cholesky(cov) else { return nil }
        func distance(_ z: [Double]) -> Double {
            var sum = 0.0
            for a in 0..<3 { for b in 0..<3 { sum += z[a] * inverse[a][b] * z[b] } }
            return max(0, sum).squareRoot()
        }
        let far = zs.map { distance($0) }, z = scaled(point), mine = distance(z), k = shellSquared.squareRoot()
        return cloud(keys: keys, today: today, zs: zs, distances: far, z: z, distance: mine,
                     nearer: Double(far.filter { $0 < mine }.count) / Double(far.count), shell: lower.flatMap { $0.map { $0 * k } })
    }

    private static func cloud(keys: [String], today: String, zs: [[Double]], distances: [Double], z: [Double], distance: Double,
                              nearer: Double, shell: [Double]) -> NightCloud {
        let nights = zip(keys, zip(zs, distances)).map { NightCloud.Night(day: $0, z: $1.0, distance: $1.1) }
        let last = NightCloud.Night(day: today, z: z, distance: distance)
        let lead = (0..<3).max { abs(z[$0]) < abs(z[$1]) } ?? 0
        let words = say(nearer: nearer, z: z, lead: metrics[lead], count: nights.count)
        return NightCloud(nights: nights, last: last, shell: shell, fartherThan: nearer,
                          leading: metrics[lead], headline: words.0, detail: words.1)
    }

    private static func say(nearer: Double, z: [Double], lead: LMetric, count: Int) -> (String, String) {
        let percent = LNum.int((nearer * 100).rounded())
        let i = metrics.firstIndex(of: lead) ?? 0
        let way = z[i] > 0 ? "high" : "low"
        // The side that goes with strain: HRV down, heart rate up, breathing up.
        let strained = -z[0] + z[1] + z[2] > 0
        if nearer < 0.7 {
            return ("An ordinary night", "HRV, resting heart rate and breathing sat together the way they usually do, judged against \(count) of your nights.")
        }
        if nearer < 0.95 {
            return (strained ? "Towards the strained side" : "Towards the rested side",
                    "The combination was further from your middle than \(percent)% of your last \(count) nights. \(lead.title) was the most out of place, on the \(way) side.")
        }
        return (strained ? "An unusual night, on the strained side" : "An unusual night, on the rested side",
                "Only \(max(0, 100 - percent))% of your last \(count) nights were a rarer combination. \(lead.title) was the most out of place, on the \(way) side. Alcohol, heat, travel, a hard day and a cold can all do this.")
    }

    /// The lower-triangular square root of a small symmetric matrix; nil when it has none.
    static func cholesky(_ m: [[Double]]) -> [[Double]]? {
        let side = m.count, flat = m.flatMap { $0 }
        if flat.count == side * side, let a = LumaEngine.ask(side * side, { luma_cholesky(flat, flat.count, UInt64(side), $0, $1) }) {
            return a.map { v in (0..<side).map { Array(v[($0 * side)..<(($0 + 1) * side)]) } }
        }
        let n = m.count
        var l = [[Double]](repeating: [Double](repeating: 0, count: n), count: n)
        for i in 0..<n {
            for j in 0...i {
                var sum = m[i][j]
                for k in 0..<j { sum -= l[i][k] * l[j][k] }
                if i == j {
                    guard sum > 1e-9 else { return nil }
                    l[i][i] = sum.squareRoot()
                } else {
                    l[i][j] = sum / l[j][j]
                }
            }
        }
        return l
    }
}

// MARK: The recovery landscape

/// Next-morning recovery over every combination of the day's strain and the night's sleep the athlete
/// has actually had. Ground nobody has walked is left out, not guessed.
public struct RecoveryLandscape: Equatable, Sendable {
    public struct Night: Equatable, Sendable {
        public let sleepH: Double
        public let strain21: Double
        public let recovery: Double
    }

    public struct Spot: Equatable, Sendable {
        public let sleepH: Double
        public let strain21: Double
        public let recovery: Double
    }

    public static let side = 18
    /// Rows go by sleep and columns by strain, both low to high. Nil where there were too few nights.
    public let grid: [[Double?]]
    public let sleep: ClosedRange<Double>
    public let strain: ClosedRange<Double>
    public let nights: [Night]
    /// How well a night is predicted by the others: 1 is perfectly, 0 is no better than the average.
    public let leftOutR2: Double
    /// Extra recovery from an hour more sleep after a hard day and after an easy one, where both exist.
    public let hourAfterHard: Double?
    public let hourAfterEasy: Double?

    /// The recovery the landscape shows for a combination; nil off the edge of what has been lived.
    public func value(sleepH: Double, strain21: Double) -> Double? {
        RecoveryLandscapeModel.levelNear(nights, sleepH: sleepH, strain21: strain21, widths: widths)
    }

    let widths: (Double, Double)

    public static func == (a: RecoveryLandscape, b: RecoveryLandscape) -> Bool {
        a.grid == b.grid && a.nights == b.nights && a.sleep == b.sleep && a.strain == b.strain
    }

    public var useful: Bool { leftOutR2 >= RecoveryLandscapeModel.minimumR2 }

    /// The least sleep that has gone with a given recovery after a day of this strain.
    public func sleepNeeded(for target: Double, strain21 s: Double) -> Double? {
        var h = sleep.lowerBound
        while h <= sleep.upperBound {
            if let v = value(sleepH: h, strain21: s), v >= target { return h }
            h += 0.05
        }
        return nil
    }
}

public enum RecoveryLandscapeModel {
    public static let minimum = 45
    public static let window = 240
    /// Nights' worth of evidence a spot needs before ground is drawn there.
    static let support = 2.5
    static let minimumR2 = 0.05

    static func levelNear(_ nights: [RecoveryLandscape.Night], sleepH: Double, strain21: Double, widths: (Double, Double),
                         leaving out: Int? = nil, support need: Double = support) -> Double? {
                             if LumaEngine.on {
                                 let a = nights.map { $0.sleepH }, b = nights.map { $0.strain21 }, c = nights.map { $0.recovery }
                                 if let r = LumaEngine.ask(1, { luma_level_near(a, a.count, b, b.count, c, c.count, sleepH, strain21, widths.0, widths.1,
                                                                                out.map { UInt64($0) } ?? .max, need, $0, $1) }) { return r?[0] }
                             }
        var sum = 0.0, weight = 0.0
        for (i, n) in nights.enumerated() where i != out {
            let a = (n.sleepH - sleepH) / widths.0, b = (n.strain21 - strain21) / widths.1
            let w = exp(-0.5 * (a * a + b * b))
            sum += w * n.recovery
            weight += w
        }
        return weight >= need ? sum / weight : nil
    }

    public static func read(days: [LDay], today: String, skipping: Set<String> = [], calendar: Calendar = LDate.calendar) -> RecoveryLandscape? {
        let from = LDate.adding(-window, to: today, calendar: calendar)
        let byDay = Dictionary(days.map { ($0.day, $0) }, uniquingKeysWith: { a, _ in a })
        var nights: [RecoveryLandscape.Night] = []
        for d in days where d.day >= from && d.day <= today && !skipping.contains(d.day) {
            guard let r = d.recovery, let s = d.sleepMin, let before = byDay[LDate.adding(-1, to: d.day, calendar: calendar)]?.strain else { continue }
            nights.append(.init(sleepH: s / 60, strain21: LScale.strain21(before), recovery: r))
        }
        guard nights.count >= minimum else { return nil }
        let sleeps = nights.map { $0.sleepH }, strains = nights.map { $0.strain21 }
        guard let s0 = LStat.percentile(sleeps, 0.03), let s1 = LStat.percentile(sleeps, 0.97), s1 - s0 > 0.3,
              let t0 = LStat.percentile(strains, 0.03), let t1 = LStat.percentile(strains, 0.97), t1 - t0 > 1,
              let ws = LStat.sd(sleeps), let wt = LStat.sd(strains) else { return nil }
        // How far one night's evidence reaches, by the usual rule for two dimensions, a little wider.
        let reach = 1.2 * pow(Double(nights.count), -1.0 / 6)
        let widths = (max(0.15, ws * reach), max(0.4, wt * reach))
        let n = RecoveryLandscape.side
        var grid: [[Double?]] = []
        var predicted: Double?
        let recoveries = nights.map { $0.recovery }
        if let a = LumaEngine.ask(n * n + 1, { luma_landscape(sleeps, sleeps.count, strains, strains.count, recoveries, recoveries.count,
                                                             s0, s1, t0, t1, widths.0, widths.1, UInt64(n), $0, $1) }), let v = a {
            grid = (0..<n).map { LumaEngine.gapped(Array(v[($0 * n)..<(($0 + 1) * n)])) }
            predicted = v[n * n]
        }
        for r in 0..<n where predicted == nil {
            let h = s0 + (s1 - s0) * Double(r) / Double(n - 1)
            grid.append((0..<n).map { c in
                levelNear(nights, sleepH: h, strain21: t0 + (t1 - t0) * Double(c) / Double(n - 1), widths: widths)
            })
        }
        let mean = LStat.mean(nights.map { $0.recovery }) ?? 0
        var press = 0.0, total = 0.0
        for (i, x) in nights.enumerated() where predicted == nil {
            let others = Double(nights.count - 1)
            let averageOfOthers = (mean * Double(nights.count) - x.recovery) / others
            let guess = levelNear(nights, sleepH: x.sleepH, strain21: x.strain21, widths: widths, leaving: i, support: 0.5) ?? averageOfOthers
            press += (x.recovery - guess) * (x.recovery - guess)
            total += (x.recovery - averageOfOthers) * (x.recovery - averageOfOthers)
        }
        func hour(_ part: [RecoveryLandscape.Night]) -> Double? {
            guard part.count >= 15 else { return nil }
            return LStat.linearFit(part.map { $0.sleepH }, part.map { $0.recovery })?.slope
        }
        let cut = LStat.median(strains) ?? 10
        return RecoveryLandscape(grid: grid, sleep: s0...s1, strain: t0...t1, nights: nights, leftOutR2: predicted ?? (total > 0 ? 1 - press / total : 0),
                                 hourAfterHard: hour(nights.filter { $0.strain21 > cut }), hourAfterEasy: hour(nights.filter { $0.strain21 <= cut }),
                                 widths: widths)
    }
}

// MARK: The weeks ahead

/// Where fitness, fatigue and form go over the next two weeks under a way of training.
public struct FormOutlook: Equatable, Sendable {
    public enum Plan: String, CaseIterable, Sendable, Identifiable {
        case usual, lighter, rest
        public var id: String { rawValue }
        public var title: String {
            switch self {
            case .usual: return "Usual weeks"
            case .lighter: return "Taper"
            case .rest: return "Rest"
            }
        }
        public var explanation: String {
            switch self {
            case .usual: return "Every day carries the load that weekday usually does."
            case .lighter: return "The same days at 60% this week and 40% the next."
            case .rest: return "No training at all."
            }
        }
        func share(_ day: Int) -> Double {
            switch self {
            case .usual: return 1
            case .lighter: return day < 7 ? 0.6 : 0.4
            case .rest: return 0
            }
        }
    }

    public struct Day: Equatable, Sendable, Identifiable {
        public var id: String { day }
        public let day: String
        public let load: Double
        public let fitness: Double
        public let fatigue: Double
        /// Fitness less fatigue at the start of the day.
        public let form: Double
    }

    public let plan: Plan
    public let days: [Day]
    /// The first day form is above zero, and the day it is highest.
    public let freshOn: String?
    public let peak: Day
    /// Fitness given up by the end, as a share of today's.
    public let fitnessCost: Double
}

public enum FormOutlookModel {
    public static let ahead = 14

    /// The load each weekday usually carries: the middle one of its last six.
    static func usualLoads(_ days: [LoadDay], calendar: Calendar) -> [Int: Double] {
        var by: [Int: [Double]] = [:]
        for d in days.suffix(42) { by[LDate.weekday(d.day, calendar: calendar), default: []].append(d.load) }
        return by.mapValues { LStat.median($0) ?? 0 }
    }

    public static func project(_ load: LoadState, plan: FormOutlook.Plan, calendar: Calendar = LDate.calendar) -> FormOutlook? {
        guard load.ready, let now = load.today, now.fitness > 1 else { return nil }
        let usual = usualLoads(load.days, calendar: calendar)
        var out: [FormOutlook.Day] = []
        let keys = (0..<ahead).map { LDate.adding($0 + 1, to: now.day, calendar: calendar) }
        let loads = keys.enumerated().map { (usual[LDate.weekday($1, calendar: calendar)] ?? 0) * plan.share($0) }
        for (key, d) in zip(keys, LoadModel.series(loads, fitness: now.fitness, fatigue: now.fatigue)) {
            out.append(.init(day: key, load: d.load, fitness: d.fitness, fatigue: d.fatigue, form: d.form))
        }
        let fitness = out.last?.fitness ?? now.fitness
        guard let peak = out.max(by: { $0.form < $1.form }) else { return nil }
        return FormOutlook(plan: plan, days: out, freshOn: out.first { $0.form > 0 }?.day, peak: peak, fitnessCost: (now.fitness - fitness) / now.fitness)
    }
}

// MARK: Turning points

/// A day from which a figure ran at a new level and stayed there.
public struct TurningPoint: Equatable, Sendable, Identifiable {
    public var id: String { metric.rawValue + day }
    public let metric: LMetric
    public let day: String
    public let before: Double
    public let after: Double
    /// How often shuffled weeks of the same figures give a step this large.
    public let p: Double
    public let nights: Int
    public var change: Double { after - before }
    public var improved: Bool? { metric.higherIsBetter.map { $0 == (change > 0) } }
    public var sentence: String {
        "\(metric.title) moved from about \(metric.show(before)) to \(metric.show(after)) and has stayed there for \(nights) nights."
    }
}

public enum TurningPointModel {
    public static let metrics: [LMetric] = [.restingHR, .hrv, .respRate, .sleepHours]
    public static let window = 120
    /// The fewest nights on either side of a step.
    public static let edge = 10
    static let shuffles = 199
    /// Nights shuffled together, so that a figure which drifts for days is not mistaken for a step.
    static let block = 7
    static let limit = 0.02

    /// The split that separates the two sides best, and how well (Welch's t).
    static func best(_ x: [Double], edge: Int = edge) -> (at: Int, t: Double)? {
        let n = x.count
        guard n >= 2 * edge else { return nil }
        var s = [0.0], q = [0.0]
        for v in x { s.append(s[s.count - 1] + v); q.append(q[q.count - 1] + v * v) }
        var top: (at: Int, t: Double)?
        for k in edge...(n - edge) {
            let a = Double(k), b = Double(n - k)
            let ma = s[k] / a, mb = (s[n] - s[k]) / b
            let va = max(0, q[k] / a - ma * ma) * a / (a - 1), vb = max(0, (q[n] - q[k]) / b - mb * mb) * b / (b - 1)
            let se = (va / a + vb / b).squareRoot()
            guard se > 1e-9 else { continue }
            let t = abs(ma - mb) / se
            if t > (top?.t ?? 0) { top = (k, t) }
        }
        return top
    }

    /// The latest step in a series, with how likely shuffled blocks of it are to give one as large.
    static func step(_ x: [Double]) -> (at: Int, p: Double)? {
        if let a = LumaEngine.ask(2, { luma_step(x, x.count, $0, $1) }) { return a.map { (LNum.int($0[0]), $0[1]) } }
        guard let found = best(x) else { return nil }
        var rng = SeededRNG(seed: 0x5455_524E)
        var blocks: [[Double]] = []
        var i = 0
        while i < x.count { blocks.append(Array(x[i..<min(x.count, i + block)])); i += block }
        var larger = 0
        for _ in 0..<shuffles {
            blocks.shuffle(using: &rng)
            if let t = best(blocks.flatMap { $0 })?.t, t >= found.t { larger += 1 }
        }
        let p = Double(larger + 1) / Double(shuffles + 1)
        guard p <= limit else { return nil }
        // A later step after this one is the one that describes now.
        let rest = Array(x[found.at...])
        if rest.count >= 2 * edge + 4, let later = step(rest) { return (found.at + later.at, later.p) }
        return (found.at, p)
    }

    public static func read(days: [LDay], today: String, skipping: Set<String> = [], calendar: Calendar = LDate.calendar) -> [TurningPoint] {
        let from = LDate.adding(-window, to: today, calendar: calendar)
        let part = days.filter { $0.day >= from && $0.day <= today && !skipping.contains($0.day) }
        var out: [TurningPoint] = []
        for m in metrics {
            let points = part.compactMap { d in m.value(d).map { (d.day, $0) } }
            guard points.count >= 2 * edge + 10, let s = step(points.map { $0.1 }) else { continue }
            let after = points[s.at...].map { $0.1 }
            // The level before is the stretch just before the step, not the whole of history.
            let before = points[max(0, s.at - 28)..<s.at].map { $0.1 }
            guard let a = LStat.median(before), let b = LStat.median(Array(after)), m.format(a) != m.format(b) else { continue }
            out.append(TurningPoint(metric: m, day: points[s.at].0, before: a, after: b, p: s.p, nights: after.count))
        }
        return out.sorted { $0.day > $1.day }
    }
}

// MARK: The body clock

/// The daily rise and fall of heart rate away from training: when it bottoms out, when it peaks and how
/// large the swing is.
public struct BodyClock: Equatable, Sendable {
    /// Minutes after midnight.
    public let lowAt: Double
    public let highAt: Double
    /// Half the swing between the low and the high, in beats a minute.
    public let swing: Double
    public let middle: Double
    /// Share of the hour-to-hour variation a plain daily wave accounts for.
    public let fit: Double
    public let days: Int
    /// Average heart rate for each hour of the day; nil for an hour with no readings.
    public let hours: [Double?]
    /// Minutes the low point has moved against the two weeks before; positive is later.
    public var shift: Double?
}

public enum BodyClockModel {
    public static let minimumDays = 7
    static let minimumFit = 0.25

    /// `points` are half-hour averages; readings inside a session are left out by the caller.
    public static func read(_ points: [LHRPoint], calendar: Calendar = LDate.calendar) -> BodyClock? {
        var y: [Double] = [], rows: [[Double]] = [], minutes: [Double] = [], dates: Set<String> = []
        var byHour = [[Double]](repeating: [], count: 24)
        for p in points where p.bpm > 25 {
            let date = Date(timeIntervalSince1970: p.t)
            let c = calendar.dateComponents([.hour, .minute], from: date)
            let minute = Double((c.hour ?? 0) * 60 + (c.minute ?? 0))
            let w = 2 * Double.pi * minute / 1440
            y.append(p.bpm); minutes.append(minute); rows.append([cos(w), sin(w)])
            dates.insert(LDate.key(date, calendar: calendar))
            byHour[min(23, max(0, c.hour ?? 0))].append(p.bpm)
        }
        guard dates.count >= minimumDays, byHour.filter({ !$0.isEmpty }).count >= 18 else { return nil }
        if let a = LumaEngine.ask(5, { luma_clock(minutes, minutes.count, y, y.count, $0, $1) }) {
            return a.map { BodyClock(lowAt: $0[2], highAt: $0[1], swing: $0[0], middle: $0[3], fit: $0[4], days: dates.count,
                                     hours: byHour.map { LStat.mean($0) }, shift: nil) }
        }
        guard let r = LStat.regress(y: y, rows: rows) else { return nil }
        let a = r.coefficients[1], b = r.coefficients[2]
        let swing = (a * a + b * b).squareRoot()
        guard r.r2 >= minimumFit, swing >= 2 else { return nil }
        var high = atan2(b, a) / (2 * Double.pi) * 1440
        if high < 0 { high += 1440 }
        return BodyClock(lowAt: (high + 720).truncatingRemainder(dividingBy: 1440), highAt: high, swing: swing, middle: r.coefficients[0],
                         fit: r.r2, days: dates.count, hours: byHour.map { LStat.mean($0) }, shift: nil)
    }

    /// The latest reading with how far its low point has moved from an earlier one.
    public static func compare(_ now: BodyClock, with before: BodyClock?) -> BodyClock {
        var out = now
        if let before {
            var d = now.lowAt - before.lowAt
            if d > 720 { d -= 1440 } else if d < -720 { d += 1440 }
            out.shift = d
        }
        return out
    }
}

// MARK: Race odds

/// A HYROX race run many times over on the phone, from the athlete's own bests, their measured fatigue
/// and how much each part varies.
public struct RaceOdds: Equatable, Sendable {
    public struct Lever: Equatable, Sendable, Identifiable {
        public var id: String { title }
        public let title: String
        public let station: Station?
        /// The time this part takes in the middle race, and the time saved by doing it 5% faster.
        public let seconds: Double
        public let saved: Double
    }

    public struct Mark: Equatable, Sendable, Identifiable {
        public var id: Double { seconds }
        public let seconds: Double
        /// The share of races finished inside it.
        public let chance: Double
    }

    public let races: Int
    public let middle: Double
    /// Races by finish time: the start of the first bar, the width of each, and how many fell in it.
    public let from: Double
    public let width: Double
    public let bars: [Int]
    /// Round finish times either side of the middle one, with the chance of beating each.
    public let marks: [Mark]
    /// Largest saving first.
    public let levers: [Lever]

    public func chance(under seconds: Double) -> Double {
        var n = 0.0
        for (i, c) in bars.enumerated() {
            let a = from + Double(i) * width
            if a + width <= seconds { n += Double(c) } else if a < seconds { n += Double(c) * (seconds - a) / width }
        }
        return races > 0 ? n / Double(races) : 0
    }
}

public enum RaceOddsModel {
    public static let races = 4000
    /// How much a part varies from race to race where the athlete has not yet shown it: a share of its time.
    static let stationSpread = 0.06
    static let runSpread = 0.03
    static let roxzoneSpread = 0.15
    /// A good or a bad day moves every part together.
    static let daySpread = 0.02

    /// Nil until every station and the run have a time at race load, because a made-up part would make
    /// made-up odds. The middle race is the same one `RaceReadiness` predicts.
    public static func run(benchmarks b: Benchmarks, sessions: [HXSession], sex: Sex, format: RaceFormat, fresh1kS: Double?) -> RaceOdds? {
        let solo: RaceFormat = format == .proSingles ? .proSingles : .openSingles
        guard b.bestRun1kS != nil || fresh1kS != nil,
              Station.allCases.allSatisfy({ b.bestStationS($0, loadKg: $0.loadKg(format: solo, sex: sex)) != nil }) else { return nil }
        let plan = RacePlanBuilder.fullRace(format: solo, sex: sex)
        let targets = RaceReadiness.targets(for: plan, benchmarks: b, sessions: sessions, fresh1kS: fresh1kS)
        let parts: [(mean: Double, spread: Double)] = plan.compactMap { p in
            guard let t = targets[p.id], t > 0 else { return nil }
            switch p.kind {
            case .run: return (t, runSpread)
            case .roxzone: return (t, roxzoneSpread)
            case .station: return (t, p.station.flatMap { spread(of: $0, in: sessions) } ?? stationSpread)
            default: return nil
            }
        }
        guard parts.count >= 16 else { return nil }
        let means = parts.map { $0.mean }, spreads = parts.map { $0.spread }
        var seen: (middle: Double, from: Double, bars: [Int], marks: [RaceOdds.Mark])?
        var figures = [Double](repeating: 0, count: 6)
        if let counted = LumaEngine.list(4096, { luma_race_odds(means, means.count, spreads, spreads.count, daySpread, seed, UInt64(races), &figures, 6, $0, $1) }),
           !counted.isEmpty {
            let near = figures[2]
            seen = (figures[0], figures[1], counted.map { LNum.int($0) },
                    [-300.0, 0, 300].enumerated().map { .init(seconds: near + $1, chance: figures[3 + $0]) })
        }
        let odds = seen ?? raced(means, spreads)
        var levers: [RaceOdds.Lever] = []
        func lever(_ title: String, _ station: Station?, _ ids: [Int]) {
            let t = ids.compactMap { targets[$0] }.reduce(0, +)
            if t > 0 { levers.append(.init(title: title, station: station, seconds: t, saved: t * 0.05)) }
        }
        lever("The eight runs", nil, plan.filter { $0.kind == .run }.map { $0.id })
        lever("Roxzone", nil, plan.filter { $0.kind == .roxzone }.map { $0.id })
        for s in Station.allCases { lever(s.title, s, plan.filter { $0.station == s && $0.kind == .station }.map { $0.id }) }
        return RaceOdds(races: races, middle: odds.middle, from: odds.from, width: width, bars: odds.bars, marks: odds.marks,
                        levers: levers.sorted { $0.saved > $1.saved })
    }

    static let seed: UInt64 = 0x4859_524F
    /// Seconds in a bar.
    static let width = 30.0

    /// The races themselves, and how they fall.
    private static func raced(_ means: [Double], _ spreads: [Double]) -> (middle: Double, from: Double, bars: [Int], marks: [RaceOdds.Mark]) {
        var rng = SeededRNG(seed: seed)
        var totals: [Double] = []
        totals.reserveCapacity(races)
        for _ in 0..<races {
            let day = 1 + daySpread * rng.gauss()
            var sum = 0.0
            for (mean, spread) in zip(means, spreads) { sum += mean * max(0.6, day + spread * rng.gauss()) }
            totals.append(sum)
        }
        totals.sort()
        let middle = totals[races / 2]
        let from = (totals[0] / 30).rounded(.down) * 30
        var bars = [Int](repeating: 0, count: LNum.int((totals[races - 1] - from) / width) + 1)
        for t in totals { bars[min(bars.count - 1, LNum.int((t - from) / width))] += 1 }

        let step = 300.0
        let near = (middle / step).rounded() * step
        let marks: [RaceOdds.Mark] = [-step, 0, step].map { d in
            let s = near + d
            return .init(seconds: s, chance: Double(totals.filter { $0 < s }.count) / Double(races))
        }
        return (middle, from, bars, marks)
    }

    /// How much a station has varied across the athlete's own full simulations, once there are three.
    static func spread(of station: Station, in sessions: [HXSession]) -> Double? {
        let times = sessions.filter { $0.kind == .fullSimulation && $0.isComplete }
            .compactMap { s in s.stations.first { $0.station == station }?.durationS }
        guard times.count >= 3, let cv = HXStats.cv(times) else { return nil }
        return HXStats.clamp(cv, 0.02, 0.15)
    }
}

// MARK: The month in relief

/// Heart rate for every half hour of the last four weeks, as ground: a row for each day, oldest first.
public struct HeartRelief: Equatable, Sendable {
    public static let slots = 48
    public let days: [String]
    /// Beats a minute; nil where nothing was recorded.
    public let rows: [[Double?]]
    public let low: Double
    public let high: Double

    public static func build(_ points: [LHRPoint], ending today: String, count: Int = 28, calendar: Calendar = LDate.calendar) -> HeartRelief? {
        let keys = LDate.range(ending: today, count: count, calendar: calendar)
        let index = Dictionary(uniqueKeysWithValues: keys.enumerated().map { ($1, $0) })
        var sums = [[Double]](repeating: [Double](repeating: 0, count: slots), count: count)
        var counts = [[Int]](repeating: [Int](repeating: 0, count: slots), count: count)
        for p in points {
            let date = Date(timeIntervalSince1970: p.t)
            guard let r = index[LDate.key(date, calendar: calendar)] else { continue }
            let c = calendar.dateComponents([.hour, .minute], from: date)
            let s = min(slots - 1, max(0, ((c.hour ?? 0) * 60 + (c.minute ?? 0)) / 30))
            sums[r][s] += p.bpm; counts[r][s] += 1
        }
        let rows: [[Double?]] = (0..<count).map { r in (0..<slots).map { counts[r][$0] > 0 ? sums[r][$0] / Double(counts[r][$0]) : nil } }
        let all = rows.flatMap { $0.compactMap { $0 } }
        guard all.count >= slots, let lo = LStat.percentile(all, 0.01), let hi = all.max(), hi - lo > 5 else { return nil }
        return HeartRelief(days: keys, rows: rows, low: lo, high: hi)
    }
}
