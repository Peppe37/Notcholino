// SPDX-License-Identifier: GPL-3.0-only
import SwiftUI

/// The last six downloads, each to open or to drag where it is needed
struct FetchyPage: View {
    @ObservedObject var files: FetchyFiles

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text(files.isOn ? String(localized: "Downloads") : "Fetchy").font(Level.font(22, .semibold)).foregroundStyle(Level.ink)
                Spacer(minLength: 0)
                if files.isOn { Button("Open Downloads") { files.openFolder() }.buttonStyle(LevelButtonStyle(height: 28)) }
            }
            .frame(height: 32).padding(.trailing, 72)
            if files.refused {
                message(String(localized: "macOS does not let Notcholino read your Downloads folder"), String(localized: "Turn it on in System Settings, Files and Folders, then start again.")) {
                    Button("Start") { files.set(true) }.buttonStyle(LevelButtonStyle())
                    Button("Open System Settings") { files.allow() }.buttonStyle(LevelButtonStyle(.accent))
                }
            } else if !files.isOn {
                message(String(localized: "Know when a download is finished"), String(localized: "macOS asks for your permission to read the Downloads folder.")) {
                    Button("Start") { files.set(true) }.buttonStyle(LevelButtonStyle(.accent))
                }
            } else if files.list.isEmpty {
                message(String(localized: "Nothing in your Downloads"), String(localized: "What you download appears here.")) {}
            } else {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) { ForEach(files.list) { FileTile(file: $0) } }
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }

    private func message(_ title: String, _ detail: String, @ViewBuilder buttons: () -> some View) -> some View {
        VStack(spacing: 4) {
            Text(title).font(Level.font(18, .semibold)).foregroundStyle(Level.ink)
            Text(detail).font(Level.font(14)).foregroundStyle(Level.secondary)
            HStack(spacing: 8) { buttons() }.padding(.top, 12)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct FileTile: View {
    let file: FetchyFile
    @State private var over = false

    var body: some View {
        HStack(spacing: 10) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: file.url.path)).resizable().frame(width: 40, height: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text(file.name).font(Level.font(14, .semibold)).foregroundStyle(Level.ink).lineLimit(1).truncationMode(.middle)
                Text(FetchyFiles.detail(file, file.added.formatted(.relative(presentation: .named)))).font(Level.font(12)).foregroundStyle(Level.secondary).lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12).frame(height: 76)
        .background(over ? Level.raised : Level.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .contentShape(Rectangle())
        .onHover { over = $0 }
        .onTapGesture { NSWorkspace.shared.open(file.url) }
        .onDrag { NSItemProvider(contentsOf: file.url) ?? NSItemProvider() }
        .contextMenu {
            Button("Open") { NSWorkspace.shared.open(file.url) }
            Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([file.url]) }
        }
        .help(file.name)
        .accessibilityElement(children: .combine).accessibilityAddTraits(.isButton)
        .accessibilityAction { NSWorkspace.shared.open(file.url) }
    }
}
