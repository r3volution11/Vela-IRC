// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import CoreGraphics
import Foundation
import VelaCore

// MARK: Scroll metrics

/// The scroll values the message list reacts to.
///
/// The lazy stack's content height is partly an estimate: rows it hasn't
/// laid out count at an average height. In a long channel whose rows vary
/// a lot (one-line messages between 315 pt video players) that estimate
/// can run thousands of points past where the rows really end, and the
/// bottom *edge* of the content is then empty space. So while the space
/// after the last row is laid out in view, its bottom (`contentEnd`) is
/// where the list ends.
nonisolated struct ScrollMetrics: Equatable, Sendable {
    var visibleMinY: CGFloat
    var visibleMaxY: CGFloat
    var contentHeight: CGFloat
    var containerHeight: CGFloat
    /// The bottom of the space after the last row (`DisplayItemID.end`), in
    /// content coordinates, while it's laid out in the visible rect; nil
    /// otherwise.
    var contentEnd: CGFloat?
    /// The list's width: rows are laid out again when it changes
    /// (`MessageListView.widthChanged`).
    var containerWidth: CGFloat

    init(visibleMinY: CGFloat, visibleMaxY: CGFloat, contentHeight: CGFloat, containerHeight: CGFloat, contentEnd: CGFloat? = nil, containerWidth: CGFloat = 0) {
        self.visibleMinY = visibleMinY
        self.visibleMaxY = visibleMaxY
        self.contentHeight = contentHeight
        self.containerHeight = containerHeight
        self.contentEnd = contentEnd
        self.containerWidth = containerWidth
    }

    /// Where the newest line ends: `contentEnd`, or the (estimated) content
    /// height while the end isn't laid out.
    var end: CGFloat { contentEnd ?? contentHeight }

    /// How much content lies below the visible rect. Zero when the visible
    /// rect reaches past the end (see `distancePastEnd`).
    var distanceFromBottom: CGFloat { max(0, end - visibleMaxY) }

    /// How far the visible rect reaches below the last row: space with
    /// nothing in it. Known only while the end is in view; zero otherwise.
    var distancePastEnd: CGFloat {
        guard let contentEnd else { return 0 }
        return max(0, visibleMaxY - contentEnd)
    }

    var fitsWithoutScrolling: Bool { contentHeight <= containerHeight + 1 }
}

// MARK: The end of the list

/// Where the space after the last row (`DisplayItemID.end`) is: where it
/// was last laid out, whether the lazy stack holds it now, and whether that
/// frame is known to be out of date.
///
/// Its frame is in content coordinates, and those move whenever rows above
/// it are measured anew. When the list gets narrower or wider (a scroll bar
/// appearing, the window resized), rows that had been estimated end up at
/// their real height, and in a long channel everything below moves by a
/// thousand points or more. The stack reports the space's new frame only
/// while it lays the space out, so once it's out of view, its last frame
/// can be far from where it is.
///
/// Taken at its word, such a frame put the list's end where older rows now
/// were. The list scrolled there (`MessageListView.scrollBackFromPastTheEnd`),
/// found that frame at the bottom of its visible rect, judged itself at the
/// bottom and stopped, showing older messages until the next line came in.
///
/// A frame in the visible rect while the stack doesn't hold the space is
/// usually just early: scrolled back into view, the space is laid out a
/// moment after the scroll is reported. Still out of the stack on the next
/// turn, it isn't there at all (`MessageListController.queueEndCheck`): its
/// frame no longer counts as where the list ends (`contentEnd`), and the
/// list goes to the space by id.
///
/// The stack holds the space from its `onAppear` to its `onDisappear`, and
/// only then. A frame reported outside that is where the space was laid out
/// for that pass, no more: on macOS 27, a lazy stack lays out the space
/// below the rows in view, its frame reported, without it appearing, and
/// lets it go again without a word. Such a frame once counted as the stack
/// holding the space, and so stayed current for good. In a live resize a
/// page up, the space was laid out just below the rows in view, at 43,928
/// points, as the stack estimated the rows anew; the rows then grew to
/// 45,210 points without it, and once the window held still, with the
/// reader's row back at the top, that old frame was in view: the list took
/// the newest line for shown, and Jump to Present went (issue #189). A
/// frame like that in view is now checked on the next turn, as any frame
/// of a space out of the stack is.
nonisolated struct ListEnd: Equatable, Sendable {
    /// Where the space was last laid out, in content coordinates.
    private(set) var frame: CGRect?
    /// The lazy stack holds the space (between its `appeared()` and
    /// `disappeared()`): its frame is current.
    private(set) var isLaidOut = false
    /// The space wasn't in the stack where its frame put it in view.
    private(set) var isOutOfDate = false

    /// The space has been laid out: where the rows end isn't only the
    /// stack's estimate.
    var isKnown: Bool { frame != nil }

    /// The space was laid out at `frame`, for now: whether the stack holds
    /// it is up to `appeared()` and `disappeared()`.
    mutating func laidOut(at frame: CGRect) {
        self.frame = frame
        isOutOfDate = false
    }

    /// The stack took the space in (its `onAppear`). If it's somewhere else
    /// now, its new frame is reported too (`laidOut(at:)`). Returns whether
    /// its frame counts again, having been out of date.
    mutating func appeared() -> Bool {
        isLaidOut = true
        defer { isOutOfDate = false }
        return isOutOfDate
    }

    /// The stack let the space go: from now on, rows measured above it can
    /// move it without a word.
    mutating func disappeared() {
        isLaidOut = false
    }

    /// The space isn't in the stack, though its frame says it's in view.
    mutating func markOutOfDate() {
        if !isLaidOut { isOutOfDate = true }
    }

    /// The list got wider or narrower (iOS): the rows above the space are
    /// laid out again, and the stack doesn't always say where that moved
    /// it, even while it holds it. On an iPhone turned back upright, its
    /// frame from before said it was in view, over 400 points short of where it
    /// was: the list counted as at the newest line, and Jump to Present
    /// went. Its frame counts again once it's laid out anew.
    mutating func widthChanged() {
        isOutOfDate = true
    }

    /// The bottom of the space (`ScrollMetrics.contentEnd`) while its frame
    /// is between `visibleMinY` and `visibleMaxY`; nil when it's elsewhere,
    /// or out of date.
    func contentEnd(visibleMinY: CGFloat, visibleMaxY: CGFloat) -> CGFloat? {
        guard !isOutOfDate, let frame, frame.maxY > visibleMinY, frame.minY < visibleMaxY else { return nil }
        return frame.maxY
    }
}

// MARK: The stack

/// Whether the message list lays out every row (a `VStack`) or only the rows
/// near what's shown (a `LazyVStack`), by how many rows it has: every row up
/// to `wholeUpTo`, the lazy stack from `lazyFrom`, and in between, the stack
/// it has, so a conversation at the edge doesn't swap stacks back and forth.
/// It starts with every row.
///
/// A short conversation is laid out whole on macOS 26, where a lazy stack
/// whose rows ran just past the list's height (a short channel in a tile,
/// 261 points of rows in 244) froze Vela. The main thread never left one
/// SwiftUI update, laying the stack out again and again: the rows it laid
/// out changed its estimate of the ones it didn't, and the bottom alignment
/// (`defaultScrollAnchor(.bottom, for: .alignment)`) moved the list for
/// each new estimate. A stack that lays out every row has no estimate to
/// change. `TileWindowTests.aDragGivesVoiceOverTheTilesWhereTheyreDrawn`
/// froze that way in 8 runs of 10. Elsewhere it's always the lazy stack
/// (`MessageListController.laysOutShortConversationsWhole`).
///
/// By rows, not height, which the stack's choice would change. It costs a
/// short conversation on macOS 26 some time per pass: a line arriving
/// takes about 20–50 ms instead of 8–16 ms with 39 rows (in a macOS 26
/// VM), and changing stacks one pass of about 200–250 ms.
nonisolated struct ListStackChoice: Equatable, Sendable {
    /// Up to this many rows (display items: messages, day dividers, the New
    /// line), every row is laid out.
    static let wholeUpTo = 40
    /// From this many, only the rows near what's shown.
    static let lazyFrom = 48

    private(set) var laysOutEveryRow = true

    /// The stack for a list of `rows`. Returns whether that's a change.
    @discardableResult
    mutating func update(rows: Int) -> Bool {
        let was = laysOutEveryRow
        if rows <= Self.wholeUpTo {
            laysOutEveryRow = true
        } else if rows >= Self.lazyFrom {
            laysOutEveryRow = false
        }
        return laysOutEveryRow != was
    }
}

// MARK: Pinning

/// Decides when the message list follows the newest line.
///
/// The list is *pinned* while the reader is at (or within
/// `bottomTolerance` of) the bottom. Pinned, every change in size — a new
/// line, an image or link card finishing loading, a reaction, a window
/// resize, a font change — keeps the bottom in view, and any drift (lazy
/// rows being re-measured, SwiftUI correcting its offset, the visible rect
/// left below the last row by a re-estimated content height) is scrolled
/// back. When the list itself gets shorter (the composer growing a line),
/// it scrolls to the bottom anew, whatever SwiftUI reports
/// (`mustScrollToBottomAnew`).
///
/// Only the reader unpins the list: by scrolling up past the tolerance in a
/// gesture, or from the keyboard (Page Up or Home in the message box, a
/// message selected above the list's top edge). While unpinned nothing
/// scrolls them (except sending a message,
/// which always returns to the present) until they come back to the bottom.
/// Nothing scrolls under a gesture either: what it held back (new lines, a
/// sent message) is followed when it ends, if the reader stayed at the
/// bottom (`holdBackFollow()`, `gestureEnded()`).
nonisolated struct ScrollPinning: Sendable {
    /// Distance from the bottom that still counts as "at the bottom".
    static let bottomTolerance: CGFloat = 40

    /// What is moving the list right now.
    enum Driver: Sendable {
        /// No gesture: layout changes and SwiftUI's own corrections.
        case idle
        /// A trackpad, wheel or scroller gesture, including momentum.
        case user
        /// A programmatic scroll (reply jump, jump to present, and the
        /// keyboard's: Page Up in the message box, a selected message
        /// brought into view) still running.
        case programmatic
    }

    private(set) var isPinned: Bool
    /// The last metrics seen.
    private(set) var metrics: ScrollMetrics?
    /// A follow the reader's gesture held back: new lines arrived, or a
    /// message was sent, while they scrolled without leaving the bottom.
    private(set) var followHeldBack = false
    /// The list keeps the reader's place through a change of width
    /// (`holdPlace()`): it doesn't follow the newest line again because the
    /// newest line came into view, only because the reader went there.
    private(set) var holdsPlace = false

    init(isPinned: Bool = true) {
        self.isPinned = isPinned
    }

    /// Within `bottomTolerance` of the newest line, or past it.
    static func isNearBottom(_ metrics: ScrollMetrics) -> Bool {
        metrics.fitsWithoutScrolling || metrics.distanceFromBottom <= bottomTolerance
    }

    /// Whether the newest line sits at the bottom of the visible rect: the
    /// space after it in view there, with nothing below (but the fraction of
    /// a point the content's height is rounded up by). A visible rect at the
    /// bottom edge of the (estimated) content without that space in it
    /// isn't: there may be nothing laid out there at all.
    static func isAtBottom(_ metrics: ScrollMetrics) -> Bool {
        if metrics.fitsWithoutScrolling { return true }
        guard metrics.contentEnd != nil else { return false }
        return metrics.distanceFromBottom <= 0.5 && metrics.distancePastEnd <= 1
    }

    /// Updates the pinned state for new scroll geometry. Returns true when
    /// the list should scroll to the bottom to stay pinned.
    mutating func update(_ new: ScrollMetrics, driver: Driver) -> Bool {
        let previous = metrics
        metrics = new
        switch driver {
        case .programmatic:
            // Intermediate frames of a programmatic scroll aren't intent.
            return false
        case .user:
            // Follow the direction the reader moves. Rows re-measured
            // mid-gesture change the distance to the bottom without the
            // reader moving, and must neither unpin nor re-pin the list.
            holdsPlace = false
            guard let previous else { return false }
            if new.visibleMinY < previous.visibleMinY - 0.5 {
                if !Self.isNearBottom(new) { isPinned = false }
            } else if new.visibleMinY > previous.visibleMinY + 0.5 {
                if Self.isNearBottom(new) { isPinned = true }
            }
            return false
        case .idle:
            // Never the reader, so never unpins. Pinned: scroll back to the
            // bottom after growth or drift. Unpinned: follow again once the
            // bottom is in view (the content shrank, the window grew), but
            // not while holding the reader's place.
            if isPinned { return !Self.isAtBottom(new) }
            if !holdsPlace, Self.isAtBottom(new) { isPinned = true }
            return false
        }
    }

    /// Whether the list must scroll to the bottom again even though `new`
    /// says it's there: it got shorter while following the newest line.
    ///
    /// The composer growing a line, a reply bar or bottom tabs appearing
    /// and the window getting shorter all take height from the list.
    /// SwiftUI then moves the offset down by as much, to keep the space
    /// after the last row (the list's scroll position) at the bottom, and
    /// reports the list there. But on the Mac that move can be lost:
    /// it reaches the scroll view while the scroll view is still its old
    /// height, where it would scroll past the end, so it's held at the old
    /// end. The list then shows the newest line under its bottom edge (by as
    /// much as it got shorter: under the composer) while every report says
    /// it's at the bottom, and stays that way.
    ///
    /// Not while the reader scrolls: that moves the scroll view itself,
    /// which brings SwiftUI's offset back in line.
    func mustScrollToBottomAnew(from previous: ScrollMetrics?, to new: ScrollMetrics, driver: Driver) -> Bool {
        guard isPinned, driver != .user, let previous else { return false }
        return new.containerHeight < previous.containerHeight - 0.5
    }

    /// The list should follow the newest line, but the reader is scrolling
    /// (`MessageListView` doesn't scroll under a gesture). It does once the
    /// gesture ends, if it's still pinned then.
    mutating func holdBackFollow() {
        if isPinned { followHeldBack = true }
    }

    /// A scroll gesture (and its momentum) ended: a reader who stopped near
    /// the bottom follows it again. Returns true when the list should scroll
    /// to the bottom: a follow was held back during the gesture and the
    /// list, still pinned, isn't at the bottom. (Nothing else would move it
    /// there: its geometry has stopped changing.)
    mutating func gestureEnded() -> Bool {
        defer { followHeldBack = false }
        holdsPlace = false
        if !isPinned, let metrics, Self.isNearBottom(metrics) { isPinned = true }
        guard isPinned, followHeldBack else { return false }
        return !(metrics.map(Self.isAtBottom) ?? false)
    }

    /// Follow the bottom (sending a message, "Jump to Present").
    mutating func pin() {
        isPinned = true
        holdsPlace = false
    }

    /// Stop following the bottom (jumping to a message or the unread marker).
    mutating func unpin() {
        isPinned = false
        followHeldBack = false
    }

    /// The list's width changed while the reader was up the conversation
    /// (an iPhone turning): the row they were reading is being put back at
    /// the top, and the list stays unpinned even where that shows the
    /// newest line, until the reader scrolls, sends or jumps. Turned back,
    /// it's at the same row again rather than following the newest line.
    ///
    /// On the Mac (the window resized), the row is held at the top as the
    /// width changes. Once the width holds still, a row that isn't at the
    /// top is put back there, and the place is held from there; one that
    /// is lets the place go (`widthSettled()`).
    mutating func holdPlace() {
        guard !isPinned else { return }
        holdsPlace = true
    }

    /// The list's width has held still a moment after a change the place
    /// was held through (the Mac): the place is let go, and a list that's
    /// at the newest line then follows it again, as it does when the window
    /// grows to show it. Returns whether it does.
    mutating func widthSettled() -> Bool {
        guard holdsPlace else { return false }
        holdsPlace = false
        guard let metrics, Self.isAtBottom(metrics) else { return false }
        isPinned = true
        return true
    }

    /// Anything else moved the list (a jump, the keyboard): the place it
    /// held is no longer the reader's.
    mutating func releasePlace() {
        holdsPlace = false
    }

    /// Re-derives the state once a programmatic scroll has finished, from
    /// where it landed. Returns true when the list should scroll to the
    /// bottom (a jump to present that fell short, e.g. after rows were
    /// re-measured on the way).
    ///
    /// Landing near the bottom follows it again, as after a gesture, unless
    /// `followsNearBottom` is false: then only landing at it does. A scroll
    /// that brought a row selected with the keyboard into view a little
    /// above the bottom stays there, rather than following the newest line
    /// and cutting the row off again.
    mutating func settle(followsNearBottom: Bool = true) -> Bool {
        guard let metrics else { return isPinned }
        if isPinned { return !Self.isAtBottom(metrics) }
        if holdsPlace { return false }
        isPinned = followsNearBottom ? Self.isNearBottom(metrics) : Self.isAtBottom(metrics)
        return false
    }
}

// MARK: Settling at the bottom

/// How a scroll to the bottom makes sure it got there
/// (`MessageListView.scrollToBottom`).
///
/// The scroll goes to the space after the last row, by id, but can land
/// where the lazy stack *estimates* that space is, with nothing laid out:
/// the list shows nothing. Each try lets the stack measure more rows and
/// land closer, and the stack also measures rows on its own when the app
/// has a moment. So the list checks every `interval` and scrolls again
/// until the space is at the bottom of the visible rect, for `budget`
/// seconds *and* at least `minimumTries` tries: a busy main actor that
/// delays the checks can't run the budget out in a few tries, and time
/// while another scroll or animation is under way doesn't count at all.
/// Then a few `lateTries`, further apart, in case nothing else moves the
/// list (it scrolls back on its own after any change in its geometry).
///
/// An equal `ScrollPosition` is ignored, so tries cycle through three
/// anchors a hair apart, each different from the one before, and a list
/// that got there on one of them settles back on `.bottom`.
nonisolated struct BottomSettle: Equatable, Sendable {
    static let interval: TimeInterval = 0.03
    static let budget: TimeInterval = 2
    static let minimumTries = 10
    /// Waits before each try once the budget is spent.
    static let lateTries: [TimeInterval] = [0.5, 1, 2]
    /// Anchors the tries cycle through; `1` is `.bottom`.
    static let anchors: [CGFloat] = [0.9999, 1, 0.99995]
    /// The anchor of a scroll to the bottom that SwiftUI must carry out
    /// when its position is `.bottom` already (`MessageListView`'s
    /// `scrollToBottom(anew:)`). Not the first try's, so that try isn't
    /// ignored in turn.
    static let anewAnchor: CGFloat = anchors[2]

    enum Step: Equatable, Sendable {
        /// Check again after `wait`.
        case wait
        /// Scroll to the space after the last row with this anchor (a
        /// `UnitPoint` y), then check again after `wait`.
        case scroll(anchor: CGFloat)
        /// Stop checking; `settleBack` scrolls to it with `.bottom` once more.
        case done(settleBack: Bool)
    }

    /// Whether the tries are stuck past the end of the list: no rows in
    /// view, the space after the last row out of date (`ListEnd`), and the
    /// list where the last try left it, `tries` times running. A scroll to
    /// the space by id then lands at the stack's estimate again; scrolling
    /// back to where the space was last laid out is all that's left
    /// (`MessageListView.settleAtBottom`).
    struct Stuck: Equatable, Sendable {
        static let tries = 2
        private(set) var count = 0
        private var lastMetrics: ScrollMetrics?

        /// Before a try: whether to scroll back to the space's last frame.
        mutating func check(_ metrics: ScrollMetrics?, showsNoRows: Bool, endIsOutOfDate: Bool) -> Bool {
            defer { lastMetrics = metrics }
            guard showsNoRows, endIsOutOfDate, let metrics, metrics == lastMetrics else {
                count = 0
                return false
            }
            count += 1
            return count >= Self.tries
        }
    }

    /// Checking time spent so far, not counting other scrolls.
    private(set) var spent: TimeInterval = 0
    private(set) var tries = 0
    private(set) var lateTriesMade = 0
    /// The anchor of the last scroll: before any try, the first scroll's
    /// (`.bottom`, unless it was `anewAnchor`).
    private(set) var lastAnchor: CGFloat

    init(firstAnchor: CGFloat = 1) {
        lastAnchor = firstAnchor
    }

    private var inBudget: Bool { spent < Self.budget || tries < Self.minimumTries }

    /// How long to wait before the next check.
    var wait: TimeInterval {
        inBudget ? Self.interval : Self.lateTries[min(lateTriesMade, Self.lateTries.count - 1)]
    }

    /// A check, `waited` seconds after the last one.
    mutating func check(waited: TimeInterval, otherScrollUnderWay: Bool, atBottom: Bool) -> Step {
        if atBottom { return .done(settleBack: lastAnchor != 1) }
        if otherScrollUnderWay { return .wait }
        if inBudget {
            spent += max(0, waited)
        } else if lateTriesMade < Self.lateTries.count {
            lateTriesMade += 1
        } else {
            return .done(settleBack: lastAnchor != 1)
        }
        tries += 1
        let anchor = Self.anchors[(tries - 1) % Self.anchors.count]
        lastAnchor = anchor
        return .scroll(anchor: anchor)
    }
}

// MARK: The clip view

/// Whether AppKit shows the list where SwiftUI reports it.
///
/// On the Mac, SwiftUI's `ScrollView` is an `NSScrollView`, and an offset
/// SwiftUI sets doesn't always reach its clip view: one that reaches it
/// before the clip view or the document has its new size is held where
/// AppKit allows. SwiftUI keeps reporting the offset it set, at the bottom,
/// while the clip view shows the list short of it: the newest line stays
/// under the list's bottom edge, under the composer, until something else
/// scrolls it. (`ScrollPinning.mustScrollToBottomAnew` heads off the case
/// seen most, the list getting shorter; this catches any other.)
///
/// So a list following the newest line compares the two once a change has
/// been laid out (`MessageListController.queueClipCheck`), and scrolls to
/// the bottom again when they differ. A scroll makes SwiftUI set the offset
/// anew, which brings the clip view in line. The checks that follow that
/// scroll (`BottomSettle`) note whether it did. A difference a scroll
/// didn't fix isn't one a scroll can fix, so it's left alone rather than
/// scrolled at after every change.
nonisolated struct ClipViewSync: Equatable, Sendable {
    /// More than this between the two is the clip view out of step.
    static let tolerance: CGFloat = 1

    /// The difference last scrolled for, until the two are seen to agree.
    private(set) var resynced: CGFloat?

    static func agree(reportedMinY: CGFloat, clipMinY: CGFloat) -> Bool {
        abs(clipMinY - reportedMinY) <= tolerance
    }

    /// Whether the list must scroll to bring the clip view, at `clipMinY`,
    /// to the offset SwiftUI reports, `reportedMinY`.
    mutating func needsScroll(reportedMinY: CGFloat, clipMinY: CGFloat) -> Bool {
        let difference = clipMinY - reportedMinY
        guard !Self.agree(reportedMinY: reportedMinY, clipMinY: clipMinY) else {
            resynced = nil
            return false
        }
        if let resynced, abs(resynced - difference) <= 0.5 { return false }
        resynced = difference
        return true
    }

    /// Where the two are now, after a scroll: once they agree, the next
    /// difference, whatever it is, is scrolled for again.
    mutating func observe(reportedMinY: CGFloat, clipMinY: CGFloat) {
        if Self.agree(reportedMinY: reportedMinY, clipMinY: clipMinY) { resynced = nil }
    }

    /// `reported` as the clip view at `clipMinY` shows the list: what the
    /// reader sees. The visible rect is moved there, and where the rows end
    /// (`ScrollMetrics.contentEnd`) is judged in it from `end`.
    ///
    /// The report can also be the one out of step. On macOS 26 SwiftUI
    /// reported the list 74 pt short of the bottom while the clip view
    /// showed the bottom, and kept reporting that: a scroll to the bottom
    /// changed nothing, so nothing new was reported. Scrolling by a page
    /// from the reported offset then went a page and 74 pt, and a page
    /// back stopped 74 pt short of where it started.
    static func shown(_ reported: ScrollMetrics, clipMinY: CGFloat, end: ListEnd) -> ScrollMetrics {
        guard !agree(reportedMinY: reported.visibleMinY, clipMinY: clipMinY) else { return reported }
        var shown = reported
        shown.visibleMinY = clipMinY
        shown.visibleMaxY = clipMinY + (reported.visibleMaxY - reported.visibleMinY)
        shown.contentEnd = end.contentEnd(visibleMinY: shown.visibleMinY, visibleMaxY: shown.visibleMaxY)
        return shown
    }
}

// MARK: Line tracking

/// Watches a buffer's lines for what the list must react to: lines that
/// arrived since the last check, and messages the user just sent.
nonisolated struct LineTracker: Sendable {
    /// How far from the end to look for a newly sent message. Local echo
    /// can land a little before the last line when the bouncer's clock runs
    /// ahead (lines are kept in time order).
    static let ownMessageWindow = 64

    struct Change: Equatable, Sendable {
        /// The user sent a message (local echo or echo-message), so the list
        /// returns to the present.
        var sentMessage = false
        /// Conversation lines from others appended at the end.
        var newFromOthers = 0
        /// Lines appended at the end.
        var appended = 0
        /// Lines inserted before the previous last line (history, playback,
        /// or a line with an earlier timestamp).
        var inserted = 0
        /// Mentions of you among the lines appended, live and from others
        /// (`MentionAnnouncement.isAnnounceable`), for VoiceOver to say
        /// with `accessibility.announceMentions`. Usually none.
        var mentions: [ChatLine] = []
    }

    private(set) var lastLineID: UUID?
    private(set) var newestSentID: UUID?
    private(set) var count = 0

    init(lines: [ChatLine]) {
        lastLineID = lines.last?.id
        newestSentID = Self.newestSent(in: lines[...])
        count = lines.count
    }

    /// A live message the user sent (not one replayed from history).
    static func isSent(_ line: ChatLine) -> Bool {
        line.isSelf && !line.isHistory && line.kind.isConversation
    }

    private static func newestSent(in lines: ArraySlice<ChatLine>) -> UUID? {
        lines.last(where: isSent)?.id
    }

    mutating func update(_ lines: [ChatLine]) -> Change {
        var change = Change()
        let previousLast = lastLineID
        let previousCount = count
        lastLineID = lines.last?.id
        count = lines.count

        // New lines usually arrive at the end, so search backwards.
        let appended: ArraySlice<ChatLine>
        if let previousLast {
            if let index = lines.lastIndex(where: { $0.id == previousLast }) {
                appended = lines[(index + 1)...]
            } else {
                appended = []   // rebuilt or trimmed past it: nothing is "new"
            }
        } else {
            appended = lines[...]
        }
        change.appended = appended.count
        change.newFromOthers = appended.reduce(0) { $0 + ($1.kind.isConversation && !$1.isSelf ? 1 : 0) }
        change.mentions = appended.filter(MentionAnnouncement.isAnnounceable)
        change.inserted = max(0, lines.count - previousCount - appended.count)

        if let sent = Self.newestSent(in: lines.suffix(Self.ownMessageWindow)), sent != newestSentID {
            newestSentID = sent
            change.sentMessage = true
        }
        return change
    }
}

/// Cheap identity of a buffer's lines, to notice appends, insertions and
/// trims without comparing arrays.
nonisolated struct LinesSignature: Equatable, Sendable {
    var count: Int
    var firstID: UUID?
    var lastID: UUID?

    init(_ lines: [ChatLine]) {
        count = lines.count
        firstID = lines.first?.id
        lastID = lines.last?.id
    }
}
