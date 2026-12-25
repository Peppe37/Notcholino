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

    var body: some View {
        // Re-read plugin state every second (countdowns, active state)
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            let _ = refresh
            if let plugin = pluginManager.loadedPlugins.first(where: { $0.pluginIdentifier == selectedID }) { page(plugin) }
        }
        .frame(height: NotchStyle.pageHeight, alignment: .topLeading)
        .pageMargins()
        .onChange(of: request, initial: true) { _, request in
            if let request { selectedID = request.pluginID }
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
                    PluginOwnView(closing: closing) { plugin.makePanelView?() ?? NSView() }
                        .frame(width: 352, height: min(max(CGFloat(plugin.panelHeight ?? 130), 40), 200))
                    options(plugin, columns: 3)
                } else {
                    glass(plugin)
                    options(plugin, columns: 4)
                }
            }
        }
    }

    /// Any plugin at a glance: its glass, with its reading or its state on it
    private func glass(_ plugin: NotcholinoPlugin) -> some View {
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
            .frame(width: 200, height: NotchStyle.pageHeight, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
    }

    private func options(_ plugin: NotcholinoPlugin, columns: Int) -> some View {
        let menu = plugin.menuItems()
        let grid = Array(repeating: GridItem(.flexible(), spacing: 8), count: columns)
        return ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 10) {
                if menu.isEmpty {
                    Text(PluginPreferences.guide(for: plugin)).font(Level.font(14, .regular)).foregroundStyle(Level.secondary)
                    if plugin.responds(to: #selector(NotcholinoPlugin.controlCenterButtonTapped)) {
                        Button(plugin.isActive ? "Turn off" : "Turn on") { plugin.controlCenterButtonTapped?(); refreshSoon() }
                            .buttonStyle(LevelButtonStyle(plugin.isActive ? .plain : .accent))
                    }
                }
                ForEach(Array(groups(of: menu).enumerated()), id: \.offset) { _, group in
                    if let header = group.header {
                        Text(header).font(Level.font(13)).foregroundStyle(Level.secondary)
                    }
                    if let graph = group.graph {
                        SparklineView(values: graph.values, caption: graph.caption, color: Level.accent)
                    }
                    ForEach(group.steppers, id: \.id) { stepper in
                        StepperRow(label: stepper.label, value: stepper.value, unit: stepper.unit,
                                   range: stepper.min...stepper.max, step: stepper.step) { newValue in
                            plugin.performMenuAction("\(stepper.id)=\(newValue)")
                            refreshSoon()
                        }
                    }
                    if !group.infos.isEmpty {
                        VStack(spacing: 6) {
                            ForEach(Array(group.infos.enumerated()), id: \.offset) { _, row in
                                HStack {
                                    Text(row.label).foregroundStyle(Level.secondary)
                                    Spacer()
                                    Text(row.value).foregroundStyle(Level.ink)
                                }
                                .font(Level.font(14))
                            }
                        }
                    }
                    // Wide options take a whole row (for text that doesn't fit in a small chip)
                    ForEach(group.items.filter { $0.wide }, id: \.id) { item in
                        optionChip(item) { plugin.performMenuAction(item.id); refreshSoon() }
                    }
                    if group.items.contains(where: { !$0.wide }) {
                        LazyVGrid(columns: grid, spacing: 8) {
                            ForEach(group.items.filter { !$0.wide }, id: \.id) { item in
                                optionChip(item) { plugin.performMenuAction(item.id); refreshSoon() }
                            }
                        }
                    }
                }
            }
            .padding(.vertical, 2)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private struct Option { let id: String; let title: String; let checked: Bool; let destructive: Bool; var wide = false }
    private struct Graph { var values: [Double]; var caption: String }
    private struct InfoRow { let label: String; let value: String }
    private struct StepperItem { let id: String; let label: String; let value: Int; let unit: String; let min: Int; let max: Int; let step: Int }
    private struct OptionGroup {
        var header: String?; var items: [Option]; var graph: Graph? = nil
        var infos: [InfoRow] = []; var steppers: [StepperItem] = []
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
                .frame(height: 34)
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

/// A compact line graph for plugins (the `"graph"` menu element)
struct SparklineView: View {
    let values: [Double]
    let caption: String
    let color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            GeometryReader { geo in
                let pts = points(in: geo.size)
                ZStack {
                    if pts.count > 1 {
                        Path { p in
                            p.move(to: CGPoint(x: pts[0].x, y: geo.size.height))
                            pts.forEach { p.addLine(to: $0) }
                            p.addLine(to: CGPoint(x: pts[pts.count - 1].x, y: geo.size.height))
                            p.closeSubpath()
                        }
                        .fill(color.opacity(0.2))
                        Path { p in
                            p.move(to: pts[0])
                            pts.dropFirst().forEach { p.addLine(to: $0) }
                        }
                        .stroke(color, style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
                    }
                }
            }
            .frame(height: 38)
            if !caption.isEmpty {
                Text(caption)
                    .font(Level.font(12))
                    .foregroundStyle(Level.secondary)
                    .lineLimit(1)
            }
        }
    }

    private func points(in size: CGSize) -> [CGPoint] {
        guard values.count > 1, let lo = values.min(), let hi = values.max() else { return [] }
        // Never zoom into noise: keep at least 6 units of range
        let span = max(hi - lo, 6)
        let mid = (hi + lo) / 2
        let bottom = mid - span / 2
        return values.enumerated().map { i, v in
            CGPoint(x: size.width * CGFloat(i) / CGFloat(values.count - 1),
                    y: size.height * (1 - CGFloat((v - bottom) / span)))
        }
    }
}

