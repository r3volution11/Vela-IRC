// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI
import VelaCore
import VelaIRC
import VelaStore

// The main window's cards about Vela as a whole (`WindowNotice`): which
// could show, when the window is calm enough for one, what each says and
// does, and where it goes in the conversation.

/// Demo mode's notice flags, for renders and UI tests.
@MainActor
enum NoticeDemo {
    /// `--history-kept`: Vela kept this device's history as it updated, so
    /// its card comes (the demo has no history to keep).
    static var historyKept: Bool { ProcessInfo.processInfo.arguments.contains("--history-kept") }

    /// `--size-card-stays`: the window size's card stays until it's
    /// answered, as with VoiceOver on, for UI tests and shots that take
    /// longer than its few moments.
    static var sizeCardStays: Bool {
        let arguments = ProcessInfo.processInfo.arguments
        return arguments.contains("--demo") && arguments.contains("--size-card-stays")
    }
}

/// The cards that could show in the main window now, status first.
@MainActor
enum WindowNoticeCandidates {
    static func current(app: AppModel, uiState: UIState) -> [WindowNotice] {
        var notices: [WindowNotice] = []
        if WindowNotices.historyKeptApplies(record: app.launchRecord, historySaved: app.settings[.historySave], version: AppModel.appVersion) {
            notices.append(.historyKept)
        }
        if app.setupGuide.showsUpgradeOffer {
            notices.append(.setupOffer)
        }
        if let offer = sizeSwitch(app: app, sizes: uiState.windowSizes) {
            notices.append(.sizeSwitch(offer))
        }
        return notices
    }

    /// The window size's card, while a conversation on screen shows another
    /// message style than the person's because of its size: Vela's pick
    /// (Modern for Columns in a Narrow tile, or a Medium one its text
    /// doesn't fit), not one they chose for the size. About the active
    /// tile when it's one of them (the card goes there), otherwise the
    /// first in reading order. Nothing while the window sizes are off, or
    /// for anyone not in Columns (the only style Vela switches).
    ///
    /// It comes by the tiles' sizes once they've settled
    /// (`WindowSizes.settledTiles`), so never during a drag, nor in the pass
    /// that restyles; and it goes by their sizes a frame after they commit
    /// (`WindowSizes.steppedTiles`), so it goes with Columns, a frame after
    /// it comes back, even mid-drag (the decision of Dec 26, #144). Nor does
    /// it move to another tile during a drag: moving there is coming there.
    static func sizeSwitch(app: AppModel, sizes: WindowSizes) -> SizeSwitchOffer? {
        guard sizes.isActive else { return nil }
        let own = app.settings[.chatLayout]
        guard own == .columns else { return nil }
        let chosen = BySizeChoices(settings: app.settings).messageStyle
        // Vela's pick at `size`, where it isn't the person's own.
        func switched(at size: TileSize?) -> ChatLayout? {
            guard let size, chosen.choice(at: size.size) == nil else { return nil }
            let shown = WindowSizeRules.messageStyle(own: own, at: size, chosen: chosen)
            return shown == own ? nil : shown
        }
        func comes(for tile: Tile) -> SizeSwitchOffer? {
            guard tile.bufferID != nil, let size = sizes.settledTiles[tile.id], let shown = switched(at: size) else { return nil }
            return SizeSwitchOffer(size: size.size.width, own: own, shown: shown, tile: tile.id)
        }
        func offer(for tile: Tile) -> SizeSwitchOffer? {
            guard let offer = comes(for: tile), switched(at: sizes.steppedTiles[tile.id]) != nil else { return nil }
            return offer
        }
        let tiles = app.screenTiles
        let active = app.activeTileID
        if let tile = tiles.first(where: { $0.id == active }) {
            if let offer = offer(for: tile) { return offer }
            if sizes.isLive, comes(for: tile) != nil { return nil }
        }
        guard var first = tiles.lazy.compactMap(offer(for:)).first else { return nil }
        first.tile = nil
        return first
    }

    /// Nobody's typing, and nothing is over the conversation: no sheet, no
    /// palette, no popover, no question waiting, no setup guide; on iPhone
    /// and iPad no panel and no keyboard.
    static func isCalm(app: AppModel, uiState: UIState, now: Date = Date()) -> Bool {
        if let typed = uiState.lastTypedAt, now.timeIntervalSince(typed) < WindowNotices.settleDelay { return false }
        // A resize or a turn still going.
        if uiState.windowSizes.isLive { return false }
        if app.setupGuide.isShowing || NickQuestion.asking(app: app, uiState: uiState) != nil { return false }
        if uiState.commandPalette != nil || uiState.commandField != nil || uiState.isActivityShown { return false }
        if uiState.isShowingSheetWithWork || uiState.joinChannelNetwork != nil || uiState.channelConfirmation != nil
            || uiState.historyDialog != nil || uiState.networkPendingRemoval != nil || uiState.updateChannelSwitch != nil
            || uiState.linkQuickConnect != nil {
            return false
        }
        #if os(iOS)
        if uiState.coversConversation || uiState.compactPanel != nil || uiState.focusedArea == .messageBox { return false }
        #endif
        return true
    }
}

extension View {
    /// The main window's cards: works out which shows, once the launch
    /// settles and the window is calm, and on iPhone and iPad at the
    /// accessibility text sizes presents it as a sheet. Also the taken
    /// nickname's question as a sheet where the conversation is the screen.
    func windowNotices() -> some View {
        modifier(WindowNoticeDriver())
    }
}

private struct WindowNoticeDriver: ViewModifier {
    @Environment(AppModel.self) private var app
    @Environment(UIState.self) private var uiState
    #if os(iOS)
    @Environment(\.dynamicTypeSize) private var typeSize
    #endif

    func body(content: Content) -> some View {
        let notices = app.notices
        let candidates = WindowNoticeCandidates.current(app: app, uiState: uiState)
        content
            .onAppear { notices.windowAppeared() }
            // Waits for a calm moment, checking about once a second while
            // something could still show this launch.
            .task(id: DriverKey(candidates: candidates, shown: notices.shown, answers: notices.answers, sizeCardTile: Self.sizeCardTile(in: candidates))) {
                notices.update(candidates: candidates, isCalm: WindowNoticeCandidates.isCalm(app: app, uiState: uiState))
                while !Task.isCancelled, notices.shown == nil, notices.mayShow(candidates) {
                    try? await Task.sleep(for: .seconds(1))
                    guard !Task.isCancelled else { return }
                    notices.update(candidates: candidates, isCalm: WindowNoticeCandidates.isCalm(app: app, uiState: uiState))
                }
            }
            // The size card, no longer applying: it goes once it has faded
            // out (`WindowNoticeCard`), where it was, and with no card (a
            // sheet) too.
            .task(id: notices.leaving) {
                guard let leaving = notices.leaving else { return }
                await SizeSwitchCardTimer.leave(leaving, sizes: uiState.windowSizes) { notices.left(leaving) }
            }
            // A question put off with Not Now comes back when you go back
            // to its console, not as you move between tiles.
            .onChange(of: app.selectedBufferID) { _, selected in
                uiState.nickQuestionSelectionChanged(to: selected, app: app)
            }
            .onChange(of: app.shownBufferIDs) { old, new in
                uiState.nickQuestionScreenChanged(from: old, to: new, app: app)
            }
            #if os(iOS)
            .sheet(isPresented: Binding(
                get: { touchCard != nil },
                set: { if !$0, let notice = touchCard { WindowNoticeActions(app: app, uiState: uiState).dismissed(notice) } }
            )) {
                if let notice = touchCard {
                    WindowNoticeTouchSheet(notice: notice)
                        .sheetCorners()
                        .takesKeysFromBehind()
                }
            }
            .sheet(isPresented: Binding(
                get: { touchNickSession != nil },
                set: { if !$0, let session = touchNickSession, let request = session.nickRequest { uiState.putOffNickQuestion(session: session.id, request: request) } }
            )) {
                if let session = touchNickSession, let request = session.nickRequest {
                    NickRequestTouchSheet(session: session, request: request)
                        .sheetCorners()
                        .takesKeysFromBehind()
                }
            }
            #endif
    }

    #if os(iOS)
    /// At the accessibility text sizes no card fits beside the messages: the
    /// card comes as a sheet.
    private var touchCard: WindowNotice? {
        // A sheet doesn't fade: no longer applying, it goes at once.
        guard typeSize.isAccessibilitySize, let shown = app.notices.shown, shown != app.notices.leaving,
              !uiState.coversConversation else { return nil }
        return shown
    }

    /// The taken nickname's question, as a sheet: on iPhone and in a narrow
    /// iPad window (the conversation is the screen), and at the
    /// accessibility text sizes. Elsewhere it's a sheet over the console
    /// alone (`NoticePaneSheet`).
    private var touchNickSession: NetworkSession? {
        guard uiState.isCompactLayout || typeSize.isAccessibilitySize,
              !uiState.coversConversation, uiState.compactPanel == nil, !app.setupGuide.isShowing else { return nil }
        return NickQuestion.asking(app: app, uiState: uiState)
    }
    #endif

    private struct DriverKey: Equatable {
        var candidates: [WindowNotice]
        var shown: WindowNotice?
        var answers: Int
        /// The tile the size card is about, which its offer's equality
        /// leaves out: so the card follows the active tile.
        var sizeCardTile: TileID?
    }

    private static func sizeCardTile(in candidates: [WindowNotice]) -> TileID? {
        for case .sizeSwitch(let offer) in candidates { return offer.tile }
        return nil
    }
}

/// What each card's buttons do. Any of them answers it, for good on this
/// device.
@MainActor
struct WindowNoticeActions {
    let app: AppModel
    let uiState: UIState
    #if os(macOS)
    var openSettings: (() -> Void)?
    #endif

    /// The card went without a button (a sheet swiped away): as Not Now,
    /// or OK for status, or the size card's ×.
    func dismissed(_ notice: WindowNotice) {
        if notice == .setupOffer { app.setupGuide.dismissUpgradeOffer() }
        app.notices.answer(notice)
    }

    /// The size card went by itself, unanswered (`SizeSwitchCardTimer`).
    func timedOut(_ notice: WindowNotice) {
        app.notices.timedOut(notice)
    }

    func primary(_ notice: WindowNotice) -> NoticeButton {
        switch notice {
        case .sizeSwitch(let offer):
            let own = TimestampPositionRows.name(of: offer.own)
            return NoticeButton("Keep \(own)", hint: "Goes back to \(own) in windows this size, and remembers it.") {
                // Back at once, in one commit: a size's switch never
                // animates.
                var transaction = Transaction(animation: nil)
                transaction.disablesAnimations = true
                withTransaction(transaction) {
                    app.settings[.chatLayoutBySize(offer.size)] = MessageStyleBySize(rawValue: offer.own.rawValue) ?? .automatic
                }
                app.notices.answer(notice)
            }
        case .historyKept:
            return NoticeButton("OK") { app.notices.answer(notice) }
        case .setupOffer:
            return NoticeButton("Customize Appearance", hint: "Opens the theme, layout, text size and sidebar, a page at a time.") {
                app.notices.answer(notice)
                SetupGuideLaunch.open(.look, app: app, uiState: uiState)
            }
        }
    }

    func secondary(_ notice: WindowNotice) -> NoticeButton {
        switch notice {
        case .sizeSwitch:
            return NoticeButton("Layout Settings…", hint: "Opens Settings → Messages.") {
                app.notices.answer(notice)
                open(.messagesBySize)
            }
        case .historyKept:
            return NoticeButton("Open History Settings", hint: "Opens Settings → Messages → History.") {
                app.notices.answer(notice)
                open(SettingsReveal(pane: .messages, section: HistorySection.revealID))
            }
        case .setupOffer:
            return NoticeButton("Not Now", hint: "You can find it later in Settings → Presets.") {
                app.setupGuide.dismissUpgradeOffer()
                app.notices.answer(notice)
            }
        }
    }

    /// The size card's ×: keeps what Vela picked, and puts the card away
    /// for good for this size and style.
    func close(_ notice: WindowNotice) -> NoticeButton? {
        guard case .sizeSwitch(let offer) = notice else { return nil }
        return NoticeButton("Close", hint: "Keeps \(TimestampPositionRows.name(of: offer.shown)) in windows this size.") {
            app.notices.answer(notice)
        }
    }

    /// The choice that changes nothing, for the VoiceOver escape gesture on
    /// a card (and Esc on the size card): OK for status, Not Now for an
    /// offer, × on the size card.
    func safeChoice(_ notice: WindowNotice) -> NoticeButton {
        if let close = close(notice) { return close }
        return notice == .historyKept ? primary(notice) : secondary(notice)
    }

    private func open(_ reveal: SettingsReveal) {
        uiState.settingsSectionReveal = reveal
        uiState.settingsEditor.requestedPane = reveal.pane
        #if os(macOS)
        openSettings?()
        #else
        uiState.compactPanel = nil
        uiState.showsSettings = true
        #endif
    }

    /// What `notice` says.
    func words(_ notice: WindowNotice) -> NoticeWords {
        switch notice {
        case .sizeSwitch(let offer):
            .line(
                symbol: "aspectratio",
                "Messages are in \(TimestampPositionRows.name(of: offer.shown)) here: \(TimestampPositionRows.name(of: offer.own)) needs a wider window."
            )
        case .historyKept:
            NoticeWords(
                symbol: "clock.arrow.circlepath",
                title: "Your Chat History Is Still Saved",
                message: "Vela now asks before saving your chat history. Yours is still being saved, as before.",
                footnote: "You can turn it off in Settings → Messages → History."
            )
        case .setupOffer:
            NoticeWords(
                symbol: "sparkles",
                title: "Make Vela 2 Yours",
                message: "Choose the theme, the layout, the text size and the sidebar, a page at a time.",
                footnote: "You can find it later in Settings → Presets.",
                spokenKind: "An offer"
            )
        }
    }
}

/// A card in the main window, in the corner or docked.
///
/// The size card goes by itself after a few moments if nobody answers it
/// (`SizeSwitchCardTimer`), keeping what Vela picked; never while the
/// pointer or the keyboard's focus is on it, nor while VoiceOver or Switch
/// Control is on, nor during a resize or a drag. Going by itself, it fades
/// out first (`SizeSwitchCardTimer.fade`), the same with Reduce Motion,
/// since it only fades; then it goes, and what's below closes the gap at
/// once, as when it's answered. No longer applying (Columns back, mid-drag
/// too), it fades out the same way (`WindowNotices.leaving`), whatever the
/// pointer, VoiceOver or Switch Control. Esc in it is its ×.
struct WindowNoticeCard: View {
    @Environment(AppModel.self) private var app
    @Environment(UIState.self) private var uiState
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.accessibilitySwitchControlEnabled) private var switchControl
    #if os(macOS)
    @Environment(\.openSettings) private var openSettings
    #endif
    let notice: WindowNotice
    var docked = false
    @State private var isHovered = false
    @State private var focusedButtons = 0
    @State private var wasHeld = false
    /// Fading out, unanswered: the pointer or the keyboard's focus coming
    /// back to it in the meantime holds it again, and it's back at once.
    @State private var isLeaving = false

    private struct TimerKey: Equatable {
        var notice: WindowNotice
        var isHeld: Bool
        var assistive: Bool
        var leaves: Bool
    }

    var body: some View {
        let actions = self.actions
        let isHeld = isHovered || focusedButtons > 0
        let assistive = SizeSwitchCardTimer.isAssistive(voiceOver: voiceOver, switchControl: switchControl)
        // No longer applying: it fades out, and the window takes it away.
        let leaves = app.notices.leaving == notice
        NoticeCard(words: actions.words(notice), docked: docked, arrives: uiState.arrivedNotice != notice, close: actions.close(notice)) {
            NoticeButtons(primary: actions.primary(notice), secondary: actions.secondary(notice), shape: docked ? .dock : .card)
        }
        .opacity(isLeaving || leaves ? 0 : 1)
        .animation(.easeOut(duration: SizeSwitchCardTimer.fadeSeconds), value: leaves)
        .environment(\.noticeFocusChanged) { focused in
            focusedButtons = max(0, focusedButtons + (focused ? 1 : -1))
        }
        .onHover { isHovered = $0 }
        // VoiceOver's escape, in the card: the choice that changes nothing.
        .accessibilityAction(.escape) { actions.safeChoice(notice).action() }
        .onKeyPress(.escape) {
            guard let close = actions.close(notice) else { return .ignored }
            close.action()
            return .handled
        }
        .onAppear { uiState.arrivedNotice = notice }
        .task(id: TimerKey(notice: notice, isHeld: isHeld, assistive: assistive, leaves: leaves)) {
            guard notice.isSizeSwitch, !leaves else { return }
            if isLeaving { isLeaving = false }
            guard let wait = SizeSwitchCardTimer.wait(isHeld: isHeld, wasHeld: wasHeld, assistive: assistive) else {
                if isHeld { wasHeld = true }
                return
            }
            try? await Task.sleep(for: wait)
            // Never during a resize or a drag, nor as it settles: as when
            // it's held, a moment after.
            let sizes = uiState.windowSizes
            while !Task.isCancelled, !sizes.isSettled {
                try? await Task.sleep(for: .milliseconds(100))
                if sizes.isSettled { try? await Task.sleep(for: SizeSwitchCardTimer.afterDrag) }
            }
            guard !Task.isCancelled, app.notices.shown == notice else { return }
            withAnimation(.easeOut(duration: SizeSwitchCardTimer.fadeSeconds)) { isLeaving = true }
            try? await Task.sleep(for: SizeSwitchCardTimer.fade)
            guard !Task.isCancelled, app.notices.shown == notice else { return }
            actions.timedOut(notice)
        }
    }

    private var actions: WindowNoticeActions {
        #if os(macOS)
        let openSettings = self.openSettings
        return WindowNoticeActions(app: app, uiState: uiState, openSettings: { openSettings() })
        #else
        WindowNoticeActions(app: app, uiState: uiState)
        #endif
    }
}

#if os(iOS)
/// A card as a sheet, at the accessibility text sizes.
private struct WindowNoticeTouchSheet: View {
    @Environment(AppModel.self) private var app
    @Environment(UIState.self) private var uiState
    let notice: WindowNotice

    var body: some View {
        let actions = WindowNoticeActions(app: app, uiState: uiState)
        // The size card's sheet has no timer and no ×: a swipe down is its
        // ×, as `dismissed(_:)` has it.
        NoticeTouchSheet(words: actions.words(notice)) {
            NoticeButtons(primary: actions.primary(notice), secondary: actions.secondary(notice), shape: .sheet)
        }
    }
}
#endif

/// How long the window size's card waits before going by itself, keeping
/// what Vela picked: long enough to read its line and reach its buttons.
@MainActor
enum SizeSwitchCardTimer {
    static let duration: Duration = .seconds(8)
    /// Once the pointer or the keyboard's focus leaves it: a moment more,
    /// rather than going the instant they do.
    static let afterHold: Duration = .seconds(3)
    /// Going by itself, unanswered, it fades out over this long first:
    /// something leaving with nobody touching it is easier to follow as a
    /// fade than as a jump (the maintainer's pick, Dec 24). Answered, it
    /// goes at once, as every notice does.
    static let fadeSeconds: Double = 0.3
    static var fade: Duration {
        #if DEBUG
        return .seconds(fadeSeconds) * scale
        #else
        return .seconds(fadeSeconds)
        #endif
    }
    /// Its time up during a resize or a drag: once the layout settles, a
    /// moment more, as after a hold.
    static var afterDrag: Duration {
        #if DEBUG
        return afterHold * scale
        #else
        return afterHold
        #endif
    }
    #if DEBUG
    /// Tests: as if VoiceOver were on.
    static var assumesAssistive = false
    /// Tests: how much shorter the waits are.
    static var scale: Double = 1
    #endif

    /// How long the card waits before going: never while it's held (the
    /// pointer or the keyboard's focus on it) or while VoiceOver or Switch
    /// Control is on (nil), a little after it was held, and otherwise its
    /// full time.
    static func wait(isHeld: Bool, wasHeld: Bool, assistive: Bool) -> Duration? {
        if assistive || isHeld { return nil }
        let wait = wasHeld ? afterHold : duration
        #if DEBUG
        return wait * scale
        #else
        return wait
        #endif
    }

    /// The size card `notice` no longer applies (Columns back): once it has
    /// faded out (`WindowNoticeCard`, over ``fade``), `done` takes it away,
    /// and what's below closes the gap. Never in a pass a size commits in:
    /// a frame after one, and in a drag the next part waits a frame after
    /// it (`WindowSizes.holdAFrame()`), since the panes, the style and the
    /// card's room changing together cost the list every row's height.
    static func leave(_ notice: WindowNotice, sizes: WindowSizes, done: () -> Void) async {
        try? await Task.sleep(for: fade)
        while !Task.isCancelled, sizes.isWaitingAFrame {
            try? await Task.sleep(for: .milliseconds(4))
        }
        guard !Task.isCancelled else { return }
        sizes.holdAFrame()
        done()
    }

    /// VoiceOver or Switch Control is on: finding the card and its buttons
    /// takes as long as it takes, so it stays until it's answered.
    static func isAssistive(voiceOver: Bool, switchControl: Bool) -> Bool {
        #if DEBUG
        if assumesAssistive { return true }
        #endif
        return voiceOver || switchControl || Platform.isVoiceOverRunning || Platform.isSwitchControlRunning || NoticeDemo.sizeCardStays
    }
}

// MARK: - In the conversation

extension EnvironmentValues {
    /// Room a card in the corner takes over the newest messages: the
    /// message list leaves that much space after its last row, so the
    /// newest lines can be read above the card.
    @Entry var noticeRoom: CGFloat = 0
}

/// Where the main window's card goes in a conversation: in its
/// bottom-trailing corner (over the messages, just above the message box)
/// where the conversation is 560 points wide or more, docked above the
/// message box where it's narrower, or where the conversation is the
/// screen (iPhone, a narrow iPad window). At the accessibility text sizes
/// on iPhone and iPad it's a sheet instead (`windowNotices()`).
@MainActor
enum WindowNoticePlacement {
    case corner, docked

    /// The card in tile `tile`, if it's there. The cards about Vela go in
    /// the tile at the window's bottom-trailing corner (`holdsWindowCard`);
    /// the size card in the tile it's about when that's the active tile,
    /// and otherwise there too.
    static func notice(app: AppModel, tile: TileID?, holdsWindowCard: Bool, largeText: Bool) -> WindowNotice? {
        guard !largeText, let shown = app.notices.shown else { return nil }
        if shown.isSizeSwitch, let host = app.notices.sizeCardTile {
            return host == tile ? shown : nil
        }
        return holdsWindowCard ? shown : nil
    }

    static func placement(isNarrow: Bool, isCompactLayout: Bool) -> WindowNoticePlacement {
        isNarrow || isCompactLayout ? .docked : .corner
    }
}
