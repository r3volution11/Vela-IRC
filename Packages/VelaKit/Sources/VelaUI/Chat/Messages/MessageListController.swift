// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

#if os(macOS)
import AppKit
#else
import UIKit
#endif
import Observation
import SwiftUI
import VelaCore
import VelaFoundation
import VelaIntents
import VelaIRC
import VelaStore
import VelaTheme

/// Per-list state shared by the message list and its rows: caches, the
/// row being flashed, the row selected with the keyboard, expanded
/// membership runs and pending deletions.
/// Scroll bookkeeping that changes on every frame is `@ObservationIgnored`
/// so scrolling never re-evaluates rows.
@Observable
final class MessageListController {
    let buffer: BufferModel
    let session: NetworkSession

    /// Line briefly tinted after jumping to it (reply quote clicks).
    var flashedLineID: UUID?
    /// Membership runs the user expanded, keyed by their first line.
    var expandedRuns: Set<UUID> = []
    /// Hidden messages the reader opened with Show (`HiddenMessageRow`), by
    /// line id. Only hidden rows read it. Kept while the list is.
    var revealedLines: Set<UUID> = []
    /// Message awaiting delete confirmation.
    var pendingDeletion: ChatLine?
    #if os(iOS)
    /// The message open in Select Text (`MessageTextSheet`): text in a
    /// list can't be partly selected on iOS, so it opens there.
    var selectingText: ChatLine?
    #endif
    /// Show the "Jump to Present" pill.
    var showsJumpToPresent = false
    /// Conversation lines that arrived while scrolled away from the bottom.
    var unseenCount = 0
    /// The row picked with the keyboard while the messages have the focus
    /// (`MessageKeyboard`). Read by the list alone, which passes it to that
    /// row and no other (`DisplayItemRow.selection`): moving it runs the
    /// list's body and two rows', never every row's.
    private(set) var selection: RowSelection?

    @ObservationIgnored let displayCache = MessageDisplayCache()
    @ObservationIgnored let textCache = MessageTextCache()
    @ObservationIgnored var flashTask: Task<Void, Never>?

    // MARK: Scroll state

    /// Whether the list follows the newest line. See `ScrollPinning`.
    @ObservationIgnored private(set) var pinning = ScrollPinning()
    /// New lines and sent messages since the last update. Started when the
    /// list appears (`trackLines()`), not in `init`: SwiftUI makes a
    /// controller every time the list's parent runs and keeps only the first.
    @ObservationIgnored var lineTracker: LineTracker?
    /// The row at the top of those at least half in view (`rowsInView`).
    @ObservationIgnored private(set) var topVisibleID: DisplayItemID?
    /// The row at the top as the list's width last held, while the reader
    /// is up the conversation: where it goes back to when the width changes
    /// (`MessageListView.widthChanged`), and on the Mac what the position
    /// holds through the change (`holdPlaceThroughWidthChange`) or a drag
    /// (`dragChanged`).
    @ObservationIgnored var readingRow: DisplayItemID?
    /// The list's width at the last scroll geometry change.
    @ObservationIgnored var listWidth: CGFloat = 0
    /// The row a landing is going to, which measures itself meanwhile
    /// (`MessageListView.correctLanding`). Observed by the list's body, so
    /// that row alone gets its probe.
    var landingRow: DisplayItemID? {
        didSet { if landingRow != oldValue { landingRowFrame = nil } }
    }
    /// `landingRow`'s frame in the list's content, once it's laid out.
    @ObservationIgnored private(set) var landingRowFrame: CGRect?
    /// How far the row was from where it was going when the last landing
    /// that measured it last looked, in points: for tests.
    @ObservationIgnored var landingMiss: CGFloat?
    /// The row the last restyle by the window's size held at the top
    /// (`MessageListView.sizeRestyled`): for tests.
    @ObservationIgnored var restyleKeptRow: DisplayItemID?
    #if os(macOS)
    /// The row the list holds by its id through a drag that resizes it,
    /// up the conversation (`MessageListView.dragChanged`).
    @ObservationIgnored var dragHeldRow: DisplayItemID?
    /// A check that the held row is still at the top is queued
    /// (`MessageListView.checkHeldRow`), and how many times running it put
    /// the row back.
    @ObservationIgnored var heldRowCheckQueued = false
    @ObservationIgnored var heldRowCorrections = 0

    /// Whether a drag holds the row being read (`dragChanged`): on macOS 27
    /// and later. macOS 26 keeps the offset through each change of width,
    /// not the row SwiftUI was told to hold: held, the row slipped from the
    /// top in 29 to 35 of 46 frames of a drag, by up to 2,361 points, each
    /// time put back on the next turn, and a restyle that came on a slipped
    /// frame lost it, 115 to 485 points off. There, a change of width's own
    /// hold (`MessageListView.holdPlaceThroughWidthChange`) holds it, a
    /// restyle puts it back (`keepPlace`), and once the width holds still
    /// its frame puts it back at the top.
    static var holdsRowsThroughDrags: Bool {
        if #available(macOS 27, *) { true } else { false }
    }
    #endif

    /// Whether a drag holds a row (`dragHeldRow`, on the Mac): the scroll
    /// position is the drag's until it's over, and a landing still going
    /// from before it gives way (`MessageListView.stillHolds`,
    /// `correctLanding`, `releaseJumpTarget`). In the macOS 27.0 VM a drag
    /// often began while the last one's settle was still measuring the
    /// same row (7 drags of 32 in `SizeSwitchHostedTests`), and that settle
    /// let the list go to its offset and took the row's probe: the drag no
    /// longer held the row or measured it, and the restyle in it lost the
    /// place.
    var dragHoldsRow: Bool {
        #if os(macOS)
        dragHeldRow != nil
        #else
        false
        #endif
    }

    func landingRowLaidOut(_ row: DisplayItemID, at frame: CGRect) {
        guard row == landingRow else { return }
        landingRowFrame = frame
    }

    /// The landing on `row` is over: its probe goes, unless a drag holds
    /// that row now, whose probe measures it until the drag is over
    /// (`MessageListView.dragChanged`).
    func landingRowLanded(_ row: DisplayItemID) {
        #if os(macOS)
        if dragHeldRow == row { return }
        #endif
        if landingRow == row { landingRow = nil }
    }
    /// Where the space after the last row is (`ListEnd`).
    @ObservationIgnored var end = ListEnd()
    /// Every row laid out, or only those near what's shown
    /// (`ListStackChoice`). Read and updated as the list's body runs.
    @ObservationIgnored private var stack = ListStackChoice()
    /// Short conversations get every row laid out: on macOS 26, where a lazy
    /// stack could freeze (`ListStackChoice`). macOS 27 and later, iPhone and
    /// iPad keep the lazy stack. Tests turn it on elsewhere.
    @ObservationIgnored var laysOutShortConversationsWhole = MessageListController.laysOutShortConversationsWholeHere

    /// macOS 26. CI's Mac runs macOS 27, so it reaches the whole stack only
    /// where a test turns it on: the freeze it prevents is checked on
    /// macOS 26, in a VM, by
    /// `TileWindowTests.aDragGivesVoiceOverTheTilesWhereTheyreDrawn`, and
    /// the stacks changing by `ShortListTests.staysAtTheBottomAsItChangesStacks`.
    static let laysOutShortConversationsWholeHere: Bool = {
        #if os(macOS)
        if #unavailable(macOS 27) { return true }
        #endif
        return false
    }()

    /// The list's stack lays out every row: for a conversation of `rows`
    /// that's short, on macOS 26 (`ListStackChoice`). A new choice makes
    /// the rows anew, so until the new stack's space after the last row
    /// appears, it isn't laid out.
    func laysOutEveryRow(rows: Int) -> Bool {
        if laysOutShortConversationsWhole { stack.update(rows: rows) }
        let whole = laysOutShortConversationsWhole && stack.laysOutEveryRow
        if whole != laysOutEveryRow {
            laysOutEveryRow = whole
            end.disappeared()
        }
        return whole
    }

    /// The stack chosen last (`laysOutEveryRow(rows:)`).
    @ObservationIgnored private(set) var laysOutEveryRow = false
    /// The checks that a scroll to the bottom got there
    /// (`MessageListView.scrollToBottom`).
    @ObservationIgnored var bottomCheck: Task<Void, Never>?
    /// The position a scroll back from past the end left, by offset, until
    /// its checks end at the bottom and hold the end by its id again, if
    /// nothing has moved the list since (`MessageListView.settleAtBottom`).
    @ObservationIgnored var pastEndPosition: ScrollPosition?
    #if os(macOS)
    /// The reader's place, handed to a list made anew, waiting for the
    /// list's first layout (`MessageListView.landOnceLaidOut`).
    @ObservationIgnored var handoverLanding: Task<Void, Never>?
    /// The `NSScrollView` behind the list (`ListScrollViewProbe`), whose
    /// clip view is where the list really is (`ClipViewSync`).
    @ObservationIgnored weak var scrollView: NSScrollView? {
        didSet {
            guard scrollView !== oldValue else { return }
            watchClipHeight()
            // Its scroller stays out of sight during a divider drag.
            if let scrollView { TileDragScrollers.register(scrollView) }
        }
    }
    @ObservationIgnored private var clipFrameObserver: NSObjectProtocol?
    @ObservationIgnored private var clipHeight: CGFloat?
    @ObservationIgnored private var clipBottomCheckQueued = false
    #endif
    @ObservationIgnored private var clipSync = ClipViewSync()
    @ObservationIgnored private var clipCheckQueued = false
    @ObservationIgnored private var endCheckQueued = false
    /// The user is dragging or flinging the list (trackpad or wheel gesture).
    @ObservationIgnored private(set) var isUserScrolling = false
    @ObservationIgnored private var programmaticScrollEnds = Date.distantPast
    /// Counts the programmatic scrolls begun (`beginProgrammaticScroll`): a
    /// handed-over place waiting to land sees from it whether another
    /// began meanwhile.
    @ObservationIgnored private(set) var programmaticScrollGeneration = 0
    @ObservationIgnored private var followQueued = false
    @ObservationIgnored private var followsAnew = false
    /// The list is on screen: between its `onAppear` and `onDisappear`. A
    /// list on its way out, its space after the last row going with it,
    /// doesn't check that space (`queueEndCheck`).
    @ObservationIgnored var isShown = false
    /// What the list's tile lets move and play (`TileMotion`): in a tile
    /// you aren't typing into, with `navigation.animateOtherTiles` off,
    /// nothing moves. Read as the typing line comes and goes and as the
    /// Jump to Present pill shows, never by the list's body
    /// (`MessageListMotionReader`).
    @ObservationIgnored var tileMotion = TileMotion()

    var isPinnedToBottom: Bool { pinning.isPinned }
    var metrics: ScrollMetrics? { pinning.metrics }

    /// `metrics` where the clip view shows the list, which SwiftUI's
    /// reports can fall out of step with (`ClipViewSync.shown`): what the
    /// reader sees, for scrolls they ask for relative to it.
    var shownMetrics: ScrollMetrics? {
        guard let metrics else { return nil }
        guard let clipMinY else { return metrics }
        return ClipViewSync.shown(metrics, clipMinY: clipMinY, end: end)
    }

    /// Where the clip view shows the list. The Mac reads its scroll view;
    /// iOS has none to read yet (pinning on iOS comes with its list).
    var clipMinY: CGFloat? {
        #if os(macOS)
        scrollView?.contentView.bounds.minY
        #else
        nil
        #endif
    }

    var scrollDriver: ScrollPinning.Driver {
        if Date() < programmaticScrollEnds { return .programmatic }
        return isUserScrolling ? .user : .idle
    }

    init(buffer: BufferModel, session: NetworkSession) {
        self.buffer = buffer
        self.session = session
    }

    /// Starts noticing new lines from the ones there now; once.
    func trackLines() {
        if lineTracker == nil { lineTracker = LineTracker(lines: buffer.lines) }
    }

    /// Where the rows end (`ScrollMetrics.contentEnd`) when the space after
    /// the last row was laid out in the visible rect of `metrics`; nil when
    /// it's somewhere else, or nowhere, or that's out of date (`ListEnd`).
    func contentEnd(in metrics: ScrollMetrics) -> CGFloat? {
        end.contentEnd(visibleMinY: metrics.visibleMinY, visibleMaxY: metrics.visibleMaxY)
    }

    /// How the list should follow new scroll geometry.
    enum Follow: Equatable {
        /// Stay where it is.
        case stay
        /// Scroll to the bottom.
        case scroll
        /// Scroll to the bottom although SwiftUI says it's there
        /// (`ScrollPinning.mustScrollToBottomAnew`).
        case scrollAnew
    }

    /// Feeds new scroll geometry to the pinning logic. Says whether the list
    /// should scroll to the bottom.
    func scrollGeometryChanged(_ metrics: ScrollMetrics) -> Follow {
        let previous = pinning.metrics
        let driver = scrollDriver
        let follow = pinning.update(metrics, driver: driver)
        if pinning.mustScrollToBottomAnew(from: previous, to: metrics, driver: driver) { return .scrollAnew }
        return follow ? .scroll : .stay
    }

    /// Runs `scrollToBottom` once on the next main-actor turn, however many
    /// geometry changes ask for it before then, if the list is still pinned
    /// and the reader isn't scrolling. It's told to scroll anew when any of
    /// them asked for that.
    ///
    /// Geometry changes are reported during layout. Scrolling from there
    /// changes the geometry being reported and lays the list out again in
    /// the same pass. While rows are being re-measured (media switching
    /// between full and compact, lazy rows replacing estimates) that can
    /// keep re-requesting layout within one display cycle, which AppKit
    /// treats as a fatal loop. Following on the next turn lets each pass
    /// finish first.
    func queueFollow(_ follow: Follow, _ scrollToBottom: @escaping @MainActor (_ anew: Bool) -> Void) {
        guard follow != .stay else { return }
        if follow == .scrollAnew { followsAnew = true }
        guard !followQueued else { return }
        followQueued = true
        Task { [weak self] in
            guard let self else { return }
            let anew = self.followsAnew
            self.followQueued = false
            self.followsAnew = false
            guard self.isPinnedToBottom else { return }
            guard !self.isUserScrolling else {
                self.holdBackFollow()
                return
            }
            // Got there meanwhile (the space after the last row came into
            // view), unless that's what SwiftUI says and can't be taken at
            // its word.
            if !anew, let metrics = self.metrics, ScrollPinning.isAtBottom(metrics) { return }
            scrollToBottom(anew)
        }
    }

    /// Whether the clip view shows the list where SwiftUI reports it, on
    /// the next main-actor turn (once the change being reported has been
    /// laid out), while the list follows the newest line at the bottom with
    /// nothing else moving it. `scrollToBottom` brings the clip view there
    /// when it doesn't (`ClipViewSync`). Once per turn however many
    /// geometry changes ask; a comparison of two numbers.
    func queueClipCheck(_ scrollToBottom: @escaping @MainActor () -> Void) {
        guard !clipCheckQueued, clipMinY != nil else { return }
        clipCheckQueued = true
        Task { [weak self] in
            guard let self else { return }
            self.clipCheckQueued = false
            guard self.isPinnedToBottom, self.scrollDriver == .idle,
                  let metrics = self.metrics, ScrollPinning.isAtBottom(metrics),
                  let clipMinY = self.clipMinY else { return }
            if self.clipSync.needsScroll(reportedMinY: metrics.visibleMinY, clipMinY: clipMinY) { scrollToBottom() }
        }
    }

    /// The list was just judged by where the space after the last row was
    /// last laid out, with the stack not holding that space (`ListEnd`). If
    /// it still doesn't on the next main-actor turn, with that frame still
    /// in view, the frame is out of date, and `endIsOutOfDate` judges the
    /// position again without it. Once per turn however many changes ask;
    /// never while the space is laid out, as it is at the bottom.
    func queueEndCheck(_ endIsOutOfDate: @escaping @MainActor () -> Void) {
        guard !endCheckQueued, !end.isLaidOut, !end.isOutOfDate else { return }
        endCheckQueued = true
        Task { [weak self] in
            guard let self else { return }
            self.endCheckQueued = false
            guard self.isShown, !self.end.isLaidOut, let metrics = self.metrics,
                  self.contentEnd(in: metrics) != nil else { return }
            self.end.markOutOfDate()
            endIsOutOfDate()
        }
    }

    /// Notes, during the checks after a scroll to the bottom, whether the
    /// clip view shows the list where SwiftUI reports it
    /// (`ClipViewSync.observe(reportedMinY:clipMinY:)`).
    func noteClipView() {
        guard let metrics, let clipMinY else { return }
        clipSync.observe(reportedMinY: metrics.visibleMinY, clipMinY: clipMinY)
    }

    isolated deinit {
        #if os(macOS)
        if let clipFrameObserver { NotificationCenter.default.removeObserver(clipFrameObserver) }
        #endif
    }

    // MARK: The clip view getting shorter

    #if os(macOS)
    /// Watches the clip view's height, for `clipGotShorter()`.
    private func watchClipHeight() {
        if let clipFrameObserver { NotificationCenter.default.removeObserver(clipFrameObserver) }
        clipFrameObserver = nil
        clipHeight = nil
        guard let clip = scrollView?.contentView else { return }
        clipHeight = clip.bounds.height
        clip.postsFrameChangedNotifications = true
        clipFrameObserver = NotificationCenter.default.addObserver(
            forName: NSView.frameDidChangeNotification, object: clip, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.clipFrameChanged() }
        }
    }

    private func clipFrameChanged() {
        guard let clip = scrollView?.contentView else { return }
        let height = clip.bounds.height
        defer { clipHeight = height }
        guard let clipHeight, height < clipHeight - 0.5 else { return }
        clipGotShorter()
    }

    /// The list got shorter while following the newest line: once that's
    /// laid out (on the next turn), makes sure the scroll view really shows
    /// the bottom, scrolling it there itself if it doesn't.
    ///
    /// Normally SwiftUI reports the shorter list and the pinning logic takes
    /// it from there (`ScrollPinning.mustScrollToBottomAnew`). On macOS 27.0
    /// it can miss the change: showing the channel title bar again took 65 pt
    /// from the list, SwiftUI kept reporting the old height, judged the list
    /// at the bottom and never scrolled, and the newest line sat under the
    /// bottom edge. So the clip view's own geometry decides here. One
    /// comparison per height change; nothing per frame.
    private func clipGotShorter() {
        guard !clipBottomCheckQueued else { return }
        clipBottomCheckQueued = true
        Task { [weak self] in
            guard let self else { return }
            self.clipBottomCheckQueued = false
            guard self.isPinnedToBottom, self.scrollDriver == .idle,
                  let scrollView = self.scrollView, let document = scrollView.documentView else { return }
            let clip = scrollView.contentView
            let visible = clip.bounds
            let shortOfBottom = document.isFlipped ? document.frame.height - visible.maxY : visible.minY
            guard shortOfBottom > ClipViewSync.tolerance else { return }
            let bottomY = document.isFlipped ? max(0, document.frame.height - visible.height) : 0
            clip.scroll(to: NSPoint(x: visible.minX, y: bottomY))
            scrollView.reflectScrolledClipView(clip)
        }
    }
    #endif

    /// The list should follow the newest line while the reader scrolls: it
    /// does when the gesture ends, if the reader stayed at the bottom.
    func holdBackFollow() {
        pinning.holdBackFollow()
    }

    /// Tracks scroll gestures; when one ends, a reader who stopped near the
    /// bottom follows it again, and the row under the pointer shows its
    /// hover state. Returns true when the list should scroll to the bottom:
    /// it followed the newest line through the gesture, and something held
    /// back for it (new lines, a sent message) left it short.
    func scrollPhaseChanged(isUserScrolling scrolling: Bool) -> Bool {
        let ended = isUserScrolling && !scrolling
        isUserScrolling = scrolling
        #if os(macOS)
        if scrolling { TileDragScrollers.userScrolls() }
        #endif
        guard ended else { return false }
        let follow = pinning.gestureEnded()
        if let pending = pendingHover {
            pendingHover = nil
            pending.apply(true)
        }
        return follow
    }

    // MARK: Hover

    /// A row the pointer came onto during a scroll; it shows its hover
    /// state once the scroll ends.
    @ObservationIgnored private var pendingHover: (row: UUID, apply: (Bool) -> Void)?

    /// Passes a row's hover change on to `apply`, except while the reader
    /// scrolls: rows passing under the pointer would each run again and
    /// fade their toolbar in and out. Only the last row entered then is
    /// remembered, for when the scroll ends; leaving a row always applies.
    ///
    /// While a divider between tiles is dragged, and until the pointer
    /// moves after, nothing shows (`HoverHold`).
    func hoverChanged(_ hovering: Bool, row: UUID, apply: @escaping (Bool) -> Void) {
        if HoverHold.shared.hovered(hovering, id: row, apply: apply) { return }
        if hovering, isUserScrolling {
            pendingHover = (row, apply)
            return
        }
        if pendingHover?.row == row { pendingHover = nil }
        apply(hovering)
    }

    func pin() {
        pinning.pin()
    }

    func unpin() {
        pinning.unpin()
    }

    /// See `ScrollPinning.holdPlace()`.
    func holdPlace() {
        pinning.holdPlace()
    }

    /// Whether the list is holding the reader's place through a change of
    /// width (`ScrollPinning.holdsPlace`).
    var holdsPlace: Bool { pinning.holdsPlace }

    /// See `ScrollPinning.widthSettled()`.
    func widthSettled() -> Bool {
        pinning.widthSettled()
    }

    /// Marks a programmatic scroll as running for `seconds`: geometry
    /// changes meanwhile don't pin or unpin. Afterwards the pinned state is
    /// re-derived from where the list landed (`ScrollPinning.settle`) and
    /// `completion` is told whether it should still scroll to the bottom.
    /// `holdsPlace`: it's the reader's own place being put back
    /// (`ScrollPinning.holdPlace()`); any other scroll lets that go.
    func beginProgrammaticScroll(
        for seconds: TimeInterval = 0.6,
        followsNearBottom: Bool = true,
        holdsPlace: Bool = false,
        completion: @escaping (Bool) -> Void
    ) {
        if !holdsPlace { pinning.releasePlace() }
        programmaticScrollEnds = Date().addingTimeInterval(seconds)
        programmaticScrollGeneration &+= 1
        let generation = programmaticScrollGeneration
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard let self, generation == self.programmaticScrollGeneration else { return }
            let follow = self.pinning.settle(followsNearBottom: followsNearBottom)
            #if os(macOS)
            // The row it left at the top, for a change of width
            // (`MessageListView.holdPlaceThroughWidthChange`): after Page Up,
            // say, nothing else may move the list to note it by.
            if !self.pinning.holdsPlace { self.readingRow = self.pinning.isPinned ? nil : self.topVisibleID }
            #endif
            completion(follow)
        }
    }

    /// Bottom-anchors size changes while older history is inserted above.
    private(set) var holdsAnchorForHistory = false

    func setHoldsAnchorForHistory(_ holds: Bool) {
        if holdsAnchorForHistory != holds { holdsAnchorForHistory = holds }
    }

    // MARK: Actions shared by the hover toolbar, context menu and accessibility

    var canReact: Bool { session.supportsReactions && buffer.kind != .server }

    func canReact(to line: ChatLine) -> Bool { canReact && line.msgid != nil && !line.isRedacted }

    /// Any message with a sender, outside the server console. With IRCv3
    /// replies it's a real reply; without them (Libera.Chat, most
    /// bouncers), or for a message without an id, it's the usual IRC way:
    /// "nick: " in the message box (`reply(to:uiState:)`).
    func canReply(to line: ChatLine) -> Bool {
        guard buffer.kind != .server else { return false }
        return repliesWithTags(to: line) || line.nick?.isEmpty == false
    }

    private func repliesWithTags(to line: ChatLine) -> Bool {
        session.supportsReplies && line.msgid != nil && !line.isRedacted
    }

    func canDelete(_ line: ChatLine) -> Bool {
        line.isSelf && line.msgid != nil && session.supportsRedaction && !line.isRedacted
    }

    /// Adds `emoji` (from a picker); does nothing if we already reacted with it.
    func addReaction(_ emoji: String, to line: ChatLine) {
        EmojiRecents.record(emoji)
        let existing = buffer.reactions(for: line.msgid).first { $0.emoji == emoji }
        guard existing?.includesSelf != true else { return }
        session.toggleReaction(emoji, on: line, in: buffer)
    }

    func toggleReaction(_ emoji: String, on line: ChatLine) {
        EmojiRecents.record(emoji)
        session.toggleReaction(emoji, on: line, in: buffer)
    }

    /// Reply, with the keyboard going to the message box of `tile`, the
    /// list's (nil outside tiles): not the active tile's, which VoiceOver's
    /// Reply in another tile would type into.
    func reply(to line: ChatLine, uiState: UIState, tile: TileID?) {
        if !repliesWithTags(to: line), let nick = line.nick, !nick.isEmpty {
            // As Mention does: "nick: " to start a message, the nick after text.
            uiState.mentionRequest = MentionRequest(bufferID: buffer.id, nick: nick)
            return
        }
        uiState.replyTargets[buffer.id] = line
        uiState.focusInput(forTyping: true, tile: tile)
    }

    func copyText(of line: ChatLine) {
        let text = IRCFormatting.strip(line.text)
        let copied: String
        switch line.kind {
        case .action: copied = "* \(line.nick ?? "") \(text)"
        default: copied = text
        }
        copyToPasteboard(copied)
    }

    func copyToPasteboard(_ string: String) {
        #if os(macOS)
        pasteboard.clearContents()
        pasteboard.setString(string, forType: .string)
        #else
        pasteboard.string = string
        #endif
    }

    /// Where Copy Text, Copy Link and Copy Nick copy to (tests stand in a
    /// pasteboard of their own).
    #if os(macOS)
    @ObservationIgnored var pasteboard = NSPasteboard.general
    #else
    @ObservationIgnored var pasteboard = UIPasteboard.general
    #endif

    func message(_ nick: String) {
        session.submit("/query \(nick)", in: buffer)
    }

    func whois(_ nick: String) {
        session.submit("/whois \(nick)", in: buffer)
    }

    func confirmDelete(_ line: ChatLine) {
        pendingDeletion = line
    }

    func delete(_ line: ChatLine) {
        session.redact(line, in: buffer)
        pendingDeletion = nil
    }

    func flash(_ lineID: UUID, reduceMotion: Bool) {
        flashTask?.cancel()
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.15)) { flashedLineID = lineID }
        flashTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1.4))
            guard !Task.isCancelled, let self else { return }
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.6)) { self.flashedLineID = nil }
        }
    }

    func toggleRun(_ id: UUID) {
        if expandedRuns.contains(id) { expandedRuns.remove(id) } else { expandedRuns.insert(id) }
    }

    // MARK: Keyboard selection

    /// Rows at least half in view, top to bottom, with `.end` while the
    /// space after the last row is (`onScrollTargetVisibilityChange`).
    @ObservationIgnored private(set) var visibleIDs: [DisplayItemID] = []
    /// Where `topVisibleID` is in the rows, to find it near next time.
    @ObservationIgnored private var topVisibleIndex: Int?

    /// SwiftUI's report of the rows in view: put in the rows' order, as it
    /// comes in none (`DisplayItems.inOrder`). A report with no rows in it,
    /// as transient layouts give, keeps the last rows.
    func rowsInView(_ visible: [DisplayItemID]) {
        guard let (ids, top) = displayCache.items.inOrder(visible, near: topVisibleIndex) else { return }
        topVisibleIndex = top
        topVisibleID = ids.first
        visibleIDs = ids
        // Nearing rows that kept an old style: they take the new one.
        if styleHold.held != nil, let shown = shownRows(in: displayCache.items),
           styleHold.thaw(shown: shown, items: displayCache.items) {
            styleHoldRevision &+= 1
        }
    }

    /// A landing found `row`'s own frame at the top of the view
    /// (`MessageListView.correctLanding`): it's the row at the top, whatever
    /// SwiftUI last reported. The rows above it leave the rows in view.
    ///
    /// SwiftUI's report can be of a layout that passed: in the last frame of
    /// a live resize, it reported the rows in view as the list was laid out
    /// at the new width, before it went back to the row it held, and sent
    /// nothing once it was there. The row above was taken for the one at
    /// the top, and then for the row being read (`readingRow`), as soon as
    /// the settle let the place go: the next resize held that row, and the
    /// one the reader had been reading ended up a row lower (issue #191).
    func rowLandedAtTop(_ row: DisplayItemID) {
        guard topVisibleID != row else { return }
        let fromRow = visibleIDs.drop { $0 != row }
        rowsInView(fromRow.isEmpty ? [row] : Array(fromRow))
    }

    // MARK: A new style, near the reader first

    /// The rows far from those in view that keep the style they were laid
    /// out in after a new one (`StyleHold`).
    @ObservationIgnored private(set) var styleHold = StyleHold()
    /// Changes as rows that kept an old style take the new one: the list
    /// runs again to pass it to them.
    private(set) var styleHoldRevision = 0

    /// The list's body lays out `style`: a new one goes to the rows near
    /// those in view, and the rest keep theirs until the reader comes near.
    /// Every row takes it when the list lays out every row (a short
    /// conversation on macOS 26) or doesn't know the rows in view.
    func listStyle(_ style: ChatStyle, items: DisplayItems, laysOutEveryRow: Bool) {
        styleHold.list(style, items: items, shown: laysOutEveryRow || showsNoRows ? nil : shownRows(in: items))
    }

    /// Before a jump to `id` (nil: the newest line): the rows around it
    /// take the list's style, so it lands among rows laid out in it.
    func thawStyle(around id: DisplayItemID?) {
        guard styleHold.held != nil else { return }
        let items = displayCache.items
        let index = id.map { id in items.firstIndex { $0.id == id } } ?? items.indices.last
        guard let index else { return }
        let shown = max(1, visibleIDs.count { $0 != .end })
        if styleHold.thaw(around: index, in: items, shown: shown) { styleHoldRevision &+= 1 }
    }

    /// Where the rows in view are in `items`.
    private func shownRows(in items: DisplayItems) -> Range<Int>? {
        guard let top = topVisibleID else { return nil }
        let count = visibleIDs.count { $0 != .end }
        guard count > 0 else { return nil }
        let start: Int? = if let hint = topVisibleIndex, items.indices.contains(hint), items[hint].id == top {
            hint
        } else {
            items.firstIndex { $0.id == top }
        }
        guard let start else { return nil }
        return start ..< min(items.endIndex, start + count)
    }

    /// SwiftUI's latest report shows no rows in view (`visibleIDs` keeps the
    /// last rows seen instead).
    @ObservationIgnored var showsNoRows = false
    /// The view that has the focus while the messages do.
    @ObservationIgnored weak var keyView: MessageKeyView?
    /// The messages were asked for the focus before their view was in a
    /// window.
    @ObservationIgnored private var keyFocusPending = false
    /// Where the selection was found in the items last time.
    @ObservationIgnored private var selectionIndex: Int?
    /// The selected row's anchors (`SelectedRowAnchor`), newest last, and
    /// which row each was made for. More than one while a row is swapped
    /// for another with the same id (a hidden message opened): the outgoing
    /// row's anchor can check in after the new one's, then leave the window.
    @ObservationIgnored private var anchors: [RowAnchor] = []

    private final class RowAnchor {
        weak var view: PlatformView?
        let id: DisplayItemID
        init(view: PlatformView, id: DisplayItemID) {
            self.view = view
            self.id = id
        }
    }
    #if os(macOS)

    /// Opens a menu shown from the keyboard at a point in a view. Tests
    /// stand in their own: a real menu opens on screen and runs its own
    /// event loop.
    @ObservationIgnored var menuPresenter: (NSMenu, NSPoint, NSView) -> Void = { menu, point, view in
        _ = menu.popUp(positioning: nil, at: point, in: view)
    }
    #endif
    /// Opens a link chosen from the keyboard; nil opens it as a click does.
    /// (Tests stand in their own.)
    @ObservationIgnored var linkOpener: ((URL) -> Void)?
    /// A key with nothing to do (tests keep quiet).
    @ObservationIgnored var beep: () -> Void = { Beep.play() }

    /// Selects the row `id` (nil: none), found at `index` in the items.
    func select(_ id: DisplayItemID?, index: Int? = nil) {
        selectionIndex = index
        guard selection?.id != id else { return }
        selection = id.map { RowSelection(id: $0) }
    }

    /// The selected row and where it is, while it's still in the list.
    var selectedItem: (item: DisplayItem, index: Int)? {
        guard let id = selection?.id else { return nil }
        let items = displayCache.items
        guard let index = MessageSelection.index(of: id, in: items, hint: selectionIndex) else { return nil }
        selectionIndex = index
        return (items[index], index)
    }

    /// Opens the selected row's reaction picker (E), as its hover
    /// toolbar's button does.
    func requestReactionPicker() {
        selection?.pickerRequest &+= 1
    }

    /// A selected row's anchor checking in. The row the selection just left
    /// can still be updated once more before its anchor goes, so only the
    /// selected row's counts.
    func setSelectedRowView(_ view: PlatformView, for id: DisplayItemID) {
        guard id == selection?.id else { return }
        anchors.removeAll { $0.view == nil || $0.view === view || $0.id != id }
        anchors.append(RowAnchor(view: view, id: id))
    }

    /// The selected row's anchor, once that row is laid out: the newest
    /// one still in a window.
    var selectedRowView: PlatformView? {
        guard let id = selection?.id else { return nil }
        return anchors.last { $0.id == id && $0.view?.window != nil }?.view
    }

    #if os(macOS)

    /// How far the list must scroll to show the selected row whole: down
    /// when positive, up when negative, 0 when it's all in view; to its top
    /// for a row taller than the list. Nil until the row is laid out. Where
    /// the clip view shows the list, not where SwiftUI reports it
    /// (`ClipViewSync`).
    func selectedRowScrollDistance() -> CGFloat? {
        guard let row = selectedRowView, let clip = scrollView?.contentView else { return nil }
        let rowRect = row.convert(row.bounds, to: nil)
        let visible = clip.convert(clip.bounds, to: nil)
        // In the window's coordinates, y grows upward: the row's top is
        // its maxY.
        if rowRect.maxY > visible.maxY + 0.5 || rowRect.height > visible.height {
            return visible.maxY - rowRect.maxY
        }
        if rowRect.minY < visible.minY - 0.5 { return visible.minY - rowRect.minY }
        return 0
    }
    #else
    /// How far the list must scroll to show the selected row whole: down
    /// when positive, up when negative, 0 when it's all in view; to its top
    /// for a row taller than the list. Nil until the row is laid out. The
    /// list's part not under its bars (`adjustedContentInset`) is what
    /// counts as in view.
    func selectedRowScrollDistance() -> CGFloat? {
        guard let row = selectedRowView else { return nil }
        var ancestor = row.superview
        while let view = ancestor, !(view is UIScrollView) || view is UITextView { ancestor = view.superview }
        guard let list = ancestor as? UIScrollView else { return nil }
        let rowRect = row.convert(row.bounds, to: nil)
        let visible = list.convert(list.bounds.inset(by: list.adjustedContentInset), to: nil)
        // In the window's coordinates, y grows downward.
        if rowRect.minY < visible.minY - 0.5 || rowRect.height > visible.height {
            return rowRect.minY - visible.minY
        }
        if rowRect.maxY > visible.maxY + 0.5 { return rowRect.maxY - visible.maxY }
        return 0
    }
    #endif

    /// Gives the messages the focus, now or once their view is in a window.
    func requestKeyFocus() {
        if let keyView, keyView.window != nil {
            keyView.takeFocus()
        } else {
            keyFocusPending = true
        }
    }

    /// Whether the messages were asked for the focus before they could
    /// take it; asks once.
    func takePendingKeyFocus() -> Bool {
        defer { keyFocusPending = false }
        return keyFocusPending
    }

    /// Opens a link chosen from the keyboard as clicking it would: channel
    /// links in Vela, the rest in the browser.
    func openLink(_ url: URL, app: AppModel) {
        if let linkOpener {
            linkOpener(url)
        } else if !openInVela(url, app: app) {
            Platform.open(url)
        }
    }

    // MARK: Text

    /// Bumped whenever all message text renders differently (our nick, the
    /// theme, fonts, formatting), or someone who has spoken here got
    /// another nick color. Rows skip updates while their item is
    /// unchanged, so it's part of what they compare (`DisplayItemRow`).
    @ObservationIgnored private(set) var textGeneration = 0
    @ObservationIgnored private var textInputs: (palette: MessageTextPalette, options: MessageTextOptions)?

    /// Points `textCache` at the current palette and options and catches up
    /// with who came and went (`nickChangeCount`, the buffer's
    /// `BufferModel.nickChangeCount`, read by the list so it updates when
    /// that changes); returns the text generation. Cheap when nothing
    /// changed.
    @discardableResult
    func prepareText(palette: MessageTextPalette, options: MessageTextOptions, nickChangeCount: Int = 0) -> Int {
        let geometry = palette.nickGeometry
        let usesShades = palette.usesNickShades
        textCache.prepare(palette: palette, options: options, nicks: options.colorsNicks ? { [unowned self] word, folded in
            self.nickColorChoice(word: word, folded: folded, geometry: geometry, usesShades: usesShades)
        } : nil)
        if let textInputs, textInputs.options == options, textInputs.palette == palette {
            catchUpWithNickChanges(nickChangeCount, colorsNicks: options.colorsNicks, palette: palette)
            return textGeneration
        }
        if textInputs != nil { textGeneration &+= 1 }
        textInputs = (palette, options)
        // Everything renders anew, so earlier nick changes are covered.
        nickChangesSeen = nickChangeCount
        clashRanksSeen = usesShades ? buffer.nickClashRanks(palette: geometry) : [:]
        textStamps.removeAll()
        return textGeneration
    }

    // MARK: Nicks in message text

    // Messages color the nicks of the people here (`chat.colorNicksInText`).
    // Who's here changes all the time in a busy channel, and re-rendering
    // every row on each join would cost the most where it's felt most, so:
    //
    // - Rendering looks each nick-like word up in the members, a hash
    //   lookup by case-folded nick (`nickColorIndex(word:folded:geometry:)`),
    //   and notes the keys of the words it looked up in the rendering
    //   (`RenderedText.nickKeys`).
    // - The buffer counts and logs the nicks that came or went
    //   (`BufferModel.nickChanges(since:)`). The list reads
    //   the count. SwiftUI updates it at most once per runloop turn,
    //   however many changes came in that turn, so a burst is caught up
    //   with once (and NAMES on joining is a single change: the members
    //   are replaced at once).
    // - Here, once per list update, the cache drops only the renderings
    //   with one of those nicks, and their lines get a new stamp
    //   (`textStamp(for:)`), so only those rows run again. Rows off screen
    //   render when they scroll in, as before. Nothing else is touched:
    //   a join of someone nobody mentioned costs a scan of the cache's keys.
    // - A burst too big to sort out (a netsplit, a fresh NAMES, a
    //   reconnect) drops everything once, like a theme switch.
    // - With shades for people sharing a color (`chat.nickColorSource`),
    //   a join or part can move someone already here onto or off a shade
    //   (`BufferModel.nickClashRank(for:palette:)`): the renderings
    //   mentioning them are dropped too, and every row runs again once (a
    //   new text generation) for their own lines' nicks and avatars.

    /// `buffer.nickChangeCount` when the cache last caught up.
    @ObservationIgnored private var nickChangesSeen = 0
    /// Lines whose rendering was dropped for a nick change, by when.
    @ObservationIgnored private var textStamps: [UUID: Int] = [:]
    @ObservationIgnored private var textStampCount = 0
    /// Members' clash ranks when the rows last caught up, with shades on.
    @ObservationIgnored private var clashRanksSeen: [String: Int] = [:]
    /// More changed nicks than this at once start over instead.
    private static let nickChangesSortedOut = 64

    /// Changes with every new stamp. The list's rows read it, so SwiftUI
    /// looks at them again when only stamps changed (it otherwise keeps
    /// the rows of a list whose items and inputs are the same); only the
    /// stamped ones then run (`DisplayItemRow` is equatable).
    var textStampRevision: Int { textStampCount }

    /// For a row: changes when its line's text has to render again for a
    /// nick change or Find in Conversation's highlights (`DisplayItemRow`).
    /// 0 for nearly every row.
    func textStamp(for item: DisplayItem) -> Int {
        guard !textStamps.isEmpty, case .line(let lineItem) = item else { return 0 }
        return textStamps[lineItem.line.id] ?? 0
    }

    private func catchUpWithNickChanges(_ count: Int, colorsNicks: Bool, palette: MessageTextPalette) {
        guard count != nickChangesSeen else { return }
        let seen = nickChangesSeen
        nickChangesSeen = count
        guard colorsNicks else { return }
        let caseMapping = session.isupport.caseMapping
        guard var nicks = buffer.nickChanges(since: seen), nicks.count <= Self.nickChangesSortedOut else {
            if palette.usesNickShades { clashRanksSeen = buffer.nickClashRanks(palette: palette.nickGeometry) }
            textCache.removeAll()
            textStamps.removeAll()
            textGeneration &+= 1
            return
        }
        if palette.usesNickShades {
            // Someone who was here and moved onto or off a shade.
            let ranks = buffer.nickClashRanks(palette: palette.nickGeometry)
            let moved = ranks.compactMap { key, rank in clashRanksSeen[key].flatMap { $0 != rank ? key : nil } }
            clashRanksSeen = ranks
            if !moved.isEmpty {
                nicks += moved
                textGeneration &+= 1
            }
        }
        let dropped = textCache.invalidate(nickKeys: Set(nicks.map { MessageTextRenderer.nickKey(caseMapping.fold($0)) }))
        guard !dropped.isEmpty else { return }
        textStampCount &+= 1
        for id in dropped { textStamps[id] = textStampCount }
        if textStamps.count > textCache.capacity {
            // Stamps outlive renderings; when they pile up, one full pass.
            textStamps.removeAll()
            textGeneration &+= 1
        }
    }

    // MARK: Senders in the custom layout

    // The custom layout's `{mode}` and `{account}` show a message's
    // sender as they were when it came: the status they had in this
    // channel (`ChatLine.senderStatus`) and the account it came with
    // (`ChatLine.account`), as irssi, WeeChat and HexChat do. A line that
    // recorded neither (history a bouncer brought, lines saved before 2.6,
    // lines from before NAMES) shows what's known of them now.
    //
    // - A row reads what its line recorded, and looks its sender up in the
    //   members by case-folded nick (`sender(of:)`) only for what it
    //   didn't: one hash lookup, observing nothing, and only while the
    //   format shows either field.
    // - The buffer counts and logs whose modes, account or presence
    //   changed (`BufferModel.memberStatusChanges(since:)`); the list reads
    //   the count only while the format shows either field.
    // - Here, once per list update, those people's lines that show what's
    //   known of them now get a new stamp (`textStamp(for:)`), so only
    //   their rows run again. A line with a status of its own (and an
    //   account, while the format shows one) never does. After a burst too
    //   big to sort out (a NAMES reply, leaving the channel), every such
    //   line is stamped. The renderings of the messages themselves are
    //   untouched.

    /// What a row's sender is looked up with, while the custom layout's
    /// format shows `{mode}` or `{account}`.
    struct SenderLookup: Equatable {
        var showsMode: Bool
        var showsAccount: Bool
        var caseMapping: CaseMapping
        /// Mode letters by prefix symbol (`@` → `o`), for VoiceOver's rank.
        var modes: [Character: Character]
        /// Yours, for your own lines without an account tag.
        var selfAccount: String?

        /// Whether `line`'s row shows something of its sender as the
        /// members have it now, which changes with them: a status it didn't
        /// record, or an account it didn't come with.
        func showsMembersNow(for line: ChatLine) -> Bool {
            (showsMode && line.senderStatus == nil) || (showsAccount && line.account == nil)
        }
    }

    /// Kept current by the list (`prepareSenders(_:statusCount:)`), so rows
    /// read neither the session nor the members' observed storage.
    @ObservationIgnored private var senderLookup: SenderLookup?
    /// `buffer.memberStatusCount` when the rows last caught up.
    @ObservationIgnored private var memberStatusSeen = 0

    /// Points the rows' sender lookups at `lookup` (nil: the format shows
    /// neither field) and runs again the rows of the people whose status
    /// changed since the last update (`statusCount`, the buffer's
    /// `BufferModel.memberStatusCount`, read by the list).
    func prepareSenders(_ lookup: SenderLookup?, statusCount: Int) {
        let previous = senderLookup
        senderLookup = lookup
        guard let lookup else { return }
        guard previous == lookup else {
            // Shown anew (with the format, which runs every row anyway), or
            // looked up differently: another case mapping, other prefixes,
            // your account. Every row runs again with it.
            memberStatusSeen = statusCount
            if previous != nil { textGeneration &+= 1 }
            return
        }
        guard statusCount != memberStatusSeen else { return }
        let seen = memberStatusSeen
        memberStatusSeen = statusCount
        // Whose status changed; nil when anyone's may have.
        let keys = buffer.memberStatusChanges(since: seen).flatMap { nicks in
            nicks.count <= Self.nickChangesSortedOut ? Set(nicks.map(lookup.caseMapping.fold)) : nil
        }
        var changed: [UUID] = []
        for line in buffer.lines where line.kind.isConversation && lookup.showsMembersNow(for: line) {
            guard let keys else {
                changed.append(line.id)
                continue
            }
            if let nick = line.nick, keys.contains(lookup.caseMapping.fold(nick)) { changed.append(line.id) }
        }
        guard !changed.isEmpty else { return }
        textStampCount &+= 1
        for id in changed { textStamps[id] = textStampCount }
        if textStamps.count > textCache.capacity {
            textStamps.removeAll()
            textGeneration &+= 1
        }
    }

    /// What the custom layout's `{mode}` and `{account}` show of `line`'s
    /// sender: their highest status in this channel when it came
    /// (`ChatLine.senderStatus`), else theirs now, and the account the line
    /// came with (its `account` tag), else the one Vela knows they're
    /// logged in to (`extended-join`, `account-notify`; in a private
    /// conversation, from a channel you share). VoiceOver's rank is the
    /// status shown. Nothing when the format shows neither. The members
    /// are looked up, by case-folded nick, only for what the line didn't
    /// record: never a search.
    func sender(of line: ChatLine) -> MessageSender {
        guard let lookup = senderLookup, line.kind.isConversation, let nick = line.nick, !nick.isEmpty else { return .unknown }
        let member = buffer.kind == .channel && lookup.showsMembersNow(for: line)
            ? buffer.member(foldedNick: lookup.caseMapping.fold(nick)) : nil
        var sender = MessageSender()
        if lookup.showsMode {
            let symbol: Character? = if let recorded = line.senderStatus { recorded.first } else { member?.topPrefix }
            if let symbol {
                sender.mode = String(symbol)
                sender.rank = MemberGroup.rankName(mode: lookup.modes[symbol] ?? symbol, symbol: symbol)
            }
        }
        if lookup.showsAccount {
            sender.account = line.account ?? member?.account ?? (line.isSelf ? lookup.selfAccount : nil)
                ?? (buffer.kind == .query ? session.knownAccount(forFoldedNick: lookup.caseMapping.fold(nick)) : nil)
        }
        return sender
    }

    // MARK: Find in Conversation

    /// What Find in Conversation highlights now (`applyFind`).
    @ObservationIgnored private var findHighlight: ConversationFindHighlight?
    /// The current match's line: its row's text carries an anchor
    /// (`FindMatchAnchor`), read by `findMatchScrollDistance(for:)`.
    var findCurrentLineID: UUID? { findHighlight?.current?.line }
    @ObservationIgnored private weak var findMatchView: PlatformView?
    @ObservationIgnored private var findMatchViewLine: UUID?

    /// The current match's text, laid out (`FindMatchAnchor`).
    func setFindMatchView(_ view: PlatformView, line: UUID) {
        guard line == findCurrentLineID else { return }
        findMatchView = view
        findMatchViewLine = line
    }

    /// How far the list must scroll to bring the current match's text to
    /// its middle (its top, for text taller than the list): down when
    /// positive, up when negative, 0 when it's all in view. Nil until that
    /// text is laid out.
    func findMatchScrollDistance(for line: UUID) -> CGFloat? {
        guard findMatchViewLine == line, let view = findMatchView, view.window != nil else { return nil }
        let text = view.convert(view.bounds, to: nil)
        #if os(macOS)
        guard let clip = scrollView?.contentView else { return nil }
        let visible = clip.convert(clip.bounds, to: nil)
        // In the window's coordinates, y grows upward.
        if text.minY >= visible.minY - 0.5, text.maxY <= visible.maxY + 0.5 { return 0 }
        return text.height > visible.height ? visible.maxY - text.maxY : visible.midY - text.midY
        #else
        var ancestor = view.superview
        while let candidate = ancestor, !(candidate is UIScrollView) || candidate is UITextView { ancestor = candidate.superview }
        guard let list = ancestor as? UIScrollView else { return nil }
        let visible = list.convert(list.bounds.inset(by: list.adjustedContentInset), to: nil)
        // In the window's coordinates, y grows downward.
        if text.minY >= visible.minY - 0.5, text.maxY <= visible.maxY + 0.5 { return 0 }
        return text.height > visible.height ? text.minY - visible.minY : text.midY - visible.midY
        #endif
    }

    /// Find in Conversation's highlights, as the list's body reads them:
    /// the lines whose highlights changed get a new stamp, so only their
    /// rows run again (`textStamp(for:)`); every other row compares equal.
    /// Cheap when nothing changed.
    func applyFind(_ highlight: ConversationFindHighlight?) {
        guard highlight != findHighlight else { return }
        findHighlight = highlight
        let changed = textCache.setFind(highlight)
        guard !changed.isEmpty else { return }
        textStampCount &+= 1
        for id in changed { textStamps[id] = textStampCount }
        if textStamps.count > textCache.capacity {
            // Words in nearly every line: one full pass instead.
            textStamps.removeAll()
            textGeneration &+= 1
        }
    }

    /// The lines Find in Conversation looks in, oldest first: what people
    /// said as the conversation shows it, not hidden, not deleted. Their
    /// text still has its formatting codes (`ConversationFindMatching`
    /// takes them out, off the main actor).
    func findableLines() -> [ConversationFindLine] {
        displayCache.items.compactMap { item in
            guard case .line(let lineItem) = item, !lineItem.isHidden else { return nil }
            let line = lineItem.line
            guard line.kind.isConversation, !line.isRedacted else { return nil }
            return ConversationFindLine(id: line.id, text: line.text, nick: line.nick)
        }
    }

    /// The color of `word` in this buffer's text when it's someone here: a
    /// channel member, or the person a conversation is with; nil for any
    /// other word. The same color their messages and the member list show
    /// (`ResolvedTheme.nickColor(for:in:)`). Runs inside row bodies, so it
    /// reads nothing observed.
    func nickColorChoice(word: Substring, folded: String, geometry: NickPaletteGeometry, usesShades: Bool) -> NickColorChoice? {
        switch buffer.kind {
        case .channel:
            guard let member = buffer.member(foldedNick: folded) else { return nil }
            return NickColorChoice(
                index: NickColors.index(for: member.nick, palette: geometry),
                clashRank: usesShades ? buffer.nickClashRank(for: member.nick, palette: geometry) : 0
            )
        case .query:
            guard folded == buffer.id.foldedName else { return nil }
            return NickColorChoice(index: NickColors.index(for: String(word), palette: geometry), clashRank: 0)
        case .server:
            return nil
        }
    }

    // MARK: Links

    @ObservationIgnored private var openURLAction: OpenURLAction?

    /// Opens links in the list: channel links show or join the channel, the
    /// rest go to the system. One action for the list's life: a new one
    /// each time the list updated would update every link view under it.
    func openURL(app: AppModel) -> OpenURLAction {
        if let openURLAction { return openURLAction }
        let action = OpenURLAction { [weak self, weak app] url in
            guard let self, let app else { return .systemAction }
            return self.open(url, app: app)
        }
        openURLAction = action
        return action
    }

    private func open(_ url: URL, app: AppModel) -> OpenURLAction.Result {
        openInVela(url, app: app) ? .handled : .systemAction
    }

    /// Shows or joins the channel a channel link names; false for any other
    /// link, which the system opens. A link to a channel on a server
    /// (velairc.app's, or `vela://join?server=`) and an `irc://` or
    /// `ircs://` link go the way they would from outside Vela
    /// (``LinkEventHandler``): on iPhone and iPad, the system would open a
    /// velairc.app link in Safari, not in Vela, and on any device an IRC
    /// link in whichever app claims it.
    private func openInVela(_ url: URL, app: AppModel) -> Bool {
        if LinkEventHandler.opensInVela(url), let links = LinkEventHandler.shared {
            TileActions.activateTile(showing: buffer.id, app: app)
            links.open(url)
            return true
        }
        guard let channel = ChannelLink.channel(from: url) else { return false }
        // From the list's tile, as a click there makes it active first: a
        // tap on iPhone and iPad does once it's lifted (`TileTouch`), which
        // can be after the link opens.
        TileActions.activateTile(showing: buffer.id, app: app)
        if let existing = session.buffer(named: channel), existing.isJoined || !session.isConnected {
            app.select(existing)
        } else {
            session.submit("/join \(channel)", in: buffer)
        }
        return true
    }

    // MARK: Row caches

    @ObservationIgnored private var accessibilityLabels: [UUID: (description: MessageAccessibility, label: String)] = [:]

    /// A row's VoiceOver label (`MessageAccessibility`), made by `make`
    /// once per line and again only when something it says changes (its
    /// text, a deletion, a reaction, a translation, times shown or not).
    /// Rows set it every time they're built, VoiceOver or not, so this is
    /// usually a comparison.
    func accessibilityLabel(
        _ description: MessageAccessibility,
        for id: UUID,
        make: (MessageAccessibility) -> String = { $0.label }
    ) -> String {
        if let entry = accessibilityLabels[id], entry.description == description { return entry.label }
        let label = make(description)
        if accessibilityLabels.count >= 2_000 { accessibilityLabels.removeAll(keepingCapacity: true) }
        accessibilityLabels[id] = (description, label)
        return label
    }

    /// The list's rotors (`rotorEntries(_:)`), with what they were worked
    /// out for.
    @ObservationIgnored var rotorCache: [MessageRotor: (key: RotorKey, entries: [MessageRotor.Entry])] = [:]
    /// How many times a rotor's entries were worked out (tests check that
    /// it's only when VoiceOver asks).
    @ObservationIgnored var rotorEntriesMade = 0

    #if os(macOS)
    /// VoiceOver's Actions for… on a message: a menu the keyboard opens
    /// for its selection (U, the sender's), opened at the row `id`. The
    /// row is selected while its menu is open, which also shows which
    /// message the menu is for; then the selection goes back to what it
    /// was. (VO-Shift-M needs nothing of this: SwiftUI shows the row's
    /// context menu for it.)
    func openMenuForVoiceOver(_ command: MessageKeyCommand, at id: DisplayItemID) {
        guard let keyView, let handler = keyView.handler else { return }
        let previous = selection?.id
        select(id)
        Task { @MainActor [weak self] in
            guard let self else { return }
            // The row puts its anchor behind itself when it's next built.
            for _ in 0..<30 where selectedRowView == nil && selection?.id == id {
                try? await Task.sleep(for: .milliseconds(10))
            }
            guard selection?.id == id else { return }
            // A menu stays open, the app waiting here, until it's closed.
            if selectedRowView != nil { handler.perform(command, event: nil, in: keyView) }
            if selection?.id == id { select(keyView.hasFocus ? previous : nil) }
        }
    }
    #endif

    @ObservationIgnored private var runSummaries: [UUID: (count: Int, summary: String)] = [:]

    /// A collapsed run's summary, made once per run as long as it doesn't
    /// grow (its row runs again on hover).
    func summary(of run: MembershipRun) -> String {
        if let cached = runSummaries[run.id], cached.count == run.lines.count { return cached.summary }
        let summary = run.summary
        if runSummaries.count >= 500 { runSummaries.removeAll(keepingCapacity: true) }
        runSummaries[run.id] = (run.lines.count, summary)
        return summary
    }
}

/// Fixed widths for timestamp columns (classic and columns layouts), so
/// times line up whatever the format (`HH:mm`, `h:mm a`, `HH:mm:ss`…).
enum TimestampMetrics {
    private struct Key: Hashable {
        var localeIdentifier: String
        var pattern: String
        var size: Double
        var bracketed: Bool
    }

    private static var cache: [Key: CGFloat] = [:]
    /// The last width asked for. Rows ask several times each, nearly
    /// always for the same one; comparing is cheaper than hashing.
    private static var last: (key: Key, width: CGFloat)?

    /// The widest time at `size` (default: `style.timestampFont`'s size),
    /// in `pattern` (default: the timestamps', `style.timestampPattern`).
    static func columnWidth(style: ChatStyle, bracketed: Bool, size: Double? = nil, pattern: String? = nil) -> CGFloat {
        columnWidth(
            pattern: pattern ?? style.timestampPattern,
            localeIdentifier: style.timestampLocaleIdentifier,
            size: size ?? max(9, style.fontSize - 2),
            bracketed: bracketed
        )
    }

    /// The widest time in `pattern`, written in `localeIdentifier`'s
    /// language and region, at `size`.
    static func columnWidth(pattern: String, localeIdentifier: String, size: Double, bracketed: Bool) -> CGFloat {
        let key = Key(localeIdentifier: localeIdentifier, pattern: pattern, size: size, bracketed: bracketed)
        if let last, last.key == key { return last.width }
        if let cached = cache[key] {
            last = (key, cached)
            return cached
        }
        let font = PlatformFont.monospacedDigitSystemFont(ofSize: size, weight: .regular)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        // Wide samples: two-digit hours in the morning and afternoon.
        let samples = [(10, 58, 58), (22, 58, 58), (12, 0, 0)].compactMap { hour, minute, second in
            calendar.date(from: DateComponents(year: 2026, month: 12, day: 28, hour: hour, minute: minute, second: second))
        }
        let widest = samples.map { date -> CGFloat in
            let time = ChatStyle.timestamp(date, pattern: pattern, localeIdentifier: localeIdentifier)
            let text = bracketed ? TimestampFormat.bracketed(time) : time
            return (text as NSString).size(withAttributes: [.font: font]).width
        }.max() ?? 36
        let width = ceil(widest) + 1
        cache[key] = width
        last = (key, width)
        return width
    }
}

extension ChatStyle {
    /// Avatar diameter in the grouped layout, scaled with the font size.
    var avatarSize: CGFloat { (fontSize * 2.5).rounded() }

    /// Leading/trailing inset of every row.
    var rowHorizontalPadding: CGFloat { 20 }

    /// Size of the small times in the grouped layout's gutter (hover times
    /// on continuation lines) and after event text.
    var gutterTimestampSize: Double { max(9, fontSize - 3) }

    var gutterTimestampFont: Font { .system(size: gutterTimestampSize).monospacedDigit() }
}

/// Horizontal geometry of the grouped layout, shared by message rows, event
/// rows and reply quotes: a leading inset, a gutter, then the text column
/// where names, messages, media, reactions and quotes all line up.
///
/// With avatars the gutter holds them. Without, it's a slim column just
/// wide enough for a continuation line's hover time and event icons, so
/// the text sits at a modest inset instead of beside an empty avatar space.
/// On iPhone, which can't hover, it holds only the icons, unless first
/// messages put their time there (Left).
struct GroupedMetrics: Equatable {
    /// From the row's leading edge to the gutter.
    let leading: CGFloat
    let gutter: CGFloat
    /// Between the gutter and the text column.
    let spacing: CGFloat
    /// Whether the gutter has room for a time: with avatars (under the
    /// avatar), or with Left (first messages' times, and follow-ups' on
    /// hover). Otherwise it holds only the event icons, and follow-ups show
    /// their time on hover at the right edge.
    let fitsTimes: Bool

    /// From the row's leading edge to the text column.
    var textX: CGFloat { leading + gutter + spacing }

    @MainActor
    init(style: ChatStyle) {
        if style.showAvatars {
            leading = style.rowHorizontalPadding
            gutter = style.avatarSize
            spacing = 10
            fitsTimes = true
        } else {
            fitsTimes = TimestampPlacement.groupedGutterHoldsTimes(position: style.groupedTimestampPosition, showTimestamps: style.showTimestamps)
            let time = fitsTimes
                ? TimestampMetrics.columnWidth(style: style, bracketed: false, size: style.gutterTimestampSize)
                : 0
            let icon = CGFloat(style.fontSize).rounded()
            gutter = max(time, icon)
            spacing = 7
            // Text about two row paddings in; wide time formats push it further.
            leading = max(8, style.rowHorizontalPadding * 2 - gutter - spacing)
        }
    }
}

extension ResolvedTheme {
    /// `nick`'s color in `buffer`: the theme color its name lands on. With
    /// shades for people sharing a color (`usesNickShades`), a shade of it
    /// when someone earlier in the channel landed there too
    /// (`BufferModel.nickClashRank(for:palette:)`). Either way the same on
    /// every device: it depends on the name and who's in the channel.
    func nickColor(for nick: String, in buffer: BufferModel?) -> ThemeColor {
        let index = NickColors.index(for: nick, palette: nickPaletteGeometry)
        guard usesNickShades, let buffer else { return nickColor(at: index) }
        return nickColor(at: index, clashRank: buffer.nickClashRank(for: nick, palette: nickPaletteGeometry))
    }

    /// The color for `nick` in message headers, honoring `chat.colorNicks`
    /// and `chat.selfNick`. Your own nick is always `chat.selfNick`, and
    /// nobody else is given a color like it (`NickPaletteGeometry.reserved`).
    func nickDisplayColor(_ nick: String?, isSelf: Bool, colorNicks: Bool, in buffer: BufferModel?) -> Color {
        nickDisplayThemeColor(nick, isSelf: isSelf, colorNicks: colorNicks, in: buffer)?.color ?? self[ThemeKey.chatForeground]
    }

    /// `nickDisplayColor` as a theme color, nil where it's the text's own
    /// (nicks aren't colored): a nick completed in the message box takes
    /// it, so it matches the list (#184).
    func nickDisplayThemeColor(_ nick: String?, isSelf: Bool, colorNicks: Bool, in buffer: BufferModel?) -> ThemeColor? {
        if isSelf { return color(ThemeKey.chatSelfNick) }
        guard let nick, colorNicks else { return nil }
        return nickColor(for: nick, in: buffer)
    }

    /// A member's nick in the member list: dimmed while away, otherwise the
    /// color their messages show, `chat.selfNick` for yours; the list's own
    /// text color for others when nicks aren't colored.
    func memberListNickColor(_ member: Member, isSelf: Bool, colorNicks: Bool, in buffer: BufferModel?) -> Color {
        if member.isAway { return self[ThemeKey.memberListAwayForeground] }
        if isSelf { return self[ThemeKey.chatSelfNick] }
        if colorNicks { return nickColor(for: member.nick, in: buffer).color }
        return self[ThemeKey.memberListForeground]
    }
}

extension EnvironmentValues {
    /// The conversation nick colors come from (see
    /// `ResolvedTheme.nickColor(for:in:)`); set by the chat pane.
    @Entry var nickColorBuffer: BufferModel?
}
