// SPDX-License-Identifier: GPL-3.0-only
import AppKit
import SwiftUI

/// Crew: what your AI agents are doing, all of them in one place, and a way to answer them without looking for their window.
@objc(CrewExtension)
final class CrewExtension: NSObject, NotcholinoExtension {
    var apiVersion: Int { notcholinoExtensionAPIVersion }
    var extensionIdentifier: String { "crew" }
    var extensionName: String { "Crew" }
    var extensionVersion: String { Bundle(for: CrewExtension.self).infoDictionary?["CFBundleShortVersionString"] as? String ?? "0" }
    var extensionAuthor: String { "Giuseppe" }
    var extensionDescription: String { String(localized: "See what your AI agents are doing, and answer them from the notch.") }
    var extensionSymbol: String { "person.3.fill" }

    private var store: CrewStore { .shared }

    func setHost(_ host: NotcholinoHost) {
        store.say = { host.showPopup($0) }
        store.showWing = { host.setWingVisible($0) }
        store.holdOpen = { host.setNotchOpen($0) }
        store.openSettings = { host.openSettings() }
    }

    func extensionDidEnable() { store.start() }
    func extensionWillUnload() { store.stop() }

    func makePageView() -> NSView { LevelHost(rootView: CrewPage()) }
    func makeSettingsView() -> NSView { let v = NSHostingView(rootView: CrewSettings()); v.sizingOptions = []; return v }
    func makeWingView() -> NSView { CrewLightsView(following: store) }

    func shortcutActions() -> [[String: String]] {
        [["id": "show", "title": String(localized: "Show the agents, or put them away")], ["id": "go", "title": String(localized: "Go to the agent that needs you")],
         ["id": "allow", "title": String(localized: "Allow what is asked (shows it first)")], ["id": "deny", "title": String(localized: "Deny what is asked (shows it first)")]]
    }
    func performShortcut(_ id: String) { store.shortcut(id) }
}
