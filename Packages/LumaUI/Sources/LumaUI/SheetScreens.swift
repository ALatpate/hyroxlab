import SwiftUI
import LumaCore
import LumaKit

// Workouts made to order: asked for in a few taps, written by the coach from the training log and the day, opened
// from the calendar, filled in set by set with the strap recording alongside, and kept in the training log.

extension LumaEnv {
    func sheet(for p: PlannedSession) -> WorkoutSheet? { sheets.first { $0.plannedID == p.id } }

    /// Keeps a workout, new or changed, with its place on the calendar.
    @discardableResult
    func keep(_ made: WorkoutSheet) -> WorkoutSheet {
        var s = made
        let old = s.plannedID.flatMap { id in planned.first { $0.id == id } }
        let origin: PlannedSession.Origin = s.origin == .made ? .coach : .you
        if old == nil || old?.title != s.title || old?.detail != s.outline || old?.durationMin != s.minutes {
            var p = old ?? PlannedSession(day: s.day, kind: s.kind, title: s.title, origin: origin)
            p.kind = s.kind; p.title = s.title; p.detail = s.outline; p.durationMin = s.minutes
            s.plannedID = p.id
            upsert(p)
        }
        if let i = sheets.firstIndex(where: { $0.id == s.id }) { sheets[i] = s } else { sheets = Array(([s] + sheets).prefix(80)) }
        return s
    }

    /// Takes a workout away, and its place on the calendar with it.
    func forget(_ s: WorkoutSheet) {
        if let p = planned.first(where: { $0.id == s.plannedID }), !s.isOver { remove(p) }
        sheets.removeAll { $0.id == s.id }
    }
}

// MARK: - Asking for one

struct SheetMakerSheet: View {
    @State var day: String
    @EnvironmentObject private var env: LumaEnv
    @EnvironmentObject private var router: LumaRouter
    @Environment(\.dismiss) private var dismiss
    @State private var minutes = 45
    @State private var focus = "Strength + cardio"
    @State private var kit = "Full gym"
    @State private var note = ""
    @State private var photos: [PickedPhoto] = []
    @State private var busy = false
    @State private var error: String?

    static let outside = "Outside"
    private static let times = [20, 30, 45, 60, 75, 90]
    private static let wishes = ["Strength + cardio", "Barbell strength", "Upper body", "Lower body", "Engine", "HYROX", "Core and mobility", "Something easy"]
    private static let kits = ["Full gym", "Dumbbells only", "HYROX kit", "No kit, at home", outside]

    var body: some View {
        LumaSheet(title: photos.isEmpty ? "Make me a workout" : "Copy a workout") {
            if env.coach.hasKey || env.isDemo { form } else {
                LumaCard {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("This needs the coach").font(LumaFont.heading(16)).foregroundStyle(Luma.frost)
                        LumaNote("The coach writes the workout with your own Anthropic key. Connect one and this is ready.")
                        Button("Connect a key") { router.sheet = .coachSetup }.buttonStyle(LumaSecondaryButtonStyle(compact: true))
                    }
                }
            }
        }
        .interactiveDismissDisabled(busy)
    }

    @ViewBuilder
    private var form: some View {
        choice("For", (0..<3).map { LDate.adding($0, to: env.today) }, name: { LumaText.dayTitle($0, today: env.today) }, $day)
        if photos.isEmpty {
            choice("Time", Self.times, name: { "\($0) min" }, $minutes)
            choice("What", Self.wishes, name: { $0 }, $focus)
            choice("Where", Self.kits, name: { $0 }, $kit)
            LumaField(title: "Anything else? “Knee is sore”, “squats first”", text: $note, axis: .vertical)
        } else {
            LumaField(title: "Add detail (optional)", text: $note, axis: .vertical)
        }
        VStack(alignment: .leading, spacing: 8) {
            LumaLabel(photos.isEmpty ? "Already have one? Add pictures of it" : "Pictures of the workout, in any order")
            PhotoStrip(photos: $photos, limit: 8, size: 64)
        }
        if let error { Text(error).font(LumaFont.body(13.5)).foregroundStyle(Luma.coral).fixedSize(horizontal: false, vertical: true) }
        Button { Task { await make() } } label: {
            if busy { HStack(spacing: 10) { ProgressView().tint(Luma.ink); Text(photos.isEmpty ? "Writing it. About a minute." : "Copying it. About a minute.") } }
            else { Label(photos.isEmpty ? "Make it" : "Copy it in", systemImage: "sparkles") }
        }
        .buttonStyle(LumaPrimaryButtonStyle())
        .disabled(busy)
        LumaNote(env.profile.shareHealthWithCoach ? "The coach looks at your training log, sleep and recovery first, so the weights start from what you really lifted."
                 : "Turn on sharing in Settings and the coach can start from the weights you really lifted. Without it, it gives ranges.")
    }

    private func choice<V: Hashable>(_ title: String, _ all: [V], name: @escaping (V) -> String, _ value: Binding<V>) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            LumaLabel(title)
            ScrollView(.horizontal) {
                HStack(spacing: 6) { ForEach(all, id: \.self) { v in LumaChip(title: name(v), isOn: value.wrappedValue == v) { value.wrappedValue = v } } }
            }
            .scrollIndicators(.hidden)
        }
        .disabled(busy)
    }

    private func make() async {
        guard !busy else { return }
        busy = true; error = nil
        defer { busy = false }
        do {
            let made = photos.isEmpty ? try await env.coach.makeSheet(day: day, minutes: minutes, focus: focus, kit: kit, note: note)
                                      : try await env.coach.copySheet(text: note, photos: photos.map(\.data), day: day)
            let kept = env.keep(made)
            LumaHaptics.success()
            dismiss()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { router.cover = .sheet(kept.id) }
        } catch {
            self.error = (error as? LocalizedError)?.errorDescription ?? "That did not work. Check the connection and try again."
        }
    }
}

// MARK: - Doing it

/// A workout under way. What is filled in lives here and is kept each time something is ticked, so that leaving
/// the screen, or the app, loses nothing.
@MainActor
final class SheetController: ObservableObject {
    @Published private(set) var sheet: WorkoutSheet
    @Published private(set) var now = Date()
    @Published private(set) var restUntil: Date?
    /// What the strap layer stored of it.
    @Published private(set) var stored: LWorkout?
    var isApart: Bool { sheet.apart ?? false }
    private var isListening = false
    private unowned let env: LumaEnv
    private var timer: Timer?

    init(env: LumaEnv, sheet: WorkoutSheet) { self.env = env; self.sheet = sheet }

    var elapsed: Double { sheet.startedAt.map { (sheet.endedAt ?? now).timeIntervalSince($0) } ?? 0 }
    var rest: Double? { restUntil.map { $0.timeIntervalSince(now) }.flatMap { $0 > 0 ? $0 : nil } }

    private var sport: String {
        switch sheet.kind.sport {
        case .strength: return "Strength"
        case .hyrox: return "HYROX"
        case .run: return "Running"
        case .mobility: return "Mobility"
        default: return "Conditioning"
        }
    }

    func appear() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in Task { @MainActor [weak self] in self?.tick() } }
        if sheet.isUnderWay { listen() }
        if let id = sheet.logID, sheet.isOver, stored == nil, env.lifts.contains(where: { $0.id == id }), let from = sheet.startedAt?.timeIntervalSince1970 {
            stored = env.workouts.first { abs($0.start - from) < 180 }
        }
    }

    func leave() {
        timer?.invalidate(); timer = nil
        deafen()
        save()
    }

    func save() { if env.sheets.contains(where: { $0.id == sheet.id }) { env.keep(sheet) } }

    private func tick() {
        now = Date()
        if let end = restUntil, end <= now {
            restUntil = nil
            env.device?.cue()
            LumaHaptics.success()
        }
    }

    /// A double-tap on the strap ticks the next set.
    private func listen() {
        guard !isApart else { return }
        isListening = true
        env.recorder?.onStrapDoubleTap = { [weak self] in
            guard let self, let next = self.sheet.next else { return }
            self.toggle(next)
            self.env.device?.cue()
        }
    }

    private func deafen() {
        guard isListening else { return }
        isListening = false
        env.recorder?.onStrapDoubleTap = nil
    }

    func start() {
        guard sheet.startedAt == nil else { return }
        sheet.startedAt = Date(); now = Date()
        if !env.isDemo {
            sheet.apart = !(env.recorder?.start(sport: sport, gps: false) ?? false)
            env.device?.setLiveHeartRate(true)
            env.device?.cue()
        }
        listen()
        save()
    }

    func fill(_ line: SheetLine, _ box: SheetBox, _ value: Double?) { sheet.fill(line.id, box, value) }

    func toggle(_ line: SheetLine) {
        guard !sheet.isOver else { return }
        if line.isDone { sheet.reopen(line.id) } else {
            if sheet.startedAt == nil { start() }
            sheet.finish(line.id)
            restUntil = line.restS >= 5 && sheet.next != nil ? Date().addingTimeInterval(line.restS) : nil
            now = Date()
            LumaHaptics.success()
        }
        save()
    }

    func endRest() { restUntil = nil }
    func setEffort(_ n: Int) { sheet.effort = sheet.effort == n ? nil : n; save() }
    func setNotes(_ s: String) { sheet.notes = s }

    func finish() {
        guard sheet.isUnderWay else { return }
        sheet.endedAt = Date(); restUntil = nil
        if let log = sheet.log() { sheet.logID = log.id; env.save(log) }
        if var p = env.planned.first(where: { $0.id == sheet.plannedID }) { p.status = .done; env.upsert(p) }
        save()
        deafen()
        if !isApart { env.device?.setLiveHeartRate(false) }
        LumaHaptics.success()
        guard !env.isDemo, let from = sheet.startedAt?.timeIntervalSince1970, let to = sheet.endedAt?.timeIntervalSince1970 else { return }
        let title = sheet.title, sport = sport, apart = isApart
        Task {
            if !apart, env.recorder?.isRunning == true {
                if var w = await env.recorder?.finish() {
                    if w.editable { let old = w; w.notes = title; env.saveWorkout(w, replacing: old) }
                    stored = w
                }
            } else if !apart, to - from > 60 {
                // The strap layer lost it, as it does when the phone restarts: the times are known, so it is kept.
                env.saveWorkout(LWorkout(start: from, end: to, sport: sport, source: "manual", notes: title))
            }
            env.reload()
        }
    }

    /// Back to how it was before it was started.
    func startOver() {
        if sheet.isUnderWay, !isApart, !env.isDemo { env.recorder?.discard() }
        deafen()
        if !isApart { env.device?.setLiveHeartRate(false) }
        for l in sheet.lines { sheet.reopen(l.id); for b in SheetBox.allCases { sheet.fill(l.id, b, nil) } }
        sheet.startedAt = nil; restUntil = nil; sheet.apart = nil
        save()
    }

    func replace(with s: WorkoutSheet) { sheet = env.keep(s) }
    func forget() { if sheet.isUnderWay { startOver() }; env.forget(sheet) }
}

struct SheetScreen: View {
    let id: UUID
    @EnvironmentObject private var env: LumaEnv
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        if let s = env.sheets.first(where: { $0.id == id }) { SheetBody(env: env, sheet: s) } else {
            ZStack {
                LumaBackdrop()
                VStack(spacing: 16) {
                    Text("This workout is not here any more.").font(LumaFont.heading(18)).foregroundStyle(Luma.frost)
                    Button("Close") { dismiss() }.buttonStyle(LumaSecondaryButtonStyle(compact: true))
                }
            }
        }
    }
}

private struct SheetBody: View {
    @StateObject private var c: SheetController
    @EnvironmentObject private var env: LumaEnv
    @EnvironmentObject private var router: LumaRouter
    @EnvironmentObject private var live: LumaLive
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @State private var asking: Ask?
    @State private var changing = false
    @State private var change = ""
    @State private var busy = false
    @State private var error: String?

    private enum Ask: String, Identifiable { case finish, again, delete; var id: String { rawValue } }

    init(env: LumaEnv, sheet: WorkoutSheet) { _c = StateObject(wrappedValue: SheetController(env: env, sheet: sheet)) }

    var body: some View {
        let s = c.sheet
        ZStack(alignment: .bottom) {
            LumaBackdrop()
            VStack(spacing: 0) {
                header(s)
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 14) {
                        if !s.intro.isEmpty { Text(s.intro).font(LumaFont.body(15)).foregroundStyle(Luma.mist).fixedSize(horizontal: false, vertical: true) }
                        if c.isApart { LumaNote("Another session is being recorded, so this one is kept without heart rate.") }
                        if !s.isUnderWay, !s.isOver { ChangeCard(open: $changing, text: $change, busy: busy, error: error) { Task { await apply() } } }
                        ForEach(s.blocks) { block in
                            SheetBlockCard(block: block, window: s.window(block.id), next: s.isOver ? nil : s.next?.id, locked: s.isOver, last: last, fill: c.fill, done: c.toggle)
                        }
                        if s.startedAt != nil { LogCard(c: c, ask: { asking = .finish }, coach: askCoach) }
                    }
                    .padding(.horizontal, Luma.gutter).padding(.top, 12).padding(.bottom, s.startedAt == nil ? 120 : 50)
                    .offset(y: -LumaLaunch.scrollOffset)
                }
                .scrollIndicators(.hidden)
                .scrollDismissesKeyboard(.interactively)
                .lumaKeyboardRoom()
            }
            if s.startedAt == nil, !busy {
                Button("Start") { withAnimation(LumaMotion.quick) { c.start() } }.buttonStyle(LumaPrimaryButtonStyle()).padding(.horizontal, Luma.gutter).padding(.bottom, 18)
            }
        }
        .onAppear { c.appear() }
        .onDisappear { c.leave() }
        .onChange(of: phase) { _, p in if p != .active { c.save() } }
        .confirmationDialog(words(asking), isPresented: Binding(get: { asking != nil }, set: { if !$0 { asking = nil } }), titleVisibility: .visible, presenting: asking) { a in
            switch a {
            case .finish: Button("Finish and save") { withAnimation(LumaMotion.quick) { c.finish() } }
            case .again: Button("Clear it and start again", role: .destructive) { c.startOver() }
            case .delete: Button("Delete the workout", role: .destructive) { dismiss(); c.forget() }
            }
            Button("Cancel", role: .cancel) {}
        }
    }

    private func words(_ a: Ask?) -> String {
        switch a {
        case .finish?: return c.sheet.doneCount < c.sheet.count ? "\(c.sheet.count - c.sheet.doneCount) lines are not ticked. Finish anyway?" : "Finish this workout?"
        case .again?: return "Clear everything filled in so far? Nothing is saved."
        case .delete?: return "Delete this workout and take it off the calendar?"
        case nil: return ""
        }
    }

    private func header(_ s: WorkoutSheet) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 12) {
                LumaIconButton(symbol: "chevron.down") { dismiss() }.accessibilityLabel("Close. The workout stays as it is.")
                VStack(alignment: .leading, spacing: 1) {
                    Text("\(LumaText.dayTitle(s.day, today: env.today)) · \(s.minutes) min").font(LumaFont.label(11.5)).foregroundStyle(Luma.mist)
                    Text(s.title).font(LumaFont.title(23)).foregroundStyle(Luma.frost).lineLimit(1).minimumScaleFactor(0.7)
                }
                Spacer(minLength: 4)
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text("\(s.doneCount)").font(LumaFont.numeral(30, .semibold)).foregroundStyle(Luma.volt).contentTransition(.numericText())
                    Text("/ \(s.count)").font(LumaFont.numeral(18, .medium)).foregroundStyle(Luma.mist)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(s.doneCount) of \(s.count) done")
                Menu {
                    if s.startedAt != nil, !s.isOver { Button("Clear and start again", systemImage: "arrow.counterclockwise") { asking = .again } }
                    ShareLink(item: s.text()) { Label("Send the log", systemImage: "square.and.arrow.up") }
                    if !s.isOver { Button("Delete", systemImage: "trash", role: .destructive) { asking = .delete } }
                } label: {
                    Image(systemName: "ellipsis").font(.system(size: 16, weight: .bold)).foregroundStyle(Luma.mist).frame(width: 34, height: 42).contentShape(Rectangle())
                }
                .accessibilityLabel("More")
            }
            LumaBar(value: Double(s.doneCount), total: Double(max(1, s.count)), color: Luma.volt, height: 6)
            if s.startedAt != nil {
                HStack(spacing: 14) {
                    Label(LumaText.duration(c.elapsed), systemImage: s.isOver ? "flag.checkered" : "timer").foregroundStyle(Luma.mist)
                    if !s.isOver, let hr = live.strap.liveHeartRate() { Label("\(hr)", systemImage: "heart.fill").foregroundStyle(Luma.coral) }
                    Spacer()
                    if let rest = c.rest {
                        Button { c.endRest() } label: {
                            Text("Rest \(LumaText.duration(rest.rounded(.up)))").font(LumaFont.numeral(17, .semibold)).foregroundStyle(Luma.ink).contentTransition(.numericText())
                                .padding(.horizontal, 12).padding(.vertical, 4).background(Capsule().fill(Luma.volt))
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint("Ends the rest")
                    } else if !s.isOver, live.strap.secure {
                        Text("Double-tap the strap to tick").font(LumaFont.body(12)).foregroundStyle(Luma.smoke)
                    }
                }
                .font(LumaFont.numeral(17, .semibold))
            }
        }
        .padding(.horizontal, Luma.gutter).padding(.top, 12).padding(.bottom, 10)
        .background(Luma.night.opacity(0.85).ignoresSafeArea(edges: .top))
    }

    /// What was done of a movement the last time it was logged, before today's sheet.
    private func last(_ line: SheetLine) -> String? {
        guard line.round == 1, line.boxes.contains(.kg) else { return nil }
        let name = ExerciseLibrary.filedName(line.name), before = env.lifts.filter { $0.id != c.sheet.logID }
        let sets = LiftMath.lastSets(name, in: before)
        return sets.isEmpty ? nil : "Last time " + LiftExercise(name: name, sets: sets).setsText
    }

    private func apply() async {
        let ask = change.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !ask.isEmpty, !busy else { return }
        busy = true; error = nil
        defer { busy = false }
        do {
            let new = try await env.coach.changeSheet(c.sheet, ask: ask)
            withAnimation(LumaMotion.quick) { c.replace(with: new); changing = false; change = "" }
            LumaHaptics.success()
        } catch { self.error = (error as? LocalizedError)?.errorDescription ?? "That did not work. Try again." }
    }

    private func askCoach() {
        let log = c.sheet.text()
        dismiss()
        router.askCoach("Here is the workout I just did. How did it go next to my last ones, and what should I do next time?\n\n\(log)")
    }
}

/// Changing a workout before it starts, in words.
private struct ChangeCard: View {
    @Binding var open: Bool
    @Binding var text: String
    let busy: Bool
    let error: String?
    let apply: () -> Void

    var body: some View {
        if open {
            LumaCard(padding: 14) {
                VStack(alignment: .leading, spacing: 10) {
                    LumaField(title: "What should change? “Less cardio”, “no bench today”", text: $text, axis: .vertical)
                    if let error { Text(error).font(LumaFont.body(13)).foregroundStyle(Luma.coral).fixedSize(horizontal: false, vertical: true) }
                    HStack(spacing: 10) {
                        Button(action: apply) { if busy { HStack(spacing: 8) { ProgressView().tint(Luma.ink); Text("Changing it") } } else { Text("Change it") } }
                            .buttonStyle(LumaPrimaryButtonStyle(compact: true)).disabled(busy || text.trimmingCharacters(in: .whitespaces).isEmpty)
                        Button("Cancel") { open = false }.buttonStyle(LumaSecondaryButtonStyle(compact: true)).disabled(busy)
                    }
                }
            }
        } else {
            Button { open = true } label: { Label("Change something", systemImage: "wand.and.stars").frame(maxWidth: .infinity) }.buttonStyle(LumaSecondaryButtonStyle(compact: true))
        }
    }
}

private struct SheetBlockCard: View {
    let block: SheetBlock
    let window: String?
    let next: UUID?
    let locked: Bool
    let last: (SheetLine) -> String?
    let fill: (SheetLine, SheetBox, Double?) -> Void
    let done: (SheetLine) -> Void

    var body: some View {
        LumaCard(padding: 16) {
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    if let window { LumaLabel(window, color: Luma.volt) }
                    Text(block.name).font(LumaFont.title(21)).foregroundStyle(Luma.frost).fixedSize(horizontal: false, vertical: true)
                    if !block.note.isEmpty { Text(block.note).font(LumaFont.body(13.5)).foregroundStyle(Luma.mist).fixedSize(horizontal: false, vertical: true) }
                }
                ForEach(Array(block.lines.enumerated()), id: \.element.id) { i, line in
                    if line.rounds > 1, i == 0 || block.lines[i - 1].round != line.round {
                        LumaLabel("Round \(line.round) of \(line.rounds)", color: Luma.smoke).padding(.top, i == 0 ? 0 : 6)
                    }
                    Rectangle().fill(Luma.line).frame(height: 1)
                    SheetLineRow(line: line, isNext: line.id == next, locked: locked, last: last(line), fill: { fill(line, $0, $1) }, done: { done(line) })
                }
            }
        }
    }
}

/// One set: what is asked, the boxes for what was done, and the tick.
private struct SheetLineRow: View {
    let line: SheetLine
    let isNext: Bool
    let locked: Bool
    let last: String?
    let fill: (SheetBox, Double?) -> Void
    let done: () -> Void

    var body: some View {
        let boxes = line.boxes
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(line.name).font(LumaFont.heading(17)).foregroundStyle(line.isDone ? Luma.mist : Luma.frost)
                    if !line.askedText.isEmpty { Text(line.askedText).font(LumaFont.body(14, .medium)).foregroundStyle(line.isDone ? Luma.smoke : Luma.volt) }
                    if !line.isDone {
                        if !line.cue.isEmpty { Text(line.cue).font(LumaFont.body(13)).foregroundStyle(Luma.mist).fixedSize(horizontal: false, vertical: true) }
                        if let last { Text(last).font(LumaFont.body(12.5)).foregroundStyle(Luma.sky) }
                    }
                }
                Spacer(minLength: 0)
                if boxes.isEmpty { tick }
            }
            if !boxes.isEmpty {
                HStack(alignment: .bottom, spacing: 8) {
                    ForEach(boxes) { b in
                        SheetBoxField(box: b, label: line.label(b), name: line.name, ghost: line.ghost(b), value: b.value(in: line.did), isDone: line.isDone, locked: locked) { fill(b, $0) }
                    }
                    tick
                }
            }
        }
        .padding(.leading, isNext ? 10 : 0)
        .overlay(alignment: .leading) { if isNext { Capsule().fill(Luma.volt).frame(width: 3) } }
        .animation(LumaMotion.quick, value: line.isDone)
    }

    private var tick: some View {
        Button {
            UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
            done()
        } label: {
            Group {
                if line.isDone { LumaTick(on: true, size: 26, color: Luma.volt) } else { Text("Done").font(LumaFont.body(15, .semibold)).foregroundStyle(isNext ? Luma.ink : Luma.frost) }
            }
            .frame(width: 74, height: 50)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(line.isDone ? Color.clear : isNext ? Luma.volt : Luma.night.opacity(0.7)))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(line.isDone ? Luma.volt.opacity(0.5) : Luma.line, lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(locked)
        .accessibilityLabel(line.isDone ? "\(line.name), done. Undo" : "\(line.name), done")
    }
}

private struct SheetBoxField: View {
    let box: SheetBox
    let label: String
    let name: String
    let ghost: String
    let value: Double?
    let isDone: Bool
    let locked: Bool
    let set: (Double?) -> Void
    @State private var text = ""
    @FocusState private var typing: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label).font(LumaFont.label(10.5)).foregroundStyle(Luma.smoke)
            TextField("", text: $text, prompt: Text(ghost).foregroundStyle(Luma.smoke))
                .keyboardType(box == .reps || box == .calories || box == .meters || box == .seconds ? .numberPad : .decimalPad)
                .multilineTextAlignment(.center)
                .font(LumaFont.numeral(23, .semibold))
                .foregroundStyle(isDone ? Luma.volt : Luma.frost)
                .focused($typing)
                .disabled(locked)
                .lumaAutofocus(label)
                .frame(maxWidth: .infinity).frame(height: 50)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Luma.night.opacity(0.7)))
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(typing ? Luma.volt : Luma.line, lineWidth: typing ? 1.5 : 1))
                .contentShape(Rectangle())
                .onTapGesture { typing = true }
                .accessibilityLabel("\(name), \(label)")
        }
        .onAppear { text = box.text(value) }
        .onChange(of: value) { _, v in if !typing { text = box.text(v) } }
        .onChange(of: text) { _, new in
            // Only what is typed: a box filled from outside is already known.
            guard typing else { return }
            let v = box.read(new)
            if v != value { set(v) }
        }
        .onChange(of: typing) { _, on in if !on { text = box.text(box.read(text) ?? value) } }
    }
}

/// The end of the sheet: how it felt, what to lift next time, and finishing.
private struct LogCard: View {
    @ObservedObject var c: SheetController
    let ask: () -> Void
    let coach: () -> Void
    @EnvironmentObject private var env: LumaEnv
    @State private var notes = ""

    var body: some View {
        let s = c.sheet, log = s.log(), next = s.nextLoads()
        LumaCard(padding: 16, tint: Luma.volt.opacity(0.25)) {
            VStack(alignment: .leading, spacing: 14) {
                Text(s.isOver ? "Saved to your training log" : "Your log").font(LumaFont.title(21)).foregroundStyle(Luma.frost)
                if s.isOver || (log?.volumeKg ?? 0) > 0 {
                    StatGrid {
                        StatCell(label: "Lifted", value: LFormat.grouped(log?.volumeKg ?? 0), unit: "kg")
                        StatCell(label: "Sets", value: "\(log?.doneSets ?? 0)")
                        if s.isOver { StatCell(label: "Time", value: LumaText.duration(c.elapsed)) }
                        if let hr = c.stored?.avgHR { StatCell(label: "Average heart rate", value: "\(LNum.int(hr.rounded()))", unit: "bpm") }
                        if let strain = c.stored?.strain { StatCell(label: "Strain", value: LScale.text(strain, on21: env.profile.strainOn21)) }
                    }
                }
                VStack(alignment: .leading, spacing: 8) {
                    LumaLabel("How hard was it? 1 is easy, 10 is everything")
                    HStack(spacing: 4) {
                        ForEach(1...10, id: \.self) { n in
                            Button { LumaHaptics.select(); c.setEffort(n) } label: {
                                Text("\(n)").font(LumaFont.numeral(17, .semibold)).foregroundStyle(s.effort == n ? Luma.ink : Luma.frost)
                                    .frame(maxWidth: .infinity).frame(height: 40)
                                    .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(s.effort == n ? Luma.volt : Luma.night.opacity(0.7)))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Effort \(n)")
                        }
                    }
                }
                .allowsHitTesting(!s.isOver)
                if s.isOver { if !s.notes.isEmpty { LumaNote(s.notes) } } else {
                    LumaField(title: "How did it feel?", text: $notes, axis: .vertical).onChange(of: notes) { _, n in c.setNotes(n) }
                }
                if !next.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        LumaLabel("Next time")
                        ForEach(next) { n in
                            VStack(alignment: .leading, spacing: 1) {
                                HStack(alignment: .firstTextBaseline) {
                                    Text(n.name).font(LumaFont.body(15, .semibold)).foregroundStyle(Luma.frost)
                                    Spacer()
                                    Text("\(n.reps) × \(LumaText.kg(n.to)) kg" + (n.perHand ? " a hand" : "")).font(LumaFont.numeral(18, .semibold)).foregroundStyle(n.to > n.from ? Luma.volt : Luma.frost)
                                }
                                Text(n.why).font(LumaFont.body(12.5)).foregroundStyle(Luma.mist)
                            }
                        }
                    }
                }
                if s.isOver {
                    Button(action: coach) { Label("Ask the coach how it went", systemImage: "sparkles").frame(maxWidth: .infinity) }.buttonStyle(LumaPrimaryButtonStyle(compact: true))
                } else {
                    Button("Finish and save", action: ask).buttonStyle(LumaPrimaryButtonStyle()).disabled(s.doneCount == 0)
                }
                ShareLink(item: s.text()) { Label("Send the log", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity) }.buttonStyle(LumaSecondaryButtonStyle(compact: true))
            }
        }
        .onAppear { notes = s.notes }
    }
}

// MARK: - For pictures of the app

extension WorkoutSheet {
    /// A made-up workout, for the gallery.
    static func demo(day: String, underWay: Bool, over: Bool) -> WorkoutSheet {
        func round(_ lines: [SheetLine], _ n: Int) -> [SheetLine] {
            (1...n).flatMap { r in lines.map { l in var c = l; c.id = UUID(); c.round = r; c.rounds = n; return c } }
        }
        var s = WorkoutSheet(title: "Strength + engine", day: day, minutes: 45, kind: .strength, intro: "Recovery is good and your legs had two days off, so squats come first. Keep two good reps in hand.", blocks: [
            SheetBlock(name: "Warm-up", note: "Easy pace. Set up the rack in the last minute.", minutes: 5, lines: [
                SheetLine(name: "Row", asked: SheetFigures(seconds: 180), countsCalories: true),
                SheetLine(name: "Hip circles and air squats", cue: "5 circles each way, then 10 squats"),
            ]),
            SheetBlock(name: "Back squats", note: "Two minutes between sets.", minutes: 14, lines: round([SheetLine(name: "Back squat", asked: SheetFigures(kg: 90, reps: 6), cue: "Same depth every rep", restS: 120)], 3)),
            SheetBlock(name: "Press and pull", note: "One after the other, then a minute off.", minutes: 14, lines: round([
                SheetLine(name: "Dumbbell bench press", asked: SheetFigures(kg: 24, reps: 10), perHand: true),
                SheetLine(name: "Suitcase carry", asked: SheetFigures(seconds: 30), loadHint: "16–20 kg", cue: "Stay tall", perSide: true, restS: 60),
            ], 2)),
            SheetBlock(name: "Bike", note: "A pace you could talk at.", minutes: 12, lines: [SheetLine(name: "BikeErg", asked: SheetFigures(seconds: 600), countsCalories: true), SheetLine(name: "Slow walk and stretches")]),
        ])
        guard underWay || over else { return s }
        s.startedAt = Date().addingTimeInterval(over ? -2660 : -1124)
        for l in s.lines.prefix(over ? 99 : 4) { if l.name == "Row" { s.fill(l.id, .calories, 31) }; if l.name == "BikeErg" { s.fill(l.id, .calories, 92) }; if l.loadHint != nil { s.fill(l.id, .kg, 18) }; s.finish(l.id) }
        if over { s.endedAt = Date(); s.effort = 7; s.notes = "Squats moved well." }
        return s
    }
}
