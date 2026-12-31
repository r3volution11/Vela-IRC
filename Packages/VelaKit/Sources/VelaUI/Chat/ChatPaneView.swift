// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI
import VelaCore
import VelaIRC
import VelaIntelligence
import VelaIntents
import VelaStore
import VelaTheme

/// The center column: the conversation on screen, or with tiles, the
/// active tile's, each tile with its header (or title-bar tabs), optional
/// tab stacks, scrollback (with the typing line over its bottom edge) and
/// input. Set Up Vela or Discover take its place when they show.
///
/// What the window has once, whatever its tiles, hangs here, for the
/// active tile's conversation: the language downloads translations ask
/// for, Siri's on-screen conversation, and VoiceOver hearing that its
/// network dropped or came back.
struct ChatColumnView: View {
    @Environment(AppModel.self) private var app
    @Environment(UIState.self) private var uiState
    @Environment(\.theme) private var theme
    @Environment(\.compactShell) private var compactShell
    @Environment(\.chatStyle) private var style

    var body: some View {
        if app.setupGuide.isShowing, compactShell == nil {
            // Set Up Vela, in the conversation's place beside the sidebar
            // (on iPhone it covers the screen: `setupGuidePresentation()`).
            SetupGuideView(placement: .pane)
        } else if app.selectedBuffer == nil, uiState.showsDiscover {
            // With tabs, they stay where the layout puts them, around
            // Discover, as the sidebar stays beside it: a tap on one goes
            // back to a conversation.
            let usesTabs = style.navigationStyle == .tabs
            VStack(spacing: 0) {
                if usesTabs && style.tabPlacement == .titleBar {
                    TabStackView(placement: .titleBar)
                }
                DiscoverPage(belowHeader: usesTabs && style.tabPlacement == .top ? AnyView(TabStackView(placement: .top)) : nil)
                if usesTabs && style.tabPlacement == .bottom {
                    TabStackView(placement: .bottom)
                }
            }
            .background { theme[ThemeKey.chatBackground] }
        } else {
            tiles
        }
    }

    /// The tiles on screen (`TileArea`): the window's one conversation, or
    /// several side by side.
    private var tiles: some View {
        let session = app.selectedSession
        let buffer = app.selectedBuffer
        return TileArea()
            .background {
                if let buffer, let session {
                    WindowConversationHost(buffer: buffer, session: session)
                }
            }
            // Here, not on the header: the header isn't there with tabs in
            // the title bar.
            .announcesConnectionChanges(of: buffer == nil ? nil : session)
            .onAppear { uiState.followActiveTile(of: app) }
            // Find in Conversation finds in one conversation, the active
            // tile's: another conversation, or another tile, closes it.
            .onChange(of: app.selectedBufferID) { _, _ in
                uiState.closeConversationFind(focusingMessageBox: false)
            }
    }
}

/// One tile: its header (or, in the tile hosting the window's accessories,
/// title-bar tabs), the tab stacks there, its conversation's messages and
/// message box, or the empty state. Tab stacks live here rather than in
/// the per-buffer views so they persist while switching buffers.
///
/// One of several tiles, it has a header of its own and no tab stacks
/// (they're the window's, `TileArea`); a tile with nothing in it yet is
/// Choose a Conversation (`EmptyTileView`). VoiceOver hears each tile as a
/// group: "#vela, Libera.Chat, Tile 2 of 4", selected when it's active.
struct TileView: View {
    @Environment(AppModel.self) private var app
    @Environment(UIState.self) private var uiState
    @Environment(\.chatStyle) private var style
    @Environment(\.theme) private var theme
    @Environment(\.effectiveVibrancy) private var vibrancy
    @Environment(\.compactShell) private var compactShell
    /// The tile's role, not its `tileContext`: this body mustn't run as
    /// the active tile changes.
    @Environment(\.tileRole) private var tileRole
    let tile: Tile
    /// For the message box to scroll the message list (Page Up, Home…).
    @State private var messageListLink = MessageListLink()
    /// The topic floating over the messages, with tabs in the title bar.
    @State private var topicBar = TopicBarModel()
    /// The tile is narrower than a corner card leaves room for: the main
    /// window's card docks above the message box (`WindowNoticePlacement`).
    @State private var isNarrow = false
    /// The corner card's height, with its gap: the room the messages leave
    /// after their last row while it shows.
    @State private var cornerCardHeight: CGFloat = 0
    @LargeText private var largeText

    var body: some View {
        let buffer = tile.bufferID.flatMap { app.session(for: $0.networkID)?.buffer(id: $0) }
        let session = tile.bufferID.flatMap { app.session(for: $0.networkID) }
        // The tabs are the window's: in the tile that hosts its accessories,
        // or with several tiles, around them all.
        let usesTabs = style.navigationStyle == .tabs && tileRole.hostsAccessories && !tileRole.isTiled
        // On a material, each part tints it once: the conversation's color
        // goes under the conversation only, not under the header and input
        // too (which would tint those twice).
        let onMaterial = vibrancy.material(for: .content) != nil
        // The network asks for a nickname, and this tile shows its console:
        // a sheet over this tile alone, where it isn't a real sheet (iPhone,
        // a narrow iPad window, the largest text: `windowNotices()`).
        let asking = compactShell == nil && !largeText ? NickQuestion.asking(buffer: buffer, session: session, uiState: uiState) : nil
        // The main window's card, once: in the tile at the window's
        // bottom-trailing corner (the window size's card: in the active
        // tile, if it's about that one), in its corner, or docked where
        // it's narrow.
        let notice = WindowNoticePlacement.notice(app: app, tile: tile.id, holdsWindowCard: tileRole.holdsWindowCard, largeText: largeText)
        let placement = WindowNoticePlacement.placement(isNarrow: isNarrow, isCompactLayout: compactShell != nil)
        let cornerNotice = placement == .corner && buffer != nil ? notice : nil
        let dockedNotice = placement == .docked && buffer != nil ? notice : nil
        let showsTopic = buffer.map {
            TopicBarLook.isOffered(isOn: app.settings[.tabsShowTopic], kind: $0.kind, tabsInTitleBar: usesTabs && style.tabPlacement == .titleBar)
        } ?? false
        VStack(spacing: 0) {
            if usesTabs && style.tabPlacement == .titleBar {
                TabStackView(placement: .titleBar)
            } else if let buffer, let session {
                ChatHeaderView(buffer: buffer, session: session)
                    .tileDragShift(.header)
                    .modifier(TileHeaderHeight(tile: tile.id))
            } else if tileRole.isTiled {
                // An empty tile has no header: Choose a Conversation fills it.
            } else {
                // Nothing selected: the bell (and without a sidebar, the
                // Settings gear) stays where the header has it, and on
                // iPhone, so does the sidebar's button.
                Color.clear.frame(height: 52)
                    .overlay(alignment: .leading) {
                        if let compactShell, compactShell.showsSidebarButton {
                            IconButton(systemImage: "sidebar.leading", help: "Show Networks and Channels") {
                                compactShell.toggleSidebar()
                            }
                            .padding(.leading, 4)
                            .leavesRoomForWindowControls()
                        }
                    }
                    .overlay(alignment: .trailing) {
                        // Once per window: with several tiles, in the one
                        // hosting the window's accessories.
                        if tileRole.hostsAccessories {
                            HStack(spacing: 2) {
                                if !app.sessions.isEmpty {
                                    ActivityButton()
                                }
                                if HeaderSettingsButton.isShown(for: style) {
                                    HeaderSettingsButton()
                                }
                            }
                            .padding(.trailing, 12)
                        }
                    }
                    .background { if onMaterial { SurfaceFill(ThemeKey.chatBackground, on: .content) } }
                    .windowTitleBarArea()
                    .channelTitleBarMenu()
            }

            if usesTabs && style.tabPlacement == .top {
                TabStackView(placement: .top)
            }
            #if os(macOS)
            // Find in Conversation (⌘F): under the title bar and the tabs,
            // or with several tiles, under the active tile's header, across
            // that tile only (it finds in the active tile's conversation).
            // iPhone and iPad have the system's find bar
            // (`ConversationFindTouch`).
            if let buffer {
                TileFindBar(buffer: buffer)
            }
            #endif

            if let buffer, let session {
                MessageListView(buffer: buffer, session: session, isTiled: tileRole.isTiled)
                    .id(buffer.id)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    // Columns' widths for the tile's width, read once here
                    // and handed to the rows (`ColumnsFit`).
                    .modifier(ColumnsFitting())
                    .tileDragShift(.list(buffer.id))
                    // The network connecting, offline or back, over the
                    // top of the messages (not a badge in the title bar);
                    // or, asking for a nickname, elsewhere on it, a bubble
                    // that goes to its console.
                    // Under the topic, where that floats there.
                    .overlay(alignment: .top) {
                        VStack(spacing: 0) {
                            if showsTopic {
                                TopicBar(buffer: buffer, session: session, model: topicBar)
                                    .id(buffer.id)
                                    .zIndex(1)
                            }
                            if let request = session.nickRequest {
                                NickRequestTop(
                                    session: session,
                                    request: request,
                                    isShown: buffer.kind != .server || NickQuestion.isPutOff(session: session, request: request, uiState: uiState)
                                )
                            } else {
                                ConnectionBubble(session: session)
                                    .id(session.id)
                            }
                        }
                    }
                    .environment(\.topicBar, showsTopic ? topicBar : nil)
                    .modifier(TopicRoom(model: showsTopic ? topicBar : nil))
                    // The main window's card, in the tile's bottom-trailing
                    // corner just above the message box. The messages leave
                    // room after their last row, so the newest can be read
                    // above it.
                    .overlay(alignment: .bottomTrailing) {
                        if let cornerNotice {
                            WindowNoticeCard(notice: cornerNotice)
                                .padding(.trailing, 16)
                                .padding(.bottom, 10)
                                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { cornerCardHeight = $0 }
                        }
                    }
                    .environment(\.noticeRoom, cornerNotice == nil ? 0 : cornerCardHeight + ListEndSpacing.resting)
                    .background { if onMaterial { SurfaceFill(ThemeKey.chatBackground, on: .content) } }
                    .environment(\.nickColorBuffer, buffer)
                    .translationContext(buffer: buffer)
                    #if os(iOS)
                    // Find in Conversation: the system's find bar.
                    .background { ConversationFindTouch(bufferID: buffer.id) }
                    #endif
                // The main window's card, docked above the message box where
                // the tile is narrow: the messages make room, at once, and
                // only the card moves.
                if let dockedNotice {
                    WindowNoticeCard(notice: dockedNotice, docked: true)
                        .padding(.horizontal, compactShell != nil ? 12 : 16)
                        .padding(.top, 6)
                        .padding(.bottom, 10)
                        .frame(maxWidth: .infinity)
                        .background { if onMaterial { SurfaceFill(ThemeKey.chatBackground, on: .content) } }
                }
                if usesTabs && style.tabPlacement == .bottom {
                    TabStackView(placement: .bottom)
                }
                InputBar(buffer: buffer, session: session)
                    .tileDragShift(.footer)
                    .id(buffer.id)
                    .environment(\.nickColorBuffer, buffer)
            } else if tileRole.isTiled {
                EmptyTileView(tile: tile)
                    .background { if onMaterial { SurfaceFill(ThemeKey.chatBackground, on: .content) } }
            } else {
                EmptyStateView()
                    .background { if onMaterial { SurfaceFill(ThemeKey.chatBackground, on: .content) } }
                if usesTabs && style.tabPlacement == .bottom {
                    TabStackView(placement: .bottom)
                }
            }
        }
        .environment(\.messageListLink, messageListLink)
        .background { if !onMaterial { theme[ThemeKey.chatBackground] } }
        .onGeometryChange(for: Bool.self) { $0.size.width < NoticeDevice.dockBelow } action: { isNarrow = $0 }
        // Under the nickname's sheet the console waits: out of reach of the
        // pointer and VoiceOver, while the sidebar, the other tiles and
        // other networks go on.
        .allowsHitTesting(asking == nil)
        // `isEnabled`, so it never undoes a hide beneath it on iOS.
        .accessibilityHidden(true, isEnabled: asking != nil)
        .overlay {
            if let asking, let request = asking.nickRequest {
                NickRequestPaneSheet(session: asking, request: request)
                    .id(asking.id)
            }
        }
        .modifier(TileAccessibility(buffer: buffer, session: session))
        .activeTileFrame()
    }
}

#if os(macOS)
/// Find in Conversation's bar, while it's open on `buffer` (the active
/// tile's conversation). A view of its own, so the tile's body doesn't run
/// as it opens and closes.
private struct TileFindBar: View {
    @Environment(UIState.self) private var uiState
    let buffer: BufferModel

    var body: some View {
        if let find = uiState.conversationFind, find.bufferID == buffer.id {
            ConversationFindBar(find: find, buffer: buffer)
                // With the header as a divider is dragged.
                .tileDragShift(.header)
        }
    }
}
#endif

/// What the window has once, for the active tile's conversation: the
/// translation task that asks to download a language, and Siri's on-screen
/// conversation. Behind the tiles, drawing nothing.
struct WindowConversationHost: View {
    let buffer: BufferModel
    let session: NetworkSession

    var body: some View {
        Color.clear
            .translationDownloads()
            .onscreenEntity(buffer: buffer, session: session)
    }
}

/// Points the title strip must leave free for the traffic-light buttons when
/// nothing (or only the rail) sits to its left.
@MainActor
func trafficLightInset(style: ChatStyle, sidebarCollapsed: Bool) -> CGFloat {
    #if os(macOS)
    // With tabs or Focus there's no sidebar, so the traffic lights sit over
    // this strip. With the rail they stack vertically inside it; with the
    // sidebar they sit in its title strip — either way the header needs only
    // its normal margin.
    style.navigationStyle == .sidebar ? 16 : 80
    #else
    16
    #endif
}

/// The themed title strip. It doubles as the window's drag area, since the
/// system title bar is hidden. With tabs, right-clicking it offers Hide
/// Channel Title Bar, which moves the tabs up into the title bar
/// (`ChannelTitleBar`).
struct ChatHeaderView: View {
    @Environment(AppModel.self) private var app
    @Environment(UIState.self) private var uiState
    @Environment(\.theme) private var theme
    @Environment(\.chatStyle) private var style
    @Environment(\.compactShell) private var compactShell
    @Environment(\.tileContext) private var tileContext
    let buffer: BufferModel
    let session: NetworkSession

    @State private var showTopic = false
    /// Short of room for the title (a narrow window, big text), the
    /// header's buttons fold into one More menu: compact layouts only.
    @State private var foldsExtras = false
    /// Room for Search or Commands' field beside the title, in a regular
    /// layout (the Mac, a full-screen iPad); short of it, a magnifying
    /// glass.
    @State private var hasRoomForSearchField = true
    /// At the accessibility text sizes on iPhone and iPad, the magnifying
    /// glass takes the field's place.
    @LargeText private var isLargeText

    /// The narrowest the title may get before the buttons fold.
    private static let minimumTitleWidth: CGFloat = 110
    /// The room after the header's last button, on the Mac and in a
    /// regular iPad layout.
    static let trailingPadding: CGFloat = 12
    /// The room after it in a compact layout (iPhone, a narrow iPad
    /// window), whose 44-point buttons need less: too little for the
    /// bell's count to hang past the bell, so the count is pulled in where
    /// the bell is last (`HeaderAccessoryButtons.trailingRoom`).
    static let compactTrailingPadding: CGFloat = 4
    /// The header's width, and how much of it iPadOS's window controls
    /// take at its leading edge (in a window, at the window's corner): what
    /// the title and buttons share is the difference.
    @State private var width: CGFloat = 0
    @State private var windowControlsRoom: CGFloat = 0

    private var leadingPadding: CGFloat {
        if compactShell?.showsSidebarButton == true { return 4 }
        if tileContext.isTiled { return tileContext.leadingInset ?? 16 }
        return trafficLightInset(style: style, sidebarCollapsed: app.settings[.sidebarCollapsed])
    }

    /// Several tiles, with the active one's header tinted
    /// (`navigation.activeTile = header`): this header's look.
    private var headerLook: TileHeaderLook {
        TileHeaderLook(context: tileContext, style: app.settings[.navigationActiveTile])
    }

    /// Whether, at `width`, the title would get less than its minimum next
    /// to the buttons: search, the bell, members and (without a sidebar)
    /// the Settings gear, 44 points each, and with the tiles folded, their
    /// "2 of 4" (about two buttons wide). With tiles side by side, each
    /// header has its Tile button, and search, the bell and the gear are
    /// in one of them (iPhone).
    private func shouldFoldExtras(width: CGFloat) -> Bool {
        guard let compactShell else { return false }
        #if os(macOS)
        let scale: CGFloat = 1
        #else
        let scale = Platform.textScale
        #endif
        let windowButtons = tileContext.isTiled && !tileContext.hostsAccessories
            ? 0 : 2 + (HeaderSettingsButton.isShown(for: style) ? 1 : 0)
        let count = windowButtons + (compactShell.showsMembersButton ? 1 : 0)
            + (tileContext.isFolded ? 2 : 0) + (showsTileMenuButton ? 1 : 0)
        let buttons = 44 * CGFloat(count)
        let sidebarButton: CGFloat = compactShell.showsSidebarButton ? 38 : 0
        let titleRoom = width - leadingPadding - sidebarButton - buttons - 4 - 18
        return titleRoom < Self.minimumTitleWidth * scale
    }

    /// Whether, at `width`, the field fits beside the title (at least
    /// `CommandFieldMetrics.minimumTitleWidth` of it) and the buttons:
    /// inline media, members, the bell and, without a sidebar, the gear.
    private func fitsSearchField(width: CGFloat) -> Bool {
        guard compactShell == nil else { return false }
        #if os(macOS)
        let scale: CGFloat = 1
        #else
        let scale = Platform.textScale
        #endif
        // Inline media, members, the bell, the gear and, with the tiles
        // folded, their "1 of 4" (about two buttons wide), or on iPad the
        // tile's menu.
        let buttons = (buffer.kind != .server ? 1 : 0) + (buffer.kind == .channel ? 1 : 0) + 1
            + (HeaderSettingsButton.isShown(for: style) ? 1 : 0) + (tileContext.isFolded ? 2 : 0)
            + (showsTileMenuButton ? 1 : 0)
        let reserved = leadingPadding + 12 + CommandFieldMetrics.buttonWidth * CGFloat(buttons)
        return CommandFieldMetrics.hasRoom(width: width, reserved: reserved, scale: scale)
    }

    /// On iPad, a tile's menu has a button in its header, beside the
    /// others, while the tiles show side by side (folded, their "2 of 4"
    /// has the menu of the others instead).
    private var showsTileMenuButton: Bool {
        #if os(iOS)
        tileContext.isTiled && !tileContext.isFolded
        #else
        false
        #endif
    }

    /// Folds the buttons, or shows the search field, as the title's room
    /// says: the header's width less the window controls'.
    private func fitButtons() {
        let room = width - windowControlsRoom
        foldsExtras = shouldFoldExtras(width: room)
        hasRoomForSearchField = fitsSearchField(width: room)
    }

    /// The field, or a magnifying glass in its place.
    private var searchStyle: HeaderSearchStyle {
        hasRoomForSearchField && !isLargeText ? .field : .magnifier
    }

    /// In Focus on iPhone and iPad, with no sidebar or tabs, the title is
    /// the way to other conversations without a keyboard: tapping it opens
    /// Go to Conversation. (The Mac has ⌘P and the menu bar.)
    private var titleOpensSwitcher: Bool {
        #if os(macOS)
        false
        #else
        style.navigationStyle == .focus
        #endif
    }

    /// A tap on the topic shows it, or with none yet, a field for one when
    /// you may set it.
    private var opensTopic: Bool {
        buffer.kind == .channel && (buffer.topic != nil || session.canSetTopic(in: buffer))
    }

    /// Mentions waiting in other conversations, shown on the title when it
    /// opens Go to Conversation.
    private var mentionsElsewhere: Int {
        app.orderedBuffers.reduce(0) { $0 + ($1.id == buffer.id ? 0 : $1.highlightCount) }
    }

    /// What tapping the title does: Go to Conversation in Focus on iPhone
    /// and iPad; otherwise on a touch screen, the topic, since the name is
    /// the bigger target for what shows under it. Nothing on the Mac.
    private var titleAction: (() -> Void)? {
        if titleOpensSwitcher {
            return { [uiState] in uiState.commandPalette = .buffers }
        }
        #if os(iOS)
        if opensTopic { return { showTopic.toggle() } }
        #endif
        return nil
    }

    private var titleHint: String {
        if titleOpensSwitcher { return "Goes to another conversation" }
        return titleAction != nil ? topicHint : ""
    }

    /// What opening the topic does, for VoiceOver.
    private var topicHint: String {
        guard buffer.topic != nil else { return "Sets a topic" }
        return session.canSetTopic(in: buffer) ? "Shows the topic, to read or change it" : "Shows the whole topic"
    }

    /// The conversation's name: one line, or two at the accessibility text
    /// sizes on iPhone and iPad, where its words wrap whole, smaller where
    /// one needs it (`WholeWordsText`), and it's cut short rather than
    /// broken mid-word ("#vel / a") where even that's too wide.
    @ViewBuilder private var title: some View {
        let title = BufferTitle.title(for: buffer, in: session)
        if isLargeText {
            WholeWordsText(title, size: 14, weight: headerLook.titleWeight)
                .lineLimit(2)
        } else {
            Text(title)
                .font(.ui(size: 14, weight: headerLook.titleWeight))
                .lineLimit(1)
        }
    }

    #if os(iOS)
    /// The name's and the member count's sizes at the accessibility text
    /// sizes, a step (`WholeWordsText.scales`) at a time, together.
    private func nameFont(_ scale: CGFloat) -> Font {
        .ui(size: 14 * scale, weight: headerLook.titleWeight)
    }

    private static func countFont(_ scale: CGFloat) -> Font {
        .ui(size: 11 * scale, weight: .medium).monospacedDigit()
    }

    /// At the accessibility text sizes, a channel's name and its member
    /// count on one line, at the largest step where both fit, shrinking
    /// together: the count is never bigger than the name, nor broken ("1 /
    /// 0"), and the name, one word (a channel's name has no spaces), is
    /// never broken either. Short of room for both even at half size, the
    /// name has it: alone (VoiceOver still hears the members), then cut
    /// short.
    private var largeTextNameAndCount: some View {
        let name = BufferTitle.title(for: buffer, in: session)
        let members = StatusAnnouncement.count(buffer.memberCount, "member", "members")
        let smallest = WholeWordsText.scales.last ?? 0.5
        return ViewThatFits(in: .horizontal) {
            ForEach(WholeWordsText.scales, id: \.self) { scale in
                HStack(spacing: 6) {
                    Text(name)
                        .font(nameFont(scale))
                        .foregroundStyle(theme[headerLook.titleKey])
                    Text("\(buffer.memberCount)")
                        .font(Self.countFont(scale))
                        .foregroundStyle(theme[ThemeKey.titleBarSecondaryForeground])
                        .help(members)
                        .accessibilityLabel(members)
                }
                .lineLimit(1)
                .fixedSize()
            }
            Text(name)
                .font(nameFont(smallest))
                .lineLimit(1)
                .fixedSize()
                .foregroundStyle(theme[headerLook.titleKey])
                .accessibilityLabel("\(name), \(members)")
            Text(name)
                .font(nameFont(smallest))
                .lineLimit(1)
                .truncationMode(.tail)
                .foregroundStyle(theme[headerLook.titleKey])
                .accessibilityLabel("\(name), \(members)")
        }
    }

    /// A line's worth of `text` measured and not drawn, for the topic's
    /// choice of lines: as wide as `text`, with no height.
    private func measured(_ text: String) -> some View {
        Text(text)
            .font(.ui(size: 11))
            .lineLimit(1)
            .fixedSize()
            .frame(height: 0)
            .hidden()
            .accessibilityHidden(true)
    }
    #endif

    /// The topic (or a conversation's address) under the name, on one
    /// line. At the accessibility text sizes on iPhone and iPad, two lines
    /// where its first word fits on one (up to eight letters of it, so a
    /// long link doesn't cost the second line), one cut short where it
    /// doesn't ("Vel…"), and none where not even three of its letters fit.
    @ViewBuilder private func topic(_ subtitle: String) -> some View {
        let text = Text(subtitle)
            .font(.ui(size: 11))
            .foregroundStyle(theme[ThemeKey.titleBarSecondaryForeground])
            .truncationMode(.tail)
        #if os(iOS)
        if isLargeText {
            ViewThatFits(in: .horizontal) {
                ZStack(alignment: .leading) {
                    measured(String((subtitle.split(whereSeparator: \.isWhitespace).first ?? "").prefix(8)))
                    text.lineLimit(2).frame(idealWidth: 0)
                }
                ZStack(alignment: .leading) {
                    measured(subtitle.count > 3 ? subtitle.prefix(3) + "…" : subtitle)
                    text.lineLimit(1).frame(idealWidth: 0)
                }
                Color.clear.frame(width: 0, height: 0)
            }
        } else {
            text.lineLimit(1)
        }
        #else
        text.lineLimit(1)
        #endif
    }

    /// Folded to its header on iPhone (the keyboard up for the other tile),
    /// what's arrived in its conversation since, in the topic's place: "3
    /// new · 1 mention". Nil otherwise, or with nothing new, for the topic.
    private var foldedSummary: String? {
        guard tileContext.isFoldedToHeader else { return nil }
        return TileUnread(buffer: buffer).summary
    }

    var body: some View {
        HStack(spacing: 10) {
            if let compactShell, compactShell.showsSidebarButton {
                IconButton(systemImage: "sidebar.leading", help: "Show Networks and Channels") {
                    compactShell.toggleSidebar()
                }
                .padding(.trailing, -6)
            }
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    #if os(iOS)
                    let nameAndCount = isLargeText && !titleOpensSwitcher && buffer.kind == .channel
                    #else
                    let nameAndCount = false
                    #endif
                    if nameAndCount {
                        #if os(iOS)
                        largeTextNameAndCount
                        #endif
                    } else {
                        title
                            .foregroundStyle(theme[headerLook.titleKey])
                    }
                    if titleOpensSwitcher {
                        Image(systemName: "chevron.down")
                            .font(.ui(size: 11, weight: .bold))
                            .foregroundStyle(theme[ThemeKey.titleBarSecondaryForeground])
                            .accessibilityHidden(true)
                        let mentions = mentionsElsewhere
                        if mentions > 0 {
                            Text("\(mentions)")
                                .font(.ui(size: 10, weight: .bold).monospacedDigit())
                                .foregroundStyle(theme[ThemeKey.sidebarHighlightBadgeForeground])
                                .padding(.horizontal, 6)
                                .padding(.vertical, 1)
                                .background(Capsule().fill(theme[ThemeKey.sidebarHighlightBadgeBackground]))
                                .accessibilityLabel(StatusAnnouncement.count(mentions, "mention", "mentions") + " elsewhere")
                        }
                    } else if buffer.kind == .channel, !nameAndCount {
                        let members = StatusAnnouncement.count(buffer.memberCount, "member", "members")
                        Text("\(buffer.memberCount)")
                            .font(.ui(size: 11, weight: .medium).monospacedDigit())
                            .foregroundStyle(theme[ThemeKey.titleBarSecondaryForeground])
                            .help(members)
                            .accessibilityLabel(members)
                    }
                }
                .contentShape(Rectangle())
                .onTapGesture { titleAction?() }
                // One stop for VoiceOver, not four: "#vela, 42 members,
                // Offline". A button when tapping it does something.
                .accessibilityElement(children: .combine)
                // The network's state, when it isn't connected: the
                // bubble over the messages shows it, the title says it.
                .accessibilityValue(session.connectionState == .connected ? "" : TabDescriptions.connection(session.connectionState))
                .accessibilityAddTraits(titleAction != nil ? .isButton : [])
                .accessibilityHint(titleHint)
                .modifier(AccessibilityDefaultAction(titleAction))
                // The title bar's right-click and long-press menu, for
                // VoiceOver.
                .accessibilityActions {
                    #if os(iOS)
                    // The panels over the conversation, on iPhone: here
                    // too, for when there are no buttons for them
                    // (`navigation.panelButtons`) and a swipe is hard to
                    // make with VoiceOver.
                    if let compactShell {
                        if compactShell.hasSidebarPanel {
                            Button("Show Networks and Channels") { compactShell.toggleSidebar() }
                        }
                        if buffer.kind == .channel {
                            Button("Show Members") {
                                TileActions.toggleMembers(from: tileContext.id, app: app, uiState: uiState, shell: compactShell)
                            }
                        }
                    }
                    Button("Commands…") { CommandField.open(.commands, uiState: uiState) }
                    Button("Go to Conversation…") { uiState.commandPalette = .buffers }
                    Button("Find in Conversation…") { uiState.showConversationFind(bufferID: buffer.id) }
                    Button("Settings…") { uiState.showsSettings = true }
                    #endif
                    if ChannelTitleBar.canHide(app.settings, uiState: uiState) {
                        Button(ChannelTitleBar.hideTitle) {
                            ChannelTitleBar.hide(settings: app.settings, uiState: uiState)
                        }
                    }
                }
                if let summary = foldedSummary {
                    Text(summary)
                        .font(.ui(size: 11, weight: .semibold))
                        .foregroundStyle(theme[ThemeKey.titleBarForeground])
                        .lineLimit(1, largeText: 2)
                } else if let subtitle = BufferTitle.subtitle(for: buffer, in: session) {
                    topic(subtitle)
                        .help(subtitle)
                        // One short line is too short to tap reliably: the
                        // header's room below it takes the touch too (not
                        // the title's, above it).
                        .touchTargetInset(opensTopic ? 8 : 0, edges: .bottom)
                        .onTapGesture { if opensTopic { showTopic.toggle() } }
                        .accessibilityAddTraits(opensTopic ? .isButton : [])
                        .accessibilityHint(opensTopic ? topicHint : "")
                        .modifier(AccessibilityDefaultAction(opensTopic ? { showTopic.toggle() } : nil))
                        .popover(isPresented: $showTopic, arrowEdge: TopicPopover.arrowEdge) {
                            TopicPopover(buffer: buffer, session: session)
                        }
                        .touchTargetOutset(opensTopic ? 8 : 0, edges: .bottom)
                }
            }
            // At the accessibility text sizes, the name (and the topic under
            // it) gets the room the buttons leave before the space beside
            // them does.
            .layoutPriority(isLargeText ? 1 : 0)
            Spacer(minLength: 8)
            if tileContext.isFolded {
                FoldedTilesButton()
            }
            #if os(iOS)
            if showsTileMenuButton, let id = tileContext.id {
                TileMenuButton(tile: id)
                    // Spaced as the buttons beside it are.
                    .padding(.trailing, -10)
            }
            #endif
            HeaderAccessoryButtons(
                buffer: buffer, session: session, showsTopicButton: false, foldsExtras: foldsExtras, searchStyle: searchStyle,
                trailingRoom: compactShell == nil ? nil : Self.compactTrailingPadding
            )
            .tileDragShift(.headerButtons)
        }
        .padding(.leading, leadingPadding)
        .padding(.trailing, compactShell == nil ? Self.trailingPadding : Self.compactTrailingPadding)
        // In an iPad window, its first thing (the name, or the sidebar's
        // button) beside iPadOS's window controls, not under them.
        .leavesRoomForWindowControls(room: $windowControlsRoom)
        #if os(iOS)
        // 52 points, or taller on iPhone and iPad as the title and topic
        // grow with the text size (a second line each at the accessibility
        // sizes).
        .padding(.vertical, 4)
        .frame(minHeight: 52)
        #else
        .frame(height: 52)
        #endif
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width in
            self.width = width
            fitButtons()
        }
        .onChange(of: windowControlsRoom) { fitButtons() }
        // The window's bell is in one header: the tile hosting the
        // window's accessories says whether it folded.
        .onChange(of: foldsExtras, initial: true) { _, folds in
            if tileContext.hostsAccessories { uiState.isActivityBellFolded = folds }
        }
        .onDisappear { if tileContext.hostsAccessories { uiState.isActivityBellFolded = false } }
        .surfaceBackground(headerLook.backgroundKey, on: .content)
        // Its background at the tile's new width while a divider is
        // dragged.
        .tileDragBackground(theme[headerLook.backgroundKey])
        .devTag(
            "Chat header",
            tokens: [ThemeKey.titleBarBackground, ThemeKey.titleBarForeground, ThemeKey.titleBarSecondaryForeground, ThemeKey.titleBarBorder],
            font: .system(size: 14, weight: .semibold),
            padding: EdgeInsets(top: 0, leading: trafficLightInset(style: style, sidebarCollapsed: app.settings[.sidebarCollapsed]), bottom: 0, trailing: 12)
        )
        .overlay(alignment: .bottom) {
            Rectangle().fill(theme[headerLook.borderKey]).frame(height: 1).tileDragStretched()
        }
        .windowTitleBarArea(if: tileContext.dragsWindow)
        .allowsWindowActivationEvents(true)
        .channelTitleBarMenu()
    }
}

/// Buffer title/subtitle text shared by the header and the tab stacks.
enum BufferTitle {
    @MainActor
    static func title(for buffer: BufferModel, in session: NetworkSession) -> String {
        buffer.kind == .server ? session.displayName : buffer.name
    }

    @MainActor
    static func subtitle(for buffer: BufferModel, in session: NetworkSession) -> String? {
        switch buffer.kind {
        case .channel:
            buffer.topic.map { IRCFormatting.strip($0) } ?? (buffer.isJoined ? "No topic" : buffer.isDetached ? "Detached" : "Not joined")
        case .query:
            buffer.member(named: buffer.name)?.userHost ?? session.displayName
        case .server:
            "\(session.config.host):\(session.config.port)\(session.config.useTLS ? " · TLS" : "")"
        }
    }
}

/// Search or Commands (its field, or a magnifying glass), media toggle,
/// member-list toggle, the Activity bell and (in title-bar tab mode) a
/// topic button; on iPhone and iPad without a sidebar, the Settings gear
/// last (`HeaderSettingsButton`). With several tiles, Search or Commands,
/// the bell and the gear are the window's: only the tile hosting its
/// accessories has them.
struct HeaderAccessoryButtons: View {
    @Environment(AppModel.self) private var app
    @Environment(UIState.self) private var uiState
    @Environment(\.compactShell) private var compactShell
    @Environment(\.tileContext) private var tileContext
    @Environment(\.chatStyle) private var style
    let buffer: BufferModel
    let session: NetworkSession
    var showsTopicButton: Bool
    /// In a compact layout short of room: one More menu in place of the
    /// buttons (`ChatHeaderView`).
    var foldsExtras = false
    /// Search or Commands in a regular layout: the field where the title
    /// bar has room for it (`ChatHeaderView`), else a magnifying glass, as
    /// beside tabs in the title bar. (A compact layout's is a magnifying
    /// glass, among its buttons.)
    var searchStyle: HeaderSearchStyle = .magnifier
    /// The room after the buttons, to the edge of the screen or window,
    /// where it's too little for the bell's count to hang past the bell
    /// (`ChatHeaderView.compactTrailingPadding`): the bell gets it when it's
    /// the last button. Nil where there's room enough.
    var trailingRoom: CGFloat? = nil

    @State private var showTopic = false

    var body: some View {
        let settings = app.settings
        // What the window has once: with several tiles, in the one hosting
        // the window's accessories (or the title bar's strip, with the tabs
        // there: `TitleBarTabStack`).
        let hostsWindowAccessories = !tileContext.isTiled || tileContext.hostsAccessories
        HStack(spacing: 2) {
            if compactShell == nil, hostsWindowAccessories {
                switch searchStyle {
                case .field: CommandFieldBar()
                case .magnifier: CommandFieldMagnifier()
                }
            }
            if showsTopicButton, buffer.kind == .channel {
                IconButton(systemImage: "info.circle", help: "Topic and channel info") { showTopic.toggle() }
                    .popover(isPresented: $showTopic, arrowEdge: TopicPopover.arrowEdge) {
                        TopicPopover(buffer: buffer, session: session)
                    }
            }
            if let compactShell, foldsExtras {
                CompactMoreMenu(buffer: buffer, shell: compactShell)
            } else if compactShell != nil {
                // Once per window, as the bell is (iPhone's tiles).
                if hostsWindowAccessories {
                    CommandFieldMagnifier()
                }
            } else if buffer.kind != .server {
                let enabled = app.isMediaEnabled(for: buffer.id)
                IconButton(
                    systemImage: enabled ? "photo.on.rectangle" : "photo.on.rectangle.angled",
                    help: enabled ? "Disable inline media in \(buffer.name)" : "Enable inline media in \(buffer.name)",
                    isActive: !enabled,
                    accessibilityLabel: "Inline Media",
                    isSelected: enabled
                ) {
                    app.setMediaEnabled(!enabled, for: buffer.id)
                }
            }
            if foldsExtras {
                // In the More menu.
            } else if let compactShell {
                if hostsWindowAccessories {
                    // Last, with no Members button or gear after it: its
                    // count kept on screen (#104).
                    let isLast = !(buffer.kind == .channel && compactShell.showsMembersButton) && !HeaderSettingsButton.isShown(for: style)
                    ActivityButton(trailingRoom: isLast ? trailingRoom : nil)
                }
                if buffer.kind == .channel, compactShell.showsMembersButton {
                    IconButton(systemImage: "person.2", help: "Members") {
                        TileActions.toggleMembers(from: tileContext.id, app: app, uiState: uiState, shell: compactShell)
                    }
                }
            } else {
                if buffer.kind == .channel {
                    // The member list is the active tile's, shown or not as
                    // the layout has it (`PaneDefaults`): in another tile,
                    // the button makes that tile active and shows its members.
                    let showsMine = settings.memberListShown && tileContext.isActive
                    IconButton(
                        systemImage: "person.2",
                        help: showsMine ? "Hide Member List" : "Show Member List",
                        isActive: showsMine,
                        accessibilityLabel: "Member List",
                        isSelected: showsMine
                    ) {
                        if !tileContext.isActive, let id = tileContext.id {
                            app.activateTile(id)
                            settings.memberListShown = true
                        } else {
                            settings.memberListShown.toggle()
                        }
                    }
                }
                // Once per window, as Search or Commands is.
                if hostsWindowAccessories {
                    ActivityButton()
                }
            }
            // In the More menu when the buttons fold; once per window, as
            // the bell is.
            if !foldsExtras, HeaderSettingsButton.isShown(for: style), hostsWindowAccessories {
                HeaderSettingsButton()
            }
        }
    }
}

/// Settings' gear at the end of the header on iPhone and iPad, in the
/// layouts without a sidebar (tabs anywhere, Focus), whose own gear is at
/// its bottom. Without it, only touching and holding the conversation's
/// name led to Settings there, and nothing did with tabs in the title bar.
/// Also on the title bar's tab strip, with nothing selected, and on
/// Discover's header. Always shown: hiding it could leave no way back to
/// Settings. The Mac has the Vela menu and ⌘,.
struct HeaderSettingsButton: View {
    @Environment(UIState.self) private var uiState

    static func isShown(for style: ChatStyle) -> Bool {
        #if os(iOS)
        style.navigationStyle != .sidebar
        #else
        false
        #endif
    }

    var body: some View {
        #if os(iOS)
        IconButton(systemImage: "gearshape", help: "Settings") {
            uiState.showsSettings = true
        }
        #endif
    }
}

/// The header's buttons as one menu, in a compact layout short of room:
/// Settings first (the gear folds into it too, without a sidebar), then
/// Activity, search, members and inline media.
private struct CompactMoreMenu: View {
    @Environment(AppModel.self) private var app
    @Environment(UIState.self) private var uiState
    @Environment(\.theme) private var theme
    @Environment(\.tileContext) private var tileContext
    let buffer: BufferModel
    let shell: CompactShell

    var body: some View {
        let unread = app.activity.unreadCount
        Menu {
            #if os(iOS)
            // First, where the largest text sizes don't push it below the
            // menu's fold.
            Section {
                Button {
                    uiState.showsSettings = true
                } label: {
                    Label("Settings…", systemImage: "gearshape")
                }
            }
            #endif
            Button {
                uiState.activityWantsKeyboard = false
                uiState.isActivityShown.toggle()
            } label: {
                Label(unread > 0 ? "Activity (\(unread))" : "Activity", systemImage: "bell")
            }
            // Search or Commands by touch, on either list; a keyboard has
            // ⌘F and ⇧⌘P.
            Button {
                CommandField.open(.commands, uiState: uiState)
            } label: {
                Label("Commands…", systemImage: "command")
            }
            Button {
                CommandField.open(.messages, uiState: uiState, wantsKeyboard: true)
            } label: {
                Label("Search Messages", systemImage: "magnifyingglass")
            }
            #if os(iOS)
            Button {
                uiState.showConversationFind(bufferID: buffer.id)
            } label: {
                Label("Find in Conversation…", systemImage: "text.magnifyingglass")
            }
            #endif
            if buffer.kind == .channel, shell.showsMembersButton {
                Button {
                    TileActions.toggleMembers(from: tileContext.id, app: app, uiState: uiState, shell: shell)
                } label: {
                    Label("Members", systemImage: "person.2")
                }
            }
            if buffer.kind != .server {
                let enabled = app.isMediaEnabled(for: buffer.id)
                Button {
                    app.setMediaEnabled(!enabled, for: buffer.id)
                } label: {
                    Label(enabled ? "Turn Off Inline Media" : "Turn On Inline Media", systemImage: "photo.on.rectangle")
                }
            }
            // One of several tiles: its own menu, as its header's touch
            // and hold has it.
            if tileContext.isTiled, let id = tileContext.id {
                Menu {
                    TileMenuItems(tile: id, arrangements: true)
                } label: {
                    Label("Tile", systemImage: "square.split.2x2")
                }
            }
        } label: {
            // Capped as the header's other buttons are (`IconButton`): the
            // glyph keeps its size at every text size, and a touch and hold
            // shows its name large instead.
            Image(systemName: "ellipsis.circle")
                .font(.ui(size: 13, upTo: 24, weight: .medium))
                .frame(width: 44, height: 44)
                .foregroundStyle(theme[ThemeKey.titleBarSecondaryForeground])
                .overlay(alignment: .topTrailing) {
                    if unread > 0 {
                        Circle()
                            .fill(theme[ThemeKey.activityBadgeBackground])
                            .frame(width: 9, height: 9)
                            .offset(x: -9, y: 10)
                    }
                }
                .contentShape(Rectangle())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        #if os(iOS)
        .accessibilityShowsLargeContentViewer {
            Label("More", systemImage: "ellipsis.circle")
        }
        #endif
        .accessibilityLabel(unread > 0 ? "More, \(unread) new in Activity" : "More")
        .pressOpensMenu(identifier: "compact-more-menu")
    }
}

/// When VoiceOver says the open conversation's network dropped or came
/// back. The pill in the title shows it to the eye, but nothing moves the
/// VoiceOver cursor there, so a dropped connection would go unnoticed
/// until a message failed to send.
///
/// Only a change it saw happen: not the connecting at launch (the network
/// was never online while watched), not a network already offline when
/// one of its conversations was opened, and once per change (connecting
/// and registering are still offline). "Back online" only follows a drop
/// it announced.
nonisolated struct ConnectionAnnouncer: Equatable {
    private var networkID: UUID?
    private var wasOnline = false
    /// Went offline while watched, and hasn't come back yet.
    private var dropped = false

    /// What to say now that the watched network (or another one, after
    /// switching conversations) is in `state`; nil for nothing.
    mutating func observe(networkID: UUID, name: String, state: IRCConnectionState) -> String? {
        let online = state == .connected
        defer {
            self.networkID = networkID
            wasOnline = online
        }
        // Another network: start over, quietly.
        guard self.networkID == networkID else {
            dropped = false
            return nil
        }
        switch (wasOnline, online) {
        case (true, false):
            dropped = true
            return "\(name) went offline"
        case (false, true) where dropped:
            dropped = false
            return "\(name) is back online"
        default:
            return nil
        }
    }
}

extension View {
    /// Says when `session` (the open conversation's network) drops or
    /// comes back, with VoiceOver (`ConnectionAnnouncer`), and when it
    /// stops because the network didn't accept the login.
    func announcesConnectionChanges(of session: NetworkSession?) -> some View {
        modifier(ConnectionAnnouncements(session: session))
    }
}

private struct ConnectionAnnouncements: ViewModifier {
    let session: NetworkSession?
    @State private var announcer = ConnectionAnnouncer()

    private struct Watched: Equatable {
        let id: UUID
        let state: IRCConnectionState
    }

    private struct WatchedLogin: Equatable {
        let id: UUID
        let refusal: LoginRefusal?
    }

    func body(content: Content) -> some View {
        content
            .onChange(of: session.map { Watched(id: $0.id, state: $0.connectionState) }, initial: true) { _, watched in
                guard let watched, let session else { return }
                if let text = announcer.observe(networkID: watched.id, name: session.displayName, state: watched.state) {
                    StatusAnnouncement.post(text)
                }
            }
            // Once, as it happens: not for a network that had stopped
            // before its conversation was opened.
            .onChange(of: session.map { WatchedLogin(id: $0.id, refusal: $0.stoppedAtLogin) }) { old, new in
                guard let new, let refusal = new.refusal, old?.id == new.id, old?.refusal == nil, let session else { return }
                StatusAnnouncement.post(refusal.summary(network: session.displayName))
            }
    }
}

/// The channel's topic, from the title bar.
///
/// When you may set it (`NetworkSession.canSetTopic(in:)`: a halfop or
/// higher, or anyone in a channel without `+t`), it's a field: change it
/// and press Return or Set Topic. Empty clears it. Formatting codes aren't
/// shown, so a topic you change loses its colors and bold.
///
/// On iPhone and iPad, a popover under the title bar too, in the theme's
/// popover colors, not a sheet: iOS would otherwise turn it into one on a
/// phone, the topic a band across the middle of the screen.
struct TopicPopover: View {
    @Environment(AppModel.self) private var app
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss
    @Environment(IntelligenceServices.self) private var intelligence
    @Environment(\.openWindow) private var openWindow
    let buffer: BufferModel
    let session: NetworkSession

    @State private var draft = ""
    @FocusState private var isEditing: Bool

    /// Under the title bar.
    static var arrowEdge: Edge { PopoverEdge.below }

    var body: some View {
        let canEdit = session.canSetTopic(in: buffer)
        VStack(alignment: .leading, spacing: 10) {
            if canEdit {
                editor
            } else {
                Text(topic.isEmpty ? String(localized: "No topic") : topic)
                    .font(.ui(size: 13))
                    .foregroundStyle(theme[topic.isEmpty ? ThemeKey.chatSecondaryForeground : ThemeKey.popoverForeground])
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if canEdit || buffer.topicSetBy != nil {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    if let setBy = buffer.topicSetBy {
                        Text("Set by \(setBy)")
                            .font(.ui(size: 11))
                            .foregroundStyle(theme[ThemeKey.chatSecondaryForeground])
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    if canEdit {
                        if let remaining {
                            Text("\(remaining)")
                                .font(.ui(size: 11).monospacedDigit())
                                .foregroundStyle(theme[ThemeKey.chatSecondaryForeground])
                                .accessibilityLabel("\(remaining) characters left")
                        }
                        Button("Set Topic", action: save)
                            .buttonStyle(ThemedButtonStyle(prominent: true))
                            .disabled(!hasChanges)
                    }
                }
            }
            // This conversation's Recap, a tap on its name away.
            if RecapActions.isOffered(app.settings) {
                Rectangle()
                    .fill(theme[ThemeKey.popoverBorder])
                    .frame(height: 1)
                    .accessibilityHidden(true)
                Button {
                    dismiss()
                    RecapActions.open(RecapActions.scope(for: buffer, intelligence: intelligence), openWindow: openWindow)
                } label: {
                    Label("Recap…", systemImage: "text.line.magnify")
                        .font(.ui(size: 13, weight: .medium))
                        .foregroundStyle(theme[ThemeKey.accent])
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .touchTargetInset(8)
                }
                .buttonStyle(.plain)
                .touchTargetOutset(8)
                .accessibilityHint("A Recap of \(buffer.name) since your first unread message")
            }
        }
        .padding(14)
        .frame(width: Self.width, alignment: .leading)
        .background(theme[ThemeKey.popoverBackground])
        .onAppear { draft = topic }
        #if os(iOS)
        .presentationCompactAdaptation(.popover)
        .presentationBackground(theme[ThemeKey.popoverBackground])
        #endif
    }

    /// The topic as shown, without formatting codes.
    private var topic: String {
        buffer.topic.map { IRCFormatting.strip($0) } ?? ""
    }

    private var hasChanges: Bool {
        draft.trimmingCharacters(in: .whitespaces) != topic
    }

    private var editor: some View {
        TextField("Topic", text: $draft, prompt: Text("No topic").foregroundStyle(theme[ThemeKey.inputPlaceholder]), axis: .vertical)
            .promptColor("No topic", theme[ThemeKey.inputPlaceholder])
            .lineLimit(1...8)
            .textFieldStyle(.plain)
            .font(.ui(size: 13))
            .foregroundStyle(theme[ThemeKey.inputForeground])
            .focused($isEditing)
            .onSubmit(save)
            // Topics are one line: Return sets it, on iPhone too, where a
            // field of several lines would take it as a new line.
            .onChange(of: draft) { _, text in
                guard text.contains(where: \.isNewline) else { return }
                draft = text.filter { !$0.isNewline }
                save()
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(theme[ThemeKey.inputBackground])
            )
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .strokeBorder(
                        isEditing ? theme[ThemeKey.inputFocusBorder] : theme[ThemeKey.inputBorder],
                        lineWidth: isEditing ? 1.5 : 1
                    )
            )
            .accessibilityLabel("Topic")
    }

    /// Characters left under the server's limit (`TOPICLEN`), once there
    /// are fewer than 50.
    private var remaining: Int? {
        guard let limit = session.isupport.topicLength else { return nil }
        let left = limit - draft.utf8.count
        return left < 50 ? left : nil
    }

    private func save() {
        guard session.canSetTopic(in: buffer), hasChanges else { return }
        session.setTopic(draft.trimmingCharacters(in: .whitespaces), in: buffer)
        dismiss()
    }

    /// Narrower on iPhone, so the popover clears the screen's edges.
    private static var width: CGFloat {
        #if os(iOS)
        UIDevice.current.userInterfaceIdiom == .phone ? 320 : 360
        #else
        360
        #endif
    }
}
