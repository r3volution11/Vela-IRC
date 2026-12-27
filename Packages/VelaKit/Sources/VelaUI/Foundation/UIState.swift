// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Observation
import SwiftUI
import VelaCore
import VelaIntelligence
import VelaIntents
import VelaIRC
import VelaStore

/// Window-level UI state that isn't persisted in settings.json.
@Observable
public final class UIState {
    /// Message being replied to, per buffer.
    public var replyTargets: [BufferID: ChatLine] = [:]
    /// Unsent input text, per buffer.
    public var drafts: [BufferID: String] = [:]
    /// Network editor sheet: `.new` or an existing network's id.
    public var networkEditor: NetworkEditorTarget?
    /// Network whose "Join Channel…" sheet is showing.
    public var joinChannelNetwork: UUID?
    /// Discover shows in place of a conversation (nothing is selected
    /// while it does; selecting a conversation leaves it).
    public var showsDiscover = false
    /// The conversation Discover was opened from: Focus's way back to it,
    /// with no tabs or sidebar beside Discover (`DiscoverBackButton`).
    var discoverReturnBufferID: BufferID?

    /// The channel name the next Join Channel sheet starts with (a
    /// `vela://join` link), taken when the sheet appears.
    var joinChannelPrefill: String?
    /// The key it starts with (an `irc://` link's `?key=`), taken with the
    /// name.
    var joinChannelKeyPrefill: String?
    /// Demo mode's `--quick-connect <channel>`: Quick Connect for it, opened
    /// by the first screen with channels to show (`ChannelBrowserDialogs`).
    var demoQuickConnect: DiscoveredChannel?
    /// Quick Connect a link asked for (a server you haven't added), until
    /// the window's Quick Connect takes it
    /// (`channelBrowserDialogs(takesLinks: true)`).
    var linkQuickConnect: QuickConnectOffer?
    /// A network's channel list a link asked for (an `ircs://` link to the
    /// network alone, or Quick Connect's once it's connected), until the
    /// window opens it (`channelBrowserDialogs(takesLinks: true)`).
    var linkChannelList: UUID?
    /// Demo mode's `--quick-connect-login`: that Quick Connect with its
    /// login open.
    var demoQuickConnectShowsLogin: Bool?
    /// Demo mode's `--format-editor`: the custom layout's format editor,
    /// opened by Settings → Messages (`CustomFormatRow`).
    var demoFormatEditor = false
    /// Demo mode's `--topic <id>`: the topic the welcome screen or Discover
    /// starts on, taken by the first to appear (`takeDemoTopic()`).
    var demoTopic: DiscoveryTopic?

    /// The setup guide's Connect search, kept while Vela runs: the page
    /// is built again for a new text size or another container, and what
    /// was typed or chosen stays (``setupGuideSearch(discovery:)``).
    @ObservationIgnored private var guideSearch: ChannelSearchModel?

    /// The setup guide's Connect search, made the first time it's asked
    /// for, asking nothing until someone searches or picks a topic (on the
    /// demo's `--topic` or `--welcome-search`, that one).
    func setupGuideSearch(discovery: ChannelDiscovery) -> ChannelSearchModel {
        if let guideSearch { return guideSearch }
        let model = ChannelSearchModel(discovery: discovery, waitsToBeAsked: true)
        takeDemoSearch(into: model)
        guideSearch = model
        return model
    }

    /// Choose a Nickname's fields while the guide is open, kept while it's
    /// open (``nickPageModel(app:)``).
    @ObservationIgnored private var nickPage: NickPageModel?

    /// Choose a Nickname starts again from Your Nickname as it is, the next
    /// time it opens.
    func forgetNickPage() {
        nickPage = nil
    }

    /// Choose a Nickname's fields: Your Nickname as it is, or a first
    /// nickname to start from (`NickPageModel.prefill`); demo mode's
    /// `--nick-filled` and `--nick-advanced`.
    func nickPageModel(app: AppModel) -> NickPageModel {
        if let nickPage { return nickPage }
        let model = NickPageModel(identity: app.identity, prefill: NickPageModel.prefill(isDemo: app.isDemo))
        if app.isDemo {
            let arguments = ProcessInfo.processInfo.arguments
            if arguments.contains("--nick-filled") { model.fillForDemo() }
            if arguments.contains("--nick-advanced") { model.showsAdvanced = true }
        }
        nickPage = model
        return model
    }

    /// Demo mode's `--welcome-search <text>`: the text the first welcome
    /// search starts with, typed, with its field focused.
    var demoSearch: String?
    /// The demo's search was put in a field that should take the focus as
    /// it appears (`FindYourPeopleView`), once.
    var demoSearchFocus = false

    /// Starts a welcome search on the demo's topic or text, once.
    func takeDemoSearch(into model: ChannelSearchModel) {
        if let topic = takeDemoTopic() { model.topic = topic }
        if let text = demoSearch {
            demoSearch = nil
            model.query = text
            demoSearchFocus = true
        }
    }

    /// Whether the field should take the focus for the demo's search, once.
    func takeDemoSearchFocus() -> Bool {
        guard demoSearchFocus else { return false }
        demoSearchFocus = false
        return true
    }

    /// The topic demo mode starts on, once.
    func takeDemoTopic() -> DiscoveryTopic? {
        guard let topic = demoTopic else { return nil }
        demoTopic = nil
        return topic
    }
    /// Search or Commands (`CommandField`), while it's open: what's typed
    /// and what it found. Changes as it opens and closes, not as you type.
    var commandField: CommandFieldModel?
    /// Find in Conversation (⌘F), while it's open: what's typed and what it
    /// found (`ConversationFindModel`).
    var conversationFind: ConversationFindModel?
    /// The window's tile areas on screen (`TileArea`): two for a moment as
    /// one layout gives way to another (an iPad's compact layout and its
    /// regular one, as the window sizes pick), the new one appearing before
    /// the old one goes. The tiles unfold only once none is left, or the
    /// old one's going would unfold the new one's folded tiles, and a
    /// hidden tile's lines would count as read.
    @ObservationIgnored var tileAreasOnScreen = 0
    #if os(iOS)
    /// Shows the system's find bar over the conversation: set by the
    /// conversation while it's on screen (`ConversationFindTouch`).
    @ObservationIgnored var conversationFindPresenter: (() -> Void)?
    /// Puts the system's find bar away when Find in Conversation closes
    /// some other way (another conversation, the palette).
    @ObservationIgnored var conversationFindDismisser: (() -> Void)?
    /// Demo renders: the system's find bar opens with this typed, on this
    /// match (`--find`, `--find-current`).
    @ObservationIgnored var demoConversationFind: DemoConversationFind?
    #endif
    /// The Activity list, while it's open: the bell's popover, or a panel
    /// at the top of the window while the bell is hidden
    /// (`activity.showButton`). The bell and Go → Activity (⇧⌘A) toggle it.
    var isActivityShown = false
    /// The header folded the bell into its More menu, short of room (a
    /// compact layout): Activity opens as a panel, as with the bell off.
    var isActivityBellFolded = false
    /// Activity's Unread / All filter, kept for the session.
    var activityFilter: ActivityFilter = .all
    /// Activity was opened from a key or a menu (Go → Activity, ⇧⌘A),
    /// not the bell: on iPhone and iPad its list takes the keyboard, as it
    /// does whenever a keyboard is attached, even one the system doesn't
    /// report (as in the Simulator). The bell clears it.
    var activityWantsKeyboard = false
    /// A short notice at the top of the main window (a link Vela couldn't follow).
    var automationNotice: AutomationNotice?
    /// A network's question for another nickname, put off with Not Now (or
    /// Esc): its sheet stays away until you go back to its console, or pick
    /// Choose… in the capsule there (`NickQuestion`).
    var nickQuestionPutOff: NickQuestionPutOff?
    /// When something was last typed in a message box: no card arrives
    /// within a few seconds of it (`WindowNoticeCandidates.isCalm`). Set
    /// per keystroke, read about once a second, so not observed.
    @ObservationIgnored var lastTypedAt: Date?
    /// The conversation whose message box that was: the taken nickname's
    /// sheet over that one's console waits for a pause before its field
    /// takes the keyboard (`NickQuestion.typingWait`).
    @ObservationIgnored var lastTypedBufferID: BufferID?
    /// The window's card that has already arrived (risen in and been
    /// announced): moving between the corner and the dock as the window
    /// narrows, it's simply there, not arriving again.
    @ObservationIgnored var arrivedNotice: WindowNotice?
    #if DEBUG
    /// For tests: the sidebar's last step back or forward in this window,
    /// and whether it slid (`OverSteppedBackSidebar`). Written as the
    /// window lays out, so not observed. Debug builds only.
    @ObservationIgnored var stepBackMotion = StepBackMotion()
    #endif
    /// Network awaiting removal confirmation.
    public var networkPendingRemoval: UUID?
    /// The settings editor in Settings → Advanced: UI or JSON view, search
    /// query, and keys to reveal. Shared so the sidebar search, the palette and
    /// "Show in settings editor" links can drive it.
    public let settingsEditor = SettingsEditorState()
    /// The sidebar rail temporarily expanded by hover.
    public var isRailHoverExpanded = false
    /// Requests the input bar to take focus (incremented to trigger). Every
    /// request counts here; each tile's message box goes by its own count
    /// (``requests(for:)``), which goes up only for requests meant for it.
    public var focusInputToken = 0
    /// The requests that come with something to write
    /// (`focusInput(forTyping:)`).
    public var typingFocusToken = 0
    /// The tile a request that names none is for: the active one, as the
    /// window has it at the time (`AppModel.activeTileID`). Set by the
    /// scene and the chat column. With none, only the counts above go up,
    /// which a message box outside a tile goes by.
    @ObservationIgnored var activeTile: @MainActor () -> TileID? = { nil }
    /// What the window's tile activations stand at
    /// (`AppModel.tileActivations`), the stamp on each tile's focus
    /// request (`TileRequests.focusStamp`). Set with ``activeTile``.
    @ObservationIgnored var tileActivations: @MainActor () -> Int = { 0 }
    /// Each tile's requests, made the first time it's asked for. Not
    /// observed itself: each tile's message box observes its own.
    @ObservationIgnored private var tileRequests: [TileID: TileRequests] = [:]
    /// The latest request for an area of the window to take the keyboard
    /// focus (⌥⌘1–⌥⌘4, F6). The area it names takes the focus when it sees
    /// it, on change or, for one that wasn't on screen yet (the member
    /// list, shown to take it), on appear, and clears it with
    /// `takeFocusRequest(for:)`. The message box goes by `focusInputToken`.
    public private(set) var focusRequest: FocusRequest?
    /// The area with the keyboard focus, as the areas report it (nil: none
    /// of them, e.g. a field in a sheet, or the palette). Read when F6 is
    /// pressed, so not observed.
    @ObservationIgnored public private(set) var focusedArea: FocusArea?
    /// The tile whose messages or message box has the focus, with several
    /// tiles (nil otherwise): where F6 goes on from.
    @ObservationIgnored public private(set) var focusedTile: TileID?
    /// A conversation being dragged onto the tiles (`TileDropOverlay`).
    let tileDrag = TileDrag()
    /// A divider being dragged: its split's shares, as they go.
    let tileFractions = TileLiveFractions()
    /// On iPhone, each tile header's height: the strip the tile folds to
    /// while the keyboard is up for the other (`TileKeyboardFold`).
    var tileHeaderHeights: [TileID: CGFloat] = [:]
    /// Where a message list was reading, for the list made in its place
    /// as tiling starts or ends.
    let listHandover = ListHandover()
    /// A jump to a line, for the list showing its conversation.
    public var lineJump: LineJump?
    /// The line ``lineJump`` goes to; setting it asks for a jump in
    /// whichever list has that line.
    public var scrollTarget: UUID? {
        get { lineJump?.lineID }
        set { lineJump = newValue.map { LineJump(bufferID: nil, lineID: $0) } }
    }
    /// The command palette, when open, and which mode it opened in.
    public var commandPalette: CommandPaletteMode?
    /// The palette opening now was opened from the menu bar or by its
    /// shortcut (`MenuInvocation`), so its field takes the keys. Read as it
    /// opens, then cleared.
    @ObservationIgnored var commandPaletteByShortcut = false
    /// A nick to put in a buffer's message box (Mention in a user menu,
    /// through `mention(_:in:)`).
    public var mentionRequest: MentionRequest?
    /// The "Kick with Reason…" sheet, when open.
    public var kickRequest: KickRequest?
    /// The report sheet (Report Message…, Report wren…), when open.
    var reportRequest: ReportRequest?
    /// The Hide Messages Like This… sheet, when open.
    var hideWordsRequest: HideWordsRequest?
    /// "Leave #vela?" or "Remove #vela?", while it's asked
    /// (`channels.confirmLeave`, `channels.confirmRemove`). Leaving through a
    /// bouncer is a detach, asked the same way.
    public var channelConfirmation: ChannelConfirmation?
    /// A question about saved message history, asked in the main window
    /// (from the command palette). Settings asks in its own window.
    var historyDialog: HistoryDialog?
    /// A switch of update channel asked about in the main window (from the
    /// command palette): Beta's warning, or, on a beta, that going back to
    /// Stable keeps it for now. See UpdateChannelDialogs.swift.
    var updateChannelSwitch: UpdateChannel?
    /// The question about message history a beta changed has been answered
    /// in this run (asked once, at launch).
    var newerHistoryAnswered = false
    /// A GIF picked for the message box, per buffer: sent with the text.
    var composerGIFs: [BufferID: ComposerGIF] = [:]
    /// Opens or closes the message box's emoji and GIF picker (⇧⌘E);
    /// incremented to trigger. Each tile's message box goes by its own
    /// count, which goes up only while it's the active tile.
    var composerPickerToken = 0
    /// A Settings section to scroll to when its pane shows (Media's GIFs).
    var settingsSectionReveal: SettingsReveal?
    /// The window is in a compact layout (iPhone, or a narrow iPad window):
    /// the sidebar and the member list are panels over the conversation
    /// (`MobileRootView`), which the menus' Toggle Sidebar and Toggle
    /// Member List, ⌥⌘1, ⌥⌘4 and F6 show and put away. Never on the Mac;
    /// here rather than iOS-only so tests on the Mac can check the
    /// commands.
    var isCompactLayout = false
    /// Room in the title bar for its tabs, and whether the layout they give
    /// way to shows (`tabs.titleBarFallback`, `TitleBarFallback`).
    var titleBarFit = TitleBarFit()
    /// The window's size and each tile's, Narrow, Medium or Wide, and
    /// Short, as last committed (`WindowSizes`): what the window's layouts
    /// fit, in Vela 2.7. Empty while that's off (`WindowSizeFeature`).
    let windowSizes: WindowSizes
    /// The sidebar or the members panel over the conversation, in a
    /// compact layout (`MobileRootView`).
    var compactPanel: CompactPanel?
    /// The network whose channels show beside the rail of networks (the
    /// compact layout's rail, and `sidebar.wideStyle`'s rail and channels).
    /// Nil: the selected conversation's network.
    var railNetwork: UUID?
    #if !os(macOS)
    /// Settings is showing. On iOS it opens in the app's own window, not a
    /// window of its own.
    var showsSettings = false
    /// The Mac's rail floated its tree over the conversation for a swipe,
    /// not a pointer: it stays until a tap outside or a pick
    /// (`SidebarContainer`).
    var isRailPeekByTouch = false
    /// Every conversation as cards, from the tab row (`CompactTabOverview`).
    var showsTabOverview = false
    /// What's New, as a sheet (`WhatsNewPresenter`).
    var showsWhatsNew = false
    /// A Recap, as a sheet: the Mac opens Recaps in windows of their own
    /// (`RecapWindowRouter`). Show one with ``showRecap(_:)``.
    var recap: RecapPresentation?
    /// The Recap a link in it showed a message from: its sheet closed for
    /// the message, and the Recap is kept, as the Mac's stays in its
    /// window, until Back to Recap (or opening the same Recap again) shows
    /// it, its notice is closed, or another Recap opens.
    var parkedRecap: RecapPresentation?
    /// A network's channel list, as a sheet: the Mac opens it in a window
    /// of its own.
    var channelList: ChannelListPresentation?
    #endif
    /// One of your AI providers waiting for your OK before Vela sends it
    /// messages: the main window's consent sheet.
    var aiConsent: AIConsentRequest?
    /// Where the tabs were last shown outside the title bar, top or bottom,
    /// this session: **Show Channel Title Bar** puts them back there
    /// (`ChannelTitleBar`). Not saved, and read only by that command, so
    /// not observed.
    @ObservationIgnored private(set) var stripTabPlacement: TabStackPlacement?

    public init() {
        windowSizes = WindowSizes(forced: DemoArguments.forcedWindowSize(from: ProcessInfo.processInfo.arguments))
    }

    /// With window sizes of its own: for tests that turn them on.
    init(windowSizes: WindowSizes) {
        self.windowSizes = windowSizes
    }

    /// The tabs are showing at `placement` (`TabStackView`, on appear).
    func noteStripTabPlacement(_ placement: TabStackPlacement) {
        if placement != .titleBar { stripTabPlacement = placement }
    }

    /// Quick Connect for a channel link's channel, over the main window.
    /// What has nothing to lose closes first (Find Channels, the palette,
    /// message search; on iPhone and iPad the tabs' overview, a channel
    /// list, What's New). A sheet with something typed in it or under way
    /// stays, and Quick Connect comes once it's closed
    /// (``isShowingSheetWithWork``).
    func showLinkQuickConnect(_ offer: QuickConnectOffer) {
        closeForLink()
        #if !os(macOS)
        channelList = nil
        #endif
        linkQuickConnect = offer
    }

    /// Quick Connect for a velairc.app channel link's channel.
    func showLinkQuickConnect(_ channel: DiscoveredChannel) {
        showLinkQuickConnect(QuickConnectOffer(channel: channel))
    }

    /// A network's channel list, for a link: what has nothing to lose
    /// closes first, as for Quick Connect, and the window opens it
    /// (``linkChannelList``).
    func showLinkChannelList(_ networkID: UUID) {
        closeForLink()
        linkChannelList = networkID
    }

    /// What a link's Quick Connect or channel list closes: Find Channels,
    /// the palette, Search or Commands; on iPhone and iPad, the tabs' overview
    /// and What's New.
    private func closeForLink() {
        joinChannelNetwork = nil
        joinChannelPrefill = nil
        joinChannelKeyPrefill = nil
        commandPalette = nil
        commandField = nil
        #if !os(macOS)
        showsTabOverview = false
        showsWhatsNew = false
        #endif
    }

    /// A sheet over the main window with something typed in it or under
    /// way, which a link's Quick Connect waits for rather than closing:
    /// a network's settings, a kick's reason, a report, words to hide, an
    /// AI provider's consent; on iPhone and iPad, Settings and a Recap.
    var isShowingSheetWithWork: Bool {
        #if os(macOS)
        networkEditor != nil || kickRequest != nil || reportRequest != nil || hideWordsRequest != nil || aiConsent != nil
        #else
        networkEditor != nil || kickRequest != nil || reportRequest != nil || hideWordsRequest != nil || aiConsent != nil
            || showsSettings || recap != nil
        #endif
    }

    #if !os(macOS)
    /// A sheet or a question is over the conversation on iPhone and iPad:
    /// File → Close Tab (⌘W) leaves the tab behind it alone, and the Undo
    /// notice shows in what's in front instead (the tabs' overview, or
    /// nowhere), as the Mac's Close Tab does only in the main window.
    var coversConversation: Bool {
        showsSettings || coversConversationBesidesSettings
    }

    /// Settings over the conversation with nothing over it (What's New
    /// from About, a question, Activity): File → Close Tab (⌘W) closes it,
    /// as ⌘W closes the Mac's Settings window.
    var showsSettingsInFront: Bool {
        showsSettings && !coversConversationBesidesSettings && !isActivityShown
    }

    /// What `coversConversation` counts, less Settings.
    private var coversConversationBesidesSettings: Bool {
        showsTabOverview || showsWhatsNew || recap != nil || channelList != nil
            || networkEditor != nil || joinChannelNetwork != nil || kickRequest != nil || reportRequest != nil
            || hideWordsRequest != nil || aiConsent != nil || channelConfirmation != nil || historyDialog != nil
            || networkPendingRemoval != nil || updateChannelSwitch != nil
    }

    /// Shows a Recap as a sheet over the conversation (what closes first
    /// is in the way: Settings, the tabs' overview). The same Recap kept
    /// after a jump from it comes back as it was, rather than being written
    /// again, as opening a Recap the Mac has open brings its window
    /// forward; another one takes the kept one's place.
    func showRecap(_ value: RecapWindowValue) {
        showsSettings = false
        showsTabOverview = false
        if let parked = parkedRecap {
            parkedRecap = nil
            if parked.value == value {
                recap = parked
                return
            }
            parked.close()
        }
        if let open = recap, open.value == value { return }
        recap?.close()
        recap = RecapPresentation(value: value)
    }

    /// A link in the Recap showed a message: the sheet closes for it and
    /// the Recap is kept for Back to Recap.
    func parkRecapForJump() {
        guard let open = recap else { return }
        if parkedRecap !== open { parkedRecap?.close() }
        open.restoreOffset = open.scrollOffset
        parkedRecap = open
        recap = nil
    }

    /// Back to Recap: the kept Recap's sheet again.
    func returnToParkedRecap() {
        guard let parked = parkedRecap else { return }
        parkedRecap = nil
        showsSettings = false
        showsTabOverview = false
        recap = parked
    }

    /// The Back to Recap notice's ×: the kept Recap is let go, as closing
    /// its window does on the Mac.
    func discardParkedRecap() {
        parkedRecap?.close()
        parkedRecap = nil
    }
    #endif

    /// The message box takes the focus: `tile`'s, or the active tile's.
    /// `forTyping`: you asked to write something (Reply, Mention), so on
    /// iPhone and iPad the on-screen keyboard comes up too; other requests
    /// (switching channels) bring it up only with a hardware keyboard
    /// attached, where it shows nothing.
    public func focusInput(forTyping: Bool = false, tile: TileID? = nil) {
        if forTyping { typingFocusToken &+= 1 }
        focusInputToken &+= 1
        guard let target = tile ?? activeTile() else { return }
        let requests = requests(for: target)
        requests.focusStamp = tileActivations()
        if forTyping { requests.typing &+= 1 }
        requests.focus &+= 1
    }

    /// Mention in a user menu: `nick` goes into `bufferID`'s message box,
    /// which takes the keyboard (`InputBar`). In a compact layout, the
    /// panel over the conversation (the members', where the menu was)
    /// goes, rather than covering what's being written; the member list
    /// beside the conversation, on the Mac and an iPad with room, stays.
    public func mention(_ nick: String, in bufferID: BufferID) {
        if isCompactLayout { compactPanel = nil }
        mentionRequest = MentionRequest(bufferID: bufferID, nick: nick)
    }

    /// ⇧⌘E: the active tile's message box opens its picker, or closes it.
    func toggleComposerPicker() {
        composerPickerToken &+= 1
        if let target = activeTile() { requests(for: target).picker &+= 1 }
    }

    /// Requests that name no tile go to `app`'s active one.
    func followActiveTile(of app: AppModel) {
        activeTile = { [weak app] in app?.activeTileID }
        tileActivations = { [weak app] in app?.tileActivations ?? 0 }
    }

    /// `tile`'s requests, which its message box watches.
    func requests(for tile: TileID) -> TileRequests {
        if let requests = tileRequests[tile] { return requests }
        let requests = TileRequests()
        tileRequests[tile] = requests
        return requests
    }

    /// Jumps to `lineID` in the list showing `bufferID`.
    func jump(to lineID: UUID, in bufferID: BufferID) {
        lineJump = LineJump(bufferID: bufferID, lineID: lineID)
    }

    /// Moves the keyboard focus to `area`: for the messages and the message
    /// box, `tile`'s, or the active tile's.
    public func focus(_ area: FocusArea, tile: TileID? = nil) {
        // In a compact layout, a panel over the conversation goes as the
        // keyboard goes elsewhere (F6 to the messages it covers); one for
        // `area` shows for the request (`MobileRootView`).
        if isCompactLayout, let panel = compactPanel, CompactPanels.area(of: panel) != area {
            compactPanel = nil
        }
        if area == .messageBox {
            focusRequest = nil
            focusInput(tile: tile)
        } else {
            focusRequest = FocusRequest(area: area, tile: tile)
        }
    }

    /// Whether there's a request for `area` to take the focus, clearing it:
    /// an area calls it once it has the focus.
    @discardableResult
    public func takeFocusRequest(for area: FocusArea) -> Bool {
        guard focusRequest?.area == area else { return false }
        focusRequest = nil
        return true
    }

    /// An area reports that it has gained (or lost) the keyboard focus;
    /// the messages and the message box say which tile's they are.
    public func setFocused(_ area: FocusArea, _ isFocused: Bool, tile: TileID? = nil) {
        if isFocused {
            focusedArea = area
            focusedTile = tile
        } else if focusedArea == area, focusedTile == tile {
            focusedArea = nil
            focusedTile = nil
        }
    }

    /// Shows `panel` over the conversation, or nothing (compact layouts).
    /// The sidebar's panel opens on the conversation's network
    /// (`selectedNetwork`): with the rail, those are the channels it shows.
    func showCompactPanel(_ panel: CompactPanel?, selectedNetwork: UUID?) {
        if panel == .sidebar, compactPanel != .sidebar { railNetwork = selectedNetwork }
        compactPanel = panel
    }

    /// Shows `panel`, or puts it away if it's the one showing.
    func toggleCompactPanel(_ panel: CompactPanel, selectedNetwork: UUID?) {
        showCompactPanel(CompactPanels.toggled(compactPanel, panel), selectedNetwork: selectedNetwork)
    }

    /// Toggle Sidebar and Toggle Member List (⌃⌘S, ⇧⌘M) in a compact
    /// layout: shows the panel with the keyboard in it, as ⌥⌘1 and ⌥⌘4 do,
    /// or puts it away and goes back to the message box.
    func toggleCompactPanelForKeyboard(_ panel: CompactPanel, selectedNetwork: UUID?) {
        if compactPanel == panel {
            // With the keyboard in the panel, a key was pressed: the
            // message box takes it straight from there (a plain request
            // waits for no area to have the focus).
            let keyboardInPanel = focusedArea == CompactPanels.area(of: panel)
            showCompactPanel(nil, selectedNetwork: nil)
            focusInput(forTyping: keyboardInPanel)
        } else {
            showCompactPanel(panel, selectedNetwork: selectedNetwork)
            focus(CompactPanels.area(of: panel))
        }
    }
}

/// Mention someone in a buffer's message box, once per request.
/// A section of a Settings pane to show: the section's view has `.id(section)`.
/// A nickname question put off: which network, and which question (a new
/// one, after reconnecting, asks again).
struct NickQuestionPutOff: Equatable {
    var sessionID: UUID
    var request: IRCNickRequest
}

extension UIState {
    /// Puts off `session`'s question for another nickname (Not Now).
    func putOffNickQuestion(session: UUID, request: IRCNickRequest) {
        nickQuestionPutOff = NickQuestionPutOff(sessionID: session, request: request)
    }

    // A question put off comes back when you come back to its console:
    // you select it, or make its tile the active one, or it comes back on
    // screen after leaving it. With tiles, clicking from tile to tile
    // isn't coming back to it.

    /// The active tile's conversation is now `selected`.
    func nickQuestionSelectionChanged(to selected: BufferID?, app: AppModel) {
        guard let console = putOffConsole(app: app), selected == console else { return }
        nickQuestionPutOff = nil
    }

    /// The conversations on screen went from `old` to `new`.
    func nickQuestionScreenChanged(from old: Set<BufferID>, to new: Set<BufferID>, app: AppModel) {
        guard let console = putOffConsole(app: app), !old.contains(console), new.contains(console) else { return }
        nickQuestionPutOff = nil
    }

    /// The console of the network whose question is put off.
    private func putOffConsole(app: AppModel) -> BufferID? {
        nickQuestionPutOff.flatMap { app.session(for: $0.sessionID)?.serverBuffer.id }
    }
}

struct SettingsReveal: Equatable {
    var pane: SettingsPane
    var section: String

    static let gifs = SettingsReveal(pane: .media, section: "gifs")
    /// AI Providers' list of your providers.
    static let aiModels = SettingsReveal(pane: .aiProviders, section: "models")
    /// Messages' Hidden Words (`chat.hiddenWords`).
    static let hiddenWords = SettingsReveal(pane: .messages, section: "hiddenWords")
    /// Messages' By Window Size (`chat.layoutBySize.*`).
    static let messagesBySize = SettingsReveal(pane: .messages, section: BySizeSection.revealID)
}

/// Reporting a message or a person (Report Message…, Report wren…): the
/// report sheet, for the network and conversation it's from.
struct ReportRequest: Identifiable, Equatable {
    let report: MessageReport
    let bufferID: BufferID
    var id: UUID { report.id }
}

/// Hide Messages Like This…: the sheet that adds a word or phrase to
/// `chat.hiddenWords`, filled in with `phrase` (text selected in the
/// message), or offering the message's words to pick from.
struct HideWordsRequest: Identifiable, Equatable {
    let id = UUID()
    let line: ChatLine
    let phrase: String?
}

public struct MentionRequest: Equatable {
    public let id = UUID()
    public let bufferID: BufferID
    public let nick: String

    public init(bufferID: BufferID, nick: String) {
        self.bufferID = bufferID
        self.nick = nick
    }
}

/// People to kick (and maybe ban) once you've typed a reason.
public struct KickRequest: Identifiable, Equatable {
    public let id = UUID()
    public let bufferID: BufferID
    public let nicks: [String]
    /// Ban them first (Kick + Ban with Reason…).
    public let ban: Bool
    /// What the reason field starts with (`moderation.kickReason`).
    public let reason: String

    public init(bufferID: BufferID, nicks: [String], ban: Bool, reason: String) {
        self.bufferID = bufferID
        self.nicks = nicks
        self.ban = ban
        self.reason = reason
    }
}

/// Leaving or removing a channel, waiting for you to confirm it.
public struct ChannelConfirmation: Identifiable, Equatable {
    public enum Action: Equatable {
        /// Part, and keep the channel in the list (no bouncer).
        case leave
        /// Leave it in Vela, and keep it on the bouncer, detached.
        case detach
        /// Part, and take it out of the list.
        case remove
    }

    public let id = UUID()
    public let action: Action
    public let bufferID: BufferID

    public init(_ action: Action, bufferID: BufferID) {
        self.action = action
        self.bufferID = bufferID
    }
}

/// Modes of the VS Code-style command palette.
public enum CommandPaletteMode: Hashable {
    /// ⇧⌘P: every command (typing filters; the query has no prefix).
    case commands
    /// ⌘P / ⌘K: jump to a channel, conversation or network console.
    case buffers
    /// "Select Theme…": arrowing previews each theme live; Esc reverts.
    case themes
    /// Pick a model: "AI: Set Default Model…", "Catch Me Up With…",
    /// "Recap With…".
    case models(AIModelPickerPurpose)
    /// Things to do, listed to choose from: on iPad, what a message the
    /// keyboard selected offers (Space), its sender's actions (U) or its
    /// links (Return), which a touch and hold shows in a menu.
    case actions(PaletteActions)
}

/// A list of things to do, for the palette's actions mode.
public struct PaletteActions: Hashable {
    let id = UUID()
    /// The panel's name: "Message from doug", say.
    let title: String
    let items: [PaletteAction]
    /// Where the focus goes back to when the list closes.
    let returnsFocusTo: FocusArea

    public static func == (lhs: Self, rhs: Self) -> Bool { lhs.id == rhs.id }
    public func hash(into hasher: inout Hasher) { hasher.combine(id) }
}

/// One thing to do in `PaletteActions`.
struct PaletteAction {
    let id: String
    let title: String
    /// Shown after the title, dimmed: whom or what it's for.
    var detail: String?
    var systemImage: String?
    var isDestructive = false
    /// For a list of choices (a setting's values): whether this is the
    /// one in effect. A choice has no icon, a checkmark when chosen, and
    /// starts selected.
    var isChecked: Bool?
    let perform: @MainActor () -> Void
}

/// What a model picked in the palette is for.
public enum AIModelPickerPurpose: Hashable {
    /// `intelligence.model`.
    case defaultModel
    /// Catch Me Up in this buffer, with the model picked.
    case catchUp(BufferID)
    /// A Recap of this scope, with the model picked.
    case recap(RecapScope)
}

public enum NetworkEditorTarget: Identifiable, Hashable {
    /// A new network or bouncer: on iPhone and iPad, the chooser first
    /// (`AddNetworkChooser`); on the Mac, the form.
    case new
    /// A new bouncer, in the short form (iPhone and iPad: "Through a
    /// Bouncer" in the chooser, `AddNetworkChooser`).
    case newBouncer
    /// A new network, connected to directly: the form, past the chooser
    /// ("Directly to a Network"), as the first launch's Add a Network…
    /// opens it.
    case newDirect
    case existing(UUID)

    public var id: String {
        switch self {
        case .new: "new"
        case .newBouncer: "new-bouncer"
        case .newDirect: "new-direct"
        case .existing(let id): id.uuidString
        }
    }

    /// Adding a network or bouncer, not editing one.
    public var isNew: Bool {
        if case .existing = self { false } else { true }
    }
}

extension UUID: @retroactive Identifiable {
    public var id: UUID { self }
}
