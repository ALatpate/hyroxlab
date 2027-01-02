import Foundation

// A workout on a sheet: made for the athlete by the coach, or copied from a picture, then filled in line by
// line in the gym. Each line says what was asked for and holds what was really done, and the finished sheet
// becomes an ordinary entry in the training log.

/// Figures of one line, either asked for or done. Nil for anything not given.
public struct SheetFigures: Codable, Equatable, Sendable {
    public var kg: Double?
    public var reps: Int?
    public var seconds: Double?
    public var meters: Double?
    public var calories: Double?

    public init(kg: Double? = nil, reps: Int? = nil, seconds: Double? = nil, meters: Double? = nil, calories: Double? = nil) {
        self.kg = kg; self.reps = reps; self.seconds = seconds; self.meters = meters; self.calories = calories
    }

    public var isEmpty: Bool { self == SheetFigures() }
}

/// A box on a line for the athlete to fill in.
public enum SheetBox: String, Codable, CaseIterable, Sendable, Identifiable {
    case kg, reps, seconds, minutes, meters, calories
    public var id: String { rawValue }

    public func value(in f: SheetFigures) -> Double? {
        switch self {
        case .kg: return f.kg
        case .reps: return f.reps.map(Double.init)
        case .seconds, .minutes: return f.seconds
        case .meters: return f.meters
        case .calories: return f.calories
        }
    }

    public func set(_ v: Double?, in f: inout SheetFigures) {
        switch self {
        case .kg: f.kg = v
        case .reps: f.reps = v.map { LNum.int($0.rounded()) }
        case .seconds, .minutes: f.seconds = v
        case .meters: f.meters = v
        case .calories: f.calories = v
        }
    }

    /// What was typed, in the unit it is kept in. Nil for an empty box or something that is no figure.
    public func read(_ text: String) -> Double? {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return nil }
        switch self {
        case .minutes: return AmountText.value(t, .seconds)
        case .seconds:
            if t.contains(":") { return AmountText.value(t, .seconds) }
            guard let v = Double(t.replacingOccurrences(of: ",", with: ".")), v.isFinite, v > 0, v <= 36_000 else { return nil }
            return v
        case .kg:
            // Nothing added is a figure too: a calf raise at 0 kg.
            guard let v = Double(t.replacingOccurrences(of: ",", with: ".")), v.isFinite, v >= 0, v <= 1000 else { return nil }
            return v
        case .reps: return AmountText.value(t, .reps)
        case .meters: return AmountText.value(t, .meters)
        case .calories: return AmountText.value(t, .calories)
        }
    }

    /// A figure as it is written in its box: "50", "52.5", "5", "4:30".
    public func text(_ v: Double?) -> String {
        guard let v, v.isFinite else { return "" }
        if self == .minutes {
            let s = LNum.int(v.rounded())
            return s % 60 == 0 ? "\(s / 60)" : "\(s / 60):" + String(format: "%02d", s % 60)
        }
        return SheetBox.plain(v)
    }

    static func plain(_ v: Double) -> String {
        if v == v.rounded() { return String(LNum.int(v)) }
        let two = String(format: "%.2f", v)
        return two.hasSuffix("0") ? String(two.dropLast()) : two
    }
}

/// One line of the sheet: one set of a movement, a piece on a machine, a stretch.
public struct SheetLine: Codable, Equatable, Sendable, Identifiable {
    public var id: UUID
    public var name: String
    /// Which round of its block it belongs to, and how many there are.
    public var round: Int, rounds: Int
    public var asked: SheetFigures
    public var did: SheetFigures
    /// A load given as a range instead of a figure: "4–6 kg".
    public var loadHint: String?
    /// How to do it, in a few words.
    public var cue: String
    /// The load is for each hand, and the amount for each side.
    public var perHand: Bool, perSide: Bool
    /// A machine that counts calories.
    public var countsCalories: Bool
    public var restS: Double
    public var isDone: Bool
    /// The boxes that were filled from what was asked when the line was ticked, not typed.
    public var assumed: [SheetBox]

    public init(id: UUID = UUID(), name: String, round: Int = 1, rounds: Int = 1, asked: SheetFigures = SheetFigures(), loadHint: String? = nil,
                cue: String = "", perHand: Bool = false, perSide: Bool = false, countsCalories: Bool = false, restS: Double = 0) {
        self.id = id; self.name = name; self.round = round; self.rounds = rounds; self.asked = asked; did = SheetFigures()
        self.loadHint = loadHint; self.cue = cue; self.perHand = perHand; self.perSide = perSide; self.countsCalories = countsCalories
        self.restS = restS; isDone = false; assumed = []
    }

    /// The boxes to fill in, at most three. None for something that is only done, like a stretch.
    public var boxes: [SheetBox] {
        var out: [SheetBox] = []
        let known = ExerciseLibrary.match(name)
        if asked.kg != nil || loadHint != nil || (asked.reps != nil && known?.expectsLoad == true) { out.append(.kg) }
        if asked.reps != nil { out.append(.reps) }
        if asked.meters != nil { out.append(.meters) }
        if let s = asked.seconds { out.append(s >= 120 ? .minutes : .seconds) }
        if countsCalories || asked.calories != nil { out.append(.calories) }
        return Array(out.prefix(3))
    }

    /// The word over a box: "kg / hand", "reps / side", "min".
    public func label(_ box: SheetBox) -> String {
        switch box {
        case .kg: return perHand ? "kg / hand" : "kg"
        case .reps: return perSide ? "reps / side" : "reps"
        case .seconds: return perSide ? "sec / side" : "sec"
        case .minutes: return "min"
        case .meters: return perSide ? "m / side" : "m"
        case .calories: return "kcal"
        }
    }

    /// What an empty box shows: the figure asked for, or a dash.
    public func ghost(_ box: SheetBox) -> String {
        if box == .kg, asked.kg == nil, let loadHint { return loadHint.replacingOccurrences(of: " kg", with: "").replacingOccurrences(of: "kg", with: "") }
        let t = box.text(box.value(in: asked))
        return t.isEmpty ? "–" : t
    }

    private func written(_ f: SheetFigures, hint: String? = nil) -> String {
        var parts: [String] = []
        if let r = f.reps { parts.append((r == 1 ? "1 rep" : "\(r) reps") + (perSide ? " each side" : "")) }
        if let m = f.meters { parts.append((m >= 1000 ? SheetBox.plain(m / 1000) + " km" : SheetBox.plain(m) + " m") + (perSide ? " each side" : "")) }
        if let s = f.seconds {
            parts.append((s >= 120 ? SheetBox.minutes.text(s) + " min" : SheetBox.plain(s) + " sec") + (perSide ? " each side" : ""))
        }
        if let c = f.calories { parts.append(SheetBox.plain(c) + " kcal") }
        if let kg = f.kg { parts.append(kg == 0 ? "no added load" : SheetBox.plain(kg) + " kg" + (perHand ? " each hand" : "")) } else if let hint { parts.append(hint + (perHand ? " each hand" : "")) }
        return parts.joined(separator: " · ")
    }

    /// What is asked for, in words: "10 reps each side · 14 kg each hand".
    public var askedText: String { written(asked, hint: loadHint) }
    public var didText: String { written(did) }
}

/// A part of the workout: "Warm-up", "Barbell back squats".
public struct SheetBlock: Codable, Equatable, Sendable, Identifiable {
    public var id: UUID
    public var name: String
    public var note: String
    /// How long it takes, when that was planned.
    public var minutes: Double?
    public var lines: [SheetLine]

    public init(id: UUID = UUID(), name: String, note: String = "", minutes: Double? = nil, lines: [SheetLine]) {
        self.id = id; self.name = name; self.note = note; self.minutes = minutes; self.lines = lines
    }

    /// Getting ready or winding down: not work to keep a record of.
    var isEasing: Bool {
        let n = name.lowercased()
        return ["warm", "cool", "stretch", "mobility", "transition", "wind down"].contains { n.contains($0) }
    }
}

public struct WorkoutSheet: Codable, Equatable, Sendable, Identifiable {
    public enum Origin: String, Codable, Sendable { case made, copied }

    public var id: UUID
    public var title: String
    public var day: String
    public var minutes: Int
    public var kind: SessionKind
    /// Why it is the way it is today, in a sentence or two.
    public var intro: String
    public var blocks: [SheetBlock]
    public var origin: Origin
    public var madeAt: Date
    public var startedAt: Date?
    public var endedAt: Date?
    /// How hard it felt, 1 to 10.
    public var effort: Int?
    public var notes: String
    /// Another session held the strap when it was started, so this one has no recording of its own.
    public var apart: Bool?
    /// Its place on the calendar, and its entry in the training log.
    public var plannedID: UUID?
    public var logID: UUID?

    public init(id: UUID = UUID(), title: String, day: String, minutes: Int, kind: SessionKind = .strength, intro: String = "", blocks: [SheetBlock],
                origin: Origin = .made, madeAt: Date = Date()) {
        self.id = id; self.title = title; self.day = day; self.minutes = minutes; self.kind = kind; self.intro = intro; self.blocks = blocks
        self.origin = origin; self.madeAt = madeAt; notes = ""
    }

    public static let maxBlocks = 12, maxLines = 120, maxRounds = 20

    public var lines: [SheetLine] { blocks.flatMap(\.lines) }
    public var count: Int { blocks.reduce(0) { $0 + $1.lines.count } }
    public var doneCount: Int { blocks.reduce(0) { $0 + $1.lines.filter(\.isDone).count } }
    public var isUnderWay: Bool { startedAt != nil && endedAt == nil }
    public var isOver: Bool { endedAt != nil }
    /// The next line that is not done yet.
    public var next: SheetLine? { lines.first { !$0.isDone } }

    /// Which minutes of the session a block takes: "05–15 min". Nil unless every block up to it has a length.
    public func window(_ block: UUID) -> String? {
        var from = 0.0
        for b in blocks {
            guard let m = b.minutes, m > 0 else { return nil }
            if b.id == block { return String(format: "%02d–%02d min", LNum.int(from.rounded()), LNum.int((from + m).rounded())) }
            from += m
        }
        return nil
    }

    private func place(_ line: UUID) -> (Int, Int)? {
        for (i, b) in blocks.enumerated() { if let j = b.lines.firstIndex(where: { $0.id == line }) { return (i, j) } }
        return nil
    }

    public mutating func fill(_ line: UUID, _ box: SheetBox, _ value: Double?) {
        guard let (i, j) = place(line) else { return }
        box.set(value, in: &blocks[i].lines[j].did)
        blocks[i].lines[j].assumed.removeAll { $0 == box }
    }

    /// Ticks a line off. A box left empty takes the figure that was asked for, when there was one: done is
    /// done as written. A later round that asked for the same load then asks for the one just lifted.
    public mutating func finish(_ line: UUID) {
        guard let (i, j) = place(line), !blocks[i].lines[j].isDone else { return }
        var l = blocks[i].lines[j]
        for box in l.boxes where box.value(in: l.did) == nil {
            guard let v = box.value(in: l.asked) else { continue }
            box.set(v, in: &l.did)
            l.assumed.append(box)
        }
        l.isDone = true
        blocks[i].lines[j] = l
        guard let kg = l.did.kg, kg != l.asked.kg else { return }
        for k in blocks[i].lines.indices where k > j {
            let later = blocks[i].lines[k]
            guard !later.isDone, later.name == l.name, later.asked.kg == l.asked.kg, later.did.kg == nil else { continue }
            blocks[i].lines[k].asked.kg = kg
        }
    }

    /// Takes the tick back, and with it the figures that were only assumed.
    public mutating func reopen(_ line: UUID) {
        guard let (i, j) = place(line) else { return }
        for box in blocks[i].lines[j].assumed { box.set(nil, in: &blocks[i].lines[j].did) }
        blocks[i].lines[j].assumed = []
        blocks[i].lines[j].isDone = false
    }

    // MARK: What it becomes

    /// The sheet as an entry in the training log: every line that was done and says how much, grouped by
    /// movement. Warm-ups and cool-downs are left out unless something was lifted in them.
    public func log() -> LiftSession? {
        var made: [LiftExercise] = []
        for b in blocks {
            for l in b.lines where l.isDone {
                if b.isEasing, (l.did.kg ?? 0) <= 0 { continue }
                let set = LiftSet(reps: l.did.reps ?? 0, kg: l.did.kg ?? 0, done: true, meters: l.did.meters, seconds: l.did.seconds, calories: l.did.calories)
                guard set.hasContent else { continue }
                let name = ExerciseLibrary.filedName(l.name)
                if let i = made.firstIndex(where: { $0.name == name }) { made[i].sets.append(set) } else {
                    let how = [l.perHand ? "kg per hand" : nil, l.perSide ? "each side" : nil].compactMap { $0 }.joined(separator: ", ")
                    made.append(LiftExercise(name: name, sets: [set], note: how.isEmpty ? nil : how))
                }
            }
        }
        guard !made.isEmpty else { return nil }
        let said = [effort.map { "Effort \($0) out of 10." }, notes.trimmingCharacters(in: .whitespacesAndNewlines)].compactMap { $0 }.filter { !$0.isEmpty }
        return LiftSession(id: logID ?? UUID(), start: startedAt ?? madeAt, end: endedAt, title: title, exercises: made, note: said.joined(separator: " "), kind: kind, source: "live")
    }

    /// The sheet as plain text, to send to someone.
    public func text(calendar: Calendar = LDate.calendar) -> String {
        var out = ["\(title), \(day)", "\(doneCount) of \(count) done" + (effort.map { ", effort \($0) out of 10" } ?? "")]
        for b in blocks where b.lines.contains(where: \.isDone) {
            out.append("")
            out.append(b.name)
            for l in b.lines where l.isDone {
                let did = l.didText
                out.append("- " + l.name + (l.rounds > 1 ? " (round \(l.round))" : "") + (did.isEmpty ? "" : ": " + did))
            }
        }
        let n = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        if !n.isEmpty { out += ["", n] }
        return out.joined(separator: "\n")
    }

    /// What is planned, in a few lines, for the calendar.
    public var outline: String {
        blocks.map { b in
            var names: [String] = []
            for l in b.lines where !names.contains(l.name) { names.append(l.name) }
            return b.name + ": " + names.joined(separator: ", ")
        }.joined(separator: "\n")
    }
}

// MARK: - Next time

/// What to lift the next time a movement comes up, read from what was asked and what was done.
public struct NextLoad: Equatable, Sendable, Identifiable {
    public var id: String { name }
    public var name: String
    public var from: Double, to: Double
    public var reps: Int
    public var perHand: Bool
    public var why: String
}

public extension WorkoutSheet {
    /// A movement whose every set was done in full, at an effort that left something over, goes up by the
    /// smallest step there is. One that fell short stays where it is, and one that took everything does too.
    func nextLoads() -> [NextLoad] {
        var order: [String] = [], sets: [String: [SheetLine]] = [:]
        for l in lines where l.isDone && (l.did.kg ?? 0) > 0 && (l.did.reps ?? 0) > 0 {
            if sets[l.name] == nil { order.append(l.name) }
            sets[l.name, default: []].append(l)
        }
        return order.compactMap { name in
            guard let all = sets[name], let top = all.compactMap(\.did.kg).max() else { return nil }
            // The sets at the heaviest load are the ones that count; the lighter ones led up to it.
            let work = all.filter { $0.did.kg == top }
            guard let reps = work.compactMap(\.did.reps).min() else { return nil }
            let hand = work[0].perHand
            let full = work.allSatisfy { l in l.asked.reps.map { (l.did.reps ?? 0) >= $0 } ?? true }
            let planned = lines.filter { $0.name == name }, all_ = planned.allSatisfy(\.isDone)
            let step = hand ? (top <= 5 ? 1.0 : 2.0) : (top < 20 ? 1.0 : 2.5)
            if !full { return NextLoad(name: name, from: top, to: top, reps: work.compactMap(\.asked.reps).max() ?? reps, perHand: hand, why: "Some reps were left. Same weight, all the reps.") }
            if !all_ { return NextLoad(name: name, from: top, to: top, reps: reps, perHand: hand, why: "Not every set was done. Same weight, every set.") }
            if let effort, effort >= 9 { return NextLoad(name: name, from: top, to: top, reps: reps, perHand: hand, why: "It took nearly everything. Same weight until it feels easier.") }
            return NextLoad(name: name, from: top, to: top + step, reps: reps, perHand: hand,
                            why: effort == nil ? "Every rep done. Go up if it left two good reps." : "Every rep done, with something left.")
        }
    }
}

// MARK: - Having one made

public enum SheetWriting {
    public static let toolName = "submit_workout"

    static let fields: [String: JSONValue] = {
        let line = AISchema.object([
            "name": AISchema.string("The movement only, no numbers: \"Back squat\", \"Hammer curl\", \"Row\". Use the name from Luma's list when it is one of them."),
            "reps": AISchema.integer("Reps of this set. Leave out when it is done for time or distance."),
            "kg": AISchema.number("Load in kg: the whole bar for a barbell, one dumbbell for dumbbells. Only from the athlete's own log or words. 0 for a movement done without load that could take one."),
            "load_range": AISchema.string("Where no load is known: a modest range to start from, as \"4–6 kg\"."),
            "seconds": AISchema.number("Length in seconds, for holds, carries and machines."),
            "meters": AISchema.number("Distance in metres."),
            "per_hand": AISchema.boolean("True when the load is for each hand."),
            "per_side": AISchema.boolean("True when the reps or seconds are for each side."),
            "counts_calories": AISchema.boolean("True for a rower, bike, ski or treadmill, so calories can be noted."),
            "rest_s": AISchema.number("Rest after this set in seconds. Leave out for none."),
            "cue": AISchema.string("How to do it, at most 12 plain words. Leave out when nothing needs saying."),
        ], required: ["name"])
        let block = AISchema.object([
            "name": AISchema.string("What the part is called: \"Warm-up\", \"Back squats\", \"Steady cardio\"."),
            "minutes": AISchema.number("How long the part takes."),
            "note": AISchema.string("One or two short sentences on how to run it: rest, effort, kit to fetch."),
            "rounds": AISchema.integer("How often the lines are repeated. 1 when they are not."),
            "lines": AISchema.array("The lines of one round, in order. Every set is its own line, unless rounds repeat it.", items: line),
        ], required: ["name", "rounds", "lines"])
        return [
            "title": AISchema.string("Two to four words: \"Strength + cardio\"."),
            "kind": AISchema.string("What kind of session it is", enum: SessionKind.allCases.filter { $0 != .rest }.map { $0.rawValue }),
            "minutes": AISchema.integer("How long all of it takes."),
            "intro": AISchema.string("One or two sentences: why it is like this today, and what to watch for."),
            "blocks": AISchema.array("The parts in the order they are done.", items: block),
        ]
    }()

    public static func tool() -> AITool {
        AITool(name: toolName, description: "Hand over the workout as parts and lines, so the athlete can tick each line off and write in what was lifted.",
               properties: fields, required: ["title", "kind", "minutes", "blocks"])
    }

    /// The coach's own tool for it, in a conversation.
    static func coachTool() -> AITool {
        var all = fields
        all["date"] = AISchema.string("Day it is for as YYYY-MM-DD. Leave out for today.")
        return AITool(name: "make_workout", description: "Make one workout the athlete can open and fill in set by set in the gym. Use it when they ask for a workout to do. It is put on the calendar for its day, so do not also call plan_sessions for it. Read get_overview, get_strength_log and get_schedule first. \(rules)",
                      properties: all, required: ["title", "kind", "minutes", "blocks"])
    }

    static let rules = """
    Parts include a warm-up and a cool-down, and their minutes add up to the time there is, rest counted in. \
    Loads come from the athlete's own log: the whole bar for a barbell, one dumbbell for dumbbells with per_hand true. Go up from the last time by the smallest step (2.5 kg on a bar, 1 to 2 kg a dumbbell) only if every rep was done then. \
    Where the log has no load for a movement, give no kg: give load_range, modest. \
    Leave about two good reps in reserve unless asked for more. \
    Muscles worked hard in the last two days get light work or none. After poor sleep or a recovery under 34, make it easier and say so in the intro. \
    Never load a part of the body the athlete says hurts. Work around it, and say once to have it looked at if it does not settle.
    """

    /// For a workout made to order.
    public static func system(world w: CoachWorld, calendar: Calendar = LDate.calendar) -> String {
        """
        You are the coach inside Luma, a training app. Write one workout for one athlete and hand it over by calling \(toolName) exactly once. Write no prose.

        - \(rules)
        - Use only the kit that is said to be there.
        - Every set is its own line, or use rounds to repeat a group of lines. Keep it to what fits: about 12 to 30 lines once rounds are written out.
        - Plain words. No slang, no exclamation marks, no emoji.
        - Movement names come from this list when they are on it, otherwise the common name: \(ExerciseLibrary.names.joined(separator: ", ")).

        What is known about the athlete
        \(facts(w, calendar: calendar))
        """
    }

    /// For a workout that already exists, in a picture or in words.
    public static let copySystem = """
    You copy a workout that is shown in pictures or written out, so that an app can show it with boxes to fill in. Call \(toolName) exactly once. Write no prose unless nothing can be read, in which case say in one sentence what is missing.

    - Copy what is there: parts, minutes, rounds, movements, reps, times and loads. Add nothing and change nothing.
    - Several pictures usually show one workout, scrolled: put it back in order, by the minutes or the rounds shown, and count a line once that is on two pictures.
    - Lines marked R1, R2 or "Round 1 / 3" are rounds: give the lines of one round and the number of rounds. Where the rounds differ, write them out as lines instead and give 1.
    - A single load goes in kg. A range such as "2–3 kg" goes in load_range. Dumbbell loads "each" or "per hand" have per_hand true.
    - What was ticked or filled in already is not copied. Buttons, clocks, batteries and other parts of a screen are not part of the workout.
    """

    /// The workout as it stands, for a change to it.
    public static func current(_ s: WorkoutSheet) -> String {
        var out = ["The workout now: \(s.title), \(s.minutes) minutes, kind \(s.kind.rawValue). \(s.intro)"]
        for b in s.blocks {
            out.append("\(b.name)" + (b.minutes.map { " (\(SheetBox.plain($0)) min)" } ?? "") + (b.note.isEmpty ? "" : ": " + b.note))
            for l in b.lines { out.append("  - \(l.name)" + (l.rounds > 1 ? " round \(l.round) of \(l.rounds)" : "") + ": \(l.askedText)" + (l.cue.isEmpty ? "" : ". \(l.cue)")) }
        }
        return out.joined(separator: "\n")
    }

    /// What the coach may know when it writes: who they are, what they lifted lately, how they are today.
    static func facts(_ w: CoachWorld, calendar: Calendar) -> String {
        let p = w.profile
        var out = ["- \(p.sex == .male ? "Man" : "Woman"), \(p.age(on: w.now, calendar: calendar)) years, \(SheetBox.plain(p.weightKg)) kg."]
        if !p.goals.isEmpty { out.append("- Goals in their words: \(p.goals)") }
        for n in w.notes.suffix(20) { out.append("- Asked to remember: \(n)") }
        guard w.shareHealth else {
            out.append("- They have not shared their health data or training log. Give load ranges, and say in the intro that sharing in Coach settings would let the loads come from their log.")
            return out.joined(separator: "\n")
        }
        out.append("- Today is \(CoachTools.weekdayName(w.today, calendar)) \(w.today).")
        let recent = w.lifts.filter { LDate.daysBetween($0.day, w.today, calendar: calendar) <= 28 }.sorted { $0.start > $1.start }.prefix(10)
        for s in recent {
            out.append("- Logged \(s.day), \(s.title): " + s.exercises.map { "\($0.name) \($0.setsText)" + ($0.note.map { " (\($0))" } ?? "") }.joined(separator: "; ") + (s.note.isEmpty ? "" : ". \(s.note)"))
        }
        if recent.isEmpty { out.append("- No lifts logged in the last four weeks.") }
        // Movements last done longer ago still say what was on the bar.
        let seen = Set(recent.flatMap { $0.exercises.map(\.name) })
        let older = LiftMath.records(w.lifts, bodyKg: p.weightKg).filter { !seen.contains($0.key) }.sorted { $0.value.day > $1.value.day }.prefix(12)
        for (name, best) in older { out.append("- \(name): estimated one-rep max \(LNum.int(best.e1RM.rounded())) kg, on \(best.day).") }
        for name in ["get_overview", "get_schedule", "get_checkins"] {
            let from = LDate.adding(-3, to: w.today, calendar: calendar), to = name == "get_schedule" ? LDate.adding(2, to: w.today, calendar: calendar) : w.today
            if let r = CoachTools.read(name, input: ["start_date": .string(from), "end_date": .string(to)], world: w, calendar: calendar) { out.append("- \(name.dropFirst(4)): \(r.text.prefix(6000))") }
        }
        return out.joined(separator: "\n")
    }

    /// The workout a tool call describes, with its rounds written out, or nil when nothing usable came back.
    public static func sheet(from input: JSONValue, day: String, origin: WorkoutSheet.Origin, now: Date = Date()) -> WorkoutSheet? {
        func words(_ v: JSONValue?, _ most: Int) -> String { String((v?.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines).prefix(most)) }
        func figure(_ v: JSONValue?, _ range: ClosedRange<Double>) -> Double? { v?.number.flatMap { $0.isFinite && range.contains($0) ? $0 : nil } }
        var blocks: [SheetBlock] = [], total = 0
        for raw in (input["blocks"]?.array ?? []).prefix(WorkoutSheet.maxBlocks) {
            var once: [SheetLine] = []
            for l in (raw["lines"]?.array ?? []).prefix(40) {
                let name = words(l["name"], 80)
                guard !name.isEmpty else { continue }
                let hint = words(l["load_range"], 24)
                let kg = figure(l["kg"], 0...1000)
                once.append(SheetLine(name: ExerciseLibrary.display(name),
                                      asked: SheetFigures(kg: kg, reps: figure(l["reps"], 1...1000).map { LNum.int($0) }, seconds: figure(l["seconds"], 1...14_400), meters: figure(l["meters"], 1...100_000)),
                                      loadHint: kg == nil && !hint.isEmpty ? hint : nil, cue: words(l["cue"], 160), perHand: l["per_hand"]?.bool ?? false, perSide: l["per_side"]?.bool ?? false,
                                      countsCalories: l["counts_calories"]?.bool ?? false, restS: figure(l["rest_s"], 0...1800) ?? 0))
            }
            guard !once.isEmpty else { continue }
            let rounds = min(WorkoutSheet.maxRounds, max(1, raw["rounds"]?.int ?? 1))
            var lines: [SheetLine] = []
            for r in 1...rounds {
                for l in once {
                    guard total < WorkoutSheet.maxLines else { break }
                    var copy = l
                    copy.id = UUID(); copy.round = r; copy.rounds = rounds
                    lines.append(copy)
                    total += 1
                }
            }
            guard !lines.isEmpty else { break }
            let name = words(raw["name"], 60)
            blocks.append(SheetBlock(name: name.isEmpty ? "Part \(blocks.count + 1)" : name, note: words(raw["note"], 400), minutes: figure(raw["minutes"], 0.5...300), lines: lines))
        }
        guard !blocks.isEmpty else { return nil }
        let summed = blocks.compactMap(\.minutes).reduce(0, +), title = words(input["title"], 60)
        let minutes = figure(input["minutes"], 1...600) ?? (summed > 0 ? summed : 45)
        let kind = input["kind"]?.string.flatMap { SessionKind(rawValue: $0) } ?? .strength
        return WorkoutSheet(title: title.isEmpty ? "Workout" : title, day: day, minutes: LNum.int(minutes.rounded()), kind: kind == .rest ? .strength : kind, intro: words(input["intro"], 600),
                            blocks: blocks, origin: origin, madeAt: now)
    }
}

public extension CoachTools {
    /// A day as it is put to the coach: "today, Friday 2027-01-01".
    static func dayInWords(_ day: String, today: String, calendar: Calendar = LDate.calendar) -> String {
        let n = LDate.daysBetween(today, day, calendar: calendar), named = "\(weekdayName(day, calendar)) \(day)"
        return n == 0 ? "today, \(named)" : n == 1 ? "tomorrow, \(named)" : named
    }
}
