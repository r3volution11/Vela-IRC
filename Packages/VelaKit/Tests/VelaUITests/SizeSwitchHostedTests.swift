// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppKit
import SwiftUI
import Testing
@testable import VelaCore
import VelaStore
import VelaTestKit
@testable import VelaUI

extension LinkSelectionTests {
    /// The hosted main window resized by its edge from 1180 to 640 points,
    /// in 30 steps, with 1,000 rows in Columns (`WindowSizes`): nothing
    /// restyles while the resize is live, and the messages restyle once, at
    /// its end, to Modern in the Narrow conversation, with the row the
    /// reader was at still at the top. With the window sizes off, nothing
    /// changes at all.
    ///
    /// Each prints how long the main thread stalled for the restyle, and
    /// for the same switch made by hand (`chat.layout`), at the same size.
    /// Those are indicative only: this Mac's, at the time, and no test
    /// fails on them.
    ///
    /// Nested in the serialized `LinkSelectionTests` with the other suites
    /// that use offscreen windows.
    @MainActor
    @Suite("Window sizes, hosted", .serialized)
    struct SizeSwitchHostedTests {
        static let wide = CGSize(width: 1180, height: 760)
        static let narrow = CGSize(width: 640, height: 760)
        static let rows = 1_000

        private func host(sizesOn: Bool, members: Bool = false, configure: @escaping (AppModel) -> Void = { _ in }) async throws -> KeyboardHostedWindow {
            try await KeyboardHostedWindow.show(size: Self.wide, configure: { app in
                app.settings[.chatLayout] = .columns
                if !members { app.settings[.memberListVisible] = false }
                configure(app)
                Self.fill(app)
            }, reduceMotion: true, resizable: true, windowSizes: WindowSizes(isActive: sizesOn))
        }

        private func has(_ hosted: KeyboardHostedWindow, _ label: String) -> Bool {
            hosted.accessibilityFrames()[label] != nil
        }

        /// #vela, `rows` long: one-liners and messages that wrap.
        private static func fill(_ app: AppModel) {
            guard let vela = app.sessions.first(where: { $0.displayName == "Libera.Chat" })?.buffer(named: "#vela"),
                  let first = vela.lines.first?.time else { return }
            let count = max(0, rows - vela.lines.count)
            vela.insertSorted((0..<count).map { index in
                ChatLine(
                    msgid: "size-\(index)", time: first.addingTimeInterval(Double(index - count - 1) * 30),
                    kind: .message, nick: ["ann", "bob", "cy", "dee"][index % 4], userHost: "x@y",
                    text: "message \(index): " + String(repeating: "a message that wraps once the window is narrow, ", count: index % 4),
                    isHistory: true
                )
            })
            app.select(vela)
        }

        private func list(in hosted: KeyboardHostedWindow) -> MessageListController? {
            KeyboardHostedWindow.findAll(in: hosted.host) { $0 is MessageKeyView }
                .compactMap { ($0 as? MessageKeyView)?.handler?.controller }
                .first { $0.buffer.name == "#vela" && $0.isShown }
        }

        /// Takes the list up the conversation with Page Up, as a reader would.
        private func scrollUp(_ list: MessageListController, in hosted: KeyboardHostedWindow) async throws {
            hosted.uiState.focusInput()
            _ = await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(30)) { hosted.messageBoxHasFocus }
            for _ in 0..<3 { try await hosted.press(.pageUp) }
            let scrolled = await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(30)) {
                !list.isPinnedToBottom && list.scrollDriver == .idle && list.topVisibleID != nil
            }
            #expect(scrolled, "Page Up took #vela up from its newest lines")
        }

        /// The window resized by its edge to `size`, in `steps` frames, and
        /// held there a moment, longer than a change takes to settle; the
        /// end of the resize is left to the test.
        private func resize(_ hosted: KeyboardHostedWindow, to size: CGSize, steps: Int = 30) async throws {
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
            try await Task.sleep(for: .milliseconds(400))
            window.contentView?.layoutSubtreeIfNeeded()
        }

        /// The longest the main thread was held up, in milliseconds, in
        /// `duration` from `change`: what a reader sees as a hitch.
        /// `watch` looks at what's going on at each turn meanwhile.
        private func longestStall(for duration: Duration = .milliseconds(800), watching watch: () -> Void = {}, after change: () -> Void) async throws -> Double {
            let clock = ContinuousClock()
            var last = clock.now
            let end = last + duration
            change()
            var longest: Duration = .zero
            while clock.now < end {
                try await Task.sleep(for: .milliseconds(1))
                watch()
                let now = clock.now
                longest = max(longest, now - last)
                last = now
            }
            return Double(longest.components.seconds) * 1000 + Double(longest.components.attoseconds) / 1e15
        }

        @Test func aLiveResizeRestylesOnceAtItsEnd() async throws {
            let hosted = try await host(sizesOn: true)
            defer { hosted.close() }
            let sizes = hosted.uiState.windowSizes
            let list = try #require(list(in: hosted))
            let committed = await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(30)) {
                sizes.tiles[hosted.app.activeTileID] != nil
            }
            #expect(committed, "the tile was measured")
            #expect(sizes.shownLayout(in: hosted.app.activeTileID, settings: hosted.app.settings) == .columns, "Columns in the wide window")
            try await scrollUp(list, in: hosted)

            let before = sizes.commitID
            try await resize(hosted, to: Self.narrow)
            #expect(sizes.commitID == before, "committed \(sizes.commitID - before) times while live")
            #expect(sizes.isLive)
            let reading = try #require(list.topVisibleID)
            let heightBefore = list.metrics?.contentHeight
            list.landingMiss = nil

            // The row the landing goes to measures its own frame meanwhile
            // (`correctLanding`).
            var landedOn: DisplayItemID?
            let stall = try await longestStall(watching: { if let row = list.landingRow { landedOn = row } }) {
                NotificationCenter.default.post(name: NSWindow.didEndLiveResizeNotification, object: hosted.window)
            }
            #expect(sizes.commitID == before + 1, "one commit at the end, not \(sizes.commitID - before)")
            #expect(sizes.tiles[hosted.app.activeTileID]?.size.width == .narrow)
            #expect(sizes.shownLayout(in: hosted.app.activeTileID, settings: hosted.app.settings) == .grouped, "Modern in the narrow window")
            // The place is held until the reader scrolls
            // (`ScrollPinning.holdPlace`).
            let landed = await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(5)) {
                if let row = list.landingRow { landedOn = row }
                return list.scrollDriver == .idle && list.landingRow == nil && list.landingMiss != nil
            }
            #expect(landed)
            try await hosted.settle()
            #expect(list.metrics?.contentHeight != heightBefore, "the rows were laid out anew")
            // The reading row at the top, by its own frame. Not by
            // `topVisibleID`: on macOS 27.0, SwiftUI's report of the rows
            // shown can name rows about 150 above for a while, with the
            // reading row's frame at the top.
            #expect(landedOn == reading, "the landing went to \(String(describing: landedOn)), not the reading row \(reading)")
            #expect(list.landingMiss.map { abs($0) <= 1 } == true, "the reading row landed \(String(describing: list.landingMiss)) points from the top")
            #expect(!list.isPinnedToBottom)
            let reported = await RunningDeadline.wait(timeout: .seconds(3), every: .milliseconds(30)) { list.topVisibleID == reading }
            // The same switch by hand is `offTheResizeChangesNothing`'s.
            print("SizeSwitchHostedTests: \(Self.rows) rows, 1180 to 640 pt: Columns to Modern at the resize's end stalled \(Int(stall)) ms, the reading row \(String(format: "%.2f", list.landingMiss ?? .nan)) pt from the top, \(reported ? "reported at the top" : "the report still naming \(String(describing: list.topVisibleID))") (indicative only)")
        }

        /// With the member list showing, 1180 to 740 points: the window
        /// goes Medium, so the sidebar steps back to its rail beside the
        /// list, and the conversation, 513 points at the rail, is Narrow:
        /// Modern. One commit at the resize's end lays out both, the tiles
        /// measured where the rail leaves them, and nothing follows it.
        @Test(arguments: [ChatLayout.columns, .grouped])
        func aLiveResizeStepsTheSidebarBackWithTheRestyle(own: ChatLayout) async throws {
            let hosted = try await host(sizesOn: true, members: true) { app in app.settings[.chatLayout] = own }
            defer { hosted.close() }
            let sizes = hosted.uiState.windowSizes
            let tile = hosted.app.activeTileID
            #expect(await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(30)) {
                sizes.tiles[tile] != nil && has(hosted, "Sidebar width") && has(hosted, "Member list width")
            })
            let before = sizes.commitID
            try await resize(hosted, to: CGSize(width: 740, height: 760))
            #expect(sizes.commitID == before)
            let stall = try await longestStall {
                NotificationCenter.default.post(name: NSWindow.didEndLiveResizeNotification, object: hosted.window)
            }
            #expect(sizes.commitID == before + 1, "one commit at the end, not \(sizes.commitID - before)")
            #expect(sizes.window?.width == .medium)
            #expect(sizes.tiles[tile]?.size.width == .narrow)
            #expect(sizes.shownLayout(in: tile, settings: hosted.app.settings) == .grouped)
            #expect(await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(30)) {
                hosted.window.contentView?.layoutSubtreeIfNeeded()
                return has(hosted, "Show Sidebar") && has(hosted, "Member list width") && !has(hosted, "Sidebar width")
            }, "the rail by the member list")
            // Measured at the rail, the tile agrees with what was committed.
            try await Task.sleep(for: .milliseconds(400))
            #expect(sizes.commitID == before + 1, "nothing followed: \(sizes.commitID - before) commits")
            let what = own == .columns ? "the rail and Columns to Modern" : "the rail alone (Modern)"
            print("SizeSwitchHostedTests: \(Self.rows) rows, 1180 to 740 pt with the member list: \(what) at the resize's end stalled \(Int(stall)) ms (indicative only)")
        }

        /// The same pane change by hand, for the numbers: with the window
        /// sizes off, Make Room for the Conversation at 660 points (no room
        /// for both lists) and the list shown, the sidebar steps back as it
        /// does in 2.6.
        @Test func thePaneSwitchByHand() async throws {
            let hosted = try await host(sizesOn: false, members: false) { app in
                app.settings[.navigationWhenNoRoom] = .makeRoom
                app.settings[.chatLayout] = .grouped
            }
            defer { hosted.close() }
            try await resize(hosted, to: CGSize(width: 660, height: 760))
            NotificationCenter.default.post(name: NSWindow.didEndLiveResizeNotification, object: hosted.window)
            try await hosted.settle()
            let stall = try await longestStall { hosted.app.settings.memberListShown = true }
            #expect(await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(30)) {
                hosted.window.contentView?.layoutSubtreeIfNeeded()
                return has(hosted, "Show Sidebar") && has(hosted, "Member list width")
            })
            print("SizeSwitchHostedTests: \(Self.rows) rows, off: the list shown and the sidebar stepped back by hand at 660 pt stalled \(Int(stall)) ms (indicative only)")

            // Both at once by hand: the sidebar forward again and Columns,
            // then the list shown and Modern in one change.
            hosted.app.settings.memberListShown = false
            hosted.app.settings[.chatLayout] = .columns
            try await hosted.settle()
            try await Task.sleep(for: .milliseconds(500))
            let both = try await longestStall {
                hosted.app.settings.memberListShown = true
                hosted.app.settings[.chatLayout] = .grouped
            }
            print("SizeSwitchHostedTests: \(Self.rows) rows, off: the sidebar stepped back and Columns to Modern together by hand at 660 pt stalled \(Int(both)) ms (indicative only)")
        }

        @Test func atTheNewestLineTheListStaysThere() async throws {
            let hosted = try await host(sizesOn: true)
            defer { hosted.close() }
            let list = try #require(list(in: hosted))
            _ = await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(30)) {
                list.isPinnedToBottom && list.scrollDriver == .idle
            }
            try await resize(hosted, to: Self.narrow)
            let stall = try await longestStall {
                NotificationCenter.default.post(name: NSWindow.didEndLiveResizeNotification, object: hosted.window)
            }
            print("SizeSwitchHostedTests: \(Self.rows) rows, 1180 to 640 pt at the newest line: Columns to Modern at the resize's end stalled \(Int(stall)) ms (indicative only)")
            let atBottom = await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(30)) {
                hosted.window.contentView?.layoutSubtreeIfNeeded()
                return list.scrollDriver == .idle && list.isPinnedToBottom && list.metrics.map(ScrollPinning.isAtBottom) == true
            }
            #expect(atBottom, "still at the newest line")
        }

        @Test func offTheResizeChangesNothing() async throws {
            let hosted = try await host(sizesOn: false)
            defer { hosted.close() }
            let sizes = hosted.uiState.windowSizes
            try await resize(hosted, to: Self.narrow)
            NotificationCenter.default.post(name: NSWindow.didEndLiveResizeNotification, object: hosted.window)
            try await hosted.settle()
            #expect(sizes.commitID == 0)
            #expect(sizes.window == nil)
            #expect(sizes.tiles.isEmpty)
            #expect(sizes.shownLayout(in: hosted.app.activeTileID, settings: hosted.app.settings) == nil)

            // Columns to Modern by hand at 640 points, up the conversation
            // as above, for the numbers.
            let list = try #require(list(in: hosted))
            try await scrollUp(list, in: hosted)
            let byHand = try await longestStall { hosted.app.settings[.chatLayout] = .grouped }
            print("SizeSwitchHostedTests: \(Self.rows) rows, off: Columns to Modern by hand at 640 pt stalled \(Int(byHand)) ms (indicative only)")
        }
    }
}
