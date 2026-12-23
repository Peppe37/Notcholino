// SPDX-License-Identifier: GPL-3.0-only
import Foundation

/// JSON that stays as the user wrote it: keys keep their order and values their exact spelling. Foundation's own reader would shuffle
/// somebody's settings file, and these are files people edit by hand.
indirect enum CrewJSON: Equatable {
    case object([Member])
    case array([CrewJSON])
    /// A string, a number, true, false or null, exactly as written
    case raw(String)

    struct Member: Equatable { var key: String; var value: CrewJSON }
    struct Unreadable: Error {}

    static func string(_ s: String) -> CrewJSON { .raw(quoted(s)) }
    static func number(_ n: Int) -> CrewJSON { .raw(String(n)) }

    static func quoted(_ s: String) -> String {
        var out = "\""
        for u in s.unicodeScalars {
            switch u {
            case "\"": out += "\\\""
            case "\\": out += "\\\\"
            case "\n": out += "\\n"
            case "\r": out += "\\r"
            case "\t": out += "\\t"
            default: if u.value < 0x20 { out += String(format: "\\u%04x", u.value) } else { out.unicodeScalars.append(u) }
            }
        }
        return out + "\""
    }

    // MARK: Looking inside

    var text: String? {
        guard case .raw(let r) = self, r.hasPrefix("\"") else { return nil }
        return try? JSONSerialization.jsonObject(with: Data(r.utf8), options: .fragmentsAllowed) as? String
    }
    var items: [CrewJSON]? { if case .array(let a) = self { return a } else { return nil } }

    subscript(_ key: String) -> CrewJSON? {
        get {
            guard case .object(let members) = self else { return nil }
            return members.last { $0.key == key }?.value
        }
        set {
            guard case .object(var members) = self else { return }
            if let i = members.lastIndex(where: { $0.key == key }) {
                if let newValue { members[i].value = newValue } else { members.removeAll { $0.key == key } }
            } else if let newValue {
                members.append(Member(key: key, value: newValue))
            }
            self = .object(members)
        }
    }

    // MARK: Writing

    func written(_ indent: String = "") -> String {
        let inner = indent + "  "
        switch self {
        case .raw(let r): return r
        case .array(let a):
            if a.isEmpty { return "[]" }
            return "[\n" + a.map { inner + $0.written(inner) }.joined(separator: ",\n") + "\n\(indent)]"
        case .object(let o):
            if o.isEmpty { return "{}" }
            return "{\n" + o.map { "\(inner)\(Self.quoted($0.key)): \($0.value.written(inner))" }.joined(separator: ",\n") + "\n\(indent)}"
        }
    }

    // MARK: Reading

    static func read(_ data: Data) throws -> CrewJSON {
        // Foundation decides what is valid JSON (a file with comments is not, and is left alone); this only keeps the order
        guard (try? JSONSerialization.jsonObject(with: data, options: .fragmentsAllowed)) != nil else { throw Unreadable() }
        var bytes = [UInt8](data)
        if bytes.starts(with: [0xEF, 0xBB, 0xBF]) { bytes.removeFirst(3) }
        var reader = Reader(bytes: bytes)
        return try reader.value()
    }

    private struct Reader {
        let bytes: [UInt8]
        var i = 0

        mutating func skip() { while i < bytes.count, [0x20, 0x0A, 0x0D, 0x09].contains(bytes[i]) { i += 1 } }
        func at(_ c: Character) -> Bool { i < bytes.count && bytes[i] == c.asciiValue }

        mutating func value() throws -> CrewJSON {
            skip()
            if at("{") {
                i += 1
                var members: [Member] = []
                while true {
                    skip()
                    if at("}") { i += 1; return .object(members) }
                    if at(",") { i += 1; continue }
                    guard let key = CrewJSON.raw(try rawString()).text else { throw Unreadable() }
                    skip()
                    guard at(":") else { throw Unreadable() }
                    i += 1
                    members.append(Member(key: key, value: try value()))
                }
            }
            if at("[") {
                i += 1
                var items: [CrewJSON] = []
                while true {
                    skip()
                    if at("]") { i += 1; return .array(items) }
                    if at(",") { i += 1; continue }
                    items.append(try value())
                }
            }
            if at("\"") { return .raw(try rawString()) }
            let start = i
            while i < bytes.count, ![0x2C, 0x5D, 0x7D, 0x20, 0x0A, 0x0D, 0x09].contains(bytes[i]) { i += 1 }
            guard i > start else { throw Unreadable() }
            return .raw(String(decoding: bytes[start..<i], as: UTF8.self))
        }

        mutating func rawString() throws -> String {
            guard at("\"") else { throw Unreadable() }
            let start = i
            i += 1
            while i < bytes.count, bytes[i] != 0x22 { i += bytes[i] == 0x5C ? 2 : 1 }
            guard i < bytes.count else { throw Unreadable() }
            i += 1
            return String(decoding: bytes[start..<i], as: UTF8.self)
        }
    }
}
