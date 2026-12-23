// SPDX-License-Identifier: GPL-3.0-only
import Darwin
import Foundation

/// Listens on a socket that is a file in a folder only this user can open: nothing is on the network, and no other user of the Mac can
/// reach it. The agents' command talks to it with curl, so there is no helper program to install.
final class CrewServer {
    struct Call {
        let path: String
        let headers: [String: String]
        let body: Data
        /// Send the answer (once). Empty for "nothing to say".
        let reply: (Data) -> Void
        /// Called on the main thread if whoever asked goes away before the answer
        let whenGone: (@escaping () -> Void) -> Void
    }

    static let largestBody = 16 << 20

    private let path: String
    private let handler: (Call) -> Void
    private let queue = DispatchQueue(label: "notcholino.crew.server")
    private var listener: DispatchSourceRead?
    private var open: [Int32: Connection] = [:]

    /// `handler` runs on the main thread
    init(path: String, handler: @escaping (Call) -> Void) { self.path = path; self.handler = handler }
    deinit { listener?.cancel() }

    func start() throws {
        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        let bytes = Array(path.utf8)
        guard bytes.count < MemoryLayout.size(ofValue: address.sun_path) else { throw POSIXError(.ENAMETOOLONG) }
        withUnsafeMutableBytes(of: &address.sun_path) { $0.copyBytes(from: bytes) }

        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { throw POSIXError(.init(rawValue: errno) ?? .EIO) }
        unlink(path)            // left behind if the app was killed
        let bound = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) }
        }
        guard bound == 0, chmod(path, 0o600) == 0, listen(fd, 32) == 0 else {
            let code = errno
            close(fd)
            throw POSIXError(.init(rawValue: code) ?? .EIO)
        }
        _ = fcntl(fd, F_SETFL, O_NONBLOCK)
        _ = fcntl(fd, F_SETFD, FD_CLOEXEC)
        let source = DispatchSource.makeReadSource(fileDescriptor: fd, queue: queue)
        source.setEventHandler { [weak self] in self?.accept(from: fd) }
        source.setCancelHandler { close(fd) }
        source.resume()
        listener = source
    }

    /// Everybody still waiting gets "nothing to say", so no agent stays stuck when the app quits
    func stop() {
        queue.sync {
            listener?.cancel()
            listener = nil
            for c in open.values { c.end(Data()) }
            open = [:]
        }
        unlink(path)
    }

    private func accept(from fd: Int32) {
        while true {
            let client = Darwin.accept(fd, nil, nil)
            guard client >= 0 else { return }
            var user = uid_t(), group = gid_t()
            guard getpeereid(client, &user, &group) == 0, user == getuid() else { close(client); continue }
            _ = fcntl(client, F_SETFL, O_NONBLOCK)
            _ = fcntl(client, F_SETFD, FD_CLOEXEC)
            var on: Int32 = 1
            setsockopt(client, SOL_SOCKET, SO_NOSIGPIPE, &on, socklen_t(MemoryLayout<Int32>.size))
            open[client] = Connection(client, queue: queue, ready: { [weak self] c in self?.arrived(c) },
                                      closed: { [weak self] in self?.open[client] = nil })
        }
    }

    private func arrived(_ c: Connection) {
        let call = Call(path: c.path, headers: c.headers, body: c.body,
                        reply: { [queue] data in queue.async { c.end(data) } },
                        whenGone: { [queue] work in queue.async { if c.isOver { if !c.answered { DispatchQueue.main.async(execute: work) } } else { c.gone = work } } })
        DispatchQueue.main.async { [handler] in handler(call) }
    }

    /// One request, one answer. Everything happens on the server's queue.
    private final class Connection {
        private(set) var path = "", headers: [String: String] = [:], body = Data()
        private(set) var isOver = false, answered = false
        var gone: (() -> Void)?
        private let fd: Int32
        private let source: DispatchSourceRead
        private var buffer = Data(), needed: Int?
        private let ready: (Connection) -> Void, closed: () -> Void
        private var isReady = false

        init(_ fd: Int32, queue: DispatchQueue, ready: @escaping (Connection) -> Void, closed: @escaping () -> Void) {
            self.fd = fd
            self.ready = ready
            self.closed = closed
            source = DispatchSource.makeReadSource(fileDescriptor: fd, queue: queue)
            source.setEventHandler { [weak self] in self?.receive() }
            source.setCancelHandler { close(fd) }
            source.resume()
        }

        private func receive() {
            var chunk = [UInt8](repeating: 0, count: 65536)
            while !isOver {
                let n = read(fd, &chunk, chunk.count)
                if n > 0 {
                    if !isReady { buffer.append(contentsOf: chunk[0..<n]); parse() }
                } else if n < 0, errno == EAGAIN || errno == EINTR {
                    return
                } else {
                    finish()
                    let work = gone
                    gone = nil
                    if let work { DispatchQueue.main.async(execute: work) }
                }
            }
        }

        private func parse() {
            if needed == nil {
                guard let end = buffer.range(of: Data("\r\n\r\n".utf8)) else { if buffer.count > 65536 { finish() }; return }
                let lines = String(decoding: buffer[..<end.lowerBound], as: UTF8.self).components(separatedBy: "\r\n")
                let first = lines[0].split(separator: " ")
                guard first.count >= 2, first[0] == "POST" else { finish(); return }
                path = String(first[1])
                for line in lines.dropFirst() {
                    if let colon = line.firstIndex(of: ":") {
                        headers[line[..<colon].lowercased()] = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
                    }
                }
                guard let length = Int(headers["content-length"] ?? "0"), (0...CrewServer.largestBody).contains(length) else { finish(); return }
                needed = length
                buffer = Data(buffer[end.upperBound...])
            }
            if let needed, buffer.count >= needed {
                body = Data(buffer.prefix(needed))
                buffer = Data()
                isReady = true
                ready(self)
            }
        }

        func end(_ answer: Data) {
            guard !isOver else { return }
            answered = true
            var out = Data("HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: \(answer.count)\r\nConnection: close\r\n\r\n".utf8)
            out.append(answer)
            // An answer is a few hundred bytes: it always fits in the socket's own buffer
            out.withUnsafeBytes { p in
                var sent = 0
                while sent < p.count {
                    let n = write(fd, p.baseAddress! + sent, p.count - sent)
                    if n <= 0 { break }
                    sent += n
                }
            }
            finish()
        }

        private func finish() {
            guard !isOver else { return }
            isOver = true
            source.cancel()
            closed()
        }
    }
}
