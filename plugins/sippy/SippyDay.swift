// SPDX-License-Identifier: GPL-3.0-only
import Foundation

/// The glasses of water of each day. Pure bookkeeping, so it can be tested.
struct SippyLog: Codable, Equatable {
    /// "2026-12-27": 5
    private(set) var days: [String: Int] = [:]

    static func key(_ date: Date, _ cal: Calendar = .current) -> String {
        let p = cal.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", p.year ?? 0, p.month ?? 0, p.day ?? 0)
    }

    func count(on date: Date, _ cal: Calendar = .current) -> Int { days[Self.key(date, cal)] ?? 0 }

    mutating func add(_ glasses: Int, on date: Date, _ cal: Calendar = .current) {
        days[Self.key(date, cal)] = min(max(count(on: date, cal) + glasses, 0), 40)
        // Two weeks are more than the page shows
        for old in days.keys.sorted().dropLast(14) { days[old] = nil }
    }

    /// The last seven days, today last
    func week(until date: Date, _ cal: Calendar = .current) -> [(day: Date, count: Int)] {
        (0..<7).reversed().compactMap { cal.date(byAdding: .day, value: -$0, to: date) }.map { ($0, count(on: $0, cal)) }
    }

    /// When to say something: so long after the last glass, in the hours one is up, until the goal is reached. Nil is never (today).
    static func next(after last: Date, minutes: Int, count: Int, goal: Int, now: Date, _ cal: Calendar = .current) -> Date? {
        guard minutes > 0 else { return nil }
        let nine = { (d: Date) in cal.date(bySettingHour: 9, minute: 0, second: 0, of: d) ?? d }
        let tomorrow = nine(cal.date(byAdding: .day, value: 1, to: now) ?? now)
        if count >= goal { return tomorrow }
        let then = max(last.addingTimeInterval(Double(minutes) * 60), now)
        if then < nine(then) { return nine(then) }
        return cal.component(.hour, from: then) >= 21 ? tomorrow : then
    }
}
