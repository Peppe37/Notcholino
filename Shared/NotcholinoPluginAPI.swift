// SPDX-License-Identifier: GPL-3.0-only
import AppKit

/// Version of the plugin API implemented by this build of Notcholino.
/// A plugin whose `apiVersion` differs from this is not loaded.
public let notcholinoPluginAPIVersion = 1

/// Protocol that compiled plugins (.bundle) must implement and export as their principal class.
///
/// This file is compiled into both the app and every plugin, so it must stay Objective-C compatible:
/// values cross the bundle boundary as plain Foundation types (and, for a plugin's own panel, an NSView).
///
/// Menu items returned by `menuItems()` are dictionaries with these keys:
/// - `"id"`          (String)  identifier passed back to `performMenuAction(_:)`
/// - `"title"`       (String)  text of the option
/// - `"checked"`     (Bool)    optional, highlights the option as the current choice
/// - `"destructive"` (Bool)    optional, draws the option in red (e.g. "Turn off")
/// - `"wide"`        (Bool)    optional, the option takes a whole row instead of a small chip (for longer text;
///                   Notcholino 0.11.0 and later, older apps show it as a chip)
/// - `"header"`      (String)  alternatively, a non-clickable section title (no `"id"`)
/// - `"info"`        (String)  alternatively, a read-only row: this is the label, with `"value"` (String) on the right
/// - `"stepper"`     (String)  alternatively, a number the user can change: this is the label. Needs `"id"` and `"value"` (Int),
///                   optional `"unit"` (String), `"min"`, `"max"` and `"step"` (Int, default 1). Minus and plus buttons repeat
///                   while held. Each change calls `performMenuAction("<id>=<new value>")`. (Notcholino 0.10.0 and later.)
/// - `"graph"`       ([Double]) alternatively, a small line graph of these values, drawn across the panel.
///                   Optional with it: `"caption"` (String, shown under the graph) and `"color"` (String, "#RRGGBB").
@objc(NotcholinoPlugin)
public protocol NotcholinoPlugin: NSObjectProtocol {
    /// Must equal `notcholinoPluginAPIVersion`
    var apiVersion: Int { get }
    /// Stable, lowercase identifier (e.g. "caffeinate"), also used as the install folder name
    var pluginIdentifier: String { get }
    var pluginName: String { get }
    var pluginVersion: String { get }
    var pluginAuthor: String { get }
    var pluginDescription: String { get }

    /// Name of an SF Symbol for the Control Center button. May change with the plugin state.
    var controlCenterIcon: String { get }
    /// Whether the plugin is currently doing something; the button is highlighted when true
    var isActive: Bool { get }
    /// Short state text (e.g. "1h 20m left"). It is shown in the plugin's options, not under the button:
    /// every button in the Control Center has the same size and a single label, its name.
    var statusText: String { get }

    /// Options shown when the button is clicked
    func menuItems() -> [[String: Any]]
    /// Called when the user picks an option
    func performMenuAction(_ id: String)

    /// Called before the plugin is removed: release resources here
    @objc optional func pluginWillUnload()

    // MARK: Optional: a richer Control Center button (added in Notcholino 0.8.0; older apps ignore these)

    /// A short text (like "42°") drawn in the button instead of the SF Symbol
    @objc optional var controlCenterLabel: String { get }
    /// Color of the button as "#RRGGBB". Without it the button is orange while active, grey otherwise.
    @objc optional var controlCenterTintColor: String { get }
    /// Implement this to make the button a simple switch: tapping it calls this instead of opening the options
    @objc optional func controlCenterButtonTapped()

    // MARK: Optional: plugins that reach out of the Control Center (added in Notcholino 0.11.0)

    /// True for a plugin that has no button at all: it only shows popups and side icons. Defaults to false.
    @objc optional var controlCenterHidden: Bool { get }
    /// Called once, right after loading. Keep `handler` and call it to show a small popup under the closed notch with
    /// these keys: `"title"` (String), `"subtitle"` (String, optional), `"icon"` (SF Symbol name, optional),
    /// `"color"` ("#RRGGBB", optional), `"seconds"` (Double, optional, default 3). Call it from the main thread.
    @objc optional func setPopupHandler(_ handler: @escaping ([String: Any]) -> Void)
    /// An SF Symbol drawn beside the closed notch while it is not empty (for example while something is recording)
    @objc optional var notchSideIcon: String { get }
    /// Its color as "#RRGGBB". Defaults to white.
    @objc optional var notchSideIconColor: String { get }
    /// A short text (a countdown, say) shown while it is not empty in a strip that makes the closed notch a little longer,
    /// as part of the notch itself. Read about once a second. (Notcholino 0.13.0 and later.)
    @objc optional var notchExtensionText: String { get }
    /// Its color as "#RRGGBB". Defaults to white.
    @objc optional var notchExtensionColor: String { get }

    // MARK: Optional: installed details and stable keyboard actions

    /// Instructions for using the plugin, shown in its installed settings page.
    @objc optional var pluginUsage: String { get }
    /// Persistent options for the installed settings page. Uses the menu item contract (buttons, checked choices and steppers).
    @objc optional func settingsItems() -> [[String: Any]]
    /// Stable menu actions to offer for a user-assigned shortcut: one dictionary with "id" and "title" per action.
    /// The ID must also be present in menuItems() when the action can run. Do not advertise entries tied to live data.
    @objc optional func shortcutActions() -> [[String: String]]

    // MARK: Optional: a view of the plugin's own (added in Notcholino 1.2.0)

    /// A view drawn above the options when the plugin is open in the notch, for what the menu cannot describe (a camera
    /// picture, say). Called each time the plugin is opened; the view leaves its window when the plugin or the notch closes,
    /// which is when it must stop whatever it was doing.
    @objc optional func makePanelView() -> NSView
    /// Height of that view in points, up to 200 (the default is 130). It is 352 points wide. The notch grows to hold it.
    @objc optional var panelHeight: Double { get }

    // MARK: Optional: the level (added in Notcholino 1.6.0)

    /// How full the plugin's glass is, from 0 to 1: time left, a charge, progress. Its button fills up to there, and so does the line
    /// under the closed notch while `notchExtensionText` is not empty. Less than 0 means there is nothing to measure.
    @objc optional var controlCenterLevel: Double { get }
    /// Whether what it measures is moving now. The surface is flat while it is not (a timer on pause). Defaults to `isActive`.
    @objc optional var controlCenterLevelMoves: Bool { get }
    /// The plugin's whole page, drawn by itself: 720 by 208 points, instead of its options. Older apps ignore it and show the options,
    /// so keep `menuItems()` complete. Called each time the page opens; the view leaves its window when it closes, which is when it
    /// must stop whatever it was doing. `Level.swift` has the glass, the colors and the typeface of the notch.
    @objc optional func makePageView() -> NSView

    // MARK: Optional: one more thing to click on the button (added in Notcholino 1.15.0)

    /// A small button in the corner of the plugin's own, for the thing done most often, without opening the page: `"id"` (passed to
    /// `performMenuAction`), `"title"` (what it does, for the pointer and VoiceOver) and `"icon"` (SF Symbol name) or `"image"` (a
    /// template NSImage, about 18 points). Empty means there is none now.
    @objc optional var controlCenterAction: [String: Any] { get }
}
