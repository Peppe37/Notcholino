// SPDX-License-Identifier: GPL-3.0-only
import Foundation

struct DrizzlePlace: Codable, Equatable, Identifiable {
    var name: String, region: String, latitude: Double, longitude: Double
    var id: String { "\(latitude),\(longitude)" }
}

/// The weather of one place, as Open-Meteo tells it
struct DrizzleSky: Equatable {
    struct Hour: Equatable { var date: Date, degrees: Double, rain: Double, code: Int, isDay: Bool }
    var degrees: Double, feels: Double, code: Int, isDay: Bool
    var low: Double, high: Double
    var sunrise: Date?, sunset: Date?
    /// From this hour on; rain is the chance of it, from 0 to 1
    var hours: [Hour]
    var read: Date

    static func parse(_ data: Data, now: Date = Date()) -> DrizzleSky? {
        guard let all = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let current = all["current"] as? [String: Any], let hourly = all["hourly"] as? [String: Any], let daily = all["daily"] as? [String: Any],
              let degrees = number(current["temperature_2m"]), let times = hourly["time"] as? [Any] else { return nil }
        func list(_ of: [String: Any], _ key: String) -> [Double?] { (of[key] as? [Any] ?? []).map(number) }
        let t = list(hourly, "temperature_2m"), rain = list(hourly, "precipitation_probability"), code = list(hourly, "weather_code"), day = list(hourly, "is_day")
        var hours: [Hour] = []
        for (i, time) in times.enumerated() {
            guard let s = number(time), i < t.count, let degrees = t[i] else { continue }
            func at(_ l: [Double?]) -> Double { i < l.count ? l[i] ?? 0 : 0 }
            hours.append(Hour(date: Date(timeIntervalSince1970: s), degrees: degrees, rain: at(rain) / 100, code: Int(at(code)), isDay: at(day) > 0))
        }
        let coming = hours.filter { $0.date > now.addingTimeInterval(-3600) }
        func first(_ key: String) -> Double? { list(daily, key).first ?? nil }
        return DrizzleSky(degrees: degrees, feels: number(current["apparent_temperature"]) ?? degrees, code: Int(number(current["weather_code"]) ?? 0), isDay: (number(current["is_day"]) ?? 1) > 0,
                          low: first("temperature_2m_min") ?? degrees, high: first("temperature_2m_max") ?? degrees,
                          sunrise: first("sunrise").map { Date(timeIntervalSince1970: $0) }, sunset: first("sunset").map { Date(timeIntervalSince1970: $0) },
                          hours: Array(coming.prefix(24)), read: now)
    }
    private static func number(_ v: Any?) -> Double? { (v as? NSNumber)?.doubleValue }

    /// The first hour, in the next `within`, when rain or snow is likely
    func rain(within hours: Int, from now: Date) -> Hour? {
        self.hours.first { $0.date > now.addingTimeInterval(-3600) && $0.date <= now.addingTimeInterval(Double(hours) * 3600) && $0.rain >= 0.5 && Self.isWet($0.code) }
    }
    var isWetNow: Bool { Self.isWet(code) }

    static func isWet(_ code: Int) -> Bool { code >= 51 }
    static func isSnow(_ code: Int) -> Bool { (71...77).contains(code) || code == 85 || code == 86 }

    /// The WMO weather codes
    static func words(_ code: Int) -> String {
        switch code {
        case 0: String(localized: "Clear sky")
        case 1: String(localized: "Mostly clear")
        case 2: String(localized: "Some clouds")
        case 3: String(localized: "Cloudy")
        case 45, 48: String(localized: "Fog")
        case 51...57: "Drizzle"
        case 61, 80: String(localized: "Light rain")
        case 63, 66, 81: String(localized: "Rain")
        case 65, 67, 82: String(localized: "Heavy rain")
        case 71...77, 85, 86: String(localized: "Snow")
        case 95...99: String(localized: "Thunderstorm")
        default: String(localized: "Cloudy")
        }
    }
    static func icon(_ code: Int, isDay: Bool) -> String {
        switch code {
        case 0, 1: isDay ? "sun.max" : "moon.stars"
        case 2: isDay ? "cloud.sun" : "cloud.moon"
        case 45, 48: "cloud.fog"
        case 51...57: "cloud.drizzle"
        case 65, 67, 82: "cloud.heavyrain"
        case 61...66, 80, 81: "cloud.rain"
        case 71...77, 85, 86: "cloud.snow"
        case 95...99: "cloud.bolt.rain"
        default: "cloud"
        }
    }
}

/// Open-Meteo: free, no account, no key. It gets the coordinates of the place, or the letters of its name while you look for it.
enum DrizzleClient {
    static func forecastURL(_ p: DrizzlePlace) -> URL {
        var c = URLComponents(string: "https://api.open-meteo.com/v1/forecast")!
        c.queryItems = [.init(name: "latitude", value: String(p.latitude)), .init(name: "longitude", value: String(p.longitude)),
                        .init(name: "current", value: "temperature_2m,apparent_temperature,weather_code,is_day"),
                        .init(name: "hourly", value: "temperature_2m,precipitation_probability,weather_code,is_day"),
                        .init(name: "daily", value: "temperature_2m_max,temperature_2m_min,sunrise,sunset"),
                        .init(name: "timeformat", value: "unixtime"), .init(name: "timezone", value: "auto"), .init(name: "forecast_days", value: "2")]
        return c.url!
    }
    static func sky(at p: DrizzlePlace) async -> DrizzleSky? {
        guard let (data, _) = try? await URLSession.shared.data(for: URLRequest(url: forecastURL(p), timeoutInterval: 15)) else { return nil }
        return DrizzleSky.parse(data)
    }
    /// Nil when there is no answer, empty when there is no such place
    static func places(_ text: String) async -> [DrizzlePlace]? {
        var c = URLComponents(string: "https://geocoding-api.open-meteo.com/v1/search")!
        c.queryItems = [.init(name: "name", value: text), .init(name: "count", value: "4"), .init(name: "language", value: Locale.current.language.languageCode?.identifier ?? "en")]
        guard let (data, _) = try? await URLSession.shared.data(for: URLRequest(url: c.url!, timeoutInterval: 15)) else { return nil }
        return parsePlaces(data)
    }
    static func parsePlaces(_ data: Data) -> [DrizzlePlace]? {
        guard let all = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        return (all["results"] as? [[String: Any]] ?? []).compactMap { r in
            guard let name = r["name"] as? String, let lat = r["latitude"] as? Double, let lon = r["longitude"] as? Double else { return nil }
            return DrizzlePlace(name: name, region: [r["admin1"] as? String, r["country"] as? String].compactMap { $0 }.joined(separator: ", "), latitude: lat, longitude: lon)
        }
    }
}
