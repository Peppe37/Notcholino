// SPDX-License-Identifier: GPL-3.0-only
import Foundation

/// What a copied text is, so it can look like it
enum ClipKind: Equatable {
    case color(red: Double, green: Double, blue: Double)
    case link(site: String, rest: String)
    case code
    case words

    private static let coders = ["terminal", "iterm2", "iterm", "warp", "ghostty", "kitty", "alacritty", "xcode", "code", "visual studio code", "cursor", "zed",
                                 "sublime text", "nova", "intellij idea", "pycharm", "webstorm", "android studio"]

    init(_ text: String, from app: String) {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if let rgb = Self.color(t) { self = .color(red: rgb.0, green: rgb.1, blue: rgb.2); return }
        if let link = Self.link(t) { self = .link(site: link.0, rest: link.1); return }
        self = Self.coders.contains(app.lowercased()) || Self.looksLikeCode(t) ? .code : .words
    }

    /// A web address alone: its site, and what comes after it
    static func link(_ t: String) -> (String, String)? {
        guard t.count < 2000, !t.contains(where: \.isWhitespace), let url = URL(string: t), ["http", "https"].contains(url.scheme?.lowercased()),
              let host = url.host(), host.contains(".") || host == "localhost" else { return nil }
        let site = host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
        let rest = (url.path() + (url.query().map { "?" + $0 } ?? "")).removingPercentEncoding ?? url.path()
        return (site, rest == "/" ? "" : rest)
    }

    /// "#E9785C", "#abc", "rgb(233, 120, 92)"
    static func color(_ t: String) -> (Double, Double, Double)? {
        if t.hasPrefix("#") {
            var hex = String(t.dropFirst())
            if hex.count == 3 { hex = hex.map { "\($0)\($0)" }.joined() }
            guard hex.count == 6, let v = UInt32(hex, radix: 16) else { return nil }
            return (Double(v >> 16 & 255) / 255, Double(v >> 8 & 255) / 255, Double(v & 255) / 255)
        }
        let low = t.lowercased()
        guard low.hasPrefix("rgb("), low.hasSuffix(")") else { return nil }
        let parts = low.dropFirst(4).dropLast().split(whereSeparator: { ", ".contains($0) }).compactMap { Double($0) }
        guard parts.count == 3, parts.allSatisfy({ (0...255).contains($0) }) else { return nil }
        return (parts[0] / 255, parts[1] / 255, parts[2] / 255)
    }

    /// More than one line, most of which end or start as only code does
    static func looksLikeCode(_ t: String) -> Bool {
        let lines = t.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        guard lines.count > 1 else { return false }
        let starts = ["let ", "var ", "func ", "def ", "import ", "return ", "const ", "if (", "for (", "#include", "//", "git ", "npm ", "sudo ", "<", "}", "@"]
        let marks = lines.filter { l in l.hasSuffix("{") || l.hasSuffix(";") || l.hasSuffix("}") || l.hasSuffix("):") || starts.contains { l.hasPrefix($0) } }
        return marks.count * 2 >= lines.count
    }

    /// Dark text on a light color, light text on a dark one
    static func needsDarkText(_ r: Double, _ g: Double, _ b: Double) -> Bool {
        func linear(_ v: Double) -> Double { v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
        return 0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b) > 0.179
    }
}
