// SPDX-License-Identifier: GPL-3.0-only
import SwiftUI

/// The settings of one plugin
struct InstalledPluginDetail: View {
    let plugin: NotcholinoPlugin
    @ObservedObject private var manager = PluginManager.shared
    @ObservedObject private var shortcuts = PluginShortcuts.shared
    @State private var revision = 0
    @State private var confirmingRemoval = false

    private var id: String { plugin.pluginIdentifier }

    var body: some View {
        let _ = revision
        let options = PluginPreferences.settings(for: plugin)
        Form {
            Section {
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: plugin.controlCenterIcon.isEmpty ? "puzzlepiece.extension" : plugin.controlCenterIcon)
                        .font(.title2)
                        .frame(width: 42, height: 42)
                        .background(Color.secondary.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
                    VStack(alignment: .leading, spacing: 4) {
                        Text(plugin.pluginName).font(.title2.weight(.semibold))
                        Text("\(plugin.pluginVersion) · \(plugin.pluginAuthor)").font(.caption).foregroundStyle(.secondary)
                        Text(PluginStore.shared.description(of: plugin)).font(.callout).foregroundStyle(.secondary)
                    }
                }.frame(maxWidth: .infinity, alignment: .leading)
            }
            Section {
                if let guide = PluginPreferences.guide(for: plugin) { Text(guide).font(.callout) }
                Button("Open in the notch") { shortcuts.openPlugin(id) }
            }
            Section("Keyboard shortcut") {
                ShortcutControls(id: id, actions: PluginShortcutAction.actions(for: plugin).map { ($0.id, $0.title) })
            }
            Section("Plugin settings") {
                if plugin.controlCenterHidden != true {
                    Toggle("Show its button in the notch", isOn: Binding(
                        get: { !manager.hiddenButtons.contains(id) },
                        set: { manager.setButtonVisible($0, for: id) }
                    ))
                    if manager.buttonPlugins.contains(where: { $0.pluginIdentifier == id }) {
                        LabeledContent("Button order") {
                            Button { manager.move(identifier: id, by: -1) } label: {
                                Image(systemName: "chevron.up")
                            }.help("Move earlier").accessibilityLabel("Move earlier")
                                .disabled(manager.buttonPlugins.first?.pluginIdentifier == id)
                            Button { manager.move(identifier: id, by: 1) } label: {
                                Image(systemName: "chevron.down")
                            }.help("Move later").accessibilityLabel("Move later")
                                .disabled(manager.buttonPlugins.last?.pluginIdentifier == id)
                        }
                    }
                }
                ForEach(Array(options.enumerated()), id: \.offset) { _, option in
                    setting(option)
                }
                if options.isEmpty && plugin.controlCenterHidden == true {
                    Text("It works by itself, with nothing to set.").font(.callout).foregroundStyle(.secondary)
                }
            }
            Section {
                Button("Delete plugin…", role: .destructive) { confirmingRemoval = true }
            }
        }
        .formStyle(.grouped)
        .confirmationDialog("Delete \(plugin.pluginName)?", isPresented: $confirmingRemoval, titleVisibility: .visible) {
            Button("Delete", role: .destructive) { PluginStore.shared.remove(identifier: id) }
        } message: {
            Text(NotchFunction.deletion(extension: false))
        }
    }

    @ViewBuilder private func setting(_ raw: [String: Any]) -> some View {
        if let label = raw["stepper"] as? String, let key = raw["id"] as? String,
           let value = raw["value"] as? Int, let min = raw["min"] as? Int, let max = raw["max"] as? Int, min <= max {
            let unit = raw["unit"] as? String ?? ""
            Stepper(value: Binding(get: { value }, set: { perform("\(key)=\($0)") }),
                    in: min...max, step: Swift.max(1, raw["step"] as? Int ?? 1)) {
                LabeledContent(translated(label), value: unit.isEmpty ? "\(value)" : "\(value) \(unit)")
            }
        } else if let title = raw["title"] as? String, let key = raw["id"] as? String {
            Button { perform(key) } label: {
                Label(translated(title), systemImage: raw["checked"] as? Bool == true ? "checkmark.circle.fill" : "circle")
            }.buttonStyle(.borderless)
                .accessibilityAddTraits(raw["checked"] as? Bool == true ? .isSelected : [])
        } else if let label = raw["info"] as? String, let value = raw["value"] as? String {
            LabeledContent(translated(label), value: translated(value))
        } else if let header = raw["header"] as? String {
            Text(translated(header)).font(.caption).foregroundStyle(.secondary)
        }
    }

    private func perform(_ key: String) {
        plugin.performMenuAction(key)
        revision += 1
    }
}

/// The shortcut of a plugin or an extension: what it does, and the keys
struct ShortcutControls: View {
    let id: String
    let actions: [(id: String, title: String)]
    @ObservedObject private var shortcuts = PluginShortcuts.shared

    var body: some View {
        Group { controls }
            .onDisappear { if shortcuts.recordingID == id { shortcuts.stopRecording() } }
    }

    @ViewBuilder private var controls: some View {
        let selected = shortcuts.action(for: id)
        let recording = shortcuts.recordingID == id
        if actions.count > 1 {
            Picker("Action", selection: Binding(
                get: { actions.contains { $0.id == selected } ? selected : "open" },
                set: { shortcuts.setAction($0, for: id) }
            )) {
                ForEach(actions, id: \.id) { action in Text(translated(action.title)).tag(action.id) }
            }
        }
        LabeledContent("Shortcut") {
            HStack(spacing: 6) {
                Text(shortcuts.key(for: id)?.label ?? "None").font(.callout.monospaced())
                    .foregroundStyle(.secondary)
                if recording {
                    Button("Cancel") { shortcuts.stopRecording() }
                } else {
                    Button(shortcuts.key(for: id) == nil ? String(localized: "Record…") : String(localized: "Change…")) { shortcuts.record(id) }
                    if shortcuts.key(for: id) != nil {
                        Button { shortcuts.clear(id) } label: { Image(systemName: "xmark.circle") }
                            .help("Clear shortcut").accessibilityLabel("Clear shortcut")
                    }
                }
            }
        }
        if recording {
            Text("Press a key with Control, Option or Command. Esc cancels.")
                .font(.caption).foregroundStyle(.secondary)
        }
        if let error = shortcuts.errors[id] {
            Label(error, systemImage: "exclamationmark.circle").font(.caption).foregroundStyle(.orange)
        }
    }
}
