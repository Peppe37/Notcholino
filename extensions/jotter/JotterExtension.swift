// SPDX-License-Identifier: GPL-3.0-only
import AppKit
import SwiftUI

/// Jotter: sticky notes in the notch. A note starts here and stays here; it goes to Apple Notes only if you say so.
@objc(JotterExtension)
final class JotterExtension: NSObject, NotcholinoExtension {
    var apiVersion: Int { notcholinoExtensionAPIVersion }
    var extensionIdentifier: String { "jotter" }
    var extensionName: String { "Jotter" }
    var extensionVersion: String { Bundle(for: JotterExtension.self).infoDictionary?["CFBundleShortVersionString"] as? String ?? "0" }
    var extensionAuthor: String { "Giuseppe" }
    var extensionDescription: String { "Sticky notes in the notch, with a button to save the good ones to Apple Notes." }
    var extensionSymbol: String { "note.text" }

    func makePageView() -> NSView { let v = NSHostingView(rootView: JotterPage()); v.sizingOptions = []; return v }
    func makeSettingsView() -> NSView { let v = NSHostingView(rootView: JotterSettings()); v.sizingOptions = []; return v }
    func extensionWillUnload() { JotterStore.shared.close() }
}
