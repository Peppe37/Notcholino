// SPDX-License-Identifier: GPL-3.0-only
import Foundation

/// What a line you write to Notchy can mean. Found on the Mac by plain rules, in Italian and in English, while you type: no AI, no network.
enum NotchyIntent: Equatable {
    case timer(seconds: Int, label: String)
    case reminder(title: String, due: Date?, hasTime: Bool)
    case event(title: String, start: Date, end: Date)
    case note(String)
    /// Already worked out: a sum or a conversion
    case result(String, from: String)
    /// These need to look something up
    case money(amount: Double, from: String, to: String)
    case clock(place: String)
    case weather(String)
    case open(String)
    case site(URL)
    case ask(String)
}

enum NotchyUnderstanding {
    /// What a line may mean, the most likely first
    static func read(_ line: String, now: Date = Date(), calendar: Calendar = .current) -> [NotchyIntent] {
        let text = line.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return [] }
        let low = text.lowercased().replacingOccurrences(of: "’", with: "'")

        if let sum = NotchySums.answer(low) { return [.result(sum, from: text)] }
        if let money = NotchySums.money(low) { return [money] }
        if let note = after(low, text, ["nota:", "note:", "nota ", "note ", "annota ", "appunta ", "scrivi nota "]) { return [.note(note), .ask(text)] }
        if let app = after(low, text, ["apri ", "open ", "avvia ", "launch "]) { return [.open(app), .ask(text)] }
        if let place = capture(low, #"^(?:che (?:ore|ora) (?:sono|è|e') (?:a|ad|in) |ora (?:a|ad|in) |(?:what )?time (?:is it )?in )(.+?)\??$"#) { return [.clock(place: place.capitalized), .ask(text)] }
        if low.range(of: #"^(che tempo|meteo|previsioni|weather|forecast|piove|pioverà|will it rain|is it raining)\b"#, options: .regularExpression) != nil { return [.weather(text), .ask(text)] }
        if low.range(of: #"^(https?://)?[a-z0-9-]+(\.[a-z0-9-]+)*\.(com|it|org|net|dev|io|app|eu|ai|me|co|uk|de|fr|es)(/\S*)?$"#, options: .regularExpression) != nil,
           let url = URL(string: low.hasPrefix("http") ? text : "https://" + text) { return [.site(url), .ask(text)] }

        var words = Words(text)
        let asked = words.take(#"^(?:ricordami|ricorda|promemoria|remind me|reminder|remember)\b(?: (?:di|che|to|that)\b)?:?"#) != nil
        let wantsEvent = words.take(#"^(?:(?:aggiungi|crea|metti|add|create|new|nuovo) (?:un |an? )?)?(?:evento|event|appuntamento|appointment)\b:?"#) != nil
        let wantsTimer = words.take(#"\b(?:(?:avvia|metti|imposta|start|set) )?(?:un |an? )?(?:timer|conto alla rovescia|countdown)\b(?: (?:di|da|for|of)\b)?"#) != nil
        _ = words.take(#"^(?:aggiungi|devo|add|i (?:need|have) to|todo:?|da fare:?)\b"#)

        let question = text.hasSuffix("?")
            || low.range(of: #"^(chi|cosa|come|quando|dove|perché|perche|quale|quanto|quanti|spiega|riassumi|traduci|who|what|how|when|where|why|which|explain|summari[sz]e|translate|is|are|can|do|does|should)\b"#, options: .regularExpression) != nil

        // How long, or in how long: "pasta 10 min", "tra un'ora chiama Anna"
        var span = words.duration()
        // "timer 25" is in minutes
        if wantsTimer, span == nil, let g = words.take(#"^\s*(\d{1,3})\b(?!:)"#), let n = g[1].flatMap({ Int($0) }) { span = (n * 60, false) }
        let when = words.date(now: now, calendar: calendar)
        let title = words.title

        if let when {
            let start = when.date
            let name = title.isEmpty ? (wantsEvent ? "Event" : "Reminder") : title
            let end = when.end ?? start.addingTimeInterval(Double(span?.seconds ?? 3600))
            let event = NotchyIntent.event(title: name, start: start, end: end)
            let reminder = NotchyIntent.reminder(title: name, due: start, hasTime: when.hasTime)
            if question && !asked && !wantsEvent { return [.ask(text), reminder] }
            if title.isEmpty && !asked && !wantsEvent { return [.ask(text), reminder] }
            let isEvent = when.hasTime && (wantsEvent || when.end != nil || (span != nil && !asked))
            return (isEvent ? [event, reminder] : when.hasTime ? [reminder, event] : [reminder]) + [.ask(text)]
        }
        if let span, span.seconds > 0, !question || wantsTimer {
            // Days and weeks are for Reminders, minutes and hours are counted here
            if span.seconds >= 86_400 {
                let due = now.addingTimeInterval(Double(span.seconds))
                return [.reminder(title: title.isEmpty ? "Reminder" : title, due: due, hasTime: false), .ask(text)]
            }
            let timer = NotchyIntent.timer(seconds: span.seconds, label: title)
            let due = NotchyIntent.reminder(title: title.isEmpty ? "Reminder" : title, due: now.addingTimeInterval(Double(span.seconds)), hasTime: true)
            return asked ? [due, timer] : title.isEmpty ? [timer] : [timer, due, .ask(text)]
        }
        if question { return [.ask(text), .reminder(title: capital(text), due: nil, hasTime: false)] }
        let today = NotchyIntent.reminder(title: title.isEmpty ? capital(text) : title, due: calendar.startOfDay(for: now), hasTime: false)
        return [today, .ask(text), .note(text)]
    }

    /// The text after the first of these openings that it starts with
    private static func after(_ low: String, _ text: String, _ openings: [String]) -> String? {
        guard let opening = openings.first(where: { low.hasPrefix($0) }) else { return nil }
        let rest = String(text.dropFirst(opening.count)).trimmingCharacters(in: .whitespaces)
        return rest.isEmpty ? nil : rest
    }

    static func capture(_ text: String, _ pattern: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)), match.numberOfRanges > 1,
              let range = Range(match.range(at: 1), in: text) else { return nil }
        return String(text[range])
    }

    static func capital(_ text: String) -> String { text.prefix(1).uppercased() + text.dropFirst() }
}

/// A line from which the parts that were understood are taken away: what is left is the title
struct Words {
    private(set) var text: String
    init(_ text: String) { self.text = text.replacingOccurrences(of: "’", with: "'") }

    /// Takes the first match away, and gives back what was in its groups
    mutating func take(_ pattern: String) -> [String?]? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let whole = Range(match.range, in: text) else { return nil }
        let groups = (0..<match.numberOfRanges).map { i in Range(match.range(at: i), in: text).map { String(text[$0]).lowercased() } }
        text.replaceSubrange(whole, with: " ")
        return groups
    }

    /// What is left, without the small words that were tied to a time
    var title: String {
        var t = text.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces)
        let small = #"^(?:di|del|per|che|a|ad|al|alle|il|la|to|for|at|on|of|in|by|that|the)\b(?!')\s*|\s+(?:di|del|per|a|ad|al|alle|il|tra|fra|to|for|at|on|of|in|by|the)$"#
        // One pass at each end: "to call Anna on" becomes "call Anna"
        for _ in 0..<2 { t = t.replacingOccurrences(of: small, with: "", options: [.regularExpression, .caseInsensitive]) }
        t = t.trimmingCharacters(in: CharacterSet(charactersIn: " ,:;-"))
        return NotchyUnderstanding.capital(t)
    }

    // MARK: How long

    private static let units: [(String, Double)] = [
        ("settiman[ae]|weeks?", 604_800), ("giorn[oi]|days?", 86_400), ("or[ae]|hours?|hrs?|h", 3600),
        ("minut[oi]|minutes?|mins?|m", 60), ("second[oi]|seconds?|secs?|sec|s", 1)
    ]

    mutating func duration() -> (seconds: Int, later: Bool)? {
        let lead = #"(?:\b(tra|fra|in|per|for|di|of) )?"#
        if let g = take(lead + #"\b(?:mezz'ora|mezzora|half an hour)\b"#) { return (1800, Self.later(g[1])) }
        if let g = take(lead + #"\b(?:un'ora e mezza|un ora e mezza|an hour and a half)\b"#) { return (5400, Self.later(g[1])) }
        if let g = take(lead + #"\b(?:un quarto d'ora|a quarter of an hour)\b"#) { return (900, Self.later(g[1])) }
        for (unit, size) in Self.units.prefix(4) {
            if let g = take(lead + #"\b(?:un'|un |una |an |a )(?:"# + unit + #")\b"#) { return (Int(size), Self.later(g[1])) }
        }
        var total = 0.0, found = false, later = false
        for (unit, size) in Self.units {
            if let g = take(lead + #"(?<![\d:/.,])(\d+(?:[.,]\d+)?) ?(?:"# + unit + #")\b(?: e\b| and\b)?"#), let n = g[2].flatMap({ Double($0.replacingOccurrences(of: ",", with: ".")) }) {
                total += n * size; found = true
                later = later || Self.later(g[1])
            }
        }
        return found && total < 32_000_000 ? (Int(total.rounded()), later) : nil
    }

    private static func later(_ word: String?) -> Bool { ["tra", "fra", "in"].contains(word ?? "") }

    // MARK: When

    private static let days = ["dom(?:enica)?|sun(?:day)?", "lun(?:ed[iì])?|mon(?:day)?", "mart(?:ed[iì])|tue(?:s|sday)?", "merc(?:oled[iì])|wed(?:nesday)?",
                               "gio(?:v|ved[iì])?|thu(?:rs|rsday)?", "ven(?:erd[iì])?|fri(?:day)?", "sab(?:ato)?|sat(?:urday)?"]
    private static let months = ["gen(?:naio)?|jan(?:uary)?", "feb(?:braio|ruary)?", "mar(?:zo|ch)?", "apr(?:ile|il)?", "mag(?:gio)?|may", "giu(?:gno)?|june?",
                                 "lug(?:lio)?|july?", "ago(?:sto)?|aug(?:ust)?", "set(?:t|tembre)?|sep(?:t|tember)?", "ott(?:obre)?|oct(?:ober)?",
                                 "nov(?:embre|ember)?", "dic(?:embre)?|dec(?:ember)?"]

    struct When: Equatable { var date: Date; var hasTime: Bool; var end: Date? }

    mutating func date(now: Date, calendar: Calendar) -> When? {
        let today = calendar.startOfDay(for: now)
        func plus(_ n: Int) -> Date { calendar.date(byAdding: .day, value: n, to: today) ?? today }
        var day: Date?
        /// The hour a part of the day stands for, when no hour is said
        var part: Int?

        if take(#"\b(?:dopodomani|(?:the )?day after tomorrow)\b"#) != nil { day = plus(2) }
        else if take(#"\b(?:domattina|domani mattina|tomorrow morning)\b"#) != nil { day = plus(1); part = 9 }
        else if take(#"\b(?:domani|tomorrow)\b"#) != nil { day = plus(1) }
        else if take(#"\b(?:stasera|questa sera|tonight|this evening)\b"#) != nil { day = today; part = 20 }
        else if take(#"\b(?:stamattina|this morning)\b"#) != nil { day = today; part = 9 }
        else if take(#"\b(?:oggi pomeriggio|questo pomeriggio|this afternoon)\b"#) != nil { day = today; part = 15 }
        else if take(#"\b(?:oggi|today)\b"#) != nil { day = today }
        else {
            for (i, name) in Self.days.enumerated() {
                guard let g = take(#"\b(?:(?:on|next|this|il|prossim[oa]|questo|questa) )?(?:"# + name + #")\b(?: (prossim[oa]))?"#) else { continue }
                _ = g
                let distance = (i + 1 - calendar.component(.weekday, from: now) + 7) % 7
                day = plus(distance == 0 ? 7 : distance)
                break
            }
            if day == nil { day = dayOfMonth(now: now, calendar: calendar) }
        }
        if day != nil, part == nil {
            if take(#"\b(?:di mattina|mattina|in the morning|morning)\b"#) != nil { part = 9 }
            else if take(#"\b(?:di pomeriggio|pomeriggio|in the afternoon|afternoon)\b"#) != nil { part = 15 }
            else if take(#"\b(?:di sera|sera|in the evening|evening|at night)\b"#) != nil { part = 20 }
        }

        let hour = hours(part: part)
        guard day != nil || hour != nil else { return nil }
        var base = day ?? today
        guard let hour else {
            guard let part else { return When(date: base, hasTime: false, end: nil) }
            return When(date: calendar.date(bySettingHour: part, minute: 0, second: 0, of: base) ?? base, hasTime: true, end: nil)
        }
        var start = calendar.date(bySettingHour: hour.start / 60, minute: hour.start % 60, second: 0, of: base) ?? base
        // "at 9" said in the afternoon is tomorrow's nine
        if day == nil, start <= now { base = plus(1); start = calendar.date(bySettingHour: hour.start / 60, minute: hour.start % 60, second: 0, of: base) ?? base }
        var end = hour.end.flatMap { calendar.date(bySettingHour: $0 / 60, minute: $0 % 60, second: 0, of: base) }
        if let e = end, e <= start { end = calendar.date(byAdding: .day, value: 1, to: e) }
        return When(date: start, hasTime: true, end: end)
    }

    private mutating func dayOfMonth(now: Date, calendar: Calendar) -> Date? {
        let today = calendar.startOfDay(for: now), year = calendar.component(.year, from: now)
        func make(_ d: Int, _ m: Int, _ y: Int?) -> Date? {
            var parts = DateComponents(year: y.map { $0 < 100 ? 2000 + $0 : $0 } ?? year, month: m, day: d)
            guard (1...12).contains(m), (1...31).contains(d), let date = calendar.date(from: parts), calendar.component(.day, from: date) == d else { return nil }
            if y == nil, date < today { parts.year = year + 1; return calendar.date(from: parts) }
            return date
        }
        for (i, name) in Self.months.enumerated() {
            if let g = take(#"\b(?:il |l'|on |the )?(\d{1,2})(?:st|nd|rd|th|°)? (?:of |di )?(?:"# + name + #")\b(?: (\d{4}))?"#), let d = g[1].flatMap({ Int($0) }) { return make(d, i + 1, g[2].flatMap { Int($0) }) }
            if let g = take(#"\b(?:on )?(?:"# + name + #") (\d{1,2})(?:st|nd|rd|th)?\b(?!:)"#), let d = g[1].flatMap({ Int($0) }) { return make(d, i + 1, nil) }
        }
        if let g = take(#"(?<![\d/])(?:il |on )?(\d{1,2})/(\d{1,2})(?:/(\d{4}|\d{2}))?(?![\d/])"#), let a = g[1].flatMap({ Int($0) }), let b = g[2].flatMap({ Int($0) }) {
            // As the Mac writes dates: month first in the United States
            let monthFirst = (DateFormatter.dateFormat(fromTemplate: "dM", options: 0, locale: calendar.locale ?? .current) ?? "").hasPrefix("M")
            let first = monthFirst ? make(b, a, g[3].flatMap { Int($0) }) : make(a, b, g[3].flatMap { Int($0) })
            return first ?? make(b, a, g[3].flatMap { Int($0) }) ?? make(a, b, g[3].flatMap { Int($0) })
        }
        if let g = take(#"\b(?:il|on the) (\d{1,2})(?:st|nd|rd|th)?\b(?![:.]\d)"#), let d = g[1].flatMap({ Int($0) }), (1...31).contains(d) {
            // The next month that has this day
            for step in 0..<3 {
                guard let month = calendar.date(byAdding: .month, value: step, to: today) else { continue }
                var parts = calendar.dateComponents([.year, .month], from: month); parts.day = d
                if let date = calendar.date(from: parts), calendar.component(.day, from: date) == d, date >= today { return date }
            }
        }
        return nil
    }

    /// Minutes from midnight, and where it ends if that was said
    private mutating func hours(part: Int?) -> (start: Int, end: Int?)? {
        let time = #"(\d{1,2})(?:[:.](\d{2}))?(?: e (mezza|un quarto))? ?(am|pm|a\.m\.|p\.m\.)?"#
        func minutes(_ g: ArraySlice<String?>, half: String? = nil) -> Int? {
            let g = Array(g)
            guard let h = g[0].flatMap({ Int($0) }), h <= 24 else { return nil }
            let m = g[1].flatMap { Int($0) } ?? (g[2] == "mezza" ? 30 : g[2] != nil ? 15 : 0)
            guard m < 60 else { return nil }
            var hour = h % 24
            if let mark = (g[3] ?? half)?.first {
                if h > 12 { return hour * 60 + m }
                hour = mark == "p" ? h % 12 + 12 : h % 12
            } else if let part, part >= 15, h < 12 { hour = h + 12 }
            // Nobody means four in the morning
            else if part == nil, h >= 1, h < 7 { hour = h + 12 }
            return hour * 60 + m
        }
        let before = text
        if let g = take(#"(?:\b(?:dalle|dalla|from|between) )\b"# + time + #"(?: ?(?:-|–|alle|alla|to|till|until|and) ?)"# + time + #"(?![\d/])\b"#)
            ?? take(#"(?<![\d/])\b"# + time + #" ?[-–] ?"# + time + #"(?![\d/])\b"#) {
            if let end = minutes(g[5...8]) {
                // "3-4pm": the afternoon is said once
                let start = minutes(g[1...4], half: g[8].flatMap { $0.hasPrefix("p") && (Int(g[1] ?? "") ?? 0) <= (Int(g[5] ?? "") ?? 0) ? "pm" : nil })
                if let start {
                    // From half past eleven at night to one: that one is in the night
                    let night = end <= start && (Int(g[5] ?? "") ?? 0) < 7 && g[8] == nil
                    return (start, night ? end - 720 : end)
                }
            }
            text = before
        }
        if take(#"\b(?:a |at )?(?:mezzogiorno|noon)\b"#) != nil { return (720, nil) }
        if take(#"\b(?:a |at )?(?:mezzanotte|midnight)\b"#) != nil { return (0, nil) }
        let kept = text
        if let g = take(#"\b(?:alle|all'|alla|at|ore|per le|verso le|by) (?:ore )?"# + time + #"(?![\d/])(?=\s|$|[,;.!])"#) ?? take(#"(?<![\d/])\b(\d{1,2}):(\d{2})()? ?(am|pm)?\b"#) ?? take(#"\b(\d{1,2})()()? ?(am|pm)\b"#) {
            if let start = minutes(g[1...4]) { return (start, nil) }
            text = kept
        }
        return nil
    }
}

// MARK: - Sums

/// Sums, percentages and conversions
enum NotchySums {
    static func answer(_ line: String) -> String? {
        convert(line) ?? percent(line) ?? sum(line)
    }

    static func write(_ value: Double, _ locale: Locale = .current) -> String {
        let f = NumberFormatter()
        f.locale = locale; f.numberStyle = .decimal
        f.maximumFractionDigits = abs(value) >= 1000 ? 2 : abs(value) >= 1 ? 4 : 6
        return f.string(from: NSNumber(value: value)) ?? String(value)
    }

    /// "1.250,50", "1,250.50", "12,5" and "12.5"
    static func number(_ text: String) -> Double? {
        var t = text.replacingOccurrences(of: " ", with: "").replacingOccurrences(of: "'", with: "")
        if let comma = t.lastIndex(of: ","), let dot = t.lastIndex(of: ".") {
            t = comma > dot ? t.replacingOccurrences(of: ".", with: "").replacingOccurrences(of: ",", with: ".") : t.replacingOccurrences(of: ",", with: "")
        } else if t.filter({ $0 == "," }).count > 1 { t = t.replacingOccurrences(of: ",", with: "") }
        else if t.filter({ $0 == "." }).count > 1 { t = t.replacingOccurrences(of: ".", with: "") }
        else { t = t.replacingOccurrences(of: ",", with: ".") }
        return Double(t)
    }

    private static func percent(_ line: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: #"^(?:il |l'|what is |quanto fa (?:il )?)?(\d[\d.,]*) ?(?:%|per ?cento|percent) (?:di|of|su) ([\d.,]+)\??$"#),
              let m = regex.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)),
              let a = Range(m.range(at: 1), in: line).flatMap({ number(String(line[$0])) }), let b = Range(m.range(at: 2), in: line).flatMap({ number(String(line[$0])) }) else { return nil }
        return write(a / 100 * b)
    }

    private static func sum(_ line: String) -> String? {
        var t = line.replacingOccurrences(of: #"^(?:quanto fa|calcola|what is|calculate) "#, with: "", options: .regularExpression)
        t = t.trimmingCharacters(in: CharacterSet(charactersIn: " =?")).replacingOccurrences(of: "×", with: "*").replacingOccurrences(of: "÷", with: "/")
        t = t.replacingOccurrences(of: #"(?<=[\d)]) ?x ?(?=[\d(])"#, with: "*", options: .regularExpression)
        // A date or a time is not a sum
        guard t.range(of: #"^[\d\s.,+\-*/^()%]+$"#, options: .regularExpression) != nil, t.range(of: #"[\d)%]\s*[+\-*/^]\s*[\d(\-]"#, options: .regularExpression) != nil,
              t.range(of: #"^\d{1,2}/\d{1,2}(/\d{2,4})?$"#, options: .regularExpression) == nil else { return nil }
        var reader = Reader(t)
        guard let value = reader.all(), value.isFinite else { return nil }
        return write(value)
    }

    /// Sums as they are written on paper: brackets, then powers, then times, then plus. "240 + 22%" adds the 22% of 240.
    private struct Reader {
        private let c: [Character]
        private var i = 0
        init(_ text: String) { c = Array(text.filter { !$0.isWhitespace }) }

        mutating func all() -> Double? { let v = plus(); return i == c.count ? v : nil }
        private func at(_ s: Character) -> Bool { i < c.count && c[i] == s }

        private mutating func plus() -> Double? {
            guard var left = times()?.value else { return nil }
            while at("+") || at("-") {
                let minus = at("-"); i += 1
                guard let right = times() else { return nil }
                let value = right.percent ? left * right.value : right.value
                left += minus ? -value : value
            }
            return left
        }
        private mutating func times() -> (value: Double, percent: Bool)? {
            guard var left = power() else { return nil }
            while at("*") || at("/") {
                let over = at("/"); i += 1
                guard let right = power() else { return nil }
                left = (over ? left.value / right.value : left.value * right.value, false)
            }
            return left
        }
        private mutating func power() -> (value: Double, percent: Bool)? {
            guard let base = one() else { return nil }
            guard at("^") else { return base }
            i += 1
            guard let up = power() else { return nil }
            return (pow(base.value, up.value), false)
        }
        private mutating func one() -> (value: Double, percent: Bool)? {
            if at("-") { i += 1; return one().map { (-$0.value, $0.percent) } }
            var value: Double
            if at("(") {
                i += 1
                guard let inner = plus(), at(")") else { return nil }
                i += 1; value = inner
            } else {
                let from = i
                while i < c.count, c[i].isNumber || c[i] == "." || c[i] == "," { i += 1 }
                guard i > from, let n = NotchySums.number(String(c[from..<i])) else { return nil }
                value = n
            }
            if at("%") { i += 1; return (value / 100, true) }
            return (value, false)
        }
    }

    // MARK: Conversions

    private static let units: [(names: [String], unit: Dimension, symbol: String)] = [
        (["km", "chilometri", "chilometro", "kilometers", "kilometres"], UnitLength.kilometers, "km"), (["m", "metri", "metro", "meters", "metres"], UnitLength.meters, "m"),
        (["cm", "centimetri", "centimeters"], UnitLength.centimeters, "cm"), (["mm", "millimetri", "millimeters"], UnitLength.millimeters, "mm"),
        (["mi", "miglia", "miglio", "miles", "mile"], UnitLength.miles, "mi"), (["ft", "piedi", "piede", "feet", "foot"], UnitLength.feet, "ft"),
        (["in", "pollici", "pollice", "inches", "inch"], UnitLength.inches, "in"), (["yd", "yards", "yard", "iarde"], UnitLength.yards, "yd"),
        (["kg", "chili", "chilo", "kilos", "kilograms"], UnitMass.kilograms, "kg"), (["g", "grammi", "grams"], UnitMass.grams, "g"),
        (["lb", "lbs", "libbre", "libbra", "pounds"], UnitMass.pounds, "lb"), (["oz", "once", "oncia", "ounces"], UnitMass.ounces, "oz"),
        (["°c", "c", "celsius", "gradi"], UnitTemperature.celsius, "°C"), (["°f", "f", "fahrenheit"], UnitTemperature.fahrenheit, "°F"),
        (["l", "litri", "litro", "liters", "litres"], UnitVolume.liters, "l"), (["ml", "millilitri", "milliliters"], UnitVolume.milliliters, "ml"),
        (["cups", "cup", "tazze"], UnitVolume.cups, "cups"), (["gal", "galloni", "gallons"], UnitVolume.gallons, "gal"),
        (["km/h", "kmh", "kph"], UnitSpeed.kilometersPerHour, "km/h"), (["mph"], UnitSpeed.milesPerHour, "mph"),
        (["mb"], UnitInformationStorage.megabytes, "MB"), (["gb"], UnitInformationStorage.gigabytes, "GB"), (["tb"], UnitInformationStorage.terabytes, "TB")
    ]
    private static func unit(_ name: String) -> (names: [String], unit: Dimension, symbol: String)? { units.first { $0.names.contains(name) } }

    private static let between = #"^(-?[\d.,]+) ?([^\d\s]+) (?:in|a|to|into|=) ([^\d\s]+)\??$"#

    private static func parts(_ line: String, _ pattern: String = between) -> [String]? {
        guard let regex = try? NSRegularExpression(pattern: pattern), let m = regex.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)) else { return nil }
        return (1..<m.numberOfRanges).compactMap { Range(m.range(at: $0), in: line).map { String(line[$0]) } }
    }

    private static func convert(_ line: String) -> String? {
        guard let p = parts(line), p.count == 3, let n = number(p[0]), let from = unit(p[1]), let to = unit(p[2]), type(of: from.unit) == type(of: to.unit) else { return nil }
        let value = Measurement(value: n, unit: from.unit).converted(to: to.unit).value
        return write((value * 1000).rounded() / 1000) + " " + to.symbol
    }

    private static let money: [String: String] = [
        "€": "EUR", "eur": "EUR", "euro": "EUR", "euros": "EUR", "$": "USD", "usd": "USD", "dollari": "USD", "dollaro": "USD", "dollars": "USD", "dollar": "USD",
        "£": "GBP", "gbp": "GBP", "sterline": "GBP", "pounds": "GBP", "chf": "CHF", "franchi": "CHF", "francs": "CHF", "jpy": "JPY", "yen": "JPY", "¥": "JPY",
        "cny": "CNY", "yuan": "CNY", "cad": "CAD", "aud": "AUD", "sek": "SEK", "nok": "NOK", "dkk": "DKK", "pln": "PLN", "zloty": "PLN", "czk": "CZK",
        "huf": "HUF", "ron": "RON", "lei": "RON", "try": "TRY", "lire": "TRY", "inr": "INR", "rupie": "INR", "rupees": "INR", "brl": "BRL", "krw": "KRW", "won": "KRW"
    ]
    /// "20 usd in eur", "$20 in euro"
    static func money(_ line: String) -> NotchyIntent? {
        let sign = parts(line, #"^([$€£¥]) ?([\d.,]+) (?:in|a|to|into|=) ([^\d\s]+)\??$"#).map { [$0[1], $0[0], $0[2]] }
        guard let p = sign ?? parts(line), p.count == 3, let n = number(p[0]), let from = money[p[1]], let to = money[p[2]], from != to else { return nil }
        return .money(amount: n, from: from, to: to)
    }
}
