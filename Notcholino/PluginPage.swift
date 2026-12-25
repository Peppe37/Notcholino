// SPDX-License-Identifier: GPL-3.0-only
import SwiftUI

// MARK: - A plugin's options

/// The options of one plugin (its declarative menu, or the panel it draws) right inside the notch
struct PluginOptionsView: View {
    let request: NotchPluginRequest?
    /// The notch is about to fold away
    var closing = false
    @ObservedObject private var pluginManager = PluginManager.shared
    @State private var selectedID: String?
    /// Bumped after every tap so the plugin's new state shows at once, not at the next one-second refresh
    @State private var refresh = 0
    /// What the plugin offers. It is asked for between one drawing and the next, never during one: a plugin that runs a command to answer
    /// would let the page be drawn again inside itself, and that ends the app.
    @State private var menu: [[String: Any]]?
    /// A plugin that only draws a panel has its preferences beside it: what you may want to change while you look at it
    @State private var besidePanel = false

    var body: some View {
        // Re-read plugin state every second (countdowns, active state)
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            let _ = refresh
            if let plugin = pluginManager.loadedPlugins.first(where: { $0.pluginIdentifier == selectedID }) { page(plugin) }
        }
        .frame(height: NotchStyle.pageHeight, alignment: .topLeading)
        .pageMargins()
        .task(id: "\(selectedID ?? "") \(refresh)") {
            if let plugin = pluginManager.loadedPlugins.first(where: { $0.pluginIdentifier == selectedID }),
               plugin.responds(to: #selector(NotcholinoPlugin.makePanelView)), plugin.menuItems().isEmpty {
                let preferences = PluginPreferences.settings(for: plugin)
                besidePanel = !preferences.isEmpty
                menu = preferences
                return
            }
            besidePanel = false
            while !Task.isCancelled {
                guard let plugin = pluginManager.loadedPlugins.first(where: { $0.pluginIdentifier == selectedID }) else { return }
                if !plugin.responds(to: #selector(NotcholinoPlugin.makePageView)) { menu = plugin.menuItems() }
                try? await Task.sleep(for: .seconds(1))
            }
        }
        .onChange(of: request, initial: true) { _, request in
            if let request, request.pluginID != selectedID { menu = nil; selectedID = request.pluginID }
        }
    }

    private func refreshSoon() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { refresh += 1 }
    }

    @ViewBuilder private func page(_ plugin: NotcholinoPlugin) -> some View {
        if plugin.responds(to: #selector(NotcholinoPlugin.makePageView)) {
            PluginOwnView(closing: closing) { plugin.makePageView?() ?? NSView() }
        } else {
            HStack(alignment: .top, spacing: 24) {
                if plugin.responds(to: #selector(NotcholinoPlugin.makePanelView)) {
                    let alone = menu?.isEmpty == true
                    PluginOwnView(closing: closing) { plugin.makePanelView?() ?? NSView() }
                        .id(besidePanel ? refresh : 0)   // a changed preference shows at once
                        .frame(width: alone ? nil : 352, height: min(max(CGFloat(plugin.panelHeight ?? 130), 40), 200))
                    if !alone { options(plugin, columns: besidePanel ? 2 : 3) }
                } else if let only = onlyAction(of: plugin) {
                    // One thing to do, or a switch: the whole page is its glass
                    glass(plugin, width: nil).overlay(alignment: .bottomTrailing) {
                        if let act = only.act {
                            Button(only.title) { act(); refreshSoon() }
                                .buttonStyle(LevelButtonStyle(plugin.isActive ? .plain : .accent, height: 44)).padding(16)
                        }
                    }
                } else {
                    glass(plugin)
                    options(plugin, columns: 4)
                }
            }
        }
    }

    /// Any plugin at a glance: its glass, with its reading or its state on it
    private func glass(_ plugin: NotcholinoPlugin, width: CGFloat? = 200) -> some View {
        let look = FunctionLook(plugin)
        return Glass(level: look.level, moving: look.moving, wave: 5, length: 110) {
            VStack(alignment: .leading, spacing: 0) {
                Image(systemName: look.icon).symbolRenderingMode(.monochrome).font(.system(size: 22, weight: .medium)).frame(height: 28)
                Spacer(minLength: 0)
                if look.reading.isEmpty {
                    Text(plugin.pluginName).font(Level.font(26, .semibold)).kerning(-0.3).lineLimit(1).minimumScaleFactor(0.7)
                    if !plugin.statusText.isEmpty { Text(plugin.statusText).font(Level.font(14)).lineLimit(2) }
                } else {
                    Text(look.reading).font(Level.font(44)).kerning(-0.8).lineLimit(1).minimumScaleFactor(0.5)
                    Text(plugin.pluginName).font(Level.font(14)).lineLimit(1)
                }
            }
            .padding(16)
            .frame(width: width, height: NotchStyle.pageHeight, alignment: .leading)
            .frame(maxWidth: width == nil ? .infinity : nil, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
    }

    /// The single thing a plugin offers, when it offers no more than that; `act` is nil for one that only watches
    private func onlyAction(of plugin: NotcholinoPlugin) -> (title: String, act: (() -> Void)?)? {
        guard let menu else { return nil }
        let groups = groups(of: menu)
        if groups.isEmpty {
            let onOff = plugin.isActive ? "Turn off" : "Turn on"
            if let quick = PluginShortcutAction.quick(for: plugin) {
                return (quick.idle != "Off" ? quick.idle : onOff, { quick.perform(on: plugin, open: { _ in }) })
            }
            return (onOff, plugin.responds(to: #selector(NotcholinoPlugin.controlCenterButtonTapped)) ? { plugin.controlCenterButtonTapped?() } : nil)
        }
        guard groups.count == 1, groups[0].isFewActions, groups[0].items.count == 1, let item = groups[0].items.first else { return nil }
        return (item.title, { plugin.performMenuAction(item.id) })
    }

    /// What the plugin offers, drawn by what it is: readings as large figures, a history as a landscape, durations as glasses each as
    /// full as it is long, colors as themselves. It fills the page when there is room, and scrolls when there is not.
    @ViewBuilder private func options(_ plugin: NotcholinoPlugin, columns: Int) -> some View {
        let groups = groups(of: menu ?? [])
        let least = groups.map { height(of: $0, columns: columns, across: across(groups)) }.reduce(0, +) + 10 * CGFloat(max(groups.count - 1, 0))
        Group {
            if menu == nil {
                Color.clear
            } else if groups.count == 1, groups[0].isFewActions {
                // Two to four things to do: each a card as tall as the page
                HStack(spacing: 8) {
                    ForEach(groups[0].items, id: \.id) { item in
                        Button { plugin.performMenuAction(item.id); refreshSoon() } label: {
                            Text(item.title).font(Level.font(20, .semibold)).lineLimit(3).minimumScaleFactor(0.7).multilineTextAlignment(.leading)
                                .foregroundStyle(Level.ink).padding(16)
                                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                                .background(Level.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(PressStyle())
                    }
                }
            } else if least <= NotchStyle.pageHeight {
                stack(groups, plugin, columns)
            } else {
                ScrollView(.vertical, showsIndicators: false) { stack(groups, plugin, columns) }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func stack(_ groups: [OptionGroup], _ plugin: NotcholinoPlugin, _ columns: Int) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(Array(groups.enumerated()), id: \.offset) { _, group in section(group, plugin, columns, across: across(groups)) }
        }
    }

    private static let factHeight: CGFloat = 56, graphHeight: CGFloat = 64, glassHeight: CGFloat = 96, chipHeight: CGFloat = 36

    /// Beside a history there is one row for the readings, narrower; on their own they take the page, three by three
    private func across(_ groups: [OptionGroup]) -> Int { groups.contains { $0.graph != nil } ? 6 : 3 }

    private func height(of group: OptionGroup, columns: Int, across: Int) -> CGFloat {
        var parts: [CGFloat] = []
        if let header = group.header { parts.append(header.count > 64 ? 36 : 18) }
        if group.graph != nil { parts.append(Self.graphHeight) }
        parts += group.steppers.map { _ in 34 }
        if !group.infos.isEmpty { let rows = CGFloat((group.infos.count + across - 1) / across); parts.append(rows * Self.factHeight + (rows - 1) * 8) }
        let wide = group.items.filter(\.wide), chips = group.plain
        if !wide.isEmpty {
            parts.append(wide.allSatisfy { $0.swatch != nil } ? 56 : CGFloat(wide.count) * (Self.chipHeight + 8) - 8)
        }
        if group.lengths != nil { parts.append(Self.glassHeight) }
        if !chips.isEmpty { let rows = CGFloat((chips.count + columns - 1) / columns); parts.append(rows * (Self.chipHeight + 8) - 8) }
        return parts.reduce(0, +) + 8 * CGFloat(max(parts.count - 1, 0))
    }

    @ViewBuilder private func section(_ group: OptionGroup, _ plugin: NotcholinoPlugin, _ columns: Int, across: Int) -> some View {
        let act: (String) -> Void = { plugin.performMenuAction($0); refreshSoon() }
        VStack(alignment: .leading, spacing: 8) {
            if let header = group.header {
                Text(header).font(Level.font(13)).foregroundStyle(Level.secondary).lineLimit(2).fixedSize(horizontal: false, vertical: true)
            }
            if let graph = group.graph {
                Landscape(values: graph.values, caption: graph.caption).frame(minHeight: Self.graphHeight, maxHeight: .infinity)
            }
            ForEach(group.steppers, id: \.id) { stepper in
                StepperRow(label: stepper.label, value: stepper.value, unit: stepper.unit,
                           range: stepper.min...stepper.max, step: stepper.step) { act("\(stepper.id)=\($0)") }
            }
            if !group.infos.isEmpty {
                let rows = stride(from: 0, to: group.infos.count, by: across).map { Array(group.infos[$0..<min($0 + across, group.infos.count)]) }
                VStack(spacing: 8) {
                    ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                        HStack(spacing: 8) { ForEach(Array(row.enumerated()), id: \.offset) { _, info in fact(info, narrow: row.count > 3) } }
                    }
                }
            }
            let wide = group.items.filter(\.wide), chips = group.plain
            if !wide.isEmpty, wide.allSatisfy({ $0.swatch != nil }) {
                HStack(spacing: 8) { ForEach(wide, id: \.id) { item in swatch(item) { act(item.id) } } }
            } else {
                // Wide options take a whole row (for text that doesn't fit in a small chip)
                ForEach(wide, id: \.id) { item in
                    if case .menu(item.id) = PluginShortcutAction.quick(for: plugin)?.command {
                        Button(item.title) { act(item.id) }.buttonStyle(LevelButtonStyle(.accent, height: 44))
                    } else {
                        optionChip(item) { act(item.id) }
                    }
                }
            }
            if let lengths = group.lengths {
                HStack(spacing: 8) {
                    ForEach(Array(zip(group.chips.filter { !$0.destructive }, lengths)), id: \.0.id) { item, length in
                        Button { act(item.id) } label: {
                            Glass(level: length, moving: item.checked, wave: 3, length: 60, radius: 12,
                                  color: item.checked ? Level.accent : Level.calm, onColor: item.checked ? Level.onAccent : Level.ink) {
                                Text(item.title).font(Level.font(15, .semibold)).lineLimit(2).minimumScaleFactor(0.7).multilineTextAlignment(.center)
                                    .padding(.horizontal, 4).padding(.bottom, 10)
                                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                            }
                        }
                        .buttonStyle(PressStyle())
                        .accessibilityLabel(item.title)
                        .accessibilityAddTraits(item.checked ? .isSelected : [])
                    }
                }
                .frame(minHeight: Self.glassHeight, maxHeight: .infinity)
            }
            if !chips.isEmpty {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: columns), spacing: 8) {
                    ForEach(chips, id: \.id) { item in optionChip(item) { act(item.id) } }
                }
            }
        }
    }

    /// A reading, large enough to be read from where you sit. A percentage is also a level.
    private func fact(_ info: InfoRow, narrow: Bool) -> some View {
        let level = PluginPreferences.level(own: nil, reading: info.value, active: false)
        let long = narrow || info.value.count > 12
        return Glass(level: level, moving: false, radius: 14, color: Level.calm, onColor: Level.ink) {
            VStack(alignment: .leading, spacing: 0) {
                Text(info.value.replacingOccurrences(of: " · ", with: ", ")).font(Level.font(long ? 15 : 20, .semibold)).lineLimit(long ? 2 : 1).minimumScaleFactor(0.6)
                Text(info.label).font(Level.font(12)).lineLimit(1).minimumScaleFactor(0.75).opacity(0.75)
            }
            .padding(.horizontal, narrow ? 8 : 12)
            .frame(maxWidth: .infinity, minHeight: Self.factHeight, maxHeight: .infinity, alignment: .leading)
        }
        .help("\(info.label): \(info.value)")
        .accessibilityElement(children: .combine)
    }

    private func swatch(_ item: Option, action: @escaping () -> Void) -> some View {
        let color = item.swatch ?? Level.raised
        return Button(action: action) {
            RoundedRectangle(cornerRadius: 12, style: .continuous).fill(color)
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Level.ink.opacity(0.16)))
                .overlay(alignment: .bottomLeading) {
                    Text(item.title.prefix(7)).font(Level.font(12, .semibold)).lineLimit(1).minimumScaleFactor(0.7).padding(8)
                        .foregroundStyle(SongColor.light(NSColor(color)) > 0.3 ? Level.onInk : Level.ink)
                }
                .frame(minHeight: 56, maxHeight: .infinity)
        }
        .buttonStyle(PressStyle())
        .help("Copy \(item.title)")
        .accessibilityLabel("Copy \(item.title)")
    }

    private struct Option { let id: String; let title: String; let checked: Bool; let destructive: Bool; var wide = false
        /// A title that starts with a color ("#FF8800") is shown as that color
        var swatch: Color? { title.hasPrefix("#") ? Color(hex: String(title.prefix(7))) : nil }
    }
    private struct Graph { var values: [Double]; var caption: String }
    private struct InfoRow { let label: String; let value: String }
    private struct StepperItem { let id: String; let label: String; let value: Int; let unit: String; let min: Int; let max: Int; let step: Int }
    private struct OptionGroup {
        var header: String?; var items: [Option]; var graph: Graph? = nil
        var infos: [InfoRow] = []; var steppers: [StepperItem] = []
        /// How full each option is, when they are lengths of time to choose from
        var lengths: [Double]? { PluginPreferences.lengths(of: chips.filter { !$0.destructive }.map(\.title)) }
        var isFewActions: Bool {
            header == nil && graph == nil && infos.isEmpty && steppers.isEmpty && (1...4).contains(items.count) && items.allSatisfy { !$0.checked && !$0.wide }
        }
        var chips: [Option] { items.filter { !$0.wide } }
        /// The chips that are not glasses: what stops it stands apart from the lengths it can run for
        var plain: [Option] { lengths == nil ? chips : chips.filter(\.destructive) }
    }

    /// Turns the plugin's menu dictionaries into groups (a header starts a new group)
    private func groups(of raw: [[String: Any]]) -> [OptionGroup] {
        var result: [OptionGroup] = [OptionGroup(header: nil, items: [])]
        for entry in raw {
            if let label = entry["stepper"] as? String, let id = entry["id"] as? String {
                // Number rows, like the read-only ones, come before any chips of their group
                if !result[result.count - 1].items.isEmpty || result[result.count - 1].graph != nil {
                    result.append(OptionGroup(header: nil, items: []))
                }
                let lo = entry["min"] as? Int ?? 0
                result[result.count - 1].steppers.append(StepperItem(
                    id: id, label: label, value: entry["value"] as? Int ?? lo, unit: entry["unit"] as? String ?? "",
                    min: lo, max: max(lo, entry["max"] as? Int ?? 999), step: max(1, entry["step"] as? Int ?? 1)))
            } else if let label = entry["info"] as? String {
                // Rows of "label  value" (consecutive ones share a group; chips come after them)
                if !result[result.count - 1].items.isEmpty || result[result.count - 1].graph != nil {
                    result.append(OptionGroup(header: nil, items: []))
                }
                result[result.count - 1].infos.append(InfoRow(label: label, value: entry["value"] as? String ?? ""))
            } else if let values = entry["graph"] as? [Double] {
                result.append(OptionGroup(header: nil, items: [],
                                          graph: Graph(values: values, caption: entry["caption"] as? String ?? "")))
                result.append(OptionGroup(header: nil, items: []))
            } else if let header = entry["header"] as? String {
                result.append(OptionGroup(header: header, items: []))
            } else if let id = entry["id"] as? String, let title = entry["title"] as? String {
                result[result.count - 1].items.append(Option(
                    id: id, title: title,
                    checked: entry["checked"] as? Bool ?? false,
                    destructive: entry["destructive"] as? Bool ?? false,
                    wide: entry["wide"] as? Bool ?? false))
            }
        }
        return result.filter { $0.header != nil || !$0.items.isEmpty || $0.graph != nil || !$0.infos.isEmpty || !$0.steppers.isEmpty }
    }

    private func optionChip(_ item: Option, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(item.title)
                .font(Level.font(13, .semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .foregroundStyle(item.checked ? Level.onAccent : (item.destructive ? Color(red: 1, green: 0.5, blue: 0.42) : Level.ink))
                .padding(.horizontal, 10)
                .frame(maxWidth: .infinity, alignment: item.wide ? .leading : .center)
                .frame(height: Self.chipHeight)
                .background(item.checked ? Level.accent : Level.raised, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .accessibilityAddTraits(item.checked ? .isSelected : [])
    }
}

/// What a plugin draws itself. Like an extension's page it is a real AppKit view, which SwiftUI's clipping and fades do not reach:
/// it comes in once the notch has grown and goes before the notch folds.
private struct PluginOwnView: View {
    let closing: Bool
    let make: () -> NSView
    @State private var shown = false

    var body: some View {
        Group {
            if shown && !closing { ExtensionViewHost(make: make) } else { Color.clear }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear { DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { shown = true } }
    }
}

// MARK: - Number rows for plugins

/// "Label   (−) 25 min (+)". A tap changes the number by one step, holding repeats.
private struct StepperRow: View {
    let label: String
    let value: Int
    let unit: String
    let range: ClosedRange<Int>
    let step: Int
    let onChange: (Int) -> Void

    @State private var current: Int

    init(label: String, value: Int, unit: String, range: ClosedRange<Int>, step: Int, onChange: @escaping (Int) -> Void) {
        self.label = label; self.value = value; self.unit = unit; self.range = range; self.step = step; self.onChange = onChange
        _current = State(initialValue: value)
    }

    var body: some View {
        HStack(spacing: 8) {
            Text(label)
                .font(Level.font(14))
                .foregroundStyle(Level.secondary)
            Spacer()
            HoldButton(symbol: "minus", enabled: current > range.lowerBound) { move(-step) }
            Text(unit.isEmpty ? "\(current)" : "\(current) \(unit)")
                .font(Level.font(15, .semibold))
                .foregroundStyle(Level.ink)
                .frame(width: 72)
            HoldButton(symbol: "plus", enabled: current < range.upperBound) { move(step) }
        }
        .onChange(of: value) { current = $0 }
    }

    private func move(_ delta: Int) {
        let next = min(max(current + delta, range.lowerBound), range.upperBound)
        guard next != current else { return }
        current = next
        onChange(next)
    }
}

/// A round button that acts once when pressed and keeps acting, faster and faster, while it is held
private struct HoldButton: View {
    let symbol: String
    let enabled: Bool
    let action: () -> Void
    @State private var task: Task<Void, Never>?

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 11, weight: .bold))
            .foregroundStyle(.white.opacity(enabled ? 1 : 0.3))
            .frame(width: 34, height: 34)
            .background(Level.raised, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { _ in
                    guard task == nil, enabled else { return }
                    task = Task {
                        action()
                        try? await Task.sleep(nanoseconds: 400_000_000)
                        var delay: UInt64 = 110_000_000
                        while !Task.isCancelled {
                            action()
                            try? await Task.sleep(nanoseconds: delay)
                            delay = max(40_000_000, delay - 6_000_000)
                        }
                    }
                }
                .onEnded { _ in task?.cancel(); task = nil })
            .onDisappear { task?.cancel(); task = nil }
    }
}

// MARK: - Small shared views

/// The `"graph"` of a plugin: what has been, as a landscape the page is filled with
struct Landscape: View {
    let values: [Double]
    let caption: String

    var body: some View {
        GeometryReader { geo in
            let pts = points(in: geo.size)
            ZStack(alignment: .topLeading) {
                Level.card
                if pts.count > 1 {
                    Path { p in
                        p.move(to: CGPoint(x: 0, y: geo.size.height))
                        pts.forEach { p.addLine(to: $0) }
                        p.addLine(to: CGPoint(x: geo.size.width, y: geo.size.height))
                        p.closeSubpath()
                    }
                    .fill(Level.accent)
                }
                // Above the highest point, so it never lies on the landscape
                Text(caption.replacingOccurrences(of: "  ·  ", with: ", ")).font(Level.font(12)).foregroundStyle(Level.secondary).lineLimit(1).padding(.horizontal, 12).padding(.top, 8)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(caption)
    }

    private func points(in size: CGSize) -> [CGPoint] {
        guard values.count > 1, let lo = values.min(), let hi = values.max() else { return [] }
        // Never zoom into noise: keep at least 6 units of range
        let span = max(hi - lo, 6), bottom = (hi + lo) / 2 - span / 2
        let top: CGFloat = 32, floor: CGFloat = 14
        return values.enumerated().map { i, v in
            CGPoint(x: size.width * CGFloat(i) / CGFloat(values.count - 1),
                    y: top + max(size.height - top - floor, 0) * (1 - CGFloat((v - bottom) / span)))
        }
    }
}
