// SPDX-License-Identifier: GPL-3.0-only
import Foundation

/// Talks to the Notes app with a short AppleScript, run by `osascript` so that waiting for Notes (it may have to open, and macOS asks
/// for permission the first time) never holds up the notch. The script goes in through standard input: the text of a note never
/// appears in the list of running commands.
enum AppleNotes {
    struct Failure: LocalizedError { let errorDescription: String? }

    static func create(_ text: String, folder: String?, completion: @escaping (Result<String, Error>) -> Void) {
        run(script(for: text, folder: folder)) { completion($0) }
    }

    static func show(_ id: String, completion: @escaping (Error?) -> Void) {
        run("tell application \"Notes\"\nshow note id \(literal(id))\nactivate\nend tell") { result in
            if case .failure(let e) = result { completion(e) } else { completion(nil) }
        }
    }

    static func script(for text: String, folder: String?) -> String {
        let make = "make new note"
        let body = "with properties {body:\(literal(html(text)))}"
        guard let folder else { return "tell application \"Notes\"\nreturn id of (\(make) \(body))\nend tell" }
        let name = literal(folder)
        return """
        tell application "Notes"
        if not (exists folder \(name)) then make new folder with properties {name:\(name)}
        return id of (\(make) at folder \(name) \(body))
        end tell
        """
    }

    /// Notes takes HTML, one block per line; it uses the first line as the title
    static func html(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines).components(separatedBy: .newlines).enumerated().map { i, line in
            let safe = line.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
                .replacingOccurrences(of: ">", with: "&gt;")
            if i == 0 { return "<h1>\(safe)</h1>" }
            return safe.isEmpty ? "<div><br></div>" : "<div>\(safe)</div>"
        }.joined()
    }

    /// An AppleScript string, which nothing in the text can end early
    static func literal(_ s: String) -> String {
        "\"" + s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") + "\""
    }

    private static func run(_ source: String, completion: @escaping (Result<String, Error>) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async {
            let process = Process(), input = Pipe(), output = Pipe(), errors = Pipe()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
            process.arguments = ["-"]
            process.standardInput = input
            process.standardOutput = output
            process.standardError = errors
            let result: Result<String, Error>
            do {
                try process.run()
                try input.fileHandleForWriting.write(contentsOf: Data(source.utf8))
                try input.fileHandleForWriting.close()
                let out = output.fileHandleForReading.readDataToEndOfFile(), err = errors.fileHandleForReading.readDataToEndOfFile()
                process.waitUntilExit()
                let message = String(decoding: err, as: UTF8.self)
                if process.terminationStatus == 0 {
                    result = .success(String(decoding: out, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines))
                } else if message.contains("-1743") {
                    result = .failure(Failure(errorDescription: String(localized: "Allow Notes for Notcholino in System Settings → Privacy & Security → Automation.")))
                } else if message.contains("-1728") {
                    result = .failure(Failure(errorDescription: String(localized: "That note is no longer in Apple Notes.")))
                } else {
                    result = .failure(Failure(errorDescription: String(localized: "Apple Notes did not answer. Open Notes and try again.")))
                }
            } catch {
                result = .failure(error)
            }
            DispatchQueue.main.async { completion(result) }
        }
    }
}
