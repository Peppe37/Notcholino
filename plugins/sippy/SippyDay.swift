// SPDX-License-Identifier: GPL-3.0-only
import Foundation

/// What was drunk each day, one by one, in millilitres. Pure bookkeeping, so it can be tested.
struct SippyLog: Codable, Equatable {
    /// "2026-12-27": [250, 500]
    private(set) var drinks: [String: [Int]] = [:]
    /// More than anyone should drink in a day
    static let most = 10_000

    init() {}
    /// Until 0.2.0 only the number of glasses was kept
    init(glasses: [String: Int], size: Int) { drinks = glasses.mapValues { Array(repeating: size, count: max($0, 0)) } }

    static func key(_ date: Date, _ cal: Calendar = .current) -> String {
        let p = cal.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", p.year ?? 0, p.month ?? 0, p.day ?? 0)
    }

    func total(on date: Date, _ cal: Calendar = .current) -> Int { drinks[Self.key(date, cal)]?.reduce(0, +) ?? 0 }

    mutating func add(_ ml: Int, on date: Date, _ cal: Calendar = .current) {
        guard ml > 0, total(on: date, cal) + ml <= Self.most else { return }
        drinks[Self.key(date, cal), default: []].append(ml)
        // Two weeks are more than the page shows
        for old in drinks.keys.sorted().dropLast(14) { drinks[old] = nil }
    }

    /// Takes back the last one of that day, glass or bottle
    mutating func undo(on date: Date, _ cal: Calendar = .current) {
        guard var day = drinks[Self.key(date, cal)], !day.isEmpty else { return }
        day.removeLast()
        drinks[Self.key(date, cal)] = day
    }

    /// The last seven days, today last
    func week(until date: Date, _ cal: Calendar = .current) -> [(day: Date, total: Int)] {
        (0..<7).reversed().compactMap { cal.date(byAdding: .day, value: -$0, to: date) }.map { ($0, total(on: $0, cal)) }
    }

    /// When to say something: so long after the last glass, in the hours one is up, until the goal is reached. Nil is never (today).
    static func next(after last: Date, minutes: Int, done: Bool, now: Date, _ cal: Calendar = .current) -> Date? {
        guard minutes > 0 else { return nil }
        let nine = { (d: Date) in cal.date(bySettingHour: 9, minute: 0, second: 0, of: d) ?? d }
        let tomorrow = nine(cal.date(byAdding: .day, value: 1, to: now) ?? now)
        if done { return tomorrow }
        let then = max(last.addingTimeInterval(Double(minutes) * 60), now)
        if then < nine(then) { return nine(then) }
        return cal.component(.hour, from: then) >= 21 ? tomorrow : then
    }
}
