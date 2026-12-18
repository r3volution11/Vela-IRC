// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI
import VelaCore
import VelaIRC
import VelaStore
import VelaTheme

// The main window's cards about Vela as a whole (`WindowNotice`): which
// could show, when the window is calm enough for one, what each says and
// does, and where it goes in the conversation.

/// Demo mode's notice flags, for renders and UI tests.
@MainActor
enum NoticeDemo {
    /// `--history-kept`: Vela kept this device's history as it updated, so
    /// its card comes (the demo has no history to keep).
    static var historyKept: Bool { ProcessInfo.processInfo.arguments.contains("--history-kept") }
    /// `--contrast-offer`: the contrast offer may come in the main window
    /// (with `--theme Dracula`). Without it the demo never shows it, so
    /// screenshots in Dracula stay clean. Tests set it.
    static var contrastOffer = ProcessInfo.processInfo.arguments.contains("--contrast-offer")
}

/// The cards that could show in the main window now, status first.
@MainActor
enum WindowNoticeCandidates {
    static func current(app: AppModel, themeStore: ThemeStore, increasesContrast: Bool) -> [WindowNotice] {
        var notices: [WindowNotice] = []
        if WindowNotices.historyKeptApplies(record: app.launchRecord, historySaved: app.settings[.historySave], version: AppModel.appVersion) {
            notices.append(.historyKept)
        }
        if app.setupGuide.showsUpgradeOffer {
            notices.append(.setupOffer)
        }
        if let theme = ContrastOffer.theme(themeStore: themeStore, increasesContrast: increasesContrast),
           !app.isDemo || NoticeDemo.contrastOffer {
            notices.append(.contrastOffer(themeID: theme.id))
        }
        return notices
    }

    /// Nobody's typing, and nothing is over the conversation: no sheet, no
    /// palette, no popover, no question waiting, no setup guide; on iPhone
    /// and iPad no panel and no keyboard.
    static func isCalm(app: AppModel, uiState: UIState, now: Date = Date()) -> Bool {
        if let typed = uiState.lastTypedAt, now.timeIntervalSince(typed) < WindowNotices.settleDelay { return false }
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
    @Environment(ThemeStore.self) private var themeStore
    @Environment(\.increasesContrast) private var increasesContrast
    #if os(iOS)
    @Environment(\.dynamicTypeSize) private var typeSize
    #endif

    func body(content: Content) -> some View {
        let notices = app.notices
        let candidates = WindowNoticeCandidates.current(app: app, themeStore: themeStore, increasesContrast: increasesContrast)
        content
            .onAppear { notices.windowAppeared() }
            // Waits for a calm moment, checking about once a second while
            // something could still show this launch.
            .task(id: DriverKey(candidates: candidates, shown: notices.shown, answers: notices.answers)) {
                notices.update(candidates: candidates, isCalm: WindowNoticeCandidates.isCalm(app: app, uiState: uiState))
                while !Task.isCancelled, notices.shown == nil, notices.mayShow(candidates) {
                    try? await Task.sleep(for: .seconds(1))
                    guard !Task.isCancelled else { return }
                    notices.update(candidates: candidates, isCalm: WindowNoticeCandidates.isCalm(app: app, uiState: uiState))
                }
            }
            // A question put off with Not Now comes back when you go back
            // to what it's about.
            .onChange(of: app.selectedBufferID) { _, _ in
                if uiState.nickQuestionPutOff != nil { uiState.nickQuestionPutOff = nil }
            }
            #if os(iOS)
            .sheet(isPresented: Binding(
                get: { touchCard != nil },
                set: { if !$0, let notice = touchCard { WindowNoticeActions(app: app, uiState: uiState, themeStore: themeStore).dismissed(notice) } }
            )) {
                if let notice = touchCard {
                    WindowNoticeTouchSheet(notice: notice)
                        .sheetCorners()
                }
            }
            .sheet(isPresented: Binding(
                get: { touchNickSession != nil },
                set: { if !$0, let session = touchNickSession, let request = session.nickRequest { uiState.putOffNickQuestion(session: session.id, request: request) } }
            )) {
                if let session = touchNickSession, let request = session.nickRequest {
                    NickRequestTouchSheet(session: session, request: request)
                        .sheetCorners()
                }
            }
            #endif
    }

    #if os(iOS)
    /// At the accessibility text sizes no card fits beside the messages: the
    /// card comes as a sheet.
    private var touchCard: WindowNotice? {
        guard typeSize.isAccessibilitySize, let shown = app.notices.shown, !uiState.coversConversation else { return nil }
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
    }
}

/// What each card's buttons do. Any of them answers it, for good on this
/// device.
@MainActor
struct WindowNoticeActions {
    let app: AppModel
    let uiState: UIState
    let themeStore: ThemeStore
    #if os(macOS)
    var openSettings: (() -> Void)?
    #endif

    /// The card went without a button (a sheet swiped away): as Not Now,
    /// or OK for status.
    func dismissed(_ notice: WindowNotice) {
        if notice == .setupOffer { app.setupGuide.dismissUpgradeOffer() }
        app.notices.answer(notice)
    }

    func primary(_ notice: WindowNotice) -> NoticeButton {
        switch notice {
        case .historyKept:
            return NoticeButton("OK") { app.notices.answer(notice) }
        case .setupOffer:
            return NoticeButton("Customize Appearance", hint: "Opens the theme, layout, text size and sidebar, a page at a time.") {
                app.notices.answer(notice)
                SetupGuideLaunch.open(.look, app: app, uiState: uiState)
            }
        case .contrastOffer(let id):
            if let info = themeStore.themes.first(where: { $0.id == id }), ContrastOffer.ownHighContrastVersion(of: info, themeStore: themeStore) != nil {
                return NoticeButton("Turn On Increase Contrast", hint: "Shows \(info.name)'s high-contrast version in its place.") {
                    app.notices.answer(notice)
                    app.settings[.appearanceIncreaseContrast] = .always
                }
            }
            return NoticeButton("Choose a Theme…", hint: "Opens Settings → Appearance at the high-contrast themes.") {
                app.notices.answer(notice)
                uiState.themeFilterRequest = .highContrast
                open(SettingsReveal(pane: .appearance, section: ContrastOffer.themeSectionID))
            }
        }
    }

    func secondary(_ notice: WindowNotice) -> NoticeButton {
        switch notice {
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
        case .contrastOffer(let id):
            let name = themeStore.themes.first { $0.id == id }?.name ?? "This Theme"
            return ContrastOffer.keepButton(themeName: name) { app.notices.answer(notice) }
        }
    }

    /// The choice that changes nothing, for the VoiceOver escape gesture on
    /// a card: OK for status, Not Now or Keep for an offer.
    func safeChoice(_ notice: WindowNotice) -> NoticeButton {
        notice == .historyKept ? primary(notice) : secondary(notice)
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
        case .contrastOffer(let id):
            ContrastOffer.words(themeID: id, themeStore: themeStore, inSettings: false)
        }
    }
}

/// A card in the main window, in the corner or docked.
struct WindowNoticeCard: View {
    @Environment(AppModel.self) private var app
    @Environment(UIState.self) private var uiState
    @Environment(ThemeStore.self) private var themeStore
    #if os(macOS)
    @Environment(\.openSettings) private var openSettings
    #endif
    let notice: WindowNotice
    var docked = false

    var body: some View {
        let actions = self.actions
        NoticeCard(words: actions.words(notice), docked: docked, arrives: uiState.arrivedNotice != notice) {
            NoticeButtons(primary: actions.primary(notice), secondary: actions.secondary(notice), shape: docked ? .dock : .card)
        }
        // VoiceOver's escape, in the card: the choice that changes nothing.
        .accessibilityAction(.escape) { actions.safeChoice(notice).action() }
        .onAppear { uiState.arrivedNotice = notice }
    }

    private var actions: WindowNoticeActions {
        #if os(macOS)
        let openSettings = self.openSettings
        return WindowNoticeActions(app: app, uiState: uiState, themeStore: themeStore, openSettings: { openSettings() })
        #else
        WindowNoticeActions(app: app, uiState: uiState, themeStore: themeStore)
        #endif
    }
}

#if os(iOS)
/// A card as a sheet, at the accessibility text sizes.
private struct WindowNoticeTouchSheet: View {
    @Environment(AppModel.self) private var app
    @Environment(UIState.self) private var uiState
    @Environment(ThemeStore.self) private var themeStore
    let notice: WindowNotice

    var body: some View {
        let actions = WindowNoticeActions(app: app, uiState: uiState, themeStore: themeStore)
        NoticeTouchSheet(words: actions.words(notice)) {
            NoticeButtons(primary: actions.primary(notice), secondary: actions.secondary(notice), shape: .sheet)
        }
    }
}
#endif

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

    static func notice(app: AppModel, largeText: Bool) -> WindowNotice? {
        largeText ? nil : app.notices.shown
    }

    static func placement(isNarrow: Bool, isCompactLayout: Bool) -> WindowNoticePlacement {
        isNarrow || isCompactLayout ? .docked : .corner
    }
}
