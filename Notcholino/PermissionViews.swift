// SPDX-License-Identifier: GPL-3.0-only
import SwiftUI

/// Small button shown in the notch where something needs a permission
struct AuthorizeButton: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(title, action: action).buttonStyle(LevelButtonStyle(.ink, height: 30)).fixedSize()
    }
}

/// One line of the Permissions list in the settings
private struct PermissionRow: View {
    let title: String
    let detail: String
    let state: PermissionState
    let action: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: state.isGranted ? "checkmark.circle.fill" : (state == .unavailable ? "circle.dashed" : "exclamationmark.circle.fill"))
                .foregroundStyle(state.isGranted ? Color.green : (state == .unavailable ? Color.secondary : Color.orange))
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            switch state {
            case .granted:       Text("Allowed").foregroundStyle(.secondary)
            case .notDetermined: Button("Authorize", action: action)
            case .denied:        Button("Open Settings", action: action)
            case .unavailable:   EmptyView()
            }
        }
    }
}

/// Everything Notcholino can ask for, with a button to grant each
struct PermissionsSection: View {
    @ObservedObject private var permissions = PermissionsManager.shared
    @ObservedObject private var spotify = SpotifyAuth.shared
    @ObservedObject private var focus = FocusMonitor.shared

    var body: some View {
        Section {
            PermissionRow(title: String(localized: "Calendar"), detail: String(localized: "Show your events"), state: permissions.calendar) {
                permissions.requestCalendar()
            }
            PermissionRow(title: String(localized: "Reminders"), detail: String(localized: "Show the reminders due today"), state: permissions.reminders) {
                permissions.requestReminders()
            }
            PermissionRow(title: String(localized: "Control Spotify"),
                          detail: permissions.spotify == .unavailable ? String(localized: "Open Spotify to check") : String(localized: "Read and control playback"),
                          state: permissions.spotify) {
                permissions.requestAutomation(bundleID: PermissionsManager.spotifyID)
            }
            PermissionRow(title: String(localized: "Control Music"),
                          detail: permissions.music == .unavailable ? String(localized: "Open Music to check") : String(localized: "Read and control playback"),
                          state: permissions.music) {
                permissions.requestAutomation(bundleID: PermissionsManager.musicID)
            }
            PermissionRow(title: String(localized: "Focus status"), detail: String(localized: "Show a moon beside the notch while Do Not Disturb is on"),
                          state: focus.authorization == .authorized ? .granted : (focus.authorization == .notDetermined ? .notDetermined : .denied)) {
                focus.requestAccess()
            }
            PermissionRow(title: String(localized: "Accessibility"), detail: String(localized: "Hide the macOS volume and brightness HUD"),
                          state: permissions.accessibility ? .granted : .notDetermined) {
                permissions.requestAccessibility()
            }
            PermissionRow(title: String(localized: "Camera"), detail: String(localized: "Only for plugins that use it, such as Mirror and Nudge"), state: permissions.camera) {
                permissions.requestCamera()
            }
            HStack(spacing: 10) {
                Image(systemName: spotify.isConnected ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                    .foregroundStyle(spotify.isConnected ? Color.green : Color.orange)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Spotify account")
                    Text("Like songs from the notch").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                if spotify.isConnected {
                    Text("Connected").foregroundStyle(.secondary)
                } else {
                    Button("Connect") { spotify.connect() }
                }
            }
        } header: {
            Text("Permissions")
        } footer: {
            Text("Spotify and Music can be checked only while they are open. If System Settings shows a permission as on and this page doesn't, click Authorize to renew it.")
        }
        .onAppear { permissions.refresh() }
        // The window can stay open while a permission is granted in System Settings: pick it up when coming back
        // to the app, and every couple of seconds while this list is on screen
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            permissions.refresh()
        }
        .onReceive(Timer.publish(every: 2, on: .main, in: .common).autoconnect()) { _ in
            permissions.refresh()
        }
    }
}
