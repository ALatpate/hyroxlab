import XCTest
@testable import LumaCore

/// Workouts made for the athlete: what is read from the coach, what a tick does, and what is kept.
final class WorkoutSheetTests: XCTestCase {
    /// A workout as the coach hands one over.
    private let input: JSONValue = [
        "title": "Strength + cardio", "kind": "strength", "minutes": 45, "intro": "Legs are fresh. Keep two reps in hand.",
        "blocks": [
            ["name": "Warm-up", "minutes": 5, "rounds": 1, "lines": [
                ["name": "Easy walk", "seconds": 180],
                ["name": "Wall slides and hip circles", "cue": "8 slides, then 5 circles each way"],
            ]],
            ["name": "Back squats", "minutes": 10, "rounds": 3, "note": "Rest two minutes.", "lines": [
                ["name": "Back squat", "reps": 8, "kg": 50, "rest_s": 120],
            ]],
            ["name": "Dumbbells", "minutes": 15, "rounds": 2, "lines": [
                ["name": "Hammer curl", "reps": 10, "load_range": "4–6 kg", "per_hand": true, "cue": "Keep elbows still"],
                ["name": "Suitcase carry", "seconds": 20, "load_range": "6–8 kg", "per_side": true],
            ]],
            ["name": "Steady cardio", "minutes": 15, "rounds": 1, "lines": [["name": "Row", "seconds": 300, "counts_calories": true], ["name": ""]]],
        ],
    ]
    private func made() throws -> WorkoutSheet { try XCTUnwrap(SheetWriting.sheet(from: input, day: "2027-01-02", origin: .made)) }

    func testWhatTheCoachWritesBecomesLinesWithTheRightBoxes() throws {
        let s = try made()
        XCTAssertEqual(s.count, 2 + 3 + 4 + 1)
        XCTAssertEqual(s.blocks.map { s.window($0.id) }, ["00–05 min", "05–15 min", "15–30 min", "30–45 min"])
        XCTAssertEqual(s.blocks[0].lines[0].boxes, [.minutes])
        XCTAssertEqual(s.blocks[0].lines[1].boxes, [], "a stretch is only done")
        XCTAssertEqual(s.blocks[1].lines.map(\.round), [1, 2, 3])
        XCTAssertEqual(s.blocks[1].lines[0].boxes, [.kg, .reps])
        XCTAssertEqual(s.blocks[1].lines[0].askedText, "8 reps · 50 kg")
        let curl = s.blocks[2].lines[0], carry = s.blocks[2].lines[1]
        XCTAssertEqual(curl.askedText, "10 reps · 4–6 kg each hand")
        XCTAssertEqual(curl.ghost(.kg), "4–6"); XCTAssertEqual(curl.ghost(.reps), "10")
        XCTAssertEqual([curl.label(.kg), curl.label(.reps)], ["kg / hand", "reps"])
        XCTAssertEqual(carry.boxes, [.kg, .seconds]); XCTAssertEqual(carry.label(.seconds), "sec / side")
        XCTAssertEqual(s.blocks[3].lines[0].boxes, [.minutes, .calories])
        XCTAssertEqual(Set(s.lines.map(\.id)).count, s.count, "every line can be told apart")
        let back = try JSONDecoder().decode(WorkoutSheet.self, from: JSONEncoder().encode(s))
        XCTAssertEqual(back, s)
        XCTAssertNil(SheetWriting.sheet(from: ["title": "Nothing", "blocks": []], day: "2027-01-02", origin: .made))
        XCTAssertNil(SheetWriting.sheet(from: "words", day: "2027-01-02", origin: .made))
    }

    func testDoneMeansAsWrittenUnlessSomethingElseWasTyped() throws {
        var s = try made()
        let squats = s.blocks[1].lines.map(\.id), curls = s.blocks[2].lines.filter { $0.name == "Hammer curl" }.map(\.id)
        s.finish(squats[0])
        XCTAssertEqual(s.blocks[1].lines[0].did, SheetFigures(kg: 50, reps: 8))
        XCTAssertEqual(s.doneCount, 1); XCTAssertEqual(s.next?.name, "Easy walk")
        s.reopen(squats[0])
        XCTAssertTrue(s.blocks[1].lines[0].did.isEmpty, "a tick taken back takes what it assumed with it")
        // A typed load stays, and the rounds to come ask for it.
        s.fill(squats[0], .kg, 55); s.finish(squats[0])
        XCTAssertEqual(s.blocks[1].lines[0].did, SheetFigures(kg: 55, reps: 8))
        XCTAssertEqual(s.blocks[1].lines.map(\.asked.kg), [50, 55, 55])
        s.reopen(squats[0])
        XCTAssertEqual(s.blocks[1].lines[0].did, SheetFigures(kg: 55))
        // A range is not a figure: nobody knows what was lifted until it is typed.
        s.finish(curls[0])
        XCTAssertNil(s.blocks[2].lines[0].did.kg); XCTAssertEqual(s.blocks[2].lines[0].did.reps, 10)
        s.reopen(curls[0]); s.fill(curls[0], .kg, 5); s.finish(curls[0]); s.finish(curls[1])
        XCTAssertEqual(s.blocks[2].lines[2].did.kg, 5)
        XCTAssertEqual(s.blocks[2].lines[3].asked.kg, nil, "only the same movement")
    }

    func testItBecomesAnEntryInTheTrainingLog() throws {
        var s = try made()
        XCTAssertNil(s.log(), "nothing done, nothing to keep")
        s.startedAt = Date(timeIntervalSince1970: 1_800_000_000); s.endedAt = s.startedAt?.addingTimeInterval(2700)
        for l in s.lines where l.name != "Suitcase carry" { s.finish(l.id) }
        s.fill(s.blocks[3].lines[0].id, .calories, 41)
        s.effort = 7; s.notes = " Felt good "
        let log = try XCTUnwrap(s.log())
        XCTAssertEqual(log.exercises.map(\.name).first, "Back squat")
        XCTAssertFalse(log.exercises.contains { $0.name == "Easy walk" }, "a warm-up is not work")
        XCTAssertFalse(log.exercises.contains { $0.name.contains("carry") }, "nor is what was left out")
        XCTAssertEqual(log.exercises[0].setsText, "3 × 8 × 50 kg")
        XCTAssertEqual(log.volumeKg, 1200)
        XCTAssertEqual(log.exercises.last?.sets.first?.calories, 41)
        XCTAssertEqual(log.minutes, 45)
        XCTAssertEqual(log.note, "Effort 7 out of 10. Felt good")
        XCTAssertTrue(s.text().contains("- Back squat (round 2): 8 reps · 50 kg"))
        XCTAssertTrue(s.text().contains("8 of 10 done, effort 7 out of 10"))
    }

    func testNextTimeGoesUpOnlyWhenEveryRepWasThere() throws {
        var s = try made()
        let squats = s.blocks[1].lines.map(\.id)
        s.finish(squats[0]); s.finish(squats[1])
        XCTAssertEqual(s.nextLoads().first?.to, 50, "two sets of three")
        s.finish(squats[2])
        XCTAssertEqual(s.nextLoads().first?.to, 52.5)
        s.effort = 7
        XCTAssertEqual(s.nextLoads().first?.to, 52.5)
        s.effort = 9
        XCTAssertEqual(s.nextLoads().first?.to, 50, "it took everything")
        s.effort = 6; s.fill(squats[2], .reps, 5)
        let held = try XCTUnwrap(s.nextLoads().first)
        XCTAssertEqual(held.to, 50); XCTAssertEqual(held.reps, 8)
        for l in s.blocks[2].lines where l.name == "Hammer curl" { s.fill(l.id, .kg, 6); s.finish(l.id) }
        let curl = try XCTUnwrap(s.nextLoads().first { $0.name == "Hammer curl" })
        XCTAssertEqual(curl.to, 8); XCTAssertTrue(curl.perHand)
    }

    func testBoxesReadWhatIsTyped() {
        XCTAssertEqual(SheetBox.kg.read("52,5"), 52.5); XCTAssertEqual(SheetBox.kg.read("0"), 0)
        XCTAssertEqual(SheetBox.minutes.read("5"), 300); XCTAssertEqual(SheetBox.minutes.read("4:30"), 270)
        XCTAssertEqual(SheetBox.seconds.read("45"), 45); XCTAssertEqual(SheetBox.seconds.read("1:10"), 70)
        XCTAssertEqual(SheetBox.reps.read("12"), 12)
        for box in SheetBox.allCases { for bad in ["", " ", "abc", "-4", "nan", "1e99"] { XCTAssertNil(box.read(bad), "\(box) \(bad)") } }
        XCTAssertEqual(SheetBox.minutes.text(300), "5"); XCTAssertEqual(SheetBox.minutes.text(270), "4:30")
        XCTAssertEqual(SheetBox.kg.text(52.5), "52.5"); XCTAssertEqual(SheetBox.kg.text(1.25), "1.25"); XCTAssertEqual(SheetBox.kg.text(.nan), "")
    }

    func testNonsenseFromTheCoachIsHeldInBounds() throws {
        let line: JSONValue = ["name": "Squat", "reps": 1e12, "kg": -5, "seconds": 0]
        let wild: JSONValue = ["title": "", "minutes": 1e30, "blocks": .array((0..<40).map { _ -> JSONValue in ["name": "", "rounds": 9999, "minutes": -3, "lines": .array(Array(repeating: line, count: 60))] })]
        let s = try XCTUnwrap(SheetWriting.sheet(from: wild, day: "2027-01-02", origin: .copied))
        XCTAssertLessThanOrEqual(s.count, WorkoutSheet.maxLines)
        XCTAssertTrue(s.lines.allSatisfy { $0.asked.isEmpty })
        XCTAssertEqual(s.title, "Workout"); XCTAssertEqual(s.minutes, 45)
        XCTAssertNil(s.window(s.blocks[0].id))
    }

    func testTheCoachIsToldTheLogOnlyWhenItIsShared() {
        let now = Date(timeIntervalSince1970: 1_798_800_000), today = LDate.key(now)
        func world(_ share: Bool) -> CoachWorld {
            let a = LumaAnalysis.build(days: [], sleeps: [], workouts: [], profile: LProfile(), planned: [], today: today, now: now)
            let lift = LiftSession(start: now.addingTimeInterval(-86_400), title: "Lower body", exercises: [LiftExercise(name: "Back squat", sets: [LiftSet(reps: 8, kg: 50, done: true)])], kind: .strength)
            return CoachWorld(today: today, now: now, profile: LProfile(), days: [], workouts: [], analysis: a, planned: [], routine: [], fuel: [], supplements: [], checkIns: [], lifts: [lift],
                              sessions: [], benchmarks: Benchmarks(), personalBests: [], notes: ["Left knee gets sore."], shareHealth: share)
        }
        XCTAssertTrue(SheetWriting.system(world: world(true)).contains("Back squat 8 × 50 kg"))
        XCTAssertFalse(SheetWriting.system(world: world(false)).contains("8 × 50 kg"))
        XCTAssertTrue(SheetWriting.system(world: world(false)).contains("Left knee gets sore."))
        guard case .success(.makeWorkout(let s))? = CoachTools.command("make_workout", input: input, world: world(true)) else { return XCTFail("the coach's tool makes a sheet") }
        XCTAssertEqual(s.day, today); XCTAssertEqual(s.count, 10)
        guard case .failure? = CoachTools.command("make_workout", input: ["title": "x"], world: world(true)) else { return XCTFail("nothing in it") }
    }
}
