// SPDX-License-Identifier: GPL-3.0-only
import SwiftUI

/// Each device is a glass as full as its battery
struct DevicesPage: View {
    @ObservedObject var store: DevicesStore

    var body: some View {
        Group {
            if !store.loaded {
                message(String(localized: "Looking for devices…"), nil)
            } else if store.devices.isEmpty {
                message(String(localized: "Nothing is connected"), String(localized: "Connect a mouse, a keyboard or your headphones, and they appear here."))
            } else {
                // Four side by side fill the page; more than that scroll
                let all = store.devices, rows = all.count > 4 ? 2 : 1
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHGrid(rows: Array(repeating: GridItem(.flexible(), spacing: 8), count: rows), spacing: 8) {
                        ForEach(all, id: \.name) { card($0, small: rows == 2).frame(width: width(all.count, rows)) }
                    }
                }
                .scrollDisabled(all.count <= 8)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear { store.refresh(ifOlderThan: 20) }
    }

    private func width(_ count: Int, _ rows: Int) -> CGFloat {
        let columns = CGFloat(min(max((count + rows - 1) / rows, 1), 4))
        return (720 - 8 * (columns - 1)) / columns
    }

    private func card(_ d: Device, small: Bool) -> some View {
        // Some devices tell their charge only when asked over Bluetooth: the first of them has the button for it
        let asks = store.needsBluetooth && d == store.devices.first { $0.parts.isEmpty }
        return Glass(level: Double(d.lowest ?? 0) / 100, moving: false) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 8) {
                    Image(systemName: d.icon).font(.system(size: 14, weight: .medium)).frame(width: 20)
                    Text(d.name).font(Level.font(14, .semibold)).lineLimit(1)
                }
                Spacer(minLength: 0)
                if let lowest = d.lowest {
                    Text("\(lowest)%").font(Level.font(small ? 26 : 44)).kerning(small ? 0 : -0.8)
                    if d.parts.count > 1 { Text(d.parts.map { "\($0.label) \($0.percent)%" }.joined(separator: "  ")).font(Level.font(13)).lineLimit(1).minimumScaleFactor(0.7) }
                } else if !asks {
                    Text("Connected").font(Level.font(small ? 14 : 18, .semibold))
                    if !small { Text("It does not say how charged it is").font(Level.font(13)) }
                }
            }
            .padding(small ? 12 : 16)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
        .help(d.name)
        .accessibilityElement(children: .combine)
        .overlay(alignment: .bottomLeading) {
            if asks { Button("Allow Bluetooth") { store.allowBluetooth() }.buttonStyle(LevelButtonStyle(.accent, height: small ? 30 : 36)).padding(small ? 10 : 14) }
        }
    }

    private func message(_ title: String, _ detail: String?) -> some View {
        VStack(spacing: 4) {
            Text(title).font(Level.font(18, .semibold)).foregroundStyle(Level.ink)
            if let detail { Text(detail).font(Level.font(14)).foregroundStyle(Level.secondary) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Level.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}
