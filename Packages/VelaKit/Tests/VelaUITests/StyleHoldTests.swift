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

/// A new message style reaches the rows near those in view at once, and
/// the rest as the reader comes near them (`StyleHold`, #54).
@MainActor
@Suite("A new style, near the reader first")
struct StyleHoldTests {
    /// 300 rows: day dividers, which are all the hold needs (ids in order).
    private let items = DisplayItems(head: [], tail: (0..<300).map { DisplayItem.dayDivider(.distantPast, key: $0) })

    private func style(_ layout: ChatLayout) -> ChatStyle {
        var style = ChatStyle()
        style.layout = layout
        return style
    }

    /// Rows that keep another style than the list's, by index.
    private func held(_ hold: StyleHold) -> [Int] {
        items.indices.filter { hold.style(for: items[$0].id) != nil }
    }

    @Test func theFirstStyleHoldsNothing() {
        var hold = StyleHold()
        hold.list(style(.grouped), items: items, shown: 280 ..< 300)
        #expect(hold.held == nil)
        hold.list(style(.grouped), items: items, shown: 280 ..< 300)
        #expect(hold.held == nil)
    }

    @Test func aNewStyleIsHeldFromTheRowsFarFromThoseInView() throws {
        var hold = StyleHold()
        hold.list(style(.grouped), items: items, shown: 150 ..< 170)
        hold.list(style(.columns), items: items, shown: 150 ..< 170)
        // 60 rows either side take it (three screens of 20).
        #expect(held(hold) == Array(0 ..< 90) + Array(230 ..< 300))
        #expect(try #require(hold.held).style.layout == .grouped)
    }

    @Test func atTheNewestLineOnlyRowsAboveAreHeld() {
        var hold = StyleHold()
        hold.list(style(.grouped), items: items, shown: 285 ..< 300)
        hold.list(style(.classic), items: items, shown: 285 ..< 300)
        #expect(held(hold) == Array(0 ..< 225))
    }

    @Test func rowsTakeItAsTheReaderComesNear() {
        var hold = StyleHold()
        hold.list(style(.grouped), items: items, shown: 150 ..< 170)
        hold.list(style(.columns), items: items, shown: 150 ..< 170)
        // Up 20 rows: the nearest held row is still 40 away, past half the
        // margin (30).
        let thawed1 = hold.thaw(shown: 130 ..< 150, items: items)
        #expect(!thawed1)
        #expect(held(hold).first(where: { $0 >= 150 }) == 230)
        #expect(held(hold).last(where: { $0 < 150 }) == 89)
        // Up 15 more: within 30 of row 89, so the 60 rows above those in
        // view take it.
        let thawed2 = hold.thaw(shown: 115 ..< 135, items: items)
        #expect(thawed2)
        #expect(held(hold).last(where: { $0 < 150 }) == 54)
        #expect(held(hold).first(where: { $0 >= 150 }) == 230)
    }

    @Test func aRowInViewThatKeptItTakesIt() {
        var hold = StyleHold()
        hold.list(style(.grouped), items: items, shown: 280 ..< 300)
        hold.list(style(.columns), items: items, shown: 280 ..< 300)
        // A jump the list didn't see coming, to the top.
        let thawed3 = hold.thaw(shown: 0 ..< 20, items: items)
        #expect(thawed3)
        #expect(held(hold).allSatisfy { $0 >= 80 })
    }

    @Test func rowsAroundAJumpTakeIt() {
        var hold = StyleHold()
        hold.list(style(.grouped), items: items, shown: 280 ..< 300)
        hold.list(style(.columns), items: items, shown: 280 ..< 300)
        let thawed4 = hold.thaw(around: 100, in: items, shown: 20)
        #expect(thawed4)
        #expect(!held(hold).contains { (40 ..< 161).contains($0) })
        #expect(held(hold).contains(39))
        #expect(held(hold).contains(161))
        // Nothing held there any more.
        let thawed5 = hold.thaw(around: 100, in: items, shown: 20)
        #expect(!thawed5)
    }

    @Test func heldRowsKeepTheirStyleThroughAnotherChange() throws {
        var hold = StyleHold()
        hold.list(style(.grouped), items: items, shown: 280 ..< 300)
        hold.list(style(.columns), items: items, shown: 280 ..< 300)
        let first = try #require(hold.held)
        hold.list(style(.classic), items: items, shown: 280 ..< 300)
        // The same style, the same object: no row runs again for it.
        #expect(hold.held === first)
        #expect(held(hold) == Array(0 ..< 220))
    }

    @Test func goingBackToTheHeldStyleLetsEveryRowGo() {
        var hold = StyleHold()
        hold.list(style(.grouped), items: items, shown: 280 ..< 300)
        hold.list(style(.columns), items: items, shown: 280 ..< 300)
        hold.list(style(.grouped), items: items, shown: 280 ..< 300)
        #expect(hold.held == nil)
        #expect(held(hold).isEmpty)
    }

    @Test func notKnowingTheRowsInViewLetsEveryRowGo() {
        var hold = StyleHold()
        hold.list(style(.grouped), items: items, shown: 280 ..< 300)
        hold.list(style(.columns), items: items, shown: 280 ..< 300)
        hold.list(style(.classic), items: items, shown: nil)
        #expect(hold.held == nil)
    }

    @Test func aShortListHoldsNothing() {
        let short = DisplayItems(head: [], tail: (0..<50).map { DisplayItem.dayDivider(.distantPast, key: $0) })
        var hold = StyleHold()
        hold.list(style(.grouped), items: short, shown: 30 ..< 50)
        hold.list(style(.columns), items: short, shown: 30 ..< 50)
        #expect(hold.held == nil)
    }
}

extension LinkSelectionTests {
    /// A layout switch in the hosted main window, in a long conversation:
    /// only the messages near those in view are laid out again (#54), the
    /// rest as the reader comes near, never in view with the old layout.
    ///
    /// Nested in the serialized `LinkSelectionTests` with the other suites
    /// that use offscreen windows.
    @MainActor
    @Suite("A new style, near the reader first, hosted", .serialized)
    struct StyleHoldHostedTests {
        /// #vela with 1,000 lines.
        private static func fill(_ app: AppModel) {
            guard let vela = app.sessions.first(where: { $0.displayName == "Libera.Chat" })?.buffer(named: "#vela"),
                  let first = vela.lines.first?.time else { return }
            let count = max(0, 1_000 - vela.lines.count)
            vela.insertSorted((0..<count).map { index in
                ChatLine(
                    msgid: "hold-\(index)", time: first.addingTimeInterval(Double(index - count - 1) * 30),
                    kind: .message, nick: ["ann", "bob", "cy", "dee"][index % 4], userHost: "x@y",
                    text: "message \(index): " + String(repeating: "a message that wraps once the window is narrow, ", count: index % 4),
                    isHistory: true
                )
            })
            app.select(vela)
        }

        private func show() async throws -> (KeyboardHostedWindow, MessageListController) {
            let hosted = try await KeyboardHostedWindow.show(size: CGSize(width: 1180, height: 760), configure: { app in
                app.settings[.chatLayout] = .columns
                app.settings[.memberListVisible] = false
                Self.fill(app)
            }, reduceMotion: true, resizable: true, windowSizes: WindowSizes(isActive: false))
            let list = KeyboardHostedWindow.findAll(in: hosted.host) { $0 is MessageKeyView }
                .compactMap { ($0 as? MessageKeyView)?.handler?.controller }
                .first { $0.buffer.name == "#vela" && $0.isShown }
            guard let list else {
                hosted.close()
                throw CancellationError()
            }
            let settled = await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(30)) {
                list.topVisibleID != nil && list.scrollDriver == .idle
            }
            #expect(settled, "the list never settled")
            return (hosted, list)
        }

        /// Where the rows in view are.
        private func shown(_ list: MessageListController) -> Range<Int>? {
            let items = list.displayCache.items
            let indices = list.visibleIDs.compactMap { id in items.firstIndex { $0.id == id } }
            guard let first = indices.min(), let last = indices.max() else { return nil }
            return first ..< last + 1
        }

        /// The messages laid out while `change` runs and the list settles,
        /// as indices in the rows.
        private func laidOut(in list: MessageListController, during change: () -> Void) async throws -> [Int] {
            var lines: Set<UUID> = []
            DevCounters.messageBodyRan = { lines.insert($0) }
            defer { DevCounters.messageBodyRan = nil }
            change()
            try await Task.sleep(for: .milliseconds(600))
            let items = list.displayCache.items
            return items.indices.filter { index in
                if case .line(let id) = items[index].id { lines.contains(id) } else { false }
            }
        }

        @Test(arguments: [0, 10])
        func aSwitchLaysOutOnlyTheRowsNearThoseInView(pagesUp: Int) async throws {
            let (hosted, list) = try await show()
            defer { hosted.close() }
            if pagesUp > 0 {
                hosted.uiState.focusInput()
                _ = await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(30)) { hosted.messageBoxHasFocus }
                for _ in 0..<pagesUp { try await hosted.press(.pageUp) }
                let moved = await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(30)) {
                    !list.isPinnedToBottom && list.scrollDriver == .idle
                }
                #expect(moved, "Page Up didn't move the list")
                try await Task.sleep(for: .milliseconds(300))
            }
            let before = try #require(shown(list))
            let margin = StyleHold.margin(shown: before.count)
            let ran = try await laidOut(in: list) { hosted.app.settings[.chatLayout] = .grouped }
            #expect(!ran.isEmpty, "no message was laid out again")
            // SwiftUI keeps alive the rows it built while the conversation
            // opened, at the top of its history, and those scrolled past.
            #expect(list.styleHold.held != nil, "nothing kept the old layout")
            let far = ran.filter { $0 < before.lowerBound - margin || $0 >= before.upperBound + margin }
            #expect(far.isEmpty, "rows far from those in view (\(before)) were laid out again: \(far)")
            // Those in view have the new layout.
            #expect(list.visibleIDs.allSatisfy { list.styleHold.style(for: $0) == nil })
        }

        @Test func rowsThatKeptTheOldLayoutNeverShowIt() async throws {
            let (hosted, list) = try await show()
            defer { hosted.close() }
            hosted.uiState.focusInput()
            _ = await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(30)) { hosted.messageBoxHasFocus }
            // Rows alive above and below.
            for _ in 0..<12 { try await hosted.press(.pageUp) }
            for _ in 0..<6 { try await hosted.press(.pageDown) }
            _ = await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(30)) { list.scrollDriver == .idle }
            hosted.app.settings[.chatLayout] = .grouped
            try await Task.sleep(for: .milliseconds(600))
            #expect(list.styleHold.held != nil)
            let items = list.displayCache.items
            func top() -> Int? { list.topVisibleID.flatMap { id in items.firstIndex { $0.id == id } } }
            var previous = try #require(top())
            let keys: [KeyboardHostedWindow.Key] = Array(repeating: .pageUp, count: 20) + Array(repeating: .pageDown, count: 10) + [.home, .end]
            for key in keys {
                try await hosted.press(key)
                _ = await RunningDeadline.wait(timeout: .seconds(10), every: .milliseconds(20)) { list.scrollDriver == .idle }
                try await Task.sleep(for: .milliseconds(100))
                let held = list.visibleIDs.filter { list.styleHold.style(for: $0) != nil }
                #expect(held.isEmpty, "after \(key), rows in view kept the old layout: \(held)")
                let now = try #require(top())
                switch key {
                case .pageUp: #expect(now < previous, "Page Up from \(previous) went to \(now)")
                case .pageDown: #expect(now > previous, "Page Down from \(previous) went to \(now)")
                default: break
                }
                previous = now
            }
            #expect(list.isPinnedToBottom, "End didn't go back to the newest line")
        }
    }
}
