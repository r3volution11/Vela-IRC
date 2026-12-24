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

/// Fails every request at once: nothing leaves the Mac.
private nonisolated final class NoPagesStandIn: URLProtocol, @unchecked Sendable {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet))
    }
    override func stopLoading() {}
}

extension LinkSelectionTests {
    /// Columns in a conversation narrower than its columns (#114): on a
    /// 375-point iPhone at the largest text size, its time and name columns
    /// were wider than the screen, and the list drew no messages at all.
    /// The Mac's nearest is its narrowest conversation, 360 points, at
    /// 28-point text (the largest) with the widest name column, 240
    /// points: the time and name took more than the 320 points a row has
    /// inside its insets, and the list showed one time and the first
    /// letter of a nick.
    ///
    /// The window is hosted offscreen, as in `MessageListSmallTests`.
    @MainActor
    @Suite("Columns in a narrow conversation", .serialized)
    struct ColumnsNarrowListTests {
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

        private func host(width: CGFloat, height: CGFloat, fontSize: Double, nickWidth: Double) throws -> Hosted {
            let root = FileManager.default.temporaryDirectory.appendingPathComponent("VelaColumnsNarrow-\(UUID().uuidString)")
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            let configuration = URLSessionConfiguration.ephemeral
            // Nothing is fetched: link previews fail at once.
            configuration.protocolClasses = [NoPagesStandIn.self]
            let app = AppModel(
                settings: SettingsStore(fileURL: root.appendingPathComponent("settings.json")),
                networkStore: NetworkConfigStore(fileURL: root.appendingPathComponent("networks.json")),
                database: nil,
                previewService: LinkPreviewService(session: URLSession(configuration: configuration), browser: nil),
                isDemo: true
            )
            DemoContent.populate(app)
            app.settings[.mediaSiteRules] = ["ytimg.com": .string("block"), "upload.wikimedia.org": .string("block")]
            app.settings[.sidebarCollapsed] = false
            app.settings[.sidebarWidth] = 320
            app.settings[.memberListVisible] = false
            app.settings[.chatLayout] = .columns
            app.settings[.chatFontSize] = fontSize
            app.settings[.chatColumnsNickWidth] = nickWidth
            let session = try #require(app.sessions.first)
            app.select(try #require(session.buffer(named: "#swift")))
            app.start()
            let themeStore = ThemeStore(userThemesDirectory: root.appendingPathComponent("Themes"))
            let view = MainWindowView()
                .velaEnvironment(app: app, themeStore: themeStore, uiState: UIState(), services: SceneServices(intelligence: .demo()), isPrimary: false)
                .frame(width: width, height: height)
            let host = NSHostingView(rootView: view)
            let window = NSWindow(
                contentRect: CGRect(origin: CGPoint(x: -9000, y: -9000), size: CGSize(width: width, height: height)),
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

        /// How much of the list's visible area, from `fromY` (a share of
        /// its height, from the top) to its bottom, is drawn on.
        private func inked(_ host: NSView, fromY: CGFloat = 0) throws -> Int {
            host.layoutSubtreeIfNeeded()
            let list = try list(in: host)
            var bounds = list.bounds
            bounds.size.width -= 20
            let rep = try #require(list.bitmapImageRepForCachingDisplay(in: bounds))
            list.cacheDisplay(in: bounds, to: rep)
            let background = try #require(rep.colorAt(x: 2, y: 2)?.usingColorSpace(.sRGB))
            var inked = 0
            for y in stride(from: Int(CGFloat(rep.pixelsHigh) * fromY), to: rep.pixelsHigh, by: 2) {
                for x in stride(from: 0, to: rep.pixelsWide, by: 2) {
                    guard let color = rep.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { continue }
                    let difference = abs(color.redComponent - background.redComponent) + abs(color.greenComponent - background.greenComponent)
                        + abs(color.blueComponent - background.blueComponent)
                    if difference > 0.15 { inked += 1 }
                }
            }
            return inked
        }

        /// The messages show: the latest fill the bottom of the list, where
        /// nothing was drawn before.
        @Test func showsItsMessagesWhereItsColumnsDontFit() async throws {
            let hosted = try host(width: 680, height: 640, fontSize: 28, nickWidth: 240)
            defer { hosted.close() }
            var deadline = RunningDeadline(.seconds(30))
            var shown = try inked(hosted.host, fromY: 0.5)
            while shown < 2000, deadline.hasTimeLeft() {
                try await Task.sleep(for: .milliseconds(100))
                shown = try inked(hosted.host, fromY: 0.5)
            }
            let width = try list(in: hosted.host).frame.width
            #expect(width <= 380, "the conversation is \(width) points wide, not its narrowest")
            #expect(shown > 2000, "the bottom of the list shows nothing (\(shown) inked pixels)")
        }
    }
}
