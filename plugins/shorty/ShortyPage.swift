// SPDX-License-Identifier: GPL-3.0-only
import SwiftUI

struct ShortyPage: View {
    @ObservedObject var shelf: ShortyShelf

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text("Shorty").font(Level.font(22, .semibold)).foregroundStyle(Level.ink)
                Spacer(minLength: 0)
                Button("Open Shortcuts") { shelf.openApp() }.buttonStyle(LevelButtonStyle(height: 28))
            }
            .frame(height: 32).padding(.trailing, 72)
            if let names = shelf.names, names.isEmpty {
                VStack(spacing: 4) {
                    Text("You have no shortcuts yet").font(Level.font(18, .semibold)).foregroundStyle(Level.ink)
                    Text("Make one in the Shortcuts app, and it appears here.").font(Level.font(14)).foregroundStyle(Level.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView(.vertical, showsIndicators: false) {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                        ForEach(shelf.sorted, id: \.self) { tile($0) }
                    }
                }
            }
        }
        .onAppear { shelf.load() }
    }

    private func tile(_ name: String) -> some View {
        let running = shelf.running.contains(name), done = shelf.done.contains(name), pinned = shelf.pinned.contains(name)
        return Button { shelf.run(name) } label: {
            // It is not known how long a shortcut takes: a little that moves, then a full one
            Glass(level: done ? 1 : running ? 0.24 : 0, moving: running, wave: 4, length: 60, radius: 14) {
                HStack(spacing: 8) {
                    Text(name).font(Level.font(15, .semibold)).lineLimit(2).multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                    if done { Image(systemName: "checkmark").font(.system(size: 13, weight: .bold)) }
                    else if pinned { Image(systemName: "pin.fill").font(.system(size: 11)).opacity(0.7) }
                }
                .padding(.horizontal, 16).frame(maxWidth: .infinity).frame(height: 56)
            }
        }
        .buttonStyle(.plain)
        .contextMenu { Button(pinned ? String(localized: "Unpin") : String(localized: "Pin to the Top")) { shelf.pin(name) } }
        .help(name)
        .accessibilityLabel(name).accessibilityValue(running ? "running" : done ? "done" : "")
    }
}
