// SPDX-License-Identifier: GPL-3.0-only
import AppKit
import SwiftUI

/// Prompter: what you want to say, scrolling right under the camera, so you can read it and still look at people.
@objc(PrompterExtension)
final class PrompterExtension: NSObject, NotcholinoExtension {
    var apiVersion: Int { notcholinoExtensionAPIVersion }
    var extensionIdentifier: String { "prompter" }
    var extensionName: String { "Prompter" }
    var extensionVersion: String { Bundle(for: PrompterExtension.self).infoDictionary?["CFBundleShortVersionString"] as? String ?? "0" }
    var extensionAuthor: String { "Giuseppe" }
    var extensionDescription: String { String(localized: "A teleprompter right under the camera, scrolling at the speed you speak.") }
    var extensionSymbol: String { "text.alignleft" }

    func setHost(_ host: NotcholinoHost) {
        PrompterStore.shared.holdOpen = { host.setNotchOpen($0) }
        PrompterStore.shared.say = { host.showPopup(["title": $0, "subtitle": $1, "icon": "text.alignleft", "seconds": 4.0, "opensPage": true]) }
    }

    func makePageView() -> NSView { LevelHost(rootView: PrompterPage()) }
    func makeSettingsView() -> NSView { let v = NSHostingView(rootView: PrompterSettings()); v.sizingOptions = []; return v }
    func extensionWillUnload() { PrompterStore.shared.stop(); PrompterStore.shared.flush() }

    func shortcutActions() -> [[String: String]] {
        [["id": "toggle", "title": String(localized: "Start, pause or go on")], ["id": "back", "title": String(localized: "Go back 5 seconds")], ["id": "stop", "title": String(localized: "Close the prompter")]]
    }

    func performShortcut(_ id: String) {
        switch id {
        case "toggle": PrompterStore.shared.toggle()
        case "back": PrompterStore.shared.back()
        case "stop": PrompterStore.shared.stop()
        default: break
        }
    }
}
