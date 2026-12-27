// SPDX-License-Identifier: GPL-3.0-only
import AppKit

/// Jetlag shows the time where your people are, and what time it will be there when it is some other time here.
@objc(JetlagPlugin)
final class JetlagPlugin: NSObject, NotcholinoPlugin {

    // MARK: Plugin info

    var apiVersion: Int { notcholinoPluginAPIVersion }
    var pluginIdentifier: String { "jetlag" }
    var pluginName: String { "Jetlag" }
    var pluginVersion: String { Bundle(for: JetlagPlugin.self).infoDictionary?["CFBundleShortVersionString"] as? String ?? "0" }
    var pluginAuthor: String { "Giuseppe" }
    var pluginDescription: String { String(localized: "The time in other cities, and a slider to find an hour that suits everybody.") }

    let cities = JetlagCities()

    // MARK: Button

    var isActive: Bool { false }
    var controlCenterIcon: String { "globe" }
    var controlCenterLabel: String { cities.list.first.map { JetlagCities.time(Date(), in: $0) } ?? "" }
    var controlCenterLevel: Double { cities.list.first.map { $0.hour(at: Date()) / 24 } ?? 0 }
    var controlCenterLevelMoves: Bool { false }
    var statusText: String { cities.list.first?.name ?? "" }
    func makePageView() -> NSView { LevelHost(rootView: JetlagPage(cities: cities)) }

    // MARK: Options

    func menuItems() -> [[String: Any]] {
        let now = Date()
        return cities.list.map { ["info": "\($0.name), \($0.difference(at: now))", "value": JetlagCities.time(now, in: $0)] }
    }
    func performMenuAction(_ id: String) {}
}

final class JetlagCities: ObservableObject {
    static let most = 4
    @Published private(set) var list: [JetlagCity] { didSet { UserDefaults.standard.set(try? JSONEncoder().encode(list), forKey: "plugin.jetlag.cities") } }

    init() {
        let saved = UserDefaults.standard.data(forKey: "plugin.jetlag.cities").flatMap { try? JSONDecoder().decode([JetlagCity].self, from: $0) }
        list = saved ?? [JetlagCity(name: "New York", zone: "America/New_York"), JetlagCity(name: "Tokyo", zone: "Asia/Tokyo")].filter { $0.zone != TimeZone.current.identifier }
    }

    func add(_ city: JetlagCity) { if !list.contains(city), list.count < Self.most { list.append(city) } }
    func remove(_ city: JetlagCity) { list.removeAll { $0 == city } }
    func first(_ city: JetlagCity) { list.removeAll { $0 == city }; list.insert(city, at: 0) }

    private static var formats: [String: DateFormatter] = [:]
    static func time(_ date: Date, in city: JetlagCity) -> String {
        let f = formats[city.zone] ?? { let f = DateFormatter(); f.timeStyle = .short; f.timeZone = city.timeZone; formats[city.zone] = f; return f }()
        return f.string(from: date)
    }
}
