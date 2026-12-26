// SPDX-License-Identifier: GPL-3.0-only
import Foundation

/// What a copied text is, so it can look like it
enum ClipKind: Equatable {
    case color(red: Double, green: Double, blue: Double)
    case link(site: String, rest: String)
    case code
    case words

    /// Terminals and editors, by identifier: their names change with the language of the Mac ("Terminale")
    private static let coders = ["com.apple.terminal", "com.googlecode.iterm2", "dev.warp.", "com.mitchellh.ghostty", "net.kovidgoyal.kitty", "org.alacritty", "io.alacritty",
                                 "com.github.wez.wezterm", "com.apple.dt.xcode", "com.microsoft.vscode", "com.vscodium", "com.todesktop.230313mzl4w4u92", "dev.zed.",
                                 "com.sublimetext", "com.panic.nova", "com.jetbrains.", "com.google.android.studio"]

    /// `app` is the identifier of the app it was copied in
    init(_ text: String, from app: String) {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if let rgb = Self.color(t) { self = .color(red: rgb.0, green: rgb.1, blue: rgb.2); return }
        if let link = Self.link(t) { self = .link(site: link.0, rest: link.1); return }
        self = Self.coders.contains { app.lowercased().hasPrefix($0) } || Self.looksLikeCode(t) ? .code : .words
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

    /// At least half of its lines are ones that only code or a command has
    static func looksLikeCode(_ t: String) -> Bool {
        let lines = t.prefix(4000).split(separator: "\n").prefix(40).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        guard !lines.isEmpty else { return false }
        return lines.filter { isCommand($0) || isCode($0) }.count * 2 >= lines.count
    }

    private static let shapes = [
        "[;{}]$", "^[}\\])]+[,;)]*$", "^(//|/\\*|#!|#include\\b|<!--)",
        "^</?[a-zA-Z][\\w-]*(\\s[^>]*)?/?>",                                        // <div class="a">
        "^(export |public |private |static |final |async )*(func|function|class|struct|enum|interface|fn|def)\\s+\\w+.*[({:]",
        "^(let|var|const|val)\\s+[\\w{\\[].*=", "^(import|from|using|package)\\s+[\\w@{*\"'.]+(;|$|\\s+(from|import|as)\\s)", "^return\\b.*[;()]",
        "^(if|for|while|elif|else|try|except|with|switch|case)\\b.*[:{]$", "=>|->\\s*\\w+\\s*[{:]",
        "^(?!rgb)[\\w.]+\\([^)]*\\)$",                                                     // print("a")
        "^[\\w.\\[\\]\"']+\\s*(=|:=|\\+=|-=)\\s*\\S", "^\"[^\"]+\"\\s*:\\s*\\S", "^[\\[{].*[\\]}]$", "^@\\w+(\\(|$)",
        "^(SELECT|INSERT INTO|UPDATE|DELETE FROM|CREATE TABLE|ALTER TABLE)\\s.*\\b(FROM|VALUES|SET|WHERE|ADD|\\()"
    ].compactMap { try? NSRegularExpression(pattern: $0) }

    private static func isCode(_ line: String) -> Bool {
        let all = NSRange(line.startIndex..., in: line)
        return shapes.contains { $0.firstMatch(in: line, range: all) != nil }
    }

    private static let tools: Set<String> = ["brew", "git", "gh", "npm", "npx", "pnpm", "yarn", "bun", "node", "deno", "pip", "pip3", "uv", "python", "python3", "ruby", "gem", "bundle", "cargo",
        "rustup", "go", "swift", "swiftc", "xcodebuild", "xcodegen", "xcrun", "pod", "make", "cmake", "docker", "docker-compose", "podman", "kubectl", "helm", "terraform", "curl", "wget", "ssh",
        "scp", "rsync", "cd", "ls", "cat", "cp", "mv", "rm", "mkdir", "touch", "chmod", "chown", "ln", "tar", "unzip", "grep", "find", "sed", "awk", "echo", "export", "source", "sudo", "apt",
        "apt-get", "dnf", "pacman", "systemctl", "launchctl", "defaults", "killall", "kill", "open", "code", "claude", "codex", "ollama", "vim", "nano", "tail", "head", "ps", "xattr", "codesign"]
    /// Names of tools that are words too: "go home", "make sure", "find me"
    private static let wordy: Set<String> = ["go", "make", "open", "find", "cat", "code", "head", "tail", "touch", "source", "kill", "swift", "ruby", "node", "bundle", "python", "yarn", "gem",
        "export", "claude", "codex", "echo", "bun", "pod", "helm", "go", "defaults"]
    private static let prose: Set<String> = ["is", "are", "was", "the", "a", "an", "and", "or", "to", "of", "has", "can", "will", "for", "in", "on", "it", "e", "è", "di", "il", "la", "per", "con", "non", "che"]

    /// "brew install xcodegen", "scripts/run.sh --fast", "marta@mac ~ % ls"
    private static func isCommand(_ line: String) -> Bool {
        if line.hasPrefix("$ ") || line.range(of: "^\\S+@\\S+.*[%$#]( |$)", options: .regularExpression) != nil { return true }
        let words = line.split(separator: " ").map(String.init)
        guard let first = words.first else { return false }
        // A script by its path
        if first.contains("/"), !first.contains("://"), first.hasPrefix("./") || first.hasPrefix("~/")
            || first.range(of: "\\.(sh|zsh|py|js|ts|rb|pl|command)$", options: .regularExpression) != nil { return true }
        guard tools.contains(first), words.count > 1, !prose.contains(words[1].lowercased()) else { return false }
        guard wordy.contains(first) else { return !line.hasSuffix(".") || line.hasSuffix(" .") }
        // Something no sentence has: an option, a path, a pipe, a file
        return words.dropFirst().contains { $0.hasPrefix("-") && $0.count > 1 || $0.contains("/") || $0 == "|" || $0 == "&&" || $0 == "." || $0.contains("=")
            || $0.range(of: "\\w\\.[a-z]{1,5}$", options: .regularExpression) != nil }
    }

    /// Dark text on a light color, light text on a dark one
    static func needsDarkText(_ r: Double, _ g: Double, _ b: Double) -> Bool {
        func linear(_ v: Double) -> Double { v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
        return 0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b) > 0.179
    }
}
