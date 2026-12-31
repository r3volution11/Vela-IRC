// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI
import VelaCore
import VelaIntelligence
import VelaIRC
import VelaStore
import VelaTheme

/// The scrollback of one buffer in the classic, grouped or columns layout.
///
/// Lines become display items (day dividers, the unread marker, collapsed
/// join/part runs, grouped messages) in `MessageDisplayCache`, which only
/// processes new lines on append; message text is rendered once per line in
/// `MessageTextCache`. Rows live in a `LazyVStack`, so only visible rows
/// are built; on macOS 26, a short conversation's are all laid out
/// (`ListStackChoice`).
///
/// Scrolling follows `ScrollPinning`: the list opens at the bottom (or at
/// the unread marker, per `chat.openAt`; see `ListLanding`) and stays pinned
/// there — through new lines, media that loads late, reactions, the composer
/// growing, resizes and style changes — until the reader scrolls up. Then
/// nothing moves them and a "Jump to Present" pill counts what's new.
/// Sending a message always returns to the bottom. The bottom is always the
/// space after the last row (`DisplayItemID.end`), never the content's
/// bottom edge, which is partly estimated (see `scrollToBottom()`). And
/// it's where AppKit's clip view shows the list, not only where SwiftUI
/// reports it (`ClipViewSync`).
///
/// The typing line floats over the bottom of the list; the space under the
/// last row always fits it where others' typing can arrive, so nothing
/// moves as it comes and goes (`ListEndSpacing`).
///
/// The keyboard: the messages take the focus with ⌥⌘2 or F6, and a
/// message can then be picked and acted on (`MessageKeyboard`). The
/// message box scrolls the list with Page Up, Page Down, Home and End, and
/// Esc there jumps to the present (`MessageListLink`). Scrolling from the
/// keyboard is the reader's doing, like a gesture: it stops following the
/// newest line, unless it ends near it.
struct MessageListView: View {
    @Environment(\.theme) private var theme
    @Environment(\.chatStyle) private var style
    @Environment(AppModel.self) private var app
    @Environment(UIState.self) private var uiState
    @Environment(IntelligenceServices.self) private var intelligence
    @Environment(\.reducesMotion) private var reduceMotion
    @Environment(\.underlinesLinks) private var underlinesLinks
    @Environment(\.differentiatesWithoutColor) private var differentiatesWithoutColor
    @Environment(\.messageListLink) private var messageListLink
    /// The window's budget for rendered lines, shared by its tiles. (The
    /// list never reads which tile is active: switching tiles mustn't run
    /// its body.)
    @Environment(\.textCacheCapacity) private var textCacheCapacity
    /// Room a card in the conversation's corner takes over the newest
    /// lines: left after the last row while it shows. Changes as a card
    /// comes and goes, never per row.
    @Environment(\.noticeRoom) private var noticeRoom
    let buffer: BufferModel
    let session: NetworkSession
    /// One of several tiles (`TileRole.isTiled`). Given rather than read
    /// from the environment, so a tile's other roles changing never runs
    /// this body; it changes only as tiling starts or ends, which makes
    /// the list anew (`ListHandover`).
    let isTiled: Bool

    @State private var controller: MessageListController
    /// Where the list is. It starts at the space after the last row, at the
    /// bottom, so the first rows the lazy stack lays out are the newest
    /// (`listOpened` then lands elsewhere when it should).
    ///
    /// Not `defaultScrollAnchor(.bottom, for: .initialOffset)`, which
    /// starts at the bottom of the stack's estimated height: in a small
    /// list (about 620 × 330 points, a tile or a small window) whose rows
    /// differ a lot in height (the demo's #vela, with its video's player
    /// card), the stack then never laid out a row. It showed nothing,
    /// reported no rows in view, never placed the space after the last row,
    /// and no scroll brought them back (`MessageListSmallTests`).
    @State private var position = ScrollPosition(id: DisplayItemID.end, anchor: .bottom)
    /// Someone is typing: the typing line shows and the list makes room for it.
    @State private var typingShown = false
    /// The typing line's measured height.
    @State private var typingLineHeight: CGFloat = 0
    #if os(macOS)
    /// Settling the reader's place, held while the list's width changes,
    /// once it holds still (`holdPlaceThroughWidthChange`).
    @State private var widthSettle: Task<Void, Never>?
    #endif
    /// This list's place in `messageListLink`, while it's on screen.
    @State private var linkToken: UUID?
    /// This list's place in the window's `ListHandover`, while it's on
    /// screen.
    @State private var handoverToken: UUID?
    /// Putting the reading row back after the list's width changed
    /// (`widthChanged`, iOS) or the window's size restyled its messages
    /// (`sizeRestyled`).
    @State private var placeTask: Task<Void, Never>?
    #if os(macOS)
    /// This list's place among the window's sizes' drag watchers
    /// (`dragChanged`).
    @State private var dragWatchToken: UUID?
    #endif
    /// Ties the rows' VoiceOver elements to the list's rotors
    /// (`MessageListRotors`).
    @Namespace private var rotorNamespace

    /// The rows' own coordinate space: content coordinates.
    fileprivate static let contentSpace = "MessageListContent"

    init(buffer: BufferModel, session: NetworkSession, isTiled: Bool = false) {
        self.buffer = buffer
        self.session = session
        self.isTiled = isTiled
        _controller = State(initialValue: MessageListController(buffer: buffer, session: session))
    }

    /// How rows look senders up for the custom layout's `{mode}` and
    /// `{account}`; nil when its format shows neither, so nothing about
    /// the members or the session is observed for them.
    private var senderLookup: MessageListController.SenderLookup? {
        guard style.layout == .custom else { return nil }
        let templates = style.customTemplates
        let showsMode = templates.contains(.mode), showsAccount = templates.contains(.account)
        guard showsMode || showsAccount else { return nil }
        let isupport = session.isupport
        return MessageListController.SenderLookup(
            showsMode: showsMode,
            showsAccount: showsAccount,
            caseMapping: isupport.caseMapping,
            modes: showsMode ? Dictionary(isupport.prefixes.map { ($0.symbol, $0.mode) }, uniquingKeysWith: { first, _ in first }) : [:],
            selfAccount: showsAccount ? session.account : nil
        )
    }

    /// One row of the list, which runs again only when what it's given
    /// changes (`.equatable()`).
    private func displayRow(_ item: DisplayItem, textGeneration: Int, stampRevision: Int, selection: RowSelection?) -> some View {
        DisplayItemRow(
            item: item,
            textGeneration: textGeneration,
            textStamp: stampRevision == 0 ? 0 : controller.textStamp(for: item),
            selection: selection?.id == item.id ? selection : nil,
            heldStyle: controller.styleHold.style(for: item.id)
        )
        .equatable()
    }

    var body: some View {
        let options = MessageDisplayOptions(
            joinPart: style.joinPart,
            groupingInterval: style.groupingInterval,
            unreadMarkerAfter: buffer.unreadMarkerAfter,
            showsUnreadMarker: style.showUnreadMarker,
            catchUpCardAfter: intelligence.catchUp.cards[buffer.id]?.anchor,
            // Observed: ignoring someone or hiding a word updates the list.
            hiding: session.lineHiding(for: buffer)
        )
        // Observed too: it changes once a change to the lines is made, so
        // the list catches up if SwiftUI ran this body before it was
        // (macOS 26, `BufferModel.linesRevision`).
        let _ = buffer.linesRevision
        let items = controller.displayCache.items(for: buffer.lines, options: options)
        let _ = controller.prepareText(
            palette: .cached(theme: theme, style: style),
            options: MessageTextOptions(
                renderFormatting: style.renderFormatting,
                selfNick: session.nick,
                channelTypes: session.isupport.channelTypes,
                colorsNicks: style.colorNicks && style.colorNicksInText && buffer.kind != .server,
                caseMapping: session.isupport.caseMapping,
                underlinesLinks: underlinesLinks
            ),
            // Observed: someone coming or going updates the list, which
            // re-renders the lines that mention them (and only those).
            nickChangeCount: buffer.nickChangeCount
        )
        // The custom layout's `{mode}` and `{account}`: only while its
        // format shows one is who's an operator, or logged in, observed,
        // and only the rows of the people whose status changed run again.
        let senderLookup = senderLookup
        let _ = controller.prepareSenders(senderLookup, statusCount: senderLookup == nil ? 0 : buffer.memberStatusCount)
        // Observed here only: a new selection runs this body, and the two
        // rows whose `selection` changed (the rest compare equal).
        let selection = controller.selection
        // Find in Conversation: observed too, its matches and the current
        // one (by their revision, read here on its own: on iPhone, reading
        // it only inside `highlight` sometimes left the list without the
        // results of the first search). Only the rows whose highlights
        // changed get a new stamp.
        let find = find
        let _ = find?.highlightRevision
        let _ = controller.applyFind(find?.highlight(underlines: differentiatesWithoutColor))
        // After the stamps: read by every row below, so new stamps alone
        // bring SwiftUI back to the rows (only the stamped ones run). And
        // the text generation after them too: matches in nearly every line
        // start a new one.
        let stampRevision = controller.textStampRevision
        let textGeneration = controller.textGeneration
        // On macOS 26, a short conversation has every row laid out
        // (`ListStackChoice`). Another stack makes the rows anew.
        let whole = controller.laysOutEveryRow(rows: items.count)
        // A new style: the rows near those in view take it now, and the
        // rest as the reader comes near them (`StyleHold`), when this runs
        // again.
        let _ = controller.styleHoldRevision
        let _ = controller.listStyle(style, items: items, laysOutEveryRow: whole)
        // A row being landed on (`correctLanding`): observed here, so only
        // that row gets its probe.
        let landingRow = controller.landingRow
        let rows = Group {
            HistoryHeader(buffer: buffer, title: BufferTitle.title(for: buffer, in: session))
            ForEach(items) { item in
                displayRow(item, textGeneration: textGeneration, stampRevision: stampRevision, selection: selection)
                    .background {
                        if landingRow == item.id { ListLandingProbe(controller: controller, row: item.id) }
                    }
            }
            // Room under the last row (and for the typing line), and the
            // target for scrolling to the bottom. Inside the stack, so
            // scrolling here lays out the real last rows rather than
            // estimated space. Where it ends is where the list ends
            // (`ListEnd`).
            // As high as the typing line where its room is kept, from the
            // first layout on, with nothing moving a pass later, once the
            // line had been measured.
            TypingIndicatorView.Room(isKept: keepsTypingRoom, shownLineHeight: shownTypingLineHeight, noticeRoom: noticeRoom)
                .onGeometryChange(for: CGRect.self, of: { $0.frame(in: .named(Self.contentSpace)) }) { frame in
                    controller.end.laidOut(at: frame)
                    endChanged()
                }
                .onAppear {
                    if controller.end.appeared() { endChanged() }
                }
                .onDisappear {
                    // Not the stack's that took over from this one's: that
                    // one is laid out as it appears.
                    guard controller.laysOutEveryRow == whole else { return }
                    controller.end.disappeared()
                    // In view, by its frame: make sure it comes back.
                    if controller.metrics?.contentEnd != nil { checkEnd() }
                }
                .id(DisplayItemID.end)
                .accessibilityHidden(true)
        }

        ScrollView {
            Group {
                if whole {
                    VStack(alignment: .leading, spacing: 0) { rows }
                        .scrollTargetLayout()
                        // The group a lazy stack is of its own on the Mac,
                        // so the name below goes on it, not on every row.
                        .macListGroup()
                } else {
                    LazyVStack(alignment: .leading, spacing: 0) { rows }
                        .scrollTargetLayout()
                }
            }
            // A short conversation sits on the message box.
            .modifier(ListBottomAlignment())
            // The stack's name, nothing per row.
            .macListName("Messages")
            .coordinateSpace(.named(Self.contentSpace))
            .themedScrollers()
            #if os(macOS)
            .background(ListScrollViewProbe { [controller] in controller.scrollView = $0 })
            #endif
            .environment(\.messageRotorNamespace, rotorNamespace)
        }
        // VoiceOver's Messages, Mentions and Links rotors.
        .modifier(MessageListRotors(controller: controller, namespace: rotorNamespace) { lineID in
            revealForRotor(lineID)
        })
        .devTag("Message list", tokens: [ThemeKey.chatBackground, ThemeKey.chatForeground])
        #if os(iOS)
        // Dragging the conversation down takes the keyboard with it, as in
        // Messages.
        .scrollDismissesKeyboard(.interactively)
        #endif
        // Behind the list, out of the rows: nothing per row, nothing while
        // scrolling.
        .background { MessageKeyboard(controller: controller, scrolling: keyboardScrolling) }
        .modifier(ListScrollPosition(position: $position))
        #if os(macOS)
        // A short conversation sits on the message box (on iOS,
        // `ListBottomAlignment`).
        .defaultScrollAnchor(.bottom, for: .alignment)
        #endif
        // Loading history: rows inserted above don't move what's on screen.
        // Otherwise no anchor for size changes, even while following the
        // newest line (`sizeChangeAnchor`).
        .defaultScrollAnchor(sizeChangeAnchor, for: .sizeChanges)
        .onScrollGeometryChange(for: ScrollMetrics.self, of: ScrollMetrics.init) { old, new in
            scrollMetricsChanged(from: old, to: new)
        }
        .onScrollPhaseChange { _, phase in
            switch phase {
            case .tracking, .interacting, .decelerating:
                _ = controller.scrollPhaseChanged(isUserScrolling: true)
            default:
                let gestureEnded = controller.isUserScrolling
                if controller.scrollPhaseChanged(isUserScrolling: false) {
                    scrollToBottom()
                } else if gestureEnded {
                    holdEndIfAtBottom()
                }
            }
            updatePill()
        }
        .onScrollTargetVisibilityChange(idType: DisplayItemID.self, threshold: 0.5) { visible in
            controller.showsNoRows = visible.allSatisfy { $0 == .end }
            // Transient layouts can report nothing visible; keep the last rows.
            controller.rowsInView(visible)
        }
        // The reader's place, kept as the window's size restyles the
        // messages, and as Fit layouts to the window is turned on or off.
        // Nothing in a run with the window sizes off.
        .modifier(KeepsPlaceThroughSizeRestyle(isAvailable: uiState.windowSizes.isAvailable) { sizeRestyled() })
        .onChange(of: LinesSignature(buffer.lines)) { _, _ in
            linesChanged()
            find?.linesChanged()
        }
        .modifier(FindHooks(find: find, controller: controller) { revealFindMatch($0) })
        .onChange(of: buffer.isLoadingHistory) { _, loading in
            if !loading { releaseHistoryAnchor() }
        }
        .onChange(of: buffer.catchUps) { _, _ in
            caughtUp()
        }
        .onChange(of: uiState.lineJump, initial: true) { _, jump in
            if let jump, jump.isFor(buffer.id) { scroll(toLine: jump.lineID) }
        }
        .onChange(of: textCacheCapacity, initial: true) { _, capacity in
            controller.textCache.setCapacity(capacity)
        }
        .onChange(of: intelligence.catchUp.reveal) { _, reveal in
            if let reveal, reveal.bufferID == buffer.id {
                intelligence.catchUp.revealHandled(reveal)
                revealCatchUpCard()
            }
        }
        .onAppear {
            controller.isShown = true
            controller.trackLines()
            let handover = uiState.listHandover.appeared(buffer.id, isTiled: isTiled) { [controller] in
                Self.readingPlace(of: controller)
            }
            handoverToken = handover.token
            listOpened(items, handedOver: handover.place)
            linkToken = messageListLink?.register(buffer.id) { scroll in keyboardScroll(scroll) }
            #if os(macOS)
            // Told only while the layouts fit the window: registered for the
            // run, so Fit layouts to the window can come on with the list
            // open.
            if uiState.windowSizes.isAvailable, MessageListController.holdsRowsThroughDrags {
                dragWatchToken = uiState.windowSizes.watchDrags { isDragging in dragChanged(isDragging) }
            }
            #endif
        }
        .onDisappear {
            controller.isShown = false
            controller.bottomCheck?.cancel()
            #if os(macOS)
            controller.handoverLanding?.cancel()
            #endif
            if let linkToken { messageListLink?.unregister(buffer.id, token: linkToken) }
            #if os(macOS)
            if let dragWatchToken { uiState.windowSizes.stopWatchingDrags(dragWatchToken) }
            controller.dragHeldRow = nil
            #endif
            if let handoverToken {
                // Still in the window: the layout around it changed, or its
                // tile folded away (`ListHandover`).
                let stays = app.isShown(buffer.id) || app.isTiled(buffer.id)
                uiState.listHandover.disappeared(buffer.id, token: handoverToken, place: Self.readingPlace(of: controller), stays: stays)
            }
        }
        .onChange(of: app.isWindowActive) { _, active in
            if active { windowActivated() }
        }
        .overlay(alignment: .bottom) {
            // Rises from the list's bottom edge with the conversation, so
            // it never overlaps the last row on the way.
            TypingIndicatorView(buffer: buffer, isShown: typingShown, onActiveChange: typingChanged)
                .onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { typingLineHeight = $0 }
                .offset(y: typingShown || keepsTypingRoom || reduceMotion ? 0 : ListEndSpacing.typingRise(typingLine: typingLineHeight))
                .clipped()
                // At the bottom the tile shows while a divider is dragged.
                .tileDragShift(.listBottom(buffer.id, centered: false))
        }
        .overlay(alignment: .bottom) {
            // Read as the pill comes and goes (this body runs then).
            let still = reduceMotion || !controller.tileMotion.animates
            ZStack {
                if controller.showsJumpToPresent {
                    JumpToPresentPill(count: controller.unseenCount) { jumpToPresent() }
                        .padding(.bottom, ListEndSpacing.pillBottomPadding(typingLine: shownTypingLineHeight, noticeRoom: noticeRoom))
                        .transition(still ? .opacity : .move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(still ? nil : .snappy(duration: 0.2), value: controller.showsJumpToPresent)
            .tileDragShift(.listBottom(buffer.id, centered: true))
        }
        .background { MessageListMotionReader(controller: controller) }
        #if os(iOS)
        // Select Text, from a message's long-press menu. Inside the
        // environment below, so its links open as the list's do.
        .sheet(item: Binding(get: { controller.selectingText }, set: { controller.selectingText = $0 })) { line in
            MessageTextSheet(line: line)
                .sheetCorners()
                .takesKeysFromBehind()
        }
        #endif
        .environment(controller)
        .environment(\.openURL, controller.openURL(app: app))
        .confirmationDialog(
            "Delete this message?",
            isPresented: Binding(
                get: { controller.pendingDeletion != nil },
                set: { if !$0 { controller.pendingDeletion = nil } }
            ),
            titleVisibility: .visible,
            presenting: controller.pendingDeletion
        ) { line in
            Button("Delete Message", role: .destructive) { controller.delete(line) }
            Button("Cancel", role: .cancel) { controller.pendingDeletion = nil }
        } message: { line in
            Text("“\(ReplyQuoteView.snippet(for: line))” will be removed for everyone in \(buffer.name).")
        }
    }

    // MARK: Typing line

    /// The room for the typing line stays while nobody's typing.
    private var keepsTypingRoom: Bool {
        buffer.kind != .server && style.showsTypingIndicators && session.receivesTyping
    }

    private var shownTypingLineHeight: CGFloat? {
        typingShown ? typingLineHeight : nil
    }

    /// Someone started typing, or everyone stopped: show or hide the line
    /// and the room for it in one animation. Pinned, the list holds the
    /// space after the last row at the bottom (`scrollToBottom()`), which
    /// carries the conversation up (or down) with the room; the pinning
    /// logic stands back until that's done, so it doesn't snap to the end
    /// mid-animation.
    private func typingChanged(_ active: Bool, animated: Bool) {
        guard typingShown != active else { return }
        let animation = animated && !reduceMotion && controller.tileMotion.animates ? ListEndSpacing.typingAnimation : nil
        if animation != nil, !keepsTypingRoom, controller.isPinnedToBottom, controller.scrollDriver == .idle {
            controller.beginProgrammaticScroll(for: ListEndSpacing.typingAnimationSettle) { follow in
                if follow { scrollToBottom() } else { checkClipView() }
            }
        }
        withAnimation(animation) { typingShown = active }
    }

    // MARK: Scrolling

    /// What SwiftUI keeps in place as the list's content or its own height
    /// changes: the bottom while older history is being inserted above,
    /// so what's on screen doesn't move; otherwise nothing of ours.
    ///
    /// No anchor, not even the bottom while following the newest line (nor
    /// the top while the reader is scrolled up). On macOS 26 one could freeze
    /// Vela for good: the main thread never left one SwiftUI update, at 100%
    /// CPU, with none of Vela's code running, the lazy stack changing which
    /// rows it lays out on every pass. In a long channel where one-line
    /// messages sit between video players and long messages, its estimate of
    /// the rows it hasn't laid out swings by tens of thousands of points as
    /// it lays out others, and each swing is a size change the anchor
    /// answered by moving the list. Seen after the list changed size (a line
    /// arriving, the message box growing, the window resized), about once in
    /// a dozen 45-second runs of `MessageListFuzzTests` doing those things as
    /// fast as it can (`scripts/fuzz-message-list.sh --stress`); without the
    /// anchor, never.
    ///
    /// The list follows the newest line all the same: it scrolls to the
    /// space after the last row as lines arrive and holds that space as its
    /// position (`scrollToBottom()`), and the pinning logic scrolls back
    /// after any other change (`ScrollPinning`). Scrolled up, the list stays
    /// where the reader left it, as lines arrive below.
    private var sizeChangeAnchor: UnitPoint? {
        controller.holdsAnchorForHistory || buffer.isLoadingHistory ? .bottom : nil
    }

    /// The reader's gesture brought the list back to the newest line: holds
    /// the space after the last row as the position, as following it does,
    /// so the list stays there as it changes size (someone starts typing, a
    /// preview loads). SwiftUI took the row at the top as the position
    /// during the gesture. The list is already there, so nothing moves.
    /// Likewise once a scroll back from past the end, by offset, has
    /// settled at the bottom (`settleAtBottom`).
    private func holdEndIfAtBottom() {
        guard controller.isPinnedToBottom, controller.metrics.map(ScrollPinning.isAtBottom) == true,
              position.viewID(type: DisplayItemID.self) != .end else { return }
        position.scrollTo(id: DisplayItemID.end, anchor: .bottom)
    }

    /// This near the top, scrolling up, older history loads.
    private static let historyDistance: CGFloat = 600

    private func scrollMetricsChanged(from old: ScrollMetrics, to new: ScrollMetrics) {
        var new = new
        // Against the width this list last saw, not `old`'s: SwiftUI can
        // hand over a geometry with the new width as the old one.
        let lastWidth = controller.listWidth
        controller.listWidth = new.containerWidth
        let isNewWidth = lastWidth > 0 && abs(new.containerWidth - lastWidth) > 0.5
        #if os(iOS)
        if isNewWidth { controller.end.widthChanged() }
        #endif
        new.contentEnd = controller.contentEnd(in: new)
        #if os(macOS)
        if controller.dragHeldRow != nil { checkHeldRow() }
        #endif
        if isNewWidth {
            // Before the new geometry is judged.
            #if os(iOS)
            widthChanged()
            #else
            holdPlaceThroughWidthChange()
            #endif
        } else if !controller.holdsPlace, controller.scrollDriver != .programmatic {
            // Not mid-jump, nor while the reader's row is held.
            controller.readingRow = controller.isPinnedToBottom ? nil : controller.topVisibleID
        }
        positionChanged(new)

        // Near the top and still scrolling up: fetch older history.
        if new.visibleMinY < Self.historyDistance, new.visibleMinY < old.visibleMinY, new.contentHeight > new.containerHeight,
           buffer.hasMoreHistory, !buffer.isLoadingHistory, !controller.holdsAnchorForHistory {
            loadOlderHistory()
        }
    }

    #if os(iOS)
    /// The list got wider or narrower (an iPhone turning, an iPad window
    /// resized) while the reader was up the conversation: the row they were
    /// reading goes back to the top. Laid out again at the new width, the
    /// rows above it change height, and SwiftUI keeps the offset rather than
    /// what's at it, so the place drifted, as far as the newest line, where
    /// the list followed it again and lost the place for good. Meanwhile
    /// it's a programmatic scroll, so nothing in between pins the list.
    /// Each change of a live resize starts it again; it ends once, after the
    /// last.
    ///
    /// Not on the Mac, whose live resizing would scroll on every frame.
    private func widthChanged() {
        guard !controller.isPinnedToBottom, !controller.isUserScrolling, let row = controller.readingRow else { return }
        keepPlace(at: row)
    }
    #endif

    /// The window's size changed the messages' style or density
    /// (`WindowSizes`, `ChatStyle.applyingWindowSize`) while the reader was
    /// up the conversation: the row they were reading stays at the top, as
    /// through a change of width. At the newest line, the list follows it
    /// as it does any change. On both platforms: the Mac commits a size
    /// once, after a live resize, never on every frame.
    private func sizeRestyled() {
        guard !controller.isPinnedToBottom, !controller.isUserScrolling else { return }
        #if os(macOS)
        if let held = controller.dragHeldRow {
            // Held by its id through the drag (`dragChanged`): the restyle
            // laid the rows out around it.
            controller.restyleKeptRow = held
            measureHeldRow(held)
            return
        }
        #endif
        // The row being read: the one a change of width holds, which on
        // macOS 26 can slip from the top meanwhile
        // (`holdPlaceThroughWidthChange`), or else the top row in view.
        let row = controller.readingRow ?? controller.topVisibleID
        controller.restyleKeptRow = row
        if let row { keepPlace(at: row) }
    }

    #if os(macOS)
    /// A drag that resizes the list started or ended (the window's edge,
    /// the member list's divider, a tile's: `WindowSizes.watchDrags`).
    ///
    /// Up the conversation, the list holds the row being read by its id
    /// through the drag, its top at the top, as a place kept through a
    /// restyle goes: each frame then lays out the rows around it, rows
    /// already built. Left to its offset, as a live resize was before,
    /// each frame laid the rows out at a width they weren't measured at,
    /// the stack estimated the rows above anew, the offset reached other
    /// rows, and the stack built those: the place drifted, as far as the
    /// newest line, and the rows built piled up for a restyle to render
    /// every one again on the frame after it (346 to 424 rows of 1,000).
    /// Scrolled up with the member list open, on an M5 Pro: a frame took a
    /// median of 34 ms (12 to 17 ms held), a restyle with the frame after
    /// it 290 to 430 ms (60 to 95 ms held).
    ///
    /// While it holds, a change of width's own hold gives way
    /// (`holdPlaceThroughWidthChange`). Once it's over, the place settles as
    /// after one (`settleHeldPlace`): the row's frame says whether it's at
    /// the top (`correctLanding`), and the position holds where the list is
    /// rather than the row (`releaseJumpTarget`), the list following the
    /// newest line again if it's at it.
    ///
    /// On macOS 27 and later (`holdsRowsThroughDrags`, which says why), with
    /// the window sizes on.
    private func dragChanged(_ isDragging: Bool) {
        if isDragging {
            guard !controller.isPinnedToBottom, !controller.isUserScrolling,
                  let row = controller.readingRow ?? controller.topVisibleID else { return }
            placeTask?.cancel()
            widthSettle?.cancel()
            controller.readingRow = row
            controller.dragHeldRow = row
            controller.heldRowCorrections = 0
            controller.holdPlace()
            controller.beginProgrammaticScroll(holdsPlace: true) { _ in updatePill() }
            // Its probe measures it through the drag.
            controller.landingRow = row
            position.scrollTo(id: row, anchor: UnitPoint(x: 0.5, y: 0))
        } else if let row = controller.dragHeldRow {
            controller.dragHeldRow = nil
            placeTask?.cancel()
            widthSettle?.cancel()
            widthSettle = Task { @MainActor in
                // A frame on, once the end's own layout is in.
                try? await Task.sleep(for: .milliseconds(17))
                // Its probe is done; a settle that measures the row puts
                // one on it again.
                controller.landingRowLanded(row)
                // Another landing took over (a restyle as it settled), or
                // another scroll did.
                guard !Task.isCancelled, controller.isShown, controller.holdsPlace, stillHolds(row) else { return }
                await settleHeldPlace(at: row)
            }
        }
    }

    /// The row a drag holds slipped from the top: SwiftUI misplaces a row
    /// it holds now and then as it estimates the rows above anew (by
    /// 153 pt in one frame of a drag here, where it stayed). Held again on
    /// the next turn, with an anchor a hair from the last (an equal
    /// position is ignored); three times running at most, until a frame
    /// finds it in place.
    private func checkHeldRow() {
        guard !controller.heldRowCheckQueued else { return }
        controller.heldRowCheckQueued = true
        Task { @MainActor in
            controller.heldRowCheckQueued = false
            guard let row = controller.dragHeldRow, controller.landingRow == row, let frame = controller.landingRowFrame,
                  let metrics = controller.metrics else { return }
            let goal = min(max(0, frame.minY), max(0, metrics.contentHeight - metrics.containerHeight))
            guard abs(goal - metrics.visibleMinY) > 1 else {
                controller.heldRowCorrections = 0
                return
            }
            guard controller.heldRowCorrections < 3, position.viewID(type: DisplayItemID.self) == row,
                  controller.holdsPlace, !controller.isUserScrolling else { return }
            controller.heldRowCorrections += 1
            controller.beginProgrammaticScroll(holdsPlace: true) { _ in updatePill() }
            let nudged = controller.heldRowCorrections % 2 == 1
            position.scrollTo(id: row, anchor: UnitPoint(x: 0.5, y: nudged ? 0.0001 : 0))
        }
    }

    /// How far a restyle in a drag left the row the drag holds from the
    /// top, a frame on (`landingMiss`, for tests).
    private func measureHeldRow(_ row: DisplayItemID) {
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(17))
            guard controller.dragHeldRow == row, controller.landingRow == row, let frame = controller.landingRowFrame,
                  let metrics = controller.metrics else { return }
            let goal = min(max(0, frame.minY), max(0, metrics.contentHeight - metrics.containerHeight))
            controller.landingMiss = goal - metrics.visibleMinY
        }
    }
    #endif

    /// Puts `row` back at the top once the rows are laid out anew, holding
    /// the place meanwhile (`widthChanged`, `sizeRestyled`).
    private func keepPlace(at row: DisplayItemID) {
        guard controller.displayCache.items.contains(where: { $0.id == row }) else { return }
        // Nothing pins the list meanwhile, nor afterwards for showing the
        // newest line, as a short conversation does in a wider list.
        controller.holdPlace()
        controller.beginProgrammaticScroll(holdsPlace: true) { _ in updatePill() }
        // After SwiftUI has laid the list out anew and placed it itself,
        // from the rows' estimated heights: then to the row, as a jump
        // goes, correcting once the rows around it are measured.
        placeTask?.cancel()
        placeTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(50))
            guard !Task.isCancelled, !controller.isUserScrolling else { return }
            scroll(to: row, at: 0, quietly: true, holdsPlace: true, measuresRow: true)
        }
    }

    /// Feeds where the list is to the pinning logic, which may ask to follow
    /// the newest line.
    private func positionChanged(_ metrics: ScrollMetrics) {
        if metrics.contentEnd != nil, !controller.end.isLaidOut { checkEnd() }
        let follow = controller.scrollGeometryChanged(metrics)
        if follow == .scrollAnew, !controller.isUserScrolling {
            // The list got shorter (the composer grew a line). Right away,
            // so the conversation moves up with the composer rather than a
            // frame later. That's safe from here: scrolling doesn't change
            // the list's height, so it can't ask for this again. And again
            // on the next turn, in case this reached the scroll view before
            // its new height did.
            scrollToBottom(anew: true)
        }
        controller.queueFollow(follow) { anew in
            scrollToBottom(anew: anew)
        }
        if follow == .stay, controller.isPinnedToBottom, controller.scrollDriver == .idle {
            checkClipView()
        }
        if controller.isPinnedToBottom {
            markAllSeen()
        }
        updatePill()
    }

    /// At the bottom as SwiftUI reports it: makes sure the scroll view shows
    /// that too, once this change has been laid out (`ClipViewSync`).
    private func checkClipView() {
        controller.queueClipCheck { scrollToBottom(anew: true) }
    }

    /// Judged by where the space after the last row was last laid out, with
    /// the stack not holding it: makes sure, on the next turn, that the
    /// space is there (`ListEnd`).
    private func checkEnd() {
        controller.queueEndCheck { endChanged() }
    }

    /// The space after the last row was laid out somewhere else, or where
    /// it was turned out to be out of date. That can happen without the
    /// scroll geometry changing (rows above it measured at other heights
    /// than estimated), so the position is judged again.
    private func endChanged() {
        guard var metrics = controller.metrics else { return }
        let end = controller.contentEnd(in: metrics)
        guard metrics.contentEnd != end else { return }
        metrics.contentEnd = end
        positionChanged(metrics)
    }

    #if os(macOS)
    /// How long the list's width holds still before the place held through
    /// its change is settled: longer than the pass or two it takes the list
    /// to be laid out at a new width.
    private static let widthSettleDelay: Duration = .milliseconds(300)

    /// The list got wider or narrower (the window resized, the member list
    /// shown, a tile's divider dragged) while the reader was up the
    /// conversation: the position holds the row they were reading at the
    /// top, and nothing pins the list until its width has held still a
    /// moment (`widthSettleDelay`), which each change of a live resize
    /// starts again. Then the row's own frame says whether it's at the top
    /// (`WidthSettle`). If it is, the position lets go of it, as after a
    /// jump (`releaseJumpTarget`), and the list follows the newest line
    /// again only if it's at it (`ScrollPinning.widthSettled`). If it isn't,
    /// it goes back there by its frame, or, out of view, as a jump goes,
    /// with its corrections, and the place is held from there as on iOS
    /// (`widthChanged`). Nothing is settled once another scroll has moved
    /// the list since (a jump, Page Up): the place is then that scroll's to
    /// keep or let go.
    ///
    /// The row is held from the first change on, and SwiftUI keeps placing
    /// it a frame at a time, with nothing scrolling it there. Without it,
    /// after Page Up or a jump, SwiftUI kept the offset instead: laid out
    /// narrower, the rows above the reader grew taller, and the same offset
    /// was much further up the conversation. On macOS 27.3, three pages up
    /// in a channel of 1,000 messages, the top row went from message 928 to
    /// 421 narrower, and to 844 wider again; in the 27.0 VM, hours back
    /// (issue #118). SwiftUI places the row it holds from the estimated
    /// heights of the rows above it, and can miss, by a few points or a few
    /// rows (message 959 at the top for 965, a page up; on macOS 26, six
    /// rows down, and a jump to it left the list where it was, as SwiftUI
    /// took the row for where it had put it): hence the row's own frame
    /// once the width holds still (`correctLanding`).
    ///
    /// Laid out at a new width, the lazy stack measures its rows anew and
    /// estimates the rest again, and on macOS 27.0 the estimate can fall
    /// short of where the reader is: a long channel's 37,846 points came out
    /// at 35,420, with the reader at 35,415. AppKit then holds the list at
    /// that end, where the stack lays out the space after the last row, at
    /// the bottom of the view, as at the newest line. Narrower, the estimate
    /// grew back on the next pass, but the list had taken that pass for the
    /// reader going back down and followed the newest line from then on.
    /// Wider, it stayed short, and the list stayed at the newest line
    /// (issue #115). macOS 26 did the same, narrowing a conversation a page
    /// up. The jump back to the row puts the list back up the conversation.
    private func holdPlaceThroughWidthChange() {
        // A drag holds the row itself, and settles it once it's over
        // (`dragChanged`).
        guard controller.dragHeldRow == nil, !controller.isPinnedToBottom, !controller.isUserScrolling else { return }
        controller.holdPlace()
        let row = controller.readingRow
        if let row, position.viewID(type: DisplayItemID.self) != row, controller.displayCache.items.contains(id: row) {
            position.scrollTo(id: row, anchor: .top)
        }
        let begun = controller.programmaticScrollGeneration
        widthSettle?.cancel()
        widthSettle = Task { @MainActor in
            try? await Task.sleep(for: Self.widthSettleDelay)
            guard !Task.isCancelled, controller.isShown, controller.holdsPlace, !controller.isUserScrolling,
                  controller.programmaticScrollGeneration == begun else { return }
            await settleHeldPlace(at: row)
        }
    }

    /// Settles the place held through a change of width once the width has
    /// held still (`holdPlaceThroughWidthChange`), or through a drag once
    /// it's over (`dragChanged`): `row`, the row being read, is put back at
    /// the top or let go (`WidthSettle`).
    private func settleHeldPlace(at row: DisplayItemID?) async {
        defer { updatePill() }
        guard let row else {
            if controller.widthSettled() { markAllSeen() }
            return
        }
        switch settling(of: row) {
        case .measure:
            let generation = controller.programmaticScrollGeneration
            controller.landingRow = row
            await correctLanding(on: row, at: 0, holdsPlace: true)
            let laidOut = controller.landingRowFrame != nil
            controller.landingRowLanded(row)
            guard !Task.isCancelled, controller.holdsPlace, !controller.isUserScrolling else { return }
            if !laidOut {
                // Not laid out after all: SwiftUI's report was stale.
                scroll(to: row, at: 0, quietly: true, holdsPlace: true, measuresRow: true)
                return
            }
            // Put back by its frame: the place is held from there, as
            // after the jump. Let go, a row put back a page from the
            // newest line could take the list for being near it, and
            // follow it (`ScrollPinning.settle`).
            guard controller.programmaticScrollGeneration == generation else { return }
            releaseJumpTarget(row)
            if controller.widthSettled() { markAllSeen() }
        case .jump:
            scroll(to: row, at: 0, quietly: true, holdsPlace: true, measuresRow: true)
        case .letGo:
            releaseJumpTarget(row)
            if controller.widthSettled() { markAllSeen() }
        }
    }

    /// What becomes of the row the reader was reading once the list's
    /// width holds still (`holdPlaceThroughWidthChange`).
    private enum WidthSettle {
        /// In view, and still held: its own frame says whether it's at the
        /// top, and puts it there if not, holding the place from there.
        case measure
        /// Out of view, or no longer held: a jump back to it.
        case jump
        /// The list is too short to scroll, the row is gone, or the list is
        /// at the newest line with the row in view, as far up as it goes.
        case letGo
    }

    private func settling(of row: DisplayItemID) -> WidthSettle {
        guard let metrics = controller.metrics, !metrics.fitsWithoutScrolling,
              controller.displayCache.items.contains(id: row) else { return .letGo }
        guard controller.visibleIDs.contains(row) else { return .jump }
        if ScrollPinning.isAtBottom(metrics) { return .letGo }
        return position.viewID(type: DisplayItemID.self) == row ? .measure : .jump
    }
    #endif

    private func updatePill() {
        let farFromBottom = controller.metrics.map { $0.distanceFromBottom > $0.containerHeight * 0.5 } ?? false
        let showPill = !controller.isPinnedToBottom && (farFromBottom || controller.unseenCount > 0)
        if controller.showsJumpToPresent != showPill { controller.showsJumpToPresent = showPill }
    }

    private func linesChanged() {
        guard let change = controller.lineTracker?.update(buffer.lines) else { return }
        // Hidden messages are never said.
        let hiding = change.mentions.isEmpty ? LineHiding.none : session.lineHiding(for: buffer)
        let mentions = change.mentions.filter { !hiding.excludes($0) }
        if !mentions.isEmpty {
            // Read in this conversation: shown in the front window of the
            // active app, where a mention gets no notification. In a tile
            // that isn't the active one, its name is said first.
            MentionAnnouncer.announce(
                mentions,
                isOn: app.settings[.accessibilityAnnounceMentions],
                isReading: app.isBufferVisible(buffer.id) && AppLifecycle.isActive,
                conversation: MentionAnnouncer.conversationName(for: buffer, in: session, app: app)
            )
        }
        if change.sentMessage {
            // Sending a message always returns to the present: now, or once
            // the reader's gesture ends.
            controller.pin()
            #if os(macOS)
            controller.handoverLanding?.cancel()
            #endif
            markAllSeen()
            updatePill()
            scrollToBottom()
            if controller.isUserScrolling { controller.holdBackFollow() }
        } else if controller.isPinnedToBottom {
            markAllSeen()
            // Don't fight a gesture that's still within the bottom
            // tolerance; follow when it ends.
            if controller.isUserScrolling {
                controller.holdBackFollow()
            } else {
                scrollToBottom()
            }
        } else {
            controller.unseenCount += change.newFromOthers
            updatePill()
        }
    }

    /// Scrolls to the newest line: the spacer after the last row, by id,
    /// until it's really there.
    ///
    /// Never to the bottom *edge*. That's the end of the lazy stack's
    /// content height, which counts rows it hasn't laid out at an estimated
    /// height; in a long channel with video players and link previews among
    /// one-line messages it can lie a screenful or more below the last row.
    /// The list then showed nothing, looked to be at the bottom and stayed
    /// that way until a new message arrived.
    ///
    /// A scroll to the spacer can land short of it too, where the stack
    /// estimates the spacer is, with nothing laid out; so it's checked and
    /// tried again until the spacer really is at the bottom of the visible
    /// rect (`BottomSettle`). Animated jumps skip the checks (they'd cut
    /// the animation short); their completion settles instead.
    ///
    /// `anew` makes sure SwiftUI scrolls even when it holds the list is at
    /// the bottom already, after the list got shorter
    /// (`ScrollPinning.mustScrollToBottomAnew`). Only a position other than
    /// its current one does that: `.bottom`, or when that's the current one,
    /// a hair above it, then back.
    private func scrollToBottom(animated: Bool = false, anew: Bool = false) {
        #if os(iOS)
        if isShortList {
            holdShortListAtTop()
            return
        }
        #endif
        // From up the conversation, the newest rows may have kept an old
        // style (`StyleHold`).
        controller.thawStyle(around: nil)
        if scrollBackFromPastTheEnd() {
            controller.bottomCheck?.cancel()
            controller.bottomCheck = Task { await settleAtBottom(firstAnchor: 1) }
            return
        }
        var target = position
        target.scrollTo(id: DisplayItemID.end, anchor: .bottom)
        var anchor: CGFloat = 1
        if anew, target == position {
            anchor = BottomSettle.anewAnchor
            target.scrollTo(id: DisplayItemID.end, anchor: UnitPoint(x: 0.5, y: anchor))
        }
        position = target
        controller.bottomCheck?.cancel()
        guard !animated else { return }
        controller.bottomCheck = Task { await settleAtBottom(firstAnchor: anchor) }
    }

    /// Brings the list back when it's scrolled past its last row (wholly, or
    /// partly with empty space under it): puts the bottom of the space after
    /// the last row (where it was last laid out) at the bottom of the view,
    /// by offset. Returns whether it scrolled.
    ///
    /// The content's height past the rows in view is an estimate, and it can
    /// run past where the rows really end (`ScrollMetrics`). On macOS 26,
    /// when the list gets shorter (the composer growing a line), SwiftUI
    /// re-estimates it hundreds of points too tall and scrolls to that
    /// bottom: the view shows nothing but empty space, the last row above
    /// it. Scrolling to the end marker by its id lands there again (SwiftUI
    /// places it by the same estimate), so this goes by where it really was.
    /// Once it's in view again, its frame is current and the usual checks
    /// take over.
    ///
    /// Only with no rows in view: while the end is out of view its frame is
    /// where it was last laid out, and rows measured above it since (a
    /// channel opening, the list getting narrower) can have moved it, by a
    /// thousand points or more. Rows in view mean the list isn't past its
    /// end. Landing where that frame was doesn't prove the list got there
    /// either: if the space isn't laid out there, its frame is out of date
    /// (`ListEnd`), and the list goes to it by id instead.
    ///
    /// `evenIfOutOfDate`: the checks after a scroll to the bottom found the
    /// list stuck past the end, with no rows in view, and scrolling to the
    /// space by id not moving it (`settleAtBottom`). The frame may be out of
    /// date, but it's where rows were; anywhere else shows nothing.
    ///
    /// Judged where the clip view shows the list (`ClipViewSync.shown`). On
    /// macOS 26 SwiftUI went on reporting the list short of the space's
    /// frame while the clip view showed it 500 pt past it, nothing in view,
    /// and scrolls to the space by id changed nothing.
    private func scrollBackFromPastTheEnd(evenIfOutOfDate: Bool = false) -> Bool {
        guard evenIfOutOfDate || !controller.end.isOutOfDate, let end = controller.end.frame, let metrics = controller.shownMetrics,
              !metrics.fitsWithoutScrolling else { return false }
        // Partly past it: the end is in view (so where it is is current),
        // with empty space under it.
        let partly = metrics.contentEnd != nil && metrics.distancePastEnd > 1
        // Wholly past it, with no rows in view.
        let wholly = controller.showsNoRows && end.maxY < metrics.visibleMinY - 0.5
        guard partly || wholly else { return false }
        position.scrollTo(y: max(0, end.maxY - metrics.containerHeight))
        controller.pastEndPosition = position
        return true
    }

    /// Checks that the list got to the bottom and scrolls there again until
    /// it does, as `BottomSettle` says.
    ///
    /// On macOS 26 a scroll to the bottom can land at the stack's estimate
    /// of where the space after the last row is, far past the last row,
    /// with nothing laid out, while the space's real frame has been judged
    /// out of date (`ListEnd`): the composer growing a line re-estimated the
    /// content 1,100 pt taller. Scrolling to the space by id again lands
    /// there again and changes nothing, and the list showed only empty
    /// space. Stuck like that for two tries, it scrolls back to where the
    /// space was last laid out.
    ///
    /// The bottom only counts once the space after the last row has been
    /// laid out (`ListEnd.isKnown`): until then, the bottom is the stack's
    /// estimate. On macOS 26, a conversation of 1,200 lines opened at the
    /// bottom of an estimate 97,000 pt too tall, with nothing laid out, and
    /// was taken as there: the list stayed blank. Scrolling to the space
    /// changes nothing there either, and there's no frame to go back to.
    /// Stuck like that, the list goes up to its first rows, short of where
    /// older history loads (`historyDistance`), and to the bottom from
    /// there, where SwiftUI estimates it anew.
    private func settleAtBottom(firstAnchor: CGFloat) async {
        var settle = BottomSettle(firstAnchor: firstAnchor)
        var lastCheck = Date()
        var stuck = BottomSettle.Stuck()
        while true {
            try? await Task.sleep(for: .seconds(settle.wait))
            guard !Task.isCancelled, controller.isPinnedToBottom else { return }
            guard !controller.isUserScrolling else {
                // Checked again when the gesture ends.
                controller.holdBackFollow()
                return
            }
            controller.noteClipView()
            let now = Date()
            let step = settle.check(
                waited: now.timeIntervalSince(lastCheck),
                otherScrollUnderWay: controller.scrollDriver == .programmatic,
                atBottom: controller.metrics.map { ScrollPinning.isAtBottom($0) && controller.end.isKnown } ?? false
            )
            lastCheck = now
            switch step {
            case .wait:
                continue
            case .scroll(let anchor):
                let pastTheEnd = stuck.check(controller.metrics, showsNoRows: controller.showsNoRows, endIsOutOfDate: controller.end.isOutOfDate || !controller.end.isKnown)
                if pastTheEnd, !controller.end.isKnown {
                    // The next try goes to the bottom from there.
                    position.scrollTo(y: Self.historyDistance + 200)
                } else if !scrollBackFromPastTheEnd(evenIfOutOfDate: pastTheEnd) {
                    position.scrollTo(id: DisplayItemID.end, anchor: UnitPoint(x: 0.5, y: anchor))
                }
            case .done(let settleBack):
                let pastEnd = controller.pastEndPosition
                controller.pastEndPosition = nil
                if settleBack {
                    position.scrollTo(id: DisplayItemID.end, anchor: .bottom)
                } else if pastEnd == position {
                    // Brought back by offset (`scrollBackFromPastTheEnd`),
                    // and nothing has moved the list since (Page Up, a
                    // jump): held by the space after the last row again,
                    // or the offset stays the position. Then the next
                    // change of width, as the stack estimated the rows
                    // above anew, left the list at that offset among rows
                    // from hours up the conversation: in the macOS 27.0
                    // VM, 100 to 150 ms of them as a window's edge went
                    // back out after a card had docked above the message
                    // box (and up to a second on macOS 26).
                    holdEndIfAtBottom()
                }
                return
            }
        }
    }

    private func markAllSeen() {
        if controller.unseenCount != 0 { controller.unseenCount = 0 }
    }

    private func loadOlderHistory() {
        controller.setHoldsAnchorForHistory(true)
        Task {
            await session.loadOlderHistory(for: buffer)
            // Server history (CHATHISTORY) finishes later; see the
            // isLoadingHistory observer.
            if !buffer.isLoadingHistory { releaseHistoryAnchor() }
        }
    }

    /// Keeps size changes bottom-anchored a moment longer, so rows inserted
    /// above in the same update as the loading flag clears don't shift the view.
    private func releaseHistoryAnchor() {
        Task {
            try? await Task.sleep(for: .milliseconds(300))
            if !buffer.isLoadingHistory { controller.setHoldsAnchorForHistory(false) }
        }
    }

    /// `glides`: false jumps at once, however short the trip.
    private func jumpToPresent(glides: Bool = true) {
        controller.pin()
        markAllSeen()
        controller.showsJumpToPresent = false
        // Long animated scrolls through a lazy stack land unreliably (rows
        // are estimated); animate only short trips.
        let near = controller.metrics.map { $0.distanceFromBottom < $0.containerHeight * 3 } ?? true
        let animated = glides && near && !reduceMotion
        controller.beginProgrammaticScroll(for: animated ? 0.45 : 0.15) { follow in
            if follow { scrollToBottom() } else { checkClipView() }
        }
        withAnimation(animated ? .smooth(duration: 0.35) : nil) {
            scrollToBottom(animated: animated)
        }
    }

    /// The list appeared: land where `chat.openAt` says (see `ListLanding`),
    /// or, made anew as the layout around it changed, or back from a tile
    /// folded away, where the list it replaces was reading (`handedOver`,
    /// `ListHandover`). It starts at the bottom,
    /// pinned, as far as the estimated row heights tell; every landing
    /// scrolls for real.
    private func listOpened(_ items: DisplayItems, handedOver place: ReadingPlace?) {
        // A jump asked for from elsewhere (a search result, a reply) wins.
        guard uiState.lineJump?.isFor(buffer.id) != true else { return }
        switch place {
        case .bottom:
            // Following the newest line, it goes on doing so, even with
            // First unread.
            scrollToBottom()
            return
        case .row(let id) where items.contains(where: { $0.id == id }):
            // The same row at the top, as a jump goes: at once, no flash
            // (on the Mac, once the list is laid out).
            #if os(macOS)
            landOnceLaidOut(on: id)
            #else
            scroll(to: id, at: 0, quietly: true, measuresRow: true)
            #endif
            return
        case .row, nil:
            break
        }
        let reveal = intelligence.catchUp.reveal.flatMap { $0.bufferID == buffer.id ? $0 : nil }
        let landing = ListLanding.onOpen(
            openAt: style.openAt,
            revealsCatchUpCard: reveal != nil,
            unreadTarget: ListLanding.unreadTarget(in: items, after: buffer.unreadMarkerAfter)
        )
        switch landing {
        case .catchUpCard:
            // Opened from a context menu or the palette.
            if let reveal { intelligence.catchUp.revealHandled(reveal) }
            revealCatchUpCard()
        case .unread(let target):
            landAtUnread(target)
        case .bottom:
            scrollToBottom()
        case .stay:
            break
        }
    }

    #if os(macOS)
    /// On the Mac, a list made anew goes to the reader's row once it has
    /// been laid out where it starts, at the newest line (its end laid out:
    /// `ScrollMetrics.contentEnd`). That's a frame, a few at most. A jump
    /// as the list appeared, before that first layout, missed: on macOS 26
    /// the list stopped 6 to 11 rows above the row, or at its very top; on
    /// macOS 27.0 it showed the row but reported another at the top
    /// (`onScrollTargetVisibilityChange`), or in a long channel drew no
    /// rows at all, and no scroll after it mended that. Unless something
    /// else moved the list meanwhile: a jump asked for, End, Page Up, the
    /// reader's own scroll, or a message sent.
    private func landOnceLaidOut(on id: DisplayItemID) {
        let begun = controller.programmaticScrollGeneration
        controller.handoverLanding?.cancel()
        controller.handoverLanding = Task {
            var waits = 0
            while controller.metrics?.contentEnd == nil, waits < 12, !Task.isCancelled {
                waits += 1
                try? await Task.sleep(for: .milliseconds(16))
            }
            guard !Task.isCancelled, controller.isShown, uiState.lineJump?.isFor(buffer.id) != true,
                  controller.programmaticScrollGeneration == begun, !controller.isUserScrolling else { return }
            scroll(to: id, at: 0, quietly: true)
        }
    }
    #endif

    /// Coming back to Vela: with Show newest, settle on the newest line
    /// unless the reader scrolled up.
    private func windowActivated() {
        let landing = ListLanding.onWindowActivated(
            openAt: style.openAt,
            isPinned: controller.isPinnedToBottom,
            isUserScrolling: controller.isUserScrolling
        )
        guard landing == .bottom else { return }
        markAllSeen()
        updatePill()
        scrollToBottom()
    }

    /// A catch-up filled in what you missed: with First unread, a list that
    /// was following the newest line lands on the New line (see
    /// `ListLanding.onCaughtUp`). After the lines it brought are in the
    /// list's items, which this change can come before.
    private func caughtUp() {
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(100))
            let landing = ListLanding.onCaughtUp(
                openAt: style.openAt,
                isPinned: controller.isPinnedToBottom,
                isUserScrolling: controller.isUserScrolling,
                unreadTarget: ListLanding.unreadTarget(in: controller.displayCache.items, after: buffer.unreadMarkerAfter)
            )
            if case .unread(let target) = landing { landAtUnread(target) }
        }
    }

    /// Opens a buffer with unread lines at the "New" marker (or, with the
    /// marker hidden, the first unread row), a little below the top. When
    /// everything new fits on screen this lands at the bottom and the list
    /// stays pinned.
    private func landAtUnread(_ target: DisplayItemID) {
        controller.thawStyle(around: target)
        controller.unpin()
        controller.beginProgrammaticScroll(for: 0.4) { follow in
            if follow { scrollToBottom() }
            updatePill()
        }
        position.scrollTo(id: target, anchor: UnitPoint(x: 0.5, y: 0.2))
        Task {
            // Rows above were estimated: correct once they're measured.
            // (An equal ScrollPosition is ignored, hence the nudged anchors.)
            for nudge in [0.2001, 0.2] {
                try? await Task.sleep(for: .milliseconds(60))
                guard stillHolds(target) else { return }
                #if os(iOS)
                // Measured, the whole conversation fits: it shows whole,
                // the New line with it.
                if isShortList {
                    holdShortListAtTop()
                    return
                }
                #endif
                position.scrollTo(id: target, anchor: UnitPoint(x: 0.5, y: nudge))
            }
        }
    }

    #if os(iOS)
    /// The rows, laid out to the space after the last one, fit in the
    /// list: not the stack's estimate before they're laid out, which can be
    /// far shorter than a long conversation.
    private var isShortList: Bool {
        guard let metrics = controller.metrics else { return false }
        return metrics.fitsWithoutScrolling && metrics.contentEnd != nil
    }

    /// A conversation shorter than its list (iOS): its top edge as the
    /// position, which the bottom alignment shows at the bottom, the newest
    /// line just above the message box. A row held as the position (the
    /// space after the last row at the bottom, or the New line a fifth of
    /// the way down) came on top of the room that alignment leaves above
    /// the rows, as often as not: they sat that much lower, the newest
    /// under the message box or off the screen (a short channel opened
    /// with lines unread, or with the keyboard coming up). Once the rows
    /// outgrow the list, following the newest line holds the space after
    /// the last row again (`scrollToBottom`).
    private func holdShortListAtTop() {
        controller.bottomCheck?.cancel()
        guard position.edge != .top else { return }
        position.scrollTo(edge: .top)
    }
    #endif

    /// Brings the Catch Me Up card into view: the New marker above it (or
    /// the card, once the marker has moved on or when it's hidden) near the
    /// top, so the card has room to grow beneath it.
    private func revealCatchUpCard() {
        guard let target = controller.displayCache.items.catchUpCardScrollTarget else { return }
        controller.thawStyle(around: target)
        controller.unpin()
        controller.beginProgrammaticScroll(for: 0.4) { _ in updatePill() }
        let anchor = UnitPoint(x: 0.5, y: 0.08)
        withAnimation(reduceMotion ? nil : .smooth(duration: 0.3)) {
            position.scrollTo(id: target, anchor: anchor)
        }
        Task {
            // Rows above were estimated: correct once they're measured.
            // (An equal ScrollPosition is ignored, hence the nudged anchors.)
            for nudge in [0.0801, 0.08] {
                try? await Task.sleep(for: .milliseconds(80))
                guard stillHolds(target) else { return }
                position.scrollTo(id: target, anchor: UnitPoint(x: 0.5, y: nudge))
            }
        }
    }

    /// Before VoiceOver goes to a rotor's entry: brings its row into view
    /// when it isn't (the lazy stack builds rows only near what's shown),
    /// as a jump to a line does, at once and without the flash.
    private func revealForRotor(_ lineID: UUID) {
        let id = DisplayItemID.line(lineID)
        guard !controller.visibleIDs.contains(id) else { return }
        scroll(toLine: lineID, quietly: true)
    }

    /// Find in Conversation's current match: into view only when its row
    /// isn't on screen, in the middle, gliding when it's near (unless
    /// Reduce Motion is on), without the flash a jump has.
    private func revealFindMatch(_ lineID: UUID) {
        guard controller.visibleIDs.contains(.line(lineID)) else {
            scroll(toLine: lineID, flashes: false)
            return
        }
        // Its row is on screen, at least half of it: the text may still be
        // cut off (a tall preview's message, its top out of view). Once
        // the text is laid out, to the middle if it isn't all in view.
        Task { @MainActor in
            for _ in 0..<15 {
                try? await Task.sleep(for: .milliseconds(20))
                guard find?.currentMatch?.line == lineID, !controller.isUserScrolling else { return }
                guard let distance = controller.findMatchScrollDistance(for: lineID) else { continue }
                if abs(distance) > 0.5 { scrollFindMatch(by: distance) }
                return
            }
        }
    }

    /// Moves the list `distance` points for the current match, gliding
    /// unless Reduce Motion is on.
    private func scrollFindMatch(by distance: CGFloat) {
        guard let offset = controller.clipMinY ?? controller.metrics?.visibleMinY else { return }
        if distance < 0 { controller.unpin() }
        controller.beginProgrammaticScroll(for: reduceMotion ? 0.2 : 0.45, followsNearBottom: false) { follow in
            if follow { scrollToBottom() }
            updatePill()
        }
        withAnimation(reduceMotion ? nil : .smooth(duration: 0.3)) {
            position.scrollTo(y: max(0, offset + distance))
        }
    }

    /// Find in Conversation, when it's open on this conversation.
    private var find: ConversationFindModel? {
        guard let find = uiState.conversationFind, find.bufferID == buffer.id else { return nil }
        return find
    }

    /// Where `controller`'s list is reading, for the list that takes its
    /// place (`ListHandover`): following the newest line, or the row at
    /// the top.
    private static func readingPlace(of controller: MessageListController) -> ReadingPlace? {
        if controller.isPinnedToBottom { return .bottom }
        return controller.topVisibleID.map(ReadingPlace.row)
    }

    /// Jumps to a line (a reply's quote, a notification, a search result)
    /// and flashes it. `quietly`: for VoiceOver's rotors, which go to the
    /// row as soon as this returns: no glide, no flash. `flashes`: false
    /// for Find in Conversation, whose highlight already marks the line.
    private func scroll(toLine lineID: UUID, quietly: Bool = false, flashes: Bool = true) {
        guard controller.displayCache.items.contains(where: { $0.id == .line(lineID) }) else { return }
        // A jump for this list is taken; another tile's waits for its list.
        if uiState.lineJump?.isFor(buffer.id) == true { uiState.lineJump = nil }
        scroll(to: .line(lineID), at: 0.5, quietly: quietly)
        if !quietly && flashes { controller.flash(lineID, reduceMotion: reduceMotion) }
    }

    /// Jumps to a row, with its anchor `anchorY` of the way down the list
    /// (0.5 centers it, 0 puts it at the top). `quietly`: at once, never
    /// gliding. `holdsPlace`: nothing pins the list meanwhile
    /// (`ScrollPinning.holdPlace`). `measuresRow`: the row's own frame has
    /// the last word (`correctLanding`), for a place kept as the layout
    /// changes.
    private func scroll(to id: DisplayItemID, at anchorY: CGFloat, quietly: Bool, holdsPlace: Bool = false, measuresRow: Bool = false) {
        let items = controller.displayCache.items
        guard let targetIndex = items.firstIndex(where: { $0.id == id }) else { return }
        controller.thawStyle(around: id)
        let anchor = UnitPoint(x: 0.5, y: anchorY)
        controller.unpin()
        controller.beginProgrammaticScroll(holdsPlace: holdsPlace) { follow in
            if follow { scrollToBottom() }
            updatePill()
        }
        let anchorIndex = controller.topVisibleID.flatMap { visible in items.lastIndex { $0.id == visible } }
        let near = anchorIndex.map { abs($0 - targetIndex) <= 40 } ?? false
        if near && !reduceMotion && !quietly {
            withAnimation(.smooth(duration: 0.35)) {
                position.scrollTo(id: id, anchor: anchor)
            }
            Task {
                try? await Task.sleep(for: .milliseconds(450))
                releaseJumpTarget(id)
            }
        } else {
            // Far away rows have estimated heights: jump, then correct once
            // the rows around the target have been laid out.
            // (An equal ScrollPosition is ignored, hence the nudged anchors.)
            if measuresRow { controller.landingRow = id }
            position.scrollTo(id: id, anchor: anchor)
            let nudged = anchorY >= 0.5 ? anchorY - 0.001 : anchorY + 0.001
            Task {
                defer { if measuresRow { controller.landingRowLanded(id) } }
                for nudge in [nudged, anchorY, nudged] {
                    try? await Task.sleep(for: .milliseconds(50))
                    guard stillHolds(id) else { return }
                    position.scrollTo(id: id, anchor: UnitPoint(x: 0.5, y: nudge))
                }
                if measuresRow {
                    await correctLanding(on: id, at: anchorY, holdsPlace: holdsPlace)
                    releaseJumpTarget(id)
                    return
                }
                try? await Task.sleep(for: .milliseconds(100))
                releaseJumpTarget(id)
            }
        }
    }

    /// A jump to a row in a list whose rows above it aren't laid out yet (a
    /// list just made as an iPhone turned, say) goes where their estimated
    /// heights put the row, and SwiftUI keeps going there: on a Pro Max
    /// turned back upright, the row came back 357 points down, and neither
    /// the nudges nor another jump moved it. On the Mac, the row a live
    /// resize held at the top (`holdPlaceThroughWidthChange`, `dragChanged`)
    /// came back six rows down on macOS 26, and a jump to it left the list
    /// where it was; a restyle by the window's size (`sizeRestyled`) lays
    /// the rows above it out anew as well. The row's own frame, once it's
    /// laid out (`ListLandingProbe`), says where it is: the list goes there
    /// by its offset, as often as the frame moves, a few times at most. Only
    /// while nothing else has moved the list: the position still holds the
    /// row, or the offset this put there, and no drag holds a row
    /// (`dragHoldsRow`).
    private func correctLanding(on id: DisplayItemID, at anchorY: CGFloat, holdsPlace: Bool) async {
        var lastGoal: CGFloat?
        for _ in 0..<6 {
            let held = position.viewID(type: DisplayItemID.self)
            guard !Task.isCancelled, held == id || (held == nil && lastGoal != nil),
                  !controller.isPinnedToBottom, !controller.isUserScrolling, !controller.dragHoldsRow,
                  let metrics = controller.metrics else { return }
            if let frame = controller.landingRowFrame {
                // At the top, by its own frame: the row at the top, whatever
                // SwiftUI's last report of the rows in view said.
                if anchorY == 0, abs(frame.minY - metrics.visibleMinY) <= 1 { controller.rowLandedAtTop(id) }
                // The anchor's point of the row on the anchor's point of
                // the list (a `UnitPoint`, as `scrollTo(id:anchor:)` goes).
                let goal = min(max(0, frame.minY + anchorY * (frame.height - metrics.containerHeight)),
                               max(0, metrics.contentHeight - metrics.containerHeight))
                controller.landingMiss = goal - metrics.visibleMinY
                guard abs(goal - metrics.visibleMinY) > 1, goal != lastGoal else { return }
                lastGoal = goal
                controller.beginProgrammaticScroll(holdsPlace: holdsPlace) { follow in
                    if follow { scrollToBottom() }
                    updatePill()
                }
                position.scrollTo(y: goal)
            }
            try? await Task.sleep(for: .milliseconds(50))
        }
    }

    /// A landing's corrections go on only while nothing else has moved the
    /// list since: the position still holds the row it went to, and the
    /// reader isn't scrolling or following the newest line. A message sent,
    /// End, Page Up or another jump in the meantime wins. Corrections that
    /// went on regardless pulled the list back to the row after a send had
    /// taken it to the newest line, and the list then followed again: a
    /// tug of war. On macOS 26 most of the freezes left after dropping the
    /// size-change anchor came within a moment of a jump
    /// (`MessageListFuzzTests`). A drag that holds a row wins as well, even
    /// one holding the same row (`dragHoldsRow`).
    private func stillHolds(_ id: DisplayItemID) -> Bool {
        position.viewID(type: DisplayItemID.self) == id && !controller.isPinnedToBottom && !controller.isUserScrolling
            && !controller.dragHoldsRow
    }

    /// Once a jump to a line has landed, the scroll position holds where the
    /// list is rather than the line: SwiftUI keeps placing a line it holds
    /// as the list changes size, and on macOS 26 it misplaces it (the
    /// composer growing three lines moved a reader who'd jumped back by four
    /// messages). Only if nothing else has taken over the position since.
    /// Where the clip view shows the list (`ClipViewSync.shown`).
    private func releaseJumpTarget(_ id: DisplayItemID) {
        guard position.viewID(type: DisplayItemID.self) == id, !controller.isPinnedToBottom,
              !controller.isUserScrolling, !controller.dragHoldsRow, let metrics = controller.shownMetrics else { return }
        position.scrollTo(y: metrics.visibleMinY)
    }

    // MARK: Keyboard

    private var keyboardScrolling: MessageListScrolling {
        MessageListScrolling(
            reveal: { id, edge in reveal(id, from: edge) },
            scroll: { scroll, animated in keyboardScroll(scroll, glides: animated) }
        )
    }

    /// Page Up, Page Down, Home and End in the message box (or in the
    /// messages, with nothing there to select), and Esc in the message box.
    /// `glides`: false jumps at once (the selection's trips).
    private func keyboardScroll(_ scroll: MessageListScroll, glides: Bool = true) {
        switch scroll {
        case .pageUp: scrollPage(up: true, glides: glides)
        case .pageDown: scrollPage(up: false, glides: glides)
        case .top: scrollToTop(glides: glides)
        case .present: jumpToPresent(glides: glides)
        }
    }

    /// A page up or down, less `KeyboardPaging.overlap`, so the line at the
    /// edge stays in view. A page down that reaches the newest line jumps
    /// to the present, which follows new lines again.
    ///
    /// From where the clip view shows the list, the page the reader sees.
    /// SwiftUI's report can be out of step with it (`ClipViewSync.shown`),
    /// and a page up from there and a page back down stopped short of the
    /// bottom it started from: the newest line under the bottom edge, and
    /// the list no longer following.
    private func scrollPage(up: Bool, glides: Bool) {
        guard let metrics = controller.shownMetrics, !metrics.fitsWithoutScrolling else { return }
        let page = KeyboardPaging.distance(containerHeight: metrics.containerHeight)
        if up {
            guard metrics.visibleMinY > 0.5 else { return }
            scrollAway(toY: max(0, metrics.visibleMinY - page), glides: glides)
        } else if metrics.distanceFromBottom <= page {
            jumpToPresent(glides: glides)
        } else {
            scrollAway(toY: metrics.visibleMinY + page, glides: glides)
        }
    }

    /// Home: the oldest line loaded, at the top, from where older history
    /// loads as it does when scrolling there.
    private func scrollToTop(glides: Bool) {
        guard let metrics = controller.shownMetrics, !metrics.fitsWithoutScrolling, metrics.visibleMinY > 0.5 else { return }
        if let first = controller.displayCache.items.first { controller.thawStyle(around: first.id) }
        controller.unpin()
        // Long animated scrolls through a lazy stack land unreliably (rows
        // are estimated); animate only short trips.
        let animated = glides && metrics.visibleMinY < metrics.containerHeight * 3 && !reduceMotion
        controller.beginProgrammaticScroll(for: animated ? 0.45 : 0.15) { follow in
            if follow { scrollToBottom() }
            updatePill()
        }
        withAnimation(animated ? .smooth(duration: 0.3) : nil) {
            position.scrollTo(edge: .top)
        }
    }

    /// Scrolls to an offset the reader asked for: like their own scrolling,
    /// it stops following the newest line unless it ends near it
    /// (`ScrollPinning.settle()`).
    private func scrollAway(toY y: CGFloat, glides: Bool) {
        controller.unpin()
        let animated = glides && !reduceMotion
        controller.beginProgrammaticScroll(for: animated ? 0.4 : 0.15) { follow in
            if follow { scrollToBottom() }
            updatePill()
        }
        withAnimation(animated ? .smooth(duration: 0.25) : nil) {
            position.scrollTo(y: y)
        }
    }

    /// Brings the row the keyboard selected into view, as little as it
    /// takes. Out of view (it may not be laid out), the list first scrolls
    /// near it by id, bringing it in at `edge` (the way the selection went).
    /// Then, once it's drawn with its selection, its anchor
    /// (`SelectedRowAnchor`) says exactly how far it's cut off, if at all,
    /// and the list moves by that much: row heights on the way may have
    /// been estimates.
    private func reveal(_ id: DisplayItemID, from edge: VerticalEdge) {
        let inView = controller.visibleIDs.contains(id)
        // A row in view, but cut off, with the list following the newest
        // line: the list follows until the first correction.
        var wasFollowing = inView && followsNewest
        if !inView { scrollNear(id, at: edge) }
        Task {
            var corrections = 0
            for attempt in 1...24 {
                try? await Task.sleep(for: .milliseconds(inView ? 20 : 40))
                if !followsNewest { wasFollowing = false }
                guard controller.selection?.id == id, !controller.isUserScrolling, wasFollowing || !followsNewest else { return }
                guard let distance = controller.selectedRowScrollDistance() else {
                    // Still not laid out where the first scroll left it:
                    // once more by its id, then nearer by offset.
                    if attempt == 3 {
                        scrollNear(id, at: edge)
                    } else if attempt > 3 {
                        scrollTowards(id, at: edge)
                    }
                    continue
                }
                guard abs(distance) > 0.5, corrections < 3 else { return }
                corrections += 1
                wasFollowing = false
                scrollSelection(by: distance)
            }
        }
    }

    /// The list went back to following the newest line (a message sent,
    /// End): a reveal's corrections stand down rather than pull it back to
    /// the selected row, as a jump's do (`stillHolds`).
    private var followsNewest: Bool {
        controller.isPinnedToBottom && position.viewID(type: DisplayItemID.self) == .end
    }

    /// Scrolls the selected row `id`, out of view, to the top or bottom edge
    /// of the list. A collapsed join/part run is reached through the message
    /// beside it: SwiftUI places a run scrolled to by id a row off.
    private func scrollNear(_ id: DisplayItemID, at edge: VerticalEdge) {
        let target = MessageSelection.scrollTarget(for: id, toward: edge, in: controller.displayCache.items)
        controller.thawStyle(around: target)
        if edge == .top { controller.unpin() }
        controller.beginProgrammaticScroll(for: 0.3, followsNearBottom: false) { follow in
            if follow { scrollToBottom() }
            updatePill()
        }
        let y: CGFloat = edge == .top ? 0 : 1
        var moved = position
        moved.scrollTo(id: target, anchor: UnitPoint(x: 0.5, y: y))
        // An equal ScrollPosition is ignored (the same row, scrolled to
        // before): nudge the anchor.
        if moved == position { moved.scrollTo(id: target, anchor: UnitPoint(x: 0.5, y: edge == .top ? 0.0001 : 0.9999)) }
        position = moved
    }

    /// Scrolls the selected row `id` to about where it is, by offset: as far
    /// from the rows in view as the rows between are high on average.
    /// SwiftUI on macOS 26 now and then takes a row scrolled to by its id
    /// thousands of points from where it is, and leaves the list there
    /// however often it's asked: the selection was gone from view, and
    /// stayed gone. Each try starts from the rows the last one brought into
    /// view, so it closes in on the row. Once no offset gets nearer, by its
    /// id again: SwiftUI's estimate of the rows above can be so short that
    /// the list's top, offset 0, is still below the row, and from there it
    /// gets the row right. (By its id any sooner, it can go astray again.)
    private func scrollTowards(_ id: DisplayItemID, at edge: VerticalEdge) {
        let items = controller.displayCache.items
        guard let metrics = controller.shownMetrics, !items.isEmpty,
              let target = MessageSelection.index(of: id, in: items),
              let offset = KeyboardPaging.offset(
                  toRow: target,
                  rowsInView: controller.visibleIDs.compactMap { MessageSelection.index(of: $0, in: items) },
                  rows: items.count,
                  metrics: metrics
              ), abs(offset - metrics.visibleMinY) > 1 else {
            scrollNear(id, at: edge)
            return
        }
        if offset < metrics.visibleMinY { controller.unpin() }
        controller.beginProgrammaticScroll(for: 0.3, followsNearBottom: false) { follow in
            if follow { scrollToBottom() }
            updatePill()
        }
        position.scrollTo(y: offset)
    }

    /// Moves the list `distance` points (down when positive) to show the
    /// selected row whole. Up from the bottom, the list stops following
    /// the newest line, unless it ends right at it: following from just
    /// above it would cut the row off again
    /// (`ScrollPinning.settle(followsNearBottom:)`).
    private func scrollSelection(by distance: CGFloat) {
        // From where the clip view shows the list, as the distance was
        // measured (`ClipViewSync`).
        guard let offset = controller.clipMinY ?? controller.metrics?.visibleMinY else { return }
        if distance < 0 { controller.unpin() }
        controller.beginProgrammaticScroll(for: 0.2, followsNearBottom: false) { follow in
            if follow { scrollToBottom() }
            updatePill()
        }
        position.scrollTo(y: max(0, offset + distance))
    }
}

/// How far Page Up and Page Down move the list.
nonisolated enum KeyboardPaging {
    /// What stays in view of the page before: about two lines.
    static let overlap: CGFloat = 40

    static func distance(containerHeight: CGFloat) -> CGFloat {
        max(containerHeight - overlap, containerHeight / 2)
    }

    /// Where the list has to be to show row `target` of `rows`, going by the
    /// rows in view and the average height of a row; nil when none are in
    /// view, or the row is one of them.
    static func offset(toRow target: Int, rowsInView: [Int], rows: Int, metrics: ScrollMetrics) -> CGFloat? {
        guard rows > 0, let first = rowsInView.min(), let last = rowsInView.max(), target < first || target > last else { return nil }
        let between = target < first ? target - first : target - last
        let offset = metrics.visibleMinY + CGFloat(between) * metrics.contentHeight / CGFloat(rows)
        return min(max(0, offset), max(0, metrics.contentHeight - metrics.containerHeight))
    }
}

/// Tells the list when its tile's size, not the person, changed how its
/// messages look (`ChatStyle.ownShape`): the style or spacing shown moved
/// while their own stayed. A change of their own, in Settings or from a
/// preset, goes as it always has. Reads the style in a body of its own,
/// beside the list's, and nothing in a run with the window sizes off.
///
/// Not gated on Fit layouts to the window: while it's off nothing is
/// sized, so the style shown is always the person's own and nothing here
/// fires, except as the switch itself turns, when Columns comes back (or
/// goes) with their own unchanged, and the reader's place is kept as in a
/// resize. The same view either way, so the list is never made anew.
private struct KeepsPlaceThroughSizeRestyle: ViewModifier {
    let isAvailable: Bool
    let restyled: () -> Void
    @Environment(\.chatStyle) private var style

    private struct Shapes: Equatable {
        var shown: ChatStyle.MessageShape
        var own: ChatStyle.MessageShape
    }

    func body(content: Content) -> some View {
        if isAvailable {
            content.onChange(of: Shapes(shown: style.shape, own: style.ownShape ?? style.shape)) { old, new in
                if old.own == new.own, old.shown != new.shown { restyled() }
            }
        } else {
            content
        }
    }
}

/// Hands the list's controller what its tile lets move and play
/// (`TileMotion`), from a body of its own: the list's body never reads it,
/// so switching tiles doesn't run that body.
private struct MessageListMotionReader: View {
    @Environment(\.tileMotion) private var tileMotion
    let controller: MessageListController

    var body: some View {
        Color.clear
            .onChange(of: tileMotion, initial: true) { _, motion in
                controller.tileMotion = motion
            }
    }
}

/// The frame of the row a landing is going to, in the list's content
/// (`MessageListView.correctLanding`): on that row only, and only while it
/// lands.
private struct ListLandingProbe: View {
    let controller: MessageListController
    let row: DisplayItemID

    var body: some View {
        Color.clear
            .onGeometryChange(for: CGRect.self, of: { $0.frame(in: .named(MessageListView.contentSpace)) }) { frame in
                controller.landingRowLaidOut(row, at: frame)
            }
    }
}

/// A conversation shorter than the list sits at its bottom, on the message
/// box, as in Messages: on iOS, the rows are laid out at the bottom of
/// something as tall as the list, which a taller conversation outgrows.
/// The Mac aligns them with the scroll view's own anchor instead
/// (`defaultScrollAnchor(.bottom, for: .alignment)`).
///
/// Not that anchor on iOS. With it, on iOS 26, the lazy stack could keep
/// from settling: after a drag up that left a tall row (a GIF, a video's
/// player) at the list's bottom edge, it laid out the rows below that edge
/// and dropped them again on every pass, at 100% CPU, until the next
/// scroll. None of Vela's code ran, and the scroll geometry didn't change.
/// It seems the stack placed its rows from the bottom of its estimated
/// height, which changes with every row it measures; the same feedback
/// froze macOS 26 in a short conversation (`ListStackChoice`). It spun in
/// 9 of 46 launches of the demo with an accessibility client reading the
/// screen (XCUITest), and in none of 47 without the anchor (27 with it
/// switched off, 20 with this). Letting go of the anchor once the rows ran
/// past the list wasn't enough: 1 of 31 still spun, perhaps because the
/// stack was first laid out with it.
///
/// Nothing in it runs per row or per frame: it's laid out with the stack,
/// and the empty space is as tall as the list, whatever the rows.
private struct ListBottomAlignment: ViewModifier {
    func body(content: Content) -> some View {
        #if os(iOS)
        ZStack(alignment: .bottomLeading) {
            Color.clear
                .containerRelativeFrame(.vertical)
            content
        }
        #else
        content
        #endif
    }
}

/// The list's scroll position, applied in a body of its own. SwiftUI
/// writes the position back as the list scrolls, and the body that applies
/// it runs again each time; applied in the list's body, that was the whole
/// list (every row compared, the environment rebuilt) on nearly every frame.
private struct ListScrollPosition: ViewModifier {
    @Binding var position: ScrollPosition

    func body(content: Content) -> some View {
        content.scrollPosition($position)
    }
}

extension ScrollMetrics {
    init(_ geometry: ScrollGeometry) {
        self.init(
            visibleMinY: geometry.visibleRect.minY,
            visibleMaxY: geometry.visibleRect.maxY,
            contentHeight: geometry.contentSize.height,
            containerHeight: geometry.containerSize.height,
            // The reader's place is kept through a new width: on iOS by
            // putting the row at the top back (`widthChanged`), on the Mac by
            // holding it until the width holds still
            // (`holdPlaceThroughWidthChange`).
            containerWidth: geometry.containerSize.width
        )
    }
}

/// A spinner while older history loads, or a quiet note at the very start.
private struct HistoryHeader: View {
    @Environment(\.theme) private var theme
    @Environment(\.chatStyle) private var style
    let buffer: BufferModel
    let title: String

    var body: some View {
        if buffer.isLoadingHistory {
            ProgressView()
                .controlSize(.small)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .accessibilityLabel("Loading older messages")
        } else if !buffer.hasMoreHistory, !buffer.lines.isEmpty {
            Text("This is the beginning of \(title)")
                .font(style.font(size: max(10, style.fontSize - 2)))
                .foregroundStyle(theme[ThemeKey.chatSecondaryForeground])
                .frame(maxWidth: .infinity)
                .padding(.top, 18)
                .padding(.bottom, 4)
        } else {
            Color.clear.frame(height: 6)
        }
    }
}

/// Floating "Jump to Present" button shown while scrolled up.
private struct JumpToPresentPill: View {
    @Environment(\.theme) private var theme
    let count: Int
    let action: () -> Void

    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Text("Jump to Present")
                if count > 0 {
                    Text("·")
                    Text(count == 1 ? "1 new" : "\(count) new")
                        .monospacedDigit()
                }
                Image(systemName: "arrow.down")
                    .font(.ui(size: 11, weight: .bold))
            }
            .font(.ui(size: 12, weight: .semibold))
            .foregroundStyle(theme[ThemeKey.accentForeground])
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
            .background(Capsule().fill(theme[ThemeKey.accent]))
            .overlay(Capsule().fill(hovering ? theme[ThemeKey.accentForeground].opacity(0.1) : .clear))
            .devTag(
                "Jump to Present",
                tokens: [ThemeKey.accent, ThemeKey.accentForeground],
                font: .system(size: 12, weight: .semibold),
                padding: EdgeInsets(top: 7, leading: 14, bottom: 7, trailing: 14)
            )
            .shadow(color: theme[ThemeKey.windowBackground].opacity(theme.kind == .dark ? 0.5 : 0.2), radius: 6, y: 2)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help("Jump to the newest messages")
        .accessibilityLabel(count > 0 ? "Jump to Present, \(count) new messages" : "Jump to Present")
    }
}

/// Find in Conversation on the list: where it looks (the lines as the list
/// shows them), and bringing the current match into view.
private struct FindHooks: ViewModifier {
    let find: ConversationFindModel?
    let controller: MessageListController
    let reveal: (UUID) -> Void

    func body(content: Content) -> some View {
        content
            .onChange(of: find?.id, initial: true) { _, _ in
                find?.lineSource = { [controller] in controller.findableLines() }
                find?.linesAttached()
            }
            .onChange(of: find?.scrollRequest) { _, request in
                if let request { reveal(request.line) }
            }
    }
}
