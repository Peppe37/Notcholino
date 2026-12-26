// SPDX-License-Identifier: GPL-3.0-only
import AppKit
import ImageIO
import QuickLookThumbnailing

/// The pictures on the cards: what is in a file, as the Finder shows it, and what a web address leads to, if you want that.
/// Made when a card is on screen, kept in memory only, and forgotten with the list.
@MainActor final class ClipPreviews: ObservableObject {
    static let shared = ClipPreviews()

    struct Site { var title: String?; var picture: NSImage? }
    @Published private(set) var files: [URL: NSImage] = [:]
    @Published private(set) var sites: [URL: Site] = [:]
    private var asked: Set<URL> = []

    nonisolated static let sitesKey = "plugin.clippy.sites"
    /// Off to begin with: it contacts the site of each address you copy
    nonisolated static var showsSites: Bool { UserDefaults.standard.bool(forKey: sitesKey) }

    func forget() { files = [:]; sites = [:]; asked = [] }

    func look(atFile url: URL) {
        guard asked.insert(url).inserted else { return }
        let request = QLThumbnailGenerator.Request(fileAt: url, size: CGSize(width: 260, height: 150), scale: 2, representationTypes: .thumbnail)
        QLThumbnailGenerator.shared.generateBestRepresentation(for: request) { [weak self] made, _ in
            guard let image = made?.nsImage else { return }
            Task { @MainActor in if self?.asked.contains(url) == true { self?.files[url] = image } }
        }
    }

    func look(atSite url: URL) {
        guard Self.showsSites, SitePage.canLook(url), asked.insert(url).inserted else { return }
        Task { [weak self] in
            guard let (data, answer) = await Self.fetch(url, upTo: 600_000, type: "text/html") else { return }
            let page = SitePage(html: String(decoding: data, as: UTF8.self), at: answer)
            var site = Site(title: page.title)
            if let address = page.picture, let (bytes, _) = await Self.fetch(address, upTo: 5_000_000, type: "image/") { site.picture = Self.small(bytes) }
            guard let self, self.asked.contains(url), site.title != nil || site.picture != nil else { return }
            self.sites[url] = site
        }
    }

    /// No cookies, nothing kept, and it stops at the size given
    private static let session: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.httpShouldSetCookies = false; c.httpCookieAcceptPolicy = .never; c.urlCache = nil
        c.timeoutIntervalForRequest = 8; c.timeoutIntervalForResource = 15
        return URLSession(configuration: c)
    }()

    private nonisolated static func fetch(_ url: URL, upTo limit: Int, type: String) async -> (Data, URL)? {
        guard let (bytes, response) = try? await session.bytes(from: url), let http = response as? HTTPURLResponse, http.statusCode == 200,
              http.mimeType?.hasPrefix(type) == true else { return nil }
        var data = Data()
        do {
            for try await b in bytes {
                data.append(b)
                if data.count >= limit { if type == "text/html" { break } else { return nil } }
            }
        } catch { return nil }
        return (data, http.url ?? url)
    }

    private nonisolated static func small(_ data: Data) -> NSImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
                                                                          kCGImageSourceThumbnailMaxPixelSize: 520] as CFDictionary) else { return nil }
        return NSImage(cgImage: image, size: .zero)
    }
}
