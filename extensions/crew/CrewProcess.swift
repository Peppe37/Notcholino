// SPDX-License-Identifier: GPL-3.0-only
import AppKit
import Darwin

/// Which program an agent is, and which window it lives in, from the process that ran Crew's command
struct CrewPlace: Equatable {
    var pid: pid_t?
    /// "ttys003": the terminal tab it is in
    var tty: String?
    /// The app it is in: a terminal, an editor, or the agent's own app
    var app: String?

    private static let shells: Set<String> = ["sh", "bash", "zsh", "dash", "fish", "env", "login", "hook", "crew", "curl"]

    static func find(from start: pid_t, app hint: String?) -> CrewPlace {
        var place = CrewPlace(app: hint.flatMap { $0.isEmpty ? nil : $0 })
        var pid = start
        for _ in 0..<16 where pid > 1 {
            guard let p = info(pid) else { break }
            if place.pid == nil, !shells.contains(p.name.trimmingCharacters(in: CharacterSet(charactersIn: "-"))) {
                place.pid = pid
                place.tty = p.tty
            }
            // The app that really is above it is right even where the inherited name is not (a tab opened from another app)
            if let app = NSRunningApplication(processIdentifier: pid), app.activationPolicy == .regular, let id = app.bundleIdentifier {
                place.app = id
                break
            }
            pid = p.parent
        }
        return place
    }

    private static func info(_ pid: pid_t) -> (name: String, parent: pid_t, tty: String?)? {
        var p = kinfo_proc(), size = MemoryLayout<kinfo_proc>.stride
        var query = [CTL_KERN, KERN_PROC, KERN_PROC_PID, pid]
        guard sysctl(&query, 4, &p, &size, nil, 0) == 0, size > 0 else { return nil }
        let name = withUnsafeBytes(of: &p.kp_proc.p_comm) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
        let device = p.kp_eproc.e_tdev
        let tty = device == -1 ? nil : devname(device, S_IFCHR).map { String(cString: $0) }
        return (name, p.kp_eproc.e_ppid, tty)
    }

    var isInFront: Bool { app != nil && NSWorkspace.shared.frontmostApplication?.bundleIdentifier == app }

    /// Brings its window forward. `exactTab` asks Terminal and iTerm for the right tab, for which macOS wants the user's permission.
    func show(exactTab: Bool, failed: @escaping (String) -> Void) {
        guard let app, let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: app) else {
            failed(String(localized: "It is not clear which window it is in"))
            return
        }
        let open = NSWorkspace.OpenConfiguration()
        open.activates = true
        NSWorkspace.shared.openApplication(at: url, configuration: open) { _, _ in }
        guard exactTab, let tty, let script = Self.script(app: app, tty: tty) else { return }
        DispatchQueue.global(qos: .userInitiated).async {
            let p = Process(), input = Pipe()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
            p.arguments = ["-"]
            p.standardInput = input
            p.standardOutput = FileHandle.nullDevice
            p.standardError = FileHandle.nullDevice
            guard (try? p.run()) != nil else { return }
            try? input.fileHandleForWriting.write(contentsOf: Data(script.utf8))
            try? input.fileHandleForWriting.close()
            p.waitUntilExit()
            if p.terminationStatus != 0 {
                DispatchQueue.main.async { failed(String(localized: "Allow it in System Settings, Privacy & Security, Automation, to go to the exact tab")) }
            }
        }
    }

    /// `tty` comes from the system, and is still checked: it goes inside a script
    static func script(app: String, tty: String) -> String? {
        guard tty.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber) }) else { return nil }
        switch app {
        case "com.apple.Terminal":
            return """
            tell application id "com.apple.Terminal"
              repeat with w in windows
                repeat with t in tabs of w
                  if tty of t is "/dev/\(tty)" then
                    set selected of t to true
                    set index of w to 1
                    return
                  end if
                end repeat
              end repeat
            end tell
            """
        case "com.googlecode.iterm2":
            return """
            tell application id "com.googlecode.iterm2"
              repeat with w in windows
                repeat with t in tabs of w
                  repeat with s in sessions of t
                    if tty of s is "/dev/\(tty)" then
                      select w
                      select t
                      select s
                      return
                    end if
                  end repeat
                end repeat
              end repeat
            end tell
            """
        default: return nil
        }
    }
}
