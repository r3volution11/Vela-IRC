// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing
@testable import VelaCore
import VelaStore
@testable import VelaUI

@MainActor
@Suite("Message display pipeline")
struct MessageDisplayPipelineTests {
    private var calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()

    /// 2026-11-15 12:00 UTC plus `minutes`.
    private func at(_ minutes: Double, day: Int = 15) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 11, day: day, hour: 12))!.addingTimeInterval(minutes * 60)
    }

    private func message(_ nick: String, _ text: String = "hi", _ minutes: Double, day: Int = 15,
                         kind: ChatLineKind = .message, msgid: String? = nil, replyTo: String? = nil, isSelf: Bool = false) -> ChatLine {
        ChatLine(msgid: msgid, time: at(minutes, day: day), kind: kind, nick: nick, text: text, isSelf: isSelf, replyTo: replyTo)
    }

    private func event(_ kind: ChatLineKind, _ nick: String, _ minutes: Double, text: String? = nil) -> ChatLine {
        ChatLine(time: at(minutes), kind: kind, nick: nick, text: text ?? "\(nick) \(kind.rawValue)")
    }

    private func build(_ lines: [ChatLine], joinPart: JoinPartDisplay = .collapse, interval: TimeInterval = 300,
                       marker: Date? = nil, showsMarker: Bool = true) -> [DisplayItem] {
        var builder = MessageDisplayBuilder(options: MessageDisplayOptions(
            joinPart: joinPart, groupingInterval: interval, unreadMarkerAfter: marker,
            showsUnreadMarker: showsMarker, calendar: calendar))
        builder.append(contentsOf: lines)
        return Array(builder.result)
    }

    private func lineItems(_ items: [DisplayItem]) -> [LineItem] {
        items.compactMap { if case .line(let item) = $0 { item } else { nil } }
    }

    // MARK: Dividers and markers

    @Test func dayDividersBeforeFirstLineAndOnEachNewDay() {
        let items = build([message("a", "1", 0, day: 14), message("a", "2", 5, day: 14), message("b", "3", 0)])
        let dividers = items.compactMap { if case .dayDivider(_, let key) = $0 { key } else { nil } }
        #expect(dividers == [20261114, 20261115])
        guard case .dayDivider = items[0] else { Issue.record("first item should be a divider"); return }
        // A new day starts a new group even for the same sender.
        #expect(lineItems(items).map(\.isContinuation) == [false, true, false])
    }

    @Test func unreadMarkerSitsAfterTheLastReadLine() {
        let lines = [message("a", "1", 0), message("b", "2", 1), message("c", "3", 2)]
        let items = build(lines, marker: at(1))
        let ids = items.map(\.id)
        let markerIndex = ids.firstIndex(of: .unreadMarker)
        #expect(markerIndex == ids.firstIndex(of: .line(lines[2].id)).map { $0 - 1 })
        #expect(build(lines, marker: at(5)).contains { $0.id == .unreadMarker } == false)
        #expect(build(lines).contains { $0.id == .unreadMarker } == false)
    }

    @Test func unreadMarkerBreaksGroups() {
        let lines = [message("a", "1", 0), message("a", "2", 1)]
        #expect(lineItems(build(lines, marker: at(0.5))).map(\.isContinuation) == [false, false])
    }

    /// `chat.showUnreadMarker` off: lines run on as they came in, exactly
    /// as if nothing were unread.
    @Test func hiddenMarkerLeavesNoTrace() {
        let lines = [
            message("a", "1", 0), message("a", "2", 1),
            event(.join, "x", 2), event(.join, "y", 3),
            message("b", "3", 4), message("b", "4", 5),
        ]
        for marker in [at(0.5), at(2.5), at(4.5), Date.distantPast] {
            let hidden = build(lines, marker: marker, showsMarker: false)
            #expect(!hidden.contains { $0.id == .unreadMarker })
            #expect(hidden == build(lines), "marker at \(marker)")
            // Drawn, the same marker splits the group or the run.
            #expect(build(lines, marker: marker).contains { $0.id == .unreadMarker })
        }
        // Grouping isn't broken at the read position.
        #expect(lineItems(build(lines, marker: at(0.5), showsMarker: false)).map(\.isContinuation) == [false, true, false, true])
        // A membership run isn't split in two.
        let runs = build(lines, marker: at(2.5), showsMarker: false).filter { if case .membershipRun = $0 { true } else { false } }
        #expect(runs.count == 1)
    }

    @Test func hiddenMarkerAppendsLikeAFullBuild() {
        let lines = (0..<40).map { message($0 % 3 == 0 ? "a" : "b", "\($0)", Double($0)) }
        let options = MessageDisplayOptions(unreadMarkerAfter: at(20), showsUnreadMarker: false, calendar: calendar)
        let cache = MessageDisplayCache()
        _ = cache.items(for: Array(lines[..<25]), options: options)
        let appended = Array(cache.items(for: lines, options: options))
        var builder = MessageDisplayBuilder(options: options)
        builder.append(contentsOf: lines)
        #expect(appended == Array(builder.result))
        #expect(cache.rebuildCount == 1)
        // Turning the line on is an option change: one rebuild, with the marker.
        var shown = options
        shown.showsUnreadMarker = true
        #expect(cache.items(for: lines, options: shown).contains(id: .unreadMarker))
        #expect(cache.rebuildCount == 2)
    }

    /// Where the unread lines start when there's no marker row to land on.
    @Test func firstItemAfterTheReadPosition() {
        let lines = [
            message("a", "1", 0), message("a", "2", 1),
            event(.join, "x", 2), event(.part, "y", 3),
            message("b", "3", 4),
        ]
        let items = DisplayItems(head: build(lines))
        #expect(items.firstItem(after: at(0.5)) == .line(lines[1].id))
        // Inside a collapsed run: the run, which holds the first unread event.
        #expect(items.firstItem(after: at(2.5)) == .membershipRun(lines[2].id))
        #expect(items.firstItem(after: at(3.5)) == .line(lines[4].id))
        #expect(items.firstItem(after: at(4)) == nil)
        #expect(items.firstItem(after: .distantPast) == .line(lines[0].id))
        #expect(DisplayItems().firstItem(after: .distantPast) == nil)
        // A new day: the line, below its divider.
        let nextDay = [message("a", "1", 0, day: 14), message("a", "2", 0)]
        let withDivider = DisplayItems(head: build(nextDay))
        #expect(withDivider.firstItem(after: at(-60)) == .line(nextDay[1].id))
    }

    /// SwiftUI's report of the rows in view comes in no particular order:
    /// put in the rows' order, it says which row is at the top, wherever
    /// the last top row was, with `.end` kept last.
    @Test func rowsInViewInTheirOrder() {
        let lines = (0..<200).map { message(["a", "b"][$0 % 2], "\($0)", Double($0) * 10) }
        let items = DisplayItems(head: build(lines))
        let ids = items.map(\.id)
        let shown = Array(ids[120..<140])
        var shuffled = shown
        shuffled.swapAt(0, 9)
        shuffled.swapAt(3, 17)
        shuffled.reverse()
        for hint in [nil, 120, 125, 141, 160, 0, 500] {
            let ordered = items.inOrder(shuffled, near: hint)
            #expect(ordered?.ids == shown, "near \(String(describing: hint))")
            #expect(ordered?.top == 120, "near \(String(describing: hint))")
        }
        // At the newest line: the space after the last row, last.
        let atEnd = Array(ids.suffix(10))
        #expect(items.inOrder([DisplayItemID.end] + atEnd.reversed(), near: 190)?.ids == atEnd + [.end])
        // Rows left out of the report between those in view (too short to
        // be half in view) don't cut it short; ids not in the rows are
        // dropped; a report with no rows here has no order.
        let gappy = [ids[50], ids[54], ids[52], ids[51]]
        #expect(items.inOrder(gappy, near: 53)?.ids == [ids[50], ids[51], ids[52], ids[54]])
        #expect(items.inOrder(shown + [.catchUpCard], near: 130)?.ids == shown)
        #expect(items.inOrder([.end], near: 10) == nil)
        #expect(items.inOrder([.catchUpCard], near: 10) == nil)
        #expect(items.inOrder([], near: nil) == nil)
    }

    /// A row a landing found at the top by its own frame is the row at the
    /// top, over SwiftUI's last report of the rows in view, which can be of
    /// a layout that passed (#191): the rows above it leave the rows in
    /// view, and those below stay.
    @Test func aRowLandedAtTheTopIsTheTopRow() {
        let session = NetworkSession(config: NetworkConfig(name: "Test", host: "irc.test", nick: "doug"), database: nil)
        let buffer = BufferModel(id: BufferID(networkID: UUID(), foldedName: "#vela"), name: "#vela", kind: .channel)
        buffer.insertSorted((0..<200).map { message(["a", "b"][$0 % 2], "\($0)", Double($0)) })
        let controller = MessageListController(buffer: buffer, session: session)
        let ids = controller.displayCache.items(for: buffer.lines, options: MessageDisplayOptions(calendar: calendar)).map(\.id)
        controller.rowsInView(Array(ids[120..<130]))
        controller.rowLandedAtTop(ids[121])
        let top = controller.topVisibleID
        let inView = controller.visibleIDs
        #expect(top == ids[121])
        #expect(inView == Array(ids[121..<130]))
        // Not in the report at all: the only row known to be in view.
        controller.rowLandedAtTop(ids[60])
        let farTop = controller.topVisibleID
        let farInView = controller.visibleIDs
        #expect(farTop == ids[60])
        #expect(farInView == [ids[60]])
    }

    // MARK: Membership events

    @Test func membershipRunsCollapse() {
        let lines = [
            message("a", "hi", 0),
            event(.join, "alice", 1), event(.join, "bob", 2), event(.part, "carol", 3),
            message("a", "again", 4),
            event(.join, "dave", 5),
        ]
        let items = build(lines, joinPart: .collapse)
        let runs = items.compactMap { if case .membershipRun(let run) = $0 { run } else { nil } }
        #expect(runs.count == 1)
        #expect(runs.first?.lines.count == 3)
        #expect(runs.first?.summary == "alice and bob joined · carol left")
        // A single event stays a plain row.
        #expect(lineItems(items).last?.line.kind == .join)
        // The run breaks the group.
        #expect(lineItems(items).filter { $0.line.kind == .message }.map(\.isContinuation) == [false, false])
    }

    @Test func membershipShowAndHide() {
        let lines = [message("a", "1", 0), event(.join, "x", 1), event(.quit, "y", 2), message("a", "2", 3)]
        let shown = build(lines, joinPart: .show)
        #expect(lineItems(shown).count == 4)
        #expect(!shown.contains { if case .membershipRun = $0 { true } else { false } })

        let hidden = build(lines, joinPart: .hide)
        #expect(lineItems(hidden).map(\.line.kind) == [.message, .message])
        // Hidden events don't break the group.
        #expect(lineItems(hidden).map(\.isContinuation) == [false, true])
    }

    @Test func membershipSummaryPhrasing() {
        func run(_ events: [ChatLine]) -> String { MembershipSummary.text(for: events) }
        #expect(run([event(.join, "a", 0), event(.join, "b", 1), event(.join, "c", 2), event(.join, "d", 3), event(.join, "e", 4)])
                == "a, b and 3 others joined")
        #expect(run([event(.join, "a", 0), event(.join, "b", 1), event(.join, "c", 2)]) == "a, b and c joined")
        #expect(run([event(.part, "w", 0), event(.join, "w", 1)]) == "w rejoined")
        #expect(run([event(.join, "w", 0), event(.quit, "w", 1)]) == "w joined and left")
        #expect(run([event(.nick, "old", 0, text: "old is now known as new"), event(.join, "z", 1)])
                == "z joined · old is now new")
        // A renamed nick keeps being tracked under its new name.
        #expect(run([event(.nick, "a", 0, text: "a is now known as b"), event(.part, "b", 1)]) == "a left · a is now b")
    }

    // MARK: Grouping

    @Test func groupingRules() {
        let lines = [
            message("Ana", "1", 0),
            message("ana", "2", 1),                   // same nick, case-insensitive
            message("ana", "3", 1.5, kind: .action),  // actions group with messages
            message("ana", "4", 20),                  // past the interval
            message("bob", "5", 21),                  // different sender
            message("bob", "6", 22, replyTo: "x"),    // replies always show a header
            message("bob", "7", 23, kind: .notice),   // notices don't group with messages
            event(.mode, "op", 24),
            message("bob", "8", 25),                  // after a visible event
        ]
        #expect(lineItems(build(lines)).filter { $0.line.kind.isConversation }.map(\.isContinuation)
                == [false, true, true, false, false, false, false, false])
        // Interval 0 disables grouping.
        #expect(lineItems(build(Array(lines.prefix(2)), interval: 0)).map(\.isContinuation) == [false, false])
    }

    @Test func repliesResolveAgainstEarlierLines() {
        let parent = message("a", "parent", 0, msgid: "p1")
        let lines = [parent, message("b", "child", 1, replyTo: "p1"), message("c", "orphan", 2, replyTo: "missing")]
        let replies = lineItems(build(lines)).map(\.reply)
        #expect(replies[0] == nil)
        #expect(replies[1] == .resolved(parent))
        #expect(replies[2] == .unresolved)
    }

    // MARK: Incremental updates

    @Test func appendingMatchesAFullBuild() {
        var lines: [ChatLine] = []
        for i in 0..<60 {
            switch i % 7 {
            case 3: lines.append(event(.join, "j\(i)", Double(i)))
            case 4: lines.append(event(.part, "p\(i)", Double(i)))
            default: lines.append(message(["a", "b"][i % 2 == 0 ? 0 : 1], "\(i)", Double(i), msgid: "m\(i)"))
            }
        }
        let options = MessageDisplayOptions(joinPart: .collapse, groupingInterval: 300, unreadMarkerAfter: at(30), calendar: calendar)
        var incremental = MessageDisplayBuilder(options: options)
        for chunk in stride(from: 0, to: lines.count, by: 5) {
            incremental.append(contentsOf: lines[chunk..<min(chunk + 5, lines.count)])
        }
        var full = MessageDisplayBuilder(options: options)
        full.append(contentsOf: lines)
        #expect(Array(incremental.result) == Array(full.result))
    }

    @Test func cacheExtendsOnAppendAndRebuildsOtherwise() {
        let cache = MessageDisplayCache()
        let options = MessageDisplayOptions(calendar: calendar)
        var lines = (0..<10).map { message("a", "\($0)", Double($0)) }
        _ = cache.items(for: lines, options: options)
        #expect(cache.rebuildCount == 1)

        _ = cache.items(for: lines, options: options)                 // unchanged
        lines.append(message("b", "new", 11))
        let appended = cache.items(for: lines, options: options)      // append
        #expect(cache.rebuildCount == 1)
        #expect(appended.last?.id == .line(lines.last!.id))

        lines.insert(message("z", "older", -10), at: 0)               // history prepended
        _ = cache.items(for: lines, options: options)
        #expect(cache.rebuildCount == 2)

        lines[3].isRedacted = true                                    // in-place change
        let redacted = cache.items(for: lines, options: options)
        #expect(cache.rebuildCount == 3)
        #expect(redacted.contains { if case .line(let item) = $0 { item.line.isRedacted } else { false } })

        var hidden = options
        hidden.joinPart = .hide                                       // option change
        _ = cache.items(for: lines, options: hidden)
        #expect(cache.rebuildCount == 4)
    }

    @Test func buildingThousandsOfLinesIsFast() {
        let lines = (0..<5_000).map { i in
            i % 10 == 0 ? event(.join, "j\(i)", Double(i) * 0.2) : message("n\(i % 7)", "line \(i)", Double(i) * 0.2, msgid: "m\(i)")
        }
        let clock = ContinuousClock()
        let elapsed = clock.measure {
            _ = MessageDisplayCache().items(for: lines, options: MessageDisplayOptions(calendar: calendar))
        }
        #expect(elapsed < .milliseconds(250), "full build of 5,000 lines took \(elapsed)")

        let cache = MessageDisplayCache()
        _ = cache.items(for: lines, options: MessageDisplayOptions(calendar: calendar))
        let more = lines + [message("x", "new", 2_000)]
        let appendTime = clock.measure {
            _ = cache.items(for: more, options: MessageDisplayOptions(calendar: calendar))
        }
        #expect(appendTime < .milliseconds(20), "appending one line took \(appendTime)")
    }

    // MARK: Day labels

    @Test func dayLabels() {
        let now = at(0)
        let locale = Locale(identifier: "en_US")
        #expect(DayLabel.text(for: at(-60), now: now, calendar: calendar, locale: locale) == "Today")
        #expect(DayLabel.text(for: at(0, day: 14), now: now, calendar: calendar, locale: locale) == "Yesterday")
        #expect(DayLabel.text(for: at(0, day: 10), now: now, calendar: calendar, locale: locale) == "Tuesday, November 10")
        let lastYear = calendar.date(from: DateComponents(year: 2025, month: 3, day: 2, hour: 9))!
        #expect(DayLabel.text(for: lastYear, now: now, calendar: calendar, locale: locale) == "Sunday, March 2, 2025")
    }
}
