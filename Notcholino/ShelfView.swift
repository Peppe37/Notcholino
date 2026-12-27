// SPDX-License-Identifier: GPL-3.0-only
import SwiftUI

/// The shelf panel of the notch: a row of the files waiting there, to drag out whenever you like
struct ShelfNotchView: View {
    @ObservedObject private var shelf = ShelfManager.shared
    var dropTargeted: Bool
    /// The file is over the half that asks the assistant
    var asks = false
    @ObservedObject private var extensions = ExtensionManager.shared

    var body: some View {
        if shelf.dragActive, let assistant = extensions.fileAssistant {
            HStack(spacing: NotchStyle.gap) {
                zone("tray.and.arrow.down", String(localized: "Keep it here"), on: dropTargeted && !asks)
                zone(ExtensionManager.symbol(of: assistant), String(localized: "Ask \(assistant.extensionName)"), on: dropTargeted && asks)
            }
            .pageMargins()
        } else {
            files
        }
    }

    private func zone(_ symbol: String, _ title: String, on: Bool) -> some View {
        VStack(spacing: 10) {
            Image(systemName: symbol).font(.system(size: 28)).foregroundStyle(on ? Level.onAccent : Level.ink).id(on)
            Text(title).font(Level.font(17, .semibold))
        }
        .foregroundStyle(on ? Level.onAccent : Level.ink)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(on ? Level.accent : Level.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .animation(.easeOut(duration: 0.12), value: on)
    }

    private var files: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Shelf")
                    .font(Level.font(26, .semibold))
                    .foregroundStyle(Level.ink)
                if !shelf.items.isEmpty {
                    Text("\(shelf.items.count)")
                        .font(Level.font(16))
                        .foregroundStyle(Level.secondary)
                }
                Spacer()
                if !shelf.items.isEmpty {
                    Button("AirDrop") { shelf.airDrop(shelf.items) }
                        .buttonStyle(LevelButtonStyle())
                        .help("Send everything on the Shelf with AirDrop")
                    Button("Clear") { withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { shelf.removeAll() } }
                        .buttonStyle(LevelButtonStyle())
                }
            }
            .padding(.horizontal, 32)
            .padding(.top, 8)

            if shelf.items.isEmpty && shelf.pending == 0 {
                dropHint
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(shelf.items) { item in ShelfTile(item: item) }
                        if shelf.pending > 0 {
                            ProgressView().controlSize(.small).frame(width: 96, height: 88)
                        }
                    }
                    .padding(.horizontal, 32)
                }
                .frame(height: 124)
            }
            Spacer(minLength: 0)
        }
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color.white.opacity(dropTargeted ? 0.55 : 0), style: StrokeStyle(lineWidth: 2, dash: [6, 5]))
                .padding(.horizontal, 14)
                .padding(.bottom, 8)
        )
    }

    private var dropHint: some View {
        VStack(spacing: 6) {
            Image(systemName: "tray.and.arrow.down")
                .font(.system(size: 26, weight: .regular))
            Text("Drop files here")
                .font(Level.font(14))
        }
        .foregroundStyle(Level.secondary)
        .frame(maxWidth: .infinity)
        .frame(height: 124)
    }
}

private struct ShelfTile: View {
    let item: ShelfItem
    @ObservedObject private var shelf = ShelfManager.shared
    @State private var hovered = false

    var body: some View {
        VStack(spacing: 5) {
            ZStack(alignment: .topTrailing) {
                Group {
                    if let image = shelf.thumbnails[item.id] {
                        Image(nsImage: image).resizable().scaledToFill()
                    } else {
                        Color.white.opacity(0.08)
                    }
                }
                .frame(width: 88, height: 88)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                if hovered {
                    Button(action: remove) {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 17))
                            .symbolRenderingMode(.palette)
                            .foregroundStyle(.white, Color.black.opacity(0.75))
                    }
                    .buttonStyle(.plain)
                    .offset(x: 5, y: -5)
                    .help("Remove").accessibilityLabel("Remove")
                }
            }
            Text(item.name)
                .font(Level.font(12))
                .foregroundStyle(Level.secondary)
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(width: 92)
        }
        .frame(width: 96)
        .contentShape(Rectangle())
        .onHover { hovered = $0 }
        .onAppear { shelf.loadThumbnail(for: item) }
        // Dragging out gives the file itself; it also stays on the shelf
        .onDrag {
            shelf.draggingOut = true
            return NSItemProvider(contentsOf: shelf.url(for: item)) ?? NSItemProvider()
        }
        .onTapGesture(count: 2) { open() }
        .contextMenu {
            Button("Open", action: open)
            Button("Show in Finder", action: reveal)
            Divider()
            Button("Copy", action: copy)
            Button("Send with AirDrop") { shelf.airDrop([item]) }
            Divider()
            Button("Remove", action: remove)
        }
        .help("Drag it where you need it. Double-click to open, right-click for more.")
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(item.name)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { open() }
        .accessibilityAction(named: Text("Show in Finder")) { reveal() }
        .accessibilityAction(named: Text("Copy")) { copy() }
        .accessibilityAction(named: Text("Send with AirDrop")) { shelf.airDrop([item]) }
        .accessibilityAction(named: Text("Remove")) { remove() }
    }

    private func open() { NSWorkspace.shared.open(shelf.url(for: item)) }
    private func reveal() { NSWorkspace.shared.activateFileViewerSelecting([shelf.url(for: item)]) }
    private func copy() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.writeObjects([shelf.url(for: item) as NSURL])
    }
    private func remove() { withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { shelf.remove(item) } }
}
