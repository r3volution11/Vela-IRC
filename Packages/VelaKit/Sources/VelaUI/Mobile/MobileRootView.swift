// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

#if os(iOS)
import SwiftUI
import VelaCore
import VelaStore
import VelaTheme

/// The main window on iPhone and iPad.
///
/// - With room (an iPad in regular width), it's the Mac's window: the
///   sidebar or tabs, the conversation and the member list side by side
///   (`RegularMobileLayout`).
/// - Compact (iPhone, or a narrow iPad window), the conversation fills the
///   screen and the sidebar and the member list slide over it, from a
///   button or a swipe (`CompactMobileLayout`).
/// - With the window sizes on (Vela 2.7, `WindowSizes`), a Narrow window
///   in the Sidebar layout gets the panels too, whatever its size class
///   (an iPad window at a large text size, or Stage Manager's narrow
///   ones), and a Medium one the rail by the member list (`PanePick`).
struct MobileRootView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.scenePhase) private var scenePhase
    @Environment(UIState.self) private var uiState
    @Environment(\.theme) private var theme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        @Bindable var uiState = uiState
        MobileLayouts()
        // Tabs in the title bar give way to another layout where they
        // don't fit (`TitleBarFallback`): the window's width, for that.
        .tracksTitleBarFallback()
        // Its size, Narrow, Medium or Wide, for what fits it (`WindowSizes`).
        .measuresWindowSize()
        // A new text size lays the window out again: the interface's text
        // reads its size when drawn (`Font.ui`), not from the environment.
        .id(dynamicTypeSize)
        // For what reads the text size outside a view: the menus and the
        // member list's default on iPad (`PaneDefaults`).
        .onChange(of: dynamicTypeSize, initial: true) { _, size in
            SystemTextSize.shared.isAccessibilitySize = size.isAccessibilitySize
        }
        // Set Up Vela over the whole screen on iPhone, or in a sheet.
        // Outside what a new text size builds again, and inside the
        // window's Quick Connect, which its channels use.
        .setupGuidePresentation()
        // Quick Connect and Report for the welcome screen's and Discover's
        // channels, and Quick Connect for channel links: here, outside
        // what a new size builds again, so Quick Connect stays open
        // through it (on the Mac, those screens have their own).
        .channelBrowserDialogs(takesLinks: true)
        // F6 and ⇧F6 from UIKit's key commands (`AreaCycleKeys`), unless
        // a sheet over the conversation has the keys (`MenuInvocation`).
        .onAppear {
            AreaCycleKeys.perform = { [app, uiState] forward in
                guard !uiState.coversConversation else { return }
                VelaCommandCatalog.focusAdjacentArea(forward: forward, app: app, uiState: uiState, settings: app.settings)
            }
        }
        // ⌘1–⌘9, with a keyboard.
        .background { TabShortcutButtons() }
        // A conversation dragged onto the tiles: where it would go.
        .overlay {
            TileDropOverlay()
        }
        // An expanded video fills the window, below the command palette.
        .overlay {
            ExpandedVideoOverlay()
        }
        .activityOverlays()
        // While the palette or Search or Commands is open, VoiceOver
        // stays in it: the window behind is hidden. Their isModal trait
        // alone left the conversation's messages in the accessibility tree
        // beside them. VoiceOver's Esc gesture closes them (`.escape`).
        // (Search or Commands draws the field you type in itself, in front
        // of the title bar's, so it isn't hidden with the window.)
        // (`isEnabled`: an ancestor's `.accessibilityHidden(false)` would
        // undo a conditional hide beneath it.)
        .accessibilityHidden(true, isEnabled: uiState.commandPalette != nil || uiState.commandField != nil)
        .commandFieldOverlay()
        .overlay(alignment: .top) {
            if let mode = uiState.commandPalette {
                CommandPaletteView(mode: mode, byShortcut: uiState.commandPaletteByShortcut)
                    .id(mode)
            }
        }
        // A link Vela couldn't follow; Undo after leaving or closing
        // something; Back to Recap after a Recap's link.
        .overlay(alignment: .top) {
            MobileNotices()
        }
        // Undo, Redo and the system's undo gestures reach the window's
        // undo manager even with nothing else taking the keyboard.
        .background { UndoResponder() }
        // File → Close Tab (⌘W) closes the tab, as in the Mac's main
        // window, unless a sheet or Activity is in front of it.
        .focusedSceneValue(\.isVelaMainWindow, !uiState.coversConversation && !uiState.isActivityShown)
        // Under the status bar, the title bar's color; under the home
        // indicator, the message box's.
        .background {
            VStack(spacing: 0) {
                theme[ThemeKey.titleBarBackground]
                theme[ThemeKey.inputContainerBackground]
            }
            .ignoresSafeArea()
        }
        .mainWindowSupport()
        // The window's undo manager, for undoing leaving, removing and
        // closing, and Activity's Remove and Clear All.
        .background(WindowUndoManagerBridge(app: app))
        // `reportsSystemEvents()` is on the scene's root (MobileScenes), so
        // it reports while the Community Terms show too.
        // The Home Screen icon follows appearance.appIcon, chosen here or
        // (with sync) on another device: as it changes, and as Vela becomes
        // active (iOS cancels a change asked for while it launches).
        .onChange(of: app.settings[.appearanceAppIcon]) { _, icon in
            HomeScreenIcon.apply(icon)
        }
        .onChange(of: scenePhase, initial: true) { _, phase in
            if phase == .active { HomeScreenIcon.apply(app.settings[.appearanceAppIcon]) }
        }
        .sheet(isPresented: $uiState.showsSettings) {
            MobileSettingsView()
                .sheetCorners()
        }
        .sheet(isPresented: $uiState.showsTabOverview) {
            CompactTabOverview()
                .sheetCorners()
                .takesKeysFromBehind()
        }
        // From Settings (About), What's New comes over Settings, from its
        // sheet (`MobileSettingsView`): only one sheet can come from here.
        .sheet(isPresented: Binding(
            get: { uiState.showsWhatsNew && !uiState.showsSettings },
            set: { uiState.showsWhatsNew = $0 }
        )) {
            WhatsNewView()
                .sheetCorners()
                .takesKeysFromBehind()
        }
        // A Recap over the conversation, from its buttons, the palette or
        // Siri. Another sheet in the way closes first.
        .sheet(item: Binding(
            get: { uiState.showsSettings || uiState.showsTabOverview ? nil : uiState.recap },
            set: { uiState.recap = $0 }
        )) { presentation in
            RecapSheetView(presentation: presentation)
                .presentationDetents([.large])
                .sheetCorners()
                .takesKeysFromBehind()
        }
        // A network's channels (All Channels on …).
        .sheet(item: Binding(
            get: { uiState.showsSettings || uiState.showsTabOverview || uiState.recap != nil ? nil : uiState.channelList },
            set: { uiState.channelList = $0 }
        )) { presentation in
            NetworkChannelsView(networkID: presentation.networkID)
                .presentationDetents([.large])
                .sheetCorners()
                .takesKeysFromBehind()
        }
        .onAppear {
            RecapWindowRouter.shared?.installPresenter { [uiState] value in
                uiState.showRecap(value)
            }
        }
    }
}

/// The compact layout or the regular one: by the size class, or, with the
/// window sizes on, by Vela's pick for the window's committed size
/// (`PanePick.panels` at Narrow). Its own view, so a commit or a new chat
/// style runs only this body, not the window's.
private struct MobileLayouts: View {
    @Environment(AppModel.self) private var app
    @Environment(UIState.self) private var uiState
    @Environment(\.chatStyle) private var style
    @Environment(\.horizontalSizeClass) private var sizeClass

    var body: some View {
        let pick = MobileLayoutChoice.pick(settings: app.settings, uiState: uiState, style: style)
        let isCompact = MobileLayoutChoice.isCompact(sizeClass: sizeClass, pick: pick)
        Group {
            if isCompact {
                CompactMobileLayout()
            } else {
                RegularMobileLayout(pick: pick)
            }
        }
        // For the menus' Toggle Sidebar and Toggle Member List, ⌥⌘1, ⌥⌘4
        // and F6, which show the compact layout's panels.
        .onChange(of: isCompact, initial: true) { _, compact in
            uiState.isCompactLayout = compact
            if !compact { uiState.compactPanel = nil }
        }
    }
}

/// Which of the two layouts the window shows (`MobileLayouts`), for what
/// outside them has to agree: Set Up Vela covers the screen exactly when
/// the window has the compact layout (`setupGuidePresentation()`), and
/// otherwise takes the conversation's place beside the sidebar.
@MainActor
enum MobileLayoutChoice {
    /// Vela's pick for the window's committed size (`own` while the window
    /// sizes are off).
    static func pick(settings: SettingsStore, uiState: UIState, style: ChatStyle) -> PanePick {
        settings.panePick(at: uiState.windowSizes.window, navigation: style.navigationStyle, chosen: style.bySize.windowLayout)
    }

    /// The compact layout: a compact size class, or Vela's panels for a
    /// Narrow window, whatever its size class.
    static func isCompact(sizeClass: UserInterfaceSizeClass?, pick: PanePick) -> Bool {
        sizeClass == .compact || pick == .panels
    }
}

/// The Mac's window on an iPad with room: sidebar | conversation | members.
///
/// It decides what fits as it's laid out, from the window's width
/// (`PaneDefaults`): making room for the conversation, the member list
/// starts hidden where it doesn't fit beside the sidebar and a readable
/// conversation, and shown there, the sidebar steps back under the
/// conversation to its rail. At the accessibility text sizes, with the
/// list hidden, the sidebar takes its room, as wide as the window allows
/// (`wideLayoutWidth`). In a Medium window (`pick`, Vela's for the
/// window's size), the sidebar steps back whenever the list shows.
private struct RegularMobileLayout: View {
    @Environment(AppModel.self) private var app
    @Environment(\.chatStyle) private var style
    @Environment(\.theme) private var theme
    /// With Reduce Motion the member list appears in place, without sliding
    /// in, and a sidebar stepping back crossfades to its rail.
    @Environment(\.reducesMotion) private var reduceMotion

    /// Vela's pick for the window's size (`own` while the window sizes are
    /// off).
    var pick: PanePick = .own

    /// The member list's width while its divider is dragged.
    @State private var memberListDragWidth: Double?

    var body: some View {
        let settings = app.settings
        let selectedBuffer = app.selectedBuffer
        let panes = settings[.navigationPanes]
        let usesSidebar = style.navigationStyle == .sidebar
        let railAndChannels = settings[.sidebarWideStyle] == .railAndChannels
        let makesRoom = settings.makesRoomForConversation
        let byRail = pick == .railByMembers
        // The window's width as it's laid out, from the first layout on: a
        // sidebar that widened a moment later, measured after it, left a
        // conversation still loading blank.
        GeometryReader { proxy in
            let window = Double(proxy.size.width)
            let wide = settings.widePanes(
                navigation: style.navigationStyle, fontSize: style.fontSize,
                window: window, isChannel: selectedBuffer?.kind == .channel, pick: pick
            )
            let stepsBack = wide.sidebarStepsBack
            HStack(spacing: 0) {
                if usesSidebar {
                    if railAndChannels {
                        // Stepped back, its channels stay under the
                        // conversation, and the rail of networks in view.
                        RailAndChannelsSidebar()
                            .environment(\.sidebarStepsBack, stepsBack)
                            .frame(width: stepsBack ? NetworkRail.width(for: .beside) : nil, alignment: .leading)
                            .modifier(WidePane(style: panes, edge: .leading, colors: [
                                (NetworkRail.width(for: .beside), theme[ThemeKey.railBackground]),
                                (nil, theme[ThemeKey.sidebarBackground]),
                            ]))
                    } else {
                        // Rounds its own corners when floating, so the tree the
                        // collapsed rail floats over the conversation isn't cut.
                        // Stepped back, it keeps its width under the
                        // conversation, which covers all but its rail.
                        SidebarContainer()
                            .environment(\.roundsSidebarPanel, panes == .floating)
                            .environment(\.sidebarStepsBack, stepsBack)
                            .frame(width: stepsBack ? SidebarMetrics.railWidth : nil, alignment: .leading)
                            .modifier(WidePane(
                                style: panes, edge: .leading,
                                colors: [(nil, theme[settings[.sidebarCollapsed] ? ThemeKey.railBackground : ThemeKey.sidebarBackground])],
                                shapesItself: true
                            ))
                    }
                }
                HStack(spacing: 0) {
                    ChatColumnView()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    if wide.showsMembers, let buffer = selectedBuffer, let session = app.selectedSession {
                        PaneDivider(
                            width: settings[.memberListWidth],
                            range: 120...320,
                            edge: .trailing,
                            colorKey: ThemeKey.memberListBorder,
                            liveWidth: $memberListDragWidth
                        ) { settings[.memberListWidth] = $0 }
                        MemberListView(buffer: buffer, session: session)
                            .frame(width: memberListDragWidth ?? settings[.memberListWidth])
                            .modifier(WidePane(style: panes, edge: .trailing, colors: [(nil, theme[ThemeKey.memberListBackground])]))
                            .transition(reduceMotion ? .identity : .move(edge: .trailing))
                    }
                }
                // Over a sidebar that steps back under it.
                .modifier(OverSteppedBackSidebar(isOn: (makesRoom || byRail) && usesSidebar, stepsBack: stepsBack))
            }
            // A size's commit turns these off (`WindowSizes.commit`).
            .animation(reduceMotion ? nil : .snappy(duration: 0.28), value: wide.showsMembers)
            .animation(reduceMotion ? nil : .snappy(duration: 0.28), value: stepsBack)
            // Only where the sidebar takes a hidden list's room for names:
            // elsewhere a new width needn't reach the sidebar.
            .environment(\.wideLayoutWidth, PaneDefaults.makesRoomForNames ? window : nil)
            .environment(\.wideMemberListShown, wide.memberListShown)
            .onChange(of: wide.hasRoom, initial: true) { _, room in
                PaneRoom.shared.membersHaveRoom = room
            }
            .onChange(of: stepsBack, initial: true) { _, steps in
                PaneRoom.shared.sidebarSteppedBack = steps
            }
        }
        .background {
            // Behind floating panels, to the screen's edges.
            if panes == .floating {
                theme[ThemeKey.windowBackground].ignoresSafeArea()
            }
        }
    }
}

/// How the sidebar or the member list meets the screen's edges
/// (`navigation.panes`).
///
/// - Edge to edge, its colors run on under the status bar and the home
///   indicator, as the Mac's sidebar runs the window's height; its content
///   stays clear of them.
/// - Floating, it's a rounded panel a little in from the edges, over the
///   window's color.
private struct WidePane: ViewModifier {
    @Environment(\.theme) private var theme
    let style: WidePaneStyle
    /// The screen edge it's against.
    let edge: HorizontalEdge
    /// Its colors, left to right, with the widths of all but the last (the
    /// rail, then the channels).
    let colors: [(width: CGFloat?, color: Color)]
    /// It rounds its own corners when floating (`roundsSidebarPanel`).
    var shapesItself = false

    static let inset = WidePaneMetrics.floatingInset

    func body(content: Content) -> some View {
        switch style {
        case .edgeToEdge:
            content.background {
                HStack(spacing: 0) {
                    ForEach(colors.indices, id: \.self) { index in
                        if let width = colors[index].width {
                            colors[index].color.frame(width: width)
                        } else {
                            colors[index].color
                        }
                    }
                }
                .overlay(alignment: edge == .leading ? .trailing : .leading) {
                    Rectangle()
                        .fill(theme[edge == .leading ? ThemeKey.sidebarBorder : ThemeKey.memberListBorder])
                        .frame(width: 1)
                }
                .ignoresSafeArea(edges: .vertical)
            }
        case .floating:
            Group {
                if shapesItself {
                    content
                } else {
                    content.modifier(FloatingPanelShape(isOn: true))
                }
            }
            .shadow(color: .black.opacity(theme.kind == .dark ? 0.4 : 0.12), radius: 12, y: 3)
            .padding(edge == .leading ? .leading : .trailing, Self.inset)
            .padding(.vertical, Self.inset)
        }
    }
}

/// How far floating panes sit in from the screen's edges
/// (`navigation.panes`).
enum WidePaneMetrics {
    static let floatingInset: CGFloat = 10
}

/// Rail and Channels' channels, beside the rail of networks.
enum RailAndChannelsMetrics {
    /// The channels' widths, as `sidebar.width` sets them.
    static let widthRange: ClosedRange<Double> = 180...360
}

/// `sidebar.wideStyle`'s `railAndChannels`: your networks in a rail, and
/// one network's channels beside it, `sidebar.width` wide (drag its edge),
/// or wider at the accessibility text sizes (`PaneDefaults`).
///
/// Where there's no room for the member list beside it and a readable
/// conversation, the channels step back under the conversation and the
/// rail stays (`sidebarStepsBack`): a tap on a network, ⌥⌘1 or F6 bring
/// them forward, which hides the member list.
private struct RailAndChannelsSidebar: View {
    @Environment(AppModel.self) private var app
    @Environment(UIState.self) private var uiState
    @Environment(\.theme) private var theme
    @Environment(\.reducesMotion) private var reduceMotion
    @Environment(\.wideLayoutWidth) private var layoutWidth
    @Environment(\.wideMemberListShown) private var wideMemberListShown
    @Environment(\.sidebarStepsBack) private var stepsBack
    /// The channels' width while their edge is dragged.
    @State private var dragWidth: Double?
    /// ⌥⌘1 or F6, with a keyboard: the keys go through the channels as in
    /// the sidebar, network to network.
    @State private var keyboard = SidebarKeyboardFocus()
    @State private var hasKeyboardFocus = false

    private static let widthRange = RailAndChannelsMetrics.widthRange

    var body: some View {
        let settings = app.settings
        let standard = settings.sidebarWidth(
            inWindow: layoutWidth, beside: NetworkRail.width(for: .beside), memberListShown: wideMemberListShown
        )
        let width = min(Self.widthRange.upperBound, max(Self.widthRange.lowerBound, dragWidth?.rounded() ?? standard))
        HStack(spacing: 0) {
            NetworkRail(placement: .beside)
            // Stepped back, under the conversation: out of reach, for
            // VoiceOver too, until a network brings them forward.
            HStack(spacing: 0) {
                if let id = RailChannelPanel.shownNetwork(app: app, uiState: uiState), let session = app.session(for: id) {
                    RailChannelPanel(session: session, hasKeyboardFocus: hasKeyboardFocus)
                        .frame(width: width)
                }
                if stepsBack {
                    // Its line, without the slider VoiceOver would still
                    // find under the conversation (an accessibility
                    // representation isn't hidden with its view).
                    Rectangle()
                        .fill(theme[ThemeKey.sidebarBorder])
                        .frame(width: 1)
                        .accessibilityHidden(true)
                } else {
                    PaneDivider(width: width, range: Self.widthRange, edge: .leading, liveWidth: $dragWidth) { newWidth in
                        settings[.sidebarWidth] = newWidth.rounded()
                    }
                    .overlay {
                        Rectangle()
                            .fill(theme[ThemeKey.sidebarBorder])
                            .frame(width: 1)
                            .allowsHitTesting(false)
                    }
                }
            }
            .accessibilityHidden(true, isEnabled: stepsBack)
            .allowsHitTesting(!stepsBack)
        }
        .modifier(SidebarKeyboardArea(keyboard: keyboard, hasKeyboardFocus: $hasKeyboardFocus, folds: false))
        .environment(\.sidebarKeyboardFocus, keyboard.handle)
        // A conversation picked elsewhere (the palette, a notification)
        // brings its network's channels.
        .onChange(of: app.selectedBufferID?.networkID) {
            uiState.railNetwork = nil
        }
        // The keyboard starts on the conversation, among its network's
        // channels, whichever network was tapped last. With them stepped
        // back, it brings them forward.
        .onChange(of: hasKeyboardFocus) { _, focused in
            guard focused else { return }
            uiState.railNetwork = nil
            if stepsBack { SidebarStepBack.bringForward(settings) }
        }
    }
}

/// The conversation alone, with the sidebar and the members sliding over
/// it: on iPhone, and in an iPad window too narrow for the Mac's panes.
///
/// With the sidebar (`navigation.style`), `sidebar.compactStyle` picks a
/// drawer, hidden until a swipe or the header's button, or a rail of your
/// networks always at the edge, whose channels slide out beside it.
/// `navigation.panelButtons` off leaves the swipes alone.
private struct CompactMobileLayout: View {
    @Environment(AppModel.self) private var app
    @Environment(UIState.self) private var uiState
    @Environment(\.theme) private var theme
    @Environment(\.chatStyle) private var style
    @Environment(\.reducesMotion) private var reduceMotion
    /// The sidebar's panel with a keyboard (⌥⌘1, F6, Toggle Sidebar).
    @State private var keyboard = SidebarKeyboardFocus()
    @State private var hasKeyboardFocus = false

    /// A panel following a finger: which, opening or closing, and how far
    /// the finger has moved across (negative to the left).
    private struct PanelDrag: Equatable {
        let panel: CompactPanel
        let opening: Bool
        var dx: CGFloat
    }

    @State private var panelDrag: PanelDrag?
    /// The drag under way is the messages' (mostly up and down), something
    /// else's that keeps its drags (a row of tabs, text, a web video's
    /// player), or has no panel to move: it leaves the panels alone until
    /// the finger lifts.
    @State private var dragIgnored = false
    /// Whether a drag started on something that keeps its drags. Not
    /// observed: only the drag asks it.
    @State private var dragKeepers = SidewaysDragFinder()

    var body: some View {
        let panel = uiState.compactPanel
        let settings = app.settings
        let usesSidebar = style.navigationStyle == .sidebar
        let usesRail = usesSidebar && settings[.sidebarCompactStyle] == .rail
        let showsButtons = settings[.navigationPanelButtons]
        let buffer = app.selectedBuffer

        GeometryReader { proxy in
            let panelWidth = min(320, proxy.size.width - (usesRail ? NetworkRail.width(for: .overlay) : 0) - 56)
            HStack(spacing: 0) {
                if usesRail {
                    // Above the conversation, so its channels slide out
                    // from under it.
                    NetworkRail(placement: .overlay)
                        .zIndex(1)
                }
                ChatColumnView()
                    // Under a panel, VoiceOver reads the panel and the
                    // dimmed Close button, not the conversation it covers.
                    .accessibilityHidden(true, isEnabled: panel != nil)
                    .overlay {
                        if panel != nil || panelDrag != nil {
                            Color.black.opacity(0.35 * openness(width: panelWidth))
                                .ignoresSafeArea()
                                .onTapGesture { close() }
                                .accessibilityLabel("Close")
                                .accessibilityAddTraits(.isButton)
                                .accessibilityAction(.escape) { close() }
                                .transition(.opacity)
                        }
                    }
                    .overlay(alignment: .leading) {
                        if panel == .sidebar || panelDrag?.panel == .sidebar {
                            sidebarPanel(usesRail: usesRail)
                                .frame(width: panelWidth)
                                .frame(maxHeight: .infinity)
                                // VoiceOver's two-finger scrub puts it away.
                                .accessibilityElement(children: .contain)
                                .accessibilityAction(.escape) { close() }
                                // Last, so the whole panel moves with the
                                // finger, background and all.
                                .offset(x: sidebarOffset(width: panelWidth))
                                .transition(reduceMotion ? .opacity : .move(edge: .leading))
                        }
                    }
                    .overlay(alignment: .trailing) {
                        if panel == .members || panelDrag?.panel == .members, let buffer, buffer.kind == .channel, let session = app.selectedSession {
                            MemberListView(buffer: buffer, session: session)
                                .frame(width: panelWidth)
                                .frame(maxHeight: .infinity)
                                .background(theme[ThemeKey.memberListBackground])
                                .accessibilityAction(.escape) { close() }
                                // Last, so the whole panel moves with the
                                // finger, background and all.
                                .offset(x: membersOffset(width: panelWidth))
                                .transition(reduceMotion ? .opacity : .move(edge: .trailing))
                        }
                    }
            }
            // Where the panels' drag looks for what it started on.
            .background(SidewaysDragProbe(finder: dragKeepers))
            .simultaneousGesture(panelGesture(width: panelWidth, usesSidebar: usesSidebar, hasMembers: buffer?.kind == .channel))
            // Demo mode's --panel-drag: a panel held part way out.
            .onAppear {
                guard app.isDemo, let held = DemoArguments.panelDrag(from: ProcessInfo.processInfo.arguments) else { return }
                panelDrag = PanelDrag(panel: held.panel, opening: false, dx: held.panel == .sidebar ? -held.distance : held.distance)
            }
            .environment(\.compactShell, CompactShell(
                showsSidebarButton: usesSidebar && !usesRail && showsButtons,
                showsMembersButton: showsButtons,
                hasSidebarPanel: usesSidebar,
                toggleSidebar: { toggle(.sidebar) },
                toggleMembers: { toggle(.members) }
            ))
        }
        // Esc on a keyboard puts a panel away (one with the keyboard in it
        // goes on to the message box itself).
        .background {
            if panel != nil {
                Button("Close Panel") { close() }
                    .keyboardShortcut(.escape, modifiers: [])
                    .shortcutOnly()
            }
        }
        // With Reduce Motion the panels fade in and out rather than slide.
        .animation(reduceMotion ? .easeOut(duration: 0.15) : .snappy(duration: 0.28), value: panel)
        // ⌥⌘1, ⌥⌘4 and F6 (and Toggle Sidebar, Toggle Member List): the
        // sidebar and the members are in panels, shown for the keyboard
        // to go into, and put away for the messages they cover. The area
        // in the panel takes the request as it appears.
        .onChange(of: uiState.focusRequest) { _, request in
            guard let area = request?.area else { return }
            let next = CompactPanels.panel(
                focusing: area, current: uiState.compactPanel,
                hasSidebarPanel: usesSidebar, isChannel: app.selectedBuffer?.kind == .channel
            )
            if next != uiState.compactPanel {
                uiState.showCompactPanel(next, selectedNetwork: app.selectedBufferID?.networkID)
            }
        }
        // Picking a conversation in the sidebar, or a person's private
        // conversation in the members panel, shows it. Not as ↑ and ↓ move
        // through the sidebar's panel, selecting as they go: it stays,
        // following them from network to network, until Return or Esc.
        .onChange(of: app.selectedBufferID) { _, id in
            if keyboard.handle.hasFocus {
                uiState.railNetwork = id?.networkID
            } else {
                close()
            }
        }
    }

    @ViewBuilder
    private func sidebarPanel(usesRail: Bool) -> some View {
        Group {
            if usesRail {
                if let session = railSession {
                    RailChannelPanel(session: session, hasKeyboardFocus: hasKeyboardFocus)
                }
            } else {
                SidebarTreeView(hasKeyboardFocus: hasKeyboardFocus)
                    .background(theme[ThemeKey.sidebarBackground])
            }
        }
        .modifier(SidebarKeyboardArea(keyboard: keyboard, hasKeyboardFocus: $hasKeyboardFocus, folds: !usesRail))
        .environment(\.sidebarKeyboardFocus, keyboard.handle)
    }

    /// The network the rail's panel shows.
    private var railSession: NetworkSession? {
        RailChannelPanel.shownNetwork(app: app, uiState: uiState).flatMap { app.session(for: $0) }
    }

    private func toggle(_ panel: CompactPanel) {
        uiState.toggleCompactPanel(panel, selectedNetwork: app.selectedBufferID?.networkID)
    }

    private func close() {
        uiState.compactPanel = nil
    }

    // MARK: Panels that follow the finger

    /// How far the sidebar's panel sits off its edge: 0 when open, as far
    /// as a finger has it otherwise.
    private func sidebarOffset(width: CGFloat) -> CGFloat {
        guard let drag = panelDrag, drag.panel == .sidebar else { return 0 }
        return drag.opening ? min(0, -width + max(0, drag.dx)) : min(0, drag.dx)
    }

    /// How far the members' panel sits off its edge.
    private func membersOffset(width: CGFloat) -> CGFloat {
        guard let drag = panelDrag, drag.panel == .members else { return 0 }
        return drag.opening ? max(0, width + min(0, drag.dx)) : max(0, drag.dx)
    }

    /// How open the panel is, 0 to 1: the conversation dims with it.
    private func openness(width: CGFloat) -> CGFloat {
        guard let drag = panelDrag, width > 0 else { return uiState.compactPanel == nil ? 0 : 1 }
        let off = drag.panel == .sidebar ? -sidebarOffset(width: width) : membersOffset(width: width)
        return max(0, min(1, 1 - off / width))
    }

    /// Right brings in the sidebar (or puts the members away); left brings
    /// in the members (or puts the sidebar away). The panel follows the
    /// finger, and on lifting it goes the rest of the way, or back, by how
    /// far and how fast the finger was going: a flick is enough. Mostly
    /// vertical drags are the messages', a divider's between tiles are the
    /// tiles', and one that starts on a row of tabs, text or a web video's
    /// player is that's (`CompactPanels.swipe`).
    private func panelGesture(width: CGFloat, usesSidebar: Bool, hasMembers: Bool) -> some Gesture {
        DragGesture(minimumDistance: 12)
            .onChanged { value in
                let dx = value.translation.width
                let dy = value.translation.height
                if var drag = panelDrag {
                    drag.dx = dx
                    panelDrag = drag
                    return
                }
                guard !dragIgnored else { return }
                let swipe = CompactPanels.swipe(
                    dx: dx, dy: dy, current: uiState.compactPanel,
                    hasSidebarPanel: usesSidebar, isChannel: hasMembers,
                    isDraggingDivider: uiState.tileFractions.isDragging,
                    startsOnDragKeeper: { dragKeepers.startsOnDragKeeper(at: value.startLocation) }
                )
                guard let swipe else {
                    dragIgnored = true
                    return
                }
                panelDrag = PanelDrag(panel: swipe.panel, opening: swipe.opening, dx: dx)
            }
            .onEnded { value in
                dragIgnored = false
                guard let drag = panelDrag else { return }
                // Toward the panel's open place for an opening one, away
                // from it for a closing one; where the finger was headed.
                let toward = drag.panel == .sidebar ? value.predictedEndTranslation.width : -value.predictedEndTranslation.width
                let completes = (drag.opening ? toward : -toward) > width / 2
                withAnimation(reduceMotion ? .easeOut(duration: 0.15) : .snappy(duration: 0.28)) {
                    if completes {
                        if drag.opening {
                            uiState.showCompactPanel(drag.panel, selectedNetwork: app.selectedBufferID?.networkID)
                        } else {
                            uiState.compactPanel = nil
                        }
                    }
                    panelDrag = nil
                }
            }
    }
}
#endif
