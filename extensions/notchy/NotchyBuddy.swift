// SPDX-License-Identifier: GPL-3.0-only
import SwiftUI

/// How Notchy feels. Its eyes and its arms tell it, so it reads without colours.
enum NotchyMood: String, CaseIterable {
    case calm, curious, happy, thinking, sleepy
}

/// Notchy: a small soft square with a notch in its head, two big eyes, and feet it hops on. It holds liquid, like everything in
/// Notcholino: it is as full as your day is done. Drawn with shapes in a 200 × 200 square, in the colour of the theme. It moves only
/// when something happens (a blink, a new mood, your voice, a thing ticked off), and nothing runs while it is off the screen.
struct NotchyBuddy: View {
    var mood: NotchyMood = .calm
    var size: CGFloat = 60
    /// How much liquid is in it, 0 to 1
    var fill: Double = 1
    /// Where it looks: x and y from -1 to 1
    var gaze: CGPoint = .zero
    /// How loud you are speaking, 0 to 1: it stretches and its liquid gets rough
    var voice: CGFloat = 0
    /// Blinks by itself while true
    var alive = true
    /// Only the body, filling the square: for the few points beside the closed notch
    var small = false
    var accessories: Set<NotchyAccessory> = []

    @Environment(\.accessibilityReduceMotion) private var still
    @ObservedObject private var themes = LevelThemes.shared
    @State private var blinking = false
    @State private var squash = CGSize(width: 1, height: 1)
    @State private var height: CGFloat = 0
    @State private var slosh: CGFloat = 0
    @State private var blinkTask: Task<Void, Never>?
    @State private var moodTask: Task<Void, Never>?

    private static let dark = Color(red: 0.13, green: 0.08, blue: 0.07)

    var body: some View {
        ZStack {
            if !small { feet; arms }
            ZStack {
                shell.fill(Level.accent)
                shell.fill(.white.opacity(0.42))
                LevelShape(level: 0.08 + 0.92 * min(max(fill, 0), 1), wave: 3 + slosh * 7 + voice * 7, length: 66)
                    .fill(Level.accent)
                    .frame(width: 136, height: 132).position(x: 100, y: 108)
                    .clipShape(shell)
                // Light from above, so it looks soft
                Capsule().fill(.white.opacity(0.28)).frame(width: 24, height: 8).rotationEffect(.degrees(-24)).position(x: 53, y: 62)
            }
            face
            ForEach(Array(accessories), id: \.self) { NotchyAccessoryView(accessory: $0).transition(.scale(scale: 0.4).combined(with: .opacity)) }
        }
        .frame(width: 200, height: 200)
        .scaleEffect(x: squash.width - voice * 0.03, y: squash.height + voice * 0.05, anchor: .bottom)
        .offset(y: height)
        .animation(still ? nil : .spring(response: 0.34, dampingFraction: 0.62), value: mood)
        .animation(still ? nil : .spring(response: 0.26, dampingFraction: 0.5), value: squash)
        .animation(still ? nil : .easeOut(duration: 0.16), value: height)
        .animation(still ? nil : .spring(response: 0.7, dampingFraction: 0.6), value: fill)
        .animation(still ? nil : .easeOut(duration: 0.5), value: slosh)
        .animation(.easeOut(duration: 0.09), value: voice)
        .animation(.easeOut(duration: 0.12), value: gaze)
        .animation(.spring(response: 0.4, dampingFraction: 0.65), value: accessories)
        .scaleEffect(size / (small ? 142 : 200))
        .offset(y: small ? -size * 0.05 : 0)
        .frame(width: size, height: size)
        .onChange(of: mood) { _, mood in react(to: mood) }
        .onChange(of: fill) { before, now in if now > before { react(to: .happy) } }
        .onAppear { startBlinking() }
        .onDisappear { blinkTask?.cancel(); blinkTask = nil; moodTask?.cancel(); squash = CGSize(width: 1, height: 1); height = 0; slosh = 0 }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Notchy")
        .accessibilityValue(Self.words[mood] ?? "")
    }

    private static let words: [NotchyMood: String] = [.curious: String(localized: "listening"), .thinking: String(localized: "thinking"), .happy: String(localized: "happy"), .sleepy: String(localized: "sleepy")]

    // MARK: Body

    private var shell: ShellShape { ShellShape() }

    private var feet: some View {
        ForEach([72.0, 128.0], id: \.self) { x in
            ZStack {
                UnevenRoundedRectangle(topLeadingRadius: 10, bottomLeadingRadius: 8, bottomTrailingRadius: 8, topTrailingRadius: 10).fill(Level.accent)
                UnevenRoundedRectangle(topLeadingRadius: 10, bottomLeadingRadius: 8, bottomTrailingRadius: 8, topTrailingRadius: 10).fill(.black.opacity(0.14))
            }
            .frame(width: 30, height: 26).position(x: x, y: 178)
        }
    }

    /// Two short arms: at its sides, or up when it is pleased, or one at its chin
    private var arms: some View {
        let up = mood == .happy, listening = mood == .curious
        return ZStack {
            arm(angle: up ? 140 : 24).position(x: 33, y: up ? 104 : 128)
            arm(angle: up || listening ? -140 : -24).position(x: 167, y: up || listening ? 104 : 128)
        }
    }
    private func arm(angle: Double) -> some View {
        ZStack { Capsule().fill(Level.accent); Capsule().fill(.black.opacity(0.14)) }
            .frame(width: 17, height: 34).rotationEffect(.degrees(angle))
    }

    // MARK: Face

    private var face: some View {
        let look = mood == .thinking ? CGPoint(x: 0.6, y: -0.9) : gaze
        return ZStack {
            if !small {
                ForEach([55.0, 145.0], id: \.self) { x in Ellipse().fill(Color(red: 1, green: 0.42, blue: 0.42).opacity(0.5)).frame(width: 20, height: 12).position(x: x, y: 125) }
            }
            eye.position(x: 74, y: 104)
            eye.position(x: 126, y: 104)
            mouth
        }
        .offset(x: look.x * 6, y: look.y * 5)
    }

    @ViewBuilder private var eye: some View {
        switch mood {
        case .happy, .sleepy:
            LidShape(up: mood == .happy).stroke(Self.dark, style: StrokeStyle(lineWidth: small ? 11 : 7.5, lineCap: .round)).frame(width: 24, height: 12)
        default:
            let wide: CGFloat = mood == .curious ? 1.15 : small ? 1.2 : 1
            ZStack {
                Capsule().fill(Self.dark).frame(width: 23, height: 31)
                Circle().fill(.white).frame(width: 9.5, height: 9.5).offset(x: -3.5, y: -7)
                Circle().fill(.white.opacity(0.75)).frame(width: 4.5, height: 4.5).offset(x: 4, y: 7)
            }
            .scaleEffect(x: wide, y: blinking ? 0.1 : wide)
            .animation(.easeOut(duration: 0.08), value: blinking)
        }
    }

    @ViewBuilder private var mouth: some View {
        let line = StrokeStyle(lineWidth: small ? 7 : 4.5, lineCap: .round, lineJoin: .round)
        switch mood {
        case .calm:
            Path { p in p.move(to: CGPoint(x: 92, y: 122)); p.addQuadCurve(to: CGPoint(x: 108, y: 122), control: CGPoint(x: 100, y: 132)) }.stroke(Self.dark, style: line)
        case .happy:
            Path { p in p.move(to: CGPoint(x: 88, y: 118)); p.addQuadCurve(to: CGPoint(x: 112, y: 118), control: CGPoint(x: 100, y: 146)); p.closeSubpath() }
                .fill(Self.dark)
            if !small { Ellipse().fill(Color(red: 1, green: 0.45, blue: 0.45)).frame(width: 10, height: 6).position(x: 100, y: 128) }
        case .curious:
            Ellipse().fill(Self.dark).frame(width: 9 + voice * 6, height: 10 + voice * 11).position(x: 100, y: 127)
        case .thinking:
            Path { p in p.move(to: CGPoint(x: 95, y: 126)); p.addLine(to: CGPoint(x: 107, y: 124)) }.stroke(Self.dark, style: line)
        case .sleepy:
            Path { p in p.move(to: CGPoint(x: 96, y: 125)); p.addLine(to: CGPoint(x: 104, y: 125)) }.stroke(Self.dark, style: line)
        }
    }

    // MARK: Life

    /// It settles into a new mood, and hops twice when it is pleased
    private func react(to mood: NotchyMood) {
        moodTask?.cancel()
        guard !still, !small else { return }
        moodTask = Task { @MainActor in
            slosh = 1
            for hop in 0..<(mood == .happy ? 2 : 1) {
                squash = CGSize(width: 1.07, height: 0.9)
                try? await Task.sleep(nanoseconds: 100_000_000)
                squash = CGSize(width: 0.96, height: 1.05)
                if mood == .happy { height = hop == 0 ? -16 : -9 }
                try? await Task.sleep(nanoseconds: 160_000_000)
                height = 0
                try? await Task.sleep(nanoseconds: 130_000_000)
                if Task.isCancelled { break }
            }
            squash = CGSize(width: 1, height: 1); height = 0; slosh = 0
        }
    }

    private func startBlinking() {
        guard alive, blinkTask == nil else { return }
        blinkTask = Task { @MainActor in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: UInt64(Double.random(in: 2.4...5.6) * 1_000_000_000))
                guard !Task.isCancelled else { return }
                blinking = true
                try? await Task.sleep(nanoseconds: 110_000_000)
                blinking = false
            }
        }
    }
}

// MARK: - Shapes

/// A soft square with a small notch at the top, like the one it lives in
struct ShellShape: Shape {
    func path(in r: CGRect) -> Path {
        let box = Path(roundedRect: CGRect(x: 32, y: 42, width: 136, height: 132), cornerRadius: 42, style: .continuous)
        let notch = Path { p in
            p.move(to: CGPoint(x: 74, y: 36)); p.addLine(to: CGPoint(x: 74, y: 42))
            p.addQuadCurve(to: CGPoint(x: 81, y: 47), control: CGPoint(x: 80, y: 42))
            p.addQuadCurve(to: CGPoint(x: 89, y: 53), control: CGPoint(x: 82, y: 53))
            p.addLine(to: CGPoint(x: 111, y: 53))
            p.addQuadCurve(to: CGPoint(x: 119, y: 47), control: CGPoint(x: 118, y: 53))
            p.addQuadCurve(to: CGPoint(x: 126, y: 42), control: CGPoint(x: 120, y: 42))
            p.addLine(to: CGPoint(x: 126, y: 36)); p.closeSubpath()
        }
        return box.subtracting(notch)
    }
}

/// A closed eye: arched when it smiles, hanging when it sleeps
private struct LidShape: Shape {
    let up: Bool
    func path(in r: CGRect) -> Path {
        Path { p in
            p.move(to: CGPoint(x: r.minX, y: up ? r.maxY : r.minY))
            p.addQuadCurve(to: CGPoint(x: r.maxX, y: up ? r.maxY : r.minY), control: CGPoint(x: r.midX, y: up ? r.minY - r.height * 0.6 : r.maxY + r.height * 0.4))
        }
    }
}

// MARK: - Accessories

/// What Notchy picks up from the Mac and from the official plugins, if they are installed
enum NotchyAccessory: String, Hashable {
    case headphones   // music is playing
    case tomato       // a Tomato timer is running
    case coffee       // Espresso is keeping the Mac awake

    /// What is going on right now. Cheap: three yes/no answers, asked only while Notchy's page is on screen.
    static func current() -> Set<NotchyAccessory> {
        var set: Set<NotchyAccessory> = []
        if NotchyBridge.shared.isMusicPlaying() { set.insert(.headphones) }
        for id in NotchyBridge.shared.activePluginIDs() {
            if id == "tomato" { set.insert(.tomato) }
            if id == "espresso" { set.insert(.coffee) }
        }
        return set
    }
}

/// In the same 200 × 200 square as the body
private struct NotchyAccessoryView: View {
    let accessory: NotchyAccessory

    var body: some View {
        switch accessory {
        case .headphones:
            ZStack {
                Path { p in p.addArc(center: CGPoint(x: 100, y: 106), radius: 74, startAngle: .degrees(196), endAngle: .degrees(344), clockwise: false) }
                    .stroke(Color(white: 0.2), style: StrokeStyle(lineWidth: 8, lineCap: .round))
                ForEach([30.0, 170.0], id: \.self) { x in
                    RoundedRectangle(cornerRadius: 9).fill(Color(white: 0.2)).frame(width: 20, height: 42).position(x: x, y: 104)
                }
            }
        case .tomato:
            ZStack {
                Ellipse().fill(Color(red: 0.9, green: 0.26, blue: 0.2)).frame(width: 40, height: 34).position(x: 100, y: 38)
                ForEach([-32.0, 0, 32], id: \.self) { a in
                    Capsule().fill(Color(red: 0.33, green: 0.68, blue: 0.35)).frame(width: 6, height: 15).offset(y: -5).rotationEffect(.degrees(a), anchor: .bottom)
                        .position(x: 100, y: 24)
                }
            }
        case .coffee:
            ZStack {
                Circle().stroke(.white, lineWidth: 5).frame(width: 17, height: 17).position(x: 6, y: 142)
                UnevenRoundedRectangle(topLeadingRadius: 3, bottomLeadingRadius: 10, bottomTrailingRadius: 10, topTrailingRadius: 3)
                    .fill(.white).frame(width: 34, height: 32).position(x: 24, y: 142)
                Capsule().fill(Color(red: 0.42, green: 0.26, blue: 0.16)).frame(width: 27, height: 6).position(x: 24, y: 130)
            }
        }
    }
}
