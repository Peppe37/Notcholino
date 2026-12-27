// SPDX-License-Identifier: GPL-3.0-only
import Foundation

/// Things Notchy can find out by itself before it answers, so it is not blind: what time it is, and the weather. They are decided
/// by plain rules on the words of the question (no AI call to decide), they use free services that need no key, and only what is
/// needed leaves the Mac: the name of a place, to Open-Meteo. The result is a few lines added to the question.
enum NotchyTools {
    private static let weatherWords = ["meteo", "weather", "forecast", "previsioni", "piove", "pioggia", "rain", "temperatura", "temperature",
                                       "che tempo", "com'è il tempo", "com'e il tempo", "how's the weather", "fa caldo", "fa freddo",
                                       "nuvol", "sole", "soleggiato", "neve", "snow", "vento", "wind", "ombrello", "umbrella", "gradi", "degrees"]

    static func asksAboutWeather(_ text: String) -> Bool {
        let t = text.lowercased()
        return weatherWords.contains { t.contains($0) }
    }

    /// Lines to add to a question: always the date and time, plus the weather when the question is about it
    static func context(for text: String) async -> String {
        let now = Date()
        let f = DateFormatter()
        f.dateFormat = "EEEE d MMMM yyyy, HH:mm"
        f.locale = Locale(identifier: "en_US")
        var lines = ["Now: \(f.string(from: now)) (\(TimeZone.current.identifier))."]
        if asksAboutWeather(text) { lines.append(await weather(for: text)) }
        return lines.joined(separator: "\n")
    }

    // MARK: Weather (Open-Meteo: free, no key)

    private static func weather(for text: String) async -> String {
        let place = placeName(in: text) ?? NotchySettings.shared.homeCity.trimmingCharacters(in: .whitespaces)
        guard !place.isEmpty else {
            return "Weather: the user did not say where and has no city set. Ask for a place, or tell them they can set their city in Settings → Notchy → Day & email."
        }
        do {
            guard let spot = try await geocode(place) else { return "Weather: no place called \"\(place)\" was found." }
            let report = try await forecast(spot)
            return "Weather for \(spot.name)\(spot.region.isEmpty ? "" : ", \(spot.region)") (from Open-Meteo):\n\(report)"
        } catch {
            return "Weather: could not be fetched right now (\(error.localizedDescription))."
        }
    }

    /// The weather as an answer, without an AI
    static func weatherReply(for text: String) async -> String {
        let place = placeName(in: text) ?? lastWords(of: text) ?? NotchySettings.shared.homeCity.trimmingCharacters(in: .whitespaces)
        guard !place.isEmpty else { return String(localized: "Which city? Write “weather Rome”, or set your city in Settings → Notchy.") }
        do {
            guard let spot = try await geocode(place) else { return String(localized: "There is no place called \(place).") }
            return "\(spot.name)\(spot.region.isEmpty ? "" : ", \(spot.region)")\n" + (try await forecast(spot, dates: false))
        } catch { return String(localized: "The weather could not be read right now: \(error.localizedDescription)") }
    }

    /// "meteo Bari": the place is all that is left
    private static func lastWords(of text: String) -> String? {
        let gone: Set<String> = ["meteo", "weather", "forecast", "previsioni", "che", "tempo", "fa", "piove", "pioverà", "oggi", "domani", "today", "tomorrow", "will", "it", "rain", "is", "raining", "the"]
        let left = text.replacingOccurrences(of: "[?!.,;:]", with: " ", options: .regularExpression).split(separator: " ").filter { !gone.contains($0.lowercased()) }
        return left.isEmpty ? nil : left.joined(separator: " ")
    }

    /// What time it is somewhere else, and how far that is from here
    static func clock(in place: String) async throws -> String {
        guard let spot = try await geocode(place), let zone = spot.zone.flatMap(TimeZone.init(identifier:)) else { return String(localized: "There is no place called \(place).") }
        let f = DateFormatter(); f.timeZone = zone; f.setLocalizedDateFormatFromTemplate("EEE HH:mm")
        let hours = Double(zone.secondsFromGMT() - TimeZone.current.secondsFromGMT()) / 3600
        let gap: String
        switch hours {
        case 0:  gap = String(localized: "Same time as here")
        case 1:  gap = String(localized: "1 hour ahead of you")
        case -1: gap = String(localized: "1 hour behind you")
        case 1...: gap = String(localized: "\(NotchySums.write(hours)) hours ahead of you")
        default:   gap = String(localized: "\(NotchySums.write(-hours)) hours behind you")
        }
        return String(localized: "\(f.string(from: Date())) in \(spot.name)") + "\n" + gap
    }

    /// The European Central Bank's rates of the day (frankfurter.dev, no key). Only the two currencies leave the Mac.
    static func exchange(_ amount: Double, from: String, to: String) async throws -> String {
        var c = URLComponents(string: "https://api.frankfurter.dev/v1/latest")!
        c.queryItems = [URLQueryItem(name: "base", value: from), URLQueryItem(name: "symbols", value: to)]
        let (data, _) = try await URLSession.shared.data(from: c.url!)
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any], let rate = (json["rates"] as? [String: Any])?[to] as? Double else {
            throw NotchyAIError(message: String(localized: "The exchange rate could not be read right now."))
        }
        let f = NumberFormatter(); f.numberStyle = .currency; f.currencyCode = to
        return "\(f.string(from: NSNumber(value: amount * rate)) ?? NotchySums.write(amount * rate))\n"
            + String(localized: "1 \(from) = \(NotchySums.write(rate)) \(to), European Central Bank, \(json["date"] as? String ?? "")")
    }

    /// "che tempo fa a Palo del Colle domani" → "Palo del Colle". Looks for a place after a preposition, stopping at time words.
    static func placeName(in text: String) -> String? {
        let stops = ["oggi", "domani", "dopodomani", "stasera", "stanotte", "stamattina", "adesso", "ora", "today", "tomorrow", "tonight", "now", "this", "next", "questa", "settimana", "week"]
        let cleaned = text.replacingOccurrences(of: "[?!.,;:]", with: " ", options: .regularExpression)
        let words = cleaned.split(separator: " ").map(String.init)
        let prepositions: Set<String> = ["a", "ad", "in", "at", "for", "di", "per", "nel", "nella", "su", "near", "vicino"]
        // The last preposition that is followed by something that is not a time word
        for i in stride(from: words.count - 2, through: 0, by: -1) where prepositions.contains(words[i].lowercased()) {
            var name: [String] = []
            for w in words[(i + 1)...] {
                if stops.contains(w.lowercased()) { break }
                name.append(w)
            }
            let place = name.joined(separator: " ")
            if !place.isEmpty, !["me", "casa", "home", "qui", "here", "my", "mio"].contains(place.lowercased()) { return place }
        }
        return nil
    }

    private struct Spot { let name: String; let region: String; let lat: Double; let lon: Double; let zone: String? }

    private static func geocode(_ place: String) async throws -> Spot? {
        // The name as said, then without its last word (a stray "domani" or "adesso" would make it fail)
        var candidates = [place]
        let parts = place.split(separator: " ")
        if parts.count > 1 { candidates.append(parts.dropLast().joined(separator: " ")) }
        for name in candidates {
            var c = URLComponents(string: "https://geocoding-api.open-meteo.com/v1/search")!
            c.queryItems = [URLQueryItem(name: "name", value: name), URLQueryItem(name: "count", value: "1"),
                            URLQueryItem(name: "language", value: Locale.current.language.languageCode?.identifier ?? "en")]
            let (data, _) = try await URLSession.shared.data(from: c.url!)
            if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let r = (json["results"] as? [[String: Any]])?.first,
               let lat = r["latitude"] as? Double, let lon = r["longitude"] as? Double {
                return Spot(name: r["name"] as? String ?? name, region: (r["admin1"] as? String) ?? (r["country"] as? String) ?? "", lat: lat, lon: lon, zone: r["timezone"] as? String)
            }
        }
        return nil
    }

    private static func forecast(_ s: Spot, dates: Bool = true) async throws -> String {
        var c = URLComponents(string: "https://api.open-meteo.com/v1/forecast")!
        c.queryItems = [
            URLQueryItem(name: "latitude", value: String(s.lat)), URLQueryItem(name: "longitude", value: String(s.lon)),
            URLQueryItem(name: "current", value: "temperature_2m,apparent_temperature,weather_code,wind_speed_10m,precipitation"),
            URLQueryItem(name: "daily", value: "weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max"),
            URLQueryItem(name: "timezone", value: "auto"), URLQueryItem(name: "forecast_days", value: "3"),
        ]
        let (data, _) = try await URLSession.shared.data(from: c.url!)
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { return String(localized: "no data") }
        var lines: [String] = []
        if let cur = json["current"] as? [String: Any] {
            let t = (cur["temperature_2m"] as? Double).map { String(format: "%.0f°C", $0) } ?? "?"
            let feels = (cur["apparent_temperature"] as? Double).map { String(format: "%.0f°C", $0) } ?? "?"
            let wind = (cur["wind_speed_10m"] as? Double).map { String(format: "%.0f km/h", $0) } ?? "?"
            lines.append(String(localized: "Now: \(describe(cur["weather_code"] as? Int)), \(t) (feels \(feels)), wind \(wind)."))
        }
        if let d = json["daily"] as? [String: Any], let days = d["time"] as? [String] {
            let codes = d["weather_code"] as? [Int] ?? [], hi = d["temperature_2m_max"] as? [Double] ?? [], lo = d["temperature_2m_min"] as? [Double] ?? []
            let rain = d["precipitation_probability_max"] as? [Int] ?? []
            for (i, day) in days.enumerated() where i < 3 {
                let label = [String(localized: "Today"), String(localized: "Tomorrow"), String(localized: "Day after tomorrow")][i]
                let title = label + (dates ? " (\(day))" : ""), sky = describe(i < codes.count ? codes[i] : nil)
                let range = "\(i < lo.count ? String(format: "%.0f", lo[i]) : "?")–\(i < hi.count ? String(format: "%.0f", hi[i]) : "?")°C"
                lines.append(String(localized: "\(title): \(sky), \(range), rain chance \(i < rain.count ? "\(rain[i])%" : "?")."))
            }
        }
        return lines.joined(separator: "\n")
    }

    /// WMO weather codes in a few words
    private static func describe(_ code: Int?) -> String {
        switch code ?? -1 {
        case 0: return String(localized: "clear sky")
        case 1: return String(localized: "mostly clear")
        case 2: return String(localized: "partly cloudy")
        case 3: return String(localized: "overcast")
        case 45, 48: return String(localized: "fog")
        case 51...57: return String(localized: "drizzle")
        case 61...65: return String(localized: "rain")
        case 66, 67: return String(localized: "freezing rain")
        case 71...77: return String(localized: "snow")
        case 80...82: return String(localized: "rain showers")
        case 85, 86: return String(localized: "snow showers")
        case 95...99: return String(localized: "thunderstorm")
        default: return String(localized: "unknown")
        }
    }
}

/// Finds the apps and the folders of this Mac by name
enum NotchyFinder {
    private static let folders: [String: FileManager.SearchPathDirectory] = [
        "downloads": .downloadsDirectory, "download": .downloadsDirectory, "scaricati": .downloadsDirectory, "desktop": .desktopDirectory, "scrivania": .desktopDirectory,
        "documents": .documentDirectory, "documenti": .documentDirectory, "pictures": .picturesDirectory, "immagini": .picturesDirectory, "movies": .moviesDirectory,
        "filmati": .moviesDirectory, "music folder": .musicDirectory, "applications": .applicationDirectory, "applicazioni": .applicationDirectory
    ]

    static func find(_ name: String) -> URL? {
        let wanted = name.lowercased().trimmingCharacters(in: .whitespaces)
        guard !wanted.isEmpty else { return nil }
        if let folder = folders[wanted] { return FileManager.default.urls(for: folder, in: folder == .applicationDirectory ? .localDomainMask : .userDomainMask).first }
        let named = apps()
        return named.first { $0.name == wanted }?.url ?? named.first { $0.name.hasPrefix(wanted) }?.url
            ?? named.first { $0.name.split(separator: " ").contains { $0.hasPrefix(wanted) } }?.url
            ?? named.first { $0.name.contains(wanted) }?.url
    }

    /// By the name in Finder, in the Mac's language, and by the name of the file
    private static func apps() -> [(name: String, url: URL)] {
        let home = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications").path
        let found = ["/Applications", "/System/Applications", "/Applications/Utilities", "/System/Applications/Utilities", "/System/Cryptexes/App/System/Applications", home].flatMap { path in
            ((try? FileManager.default.contentsOfDirectory(at: URL(fileURLWithPath: path), includingPropertiesForKeys: nil)) ?? []).filter { $0.pathExtension == "app" }
        }
        return found.flatMap { url -> [(name: String, url: URL)] in
            let file = url.deletingPathExtension().lastPathComponent.lowercased()
            let shown = FileManager.default.displayName(atPath: url.path).lowercased().replacingOccurrences(of: ".app", with: "")
            return shown == file ? [(file, url)] : [(file, url), (shown, url)]
        }.sorted { $0.name.count < $1.name.count }
    }
}
