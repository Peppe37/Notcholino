// SPDX-License-Identifier: GPL-3.0-only
import SwiftUI
import UniformTypeIdentifiers

/// Which page of Settings shows. Anything in the app can open one, also from the notch.
final class SettingsRouter: ObservableObject {
    static let shared = SettingsRouter()

    enum Page: String, CaseIterable, Identifiable {
        case notch = "Your notch"
        case add = "Add functions"
        case themes = "Themes"
        case levels = "Volume and brightness"
        case alerts = "Devices and Focus"
        case displays = "Displays and hiding"
        case general = "General"

        var id: String { rawValue }
        var icon: String {
            switch self {
            case .notch:    return "square.grid.2x2"
            case .add:      return "plus.app"
            case .themes:   return "paintpalette"
            case .levels:   return "speaker.wave.2"
            case .alerts:   return "airpodspro"
            case .displays: return "display"
            case .general:  return "gearshape"
            }
        }
    }

    enum Destination {
        case notch, add
        /// "music", "calendar", "shelf", "p:<plugin id>" or "x:<extension id>"
        case function(String)
    }

    @Published var page: Page? = .notch
    @Published var path: [String] = []
    /// Set by the menu bar item, which is there for as long as the app runs
    var showWindow: () -> Void = {}

    func open(_ destination: Destination) {
        switch destination {
        case .notch:           page = .notch; path = []
        case .add:             page = .add; path = []
        case .function(let f): page = .notch; path = [f]
        }
        showWindow()
    }
}

// MARK: - One list of everything the notch can do

/// The app's own functions, plugins and extensions look the same here: you choose what the notch does, not what kind of thing it is
struct NotchFunction: Identifiable {
    enum Kind { case own(String), plugin(String), page(String), store(RemotePlugin) }
    let id: String
    let name: String
    let icon: String
    let note: String
    let kind: Kind

    static func deletion(extension: Bool) -> String {
        String(localized: "It is deleted from this Mac. To have it back, download it again. ") + (`extension` ? String(localized: "Its settings are kept.") : String(localized: "Its keyboard shortcut is cleared."))
    }
}

struct YourNotchView: View {
    @AppStorage("nowPlayingEnabled")    private var music = true
    @AppStorage("calendarEnabled")      private var calendar = true
    @AppStorage("shelfEnabled")         private var shelf = true
    @AppStorage("controlCenterEnabled") private var tiles = true
    @ObservedObject private var plugins = PluginManager.shared
    @ObservedObject private var extensions = ExtensionManager.shared
    @ObservedObject private var store = PluginStore.shared
    @ObservedObject private var router = SettingsRouter.shared
    @State private var removing: NotchFunction?

    private static let own: [NotchFunction] = [
        .init(id: "music", name: String(localized: "Music"), icon: "music.note", note: String(localized: "What is playing, with its controls"), kind: .own("nowPlayingEnabled")),
        .init(id: "calendar", name: String(localized: "Calendar"), icon: "calendar", note: String(localized: "Your next event and today's reminders"), kind: .own("calendarEnabled")),
        .init(id: "shelf", name: String(localized: "Shelf"), icon: "tray.full", note: String(localized: "Drop files on the notch, take them later"), kind: .own("shelfEnabled"))
    ]

    private func isOn(_ f: NotchFunction) -> Bool {
        switch f.id { case "music": return music; case "calendar": return calendar; default: return shelf }
    }

    private var installed: [NotchFunction] {
        Self.own
            + plugins.loadedPlugins.map { p in
                NotchFunction(id: "p:" + p.pluginIdentifier, name: p.pluginName, icon: FunctionLook(p).icon, note: plugins.hiddenButtons.contains(p.pluginIdentifier) ? String(localized: "Hidden. It still works.") : store.description(of: p), kind: .plugin(p.pluginIdentifier))
            }
            + extensions.sorted.filter { extensions.storeIDs.contains($0.extensionIdentifier) || extensions.developerMode }.map { x in
                NotchFunction(id: "x:" + x.extensionIdentifier, name: x.extensionName, icon: ExtensionManager.symbol(of: x), note: !extensions.isEnabled(x.extensionIdentifier) ? String(localized: "Switched off") : extensions.hiddenIDs.contains(x.extensionIdentifier) ? String(localized: "Hidden. It still works.") : x.extensionDescription, kind: .page(x.extensionIdentifier))
            }
    }

    private var others: [NotchFunction] {
        store.available.filter { store.installedVersion(of: $0) == nil && $0.isCompatible }
                .sorted { ($0.isOfficial ? 0 : 1, $0.name.lowercased()) < ($1.isOfficial ? 0 : 1, $1.name.lowercased()) }
                .map { NotchFunction(id: "s:" + $0.id, name: $0.name, icon: $0.icon, note: $0.description, kind: .store($0)) }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                Text("What you add here appears in the notch at once. Drag the buttons and the icons to change their order.")
                    .foregroundStyle(.secondary)
                NotchPreview(music: music, calendar: calendar, tiles: tiles)
                if !store.updates.isEmpty {
                    HStack {
                        Text(store.updates.count == 1 ? String(localized: "1 update available") : String(localized: "\(store.updates.count) updates available"))
                        Spacer()
                        Button("Update all") { Task { await store.updateAll() } }.disabled(store.busyID != nil)
                    }
                }
                section(String(localized: "On this Mac"), installed)
                section(String(localized: "You can download"), others)
                if let message = store.message { Text(message).font(.callout).foregroundStyle(.orange) }
                ForEach(plugins.loadErrors + (extensions.errors), id: \.self) { Text($0).font(.caption).foregroundStyle(.orange) }
            }
            .padding(.horizontal, 32).padding(.vertical, 24)
            .frame(maxWidth: 1080, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle("Your notch")
        .task { if store.available.isEmpty { await store.refresh() } }
        .confirmationDialog("Delete \(removing?.name ?? "")?", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
                            titleVisibility: .visible, presenting: removing) { f in
            Button("Delete", role: .destructive) { remove(f) }
        } message: { f in
            if case .page = f.kind { Text(NotchFunction.deletion(extension: true)) } else { Text(NotchFunction.deletion(extension: false)) }
        }
    }

    @ViewBuilder private func section(_ title: String, _ list: [NotchFunction]) -> some View {
        if !list.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.system(size: 15, weight: .semibold)).accessibilityAddTraits(.isHeader)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 300), spacing: 32, alignment: .top)], spacing: 0) {
                    ForEach(list) { row($0) }
                }
            }
        }
    }

    private func row(_ f: NotchFunction) -> some View {
        var remote: RemotePlugin?
        if case .store(let p) = f.kind { remote = p }
        let label = HStack(spacing: 12) {
            Image(systemName: f.icon).font(.system(size: 15)).foregroundStyle(.secondary).frame(width: 22).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(f.name).fontWeight(.medium)
                Text(f.note).font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 8)
        }
        .contentShape(Rectangle())
        return HStack(spacing: 8) {
            if remote == nil {
                let shown = isShown(f)
                Button { router.path.append(f.id) } label: { label.opacity(shown ? 1 : 0.55) }.buttonStyle(.plain).help("\(f.name) settings")
                Button { router.path.append(f.id) } label: { Image(systemName: "gearshape") }
                    .buttonStyle(.borderless).help("\(f.name) settings").accessibilityLabel("\(f.name) settings")
                Button { setShown(f, !shown) } label: { Image(systemName: shown ? "eye" : "eye.slash").frame(width: 20) }
                    .buttonStyle(.borderless).help(shown ? String(localized: "Hide it from the notch") : String(localized: "Show it in the notch"))
                    .accessibilityLabel(shown ? String(localized: "Hide \(f.name)") : String(localized: "Show \(f.name)"))
                // What comes with the app cannot be deleted
                Button { removing = f } label: { Image(systemName: "trash").frame(width: 18) }
                    .buttonStyle(.borderless).help("Delete it from this Mac").accessibilityLabel("Delete \(f.name)")
                    .opacity(canDelete(f) ? 1 : 0).disabled(!canDelete(f)).accessibilityHidden(!canDelete(f))
            } else {
                label.help(f.note)
                if let remote, store.busyID == remote.id {
                    ProgressView().controlSize(.small).frame(width: 60)
                } else {
                    Button("Download") { add(f) }.buttonStyle(.borderedProminent)
                        .disabled(remote != nil && store.busyID != nil)
                        .accessibilityLabel("Download \(f.name)")
                }
            }
        }
        .frame(height: 52)
        .overlay(alignment: .bottom) { Divider() }
    }

    private func setOwn(_ f: NotchFunction, _ on: Bool) {
        switch f.id { case "music": music = on; case "calendar": calendar = on; default: shelf = on }
    }

    private func isShown(_ f: NotchFunction) -> Bool {
        switch f.kind {
        case .own: isOn(f)
        case .plugin(let id): !plugins.hiddenButtons.contains(id)
        case .page(let id): extensions.isEnabled(id) && !extensions.hiddenIDs.contains(id)
        case .store: false
        }
    }

    private func setShown(_ f: NotchFunction, _ shown: Bool) {
        switch f.kind {
        case .own: setOwn(f, shown)
        case .plugin(let id): plugins.setButtonVisible(shown, for: id)
        case .page(let id):
            if shown, !extensions.isEnabled(id) { extensions.setEnabled(true, id) }
            extensions.setHidden(!shown, id)
        case .store: break
        }
    }

    /// One loaded from the developer folder is not ours to delete
    private func canDelete(_ f: NotchFunction) -> Bool {
        switch f.kind { case .plugin: true; case .page(let id): extensions.storeIDs.contains(id); default: false }
    }

    private func add(_ f: NotchFunction) {
        if case .store(let p) = f.kind { Task { await store.install(p) } }
    }

    private func remove(_ f: NotchFunction) {
        switch f.kind {
        case .plugin(let id), .page(let id): store.remove(identifier: id)
        case .own, .store: break
        }
    }
}

// MARK: - The notch, drawn small

/// The first page of the notch as it is now, to arrange it
private struct NotchPreview: View {
    let music: Bool
    let calendar: Bool
    let tiles: Bool
    @ObservedObject private var plugins = PluginManager.shared
    @ObservedObject private var extensions = ExtensionManager.shared
    @State private var dragged: String?

    var body: some View {
        let list = tiles ? plugins.buttonPlugins : []
        let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: HomeNotchView.columns(for: list.count))
        VStack(spacing: 8) {
            HStack(spacing: 4) {
                Spacer()
                ForEach(extensions.pages, id: \.extensionIdentifier) { icon($0) }
                Image(systemName: "gearshape").frame(width: 32, height: 28).accessibilityHidden(true)
            }
            .font(.system(size: 14)).foregroundStyle(NotchStyle.secondary).frame(height: 36)
            .animation(.spring(response: 0.3, dampingFraction: 0.9), value: extensions.pages.map(\.extensionIdentifier))
            if music || calendar {
                HStack(spacing: 8) {
                    if music { card("music.note", String(localized: "Music")) }
                    if calendar { card("calendar", String(localized: "Next event")) }
                }
            }
            if !list.isEmpty {
                LazyVGrid(columns: columns, spacing: 8) {
                    ForEach(list, id: \.pluginIdentifier) { tile($0) }
                }
            }
            if !music && !calendar && list.isEmpty {
                Text("Nothing here yet. Add something from the list below.").font(.callout).foregroundStyle(NotchStyle.secondary).frame(height: 60)
            }
        }
        .padding(.horizontal, 16).padding(.bottom, 16)
        .frame(maxWidth: 680)
        .background(.black, in: UnevenRoundedRectangle(bottomLeadingRadius: 26, bottomTrailingRadius: 26, style: .continuous))
        .padding(.horizontal, 24).padding(.bottom, 28)
        .frame(maxWidth: .infinity)
        .background(Color.secondary.opacity(0.18), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .animation(.spring(response: 0.3, dampingFraction: 0.9), value: list.map(\.pluginIdentifier))
    }

    private func card(_ icon: String, _ name: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon).font(.system(size: 16)).foregroundStyle(NotchStyle.secondary)
                .frame(width: 36, height: 36).background(NotchStyle.raised, in: RoundedRectangle(cornerRadius: 8, style: .continuous)).accessibilityHidden(true)
            Text(name).font(Level.font(15, .semibold)).foregroundStyle(NotchStyle.ink)
            Spacer(minLength: 0)
        }
        .padding(10)
        .background(NotchStyle.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    /// The icon of an extension, where it is in the notch
    private func icon(_ x: NotcholinoExtension) -> some View {
        let id = x.extensionIdentifier
        return Image(systemName: ExtensionManager.symbol(of: x))
            .frame(width: 32, height: 28)
            .background(NotchStyle.card, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            .contentShape(Rectangle())
            .help(x.extensionName)
            .onDrag { dragged = "x:" + id; return NSItemProvider(object: id as NSString) }
            .onDrop(of: [.text], delegate: Reorder(id: "x:" + id, dragged: $dragged))
            .contextMenu {
                Button("Move earlier") { extensions.move(id, by: -1) }
                Button("Move later") { extensions.move(id, by: 1) }
                Button("Settings") { SettingsRouter.shared.path.append("x:" + id) }
            }
            .accessibilityLabel(x.extensionName)
            .accessibilityAction(named: String(localized: "Move earlier")) { extensions.move(id, by: -1) }
            .accessibilityAction(named: String(localized: "Move later")) { extensions.move(id, by: 1) }
    }

    private func tile(_ plugin: NotcholinoPlugin) -> some View {
        let id = plugin.pluginIdentifier
        return VStack(alignment: .leading, spacing: 8) {
            Image(systemName: FunctionLook(plugin).icon).font(.system(size: 14)).frame(height: 18)
            Text(plugin.pluginName).font(Level.font(13, .semibold)).lineLimit(1)
        }
        .foregroundStyle(NotchStyle.ink)
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(NotchStyle.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .contentShape(Rectangle())
        .onDrag { dragged = "p:" + id; return NSItemProvider(object: id as NSString) }
        .onDrop(of: [.text], delegate: Reorder(id: "p:" + id, dragged: $dragged))
        .contextMenu {
            Button("Move earlier") { plugins.move(identifier: id, by: -1) }
            Button("Move later") { plugins.move(identifier: id, by: 1) }
            Button("Settings") { SettingsRouter.shared.path.append("p:" + id) }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAction(named: String(localized: "Move earlier")) { plugins.move(identifier: id, by: -1) }
        .accessibilityAction(named: String(localized: "Move later")) { plugins.move(identifier: id, by: 1) }
    }

    /// The buttons make room while one is dragged over them, and so do the icons. One kind does not go among the other.
    private struct Reorder: DropDelegate {
        let id: String
        @Binding var dragged: String?

        func dropEntered(info: DropInfo) {
            guard let dragged, dragged != id, dragged.prefix(2) == id.prefix(2) else { return }
            let moved = String(dragged.dropFirst(2)), target = String(id.dropFirst(2))
            if id.hasPrefix("x:") { ExtensionManager.shared.move(moved, to: target) } else { PluginManager.shared.move(identifier: moved, to: target) }
        }
        func dropUpdated(info: DropInfo) -> DropProposal? { DropProposal(operation: .move) }
        func validateDrop(info: DropInfo) -> Bool { dragged != nil }
        func performDrop(info: DropInfo) -> Bool { dragged = nil; return true }
    }
}

// MARK: - The settings of one function

struct FunctionSettingsView: View {
    let id: String
    @ObservedObject private var plugins = PluginManager.shared
    @ObservedObject private var extensions = ExtensionManager.shared

    var body: some View {
        switch id {
        case "music":    NowPlayingSettingsView()
        case "calendar": CalendarSettingsView()
        case "shelf":    ShelfSettingsView()
        default:
            let key = String(id.dropFirst(2))
            if id.hasPrefix("p:"), let plugin = plugins.loadedPlugins.first(where: { $0.pluginIdentifier == key }) {
                InstalledPluginDetail(plugin: plugin).id(key).navigationTitle(plugin.pluginName)
            } else if id.hasPrefix("x:"), let ext = extensions.loaded.first(where: { $0.extensionIdentifier == key }) {
                ExtensionDetail(ext: ext).id(key).navigationTitle(ext.extensionName)
            } else {
                ContentUnavailableView(String(localized: "Not in your notch"), systemImage: "square.dashed", description: Text("It was removed. Go back to add it again."))
            }
        }
    }
}
