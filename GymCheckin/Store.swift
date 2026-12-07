import Foundation
import SwiftUI
import UIKit
import UserNotifications

// MARK: - Calendar days

enum DayKind: String, Codable, CaseIterable, Identifiable {
    case strength, tennis, climb, easy, rest
    var id: String { rawValue }

    var title: String {
        switch self {
        case .strength: return "力量"
        case .tennis: return "网球"
        case .climb: return "攀岩"
        case .easy: return "轻松走"
        case .rest: return "休息"
        }
    }

    var color: Color {
        switch self {
        case .strength: return .coral
        case .tennis: return Color(red: 0.36, green: 0.62, blue: 0.20)
        case .climb: return Color(red: 0.42, green: 0.36, blue: 0.80)
        case .easy: return Color(red: 0.20, green: 0.56, blue: 0.78)
        case .rest: return Color(.systemGray3)
        }
    }
}

/// What a calendar day is for. Detailed exercises come from the workout template, plus that day's DayLog changes.
struct DayPlan: Codable, Equatable {
    var kind: DayKind
    var workout: String?        // "A", "B" or "C" on strength days
    var time = ""               // e.g. "8:30"
    var note = ""               // short note shown on the calendar
    var aiNote = ""             // why the coach changed this day

    var title: String {
        if kind == .strength, let w = workout { return "力量 \(w)" }
        return kind.title
    }
}

// MARK: - Logs

/// One logged set: what was actually lifted and how many reps.
struct SetEntry: Codable, Equatable {
    var weight = ""
    var reps = ""
    var done = false
}

/// Changes to one day's exercises made through "调整", an exercise swap or the daily review.
struct DayAdjust: Codable {
    var removed: [String] = []
    var sets: [String: Int] = [:]
    var added: [Exercise] = []
    var note = ""
}

struct FoodEntry: Codable, Identifiable, Equatable {
    var id = UUID()
    var meal = ""               // older entries may carry a meal name
    var text: String
    var kcal: Int?
    var protein: Int?
    var note = ""
    var thumb: Data?            // small photo, if the meal was logged with one
    var photoCount: Int?        // how many photos were sent
}

struct DayLog: Codable {
    var sets: [String: [Bool]] = [:]    // old format, read once and converted
    var entries: [String: [SetEntry]] = [:]
    var pre: [String: Bool] = [:]
    var kg = ""
    var kgTime = ""                     // "HH:mm" when the weight was taken
    var protein = false
    var win = ""
    var minMode = false
    var done = false
    var swaps: [String: Exercise] = [:]
    var adjust = DayAdjust()
    var food: [FoodEntry] = []
    var feeling = ""
    var review = ""
    var timings: [String: [Int]] = [:]  // exercise id → seconds of each timed session
    var startedAt: Date?                // first tick or number entered that day = workout start
    var lastAt: Date?                   // latest tick or number

    init() {}

    // Every field is optional so data saved by older versions keeps loading.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        sets = try c.decodeIfPresent([String: [Bool]].self, forKey: .sets) ?? [:]
        entries = try c.decodeIfPresent([String: [SetEntry]].self, forKey: .entries) ?? [:]
        pre = try c.decodeIfPresent([String: Bool].self, forKey: .pre) ?? [:]
        kg = try c.decodeIfPresent(String.self, forKey: .kg) ?? ""
        kgTime = try c.decodeIfPresent(String.self, forKey: .kgTime) ?? ""
        protein = try c.decodeIfPresent(Bool.self, forKey: .protein) ?? false
        win = try c.decodeIfPresent(String.self, forKey: .win) ?? ""
        minMode = try c.decodeIfPresent(Bool.self, forKey: .minMode) ?? false
        done = try c.decodeIfPresent(Bool.self, forKey: .done) ?? false
        swaps = try c.decodeIfPresent([String: Exercise].self, forKey: .swaps) ?? [:]
        adjust = try c.decodeIfPresent(DayAdjust.self, forKey: .adjust) ?? DayAdjust()
        food = try c.decodeIfPresent([FoodEntry].self, forKey: .food) ?? []
        feeling = try c.decodeIfPresent(String.self, forKey: .feeling) ?? ""
        review = try c.decodeIfPresent(String.self, forKey: .review) ?? ""
        timings = try c.decodeIfPresent([String: [Int]].self, forKey: .timings) ?? [:]
        startedAt = try c.decodeIfPresent(Date.self, forKey: .startedAt)
        lastAt = try c.decodeIfPresent(Date.self, forKey: .lastAt)
        for (id, ticks) in sets where entries[id] == nil {
            entries[id] = ticks.map { SetEntry(done: $0) }
        }
    }

    var kcal: Int { food.compactMap(\.kcal).reduce(0, +) }
    var proteinGrams: Int { food.compactMap(\.protein).reduce(0, +) }
}

/// What the plan is for, and when the coach thinks it will be reached.
struct Goal: Codable, Equatable {
    var kind = "减脂"
    var startWeight = 67.0
    var targetWeight = 60.0
    var startDate = Store.firstDay
    var eta = ""                // coach's estimated finish date, yyyy-MM-dd
    var etaReason = ""
    var etaUpdated = ""         // date of the review that set it
    var kcalOverride: Int?      // set by hand; nil means use the calculated target
    var proteinTarget = 100

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        kind = try c.decodeIfPresent(String.self, forKey: .kind) ?? "减脂"
        startWeight = try c.decodeIfPresent(Double.self, forKey: .startWeight) ?? 67
        targetWeight = try c.decodeIfPresent(Double.self, forKey: .targetWeight) ?? 60
        startDate = try c.decodeIfPresent(String.self, forKey: .startDate) ?? Store.firstDay
        eta = try c.decodeIfPresent(String.self, forKey: .eta) ?? ""
        etaReason = try c.decodeIfPresent(String.self, forKey: .etaReason) ?? ""
        etaUpdated = try c.decodeIfPresent(String.self, forKey: .etaUpdated) ?? ""
        kcalOverride = try c.decodeIfPresent(Int.self, forKey: .kcalOverride)
        proteinTarget = try c.decodeIfPresent(Int.self, forKey: .proteinTarget) ?? 100
    }
}

/// Who the user is: used for the calorie target and by the coach.
struct Profile: Codable, Equatable {
    var sex = "女"
    var birthYear = 1998
    var birthMonth = 5
    var heightCm = 160.0
    var activity = "坐办公室为主"
    var background = ""         // training history, injuries, anything the coach should know

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        sex = try c.decodeIfPresent(String.self, forKey: .sex) ?? "女"
        birthYear = try c.decodeIfPresent(Int.self, forKey: .birthYear) ?? 1998
        birthMonth = try c.decodeIfPresent(Int.self, forKey: .birthMonth) ?? 5
        heightCm = try c.decodeIfPresent(Double.self, forKey: .heightCm) ?? 160
        activity = try c.decodeIfPresent(String.self, forKey: .activity) ?? "坐办公室为主"
        background = try c.decodeIfPresent(String.self, forKey: .background) ?? ""
    }

    var age: Int {
        let now = Calendar.current.dateComponents([.year, .month], from: Date())
        return (now.year ?? 2026) - birthYear - ((now.month ?? 12) < birthMonth ? 1 : 0)
    }
}

struct WeighIn: Identifiable, Equatable {
    let key: String
    let kg: Double
    var id: String { key }
}

/// The latest "the coach changed your plan" message.
struct PlanChange: Codable, Equatable {
    var date: String
    var summary: String
    var seen = false
    var details: [String] = []      // exactly what changed, written by the app, e.g. "12月8日 周一：力量 B → 休息"
    var time = ""                   // "HH:mm" when it changed

    init(date: String, summary: String, details: [String] = [], time: String = "") {
        self.date = date; self.summary = summary; self.details = details; self.time = time
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        date = try c.decodeIfPresent(String.self, forKey: .date) ?? Store.today
        summary = try c.decodeIfPresent(String.self, forKey: .summary) ?? ""
        seen = try c.decodeIfPresent(Bool.self, forKey: .seen) ?? false
        details = try c.decodeIfPresent([String].self, forKey: .details) ?? []
        time = try c.decodeIfPresent(String.self, forKey: .time) ?? ""
    }
}

struct AppState: Codable {
    var plans: [String: DayPlan] = [:]      // "yyyy-MM-dd" → plan
    var logs: [String: DayLog] = [:]        // "yyyy-MM-dd" → log
    var weights: [String: String] = [:]     // last weight used per exercise
    var change: PlanChange?
    var goal = Goal()
    var profile = Profile()
    var memory = Coach.startingMemory      // what the coach has learned about you

    init() {}

    private enum CodingKeys: String, CodingKey { case plans, logs, weights, change, goal, profile, memory, days }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        plans = try c.decodeIfPresent([String: DayPlan].self, forKey: .plans) ?? [:]
        logs = try c.decodeIfPresent([String: DayLog].self, forKey: .logs) ?? [:]
        weights = try c.decodeIfPresent([String: String].self, forKey: .weights) ?? [:]
        change = try c.decodeIfPresent(PlanChange.self, forKey: .change)
        goal = try c.decodeIfPresent(Goal.self, forKey: .goal) ?? Goal()
        // the profile used to live inside the goal; read it from there once
        profile = try c.decodeIfPresent(Profile.self, forKey: .profile)
            ?? (try? c.decode(Profile.self, forKey: .goal)) ?? Profile()
        memory = try c.decodeIfPresent(String.self, forKey: .memory) ?? Coach.startingMemory
        // Older versions kept an 8-day plan keyed "0"…"7"; day "0" was 2026-12-06 (training A).
        if logs.isEmpty, let old = try c.decodeIfPresent([String: DayLog].self, forKey: .days), let first = old["0"] {
            logs[Store.firstDay] = first
            plans[Store.firstDay] = DayPlan(kind: .strength, workout: "A")
        }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(plans, forKey: .plans)
        try c.encode(logs, forKey: .logs)
        try c.encode(weights, forKey: .weights)
        try c.encodeIfPresent(change, forKey: .change)
        try c.encode(goal, forKey: .goal)
        try c.encode(profile, forKey: .profile)
        try c.encode(memory, forKey: .memory)
    }
}

// MARK: - Store

final class Store: ObservableObject {
    static let firstDay = "2026-12-06"

    @Published var s: AppState { didSet { save() } }
    private let storageKey = "gym7-state-v1"

    init() {
        if let d = UserDefaults.standard.data(forKey: storageKey),
           let v = try? JSONDecoder().decode(AppState.self, from: d) {
            s = v
        } else {
            s = AppState()
        }
        applyFirstDaySwaps()
        fillSchedule()
        backfill(Store.today)
        save()
        Coach.store = self
    }

    private func save() {
        if let d = try? JSONEncoder().encode(s) { UserDefaults.standard.set(d, forKey: storageKey) }
    }

    // MARK: dates

    static let dayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = .current
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    static func key(_ date: Date) -> String { dayFormatter.string(from: date) }
    static func date(_ key: String) -> Date { dayFormatter.date(from: key) ?? Date() }
    static func key(daysFromToday n: Int) -> String {
        key(Calendar.current.date(byAdding: .day, value: n, to: Calendar.current.startOfDay(for: Date()))!)
    }
    static var today: String { key(Date()) }
    static var tomorrow: String { key(daysFromToday: 1) }

    /// "2027年3月14日"
    static func fullDate(_ key: String) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "yyyy年M月d日"
        return f.string(from: date(key))
    }

    static func label(_ key: String) -> String {
        let d = date(key)
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "M月d日 EEE"
        return f.string(from: d)
    }

    // MARK: schedule

    /// Default week: Mon A · Tue tennis 8:30 · Wed B · Thu tennis 8:30 · Fri climb · Sat C · Sun rest.
    static func defaultPlan(for key: String) -> DayPlan {
        let weekday = Calendar.current.component(.weekday, from: date(key)) // 1 = Sunday
        switch weekday {
        case 2: return DayPlan(kind: .strength, workout: "A")
        case 3: return DayPlan(kind: .tennis, time: "8:30")
        case 4: return DayPlan(kind: .strength, workout: "B")
        case 5: return DayPlan(kind: .tennis, time: "8:30")
        case 6: return DayPlan(kind: .climb, note: "周五晚上或周末，时间不固定")
        case 7: return DayPlan(kind: .strength, workout: "C")
        default: return DayPlan(kind: .rest)
        }
    }

    /// Makes sure the next six weeks have a plan; days already planned (or changed by the coach) are kept.
    func fillSchedule() {
        var plans = s.plans
        var changed = false
        for n in 0..<42 {
            let k = Store.key(daysFromToday: n)
            if plans[k] == nil { plans[k] = Store.defaultPlan(for: k); changed = true }
        }
        if changed { s.plans = plans }
    }

    func plan(_ key: String) -> DayPlan { s.plans[key] ?? Store.defaultPlan(for: key) }

    // MARK: logs

    func log(_ key: String) -> DayLog { s.logs[key] ?? DayLog() }

    func update(_ key: String, _ change: (inout DayLog) -> Void) {
        var l = log(key)
        change(&l)
        s.logs[key] = l
    }

    /// The template moves for a day, before swaps and adjustments.
    func planned(_ key: String) -> [Exercise] {
        let p = plan(key)
        let ids: [String]
        switch p.kind {
        case .strength: ids = Plan.workouts[p.workout ?? "A"]?.items ?? []
        case .tennis: ids = ["tennis", "stretch10"]
        case .climb: ids = Plan.workouts["K"]?.items ?? []
        case .easy: ids = Plan.workouts["E"]?.items ?? []
        case .rest: ids = []
        }
        return ids.compactMap { Plan.ex[$0] }
    }

    func workoutName(_ key: String) -> String {
        let p = plan(key)
        if p.kind == .strength, let w = p.workout, let t = Plan.workouts[w] { return "\(t.name)（\(t.sub)）" }
        return p.title + (p.time.isEmpty ? "" : " \(p.time)")
    }

    /// What actually shows for a day: swaps, removals, set changes and additions applied.
    func visible(_ key: String) -> [Exercise] {
        let l = log(key)
        var items = planned(key).map { l.swaps[$0.id] ?? $0 }
        items.removeAll { l.adjust.removed.contains($0.id) }
        items = items.map { e in
            var e = e
            if let n = l.adjust.sets[e.id], n > 0 { e.sets = n }
            return e
        }
        items += l.adjust.added
        guard l.minMode else { return items }
        return items.filter { $0.core || $0.id.hasPrefix("warm") || $0.id == "cardio5" }
    }

    func entries(_ key: String, _ e: Exercise) -> [SetEntry] {
        var a = log(key).entries[e.id] ?? []
        while a.count < e.sets { a.append(SetEntry()) }
        return Array(a.prefix(e.sets))
    }

    func units(_ key: String) -> Int { visible(key).reduce(0) { $0 + $1.sets } }

    func doneUnits(_ key: String) -> Int {
        visible(key).reduce(0) { n, e in n + entries(key, e).filter { $0.done }.count }
    }

    func progress(_ key: String) -> Double {
        if log(key).done { return 1 }
        let u = units(key)
        return u > 0 ? Double(doneUnits(key)) / Double(u) : 0
    }

    func isDone(_ key: String) -> Bool { progress(key) >= 1 }

    func isSet(_ key: String, _ e: Exercise, _ n: Int) -> Bool {
        let a = entries(key, e)
        return n < a.count && a[n].done
    }

    func setEntry(_ key: String, _ e: Exercise, _ n: Int, _ change: (inout SetEntry) -> Void) {
        update(key) { l in
            // the first thing recorded on a day marks when the workout started
            let now = Date()
            if l.startedAt == nil { l.startedAt = now }
            l.lastAt = now
            var a = l.entries[e.id] ?? []
            while a.count <= n { a.append(SetEntry()) }
            change(&a[n])
            l.entries[e.id] = a
        }
    }

    /// Ticks a set. When it becomes done, blank fields are filled from the last weight used and the target reps.
    @discardableResult
    func toggleSet(_ key: String, _ e: Exercise, _ n: Int) -> Bool {
        var on = false
        let lastWeight = s.weights[e.id] ?? ""
        setEntry(key, e, n) { entry in
            entry.done.toggle()
            on = entry.done
            if on {
                if entry.weight.isEmpty && e.load { entry.weight = lastWeight }
                if entry.reps.isEmpty { entry.reps = Store.defaultReps(e.reps) }
            }
        }
        return on
    }

    /// Ticked sets left blank show the last weight and the target reps in grey; write those in,
    /// so the log (and the coach) sees the same numbers the screen shows.
    func backfill(_ key: String) {
        let items = visible(key)
        var l = log(key)
        var changed = false
        for e in items {
            guard var list = l.entries[e.id] else { continue }
            for n in list.indices where list[n].done {
                if list[n].weight.isEmpty, e.load, let w = s.weights[e.id], !w.isEmpty { list[n].weight = w; changed = true }
                if list[n].reps.isEmpty {
                    let r = Store.defaultReps(e.reps)
                    if !r.isEmpty { list[n].reps = r; changed = true }
                }
            }
            l.entries[e.id] = list
        }
        if changed { s.logs[key] = l }
    }

    /// Takes a move out of one day: a move added that day is deleted, a planned one is hidden.
    func removeExercise(_ key: String, _ e: Exercise) {
        update(key) { l in
            if let i = l.adjust.added.firstIndex(where: { $0.id == e.id }) {
                l.adjust.added.remove(at: i)
            } else {
                l.adjust.removed.append(e.id)
                if l.adjust.note.isEmpty { l.adjust.note = "手动调整了这天的动作。" }
            }
        }
    }

    /// Adds a move to one day.
    func addExercise(_ key: String, _ e: Exercise) {
        update(key) { l in
            l.adjust.added.append(e)
            if l.adjust.note.isEmpty { l.adjust.note = "手动调整了这天的动作。" }
        }
    }

    /// Records one timed session (start → stop) for an exercise.
    func addTiming(_ key: String, _ exerciseID: String, seconds: Int) {
        guard seconds >= 1 else { return }
        update(key) { l in
            l.timings[exerciseID, default: []].append(seconds)
            if l.startedAt == nil { l.startedAt = Date().addingTimeInterval(TimeInterval(-seconds)) }
            l.lastAt = Date()
        }
    }

    /// 65 → "1:05", 3725 → "1:02:05"
    static func clock(_ seconds: Int) -> String {
        let s = max(0, seconds)
        return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, (s % 3600) / 60, s % 60)
                         : String(format: "%d:%02d", s / 60, s % 60)
    }

    /// "10–12" → "10", "8 / 每腿" → "8"; text that is not a count gives "".
    static func defaultReps(_ text: String) -> String {
        let digits = text.prefix { $0.isNumber }
        return digits.isEmpty ? "" : String(digits)
    }

    // MARK: weight and goal

    /// Every logged weigh-in, oldest first.
    var weighIns: [WeighIn] {
        s.logs.compactMap { k, l in Double(l.kg.replacingOccurrences(of: ",", with: ".")).map { WeighIn(key: k, kg: $0) } }
            .sorted { $0.key < $1.key }
    }

    var currentWeight: Double? { weighIns.last?.kg }

    /// kg per week over the last 21 days (negative = losing). Needs weigh-ins at least 5 days apart.
    var weeklyTrend: Double? {
        let cutoff = Store.key(daysFromToday: -21)
        let recent = weighIns.filter { $0.key >= cutoff }
        let xs = recent.map { Store.date($0.key).timeIntervalSince1970 / 86400 }
        let ys = recent.map { $0.kg }
        guard xs.count >= 2, let first = xs.first, let last = xs.last, last - first >= 5 else { return nil }
        let mx = xs.reduce(0, +) / Double(xs.count)
        let my = ys.reduce(0, +) / Double(ys.count)
        var num = 0.0, den = 0.0
        for (x, y) in zip(xs, ys) {
            num += (x - mx) * (y - my)
            den += (x - mx) * (x - mx)
        }
        guard den > 0 else { return nil }
        return num / den * 7
    }

    /// Daily calorie target: Mifflin–St Jeor resting rate × activity (desk job plus 3–4 workouts a week),
    /// minus about 400 kcal for steady fat loss, never below 1200. A hand-set value wins.
    var kcalTarget: Int {
        if let k = s.goal.kcalOverride { return k }
        return max(1200, Int(((Double(dailyBurn) - 400) / 50).rounded()) * 50)
    }

    /// Resting burn (Mifflin–St Jeor) from the profile and the latest weight.
    var bmr: Int {
        let p = s.profile
        let w = currentWeight ?? s.goal.startWeight
        return Int(10 * w + 6.25 * p.heightCm - 5 * Double(p.age) + (p.sex == "男" ? 5 : -161))
    }

    /// Everyday burn including 3–4 workouts a week.
    var dailyBurn: Int {
        let a = s.profile.activity
        let factor: Double = a.contains("很多") ? 1.55 : (a.contains("偶尔") ? 1.45 : 1.375)
        return Int(Double(bmr) * factor)
    }

    /// The most recent earlier day this exercise was logged, with its sets.
    func lastSession(_ id: String, before key: String) -> (key: String, sets: [SetEntry])? {
        for k in s.logs.keys.sorted(by: >) where k < key {
            if let e = s.logs[k]?.entries[id], e.contains(where: { $0.done }) { return (k, e) }
        }
        return nil
    }

    /// Finish date if the recent trend simply continues; nil when not moving toward the target.
    var trendFinish: String? {
        guard let rate = weeklyTrend, let now = currentWeight else { return nil }
        let left = now - s.goal.targetWeight
        guard left > 0 else { return Store.today }
        guard rate < -0.05 else { return nil }
        let weeks = left / -rate
        return Store.key(daysFromToday: Int((weeks * 7).rounded()))
    }

    // MARK: coach changes

    /// Applies schedule changes from the coach. Only today and later can change; past days stay as they were.
    /// Applies schedule changes from the coach and returns what actually changed (nothing when a day already
    /// had that plan). Only today and later can change.
    @discardableResult
    func applySchedule(_ changes: [AIDayChange], reason: String) -> [String] {
        let today = Store.today
        var plans = s.plans
        var done: [String] = []
        for c in changes where c.date >= today {
            guard let kind = DayKind(rawValue: c.kind ?? ""), Store.dayFormatter.date(from: c.date) != nil else { continue }
            let old = plans[c.date] ?? Store.defaultPlan(for: c.date)
            var p = old
            p.kind = kind
            p.workout = kind == .strength ? (c.workout ?? p.workout ?? "A") : nil
            if let t = c.time, kind == .tennis { p.time = t } else if kind != .tennis { p.time = "" }
            guard p.kind != old.kind || p.workout != old.workout || p.time != old.time else { continue }
            p.aiNote = c.note ?? reason
            plans[c.date] = p
            done.append("\(Store.label(c.date))：\(old.title) → \(p.title)")
        }
        if !done.isEmpty { s.plans = plans }
        return done
    }

    /// Changes one day's exercises and returns what actually changed.
    @discardableResult
    func applyDayAdjust(_ key: String, remove: [String], sets: [String: Int], add: [AIExercise], note: String) -> [String] {
        let items = visible(key)
        let stamp = Int(Date().timeIntervalSince1970)
        let removing = items.filter { remove.contains($0.id) }
        let resetting = items.compactMap { e -> (Exercise, Int)? in
            guard let n = sets[e.id], n > 0, n != e.sets, !remove.contains(e.id) else { return nil }
            return (e, n)
        }
        var done: [String] = removing.map { "\(Store.label(key))：去掉「\($0.cn)」" }
        done += resetting.map { "\(Store.label(key))：「\($0.0.cn)」\($0.0.sets) → \($0.1) 组" }
        done += add.map { "\(Store.label(key))：加上「\($0.cn ?? "新动作")」" }
        guard !done.isEmpty else { return [] }
        update(key) { l in
            l.adjust.removed += removing.map(\.id)
            for (e, n) in resetting { l.adjust.sets[e.id] = n }
            l.adjust.added += add.enumerated().map { $0.element.toExercise(id: "add-\(stamp)-\($0.offset)") }
            if !note.isEmpty { l.adjust.note = l.adjust.note.isEmpty ? note : l.adjust.note + "\n" + note }
        }
        return done
    }

    func announce(_ summary: String, details: [String] = []) {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        s.change = PlanChange(date: Store.today, summary: summary, details: details, time: f.string(from: Date()))
    }

    /// One-time: on 12/6 the bench was taken, so the bench press and seated press were done as a floor
    /// press and a standing press. Record that once, keeping any ticks.
    private func applyFirstDaySwaps() {
        let flag = "swaps-2026-12-06"
        guard !UserDefaults.standard.bool(forKey: flag) else { return }
        let floor = Exercise(id: "swap-bench-floor", cn: "哑铃地板卧推", en: "Dumbbell Floor Press",
                             eq: "2 个哑铃 + 垫子", sets: 3, reps: "10–12", rest: 90, weight: "每只 15–25 lb",
                             load: true, core: true,
                             tip: "躺在垫子上屈膝踩地，哑铃下放到大臂贴地，停一下再推起",
                             query: "dumbbell floor press form")
        let standing = Exercise(id: "swap-press-standing", cn: "哑铃站姿推举", en: "Standing Dumbbell Shoulder Press",
                                eq: "2 个哑铃", sets: 3, reps: "10", rest: 60, weight: "每只 10–15 lb",
                                load: true,
                                tip: "双脚与肩同宽，收紧腹部和臀部，别往后仰腰借力",
                                query: "standing dumbbell shoulder press form")
        if s.plans[Store.firstDay] == nil { s.plans[Store.firstDay] = DayPlan(kind: .strength, workout: "A") }
        update(Store.firstDay) { l in
            for (original, replacement) in [("bench", floor), ("press", standing)] where l.swaps[original] == nil {
                l.swaps[original] = replacement
                if let done = l.entries[original] { l.entries[replacement.id] = done }
            }
        }
        UserDefaults.standard.set(true, forKey: flag)
    }

    func reset() {
        s = AppState()
        fillSchedule()
    }
}

// MARK: - Timers

final class RestTimer: ObservableObject {
    enum Kind { case rest, task }

    struct Target: Equatable {
        let day: String
        let exerciseID: String
        let set: Int
    }

    @Published var end: Date?
    @Published var started: Date?
    @Published var label = ""
    @Published var kind = Kind.rest
    @Published var target: Target?

    func start(_ sec: Int, _ name: String, kind: Kind = .rest, target: Target? = nil) {
        started = Date()
        end = Date().addingTimeInterval(TimeInterval(sec))
        label = name
        self.kind = kind
        self.target = target
        let c = UNUserNotificationCenter.current()
        c.removePendingNotificationRequests(withIdentifiers: ["rest"])
        let content = UNMutableNotificationContent()
        content.title = kind == .rest ? "休息结束" : "时间到"
        content.body = kind == .rest ? "\(name)：做下一组" : "\(name)：这一组完成了"
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: TimeInterval(max(sec, 1)), repeats: false)
        c.add(UNNotificationRequest(identifier: "rest", content: content, trigger: trigger))
    }

    func stop() {
        end = nil
        started = nil
        target = nil
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ["rest"])
    }
}

extension Color {
    static let coral = Color(red: 0.94, green: 0.33, blue: 0.18)
}
