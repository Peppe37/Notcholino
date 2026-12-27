// SPDX-License-Identifier: GPL-3.0-only
import Foundation

/// What a line written on a day means: "lunch with Anna at 13" on a Thursday is that Thursday at 13
struct DayLine: Equatable {
    var title: String, start: Date, end: Date, hasTime: Bool
    /// The likelier of the two: something with an end, or that says "event" or "meeting"
    var isEvent: Bool

    static func read(_ line: String, on day: Date, today: Bool, now: Date = Date(), calendar cal: Calendar = .current) -> DayLine? {
        let text = line.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        // On another day every hour is still to come
        let base = today ? now : cal.startOfDay(for: day)
        var event: DayLine?, todo: DayLine?
        for (i, intent) in NotchyUnderstanding.read(text, now: base, calendar: cal).enumerated() {
            switch intent {
            case .event(let title, let start, let end) where event == nil: event = DayLine(title: title, start: start, end: end, hasTime: true, isEvent: i == 0)
            case .reminder(let title, let due, let hasTime) where todo == nil:
                guard let due else { continue }
                todo = DayLine(title: title, start: due, end: due.addingTimeInterval(3600), hasTime: hasTime, isEvent: false)
            default: break
            }
        }
        if let event { return event.isEvent || todo == nil ? event : DayLine(title: event.title, start: event.start, end: event.end, hasTime: true, isEvent: true) }
        if let todo { return todo }
        let start = cal.startOfDay(for: day)
        return DayLine(title: text, start: start, end: start, hasTime: false, isEvent: false)
    }

    /// "13:00 to 14:00", with the day in front when it is not the one on show
    func when(event: Bool, on day: Date, calendar cal: Calendar = .current, clock: (Date) -> String) -> String {
        let other = cal.isDate(start, inSameDayAs: day) ? "" : start.formatted(.dateTime.weekday(.abbreviated).day())
        guard hasTime else { return other.isEmpty ? (event ? String(localized: "all day") : String(localized: "any time")) : other }
        return (other.isEmpty ? "" : other + ", ") + (event ? String(localized: "\(clock(start)) to \(clock(end))") : clock(start))
    }
}
