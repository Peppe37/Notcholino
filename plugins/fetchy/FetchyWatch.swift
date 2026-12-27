// SPDX-License-Identifier: GPL-3.0-only
import Foundation

struct FetchyFile: Equatable, Identifiable {
    var url: URL, size: Int64, added: Date
    var id: String { url.path }
    var name: String { url.lastPathComponent }
}

/// What is new in a folder. It is told what is there each time something changes, and says what has arrived.
struct FetchyLedger {
    private var known: Set<String>?
    private var waiting: [String: Int64] = [:]

    /// Files a browser is still writing
    static func isPartial(_ name: String) -> Bool {
        ["crdownload", "download", "part", "partial", "opdownload", "tmp"].contains((name as NSString).pathExtension.lowercased()) || name.hasPrefix(".")
    }

    /// A file has arrived when it is whole: not empty, and as large as it was the last time
    mutating func look(_ files: [FetchyFile]) -> (arrived: [FetchyFile], again: Bool) {
        let names = Set(files.map(\.name))
        guard var seen = known else { known = names; return ([], false) }
        seen.formIntersection(names)
        var arrived: [FetchyFile] = []
        for f in files where !seen.contains(f.name) {
            if f.size > 0, waiting[f.name] == f.size { arrived.append(f); seen.insert(f.name); waiting[f.name] = nil } else { waiting[f.name] = f.size }
        }
        waiting = waiting.filter { names.contains($0.key) }
        known = seen
        return (arrived, !waiting.isEmpty)
    }
}

/// Watches one folder. The system says when it changes, so nothing runs while nothing happens.
final class FetchyWatch {
    private let folder: URL
    private let queue = DispatchQueue(label: "fetchy", qos: .utility)
    private var source: DispatchSourceFileSystemObject?
    private var ledger = FetchyLedger()
    private var planned = false, tries = 0
    /// Both called on the main thread
    var arrived: ([FetchyFile]) -> Void = { _ in }
    var latest: ([FetchyFile]) -> Void = { _ in }

    init(folder: URL) { self.folder = folder }
    deinit { source?.cancel() }

    /// False when the folder cannot be read
    func start() -> Bool {
        // Listing it is what makes macOS ask for permission
        guard (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) != nil else { return false }
        let fd = open(folder.path, O_EVTONLY)
        guard fd >= 0 else { return false }
        let s = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: .write, queue: queue)
        s.setEventHandler { [weak self] in self?.tries = 0; self?.plan(0.5) }
        s.setCancelHandler { close(fd) }
        s.resume()
        source = s
        queue.async { [weak self] in self?.scan() }
        return true
    }
    func stop() { source?.cancel(); source = nil }

    private func plan(_ delay: Double) {
        guard !planned else { return }
        planned = true
        queue.asyncAfter(deadline: .now() + delay) { [weak self] in self?.planned = false; self?.scan() }
    }

    private func scan() {
        guard source != nil else { return }
        let files = Self.list(folder), result = ledger.look(files)
        // One that is still growing is looked at again, more and more rarely, for about an hour
        if result.again, tries < 360 { tries += 1; plan(tries < 10 ? 1 : 10) }
        let last = Array(files.sorted { $0.added > $1.added }.prefix(6))
        DispatchQueue.main.async { [weak self] in
            self?.latest(last)
            if !result.arrived.isEmpty { self?.arrived(result.arrived) }
        }
    }

    static func list(_ folder: URL) -> [FetchyFile] {
        let keys: Set<URLResourceKey> = [.fileSizeKey, .addedToDirectoryDateKey, .creationDateKey, .isDirectoryKey]
        let all = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: Array(keys), options: .skipsHiddenFiles)) ?? []
        return all.filter { !FetchyLedger.isPartial($0.lastPathComponent) }.compactMap { url in
            guard let v = try? url.resourceValues(forKeys: keys) else { return nil }
            // A folder has no size of its own: it is there, or it is not
            return FetchyFile(url: url, size: v.isDirectory == true ? 1 : Int64(v.fileSize ?? 0), added: v.addedToDirectoryDate ?? v.creationDate ?? .distantPast)
        }
    }
}
