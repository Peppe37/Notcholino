// SPDX-License-Identifier: GPL-3.0-only
import Foundation

/// A place and its clock
struct JetlagCity: Codable, Equatable, Identifiable {
    var name: String, zone: String
    var id: String { zone + name }
    var timeZone: TimeZone { TimeZone(identifier: zone) ?? .current }

    /// "America/Argentina/Buenos_Aires" is Buenos Aires
    static func name(of zone: String) -> String { (zone.split(separator: "/").last.map(String.init) ?? zone).replacingOccurrences(of: "_", with: " ") }

    /// Large cities that share the clock of another one, so they are not in the system's list
    private static let more = ["Milan": "Europe/Rome", "Naples": "Europe/Rome", "Florence": "Europe/Rome", "Turin": "Europe/Rome", "Bari": "Europe/Rome", "Barcelona": "Europe/Madrid",
        "Munich": "Europe/Berlin", "Hamburg": "Europe/Berlin", "Frankfurt": "Europe/Berlin", "Geneva": "Europe/Zurich", "Lyon": "Europe/Paris", "Manchester": "Europe/London",
        "Edinburgh": "Europe/London", "Porto": "Europe/Lisbon", "San Francisco": "America/Los_Angeles", "Seattle": "America/Los_Angeles", "Las Vegas": "America/Los_Angeles",
        "San Diego": "America/Los_Angeles", "Washington": "America/New_York", "Boston": "America/New_York", "Miami": "America/New_York", "Atlanta": "America/New_York",
        "Philadelphia": "America/New_York", "Austin": "America/Chicago", "Dallas": "America/Chicago", "Houston": "America/Chicago", "Montreal": "America/Toronto",
        "Rio de Janeiro": "America/Sao_Paulo", "Beijing": "Asia/Shanghai", "Shenzhen": "Asia/Shanghai", "Osaka": "Asia/Tokyo", "Kyoto": "Asia/Tokyo", "Mumbai": "Asia/Kolkata",
        "Delhi": "Asia/Kolkata", "Bangalore": "Asia/Kolkata", "Hanoi": "Asia/Ho_Chi_Minh", "Abu Dhabi": "Asia/Dubai", "Tel Aviv": "Asia/Jerusalem", "Cape Town": "Africa/Johannesburg",
        "Canberra": "Australia/Sydney", "Wellington": "Pacific/Auckland"]

    static let all: [JetlagCity] = (TimeZone.knownTimeZoneIdentifiers.filter { $0.contains("/") }.map { JetlagCity(name: name(of: $0), zone: $0) }
        + more.map { JetlagCity(name: $0.key, zone: $0.value) }).sorted { $0.name < $1.name }

    static func find(_ text: String) -> [JetlagCity] {
        let q = text.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return [] }
        let loose: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive]
        func fits(_ s: String, _ options: String.CompareOptions) -> Bool { s.range(of: q, options: loose.union(options)) != nil }
        let first = all.filter { fits($0.name, .anchored) }
        return Array((first + all.filter { fits($0.name, []) && !first.contains($0) }).prefix(5))
    }

    /// "+8 h", "-4:30 h", or nothing where it is the same time as here
    func difference(at date: Date, from here: TimeZone = .current) -> String {
        let minutes = (timeZone.secondsFromGMT(for: date) - here.secondsFromGMT(for: date)) / 60
        guard minutes != 0 else { return String(localized: "same time") }
        let m = abs(minutes)
        return (minutes > 0 ? "+" : "-") + "\(m / 60)" + (m % 60 == 0 ? "" : String(format: ":%02d", m % 60)) + " h"
    }

    /// 0 to 24
    func hour(at date: Date) -> Double {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = timeZone
        let p = cal.dateComponents([.hour, .minute], from: date)
        return Double(p.hour ?? 0) + Double(p.minute ?? 0) / 60
    }
    /// Somebody there is likely up
    func isUp(at date: Date) -> Bool { let h = hour(at: date); return h >= 8 && h < 22 }

    /// -1 yesterday, 1 tomorrow
    func day(at date: Date, from here: TimeZone = .current) -> Int {
        func day(_ zone: TimeZone) -> Int { Int((date.timeIntervalSince1970 + Double(zone.secondsFromGMT(for: date))) / 86400) }
        return day(timeZone) - day(here)
    }
}
