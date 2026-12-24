// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppKit
import SwiftUI
import Testing
@testable import VelaCore
import VelaIntelligence
import VelaStore
import VelaTestKit
import VelaTheme
@testable import VelaUI

extension LinkSelectionTests {
    /// A conversation you've scrolled up in stays up through a live resize
    /// of the window, narrower and then wider again: it doesn't follow the
    /// newest line, and Jump to Present stays. Alone in the window, and in
    /// one of two tiles, side by side or one above the other.
    ///
    /// Issue #115: on macOS 27.0, and on 26 a page up, laid out at a new
    /// width, the list found itself at the newest line for a pass, took that
    /// for the reader having gone back down, and followed the newest line
    /// from then on (`MessageListView.holdPlaceThroughWidthChange`).
    ///
    /// The row at the top isn't checked: on the Mac it's put back only when
    /// the change took the list to the newest line, not after every change
    /// as on iOS. Otherwise the list stays where SwiftUI leaves it as the
    /// rows are laid out anew: up the conversation, not always at the same
    /// row.
    ///
    /// The main window is hosted in an offscreen window it fills, resized by
    /// its edge a frame at a time. Nested in the serialized
    /// `LinkSelectionTests` with the other suites that use offscreen
    /// windows.
    @MainActor
    @Suite("Message list through a live resize", .serialized)
    struct MessageListResizeTests {
        nonisolated struct Setup: CustomStringConvertible, Sendable {
            enum Tiles: String, Sendable {
                case none
                /// Two tiles, #vela in the first.
                case sideBySide, stacked
            }
            var tiles: Tiles
            /// How far the reader went up, with Page Up.
            var pages: Int
            var description: String {
                "\(tiles == .none ? "alone" : tiles == .sideBySide ? "in a tile beside another" : "in a tile above another"), \(pages) \(pages == 1 ? "page" : "pages") up"
            }
        }

        static let rows = 1_000

        private final class Hosted {
            let app: AppModel
            let uiState: UIState
            let window: NSWindow
            let host: NSView
            var time = ProcessInfo.processInfo.systemUptime

            init(app: AppModel, uiState: UIState, window: NSWindow, host: NSView) {
                self.app = app
                self.uiState = uiState
                self.window = window
                self.host = host
            }

            func close() {
                window.orderOut(nil)
                window.contentView = nil
            }

            func settle() async throws {
                for _ in 0..<3 {
                    try await Task.sleep(for: .milliseconds(60))
                    window.contentView?.layoutSubtreeIfNeeded()
                }
            }

            /// Page Up, as AppKit delivers it.
            func pageUp() async throws {
                for type in [NSEvent.EventType.keyDown, .keyUp] {
                    time += 0.1
                    let characters = String(Character(Unicode.Scalar(0xF72C)!))
                    let event = NSEvent.keyEvent(
                        with: type, location: .zero, modifierFlags: .function,
                        timestamp: time, windowNumber: window.windowNumber, context: nil,
                        characters: characters, charactersIgnoringModifiers: characters,
                        isARepeat: false, keyCode: 116
                    )!
                    window.sendEvent(event)
                }
                try await settle()
            }
        }

        /// The size the window starts at, narrows to, and comes back to:
        /// two tiles side by side get more room, so neither folds away.
        private static func sizes(_ setup: Setup) -> (wide: CGSize, narrow: CGSize) {
            setup.tiles == .sideBySide
                ? (CGSize(width: 1700, height: 760), CGSize(width: 1000, height: 760))
                : (CGSize(width: 1180, height: 760), CGSize(width: 640, height: 760))
        }

        private func host(_ setup: Setup) async throws -> Hosted {
            let app = AppModel.demo()
            app.settings[.mediaShowLinkCards] = false
            app.settings[.mediaAutoLoad] = false
            app.settings[.chatLayout] = .columns
            app.settings[.memberListVisible] = false
            let session = try #require(app.sessions.first { $0.displayName == "Libera.Chat" })
            let vela = try #require(session.buffer(named: "#vela"))
            let first = try #require(vela.lines.first?.time)
            // One-liners and messages that wrap more as the window narrows.
            let count = max(0, Self.rows - vela.lines.count)
            vela.insertSorted((0..<count).map { index in
                ChatLine(
                    msgid: "resize-\(index)", time: first.addingTimeInterval(Double(index - count - 1) * 30),
                    kind: .message, nick: ["ann", "bob", "cy", "dee"][index % 4], userHost: "x@y",
                    text: "message \(index): " + String(repeating: "a message that wraps once the window is narrow, ", count: index % 4),
                    isHistory: true
                )
            })
            app.select(vela)
            if setup.tiles != .none, let swift = session.buffer(named: "#swift") {
                app.split(setup.tiles == .stacked ? .bottom : .trailing, showing: swift)
                app.activateTile(number: 1)
            }

            let size = Self.sizes(setup).wide
            let uiState = UIState()
            let themeStore = ThemeStore(
                userThemesDirectory: FileManager.default.temporaryDirectory.appendingPathComponent("VelaResize-\(UUID().uuidString)"),
                settings: ThemeSettings(settings: app.settings)
            )
            let view = MainWindowView()
                .velaEnvironment(app: app, themeStore: themeStore, uiState: uiState, services: SceneServices(intelligence: .demo()), isPrimary: false)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                // As on CI's Mac.
                .environment(\._accessibilityReduceMotion, true)
            let host = NSHostingView(rootView: view)
            host.sizingOptions = []
            let window = NSWindow(contentRect: CGRect(origin: CGPoint(x: -9000, y: -9000), size: size), styleMask: [.borderless], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = host
            window.orderFrontRegardless()
            let hosted = Hosted(app: app, uiState: uiState, window: window, host: host)
            try await hosted.settle()
            return hosted
        }

        private func list(in hosted: Hosted) -> MessageListController? {
            KeyboardHostedWindow.findAll(in: hosted.host) { $0 is MessageKeyView }
                .compactMap { ($0 as? MessageKeyView)?.handler?.controller }
                .first { $0.buffer.name == "#vela" && $0.isShown }
        }

        /// The window resized by its edge to `size`, a frame at a time, from
        /// the start of a live resize to its end, then held there a moment,
        /// longer than a change takes to settle.
        private func liveResize(_ hosted: Hosted, to size: CGSize, steps: Int = 30) async throws {
            let window = hosted.window
            let start = window.frame.size
            NotificationCenter.default.post(name: NSWindow.willStartLiveResizeNotification, object: window)
            for step in 1...steps {
                let fraction = Double(step) / Double(steps)
                let width = (start.width + (size.width - start.width) * fraction).rounded()
                window.setFrame(CGRect(origin: window.frame.origin, size: CGSize(width: width, height: size.height)), display: true)
                window.contentView?.layoutSubtreeIfNeeded()
                try await Task.sleep(for: .milliseconds(16))
            }
            NotificationCenter.default.post(name: NSWindow.didEndLiveResizeNotification, object: window)
            try await Task.sleep(for: .milliseconds(600))
            try await hosted.settle()
        }

        /// Where the list is, for a failure's message.
        private func describe(_ list: MessageListController) -> String {
            let row = list.topVisibleID.flatMap { id in list.displayCache.items.firstIndex { $0.id == id } }
            let metrics = list.metrics.map {
                "showing \(Int($0.visibleMinY))–\(Int($0.visibleMaxY)) of \(Int($0.contentHeight)) pt, the newest line \($0.contentEnd.map { "ending at \(Int($0))" } ?? "out of view")"
            } ?? "no geometry"
            return "row \(row.map { "\($0)" } ?? "none") of \(list.displayCache.items.count) at the top, \(metrics)"
        }

        private static func isUp(_ list: MessageListController) -> Bool {
            !list.isPinnedToBottom && list.metrics.map { $0.contentEnd == nil } == true && list.showsJumpToPresent
        }

        /// Up the conversation, once nothing moves it: not following the
        /// newest line, which is out of view, with Jump to Present to go
        /// back to it.
        private func expectUp(_ list: MessageListController, _ what: String) async {
            _ = await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(30)) {
                list.scrollDriver == .idle && Self.isUp(list)
            }
            #expect(list.isShown, "\(what): #vela's list was made anew")
            #expect(!list.isPinnedToBottom, "\(what): the list follows the newest line again: \(describe(list))")
            #expect(list.metrics.map { $0.contentEnd == nil } == true, "\(what): the newest line is in view: \(describe(list))")
            #expect(list.showsJumpToPresent, "\(what): Jump to Present went: \(describe(list))")
        }

        @Test(arguments: [
            Setup(tiles: .none, pages: 1), Setup(tiles: .none, pages: 3),
            Setup(tiles: .sideBySide, pages: 1), Setup(tiles: .stacked, pages: 1),
        ])
        func aLiveResizeKeepsYouUpTheConversation(_ setup: Setup) async throws {
            let hosted = try await host(setup)
            defer { hosted.close() }
            let sizes = Self.sizes(setup)
            #expect(await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(30)) {
                list(in: hosted).map { $0.isPinnedToBottom && $0.scrollDriver == .idle && $0.topVisibleID != nil } ?? false
            }, "\(setup): #vela opened at its newest lines")
            let list = try #require(list(in: hosted))

            // Up the conversation with Page Up, as a reader would.
            hosted.uiState.focusInput()
            #expect(await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(30)) {
                hosted.window.firstResponder is ComposerNSTextView
            }, "\(setup): the message box took the focus")
            for _ in 0..<setup.pages { try await hosted.pageUp() }
            #expect(await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(30)) {
                !list.isPinnedToBottom && list.scrollDriver == .idle && list.topVisibleID != nil
            }, "\(setup): Page Up took #vela up from its newest lines")
            try await hosted.settle()
            await expectUp(list, "\(setup), before the resize")

            try await liveResize(hosted, to: sizes.narrow)
            if setup.tiles != .none { #expect(!hosted.app.tilesFolded, "\(setup): the tiles folded") }
            await expectUp(list, "\(setup), narrower")

            try await liveResize(hosted, to: sizes.wide)
            await expectUp(list, "\(setup), wider again")
        }
    }
}
