// SPDX-License-Identifier: GPL-3.0-only
import AppKit

/// Drizzle is the weather: the temperature on the button, the next hours on its page, and a word before it rains
@objc(DrizzlePlugin)
final class DrizzlePlugin: NSObject, NotcholinoPlugin {

    // MARK: Plugin info

    var apiVersion: Int { notcholinoPluginAPIVersion }
    var pluginIdentifier: String { "drizzle" }
    var pluginName: String { "Drizzle" }
    var pluginVersion: String { Bundle(for: DrizzlePlugin.self).infoDictionary?["CFBundleShortVersionString"] as? String ?? "0" }
    var pluginAuthor: String { "Giuseppe" }
    var pluginDescription: String { String(localized: "The weather where you are, and a word before it rains.") }

    let weather = DrizzleWeather()
    func setPopupHandler(_ handler: @escaping ([String: Any]) -> Void) { weather.say = handler }

    // MARK: Button

    var isActive: Bool { false }
    var controlCenterIcon: String { weather.sky.map { DrizzleSky.icon($0.code, isDay: $0.isDay) } ?? "cloud.sun" }
    var controlCenterLabel: String { weather.sky.map { weather.degrees($0.degrees) } ?? "" }
    /// The chance of rain in the next hours
    var controlCenterLevel: Double { weather.sky?.hours.prefix(6).map(\.rain).max() ?? 0 }
    var controlCenterLevelMoves: Bool { weather.sky?.isWetNow ?? false }
    var statusText: String { weather.sky.map { DrizzleSky.words($0.code) } ?? "" }
    func makePageView() -> NSView { LevelHost(rootView: DrizzlePage(weather: weather)) }

    // MARK: Options

    func menuItems() -> [[String: Any]] {
        guard let place = weather.place, let sky = weather.sky else { return settingsItems() }
        return [["info": place.name, "value": String(localized: "\(weather.degrees(sky.degrees)), \(DrizzleSky.words(sky.code).lowercased())")],
                ["info": String(localized: "Today"), "value": String(localized: "\(weather.degrees(sky.low)) to \(weather.degrees(sky.high))")]] + settingsItems()
    }
    func settingsItems() -> [[String: Any]] {
        [["id": "warn", "title": String(localized: "Tell me before it rains"), "checked": weather.warns, "wide": true],
         ["header": String(localized: "Degrees")], ["id": "c", "title": String(localized: "Celsius"), "checked": !weather.fahrenheit], ["id": "f", "title": String(localized: "Fahrenheit"), "checked": weather.fahrenheit]]
    }
    func performMenuAction(_ id: String) {
        switch id {
        case "warn": weather.warns.toggle()
        case "c": weather.fahrenheit = false
        case "f": weather.fahrenheit = true
        default: break
        }
    }
    func pluginWillUnload() { weather.close() }
}

final class DrizzleWeather: ObservableObject {
    private let d = UserDefaults.standard
    @Published private(set) var place: DrizzlePlace? { didSet { d.set(try? JSONEncoder().encode(place), forKey: "plugin.drizzle.place") } }
    @Published private(set) var sky: DrizzleSky?
    @Published private(set) var failed = false
    @Published var warns: Bool { didSet { d.set(warns, forKey: "plugin.drizzle.warns") } }
    @Published var fahrenheit: Bool { didSet { d.set(fahrenheit, forKey: "plugin.drizzle.fahrenheit") } }
    var say: ([String: Any]) -> Void = { _ in }
    private var timer: Timer?
    private var warned = Date.distantPast

    init() {
        place = d.data(forKey: "plugin.drizzle.place").flatMap { try? JSONDecoder().decode(DrizzlePlace.self, from: $0) }
        warns = d.object(forKey: "plugin.drizzle.warns") as? Bool ?? true
        fahrenheit = d.object(forKey: "plugin.drizzle.fahrenheit") as? Bool ?? (Locale.current.measurementSystem == .us)
        if place != nil { run() }
    }

    func choose(_ p: DrizzlePlace) { place = p; sky = nil; warned = .distantPast; run() }
    func close() { timer?.invalidate(); timer = nil }

    /// Twice an hour
    private func run() {
        close(); load()
        let t = Timer(timeInterval: 1800, repeats: true) { [weak self] _ in self?.load() }
        t.tolerance = 120
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    /// Old news (the Mac slept, there was no network) are asked for again when the page opens
    func refresh() { if sky.map({ Date().timeIntervalSince($0.read) > 1200 }) ?? true { load() } }

    func load() {
        guard let place else { return }
        Task { @MainActor [weak self] in
            let new = await DrizzleClient.sky(at: place)
            guard let self, self.place == place else { return }
            self.failed = new == nil
            if let new { self.sky = new; self.warn(new) }
        }
    }

    private func warn(_ sky: DrizzleSky) {
        let now = Date()
        // Once for each rain, and not when it is already raining: one can see that
        guard warns, !sky.isWetNow, now.timeIntervalSince(warned) > 6 * 3600, let hour = sky.rain(within: 2, from: now) else { return }
        warned = now
        let what = DrizzleSky.isSnow(hour.code) ? String(localized: "Snow") : String(localized: "Rain")
        say(["title": hour.date <= now ? "\(what) soon" : String(localized: "\(what) around \(hour.date.formatted(date: .omitted, time: .shortened))"),
             "subtitle": String(localized: "\(Int((hour.rain * 100).rounded()))% likely in \(place?.name ?? "")"), "icon": DrizzleSky.isSnow(hour.code) ? "cloud.snow.fill" : "umbrella.fill", "seconds": 6.0])
    }

    func degrees(_ celsius: Double) -> String {
        let n = Int((fahrenheit ? celsius * 9 / 5 + 32 : celsius).rounded())
        return "\(n)°"
    }

    #if DEBUG
    func demo(_ p: DrizzlePlace?, _ s: DrizzleSky?) { close(); place = p; sky = s }
    #endif
}
