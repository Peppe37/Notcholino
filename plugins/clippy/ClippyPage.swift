// SPDX-License-Identifier: GPL-3.0-only
import SwiftUI
import UniformTypeIdentifiers

/// What you copied, each thing looking like what it is. A click copies it again.
struct ClippyPage: View {
    let plugin: ClippyPlugin
    @State private var searching = false
    @State private var query = ""
    @State private var copied: UUID?
    @State private var refresh = 0
    @FocusState private var typing: Bool

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            let _ = refresh
            let all = plugin.clips
            let shown = query.isEmpty ? all : all.filter { $0.entry.searchable.localizedCaseInsensitiveContains(query) || $0.app.localizedCaseInsensitiveContains(query) }
            VStack(spacing: 10) {
                HStack(spacing: 8) {
                    if searching {
                        TextField("", text: $query, prompt: Text("A word, or an app").foregroundStyle(Level.secondary))
                            .textFieldStyle(.plain).font(Level.font(26, .semibold)).foregroundStyle(Level.ink).tint(Level.accent)
                            .focused($typing)
                            .onExitCommand(perform: closeSearch)
                            .accessibilityLabel("Search what you copied")
                    } else {
                        Text(title(all)).font(Level.font(26, .semibold)).kerning(-0.3).foregroundStyle(Level.ink)
                    }
                    Spacer(minLength: 16)
                    if !all.isEmpty {
                        if !searching { Button("Clear") { plugin.performMenuAction("clear"); refresh += 1 }.buttonStyle(LevelButtonStyle()) }
                        Button { searching ? closeSearch() : openSearch() } label: {
                            Image(systemName: searching ? "xmark" : "magnifyingglass").font(.system(size: 15, weight: .semibold))
                        }
                        .buttonStyle(LevelButtonStyle())
                        .help(searching ? String(localized: "Close the search") : String(localized: "Search"))
                        .accessibilityLabel(searching ? String(localized: "Close the search") : String(localized: "Search"))
                    }
                }
                .frame(height: 48)
                if shown.isEmpty {
                    Text(all.isEmpty ? String(localized: "What you copy will show up here") : String(localized: "Nothing like that"))
                        .font(Level.font(16)).foregroundStyle(Level.secondary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Level.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                } else {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            ForEach(shown) { clip in
                                Button { copy(clip) } label: { ClipCard(clip: clip, copied: copied == clip.id) }
                                    .buttonStyle(ClipPress())
                                    .help("Copy again")
                            }
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
            }
        }
    }

    private func title(_ clips: [ClippyPlugin.Clip]) -> String {
        guard let oldest = clips.last else { return String(localized: "Nothing copied yet") }
        return Calendar.current.isDateInToday(oldest.date) ? String(localized: "Copied today") : String(localized: "Copied lately")
    }

    private func openSearch() {
        searching = true
        DispatchQueue.main.async { typing = true }
    }

    private func closeSearch() {
        searching = false; query = ""; typing = false
        NSApp.keyWindow?.makeFirstResponder(nil)
    }

    private func copy(_ clip: ClippyPlugin.Clip) {
        // The order stays: things must not move under the pointer
        plugin.putBack(clip)
        copied = clip.id
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { if copied == clip.id { copied = nil } }
    }
}

private struct ClipPress: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.8 : 1).animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

extension ClippyPlugin.Entry {
    var searchable: String {
        switch self {
        case .text(let s): return s
        case .image(_, let label): return label
        case .files(let urls): return urls.map(\.lastPathComponent).joined(separator: " ")
        }
    }
}

private struct ClipCard: View {
    let clip: ClippyPlugin.Clip
    let copied: Bool
    @ObservedObject private var previews = ClipPreviews.shared

    private var caption: String {
        if copied { return String(localized: "Copied") }
        let ago = Date().timeIntervalSince(clip.date)
        let when = ago < 60 ? String(localized: "just now") : (Calendar.current.isDateInToday(clip.date)
            ? clip.date.formatted(date: .omitted, time: .shortened) : clip.date.formatted(.dateTime.weekday(.wide)))
        return clip.app.isEmpty ? when.prefix(1).uppercased() + when.dropFirst() : "\(clip.app), \(when)"
    }

    var body: some View {
        switch clip.entry {
        case .text(let text):
            let short = String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(300))
            switch ClipKind(text, from: clip.appID) {
            case .color(let r, let g, let b):
                card(width: 120, back: Color(red: r, green: g, blue: b), ink: ClipKind.needsDarkText(r, g, b) ? Level.onInk : Level.ink) {
                    Text(short).font(Level.font(17, .semibold)).minimumScaleFactor(0.6).lineLimit(2)
                }
            case .link(let site, let rest):
                let address = URL(string: text.trimmingCharacters(in: .whitespacesAndNewlines))
                linkCard(site: site, rest: rest, page: address.flatMap { previews.sites[$0] })
                    .onAppear { if let address { previews.look(atSite: address) } }
            case .code:
                card(width: 220, back: Level.raised, ink: Level.ink, quiet: Level.secondary) {
                    Text(short).font(.system(size: 12, design: .monospaced)).lineSpacing(3).lineLimit(5)
                }
            case .words:
                card(width: short.count > 24 ? 190 : 140, back: Level.ink, ink: Level.onInk) {
                    Text(short).font(Level.font(17)).lineLimit(4)
                }
            }
        case .image(let image, let label):
            picture(image, name: nil, spoken: label)
        case .files(let urls):
            fileCard(urls).onAppear { for url in urls.prefix(3) { previews.look(atFile: url) } }
        }
    }

    // MARK: Cards with something to see

    /// A picture fills its card; the file name, if it has one, is on it
    private func picture(_ image: NSImage, name: String?, spoken: String) -> some View {
        ZStack(alignment: .bottomLeading) {
            Image(nsImage: image).resizable().scaledToFill().frame(width: imageWidth(image), height: 150)
            Text(copied ? String(localized: "Copied") : name ?? caption).font(Level.font(12, copied ? .semibold : .medium)).foregroundStyle(copied ? Level.onInk : .white).lineLimit(1).truncationMode(.middle)
                .padding(.horizontal, 8).frame(height: 24)
                .background(copied ? Level.ink : .black.opacity(0.72), in: RoundedRectangle(cornerRadius: 8, style: .continuous)).padding(8)
        }
        .frame(width: imageWidth(image), height: 150)
        .background(Level.raised)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(spoken), \(caption)")
    }

    @ViewBuilder private func linkCard(site: String, rest: String, page: ClipPreviews.Site?) -> some View {
        if let image = page?.picture {
            VStack(alignment: .leading, spacing: 0) {
                Image(nsImage: image).resizable().scaledToFill().frame(width: 200, height: 82).clipped()
                VStack(alignment: .leading, spacing: 2) {
                    Text(page?.title ?? rest).font(Level.font(14, .semibold)).foregroundStyle(Level.ink).lineLimit(2)
                    Spacer(minLength: 0)
                    Text(copied ? String(localized: "Copied") : site).font(Level.font(12, copied ? .semibold : .medium)).foregroundStyle(copied ? Level.ink : Level.secondary).lineLimit(1)
                }
                .padding(.horizontal, 12).padding(.vertical, 8)
            }
            .frame(width: 200, height: 150, alignment: .topLeading)
            .background(Level.raised)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .contentShape(Rectangle())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(page?.title ?? site), \(caption)")
        } else {
            card(width: 190, back: Level.accent, ink: Level.onAccent) {
                VStack(alignment: .leading, spacing: 4) {
                    Image(systemName: "link").font(.system(size: 14, weight: .semibold)).frame(height: 18)
                    Text(site).font(Level.font(17, .semibold)).lineLimit(1).minimumScaleFactor(0.7)
                    if let words = page?.title ?? (rest.isEmpty ? nil : rest) { Text(words).font(Level.font(12)).lineLimit(2).truncationMode(page?.title == nil ? .middle : .tail) }
                }
            }
        }
    }

    @ViewBuilder private func fileCard(_ urls: [URL]) -> some View {
        let seen = urls.prefix(3).compactMap { previews.files[$0] }
        if urls.count == 1, let image = seen.first, UTType(filenameExtension: urls[0].pathExtension)?.conforms(to: .audiovisualContent) == true
            || UTType(filenameExtension: urls[0].pathExtension)?.conforms(to: .image) == true {
            picture(image, name: urls[0].lastPathComponent, spoken: urls[0].lastPathComponent)
        } else if !seen.isEmpty {
            card(width: seen.count > 1 ? 180 : 150, back: Level.card, ink: Level.ink, quiet: Level.secondary) {
                VStack(alignment: .leading, spacing: 8) {
                    // Several are a small pile, the first on top
                    HStack(spacing: -28) {
                        ForEach(Array(seen.enumerated()), id: \.offset) { i, image in
                            Image(nsImage: image).resizable().scaledToFit().frame(maxWidth: 84, maxHeight: 72)
                                .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 4, style: .continuous).strokeBorder(.black.opacity(0.12)))
                                .zIndex(Double(-i))
                        }
                    }
                    .frame(height: 72, alignment: .leading)
                    Text(clip.entry.title).font(Level.font(13, .semibold)).lineLimit(1).truncationMode(.middle)
                }
            }
        } else {
            // Folders, apps, and what has no preview: its icon
            card(width: 150, back: Level.card, ink: Level.ink, quiet: Level.secondary) {
                VStack(alignment: .leading, spacing: 8) {
                    // Several files are a small pile
                    HStack(spacing: -20) {
                        ForEach(Array(urls.prefix(2).enumerated()), id: \.offset) { i, url in
                            Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable().frame(width: 48, height: 48).zIndex(Double(-i))
                        }
                    }
                    Text(clip.entry.title).font(Level.font(14, .semibold)).lineLimit(2).truncationMode(.middle)
                }
            }
        }
    }

    private func imageWidth(_ image: NSImage) -> CGFloat {
        image.size.height > 0 ? min(max(150 * image.size.width / image.size.height, 90), 260) : 150
    }

    private func card(width: CGFloat, back: Color, ink: Color, quiet: Color? = nil, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            content().multilineTextAlignment(.leading)
            Spacer(minLength: 4)
            Text(caption).font(Level.font(12, copied ? .semibold : .medium)).foregroundStyle(quiet ?? ink).lineLimit(1).truncationMode(.middle)
        }
        .foregroundStyle(ink)
        .padding(14)
        .frame(width: width, height: 150, alignment: .topLeading)
        .background(back, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}
