// SPDX-License-Identifier: GPL-3.0-only
import SwiftUI
import EventKit

// MARK: - Settings window

struct ContentView: View {
    @ObservedObject private var router = SettingsRouter.shared

    var body: some View {
        NavigationSplitView {
            List(SettingsRouter.Page.allCases) { page in
                let selected = (router.page ?? .notch) == page
                Button { router.page = page; router.path = [] } label: {
                    Label(translated(page.rawValue), systemImage: page.icon)
                        .foregroundStyle(selected ? Color.primary : Color.secondary)
                        .frame(maxWidth: .infinity, minHeight: 32, alignment: .leading)
                        .padding(.horizontal, 8)
                        .background(Color.black.opacity(selected ? 0.08 : 0), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
                .listRowInsets(EdgeInsets(top: 1, leading: 0, bottom: 1, trailing: 0))
                .listRowSeparator(.hidden)
            }
            .navigationSplitViewColumnWidth(min: 210, ideal: 220, max: 250)
        } detail: {
            NavigationStack(path: $router.path) {
                detail.settingsPage()
                    .navigationDestination(for: String.self) { FunctionSettingsView(id: $0).settingsPage() }
            }
        }
        .frame(minWidth: 820, minHeight: 600)
        .tint(Color.settingsInk)
        .preferredColorScheme(.light)   // Settings is always light, whatever the system uses
    }

    @ViewBuilder private var detail: some View {
        switch router.page {
        case .notch, nil: YourNotchView()
        case .add:        PluginStoreView()
        case .themes:     ThemesView()
        case .levels:     LevelsSettingsView()
        case .alerts:     DevicesSettingsView()
        case .displays:   DisplaysSettingsView()
        case .general:    GeneralSettingsView()
        }
    }
}

extension Color {
    /// What Settings uses where the system would put its blue: the main buttons, the switches, the choice that is on
    static let settingsInk = Color(white: 0.1)
}

private extension View {
    /// White paper behind every page of Settings, instead of the window's own tint
    func settingsPage() -> some View { scrollContentBackground(.hidden).background(Color.white) }
}

// MARK: - General Settings

struct GeneralSettingsView: View {
    @ObservedObject private var launchMgr = LaunchAtLoginManager.shared
    @AppStorage("invertScroll") private var invertScroll = false
    @AppStorage("hoverArea")    private var hoverArea = 0

    var body: some View {
        Form {
            Section {
                Toggle("Launch at login", isOn: $launchMgr.isEnabled)
            }
            Section {
                Picker("Open the notch", selection: $hoverArea) {
                    Text("At the top edge").tag(0)
                    Text("Anywhere on the notch").tag(1)
                }
                Toggle("Invert swipe direction", isOn: $invertScroll)
            } header: {
                Text("Opening and moving around")
            } footer: {
                Text("With the top edge, the notch opens only when the pointer touches the edge of the screen, so reaching for a browser tab doesn't open it. Swipe with two fingers to change page.")
            }
            PermissionsSection()
            AboutSections()
        }
        .formStyle(.grouped)
        .navigationTitle("General")
    }
}

// MARK: - Displays and hiding

struct DisplaysSettingsView: View {
    @AppStorage("displayScreens") private var displayScreens = 0
    @AppStorage("notchWidth")     private var notchWidth: Double = 0
    @AppStorage("notchHeight")    private var notchHeight: Double = 0

    /// While the sliders move, a strip hangs under the notch: it shows how wide and tall the notch is drawn
    private func showSizeSample() {
        PopupCenter.shared.show(icon: "arrow.left.and.right", title: String(localized: "Notch size"), subtitle: String(localized: "Match the real notch"), seconds: 3)
    }

    var body: some View {
        Form {
            Section("Displays") {
                Picker("Show the notch on", selection: $displayScreens) {
                    Text("Main screen only").tag(0)
                    Text("All screens").tag(1)
                }
            }
            HidingSection()
            Section {
                LabeledSlider(label: String(localized: "Width"),  value: $notchWidth,  range: -50...50,  unit: "px", format: "%.0f")
                    .onChange(of: notchWidth) { _ in showSizeSample() }
                LabeledSlider(label: String(localized: "Height"), value: $notchHeight, range: -20...20, unit: "px", format: "%.0f")
                    .onChange(of: notchHeight) { _ in showSizeSample() }
                Button("Reset") { notchWidth = 0; notchHeight = 0 }
                    .disabled(notchWidth == 0 && notchHeight == 0)
            } header: {
                Text("Closed size")
            } footer: {
                Text("Adjust these if the notch looks wider or narrower than the real one. A strip appears under it while you do, to compare. 0 is the measured size.")
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Displays and hiding")
    }
}

// MARK: - Hiding the notch

/// When the notch keeps out of the way (see NotchHiding.swift)
struct HidingSection: View {
    @ObservedObject private var hider = NotchHider.shared

    private struct ChosenApp: Identifiable { let id: String; let name: String; let icon: NSImage }

    private func app(_ id: String) -> ChosenApp {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) else {
            return ChosenApp(id: id, name: id, icon: NSWorkspace.shared.icon(for: .application))
        }
        return ChosenApp(id: id, name: FileManager.default.displayName(atPath: url.path), icon: NSWorkspace.shared.icon(forFile: url.path))
    }

    private var openApps: [ChosenApp] {
        let ids = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular && $0 != .current }.compactMap(\.bundleIdentifier)
        return Set(ids).subtracting(hider.rules.apps).map(app).sorted { $0.name.localizedCompare($1.name) == .orderedAscending }
    }

    private func add(_ id: String?) {
        guard let id, id != Bundle.main.bundleIdentifier, !hider.rules.apps.contains(id) else { return }
        hider.rules.apps.append(id)
    }

    private func choose() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.allowsMultipleSelection = true
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.prompt = String(localized: "Add")
        guard panel.runModal() == .OK else { return }
        panel.urls.forEach { add(Bundle(url: $0)?.bundleIdentifier) }
    }

    var body: some View {
        Section {
            Toggle("Hide in full screen", isOn: $hider.rules.inFullScreen)
            HStack {
                Text("Hide while an app is in front")
                Spacer()
                Menu("Add app") {
                    ForEach(openApps) { open in
                        Button { add(open.id) } label: { Text(open.name) }
                    }
                    Divider()
                    Button("Choose from Applications…", action: choose)
                }
                .fixedSize()
            }
            ForEach(hider.rules.apps.map(app)) { chosen in
                HStack(spacing: 8) {
                    Image(nsImage: chosen.icon).resizable().frame(width: 20, height: 20).accessibilityHidden(true)
                    Text(chosen.name).lineLimit(1)
                    Spacer()
                    Button { hider.rules.apps.removeAll { $0 == chosen.id } } label: { Image(systemName: "minus.circle") }
                        .buttonStyle(.borderless)
                        .help("Stop hiding the notch in \(chosen.name)")
                        .accessibilityLabel("Stop hiding the notch in \(chosen.name)")
                }
            }
        } header: {
            Text("Hiding")
        } footer: {
            Text("While hidden, the notch doesn't open when you point at it and shows no messages, music or icons. Volume and brightness, keyboard shortcuts and extensions you start still work.")
        }
    }
}

// MARK: - System HUD access

/// Explains and fixes the Accessibility permission needed to hide the macOS volume/brightness HUD
struct SystemHUDAccessSection: View {
    @ObservedObject private var keys = MediaKeyInterceptor.shared

    var body: some View {
        Section {
            if keys.isActive {
                Label("The macOS volume and brightness HUD is hidden", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green)
            } else {
                Label("The macOS HUD may still show next to Notcholino's", systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                HStack {
                    Button("Authorize") { PermissionsManager.shared.requestAccessibility() }
                    Button("Open Settings") { PermissionsManager.shared.openSettings(.accessibility) }
                }
            }
        } footer: {
            Text("To replace the macOS HUD, Notcholino handles the volume and brightness keys, which needs Accessibility. If System Settings shows it as on and this page doesn't, click Authorize to renew it.")
        }
    }
}

// MARK: - Volume and brightness

struct LevelsSettingsView: View {
    @AppStorage("soundEnabled")    private var sound = true
    @AppStorage("soundTheme")      private var soundTheme = 1
    @AppStorage("soundShowText")   private var soundText = true
    @AppStorage("displayEnabled")  private var display = true
    @AppStorage("displayTheme")    private var displayTheme = 1
    @AppStorage("displayShowText") private var displayText = true

    var body: some View {
        Form {
            Section("Volume") {
                Toggle("Show volume changes in the notch", isOn: $sound)
                    .onChange(of: sound) { _ in updateOSDSuppression() }
                Picker("Bar", selection: $soundTheme) {
                    Text("White").tag(0)
                    Text("Yellow and red when loud").tag(1)
                }
                .disabled(!sound)
                Toggle("Show the percentage", isOn: $soundText).disabled(!sound)
            }
            Section("Brightness") {
                Toggle("Show brightness changes in the notch", isOn: $display)
                    .onChange(of: display) { _ in updateOSDSuppression() }
                Picker("Bar", selection: $displayTheme) {
                    Text("White").tag(0)
                    Text("Yellow").tag(1)
                }
                .disabled(!display)
                Toggle("Show the percentage", isOn: $displayText).disabled(!display)
            }
            SystemHUDAccessSection()
        }
        .formStyle(.grouped)
        .navigationTitle("Volume and brightness")
    }
}

// MARK: - Devices Settings

struct DevicesSettingsView: View {
    @AppStorage("devicePopupBluetooth") private var bluetooth = true
    @AppStorage("devicePopupPower")     private var power = true
    @AppStorage("devicePopupDisks")     private var disks = true
    @AppStorage("devicePopupSeconds")   private var seconds: Double = 4
    @AppStorage("focusMoonEnabled")     private var focusMoon = true
    @ObservedObject private var focus = FocusMonitor.shared
    @State private var btAuth = DeviceMonitor.bluetoothAuthorization

    var body: some View {
        Form {
            Section {
                Toggle("Bluetooth devices (AirPods, mouse, keyboard…)", isOn: $bluetooth)
                    .onChange(of: bluetooth) { _ in DeviceMonitor.shared.refreshBluetooth() }
                if bluetooth && btAuth != .allowedAlways {
                    HStack {
                        Label(btAuth == .notDetermined ? String(localized: "Notcholino needs your permission to see Bluetooth connections") : String(localized: "Bluetooth access is not allowed"),
                              systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                        Spacer()
                        Button(btAuth == .notDetermined ? String(localized: "Authorize") : String(localized: "Open Settings")) { DeviceMonitor.requestBluetoothAccess() }
                    }
                }
                Toggle("Charger plugged in or removed", isOn: $power)
                Toggle("Disks and USB drives", isOn: $disks)
                LabeledSlider(label: String(localized: "Show for"), value: $seconds, range: 2...8, unit: "s", format: "%.0f")
            } header: {
                Text("Popups")
            } footer: {
                Text("A small message hangs under the closed notch when one of these connects. For earbuds it adds the battery when macOS reports it. Bluetooth connections need your permission: click Authorize above.")
            }

            Section {
                Toggle("Show a moon beside the notch", isOn: $focusMoon)
                    .onChange(of: focusMoon) { _ in focus.refresh() }
                if focus.authorization == .authorized && focus.notShared {
                    Label("Allowed, but macOS isn't sharing the Focus status yet. Open System Settings → Focus and allow Notcholino to see it.", systemImage: "info.circle.fill")
                        .foregroundStyle(.orange)
                        .font(.callout)
                }
                if focus.authorization != .authorized {
                    HStack {
                        Label(focus.authorization == .notDetermined ? String(localized: "Notcholino needs your permission to see if a Focus is on") : String(localized: "Focus status is not allowed"),
                              systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                        Spacer()
                        Button(focus.authorization == .notDetermined ? String(localized: "Authorize") : String(localized: "Open Settings")) { focus.requestAccess() }
                    }
                }
            } header: {
                Text("Do Not Disturb")
            } footer: {
                Text("The moon shows for any Focus, because macOS doesn't tell apps which one is on.")
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Devices and Focus")
        .onAppear { focus.refresh(); btAuth = DeviceMonitor.bluetoothAuthorization }
        // A permission granted in the system dialog or in System Settings: pick it up, and start listening
        .onReceive(Timer.publish(every: 2, on: .main, in: .common).autoconnect()) { _ in
            btAuth = DeviceMonitor.bluetoothAuthorization
            DeviceMonitor.shared.refreshBluetooth()
        }
    }
}

// MARK: - Shelf Settings

struct ShelfSettingsView: View {
    @AppStorage("shelfEnabled")   private var enabled = true
    @AppStorage("shelfRetention") private var retention = 0
    @ObservedObject private var shelf = ShelfManager.shared

    var body: some View {
        Form {
            Section {
                Toggle("Show the Shelf", isOn: $enabled)
            } footer: {
                Text("Drag a screenshot or any file to the notch to keep it there, and drag it out when you need it. The page appears while the Shelf holds something.")
            }

            Section {
                Picker("Keep files", selection: $retention) {
                    Text("Until I remove them").tag(0)
                    Text("For 24 hours").tag(1)
                    Text("Until restart").tag(2)
                }
                .onChange(of: retention) { _ in shelf.prune() }
            } footer: {
                Text("\"Until restart\" empties the Shelf each time Notcholino starts.")
            }

            Section {
                LabeledContent("On the Shelf", value: shelf.items.isEmpty ? String(localized: "Nothing") : (shelf.items.count == 1 ? String(localized: "1 item, \(shelf.totalSizeText)") : String(localized: "\(shelf.items.count) items, \(shelf.totalSizeText)")))
                Button("Empty the Shelf", role: .destructive) { shelf.removeAll() }
                    .disabled(shelf.items.isEmpty)
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Shelf")
    }
}

// MARK: - Now Playing Settings

struct NowPlayingSettingsView: View {
    @AppStorage("nowPlayingEnabled")   private var enabled = true
    @AppStorage("npPlayer")            private var player = 0
    @AppStorage("npSystemDetect")      private var systemDetect = true
    @AppStorage("npLeftAccessory")     private var leftAccessory = "shuffle"
    @AppStorage("npRightAccessory")    private var rightAccessory = "repeat"
    @AppStorage("npGradient")          private var gradient = true
    @AppStorage("npRecord")            private var record = false
    @AppStorage("spotifyClientID")     private var spotifyClientID = ""
    @ObservedObject private var spotify = SpotifyAuth.shared

    var body: some View {
        Form {
            Section {
                Toggle("Show Now Playing", isOn: $enabled)
            }

            Section {
                Toggle("Detect any app", isOn: $systemDetect)
                    .onChange(of: systemDetect) { _ in SystemNowPlayingMonitor.shared.apply() }
            } footer: {
                Text("Also show what plays in other apps and in the browser, such as YouTube, Netflix or Podcasts. Shuffle, repeat and like work with Spotify and Apple Music.")
            }

            Section("Look") {
                Picker("Music page", selection: $record) {
                    Text("Filled by the song").tag(false)
                    Text("Turntable").tag(true)
                }
                Picker("Color of the song", selection: $gradient) {
                    Text("Colors of the cover").tag(true)
                    Text("One color").tag(false)
                }
            }

            Section("Music Player") {
                Picker("Default player", selection: $player) {
                    Text("Auto-detect").tag(0)
                    Text("Apple Music").tag(1)
                    Text("Spotify").tag(2)
                }
            }

            Section("Playback Controls") {
                Picker("Left accessory", selection: $leftAccessory) {
                    Text("None").tag("none")
                    Text("Shuffle").tag("shuffle")
                    Text("Repeat").tag("repeat")
                    Text("Like").tag("like")
                    Text("Devices").tag("devices")
                }
                Picker("Right accessory", selection: $rightAccessory) {
                    Text("None").tag("none")
                    Text("Shuffle").tag("shuffle")
                    Text("Repeat").tag("repeat")
                    Text("Like").tag("like")
                    Text("Devices").tag("devices")
                }
            }

            Section {
                HStack {
                    Text(spotify.isConnected ? String(localized: "Connected") : String(localized: "Not connected"))
                        .foregroundStyle(spotify.isConnected ? .green : .secondary)
                    Spacer()
                    if spotify.isConnected {
                        Button("Disconnect") { spotify.disconnect() }
                    } else {
                        Button("Connect") { spotify.connect() }
                    }
                }
                if let err = spotify.lastError {
                    Text(err).font(.caption).foregroundStyle(.red)
                }
                DisclosureGroup("Advanced") {
                    TextField("Custom Client ID", text: $spotifyClientID)
                    Text("Only needed to use your own Spotify app. Redirect URI: \(SpotifyAuth.redirectURI)")
                        .font(.caption).foregroundStyle(.secondary)
                }
            } header: {
                Text("Spotify Likes")
            } footer: {
                Text("Connect your Spotify account to see and change your liked songs.")
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Now Playing")
    }
}

// MARK: - Calendar Settings

struct CalendarSettingsView: View {
    @AppStorage("calendarEnabled") private var enabled = true
    @AppStorage("calendarShowReminders") private var showReminders = true
    @ObservedObject private var calMgr = CalendarManager.shared

    var body: some View {
        Form {
            Section {
                Toggle("Show Calendar", isOn: $enabled)
                Toggle("Show reminders due today", isOn: $showReminders)
                    .onChange(of: showReminders) { _ in calMgr.fetchReminders() }
            }
            if calMgr.hasAccess && !calMgr.availableCalendars.isEmpty {
                Section("Visible Calendars") {
                    ForEach(calMgr.availableCalendars, id: \.calendarIdentifier) { cal in
                        Toggle(isOn: Binding(
                            get: { calMgr.selectedCalendarIDs.contains(cal.calendarIdentifier) },
                            set: { isSelected in
                                if isSelected {
                                    calMgr.selectedCalendarIDs.insert(cal.calendarIdentifier)
                                } else {
                                    calMgr.selectedCalendarIDs.remove(cal.calendarIdentifier)
                                }
                            }
                        )) {
                            HStack {
                                Circle()
                                    .fill(Color(nsColor: NSColor(cgColor: cal.cgColor) ?? .red))
                                    .frame(width: 10, height: 10)
                                Text(cal.title)
                            }
                        }
                    }
                }
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Calendar")
    }
}


// MARK: - About

/// Version, updates and links, at the end of General
struct AboutSections: View {
    @ObservedObject private var updates = UpdateChecker.shared
    @ObservedObject private var installer = AppUpdater.shared
    @AppStorage("updateCheckEnabled") private var checkForUpdates = true

    private static var versionString: String {
        let info = Bundle.main.infoDictionary
        let v = info?["CFBundleShortVersionString"] as? String ?? "?"
        let b = info?["CFBundleVersion"] as? String ?? "?"
        return "\(v) (\(b))"
    }

    var body: some View {
        Group {
            Section("About") {
                LabeledContent("Version", value: Self.versionString)
                LabeledContent("Author",  value: "Giuseppe")
                LabeledContent("License") { Link("GNU GPL 3.0", destination: URL(string: "https://github.com/Peppe37/Notcholino/blob/main/LICENSE")!) }
            }
            Section {
                if let release = updates.available {
                    LabeledContent("Update") {
                        HStack {
                            Link("Version \(release.version) is available", destination: release.url)
                            Button(installer.status ?? String(localized: "Update and restart")) { installer.install(release) }
                                .disabled(installer.isWorking)
                        }
                    }
                    if let failure = installer.failure {
                        Text(failure).font(.caption).foregroundStyle(.orange)
                    }
                } else if checkForUpdates {
                    LabeledContent("Update", value: updates.lastChecked == nil ? String(localized: "Not checked yet") : String(localized: "You have the latest version"))
                }
                Toggle("Check for new versions", isOn: $checkForUpdates)
                Button(updates.isChecking ? String(localized: "Checking…") : String(localized: "Check now")) { Task { await updates.check() } }
                    .disabled(updates.isChecking)
            } footer: {
                Text("Notcholino checks GitHub once a day. Nothing is downloaded or installed until you press Update and restart, and your permissions are kept.")
            }
            Section {
                Link("Privacy and terms", destination: URL(string: "https://notcholino.giulapi.dev/privacy.html")!)
            } header: { Text("Privacy") } footer: {
                Text("No accounts, no analytics, no telemetry. The page lists every service Notcholino can contact, when, and what it receives.")
            }
            Section {
                Link("GitHub Repository",
                     destination: URL(string: "https://github.com/Peppe37/Notcholino")!)
                // Opens the review form on GitHub with the version of this app already filled in
                Link("Write a review of this version",
                     destination: URL(string: "https://github.com/Peppe37/Notcholino/issues/new?template=review.yml&version=\(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "")")!)
            }
        }
    }
}

// MARK: - Shared Components

/// A slider row that matches the native macOS System Settings style.
struct LabeledSlider: View {
    let label: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let unit: String
    var format: String = "%.1f"

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(label)
                Spacer()
                Text(String(format: format, value) + " \(unit)")
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            Slider(value: $value, in: range)
                .tint(Color.settingsInk)
        }
        .padding(.vertical, 2)
    }
}

func updateOSDSuppression() {
    let soundEnabled = UserDefaults.standard.object(forKey: "soundEnabled") as? Bool ?? true
    let displayEnabled = UserDefaults.standard.object(forKey: "displayEnabled") as? Bool ?? true
    if soundEnabled || displayEnabled {
        OSDManager.shared.startSuppressing()
    } else {
        OSDManager.shared.stopSuppressing()
    }
}

// MARK: - Launch at Login Manager
import ServiceManagement

final class LaunchAtLoginManager: ObservableObject {
    static let shared = LaunchAtLoginManager()
    
    @Published var isEnabled: Bool = false {
        didSet {
            if isEnabled != oldValue {
                toggleRegistration(enabled: isEnabled)
            }
        }
    }
    
    init() {
        self.isEnabled = SMAppService.mainApp.status == .enabled
    }
    
    private func toggleRegistration(enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            print("Failed to toggle Launch at Login: \(error)")
            // Revert state if it failed
            DispatchQueue.main.async {
                self.isEnabled = SMAppService.mainApp.status == .enabled
            }
        }
    }
}


// MARK: - Plugin store: button and detail page

/// Install, Update or Installed, the same everywhere in the store
struct StoreButton: View {
    let plugin: RemotePlugin
    let installed: String?
    @ObservedObject private var store = PluginStore.shared

    var body: some View {
        if store.busyID == plugin.id {
            ProgressView().controlSize(.small)
        } else if !plugin.isCompatible {
            Text("Needs Notcholino \(plugin.minAppVersion ?? "")+").font(.caption).foregroundStyle(.secondary)
        } else if installed == nil {
            Button("Get") { Task { await store.install(plugin) } }.buttonStyle(.borderedProminent).controlSize(.small)
        } else if installed != plugin.version {
            Button("Update") { Task { await store.install(plugin) } }.buttonStyle(.borderedProminent).controlSize(.small)
        } else {
            Text("Installed").font(.callout).foregroundStyle(.secondary)
        }
    }
}

/// One plugin's page: what it is, screenshots, features, what it needs and what changed
struct PluginDetailView: View {
    let plugin: RemotePlugin
    let close: () -> Void
    @ObservedObject private var store = PluginStore.shared

    var body: some View {
        let installed = store.installedVersion(of: plugin)
        VStack(spacing: 0) {
            HStack(alignment: .center, spacing: 14) {
                Image(systemName: plugin.icon)
                    .font(.system(size: 28))
                    .frame(width: 64, height: 64)
                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.settingsInk.opacity(0.16)))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(plugin.name).font(.title.bold())
                    HStack(spacing: 5) {
                        if plugin.isOfficial {
                            Image(systemName: "checkmark.seal.fill").foregroundStyle(Color.settingsInk).accessibilityHidden(true)
                            Text("Notcholino")
                        } else {
                            Text("by \(plugin.publisherName)")
                        }
                        Text("· \(plugin.isExtension ? String(localized: "Extension") : String(localized: "Plugin")) · v\(plugin.version)")
                    }
                    .font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer()
                StoreButton(plugin: plugin, installed: installed)
                Button { close() } label: { Image(systemName: "xmark.circle.fill").font(.title3).foregroundStyle(.secondary) }
                    .buttonStyle(.plain).accessibilityLabel("Close")
            }
            .padding(20)

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if let shots = plugin.screenshots, !shots.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 12) {
                                ForEach(shots, id: \.self) { url in
                                    AsyncImage(url: url) { image in
                                        image.resizable().scaledToFit()
                                    } placeholder: {
                                        RoundedRectangle(cornerRadius: 12).fill(Color.secondary.opacity(0.12))
                                            .overlay(ProgressView().controlSize(.small))
                                    }
                                    .frame(height: 210)
                                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Color.secondary.opacity(0.2)))
                                }
                            }
                        }
                    }
                    if let video = plugin.video {
                        Link(destination: video) { Label("Watch the video", systemImage: "play.circle.fill") }
                    }

                    if !plugin.isOfficial {
                        VStack(alignment: .leading, spacing: 6) {
                            Label("Made by the community", systemImage: "person.2.fill").font(.headline)
                            Text("\(plugin.publisherName)\(plugin.publisher?.github.map { " (github.com/\($0))" } ?? "") made this. The Notcholino project reviewed its source and builds the download from it. It runs with Notcholino's permissions, so install it if you trust its maker.")
                                .font(.callout).fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.secondary.opacity(0.12)))
                    }

                    if let warning = plugin.warning {
                        VStack(alignment: .leading, spacing: 6) {
                            Label("Known problem", systemImage: "exclamationmark.triangle.fill").font(.headline).foregroundStyle(.orange)
                            Text(warning).font(.callout).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.orange.opacity(0.14)))
                    }

                    Text(translated(plugin.details ?? plugin.description))
                        .font(.body)
                        .fixedSize(horizontal: false, vertical: true)

                    if let features = plugin.features, !features.isEmpty {
                        section(String(localized: "What it does")) {
                            ForEach(features, id: \.self) { f in
                                Label(translated(f), systemImage: "checkmark.circle.fill").foregroundStyle(.primary, .green)
                            }
                        }
                    }
                    if let permissions = plugin.permissions, !permissions.isEmpty {
                        section(String(localized: "What it needs")) { Text(translated(permissions)).foregroundStyle(.secondary) }
                    }
                    if let caps = plugin.capabilities, !caps.isEmpty {
                        section(String(localized: "What its code can do")) {
                            HStack { ForEach(caps, id: \.self) { c in
                                Text(translated(c)).font(.caption.weight(.medium)).padding(.horizontal, 8).padding(.vertical, 3)
                                    .background(Capsule().fill(Color.orange.opacity(0.16)))
                            } }
                            Text("Declared by its maker and checked against the source in review.").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    if plugin.isExtension, installed != nil {
                        section(String(localized: "Manage")) { ExtensionManageView(id: plugin.id, close: close) }
                    }
                    if let news = plugin.whatsNew, !news.isEmpty {
                        section(String(localized: "What's new in \(plugin.version)")) {
                            ForEach(news, id: \.self) { n in Text(n).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
                        }
                    }
                    if let message = store.message {
                        Text(message).font(.caption).foregroundStyle(.orange)
                    }
                    HStack(spacing: 14) {
                        Text("Needs Notcholino \(plugin.minAppVersion ?? "")").font(.caption).foregroundStyle(.secondary)
                        Link("Source on GitHub", destination: plugin.sourceURL).font(.caption)
                    }
                }
                .padding(20)
            }
        }
        .frame(width: 600, height: 560)
    }

    private func section<Content: View>(_ title: String, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.headline)
            content()
        }
    }
}


// MARK: - Plugin Store (a grid, with search)

enum StoreType: String, CaseIterable, Identifiable {
    case all = "All", plugins = "Plugins", extensions = "Extensions"
    var id: String { rawValue }
}

enum StoreSource: String, CaseIterable, Identifiable {
    case all = "Everyone", official = "Notcholino", community = "Community"
    var id: String { rawValue }
}

/// One thing in the store: a plugin or an extension from the manifest
enum StoreItem: Identifiable {
    case remote(RemotePlugin)

    var id: String { switch self { case .remote(let p): return (p.isExtension ? "x-" : "p-") + p.id } }
    var name: String { switch self { case .remote(let p): return p.name } }
    var isExtension: Bool { switch self { case .remote(let p): return p.isExtension } }
    var isOfficial: Bool { switch self { case .remote(let p): return p.isOfficial } }
    var category: String? { switch self { case .remote(let p): return p.category } }
    func matches(_ query: String) -> Bool { switch self { case .remote(let p): return p.matches(query) } }
}

struct PluginStoreView: View {
    @ObservedObject private var store = PluginStore.shared
    @State private var query = ""
    @State private var category = "All"
    @State private var type: StoreType = .all
    @State private var source: StoreSource = .all
    @State fileprivate var detail: RemotePlugin?
    @State private var showDeveloper = false

    /// Everything, official first and then by name, so the order is the same however many things the store holds
    private var items: [StoreItem] {
        let all = store.available.map(StoreItem.remote)
        return all.sorted { ($0.isOfficial ? 0 : 1, $0.name.lowercased()) < ($1.isOfficial ? 0 : 1, $1.name.lowercased()) }
    }

    private var categories: [String] { ["All"] + Array(Set(items.compactMap(\.category))).sorted() }

    private var shown: [StoreItem] {
        items.filter { item in
            (type == .all || (type == .extensions) == item.isExtension)
                && (source == .all || (source == .official) == item.isOfficial)
                && (category == "All" || item.category == category)
                && item.matches(query)
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if !store.updates.isEmpty {
                    HStack {
                        Label(store.updates.count == 1 ? String(localized: "1 update available") : String(localized: "\(store.updates.count) updates available"), systemImage: "arrow.down.circle.fill")
                            .foregroundStyle(Color.settingsInk)
                        Spacer()
                        Button("Update all") { Task { await store.updateAll() } }
                            .buttonStyle(.borderedProminent).controlSize(.small)
                            .disabled(store.busyID != nil)
                    }
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.settingsInk.opacity(0.1)))
                }

                // What kind of thing, and who made it: the same two questions however many there are
                HStack(spacing: 12) {
                    Picker("", selection: $type) { ForEach(StoreType.allCases) { Text(translated($0.rawValue)).tag($0) } }
                        .pickerStyle(.segmented).labelsHidden().frame(maxWidth: 260)
                    Picker("", selection: $source) { ForEach(StoreSource.allCases) { Text(translated($0.rawValue)).tag($0) } }
                        .pickerStyle(.segmented).labelsHidden().frame(maxWidth: 260)
                    Spacer()
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(categories, id: \.self) { c in
                            Button(translated(c)) { category = c }
                                .buttonStyle(.plain)
                                .font(.callout.weight(.medium))
                                .padding(.horizontal, 12).padding(.vertical, 5)
                                .background(Capsule().fill(category == c ? Color.settingsInk : Color.secondary.opacity(0.15)))
                                .foregroundStyle(category == c ? Color.white : Color.primary)
                        }
                    }
                }

                if store.isLoading && store.available.isEmpty && shown.isEmpty {
                    HStack { ProgressView().controlSize(.small); Text("Loading…").foregroundStyle(.secondary) }
                } else if shown.isEmpty {
                    VStack(spacing: 6) {
                        Image(systemName: "magnifyingglass").font(.largeTitle).foregroundStyle(.secondary)
                        Text(query.isEmpty ? String(localized: "Nothing here yet.") : String(localized: "Nothing matches \"\(query)\".")).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity).padding(.top, 50)
                } else {
                    shelf("Plugins", String(localized: "Buttons on the first page of the notch"), shown.filter { !$0.isExtension })
                    shelf(String(localized: "Extensions"), String(localized: "Pages of their own, with an icon at the top of the notch"), shown.filter(\.isExtension))
                }

                if let message = store.message {
                    Text(message).font(.caption).foregroundStyle(.orange)
                }
                Text("Everything here is built by the Notcholino project from public source and checked when it is downloaded. Community work carries its maker's name.")
                    .font(.caption).foregroundStyle(.secondary)

                DisclosureGroup("For developers", isExpanded: $showDeveloper) {
                    DeveloperExtensionsView().padding(.top, 8)
                }
                .font(.callout)
            }
            .padding(20)
        }
        .searchable(text: $query, placement: .toolbar, prompt: String(localized: "Search plugins, extensions, makers, keywords"))
        .navigationTitle("Add functions")
        .task { await store.refresh() }
        .toolbar {
            ToolbarItem { Button { Task { await store.refresh() } } label: { Image(systemName: "arrow.clockwise") }.disabled(store.isLoading).help("Refresh the list") }
        }
        .sheet(item: $detail) { plugin in
            PluginDetailView(plugin: plugin) { detail = nil }
        }
    }
}

private extension PluginStoreView {
    /// Plugins and extensions are different things, so they are never mixed in one grid
    @ViewBuilder
    func shelf(_ title: String, _ explanation: String, _ items: [StoreItem]) -> some View {
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.title3.weight(.semibold))
                    Text(explanation).font(.callout).foregroundStyle(.secondary)
                }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 190, maximum: 260), spacing: 14)], spacing: 14) {
                    ForEach(items) { item in
                        switch item {
                        case .remote(let plugin): PluginCard(plugin: plugin) { detail = plugin }
                        }
                    }
                }
            }
            .padding(.bottom, 8)
        }
    }
}

/// The same card for everything in the store: icon, name, who made it and what kind it is, a line about it, and the action
private struct StoreCardLayout<Trailing: View>: View {
    let symbol: String
    let tint: Color
    let name: String
    let isExtension: Bool
    let isOfficial: Bool
    let publisher: String
    let description: String
    let category: String?
    let warning: Bool
    @ViewBuilder let trailing: () -> Trailing

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 26))
                .foregroundStyle(tint)
                .frame(width: 56, height: 56)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.secondary.opacity(0.12)))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(name).font(.headline)
                HStack(spacing: 4) {
                    if isOfficial {
                        Image(systemName: "checkmark.seal.fill").foregroundStyle(Color.settingsInk).accessibilityHidden(true)
                        Text("Notcholino")
                    } else {
                        Text("by \(publisher)")
                    }
                }
                .font(.caption2).foregroundStyle(.secondary)
                Text(description)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 2)
            }
            Spacer(minLength: 0)
            HStack {
                if warning {
                    Label("Known problem", systemImage: "exclamationmark.triangle.fill").font(.caption2).foregroundStyle(.orange)
                } else if let category { Text(translated(category)).font(.caption2).foregroundStyle(.tertiary) }
                Spacer()
                trailing()
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 200, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.secondary.opacity(0.08)))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Color.secondary.opacity(0.14)))
        .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

private struct PluginCard: View {
    let plugin: RemotePlugin
    let open: () -> Void
    @ObservedObject private var store = PluginStore.shared

    var body: some View {
        StoreCardLayout(symbol: plugin.icon, tint: .primary, name: plugin.name, isExtension: plugin.isExtension,
                        isOfficial: plugin.isOfficial, publisher: plugin.publisherName, description: translated(plugin.description),
                        category: plugin.category, warning: plugin.warning != nil) {
            StoreButton(plugin: plugin, installed: store.installedVersion(of: plugin))
        }
        .onTapGesture(perform: open)
    }
}
