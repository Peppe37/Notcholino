// SPDX-License-Identifier: GPL-3.0-only
import Foundation

/// A new project: small, working, and ready to be changed into something else
enum Template {
    static func create(_ args: [String]) throws {
        guard args.count >= 3, ["plugin", "extension"].contains(args[0]) else { throw Problem(Notcholino.usage) }
        let isExtension = args[0] == "extension", id = args[1], name = args[2]
        guard id.range(of: "^[a-z][a-z0-9]{1,23}$", options: .regularExpression) != nil else { throw Problem("The id is 2 to 24 lowercase letters and digits, starting with a letter: \"\(id)\" is not.") }
        guard name.range(of: "^[A-Z][A-Za-z0-9]*$", options: .regularExpression) != nil else { throw Problem("The name starts with a capital and has only letters and digits: \"\(name)\" is not.") }
        guard !name.lowercased().contains("notcholino"), !id.contains("notcholino") else { throw Problem("The name of the project is reserved for what the project makes: choose another.") }
        let parent = URL(fileURLWithPath: ((args.count > 3 ? args[3] : ".") as NSString).expandingTildeInPath)
        let folder = parent.appendingPathComponent(name)
        guard !FileManager.default.fileExists(atPath: folder.path) else { throw Problem("\(folder.path) is already there.") }

        let cls = name + (isExtension ? "Extension" : "Plugin")
        func write(_ text: String, _ path: String) throws {
            let file = folder.appendingPathComponent(path)
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(text.utf8).write(to: file)
        }
        // NOTCHOLINO_SDK: a clone to use in place of the published SDK, to work on the SDK itself
        let sdk = ProcessInfo.processInfo.environment["NOTCHOLINO_SDK"].map { ".package(name: \"Notcholino\", path: \"\($0)\")" }
            ?? ".package(url: \"https://github.com/Peppe37/Notcholino.git\", from: \"1.3.0\")"
        try write(package(name, sdk: sdk), "Package.swift")
        try write(isExtension ? extensionCode(id, name, cls) : pluginCode(id, name, cls), "Sources/\(name)/\(cls).swift")
        try write(json(id, name, cls, isExtension), "plugin.json")
        let day = ISO8601DateFormatter.string(from: Date(), timeZone: .current, formatOptions: [.withFullDate])
        try write("# Changelog\n\n## [0.1.0] - \(day)\n\n### Added\n- First version.\n", "CHANGELOG.md")
        try write(".build/\n.DS_Store\n", ".gitignore")
        try FileManager.default.createDirectory(at: folder.appendingPathComponent("media"), withIntermediateDirectories: true)

        print("""
        Made \(folder.path)

        cd "\(folder.path)"
        swift run notcholino check      # does it load, and what does it show
        swift run notcholino install    # try it in Notcholino

        Your code is in Sources/\(name)/\(cls).swift
        """)
    }

    private static func package(_ name: String, sdk: String) -> String { """
        // swift-tools-version: 5.9
        import PackageDescription

        let package = Package(
            name: "\(name)",
            platforms: [.macOS(.v14)],
            products: [.library(name: "\(name)", type: .dynamic, targets: ["\(name)"])],
            dependencies: [\(sdk)],
            targets: [.target(name: "\(name)", dependencies: [.product(name: "NotcholinoSDK", package: "Notcholino")])]
        )

        """ }

    /// The store builds the source together with the API, without the package: hence the "if"
    private static let imports = """
        // SPDX-License-Identifier: GPL-3.0-only
        import AppKit
        #if canImport(NotcholinoSDK)
        import NotcholinoSDK
        #endif
        """

    private static func pluginCode(_ id: String, _ name: String, _ cls: String) -> String { """
        \(imports)

        /// A button in the Control Center. This one counts; make it do your thing.
        @objc(\(cls))
        final class \(cls): NSObject, NotcholinoPlugin {
            var apiVersion: Int { notcholinoPluginAPIVersion }
            var pluginIdentifier: String { "\(id)" }
            var pluginName: String { "\(name)" }
            var pluginVersion: String { Bundle(for: \(cls).self).infoDictionary?["CFBundleShortVersionString"] as? String ?? "0" }
            var pluginAuthor: String { "Your name" }
            var pluginDescription: String { "What it does, in one line." }

            private var count = 0
            private var popup: (([String: Any]) -> Void)?

            /// Keep this to show a small popup under the notch
            func setPopupHandler(_ handler: @escaping ([String: Any]) -> Void) { popup = handler }

            // The button. The symbol is one of Apple's: https://developer.apple.com/sf-symbols/
            var controlCenterIcon: String { "puzzlepiece.extension" }
            var controlCenterLabel: String { count > 0 ? "\\(count)" : "" }
            var isActive: Bool { count > 0 }
            var statusText: String { "" }

            // What opens when the button is clicked
            func menuItems() -> [[String: Any]] {
                [["id": "add", "title": "Count one more"], ["id": "reset", "title": "Reset", "destructive": true]]
            }

            func performMenuAction(_ id: String) {
                count = id == "add" ? count + 1 : 0
                if count == 10 { popup?(["title": "That makes ten", "icon": "hand.thumbsup.fill"]) }
            }
        }

        """ }

    private static func extensionCode(_ id: String, _ name: String, _ cls: String) -> String { """
        \(imports)
        import SwiftUI

        /// A page of its own in the notch
        @objc(\(cls))
        final class \(cls): NSObject, NotcholinoExtension {
            var apiVersion: Int { notcholinoExtensionAPIVersion }
            var extensionIdentifier: String { "\(id)" }
            var extensionName: String { "\(name)" }
            var extensionVersion: String { Bundle(for: \(cls).self).infoDictionary?["CFBundleShortVersionString"] as? String ?? "0" }
            var extensionAuthor: String { "Your name" }
            var extensionDescription: String { "What it does, in one line." }
            /// One of Apple's symbols: https://developer.apple.com/sf-symbols/
            var extensionSymbol: String { "puzzlepiece.extension" }

            func makePageView() -> NSView {
                let view = NSHostingView(rootView: \(name)Page())
                view.sizingOptions = []        // the notch decides the size, not the page
                return view
            }
        }

        /// The notch is always black, so this is always light on dark
        struct \(name)Page: View {
            @AppStorage("\(id)Count") private var count = 0

            var body: some View {
                HStack(spacing: 16) {
                    Text("\\(count)").font(.system(size: 40, weight: .semibold).monospacedDigit())
                    Button("Count one more") { count += 1 }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.horizontal, 24)
                .environment(\\.colorScheme, .dark)
            }
        }

        """ }

    private static func json(_ id: String, _ name: String, _ cls: String, _ isExtension: Bool) -> String { """
        {
          "id": "\(id)",
          "target": "\(name)",
          "kind": "\(isExtension ? "extension" : "plugin")",
          "principalClass": "\(cls)",
          "name": "\(name)",
          "description": "What it does, in one line.",
          "author": "Your name",
          "publisher": { "name": "Your name", "github": "yourhandle" },
          "icon": "puzzlepiece.extension",
          "version": "0.1.0",
          "apiVersion": 1,
          "minAppVersion": "1.2.0",
          "category": "Utilities",
          "tags": ["words", "people", "search for"],
          "details": "A paragraph for its page in the store: what it is for, what you see and how you use it. At least a couple of sentences.",
          "features": ["The first thing it does", "The second thing it does"],
          "permissions": "No permission needed.",
          "capabilities": []
        }

        """ }
}
