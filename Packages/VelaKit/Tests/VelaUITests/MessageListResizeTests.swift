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
    /// A conversation you've scrolled up in stays where you were through a
    /// live resize of the window, narrower and then wider again: the row at
    /// the top stays the same, the list doesn't follow the newest line, and
    /// Jump to Present stays. Alone in the window, and in one of two tiles,
    /// side by side or one above the other.
    ///
    /// Issue #115: on macOS 27.0, and on 26 a page up, laid out at a new
    /// width, the list found itself at the newest line for a pass, took that
    /// for the reader having gone back down, and followed the newest line
    /// from then on. Issue #118: after Page Up, SwiftUI kept the offset
    /// rather than the row at it, and narrower, three pages up, the top went
    /// from message 928 to 421 (`MessageListView.holdPlaceThroughWidthChange`).
    ///
    /// Where the row is comes from the row itself, as the list lands on a
    /// row (`ListLandingProbe`): SwiftUI's report of the rows in view, in
    /// an offscreen window, can keep the rows of a passing layout of the
    /// resize.
    ///
    /// Issue #189: now and then on CI's Mac, narrower, three pages up, the
    /// reader's row was at the top, but the list took the newest line for
    /// in view, and Jump to Present went. The stack had laid out the space
    /// after the last row below the rows in view during the drag, without
    /// it appearing, and the list took its frame for current long after it
    /// had moved on (`ListEnd`). On macOS 27.3, a resize to 838 points a
    /// page up did it in 3 runs of 3 (the third case).
    ///
    /// Issue #191: three pages up, narrower to 775 or 925 points and wider
    /// again, the row above the reader's ended at the top, and theirs 47
    /// points down. In the last frame of the drag narrower, SwiftUI
    /// reported the rows in view as the list was laid out at the new width,
    /// before it went back to the row it held, and sent nothing once it was
    /// there. Once the settle let the place go, the list took the row
    /// above, at the top of that report, for the row being read, and the
    /// drag wider held that one (`MessageListController.rowLandedAtTop`).
    /// It showed with the demo's lines counting back from 2:52 in the
    /// morning, when the issue was found (and from 0:20 and 23:50, at 925
    /// points), and never from 6:30 to 21:45: the day changes among them at
    /// night, which lays the rows out otherwise. Those cases count back from
    /// 2:52 whatever the time (`Setup.clock`).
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
            /// The window's width narrower, when it isn't the usual one
            /// (`sizes`).
            var narrow: CGFloat?
            /// The time of day the demo's lines count back from
            /// (`DemoClock`), for a case whose rows must be laid out the same
            /// whatever the time; nil for the real time.
            var clock: DemoClock.TimeOfDay?
            var description: String {
                "\(tiles == .none ? "alone" : tiles == .sideBySide ? "in a tile beside another" : "in a tile above another"), \(pages) \(pages == 1 ? "page" : "pages") up"
                    + (narrow.map { ", to \(Int($0)) points" } ?? "")
                    + (clock.map { ", at \($0.hour):\(String(format: "%02d", $0.minute))" } ?? "")
            }
        }

        static let rows = 1_000
        /// Numbered messages after the demo's lines.
        static let newest = 40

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
                ? (CGSize(width: 1700, height: 760), CGSize(width: setup.narrow ?? 1000, height: 760))
                : (CGSize(width: 1180, height: 760), CGSize(width: setup.narrow ?? 640, height: 760))
        }

        private func host(_ setup: Setup) async throws -> Hosted {
            // On the main actor and back to the real time before anything
            // awaits, as `DemoClockTests` does: no other test's demo sees it.
            if let clock = setup.clock { DemoClock.start(at: clock) }
            let app = AppModel.demo()
            if setup.clock != nil { DemoClock.reset() }
            app.settings[.mediaShowLinkCards] = false
            app.settings[.mediaAutoLoad] = false
            app.settings[.chatLayout] = .columns
            app.settings[.memberListVisible] = false
            // Values go into locals before an expectation (`expectUp`).
            let libera = app.sessions.first { $0.displayName == "Libera.Chat" }
            let session = try #require(libera, "the demo has Libera.Chat")
            let found = session.buffer(named: "#vela")
            let vela = try #require(found, "the demo has #vela")
            let oldest = vela.lines.first?.time
            let first = try #require(oldest, "#vela has lines")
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
            // And after the demo's lines, so a page or two up from the newest
            // is numbered messages too.
            let newest = vela.lines.last?.time
            let last = try #require(newest, "#vela has lines")
            vela.insertSorted((0..<Self.newest).map { index in
                ChatLine(
                    msgid: "resize-new-\(index)", time: last.addingTimeInterval(Double(index + 1) * 30),
                    kind: .message, nick: ["ann", "bob", "cy", "dee"][index % 4], userHost: "x@y",
                    text: "message \(count + index): " + String(repeating: "a message that wraps once the window is narrow, ", count: index % 4),
                    isHistory: true
                )
            })
            app.select(vela)
            if setup.tiles != .none, let swift = session.buffer(named: "#swift") {
                app.split(setup.tiles == .stacked ? .bottom : .trailing, showing: swift)
                app.activateTile(number: 1)
            }

            let size = Self.sizes(setup).wide
            // With the window sizes off, as with `--window-sizes off`: this is
            // a width change in one style, as in 2.6. On, Columns at 640
            // points restyles to Modern in the drag, which
            // `SizeSwitchHostedTests` checks the reader's place through.
            let uiState = UIState(windowSizes: WindowSizes(isActive: false))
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
            // Into locals first, as everywhere here: a failed expectation
            // describes every value in its expression, and the list's
            // description (its buffer, a thousand lines, the session) held
            // CI's log up for 10 minutes before the step gave up (#189).
            let isShown = list.isShown
            let follows = list.isPinnedToBottom
            let newestOutOfView = list.metrics.map { $0.contentEnd == nil } == true
            let showsJump = list.showsJumpToPresent
            let place = describe(list)
            #expect(isShown, "\(what): #vela's list was made anew")
            #expect(!follows, "\(what): the list follows the newest line again: \(place)")
            #expect(newestOutOfView, "\(what): the newest line is in view: \(place)")
            #expect(showsJump, "\(what): Jump to Present went: \(place)")
        }

        /// The number of a numbered message's row (`host`).
        private static func number(of row: DisplayItemID?, in list: MessageListController) -> Int? {
            guard let row, let item = list.displayCache.items.first(where: { $0.id == row }),
                  case .line(let line) = item else { return nil }
            return number(in: line.line.text)
        }

        private static func number(in text: String) -> Int? {
            text.firstMatch(of: #/message (\d+):/#).flatMap { Int($0.1) }
        }

        /// `row`'s frame in the list's content, from the row itself (the
        /// probe a landing puts on it), and how much of it is in view. Nil
        /// when it isn't laid out, as a row far from view isn't.
        private static func place(of row: DisplayItemID, in list: MessageListController) async -> (frame: CGRect, inView: CGFloat)? {
            list.landingRow = row
            defer { list.landingRowLanded(row) }
            _ = await RunningDeadline.wait(timeout: .seconds(1), every: .milliseconds(20)) { list.landingRowFrame != nil }
            guard let frame = list.landingRowFrame, let metrics = list.metrics else { return nil }
            return (frame, max(0, min(frame.maxY, metrics.visibleMaxY) - max(frame.minY, metrics.visibleMinY)))
        }

        /// Once nothing moves the list, the row the reader was reading is
        /// at its top.
        private func expectTop(_ row: DisplayItemID, of list: MessageListController, _ what: String) async throws {
            var miss: CGFloat?
            // Tries, not a deadline: a row that isn't laid out takes a second
            // to find so, which a running deadline counts as a moment.
            for _ in 0..<40 {
                // Not while the list lands somewhere itself.
                if list.scrollDriver == .idle, list.landingRow == nil {
                    if let place = await Self.place(of: row, in: list), let metrics = list.metrics {
                        miss = place.frame.minY - metrics.visibleMinY
                        if abs(place.frame.minY - metrics.visibleMinY) <= 1 { break }
                    } else {
                        miss = nil
                    }
                }
                try await Task.sleep(for: .milliseconds(100))
            }
            let message = Self.number(of: row, in: list).map { "message \($0)" } ?? "the row"
            let atTop = miss.map { abs($0) <= 1 } == true
            #expect(atTop, "\(what): \(message) is \(miss.map { "\(Int($0)) points from" } ?? "nowhere near") the top: \(describe(list))")
        }

        @Test(arguments: [
            Setup(tiles: .none, pages: 1), Setup(tiles: .none, pages: 3),
            Setup(tiles: .none, pages: 1, narrow: 838),
            Setup(tiles: .none, pages: 3, narrow: 775, clock: DemoClock.TimeOfDay(hour: 2, minute: 52)),
            Setup(tiles: .none, pages: 3, narrow: 925, clock: DemoClock.TimeOfDay(hour: 2, minute: 52)),
            Setup(tiles: .sideBySide, pages: 1), Setup(tiles: .stacked, pages: 1),
        ])
        func aLiveResizeKeepsYouUpTheConversation(_ setup: Setup) async throws {
            let hosted = try await host(setup)
            defer { hosted.close() }
            let sizes = Self.sizes(setup)
            let opened = await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(30)) {
                list(in: hosted).map { $0.isPinnedToBottom && $0.scrollDriver == .idle && $0.topVisibleID != nil } ?? false
            }
            #expect(opened, "\(setup): #vela opened at its newest lines")
            let shown = list(in: hosted)
            let list = try #require(shown, "\(setup): #vela's list isn't shown")

            // Up the conversation with Page Up, as a reader would.
            hosted.uiState.focusInput()
            let focused = await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(30)) {
                hosted.window.firstResponder is ComposerNSTextView
            }
            #expect(focused, "\(setup): the message box took the focus")
            for _ in 0..<setup.pages { try await hosted.pageUp() }
            let wentUp = await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(30)) {
                !list.isPinnedToBottom && list.scrollDriver == .idle && list.topVisibleID != nil
            }
            #expect(wentUp, "\(setup): Page Up took #vela up from its newest lines")
            try await hosted.settle()
            await expectUp(list, "\(setup), before the resize")
            // The row the list keeps is the top one of those at least half in
            // view: the one above it, if any, is less than half in view.
            let readingRow = list.readingRow
            let reading = try #require(readingRow, "\(setup): no row at the top: \(describe(list))")
            let readingIndex = list.displayCache.items.firstIndex { $0.id == reading }
            let index = try #require(readingIndex, "\(setup): the row at the top isn't in the list")
            let numbered = Self.number(of: reading, in: list) != nil
            #expect(numbered, "\(setup): no numbered message at the top: \(describe(list))")
            let readingPlace = await Self.place(of: reading, in: list)
            let top = try #require(readingPlace, "\(setup): the row at the top isn't laid out")
            #expect(top.inView >= top.frame.height / 2 - 1, "\(setup): the row the list keeps is \(Int(top.inView)) of \(Int(top.frame.height)) points in view")
            if index > 0, let above = await Self.place(of: list.displayCache.items[index - 1].id, in: list) {
                #expect(above.inView < above.frame.height / 2 + 1, "\(setup): the row above the one the list keeps is \(Int(above.inView)) of \(Int(above.frame.height)) points in view")
            }

            try await liveResize(hosted, to: sizes.narrow)
            if setup.tiles != .none {
                let folded = hosted.app.tilesFolded
                #expect(!folded, "\(setup): the tiles folded")
            }
            await expectUp(list, "\(setup), narrower")
            try await expectTop(reading, of: list, "\(setup), narrower")

            try await liveResize(hosted, to: sizes.wide)
            await expectUp(list, "\(setup), wider again")
            try await expectTop(reading, of: list, "\(setup), wider again")
        }
    }
}
