// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import VelaMedia

/// The pictures, GIFs, videos and link cards that demo mode's lines link to
/// (`DemoContent`), bundled with the app in `Resources/DemoMedia`, so the
/// demo works offline and looks the same in every run, screenshot and test.
///
/// Installed only in demo mode, before anything makes a media session
/// (`VelaScenes`). `DemoMediaURLProtocol` answers the media sessions
/// (`MediaSessionHooks`) for the URLs in `files`, and with a 404 for
/// anything else on the demo's own hosts, which are RFC 2606 example
/// domains; every other request goes on as usual. Video files play
/// through AVFoundation rather than URLSession, so `playableURL(for:)`
/// hands the poster and the player the bundled file. Outside demo mode
/// nothing here is installed, and `playableURL(for:)` returns the URL it's
/// given.
///
/// What's in the folder, and where each came from (the credits are on
/// velairc.app's License page, under Screenshots):
/// - `barents-bloom.jpg` (#vela, theo): "Bloom in the Barents Sea", NASA
///   Earth Observatory (MODIS on Aqua, August 14, 2011). NASA image
///   courtesy Jeff Schmaltz, MODIS Rapid Response Team at NASA GSFC.
/// - `ircv3.html`, `velairc-og-image.jpg`, `velairc-favicon-32x32.png`
///   (#vela, doug): a copy of the head of velairc.app's IRCv3 page, its
///   social card (`website/public/og-image.jpg`) and its favicon.
/// - `rail-narrow.mp4` (#vela, wren): Vela's own screen recording, the
///   sidebar stepping back to its rail as the window narrows
///   (`website/scripts/videos-mac.sh demo-rail-narrow`).
/// - `moon-phases.gif` (#vela, ada): "Moon Phase and Libration, 2025",
///   NASA's Scientific Visualization Studio (visualizations by Ernie
///   Wright), a frame a day for a month, north up. With
///   `--demo-moon-today` it holds the frame for the real Moon's phase
///   (`DemoMoon`), and with `--demo-moon-date 2026-12-31` that day's.
/// - `night-palettes.html`, `night-palettes.jpg` (#vela, theo): Vela's own,
///   the welcome scene's moonlit valley.
/// - `liftoff.gif` (#macdev, irene): Vela's own, a launch from the welcome
///   scene's valley.
/// - `earth-day.gif` (#macdev, sam): a day of Earth, June 21, 2025, from
///   EPIC, NASA's camera on NOAA's DSCOVR. NASA EPIC Team.
/// - `valley-morning.mp4` (#media, ada): Vela's own, the welcome scene's
///   valley by day.
/// - `sun-filament.html`, `sun-filament.jpg` (#media, theo): "Magnificent
///   CME Erupts on the Sun - August 31", NASA/GSFC/SDO.
/// - `aurora-st-lawrence.jpg` (#vela-offtopic, lukas): "A red and green
///   aurora borealis above Canada's Gulf of St. Lawrence", NASA (ISS
///   Expedition 72, January 4, 2025).
nonisolated enum DemoMedia {
    struct File: Sendable {
        let name: String
        let mimeType: String

        init(_ name: String, _ mimeType: String) {
            self.name = name
            self.mimeType = mimeType
        }
    }

    /// The bundled file for each of the demo's links, and for what their
    /// pages link to, by host and path.
    static let files: [String: File] = [
        // #vela
        "img.example.net/t/barents-bloom.jpg": File("barents-bloom.jpg", "image/jpeg"),
        "velairc.app/reference/ircv3": File("ircv3.html", "text/html; charset=utf-8"),
        "velairc.app/og-image.jpg": File("velairc-og-image.jpg", "image/jpeg"),
        "velairc.app/favicon-32x32.png": File("velairc-favicon-32x32.png", "image/png"),
        "wren.example.net/clips/rail-narrow.mp4": File("rail-narrow.mp4", "video/mp4"),
        "ada.example.org/gifs/moon-phases.gif": File("moon-phases.gif", "image/gif"),
        "notes.example.org/2026/12/night-palettes": File("night-palettes.html", "text/html; charset=utf-8"),
        "notes.example.org/images/night-palettes.jpg": File("night-palettes.jpg", "image/jpeg"),
        // #macdev
        "img.example.net/i/liftoff.gif": File("liftoff.gif", "image/gif"),
        "img.example.net/s/earth-day.gif": File("earth-day.gif", "image/gif"),
        // #media
        "ada.example.org/wallpapers/valley-morning.mp4": File("valley-morning.mp4", "video/mp4"),
        "news.example.com/science/2026/12/sun-filament": File("sun-filament.html", "text/html; charset=utf-8"),
        "news.example.com/images/2026/12/sun-filament.jpg": File("sun-filament.jpg", "image/jpeg"),
        // #vela-offtopic
        "img.example.net/l/aurora-st-lawrence.jpg": File("aurora-st-lawrence.jpg", "image/jpeg"),
    ]

    /// Hosts only the demo links to: what isn't in `files` (a favicon, say)
    /// is a 404 from here, never a request to the real example domains.
    static let ownHosts: Set<String> = [
        "img.example.net", "wren.example.net", "ada.example.org", "notes.example.org", "news.example.com",
    ]

    /// Set once, as demo mode starts (`install()`), before any view reads it.
    nonisolated(unsafe) private(set) static var isInstalled = false
    /// `--demo-moon-today`: the moon GIF holds the real Moon's phase
    /// (`DemoMoon`). Set once, with `isInstalled`.
    nonisolated(unsafe) private(set) static var holdsTheMoon = false
    /// `--demo-moon-date`'s day, whose Moon it holds in place of today's.
    /// Set once, with `isInstalled`.
    nonisolated(unsafe) private(set) static var moonDay: Date?

    /// Routes the media sessions through `DemoMediaURLProtocol`. Call
    /// before anything makes a media session, and only in demo mode;
    /// `holdingTheMoon` for `--demo-moon-today`, and `moonDay` for
    /// `--demo-moon-date`, which holds the Moon by itself.
    static func install(holdingTheMoon: Bool = false, moonDay: Date? = nil) {
        guard !isInstalled else { return }
        isInstalled = true
        holdsTheMoon = holdingTheMoon || moonDay != nil
        self.moonDay = moonDay
        MediaSessionHooks.protocolClasses = [DemoMediaURLProtocol.self] + MediaSessionHooks.protocolClasses
    }

    /// What's served for `file`, whose bytes are `data`: those bytes, but
    /// for the moon GIF when it holds the Moon's phase (`DemoMoon`).
    static func body(of file: File, data: Data, holdingTheMoon: Bool = holdsTheMoon) -> Data {
        guard holdingTheMoon, file.name == DemoMoon.fileName else { return data }
        return DemoMoon.todaysGIF(from: data) ?? data
    }

    /// For AVFoundation, which doesn't go through the media sessions: the
    /// bundled file for a demo video's address, or `url` itself (always,
    /// outside demo mode).
    static func playableURL(for url: URL) -> URL {
        guard isInstalled, let file = file(for: url), let fileURL = bundledURL(file) else { return url }
        return fileURL
    }

    static func key(for url: URL) -> String? {
        guard let scheme = url.scheme?.lowercased(), scheme == "https" || scheme == "http",
              var host = url.host(percentEncoded: false)?.lowercased()
        else { return nil }
        if host.hasSuffix(".") { host.removeLast() }
        var path = url.path(percentEncoded: false)
        while path.count > 1, path.hasSuffix("/") { path.removeLast() }
        return host + path
    }

    static func file(for url: URL) -> File? {
        key(for: url).flatMap { files[$0] }
    }

    /// Whether `DemoMediaURLProtocol` answers for `url`.
    static func answers(_ url: URL) -> Bool {
        guard let key = key(for: url) else { return false }
        if files[key] != nil { return true }
        let host = key.prefix { $0 != "/" }
        return ownHosts.contains(String(host))
    }

    /// The bundled folder (`Resources/DemoMedia`).
    static let folder = Bundle.module.url(forResource: "DemoMedia", withExtension: nil)

    static func bundledURL(_ file: File) -> URL? {
        folder?.appending(path: file.name, directoryHint: .notDirectory)
    }
}

/// Answers the media sessions for `DemoMedia`'s links from the files
/// bundled with the app, at once and in full (a HEAD request gets the
/// headers alone). Never touches the network.
nonisolated final class DemoMediaURLProtocol: URLProtocol, @unchecked Sendable {
    override class func canInit(with request: URLRequest) -> Bool {
        guard let url = request.url else { return false }
        return DemoMedia.answers(url)
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    override func startLoading() {
        guard let url = request.url else {
            client?.urlProtocol(self, didFailWithError: URLError(.badURL))
            return
        }
        var status = 404
        var mimeType = "text/plain"
        var body = Data("not found".utf8)
        if let file = DemoMedia.file(for: url), let fileURL = DemoMedia.bundledURL(file),
           let data = try? Data(contentsOf: fileURL, options: .mappedIfSafe) {
            status = 200
            mimeType = file.mimeType
            body = DemoMedia.body(of: file, data: data)
        }
        let headers = [
            "Content-Type": mimeType,
            "Content-Length": String(body.count),
            "Cache-Control": "no-store",
        ]
        guard let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1", headerFields: headers) else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            return
        }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        if request.httpMethod?.uppercased() != "HEAD" {
            client?.urlProtocol(self, didLoad: body)
        }
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}
