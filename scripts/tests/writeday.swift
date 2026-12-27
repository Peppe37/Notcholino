import Foundation

/// Run by scripts/test.sh: a line written on a day of the calendar page
@main struct Test {
    static func main() {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "Europe/Rome")!
        func at(_ d: Int, _ h: Int = 0, _ m: Int = 0) -> Date { cal.date(from: DateComponents(year: 2026, month: 3, day: d, hour: h, minute: m))! }
        func read(_ s: String, on d: Int, today: Bool = false, now: Date? = nil) -> DayLine? { DayLine.read(s, on: at(d), today: today, now: now ?? at(d, 15), calendar: cal) }
        func check(_ ok: Bool, _ what: String) { if !ok { print("writeday: FAILED \(what)"); exit(1) } }

        // On another day every hour is still to come, also one that is over today
        let lunch = read("Pranzo con Anna alle 13", on: 12)
        check(lunch?.start == at(12, 13) && lunch?.end == at(12, 14) && lunch?.isEvent == true, "lunch \(String(describing: lunch))")
        check(lunch?.title == "Pranzo con Anna", "title \(lunch?.title ?? "")")
        let span = read("meeting 9:30-11", on: 12)
        check(span?.start == at(12, 9, 30) && span?.end == at(12, 11), "span \(String(describing: span))")
        // No hour: something to do on that day
        let plain = read("Buy the tickets", on: 12)
        check(plain?.start == at(12) && plain?.hasTime == false && plain?.isEvent == false && plain?.title == "Buy the tickets", "plain \(String(describing: plain))")
        // A line can name another day
        let other = read("dentist tomorrow at 10", on: 12)
        check(other?.start == at(13, 10), "other \(String(describing: other))")
        check(read("   ", on: 12) == nil, "empty")
        // What the understanding takes for something else is still a title here
        check(read("open the parcel", on: 12)?.title == "open the parcel", "open")
        print("writeday: ok")
    }
}
