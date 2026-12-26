// SPDX-License-Identifier: GPL-3.0-only
import Foundation

/// What a web page says of itself in its first lines: a title and a picture
struct SitePage: Equatable {
    var title: String?
    var picture: URL?

    init(html: String, at address: URL) {
        var tags: [String: String] = [:]
        for tag in Self.all("<meta\\s[^>]*>", in: html) {
            guard let name = Self.attribute("property", of: tag) ?? Self.attribute("name", of: tag), let content = Self.attribute("content", of: tag), !content.isEmpty,
                  tags[name.lowercased()] == nil else { continue }
            tags[name.lowercased()] = Self.plain(content)
        }
        var name = tags["og:title"] ?? tags["twitter:title"]
        if name == nil, let t = Self.all("<title[^>]*>[^<]*", in: html).first, let end = t.firstIndex(of: ">") { name = Self.plain(String(t[t.index(after: end)...])) }
        title = name.flatMap { $0.isEmpty ? nil : String($0.prefix(140)) }
        picture = (tags["og:image"] ?? tags["og:image:url"] ?? tags["twitter:image"]).flatMap { URL(string: $0, relativeTo: address)?.absoluteURL }
        if picture?.scheme != "https" { picture = nil }
    }

    /// Whether opening it by itself does no harm. An address that signs you in, or that works once, is left alone; so is anything on your own network.
    static func canLook(_ address: URL) -> Bool {
        guard address.scheme?.lowercased() == "https", let host = address.host()?.lowercased(), host.contains("."), !host.contains(":"), address.user() == nil, address.port == nil,
              host.contains(where: \.isLetter), ![".local", ".lan", ".home", ".internal", ".test", ".localhost", ".ts.net", ".arpa"].contains(where: { host.hasSuffix($0) }) else { return false }
        let parts = URLComponents(url: address, resolvingAgainstBaseURL: false)
        let secret = ["token", "key", "code", "sig", "auth", "pass", "secret", "session", "otp", "invit", "verif", "confirm", "reset", "login", "signin", "logout", "unsubscribe", "magic", "share"]
        let names = (parts?.queryItems ?? []).map { $0.name.lowercased() } + address.pathComponents.map { $0.lowercased() }
        if names.contains(where: { n in secret.contains { n.contains($0) } }) { return false }
        // A long run of letters and digits is a key, not a name
        let values = (parts?.queryItems ?? []).compactMap(\.value) + address.pathComponents
        return !values.contains { v in v.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).contains { $0.count >= 20 && $0.contains(where: \.isNumber) } }
    }

    private static func all(_ pattern: String, in text: String) -> [String] {
        guard let r = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else { return [] }
        return r.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { Range($0.range, in: text).map { String(text[$0]) } }
    }

    private static func attribute(_ name: String, of tag: String) -> String? {
        guard let r = try? NSRegularExpression(pattern: "\\s\(name)\\s*=\\s*(?:\"([^\"]*)\"|'([^']*)')", options: .caseInsensitive),
              let m = r.firstMatch(in: tag, range: NSRange(tag.startIndex..., in: tag)) else { return nil }
        return (Range(m.range(at: 1), in: tag) ?? Range(m.range(at: 2), in: tag)).map { String(tag[$0]) }
    }

    private static func plain(_ s: String) -> String {
        var t = s
        for (a, b) in [("&quot;", "\""), ("&#39;", "'"), ("&#x27;", "'"), ("&apos;", "'"), ("&lt;", "<"), ("&gt;", ">"), ("&nbsp;", " "), ("&#8211;", "–"), ("&#8217;", "’"), ("&ndash;", "–"), ("&mdash;", "—"), ("&amp;", "&")] {
            t = t.replacingOccurrences(of: a, with: b)
        }
        return t.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }
}
