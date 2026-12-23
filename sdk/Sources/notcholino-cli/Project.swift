// SPDX-License-Identifier: GPL-3.0-only
import Foundation

/// The project in the current folder: plugin.json, CHANGELOG.md, media/ and Sources/<Target>/
struct Project {
    struct Info: Decodable {
        let id, target, name, version, principalClass: String
        let kind: String?
        var isExtension: Bool { kind == "extension" }
    }

    /// A project that was built, ready to be loaded
    struct Built { let project: Project; let bundle: URL }

    let folder: URL
    let info: Info
    private static let files = FileManager.default

    static func here() throws -> Project {
        let folder = URL(fileURLWithPath: files.currentDirectoryPath)
        guard let data = try? Data(contentsOf: folder.appendingPathComponent("plugin.json")) else {
            throw Problem("There is no plugin.json here. Go to the folder of your project, or make one with: notcholino new")
        }
        let info: Info
        do { info = try JSONDecoder().decode(Info.self, from: data) }
        catch { throw Problem("plugin.json could not be read. It needs id, target, name, version and principalClass, all text.\n\(error)") }
        // These become file names: nothing that could point somewhere else
        guard info.id.range(of: "^[a-z][a-z0-9]{1,23}$", options: .regularExpression) != nil,
              info.target.range(of: "^[A-Za-z][A-Za-z0-9]*$", options: .regularExpression) != nil else {
            throw Problem("plugin.json: \"id\" is 2 to 24 lowercase letters and digits, \"target\" letters and digits.")
        }
        return Project(folder: folder, info: info)
    }

    /// Builds with SwiftPM and puts the result in a bundle, as the app expects it
    func build() throws -> Built {
        try Self.run("/usr/bin/xcrun", ["swift", "build", "-c", "release", "--product", info.target], in: folder)
        let bin = try Self.run("/usr/bin/xcrun", ["swift", "build", "-c", "release", "--show-bin-path"], in: folder, quiet: true)
        let library = URL(fileURLWithPath: bin.trimmingCharacters(in: .whitespacesAndNewlines)).appendingPathComponent("lib\(info.target).dylib")
        guard Self.files.fileExists(atPath: library.path) else {
            throw Problem("The build made no \(library.lastPathComponent). Package.swift needs a product .library(name: \"\(info.target)\", type: .dynamic, ...).")
        }
        let bundle = folder.appendingPathComponent(".build/\(info.id).bundle")
        let code = bundle.appendingPathComponent("Contents/MacOS")
        if Self.files.fileExists(atPath: bundle.path) { try Self.files.removeItem(at: bundle) }
        try Self.files.createDirectory(at: code, withIntermediateDirectories: true)
        try Self.files.copyItem(at: library, to: code.appendingPathComponent(info.target))
        let plist: [String: Any] = [
            "CFBundleIdentifier": "dev.notcholino.community.\(info.id)", "CFBundleName": info.name, "CFBundleExecutable": info.target,
            "CFBundlePackageType": "BNDL", "CFBundleVersion": "1", "CFBundleShortVersionString": info.version,
            "NSPrincipalClass": info.principalClass
        ]
        try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0).write(to: bundle.appendingPathComponent("Contents/Info.plist"))
        try Self.run("/usr/bin/codesign", ["--force", "--sign", "-", bundle.path], in: folder, quiet: true)
        return Built(project: self, bundle: bundle)
    }

    func install() throws {
        let built = try build()
        let env = ProcessInfo.processInfo.environment[info.isExtension ? "NOTCHOLINO_EXTENSIONS_DIR" : "NOTCHOLINO_PLUGINS_DIR"]
        let folder = env.map { URL(fileURLWithPath: $0) }
            ?? Self.files.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Notcholino/\(info.isExtension ? "Extensions" : "Plugins")")
        try Self.files.createDirectory(at: folder, withIntermediateDirectories: true)
        let place = folder.appendingPathComponent("\(info.id).bundle")
        if Self.files.fileExists(atPath: place.path) { try Self.files.trashItem(at: place, resultingItemURL: nil) }
        try Self.files.copyItem(at: built.bundle, to: place)
        print("Installed \(place.path)")
        if info.isExtension { print("Switch on Developer mode in Settings → Add functions → For developers, if it is not on yet.") }
        print("Quit and reopen Notcholino to load it.")
    }

    /// Copies what the store needs, and only that, into community/ of a clone of Notcholino
    func share(_ args: [String]) throws {
        guard let path = args.first else { throw Problem("Say where your fork of Notcholino is: notcholino share ~/Code/Notcholino") }
        let fork = URL(fileURLWithPath: (path as NSString).expandingTildeInPath)
        guard Self.files.fileExists(atPath: fork.appendingPathComponent("scripts/check_plugins.py").path) else {
            throw Problem("\(fork.path) is not a clone of Notcholino.")
        }
        let place = fork.appendingPathComponent("community/\(info.isExtension ? "extensions" : "plugins")/\(info.id)")
        if Self.files.fileExists(atPath: place.path) { try Self.files.trashItem(at: place, resultingItemURL: nil) }
        try Self.files.createDirectory(at: place, withIntermediateDirectories: true)
        let sources = folder.appendingPathComponent("Sources/\(info.target)")
        for file in try Self.files.contentsOfDirectory(at: sources, includingPropertiesForKeys: nil) where file.pathExtension == "swift" {
            try Self.files.copyItem(at: file, to: place.appendingPathComponent(file.lastPathComponent))
        }
        for name in ["plugin.json", "CHANGELOG.md", "media"] {
            let from = folder.appendingPathComponent(name)
            if Self.files.fileExists(atPath: from.path) { try Self.files.copyItem(at: from, to: place.appendingPathComponent(name)) }
        }
        print("Copied to \(place.path)\n")
        try Self.run("/usr/bin/python3", ["scripts/gen_community_targets.py"], in: fork)
        do { try Self.run("/usr/bin/python3", ["scripts/check_plugins.py"], in: fork) }
        catch { throw Problem("\nThe store asks for a little more: see the lines that start with FAIL. Fix them in your project and share again.") }
        print("\nReady: commit what changed in community/ and open a pull request.")
    }

    /// Runs a tool; shows what it says unless `quiet`, and throws if it fails
    @discardableResult
    static func run(_ tool: String, _ args: [String], in folder: URL, quiet: Bool = false) throws -> String {
        let p = Process(), pipe = Pipe()
        p.executableURL = URL(fileURLWithPath: tool)
        p.arguments = args
        p.currentDirectoryURL = folder
        if quiet { p.standardOutput = pipe; p.standardError = pipe }
        try p.run()
        let out = quiet ? String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self) : ""
        p.waitUntilExit()
        guard p.terminationStatus == 0 else { throw Problem("\((tool as NSString).lastPathComponent) \(args.prefix(2).joined(separator: " ")) did not work.\n\(out)") }
        return out
    }
}
