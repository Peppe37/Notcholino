// SPDX-License-Identifier: GPL-3.0-only
import SwiftUI

/// The themes on this Mac: the one Notcholino comes with, and those taken from the store
@MainActor
final class ThemeShelf: ObservableObject {
    static let shared = ThemeShelf()
    private static let key = "themes"
    @Published private(set) var owned: [LevelTheme]

    private init() {
        owned = UserDefaults.standard.data(forKey: Self.key).flatMap { try? JSONDecoder().decode([LevelTheme].self, from: $0) } ?? []
    }

    func add(_ theme: LevelTheme) { keep(owned.filter { $0.id != theme.id } + [theme]) }
    /// A theme from a file: someone's own, before it is in the store or without ever being there
    func open(_ file: URL) throws -> LevelTheme {
        let theme = try JSONDecoder().decode(LevelTheme.self, from: Data(contentsOf: file))
        guard theme.isSound else { throw CocoaError(.fileReadCorruptFile) }
        add(theme)
        return theme
    }
    func remove(_ theme: LevelTheme) {
        if LevelThemes.shared.current.id == theme.id { LevelThemes.use(.liquid) }
        keep(owned.filter { $0.id != theme.id })
    }

    /// A newer version of a theme replaces the one here by itself: it is only colors and sizes
    func freshen(from store: [LevelTheme]) {
        let newer = owned.map { mine in store.first { $0.id == mine.id && RemotePlugin.compare(mine.version, $0.version) == .orderedAscending } ?? mine }
        guard newer != owned else { return }
        keep(newer)
        if let used = newer.first(where: { $0.id == LevelThemes.shared.current.id }) { LevelThemes.use(used) }
    }

    private func keep(_ list: [LevelTheme]) {
        owned = list
        UserDefaults.standard.set(try? JSONEncoder().encode(list), forKey: Self.key)
    }
}

struct ThemesView: View {
    @ObservedObject private var shelf = ThemeShelf.shared
    @ObservedObject private var store = PluginStore.shared
    @ObservedObject private var themes = LevelThemes.shared

    @State private var fileProblem: String?

    private var others: [LevelTheme] { store.themes.filter { t in t.id != LevelTheme.liquid.id && !shelf.owned.contains { $0.id == t.id } } }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                Text("A theme changes the colors of the notch and how its levels are drawn.").foregroundStyle(.secondary)
                HStack(spacing: 16) {
                    Button("Open a theme file…", action: openFile)
                    Link("Make your own", destination: URL(string: "https://github.com/Peppe37/Notcholino/blob/main/themes/README.md")!)
                }
                if let fileProblem { Text(fileProblem).font(.callout).foregroundStyle(.orange) }
                section(String(localized: "On this Mac"), [.liquid] + shelf.owned)
                section(String(localized: "In the store"), others)
                if store.isLoading, store.themes.isEmpty { ProgressView().controlSize(.small) }
                if let message = store.message { Text(message).font(.callout).foregroundStyle(.orange) }
            }
            .padding(.horizontal, 32).padding(.vertical, 24)
            .frame(maxWidth: 1080, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle("Themes")
        .task { await store.refresh() }
    }

    @ViewBuilder private func section(_ title: String, _ list: [LevelTheme]) -> some View {
        if !list.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Text(title).font(.system(size: 15, weight: .semibold)).accessibilityAddTraits(.isHeader)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 300), spacing: 24, alignment: .top)], spacing: 24) {
                    ForEach(list) { card($0) }
                }
            }
        }
    }

    private func card(_ theme: LevelTheme) -> some View {
        let used = themes.current.id == theme.id
        let owned = theme.id == LevelTheme.liquid.id || shelf.owned.contains { $0.id == theme.id }
        return VStack(alignment: .leading, spacing: 12) {
            ThemePicture(theme: theme)
            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(translated(theme.name)).fontWeight(.medium)
                    Text(translated(theme.description)).font(.system(size: 12)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    if theme.author != "Notcholino" { Text("By \(theme.author)").font(.system(size: 12)).foregroundStyle(.secondary) }
                }
                Spacer(minLength: 8)
                if used {
                    Label("In use", systemImage: "checkmark").font(.system(size: 12, weight: .medium)).frame(height: 22)
                } else {
                    Button(owned ? String(localized: "Use") : String(localized: "Get")) { shelfAdd(theme, owned: owned) }
                        .buttonStyle(.borderedProminent)
                        .accessibilityLabel(translated(owned ? "Use" : "Get") + " " + translated(theme.name))
                }
            }
        }
        .contextMenu { if owned, theme.id != LevelTheme.liquid.id { Button("Remove \(theme.name)") { shelf.remove(theme) } } }
    }

    private func openFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let file = panel.url else { return }
        do {
            LevelThemes.use(try shelf.open(file))
            fileProblem = nil
        } catch {
            fileProblem = String(localized: "\(file.lastPathComponent) is not a theme. Check it against the guide: every color like #FF8A2A, and an id of its own.")
        }
    }

    private func shelfAdd(_ theme: LevelTheme, owned: Bool) {
        if !owned { shelf.add(theme) }
        LevelThemes.use(theme)
    }
}

/// The first page of the notch in a theme, drawn small with the real thing
private struct ThemePicture: View {
    private let theme: LevelTheme
    init(theme: LevelTheme) { self.theme = theme.look(at: LevelTheme.hour()) }

    var body: some View {
        let c = theme.colors
        func color(_ hex: String) -> Color { LevelTheme.color(hex) }
        func glass(_ level: Double, _ icon: String, _ name: String, _ line: String, edge: Edge = .bottom) -> some View {
            Glass(level: level, edge: edge, wave: 3, length: 60, radius: 12, color: color(c.accent), onColor: color(c.onAccent), empty: color(c.card)) {
                VStack(alignment: .leading, spacing: 0) {
                    Image(systemName: icon).font(.system(size: 13, weight: .medium))
                    Spacer(minLength: 0)
                    Text(name).font(Level.font(13, .semibold))
                    Text(line).font(Level.font(11))
                }
                .lineLimit(1).padding(10)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            }
        }
        return VStack(spacing: 8) {
            glass(0.62, "music.note", String(localized: "A song"), "2:04", edge: .leading).frame(height: 64)
            HStack(spacing: 8) {
                glass(0.7, "battery.75percent", String(localized: "Battery"), "70%")
                glass(0.4, "timer", String(localized: "Timer"), "10:00")
                glass(0, "hand.raised.fill", "Nudge", String(localized: "Off"))
            }
            .frame(height: 72)
        }
        .padding(.horizontal, 14).padding(.top, 10).padding(.bottom, 14)
        .overlay { ThemeWeather(effects: theme.effects ?? []) }
        .clipShape(UnevenRoundedRectangle(bottomLeadingRadius: 22, bottomTrailingRadius: 22, style: .continuous))
        .background(.black, in: UnevenRoundedRectangle(bottomLeadingRadius: 22, bottomTrailingRadius: 22, style: .continuous))
        .padding(.horizontal, 18).padding(.bottom, 18)
        .background(Color.secondary.opacity(0.18), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .environment(\.levelTheme, theme)
        .accessibilityHidden(true)
    }
}
