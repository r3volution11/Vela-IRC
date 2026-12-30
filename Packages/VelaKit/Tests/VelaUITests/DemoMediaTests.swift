// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing
@testable import VelaCore
import VelaMedia
@testable import VelaUI

/// Demo mode's media comes from the app's bundle (`DemoMedia`): every link
/// in the demo that shows a preview is answered from a bundled file, so the
/// demo, its screenshots and its tests never need the network. These never
/// install it: they ask `DemoMediaURLProtocol` through a session of their
/// own, and leave the app's media sessions alone.
@MainActor
@Suite("Demo media")
struct DemoMediaTests {
    /// The demo's two links that are never fetched: an adult site's chip
    /// and a blocked site's (`applyDemoMediaSettings`).
    private static let neverFetched: Set<String> = ["nsfw.example", "blocked.example"]

    /// Every web link in the demo's messages (topics aren't previewed).
    private func demoLinks() async -> [URL] {
        let app = AppModel.demo()
        await app.ready()
        return app.sessions.flatMap(\.allBuffers).flatMap(\.lines).flatMap { line in
            LinkDetector.webLinks(in: line.text).map(\.url)
        }
    }

    @Test func everyPreviewedLinkIsBundled() async throws {
        let links = await demoLinks()
        #expect(links.count >= 12)
        for url in links where !Self.neverFetched.contains(url.host() ?? "") {
            let file = try #require(DemoMedia.file(for: url), "\(url) has no bundled file")
            let bundled = try #require(DemoMedia.bundledURL(file))
            #expect(FileManager.default.fileExists(atPath: bundled.path), "\(file.name) is in the bundle")
            #expect(DemoMedia.answers(url))
        }
    }

    @Test func everyBundledFileIsUsed() throws {
        let folder = try #require(DemoMedia.folder)
        let bundled = try FileManager.default.contentsOfDirectory(atPath: folder.path).filter { !$0.hasPrefix(".") }
        #expect(Set(bundled) == Set(DemoMedia.files.values.map(\.name)))
    }

    /// The cards' pages: their titles, and an image that's bundled too.
    @Test(arguments: [
        ("https://velairc.app/reference/ircv3", "IRCv3 Support · Vela"),
        ("https://notes.example.org/2026/12/night-palettes", "Painting with the Night: Colors for Dark Themes"),
        ("https://news.example.com/science/2026/12/sun-filament", "A Long Filament Snaps Off the Sun"),
    ])
    func cardPagesNameBundledImages(page: String, title: String) throws {
        let url = try #require(URL(string: page))
        let file = try #require(DemoMedia.file(for: url))
        let html = try String(contentsOf: try #require(DemoMedia.bundledURL(file)), encoding: .utf8)
        let metadata = HTMLMetadataParser.parse(html: html, baseURL: url)
        #expect(metadata.title == title)
        #expect(metadata.summary?.isEmpty == false)
        let image = try #require(metadata.imageURL)
        #expect(DemoMedia.file(for: image)?.mimeType == "image/jpeg")
        if let favicon = metadata.faviconURL {
            #expect(DemoMedia.answers(favicon), "no favicon request leaves the Mac")
        }
    }

    /// The demo's own hosts never reach the network, even for a file that
    /// isn't there; other sites aren't answered (they go on as usual).
    @Test func ownHostsAnswerEverythingAndOthersPassThrough() throws {
        #expect(DemoMedia.answers(URL(string: "https://notes.example.org/favicon.ico")!))
        #expect(DemoMedia.answers(URL(string: "https://IMG.example.net/t/barents-bloom.jpg")!))
        #expect(!DemoMedia.answers(URL(string: "https://velairc.app/changelog")!))
        #expect(!DemoMedia.answers(URL(string: "https://www.youtube.com/watch?v=aqz-KE-bpKQ")!))
        #expect(!DemoMedia.answers(URL(string: "https://nsfw.example/gallery/2291")!))
    }

    @Test func theProtocolServesTheFilesAndHeadRequests() async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [DemoMediaURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }

        let image = try #require(URL(string: "https://img.example.net/l/aurora-st-lawrence.jpg"))
        let (data, response) = try await session.data(from: image)
        let http = try #require(response as? HTTPURLResponse)
        #expect(http.statusCode == 200)
        #expect(http.mimeType == "image/jpeg")
        #expect(data.count > 50_000)

        var head = URLRequest(url: try #require(URL(string: "https://wren.example.net/clips/rail-narrow.mp4")))
        head.httpMethod = "HEAD"
        let (empty, headResponse) = try await session.data(for: head)
        let headHTTP = try #require(headResponse as? HTTPURLResponse)
        #expect(headHTTP.statusCode == 200)
        #expect(headHTTP.mimeType == "video/mp4")
        #expect(headHTTP.expectedContentLength > 0)
        #expect(empty.isEmpty)

        let missing = try #require(URL(string: "https://news.example.com/favicon.ico"))
        let (_, missingResponse) = try await session.data(from: missing)
        #expect((missingResponse as? HTTPURLResponse)?.statusCode == 404)
    }

    /// Outside demo mode (as in these tests, which never install it), a
    /// video's address is played as it is.
    @Test func videosPlayFromTheirAddressOutsideTheDemo() throws {
        let url = try #require(URL(string: "https://ada.example.org/wallpapers/valley-morning.mp4"))
        #expect(!DemoMedia.isInstalled)
        #expect(DemoMedia.playableURL(for: url) == url)
    }
}
