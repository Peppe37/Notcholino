// SPDX-License-Identifier: GPL-3.0-only
import SwiftUI

/// How Notchy feels. Its face and its arm tell it, so it reads without colours.
enum NotchyMood: String, CaseIterable {
    case calm, curious, happy, thinking, sleepy
}

/// Notchy: a small furry monster with two horns, two teeth and big eyes that follow the pointer. Its fur takes the colour of the
/// theme. Drawn with shapes in a 200 × 200 square. It moves only when something happens (a blink, a new mood, your voice), and
/// nothing runs while it is off the screen.
struct NotchyBuddy: View {
    var mood: NotchyMood = .calm
    var size: CGFloat = 60
    /// Where it looks: x and y from -1 to 1
    var gaze: CGPoint = .zero
    /// How loud you are speaking, 0 to 1: its fur stands on end
    var voice: CGFloat = 0
    /// Blinks by itself while true
    var alive = true
    /// Only the head, filling the square: for the few points beside the closed notch
    var small = false
    var accessories: Set<NotchyAccessory> = []

    @Environment(\.accessibilityReduceMotion) private var still
    @State private var blinking = false
    @State private var squash = CGSize(width: 1, height: 1)
    @State private var waving = false
    @State private var blinkTask: Task<Void, Never>?
    @State private var moodTask: Task<Void, Never>?

    private static let dark = Color(red: 0.11, green: 0.09, blue: 0)
    private var fur: Color { Level.accent }

    var body: some View {
        ZStack {
            if !small { legs; arm(.left).stroke(fur, style: Self.limb) }
            horns
            if !small, mood != .thinking { arm(rightArm).stroke(fur, style: Self.limb) }
            FurShape(puff: voice).fill(fur)
            face
            if !small, mood == .thinking {
                // In front of the body, a shade darker, or it would not be seen
                arm(rightArm).stroke(fur, style: Self.limb)
                arm(rightArm).stroke(.black.opacity(0.16), style: Self.limb)
            }
            ForEach(Array(accessories), id: \.self) { NotchyAccessoryView(accessory: $0).transition(.scale(scale: 0.4).combined(with: .opacity)) }
        }
        .frame(width: 200, height: 200)
        .scaleEffect(squash, anchor: .bottom)
        .animation(still ? nil : .spring(response: 0.34, dampingFraction: 0.62), value: mood)
        .animation(still ? nil : .spring(response: 0.3, dampingFraction: 0.5), value: squash)
        .animation(still ? nil : .easeInOut(duration: 0.17), value: waving)
        .animation(.easeOut(duration: 0.09), value: voice)
        .animation(.easeOut(duration: 0.12), value: gaze)
        .animation(.spring(response: 0.4, dampingFraction: 0.65), value: accessories)
        .scaleEffect(size / (small ? 158 : 200))
        .offset(y: small ? size * 0.03 : 0)
        .frame(width: size, height: size)
        .onChange(of: mood) { _, mood in react(to: mood) }
        .onAppear { startBlinking() }
        .onDisappear { blinkTask?.cancel(); blinkTask = nil; moodTask?.cancel(); waving = false; squash = CGSize(width: 1, height: 1) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Notchy")
        .accessibilityValue(Self.words[mood] ?? "")
    }

    private static let words: [NotchyMood: String] = [.curious: "listening", .thinking: "thinking", .happy: "happy", .sleepy: "sleepy"]
    private static let limb = StrokeStyle(lineWidth: 13, lineCap: .round, lineJoin: .round)

    // MARK: Body

    private var legs: some View {
        Path { p in
            for (x, foot) in [(78.0, 60.0), (122.0, 140.0)] {
                p.move(to: CGPoint(x: x, y: 150)); p.addLine(to: CGPoint(x: x, y: 182)); p.addLine(to: CGPoint(x: foot, y: 182))
            }
        }
        .stroke(fur, style: StrokeStyle(lineWidth: 14, lineCap: .round, lineJoin: .round))
    }

    private var horns: some View {
        let shape = Path { p in
            p.move(to: CGPoint(x: 64, y: 50)); p.addLine(to: CGPoint(x: 58, y: 20)); p.addLine(to: CGPoint(x: 86, y: 36)); p.closeSubpath()
            p.move(to: CGPoint(x: 136, y: 50)); p.addLine(to: CGPoint(x: 142, y: 20)); p.addLine(to: CGPoint(x: 114, y: 36)); p.closeSubpath()
        }
        return ZStack { shape.fill(Level.ink); shape.stroke(Level.ink, style: StrokeStyle(lineWidth: 5, lineJoin: .round)) }
    }

    private func arm(_ pose: ArmShape) -> ArmShape { pose }

    private var rightArm: ArmShape {
        switch mood {
        case .calm, .sleepy: return .rest
        case .curious:       return .ear
        case .thinking:      return .chin
        case .happy:         return waving ? .waveOut : .wave
        }
    }

    // MARK: Face

    private var face: some View {
        ZStack {
            eye.position(x: 77, y: 86)
            eye.position(x: 123, y: 86)
            mouth
        }
    }

    @ViewBuilder private var eye: some View {
        switch mood {
        case .happy, .sleepy:
            LidShape(up: mood == .happy).stroke(Self.dark, style: StrokeStyle(lineWidth: 8, lineCap: .round)).frame(width: 28, height: 14)
        default:
            let pupil: CGFloat = mood == .curious ? 26 : 20
            let look = mood == .thinking ? CGPoint(x: 0.7, y: -0.9) : gaze
            ZStack {
                Circle().fill(.white)
                // Keeps the eye apart from very light fur
                Circle().strokeBorder(.black.opacity(0.1), lineWidth: 2)
                ZStack {
                    Circle().fill(Self.dark)
                    Circle().fill(.white).frame(width: 7, height: 7).offset(x: -3, y: -4)
                }
                .frame(width: pupil, height: pupil)
                .offset(x: look.x * 8, y: look.y * 8)
            }
            .frame(width: 40, height: 40)
            .scaleEffect(x: 1, y: blinking ? 0.08 : 1)
            .animation(.easeOut(duration: 0.08), value: blinking)
        }
    }

    @ViewBuilder private var mouth: some View {
        switch mood {
        case .calm:
            Path { p in p.move(to: CGPoint(x: 86, y: 119)); p.addQuadCurve(to: CGPoint(x: 114, y: 119), control: CGPoint(x: 100, y: 131)) }
                .stroke(Self.dark, style: StrokeStyle(lineWidth: 5, lineCap: .round))
            tooth(x: 107, y: 124)
        case .happy:
            Path { p in p.move(to: CGPoint(x: 78, y: 113)); p.addQuadCurve(to: CGPoint(x: 122, y: 113), control: CGPoint(x: 100, y: 150)); p.closeSubpath() }
                .fill(Self.dark)
            tooth(x: 93, y: 113); tooth(x: 107, y: 113)
        case .curious:
            Ellipse().fill(Self.dark).frame(width: 15 + voice * 6, height: 18 + voice * 10).position(x: 100, y: 126)
        case .thinking:
            Path { p in p.move(to: CGPoint(x: 90, y: 125)); p.addQuadCurve(to: CGPoint(x: 111, y: 124), control: CGPoint(x: 101, y: 117)) }
                .stroke(Self.dark, style: StrokeStyle(lineWidth: 5, lineCap: .round))
        case .sleepy:
            Path { p in p.move(to: CGPoint(x: 94, y: 122)); p.addLine(to: CGPoint(x: 106, y: 122)) }
                .stroke(Self.dark, style: StrokeStyle(lineWidth: 5, lineCap: .round))
        }
    }

    private func tooth(x: CGFloat, y: CGFloat) -> some View {
        Path { p in p.move(to: CGPoint(x: x - 5, y: y)); p.addLine(to: CGPoint(x: x + 5, y: y)); p.addLine(to: CGPoint(x: x, y: y + 9)); p.closeSubpath() }.fill(.white)
    }

    // MARK: Life

    /// A small jump when the mood changes, and a wave when it is pleased
    private func react(to mood: NotchyMood) {
        moodTask?.cancel()
        guard !still else { return }
        moodTask = Task { @MainActor in
            squash = CGSize(width: 1.08, height: 0.9)
            try? await Task.sleep(nanoseconds: 110_000_000)
            squash = CGSize(width: 0.97, height: 1.05)
            try? await Task.sleep(nanoseconds: 150_000_000)
            squash = CGSize(width: 1, height: 1)
            guard mood == .happy else { waving = false; return }
            for _ in 0..<3 {
                waving = true
                try? await Task.sleep(nanoseconds: 170_000_000)
                waving = false
                try? await Task.sleep(nanoseconds: 170_000_000)
                if Task.isCancelled { waving = false; return }
            }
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

/// A round body with 22 tufts. `puff` makes them longer.
private struct FurShape: Shape {
    var puff: CGFloat
    var animatableData: CGFloat { get { puff } set { puff = newValue } }

    func path(in r: CGRect) -> Path {
        var p = Path()
        for i in 0..<44 {
            let long = i % 2 == 1
            let radius: CGFloat = long ? 72 + puff * 12 : 61
            let a = CGFloat(i) / 44 * 2 * .pi
            let point = CGPoint(x: 100 + radius * cos(a), y: 98 + radius * sin(a) * 0.95)
            if i == 0 { p.move(to: point) } else { p.addLine(to: point) }
        }
        p.closeSubpath()
        return p.union(p.strokedPath(StrokeStyle(lineWidth: 7, lineJoin: .round)))
    }
}

/// An arm from the shoulder to the hand, bent at the elbow
private struct ArmShape: Shape {
    var shoulder, elbow, hand: CGPoint
    typealias Pair = AnimatablePair<CGFloat, CGFloat>
    var animatableData: AnimatablePair<Pair, AnimatablePair<Pair, Pair>> {
        get { .init(.init(shoulder.x, shoulder.y), .init(.init(elbow.x, elbow.y), .init(hand.x, hand.y))) }
        set {
            shoulder = CGPoint(x: newValue.first.first, y: newValue.first.second)
            elbow = CGPoint(x: newValue.second.first.first, y: newValue.second.first.second)
            hand = CGPoint(x: newValue.second.second.first, y: newValue.second.second.second)
        }
    }

    static let left = ArmShape(shoulder: .init(x: 38, y: 108), elbow: .init(x: 18, y: 120), hand: .init(x: 20, y: 137))
    static let rest = ArmShape(shoulder: .init(x: 162, y: 108), elbow: .init(x: 182, y: 120), hand: .init(x: 180, y: 137))
    static let ear = ArmShape(shoulder: .init(x: 160, y: 104), elbow: .init(x: 200, y: 88), hand: .init(x: 181, y: 58))
    static let chin = ArmShape(shoulder: .init(x: 160, y: 118), elbow: .init(x: 174, y: 152), hand: .init(x: 124, y: 141))
    static let wave = ArmShape(shoulder: .init(x: 160, y: 96), elbow: .init(x: 186, y: 78), hand: .init(x: 184, y: 50))
    static let waveOut = ArmShape(shoulder: .init(x: 160, y: 96), elbow: .init(x: 188, y: 88), hand: .init(x: 193, y: 60))

    func path(in r: CGRect) -> Path {
        Path { p in p.move(to: shoulder); p.addQuadCurve(to: hand, control: elbow) }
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
                Path { p in p.addArc(center: CGPoint(x: 100, y: 92), radius: 73, startAngle: .degrees(196), endAngle: .degrees(344), clockwise: false) }
                    .stroke(Color(white: 0.2), style: StrokeStyle(lineWidth: 8, lineCap: .round))
                ForEach([30.0, 170.0], id: \.self) { x in
                    RoundedRectangle(cornerRadius: 9).fill(Color(white: 0.2)).frame(width: 20, height: 42).position(x: x, y: 88)
                }
            }
        case .tomato:
            ZStack {
                Ellipse().fill(Color(red: 0.9, green: 0.26, blue: 0.2)).frame(width: 40, height: 34).position(x: 100, y: 20)
                ForEach([-32.0, 0, 32], id: \.self) { a in
                    Capsule().fill(Color(red: 0.33, green: 0.68, blue: 0.35)).frame(width: 6, height: 15).offset(y: -5).rotationEffect(.degrees(a), anchor: .bottom)
                        .position(x: 100, y: 6)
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
