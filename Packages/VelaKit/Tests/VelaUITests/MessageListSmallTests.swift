// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppKit
import SwiftUI
import Testing
@testable import VelaCore
import VelaIntelligence
import VelaMedia
import VelaStore
import VelaTestKit
import VelaTheme
@testable import VelaUI

/// Answers link previews as the web does, a little later: YouTube's
/// oEmbed with a video's title, every other page with a title and a
/// summary. Nothing leaves the Mac.
private nonisolated final class LatePageStandIn: URLProtocol, @unchecked Sendable {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url else { return }
        let isOEmbed = url.path.contains("oembed")
        DispatchQueue.global().asyncAfter(deadline: .now() + .milliseconds(isOEmbed ? 700 : 400)) { [self] in
            let body: String
            let type: String
            if isOEmbed {
                type = "application/json"
                body = """
                    {"title":"Big Buck Bunny 60fps 4K - Official Blender Foundation Short Film","author_name":"Blender",
                    "provider_name":"YouTube","type":"video","width":200,"height":113,"version":"1.0"}
                    """
            } else {
                type = "text/html; charset=utf-8"
                body = """
                    <html><head><title>A page about \(url.host() ?? "something")</title>
                    <meta property="og:description" content="A summary of the page that goes on long enough to wrap onto a second line.">
                    </head><body></body></html>
                    """
            }
            let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": type])!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: Data(body.utf8))
            client?.urlProtocolDidFinishLoading(self)
        }
    }

    override func stopLoading() {}
}

extension LinkSelectionTests {
    /// The demo's #vela shows its lines in a small conversation area: a
    /// tile, or a small window.
    ///
    /// At about 620 × 330 points of list, with its video's player card,
    /// #vela opened empty and stayed so. The list started at the bottom of
    /// the lazy stack's estimated height (`defaultScrollAnchor(.bottom, for:
    /// .initialOffset)`), and there, with rows of such different heights,
    /// the stack never laid out a row: none became visible, the space after
    /// the last row never appeared, and no scroll brought them back.
    /// Starting at the space after the last row (`MessageListView.position`)
    /// lays them out.
    ///
    /// The window is hosted offscreen, as in `MessageListBottomTests`.
    @MainActor
    @Suite("Message list in a small area", .serialized)
    struct MessageListSmallTests {
        struct Size: CustomStringConvertible, Sendable {
            var width: CGFloat
            var height: CGFloat
            var description: String { "\(Int(width))×\(Int(height))" }
        }

        private final class Hosted {
            let app: AppModel
            let window: NSWindow
            let host: NSView

            init(app: AppModel, window: NSWindow, host: NSView) {
                self.app = app
                self.window = window
                self.host = host
            }

            func close() {
                window.orderOut(nil)
                window.contentView = nil
            }
        }

        private static func findAll(in view: NSView, where matches: (NSView) -> Bool) -> [NSView] {
            (matches(view) ? [view] : []) + view.subviews.flatMap { findAll(in: $0, where: matches) }
        }

        private func host(_ size: Size) throws -> Hosted {
            let root = FileManager.default.temporaryDirectory.appendingPathComponent("VelaListSmall-\(UUID().uuidString)")
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            let configuration = URLSessionConfiguration.ephemeral
            configuration.protocolClasses = [LatePageStandIn.self]
            let app = AppModel(
                settings: SettingsStore(fileURL: root.appendingPathComponent("settings.json")),
                networkStore: NetworkConfigStore(fileURL: root.appendingPathComponent("networks.json")),
                database: nil,
                previewService: LinkPreviewService(session: URLSession(configuration: configuration), browser: nil),
                isDemo: true
            )
            DemoContent.populate(app)
            // Pictures aren't fetched; the players and cards keep their size.
            app.settings[.mediaSiteRules] = ["ytimg.com": .string("block"), "upload.wikimedia.org": .string("block")]
            app.settings[.sidebarCollapsed] = true
            app.settings[.memberListVisible] = false
            let session = try #require(app.sessions.first)
            app.select(try #require(session.buffer(named: "#vela")))
            app.start()
            let themeStore = ThemeStore(userThemesDirectory: root.appendingPathComponent("Themes"))
            let view = MainWindowView()
                .velaEnvironment(app: app, themeStore: themeStore, uiState: UIState(), services: SceneServices(intelligence: .demo()), isPrimary: false)
                .frame(width: size.width, height: size.height)
            let host = NSHostingView(rootView: view)
            let window = NSWindow(
                contentRect: CGRect(origin: CGPoint(x: -9000, y: -9000), size: CGSize(width: size.width, height: size.height)),
                styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                backing: .buffered,
                defer: false
            )
            window.titlebarAppearsTransparent = true
            window.titleVisibility = .hidden
            window.isReleasedWhenClosed = false
            window.contentView = host
            window.orderFrontRegardless()
            return Hosted(app: app, window: window, host: host)
        }

        /// The message list: the conversation's scroll view, the widest.
        private func list(in host: NSView) throws -> NSScrollView {
            let scrollViews = Self.findAll(in: host) { $0 is NSScrollView }.compactMap { $0 as? NSScrollView }
            return try #require(scrollViews.max { $0.frame.width < $1.frame.width })
        }

        /// How much of the message list's visible area is drawn on.
        private func inked(_ host: NSView) throws -> Int {
            host.layoutSubtreeIfNeeded()
            let list = try list(in: host)
            var bounds = list.bounds
            bounds.size.width -= 20
            let rep = try #require(list.bitmapImageRepForCachingDisplay(in: bounds))
            list.cacheDisplay(in: bounds, to: rep)
            let background = try #require(rep.colorAt(x: 2, y: 2)?.usingColorSpace(.sRGB))
            var inked = 0
            for y in stride(from: 0, to: rep.pixelsHigh, by: 2) {
                for x in stride(from: 0, to: rep.pixelsWide, by: 2) {
                    guard let color = rep.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { continue }
                    let difference = abs(color.redComponent - background.redComponent) + abs(color.greenComponent - background.greenComponent)
                        + abs(color.blueComponent - background.blueComponent)
                    if difference > 0.15 { inked += 1 }
                }
            }
            return inked
        }

        private nonisolated static let sizes = [
            Size(width: 676, height: 417), Size(width: 640, height: 430), Size(width: 600, height: 400), Size(width: 900, height: 449),
        ]

        /// Shows its lines, and goes on showing them once the previews are in.
        @Test(arguments: sizes)
        func theDemoChannelShowsItsLines(_ size: Size) async throws {
            let hosted = try host(size)
            defer { hosted.close() }
            var deadline = RunningDeadline(.seconds(30))
            var shown = try inked(hosted.host)
            while shown < 1000, deadline.hasTimeLeft() {
                try await Task.sleep(for: .milliseconds(100))
                shown = try inked(hosted.host)
            }
            #expect(shown > 1000, "\(size): the list shows nothing (\(shown) inked pixels)")
            // The previews arrive (at 0.4 and 0.7 s), the video's card among them.
            try await Task.sleep(for: .milliseconds(1500))
            shown = try inked(hosted.host)
            #expect(shown > 1000, "\(size): the list shows nothing once the previews are in (\(shown) inked pixels)")
        }

        /// Opening a long conversation shows its newest lines from the
        /// first frame drawn, never the top of its history first.
        @Test func opensAtTheBottomFromTheFirstFrame() async throws {
            let hosted = try host(Size(width: 676, height: 417))
            defer { hosted.close() }
            try await Task.sleep(for: .milliseconds(800))
            let session = try #require(hosted.app.sessions.first)
            hosted.app.select(try #require(session.buffer(named: "#swift")))
            try await Task.sleep(for: .milliseconds(400))
            let swiftList = try list(in: hosted.host)
            hosted.app.select(try #require(session.buffer(named: "#vela")))
            var deadline = RunningDeadline(.seconds(30))
            // Each turn once #vela's list replaces #swift's, for a while.
            var turnsAfter = 0
            while turnsAfter < 40, deadline.hasTimeLeft() {
                try await Task.sleep(for: .milliseconds(4))
                let list = try list(in: hosted.host)
                guard list !== swiftList, let document = list.documentView,
                      document.frame.height > list.contentView.bounds.height + 100 else { continue }
                turnsAfter += 1
                #expect(list.contentView.bounds.origin.y > 0, "#vela showed the top of its history on opening")
            }
            #expect(turnsAfter > 0, "#vela's list never opened")
        }
    }
}
