import Foundation
import SwiftUI
import UserNotifications

struct DayLog: Codable {
    var sets: [String: [Bool]] = [:]
    var pre: [String: Bool] = [:]
    var kg = ""
    var protein = false
    var win = ""
    var minMode = false
    var done = false
}

struct AppState: Codable {
    var cur = 0
    var days: [String: DayLog] = [:]
    var weights: [String: String] = [:]
}

final class Store: ObservableObject {
    @Published var s: AppState { didSet { save() } }
    private let key = "gym7-state-v1"

    init() {
        if let d = UserDefaults.standard.data(forKey: key),
           let v = try? JSONDecoder().decode(AppState.self, from: d) {
            s = v
        } else {
            s = AppState()
        }
    }

    private func save() {
        if let d = try? JSONEncoder().encode(s) { UserDefaults.standard.set(d, forKey: key) }
    }

    func log(_ i: Int) -> DayLog { s.days[String(i)] ?? DayLog() }

    func update(_ i: Int, _ change: (inout DayLog) -> Void) {
        var l = log(i)
        change(&l)
        s.days[String(i)] = l
    }

    func visible(_ i: Int) -> [Exercise] {
        let items = Plan.workout(for: i).items.compactMap { Plan.ex[$0] }
        guard log(i).minMode else { return items }
        return items.filter { $0.core || $0.id.hasPrefix("warm") || $0.id == "cardio5" }
    }

    func units(_ i: Int) -> Int { visible(i).reduce(0) { $0 + $1.sets } }

    func doneUnits(_ i: Int) -> Int {
        let l = log(i)
        return visible(i).reduce(0) { n, e in n + (l.sets[e.id] ?? []).prefix(e.sets).filter { $0 }.count }
    }

    func isDone(_ i: Int) -> Bool {
        guard let l = s.days[String(i)] else { return false }
        if l.done { return true }
        let u = units(i)
        return u > 0 && doneUnits(i) == u
    }

    func isSet(_ i: Int, _ e: Exercise, _ n: Int) -> Bool {
        let a = log(i).sets[e.id] ?? []
        return n < a.count && a[n]
    }

    @discardableResult
    func toggleSet(_ i: Int, _ e: Exercise, _ n: Int) -> Bool {
        var on = false
        update(i) { l in
            var a = l.sets[e.id] ?? []
            while a.count <= n { a.append(false) }
            a[n].toggle()
            on = a[n]
            l.sets[e.id] = a
        }
        return on
    }

    func reset() { s = AppState() }
}

final class RestTimer: ObservableObject {
    @Published var end: Date?
    @Published var label = ""

    func start(_ sec: Int, _ name: String) {
        end = Date().addingTimeInterval(TimeInterval(sec))
        label = name
        let c = UNUserNotificationCenter.current()
        c.removePendingNotificationRequests(withIdentifiers: ["rest"])
        let content = UNMutableNotificationContent()
        content.title = "休息结束"
        content.body = "\(name)：做下一组"
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: TimeInterval(sec), repeats: false)
        c.add(UNNotificationRequest(identifier: "rest", content: content, trigger: trigger))
    }

    func stop() {
        end = nil
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ["rest"])
    }
}

extension Color {
    static let coral = Color(red: 0.94, green: 0.33, blue: 0.18)
}
