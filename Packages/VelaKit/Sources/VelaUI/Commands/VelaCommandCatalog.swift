// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

#if os(macOS)
import AppKit
#else
import UIKit
#endif
import SwiftUI
import VelaCore
import VelaIntents
import VelaIntelligence
import VelaStore
import VelaTheme

/// What commands act on. Menu item views and the palette build one from
/// their environment.
struct VelaCommandContext {
    let app: AppModel
    let themeStore: ThemeStore
    let uiState: UIState
    let openWindow: OpenWindowAction
    #if os(macOS)
    let openSettings: OpenSettingsAction
    #else
    /// Shows Settings in the app's window (`UIState.showsSettings`).
    let openSettings: () -> Void
    #endif
    /// Apple Intelligence (Catch Me Up), where the builder has it: the
    /// palette does, the menu bar doesn't.
    var intelligence: IntelligenceServices? = nil
    /// The updater, for Check for Updates… and the update channel, where
    /// the builder has it (the palette).
    var updates: AppUpdates? = nil
}

/// Every command Vela offers, built from the current state. Menus pick the
/// ones they show by name; the palette lists ``all``.
///
/// Reading a command reads the observable state behind its title, enabled
/// and checked state, so a menu view that builds commands in `body` stays
/// current.
struct VelaCommandCatalog {
    let context: VelaCommandContext

    init(_ context: VelaCommandContext) {
        self.context = context
    }

    private var app: AppModel { context.app }
    private var settings: SettingsStore { context.app.settings }
    private var uiState: UIState { context.uiState }
    /// The main window's layout as it shows now, which can be one chosen
    /// for its size (`ShownWindowLayout`): what the commands go by. They
    /// still change the person's own.
    private var shownLayout: ShownWindowLayout { uiState.shownWindowLayout(settings: settings) }

    // MARK: Shortcuts

    /// Every shortcut Vela binds, in one place so conflicts are easy to spot.
    /// Avoids the standard macOS ones (⌘H, ⌘M, ⌥⌘M, ⌘W, ⌘Q, ⌘,, ⌘`, ⌥⌘T…).
    enum Shortcuts {
        /// Search or Commands on its commands (">" typed), as VS Code's
        /// command palette.
        static let commandPalette = KeyboardShortcut("p", modifiers: [.command, .shift])
        /// Search or Commands on messages: Edit → Search Messages…, as VS
        /// Code's Search (⇧⌘F). ⌘F is for finding in the conversation; the
        /// Settings window keeps its own (its search, settings.json's Find),
        /// as iPadOS keeps its Edit → Find: a second ⌘F in the menus made
        /// UIKit drop the menu it was in, shortcuts and all.
        static let searchMessages = KeyboardShortcut("f", modifiers: [.command, .shift])
        /// Edit → Find → Find in Conversation…, Find Next and Find Previous
        /// on the Mac, as in Safari and Xcode. iPhone and iPad have the
        /// system's Edit → Find, with the same keys (`ConversationFindTouch`).
        static let findInConversation = KeyboardShortcut("f", modifiers: .command)
        static let findNext = KeyboardShortcut("g", modifiers: .command)
        static let findPrevious = KeyboardShortcut("g", modifiers: [.command, .shift])
        static let goToConversation = KeyboardShortcut("p", modifiers: .command)
        /// Also opens "Go to Conversation…" (handled by `AlternateShortcuts`;
        /// a menu item can carry only one shortcut).
        static let goToConversationAlternate = KeyboardShortcut("k", modifiers: .command)
        static let selectTheme = KeyboardShortcut("t", modifiers: [.control, .command])
        static let toggleSidebar = KeyboardShortcut("s", modifiers: [.control, .command])
        static let toggleMemberList = KeyboardShortcut("m", modifiers: [.command, .shift])
        static let addNetwork = KeyboardShortcut("n", modifiers: [.command, .shift])
        static let joinChannel = KeyboardShortcut("j", modifiers: .command)
        /// Safari's Reopen Last Closed Tab.
        static let reopenClosed = KeyboardShortcut("t", modifiers: [.command, .shift])
        static let previousBuffer = KeyboardShortcut(.upArrow, modifiers: [.option, .command])
        static let nextBuffer = KeyboardShortcut(.downArrow, modifiers: [.option, .command])
        /// ⇧⌘[ / ⇧⌘], Safari's Show Previous/Next Tab. Written as the keys'
        /// shifted characters: a menu matches what the keys type, so "[" with
        /// ⇧ would never match. ⌃⇧Tab / ⌃Tab do the same (`AlternateShortcuts`).
        static let previousTab = KeyboardShortcut("{", modifiers: .command)
        static let nextTab = KeyboardShortcut("}", modifiers: .command)
        static let previousNetwork = KeyboardShortcut("[", modifiers: [.control, .command])
        static let nextNetwork = KeyboardShortcut("]", modifiers: [.control, .command])
        /// ⌥⇧⌘[ / ⌥⇧⌘]: the selected tab one place back or on (written with
        /// the shifted characters, like `previousTab`); ⌥⌃⌘[ / ⌥⌃⌘] its network.
        static let moveTabBack = KeyboardShortcut("{", modifiers: [.option, .command])
        static let moveTabForward = KeyboardShortcut("}", modifiers: [.option, .command])
        static let moveNetworkBack = KeyboardShortcut("[", modifiers: [.option, .control, .command])
        static let moveNetworkForward = KeyboardShortcut("]", modifiers: [.option, .control, .command])
        /// File → Close Tab, as in a browser; Close Window moves to ⇧⌘W.
        static let closeTab = KeyboardShortcut("w", modifiers: .command)
        static let closeWindow = KeyboardShortcut("w", modifiers: [.shift, .command])
        static let previousUnread = KeyboardShortcut(.upArrow, modifiers: [.shift, .option, .command])
        static let nextUnread = KeyboardShortcut(.downArrow, modifiers: [.shift, .option, .command])
        static let focusInput = KeyboardShortcut("l", modifiers: .command)
        /// The message box's emoji and GIF picker. ⌃⌘Space stays the
        /// system's Emoji & Symbols.
        static let emojiAndGIFs = KeyboardShortcut("e", modifiers: [.shift, .command])
        /// Go → Recap…: a Recap of the selected channel. Free in the menus,
        /// AppKit's text views and macOS's standard set.
        static let recap = KeyboardShortcut("r", modifiers: [.shift, .command])
        /// Go → Activity: the bell's list of mentions, highlight words and
        /// replies. Free in the menus, AppKit's text views and macOS's
        /// standard set.
        static let activity = KeyboardShortcut("a", modifiers: [.shift, .command])
        /// ⌥⌘1–⌥⌘4: the window's areas in screen order (`FocusArea`), with
        /// ⌥⌘3, the message box, forwarded to ⌘L (`AlternateShortcuts`).
        /// F6 / ⇧F6 go round them, as in Slack.
        static let focusNavigation = KeyboardShortcut("1", modifiers: [.option, .command])
        static let focusMessages = KeyboardShortcut("2", modifiers: [.option, .command])
        static let focusInputAlternate = KeyboardShortcut("3", modifiers: [.option, .command])
        static let focusMembers = KeyboardShortcut("4", modifiers: [.option, .command])
        static let nextArea = KeyboardShortcut(f6, modifiers: [])
        static let previousArea = KeyboardShortcut(f6, modifiers: .shift)
        private static let f6 = KeyEquivalent(Character(Unicode.Scalar(0xF709)!))   // NSF6FunctionKey
        static let textBigger = KeyboardShortcut("+", modifiers: .command)
        static let textSmaller = KeyboardShortcut("-", modifiers: .command)
        static let textActualSize = KeyboardShortcut("0", modifiers: .command)
        /// Owned by the system's Settings… item; shown in the palette.
        static let settings = KeyboardShortcut(",", modifiers: .command)
        #if DEBUG && os(macOS)
        /// Vela Dev's Developer menu (Debug builds only). ⌥⌘I is Safari's
        /// Show Web Inspector.
        static let inspectElement = KeyboardShortcut("i", modifiers: [.option, .command])
        static let layoutOutlines = KeyboardShortcut("o", modifiers: [.option, .command])
        static let performanceHUD = KeyboardShortcut("p", modifiers: [.option, .command])
        #endif
    }

    // MARK: Palette

    /// Opens the palette in `mode`, or closes it when it's already showing
    /// that mode (pressing the shortcut again toggles, like Spotlight).
    /// Opened from the menu bar or by its shortcut (⌘P, ⌃⌘T), its field
    /// takes the keys (`MenuInvocation`).
    static func togglePalette(_ mode: CommandPaletteMode, uiState: UIState, openWindow: OpenWindowAction) {
        if uiState.commandPalette == mode {
            uiState.commandPalette = nil
            return
        }
        uiState.commandPalette = mode
        uiState.commandPaletteByShortcut = MenuInvocation.isRunning
        uiState.commandField = nil
        uiState.isActivityShown = false
        // The palette lives in the main window; bring it forward when the
        // shortcut is used from Settings or the theme editor.
        openWindow(id: WindowID.main)
    }

    /// ⇧⌘P: Search or Commands on its commands, ">" filled in. Pressed
    /// again, it closes; from messages, it switches.
    var commandPalette: VelaCommand {
        VelaCommand(
            id: "view.commandPalette", category: .view, title: "Command Palette…",
            summary: "Finds and runs any Vela command by name",
            shortcut: Shortcuts.commandPalette, showsInPalette: false
        ) { [context] in
            CommandField.toggle(.commands, uiState: context.uiState)
            // The field lives in the main window; bring it forward when
            // the shortcut is used from Settings or the theme editor.
            if context.uiState.commandField != nil { context.openWindow(id: WindowID.main) }
        }
    }

    var goToConversation: VelaCommand {
        VelaCommand(
            id: "go.conversation", category: .go, title: "Go to Conversation…",
            summary: "Opens a channel, conversation or network by name",
            shortcut: Shortcuts.goToConversation,
            keywords: ["quick open", "switch", "channel", "buffer", "jump"]
        ) { [context] in
            Self.togglePalette(.buffers, uiState: context.uiState, openWindow: context.openWindow)
        }
    }

    /// ⇧⌘F: Search or Commands on messages. Message search is also opened
    /// by vela://search, AppleScript's `search` and Spotlight's "Search in
    /// Vela".
    var searchMessages: VelaCommand {
        VelaCommand(
            id: "go.searchMessages", category: .go, title: "Search Messages…",
            summary: "Searches your channels and conversations for words",
            shortcut: Shortcuts.searchMessages,
            keywords: ["find", "search", "history", "grep", "look up"]
        ) { [context] in
            CommandField.toggle(.messages, uiState: context.uiState)
            if context.uiState.commandField != nil { context.openWindow(id: WindowID.main) }
        }
    }

    // MARK: Find in Conversation

    /// ⌘F: finds words in the selected conversation (`ConversationFindModel`).
    /// On the Mac, a bar under the title bar; on iPhone and iPad, the
    /// system's find bar, whose own Edit → Find has the keys there.
    var findInConversation: VelaCommand {
        let uiState = uiState
        let bufferID = app.selectedBufferID
        return VelaCommand(
            id: "chat.findInConversation", category: .chat, title: "Find in Conversation…",
            summary: "Finds words in this conversation, newest first",
            shortcut: Platform.isMac ? Shortcuts.findInConversation : nil,
            keywords: ["find", "search", "look for", "highlight", "words", "this channel"],
            isEnabled: bufferID != nil
        ) {
            guard let bufferID else { return }
            uiState.showConversationFind(bufferID: bufferID)
        }
    }

    /// ⌘G: the next match, older. Menu only, while finding.
    var findNext: VelaCommand { findStep(1) }

    /// ⇧⌘G: the previous match, newer. Menu only, while finding.
    var findPrevious: VelaCommand { findStep(-1) }

    private func findStep(_ delta: Int) -> VelaCommand {
        let find = uiState.conversationFind.flatMap { $0.bufferID == app.selectedBufferID ? $0 : nil }
        return VelaCommand(
            id: delta > 0 ? "chat.findNext" : "chat.findPrevious", category: .chat,
            title: delta > 0 ? "Find Next" : "Find Previous",
            shortcut: Platform.isMac ? (delta > 0 ? Shortcuts.findNext : Shortcuts.findPrevious) : nil,
            isEnabled: find?.canStep == true,
            showsInPalette: false
        ) {
            find?.step(delta)
        }
    }

    // MARK: View

    var toggleSidebar: VelaCommand {
        if uiState.isCompactLayout {
            return compactPanelCommand(
                .sidebar, id: "view.toggleSidebar", title: "Toggle Sidebar", name: "Sidebar",
                summary: "Shows or hides your networks and channels over the conversation",
                shortcut: Shortcuts.toggleSidebar, keywords: ["rail", "networks", "channels", "drawer", "panel"],
                isEnabled: shownLayout.navigation == .sidebar
            )
        }
        let collapsed = settings[.sidebarCollapsed]
        // Stepped back for the member list (`PaneDefaults`), it comes
        // forward, as the rail's sidebar button brings it.
        let navigation = shownLayout.navigation
        let steppedBack = PaneRoom.shared.sidebarSteppedBack && navigation == .sidebar
        let settings = settings
        return VelaCommand(
            id: "view.toggleSidebar", category: .view, title: "Toggle Sidebar",
            summary: "Shrinks the sidebar to a strip of icons, or widens it again",
            menuTitle: steppedBack ? SidebarStepBack.showTitle : collapsed ? "Expand Sidebar" : "Collapse Sidebar",
            shortcut: Shortcuts.toggleSidebar,
            keywords: ["rail", "collapse", "expand"],
            isEnabled: navigation == .sidebar
        ) {
            if steppedBack {
                SidebarStepBack.bringForward(settings)
            } else {
                settings[.sidebarCollapsed].toggle()
            }
        }
    }

    var toggleMemberList: VelaCommand {
        if uiState.isCompactLayout {
            return compactPanelCommand(
                .members, id: "view.toggleMemberList", title: "Toggle Member List", name: "Member List",
                summary: "Shows or hides the people in the channel",
                shortcut: Shortcuts.toggleMemberList, keywords: ["nick list", "user list", "people", "members"],
                isEnabled: uiState.compactPanel == .members || app.selectedBuffer?.kind == .channel
            )
        }
        // As the layout has it (`PaneDefaults`).
        let visible = settings.memberListShown
        let settings = settings
        return VelaCommand(
            id: "view.toggleMemberList", category: .view, title: "Toggle Member List",
            summary: "Shows or hides the people in the channel",
            menuTitle: visible ? "Hide Member List" : "Show Member List",
            shortcut: Shortcuts.toggleMemberList,
            keywords: ["nick list", "user list", "people", "members"]
        ) {
            settings.memberListShown.toggle()
        }
    }

    /// Toggle Sidebar and Toggle Member List in a compact layout (iPhone,
    /// a narrow iPad window), where the sidebar and the members are panels
    /// over the conversation that a swipe or a button shows: the command
    /// shows the panel with the keyboard in it, as ⌥⌘1 and ⌥⌘4 do, or puts
    /// it away and goes back to the message box
    /// (`UIState.toggleCompactPanelForKeyboard`). The Mac's and the iPad's
    /// settings (`sidebar.collapsed`, `memberList.visible`), which sync,
    /// are left alone.
    private func compactPanelCommand(
        _ panel: CompactPanel, id: String, title: String, name: String, summary: String,
        shortcut: KeyboardShortcut, keywords: [String], isEnabled: Bool
    ) -> VelaCommand {
        let app = app
        let uiState = uiState
        let shown = uiState.compactPanel == panel
        return VelaCommand(
            id: id, category: .view, title: title, summary: summary,
            menuTitle: shown ? "Hide \(name)" : "Show \(name)",
            shortcut: shortcut, keywords: keywords, isEnabled: isEnabled
        ) {
            uiState.toggleCompactPanelForKeyboard(panel, selectedNetwork: app.selectedBufferID?.networkID)
        }
    }

    var toggleChannelTitleBar: VelaCommand {
        Self.channelTitleBarCommand(settings: settings, uiState: uiState)
    }

    /// View → Show Channel Title Bar: checked while the channel's name and
    /// topic show above the conversation. Unchecking it moves the tabs into
    /// the title bar, and checking it puts them back (`ChannelTitleBar`).
    /// Only with tabs; the sidebar always has the title bar. Static so tests
    /// can build it from a bare settings store.
    static func channelTitleBarCommand(settings: SettingsStore, uiState: UIState) -> VelaCommand {
        VelaCommand(
            id: "view.toggleChannelTitleBar", category: .view, title: ChannelTitleBar.showTitle,
            summary: "Shows the name and topic; off moves the tabs into the title bar",
            keywords: ["header", "topic", "title strip", "hide", "tabs in title bar"],
            isEnabled: uiState.shownWindowLayout(settings: settings).navigation == .tabs,
            isChecked: ChannelTitleBar.isShown(settings, uiState: uiState)
        ) {
            ChannelTitleBar.toggle(settings: settings, uiState: uiState)
        }
    }

    var toggleFullScreen: VelaCommand {
        VelaCommand(
            id: "view.toggleFullScreen", category: .view, title: "Toggle Full Screen",
            summary: "Fills the whole screen with the Vela window, or puts it back",
            keywords: ["maximize", "zoom"],
            // iPhone and iPad windows have their own controls.
            showsInPalette: Platform.isMac
        ) {
            #if os(macOS)
            (NSApp.mainWindow ?? NSApp.keyWindow)?.toggleFullScreen(nil)
            #endif
        }
    }

    // MARK: Presets: layout, message style and density

    /// Every choice of every preset axis, as Settings → Presets offers them.
    var presetCommands: [VelaCommand] { Self.presetCommands(settings) }

    func presetCommands(for axis: PresetAxis) -> [VelaCommand] {
        Self.presetCommands(for: axis, settings: settings)
    }

    /// "Layout: Tabs", "Message Style: Columns", "Density: Compact"…
    /// Each writes only its axis's settings, in one change, and is checked
    /// while the settings match it (none is, for a customized axis). Static
    /// so tests can build them from a bare settings store.
    static func presetCommands(_ settings: SettingsStore) -> [VelaCommand] {
        PresetAxis.allCases.flatMap { presetCommands(for: $0, settings: settings) }
    }

    static func presetCommands(for axis: PresetAxis, settings: SettingsStore) -> [VelaCommand] {
        let current = settings.currentChoice(for: axis)
        return axis.choices.map { choice in
            VelaCommand(
                id: "\(commandIDPrefix(for: axis)).\(choice.id)", category: commandCategory(for: axis), title: choice.name,
                summary: presetSummaries[choice.qualifiedID],
                keywords: presetKeywords[choice.qualifiedID, default: []] + ["preset"],
                isChecked: current == choice
            ) { settings.choose(choice) }
        }
    }

    static func commandCategory(for axis: PresetAxis) -> VelaCommand.Category {
        switch axis {
        case .windowLayout: .layout
        case .messageStyle: .messageStyle
        case .density: .density
        }
    }

    private static func commandIDPrefix(for axis: PresetAxis) -> String {
        switch axis {
        case .windowLayout: "layout"
        case .messageStyle: "messageStyle"
        case .density: "density"
        }
    }

    /// Words the palette also finds each choice by.
    private static let presetKeywords: [String: [String]] = [
        PresetChoice.sidebar.qualifiedID: ["navigation", "tree", "channel list"],
        PresetChoice.tabsOnTop.qualifiedID: ["navigation", "tab stacks", "browser", "tabs on top"],
        PresetChoice.tabsInTitleBar.qualifiedID: ["navigation", "tab stacks", "tabs in title bar", "topic"],
        PresetChoice.focus.qualifiedID: ["navigation", "hide sidebar", "hide tabs", "minimal", "distraction free", "zen"],
        PresetChoice.modern.qualifiedID: ["message layout", "grouped", "slack", "discord"],
        PresetChoice.classicIRC.qualifiedID: ["message layout", "irc", "one line", "monospace", "terminal"],
        PresetChoice.columns.qualifiedID: ["message layout", "aligned", "nick column"],
        PresetChoice.custom.qualifiedID: ["message layout", "format", "template", "nick above", "your own"],
        PresetChoice.compact.qualifiedID: ["spacing", "dense", "tight"],
        PresetChoice.standard.qualifiedID: ["spacing", "default"],
        PresetChoice.comfortable.qualifiedID: ["spacing", "roomy", "airy", "relaxed"],
    ]

    /// What each choice does, for the palette (`PresetChoice.summary` is
    /// Settings → Presets' caption).
    private static let presetSummaries: [String: String] = [
        PresetChoice.sidebar.qualifiedID: "Lists networks and channels in a sidebar on the left",
        PresetChoice.tabsOnTop.qualifiedID: "Puts channels in browser-style tabs under the channel title",
        PresetChoice.tabsInTitleBar.qualifiedID: "Puts small tabs in the title bar, the topic floating under them",
        PresetChoice.focus.qualifiedID: "Shows just the conversation, with no sidebar or tabs",
        PresetChoice.modern.qualifiedID: "Shows the name and time on one line, the message below",
        PresetChoice.classicIRC.qualifiedID: "Shows the time, name and message on one monospaced line",
        PresetChoice.columns.qualifiedID: "Lines up times and names in columns beside each message",
        PresetChoice.custom.qualifiedID: "Draws each message in a format you pick or write",
        PresetChoice.compact.qualifiedID: "Fits more messages, with tight lines and little space between",
        PresetChoice.standard.qualifiedID: "Uses Vela's default spacing between lines and messages",
        PresetChoice.comfortable.qualifiedID: "Adds extra space between lines and messages",
    ]

    // MARK: Tabs

    /// Tabs at the bottom, above the message box: a placement of its own,
    /// so the window layout reads Customized.
    var tabsAtBottom: VelaCommand {
        let shown = shownLayout
        let isOn = shown.navigation == .tabs && shown.tabPlacement == .bottom
        let settings = settings
        return VelaCommand(
            id: "tabs.moveToBottom", category: .tabs, title: "Move to Bottom",
            summary: "Shows channels as tabs at the bottom, above the message box",
            menuTitle: "Tabs at Bottom",
            keywords: ["placement", "position", "layout"], isChecked: isOn
        ) {
            settings.setValues([
                SettingKey<NavigationStyle>.navigationStyle.key: .string(NavigationStyle.tabs.rawValue),
                SettingKey<TabStackPlacement>.tabsPlacement.key: .string(TabStackPlacement.bottom.rawValue),
            ])
        }
    }

    /// Tabs only: the sidebar and Focus have no server row, so it's dimmed
    /// there (and out of the palette).
    var toggleServerTabRow: VelaCommand {
        let always = settings[.tabsServerRow] == .always
        let settings = settings
        return VelaCommand(
            id: "tabs.toggleServerRow", category: .tabs, title: "Always Show Server Row",
            summary: "Keeps the row of network tabs even with only one network",
            keywords: ["networks"], isEnabled: shownLayout.navigation == .tabs, isChecked: always
        ) {
            settings[.tabsServerRow] = always ? .auto : .always
        }
    }

    // MARK: Chat & media

    var chatToggles: [VelaCommand] {
        let settings = settings
        func toggle(_ id: String, _ title: String, _ key: SettingKey<Bool>, summary: String, keywords: [String] = []) -> VelaCommand {
            VelaCommand(
                id: "chat.\(id)", category: .chat, title: title, summary: summary, keywords: keywords, isChecked: settings[key]
            ) { settings[key].toggle() }
        }
        return [
            toggle("toggleTimestamps", "Toggle Timestamps", .chatShowTimestamps,
                   summary: "Shows or hides the time next to each message", keywords: ["time"]),
            toggle("toggleMonospace", "Toggle Monospace Font", .chatMonospace,
                   summary: "Shows messages in a fixed-width font, like a terminal", keywords: ["terminal", "fixed width"]),
            toggle("toggleNickColors", "Toggle Nick Colors", .chatColorNicks,
                   summary: "Gives each person's name a color of its own", keywords: ["nickname"]),
            toggle("toggleNickColorsInText", "Toggle Nick Colors in Messages", .chatColorNicksInText,
                   summary: "Colors people's names where messages mention them", keywords: ["nickname", "mentions", "text"]),
            toggle("toggleAvatars", "Toggle Avatars", .chatShowAvatars,
                   summary: "Shows or hides initials beside messages and in the people list", keywords: ["initials"]),
            toggle("toggleFormatting", "Toggle mIRC Formatting", .chatRenderFormatting,
                   summary: "Shows the colors, bold and italics people add to messages", keywords: ["colors", "bold"]),
        ]
    }

    var joinPartModes: [VelaCommand] {
        let current = settings[.chatShowJoinPart]
        let settings = settings
        func command(_ mode: JoinPartDisplay, _ title: String, summary: String) -> VelaCommand {
            VelaCommand(
                id: "chat.joinPart.\(mode.rawValue)", category: .chat, title: title, summary: summary,
                keywords: ["join", "part", "quit", "events", "noise"], isChecked: current == mode
            ) { settings[.chatShowJoinPart] = mode }
        }
        return [
            command(.show, "Show Join/Part Messages",
                    summary: "Shows each join, leave, quit and name change as its own line"),
            command(.collapse, "Collapse Join/Part Messages",
                    summary: "Folds runs of joins, leaves and quits into one short line"),
            command(.hide, "Hide Join/Part Messages",
                    summary: "Hides joins, leaves, quits and name changes from the chat"),
        ]
    }

    var mediaCommands: [VelaCommand] { Self.mediaCommands(settings) }

    /// Static so tests can build them from a bare settings store.
    static func mediaCommands(_ settings: SettingsStore) -> [VelaCommand] {
        let linkSize = settings[.mediaLinkPreviewSize]
        let videos = settings[.mediaVideos]
        let imageSize = settings[.mediaImageSize]
        func link(_ size: LinkPreviewSize, _ title: String, summary: String, keywords: [String]) -> VelaCommand {
            VelaCommand(
                id: "media.links.\(size.rawValue)", category: .media, title: title, summary: summary,
                keywords: ["link cards", "embeds", "size"] + keywords, isChecked: linkSize == size
            ) { settings[.mediaLinkPreviewSize] = size }
        }
        func video(_ style: VideoEmbedStyle, _ title: String, summary: String, keywords: [String]) -> VelaCommand {
            VelaCommand(
                id: "media.videos.\(style.rawValue)", category: .media, title: title, summary: summary,
                keywords: ["youtube", "vimeo", "embeds"] + keywords, isChecked: videos == style
            ) { settings[.mediaVideos] = style }
        }
        func image(_ size: InlineImageSize, _ title: String, summary: String, keywords: [String]) -> VelaCommand {
            VelaCommand(
                id: "media.images.\(size.rawValue)", category: .media, title: title, summary: summary,
                keywords: ["photos", "size"] + keywords, isChecked: imageSize == size
            ) { settings[.mediaImageSize] = size }
        }
        return [
            // The id predates the title: this switches every automatic
            // preview, not just images.
            VelaCommand(
                id: "media.toggleAutoLoad", category: .media, title: "Load Previews Automatically",
                summary: "Loads link previews and pictures as messages arrive",
                keywords: ["toggle", "inline images", "pictures", "auto"], isChecked: settings[.mediaAutoLoad]
            ) { settings[.mediaAutoLoad].toggle() },
            VelaCommand(
                id: "media.toggleLinkCards", category: .media, title: "Toggle Link Previews",
                summary: "Shows or hides a card with each link's title and picture",
                keywords: ["cards", "embeds"], isChecked: settings[.mediaShowLinkCards]
            ) { settings[.mediaShowLinkCards].toggle() },
            VelaCommand(
                id: "media.toggleAdultFilter", category: .media, title: "Hide Adult Site Previews",
                summary: "Leaves out previews from adult sites; the links still work",
                keywords: ["nsfw", "adult", "porn", "filter", "safe"], isChecked: settings[.mediaFilterAdultSites]
            ) { settings[.mediaFilterAdultSites].toggle() },
            VelaCommand(
                id: "media.toggleBlur", category: .media, title: Platform.isMac ? "Blur Images Until Clicked" : "Blur Images Until Tapped",
                summary: "Blurs every picture, GIF and video until you choose to see it",
                keywords: ["blur", "spoiler", "hide images", "click to show", "thumbnails", "everywhere"],
                isChecked: settings[.mediaBlurImages]
            ) { settings[.mediaBlurImages].toggle() },
            link(.minimal, "Minimal Link Previews",
                 summary: "Shows link previews as one short line", keywords: ["compact", "small", "one line"]),
            link(.standard, "Standard Link Previews",
                 summary: "Shows link previews with a title, description and thumbnail", keywords: ["medium", "default"]),
            link(.large, "Large Link Previews",
                 summary: "Shows link previews as full cards with a large picture", keywords: ["full", "big"]),
            video(.player, "Play Videos Inline",
                  summary: "Plays videos right in the chat from a large thumbnail", keywords: ["player", "large", "full"]),
            video(.compact, "Compact Videos",
                  summary: "Shows video links as one compact line", keywords: ["small", "one line"]),
            video(.off, "Videos as Links",
                  summary: "Shows video links as ordinary link previews, with no player", keywords: ["no player", "off", "disable"]),
            image(.full, "Full-Size Images",
                  summary: "Shows pictures and GIFs at full size in the chat", keywords: ["large", "big"]),
            image(.thumbnail, "Image Thumbnails",
                  summary: "Shows pictures and GIFs as small thumbnails", keywords: ["small", "compact"]),
        ]
    }

    // MARK: Text size

    static let fontSizes: ClosedRange<Double> = 9...28

    var textBigger: VelaCommand {
        let size = settings[.chatFontSize]
        let settings = settings
        return VelaCommand(
            id: "text.bigger", category: .text, title: "Bigger",
            summary: "Makes the chat text one point larger", shortcut: Shortcuts.textBigger,
            keywords: ["zoom in", "font size", "increase"], isEnabled: size < Self.fontSizes.upperBound
        ) { Self.setFontSize(size + 1, in: settings) }
    }

    var textSmaller: VelaCommand {
        let size = settings[.chatFontSize]
        let settings = settings
        return VelaCommand(
            id: "text.smaller", category: .text, title: "Smaller",
            summary: "Makes the chat text one point smaller", shortcut: Shortcuts.textSmaller,
            keywords: ["zoom out", "font size", "decrease"], isEnabled: size > Self.fontSizes.lowerBound
        ) { Self.setFontSize(size - 1, in: settings) }
    }

    var textActualSize: VelaCommand {
        let settings = settings
        return VelaCommand(
            id: "text.actualSize", category: .text, title: "Actual Size",
            summary: "Puts the chat text back to its default size", shortcut: Shortcuts.textActualSize,
            keywords: ["reset zoom", "font size", "default"],
            isEnabled: settings[.chatFontSize] != SettingKey<Double>.chatFontSize.defaultValue
        ) { settings.reset(.chatFontSize) }
    }

    private static func setFontSize(_ size: Double, in settings: SettingsStore) {
        settings[.chatFontSize] = min(fontSizes.upperBound, max(fontSizes.lowerBound, size.rounded()))
    }

    // MARK: Theme

    var selectTheme: VelaCommand {
        VelaCommand(
            id: "theme.select", category: .theme, title: "Select Theme…",
            summary: "Lists the color themes, previewing each as you move to it",
            shortcut: Shortcuts.selectTheme, keywords: ["color theme", "appearance", "dark", "light"]
        ) { [context] in
            Self.togglePalette(.themes, uiState: context.uiState, openWindow: context.openWindow)
        }
    }

    /// How themes switch: one theme, with the system, at sunrise and
    /// sunset, or at set times (`appearance.switching`).
    var themeSwitchingCommands: [VelaCommand] { Self.themeSwitchingCommands(settings) }

    static func themeSwitchingCommands(_ settings: SettingsStore) -> [VelaCommand] {
        let current = settings[.appearanceSwitching]
        func command(_ switching: ThemeSwitching, _ title: String, summary: String, keywords: [String]) -> VelaCommand {
            VelaCommand(
                id: "theme.switching.\(switching.rawValue)", category: .theme, title: "Switch Themes: \(title)",
                summary: summary,
                menuTitle: title, keywords: ["day", "night", "dark", "light", "automatic"] + keywords,
                isChecked: current == switching
            ) { settings[.appearanceSwitching] = switching }
        }
        return [
            command(.fixed, "One Theme",
                    summary: "Keeps the same theme day and night", keywords: ["fixed", "always", "never switch"]),
            command(.system, "Match System Appearance",
                    summary: "Uses your day theme in Light Mode and night theme in Dark Mode",
                    keywords: ["dark mode", "light mode", "follow system", "auto"]),
            command(.sun, "At Sunrise and Sunset",
                    summary: "Uses your day theme from sunrise to sunset where you are",
                    keywords: ["sun", "sunrise", "sunset", "dusk", "dawn"]),
            command(.times, "At Set Times",
                    summary: "Uses your day and night themes at times you choose",
                    keywords: ["schedule", "time", "hours", "clock"]),
        ]
    }

    /// December's snow and Santa, and other holiday touches
    /// (`appearance.celebrateHolidays`).
    var celebrateHolidays: VelaCommand {
        let settings = settings
        return VelaCommand(
            id: "theme.celebrateHolidays", category: .theme, title: "Toggle Holiday Touches",
            summary: "Shows or hides December's snow and Santa, and other holiday touches",
            keywords: ["holidays", "snow", "santa", "sleigh", "december", "christmas", "winter", "seasonal"],
            isChecked: settings[.appearanceCelebrateHolidays]
        ) { settings[.appearanceCelebrateHolidays].toggle() }
    }

    /// When a high-contrast theme stands in (`appearance.increaseContrast`).
    var highContrastCommands: [VelaCommand] { Self.highContrastCommands(settings) }

    static func highContrastCommands(_ settings: SettingsStore) -> [VelaCommand] {
        let current = settings[.appearanceIncreaseContrast]
        func command(_ choice: IncreaseContrast, _ title: String, summary: String, keywords: [String]) -> VelaCommand {
            VelaCommand(
                id: "theme.increaseContrast.\(choice.rawValue)", category: .theme, title: "High Contrast Theme: \(title)",
                summary: summary,
                menuTitle: title, keywords: ["accessibility", "increase contrast", "low vision", "high contrast"] + keywords,
                isChecked: current == choice
            ) { settings[.appearanceIncreaseContrast] = choice }
        }
        return [
            command(.system, "With Increase Contrast",
                    summary: "Uses a high-contrast theme while Increase Contrast is on",
                    keywords: ["system", "follow", "automatic"]),
            command(.always, "Always",
                    summary: "Uses a high-contrast theme in place of yours all the time", keywords: ["on"]),
            command(.never, "Never",
                    summary: "Keeps your chosen theme even when Increase Contrast is on", keywords: ["off"]),
        ]
    }

    var themeEditor: VelaCommand {
        VelaCommand(
            id: "theme.editor", category: .theme, title: "Open Theme Editor",
            summary: "Changes a theme's colors or makes a new theme of your own",
            menuTitle: "Theme Editor…",
            keywords: ["customize", "colors"]
        ) { [context] in context.openWindow(id: WindowID.themeEditor) }
    }

    #if os(macOS)
    var importTheme: VelaCommand {
        VelaCommand(
            id: "theme.import", category: .theme, title: "Import Theme…",
            summary: "Adds a Vela or VS Code color theme from a file",
            keywords: ["vs code", "vsix", "json", "install"]
        ) { [context] in
            ThemeFileActions.importThemes(into: context.themeStore, settings: context.app.settings)
        }
    }

    var revealThemesFolder: VelaCommand {
        VelaCommand(
            id: "theme.revealFolder", category: .theme, title: "Reveal Themes Folder",
            summary: "Shows the folder with your own themes in Finder",
            keywords: ["finder", "files", "show"]
        ) { [context] in ThemeFileActions.revealThemesFolder(of: context.themeStore) }
    }
    #endif

    // MARK: Settings

    var openSettings: VelaCommand {
        VelaCommand(
            id: "settings.open", category: .settings, title: "Open Settings",
            summary: "Changes how Vela looks, sounds and connects", shortcut: Shortcuts.settings,
            keywords: ["preferences", "options"]
        ) { [context] in context.openSettings() }
    }

    /// Opens Settings → Advanced with its search field focused (the
    /// current search is kept).
    var searchSettings: VelaCommand {
        VelaCommand(
            id: "settings.search", category: .settings, title: "Search…",
            summary: "Finds any of Vela's settings by name",
            menuTitle: "Search Settings…",
            keywords: ["preferences", "find", "settings editor", "advanced", "options", "filter"]
        ) { [context] in
            context.uiState.settingsEditor.openSearch()
            context.openSettings()
        }
    }

    #if os(macOS)
    var openSettingsJSON: VelaCommand {
        VelaCommand(
            id: "settings.openJSON", category: .settings, title: "Open settings.json",
            summary: "Opens your settings file in your text editor",
            menuTitle: "Open settings.json", keywords: ["preferences", "file", "edit"]
        ) { [context] in ThemeFileActions.openSettingsFile(context.app.settings) }
    }
    #endif

    // MARK: Help

    /// Opens "What's New in Vela" (Help menu and palette).
    var whatsNew: VelaCommand {
        VelaCommand(
            id: "help.whatsNew", category: .help, title: "What's New in Vela",
            summary: "Shows what's new and changed in this version of Vela",
            keywords: ["changelog", "release notes", "update", "version", "news", "changes"]
        ) { [context] in WhatsNewPresenter.open(openWindow: context.openWindow, uiState: context.uiState) }
    }

    /// Set Up Vela…: the setup guide, Choose a Nickname and then the look
    /// pages (Customize Appearance).
    var setUpVela: VelaCommand {
        VelaCommand(
            id: "help.setUpVela", category: .help, title: "Set Up Vela…",
            summary: "Choose a nickname, then customize the appearance, a page at a time",
            keywords: ["setup", "set up", "guide", "onboarding", "welcome", "get started", "tour", "nickname", "appearance"]
        ) { [context] in SetupGuideLaunch.open(.setUp, app: context.app, uiState: context.uiState) }
    }

    /// Customize Appearance…: the setup guide's look pages.
    var customizeAppearance: VelaCommand {
        VelaCommand(
            id: "help.customizeAppearance", category: .help, title: "Customize Appearance…",
            summary: "Picks the theme, layout, text size and sidebar, a page at a time",
            keywords: ["appearance", "look", "theme", "layout", "text size", "sidebar", "guide", "setup", "customize"]
        ) { [context] in SetupGuideLaunch.open(.look, app: context.app, uiState: context.uiState) }
    }

    /// Choose a Nickname…: the setup guide's nickname page, for Your
    /// Nickname.
    var chooseNickname: VelaCommand {
        VelaCommand(
            id: "help.chooseNickname", category: .help, title: "Choose a Nickname…",
            summary: "Sets what people see you as on IRC, with backups for when it's taken",
            keywords: ["nickname", "nick", "identity", "name", "backups", "your nickname", "guide", "setup"]
        ) { [context] in SetupGuideLaunch.open(.nick, app: context.app, uiState: context.uiState) }
    }

    /// Help → Vela Support: velairc.app's support page (help, bug reports,
    /// and what to do about abuse on IRC), on every device.
    var support: VelaCommand {
        VelaCommand(
            id: "help.support", category: .help, title: "Vela Support",
            summary: "Opens help, bug reports and abuse advice on velairc.app",
            keywords: ["help", "contact", "email", "bug", "report", "abuse", "faq"]
        ) { Platform.open(AboutInfo.supportURL) }
    }

    /// Help → Privacy Policy, on velairc.app.
    var privacyPolicy: VelaCommand {
        VelaCommand(
            id: "help.privacy", category: .help, title: "Privacy Policy",
            summary: "Shows what Vela sends, to whom, and what stays on your device",
            keywords: ["privacy", "data", "tracking", "policy"]
        ) { Platform.open(AboutInfo.privacyURL) }
    }

    // MARK: Go

    var previousBuffer: VelaCommand {
        let app = app
        return VelaCommand(
            id: "go.previousBuffer", category: .go, title: "Previous Conversation",
            summary: "Goes to the previous channel or conversation on any network",
            menuTitle: "Previous Buffer", shortcut: Shortcuts.previousBuffer,
            keywords: ["buffer", "channel", "up"], isEnabled: !app.sessions.isEmpty
        ) { app.selectAdjacentBuffer(forward: false) }
    }

    var nextBuffer: VelaCommand {
        let app = app
        return VelaCommand(
            id: "go.nextBuffer", category: .go, title: "Next Conversation",
            summary: "Goes to the next channel or conversation on any network",
            menuTitle: "Next Buffer", shortcut: Shortcuts.nextBuffer,
            keywords: ["buffer", "channel", "down"], isEnabled: !app.sessions.isEmpty
        ) { app.selectAdjacentBuffer(forward: true) }
    }

    /// The selected network's previous tab (console, channels, then
    /// conversations), wrapping around; the same list in the sidebar.
    var previousTab: VelaCommand {
        let app = app
        return VelaCommand(
            id: "go.previousTab", category: .go, title: "Previous Tab",
            summary: "Goes to the previous channel or conversation on this network",
            menuTitle: "Show Previous Tab",
            shortcut: Shortcuts.previousTab, keywords: ["channel", "conversation", "buffer", "left", "network"],
            isEnabled: hasOtherTabs
        ) { app.selectAdjacentTab(forward: false) }
    }

    var nextTab: VelaCommand {
        let app = app
        return VelaCommand(
            id: "go.nextTab", category: .go, title: "Next Tab",
            summary: "Goes to the next channel or conversation on this network",
            menuTitle: "Show Next Tab",
            shortcut: Shortcuts.nextTab, keywords: ["channel", "conversation", "buffer", "right", "network"],
            isEnabled: hasOtherTabs
        ) { app.selectAdjacentTab(forward: true) }
    }

    /// The previous network, on the tab you were last on there.
    var previousNetwork: VelaCommand {
        let app = app
        return VelaCommand(
            id: "go.previousNetwork", category: .go, title: "Previous Network",
            summary: "Goes to the previous network, on the channel you last had open",
            shortcut: Shortcuts.previousNetwork, keywords: ["server", "switch"], isEnabled: TabActions.networkTabs(app: app).count > 1
        ) { app.selectAdjacentNetwork(forward: false) }
    }

    var nextNetwork: VelaCommand {
        let app = app
        return VelaCommand(
            id: "go.nextNetwork", category: .go, title: "Next Network",
            summary: "Goes to the next network, on the channel you last had open",
            shortcut: Shortcuts.nextNetwork, keywords: ["server", "switch"], isEnabled: TabActions.networkTabs(app: app).count > 1
        ) { app.selectAdjacentNetwork(forward: true) }
    }

    private var hasOtherTabs: Bool {
        ((app.selectedSession ?? app.sessions.first)?.allBuffers.count ?? 0) > 1
    }

    var previousUnread: VelaCommand {
        let app = app
        return VelaCommand(
            id: "go.previousUnread", category: .go, title: "Previous Unread",
            summary: "Goes to the previous channel or conversation with new messages",
            shortcut: Shortcuts.previousUnread, keywords: ["buffer", "channel"], isEnabled: hasOtherUnread
        ) { app.selectAdjacentBuffer(forward: false, unreadOnly: true) }
    }

    var nextUnread: VelaCommand {
        let app = app
        return VelaCommand(
            id: "go.nextUnread", category: .go, title: "Next Unread",
            summary: "Goes to the next channel or conversation with new messages",
            shortcut: Shortcuts.nextUnread, keywords: ["buffer", "channel"], isEnabled: hasOtherUnread
        ) { app.selectAdjacentBuffer(forward: true, unreadOnly: true) }
    }

    // MARK: Focus

    /// ⌥⌘1: the sidebar (or its rail), or the tabs. The Focus layout has
    /// neither.
    var focusNavigation: VelaCommand {
        let uiState = uiState
        let navigation = shownLayout.navigation
        return VelaCommand(
            id: "go.focusNavigation", category: .go, title: navigation == .tabs ? "Focus Tabs" : "Focus Sidebar",
            summary: navigation == .tabs
                ? "Puts the keyboard on the tabs, to move between channels"
                : "Puts the keyboard on the sidebar, to move between channels",
            shortcut: Shortcuts.focusNavigation, keywords: ["keyboard", "sidebar", "tabs", "channel list", "rail"],
            isEnabled: navigation != .focus
        ) { uiState.focus(.navigation) }
    }

    /// ⌥⌘2: the messages, to pick one and reply, react, copy…
    var focusMessages: VelaCommand {
        let uiState = uiState
        return VelaCommand(
            id: "go.focusMessages", category: .go, title: "Focus Messages",
            summary: "Puts the keyboard on the messages, to reply, react or copy",
            shortcut: Shortcuts.focusMessages,
            keywords: ["keyboard", "select message", "reply", "react", "chat"], isEnabled: app.selectedBuffer != nil
        ) { uiState.focus(.messages) }
    }

    /// ⌘L, or ⌥⌘3. Asked for to type, so on iPhone and iPad without a
    /// keyboard the on-screen one comes up too.
    var focusInput: VelaCommand {
        VelaCommand(
            id: "go.focusInput", category: .go, title: "Focus Message Box",
            summary: "Puts the cursor in the message box, ready to type",
            shortcut: Shortcuts.focusInput,
            keywords: ["composer", "message", "type", "input", "keyboard"], isEnabled: app.selectedBuffer != nil
        ) { [context] in context.uiState.focusInput(forTyping: true) }
    }

    /// ⇧⌘E: the message box's emoji and GIF picker, opened or closed.
    var emojiAndGIFs: VelaCommand {
        Self.emojiAndGIFs(settings: settings, uiState: uiState, hasBuffer: app.selectedBuffer != nil)
    }

    /// Static so tests can build it from a bare settings store.
    static func emojiAndGIFs(settings: SettingsStore, uiState: UIState, hasBuffer: Bool) -> VelaCommand {
        let gifs = GIFAvailability.isOn(in: settings)
        return VelaCommand(
            id: "messageBox.emojiAndGIFs", category: .messageBox,
            title: gifs ? "Emoji & GIFs…" : "Emoji…",
            summary: gifs ? "Picks an emoji or GIF to add to your message" : "Picks an emoji to add to your message",
            shortcut: Shortcuts.emojiAndGIFs,
            keywords: ["emoji", "smiley", "picker", "composer", "insert", "reaction"]
                + (gifs ? ["gif", "gifs", "klipy", "giphy"] : []),
            isEnabled: hasBuffer
        ) { uiState.toggleComposerPicker() }
    }

    /// ⌥⌘4: the member list, shown first if it's hidden.
    var focusMembers: VelaCommand {
        let uiState = uiState
        let settings = settings
        return VelaCommand(
            id: "go.focusMembers", category: .go, title: "Focus Member List",
            summary: "Puts the keyboard on the list of people, showing it if hidden",
            shortcut: Shortcuts.focusMembers,
            keywords: ["keyboard", "nick list", "user list", "people", "members"],
            isEnabled: app.selectedBuffer?.kind == .channel
        ) {
            // In a compact layout the members are a panel, which shows for
            // the request (`MobileRootView`); the setting is the wide
            // layouts'.
            if !uiState.isCompactLayout, !settings.memberListShown { settings.memberListShown = true }
            uiState.focus(.members)
        }
    }

    /// F6.
    var nextArea: VelaCommand {
        let app = app
        let uiState = uiState
        let settings = settings
        return VelaCommand(
            id: "go.nextArea", category: .go, title: "Focus Next Area",
            summary: "Moves the keyboard to the next part of the \(Platform.isMac ? "window" : "screen")",
            shortcut: Shortcuts.nextArea,
            keywords: ["keyboard", "pane", "cycle", "f6"]
        ) { Self.focusAdjacentArea(forward: true, app: app, uiState: uiState, settings: settings) }
    }

    /// ⇧F6.
    var previousArea: VelaCommand {
        let app = app
        let uiState = uiState
        let settings = settings
        return VelaCommand(
            id: "go.previousArea", category: .go, title: "Focus Previous Area",
            summary: "Moves the keyboard to the previous part of the \(Platform.isMac ? "window" : "screen")",
            shortcut: Shortcuts.previousArea,
            keywords: ["keyboard", "pane", "cycle", "f6"]
        ) { Self.focusAdjacentArea(forward: false, app: app, uiState: uiState, settings: settings) }
    }

    /// Worked out when the key is pressed, from where the focus is then.
    static func focusAdjacentArea(forward: Bool, app: AppModel, uiState: UIState, settings: SettingsStore) {
        let buffer = app.selectedBuffer
        let showsMembers = (uiState.isCompactLayout || settings.memberListShown) && buffer?.kind == .channel
        let hasNavigation = uiState.shownWindowLayout(settings: settings).navigation != .focus
        // Several tiles on screen: each tile's messages and message box in
        // reading order, between the navigation and the members. Moving
        // into a tile makes it the active one.
        if app.tilesOnScreen, !app.tilesFolded {
            let stops = FocusAreas.tileStops(
                tiles: app.screenTiles.map { ($0.id, $0.bufferID != nil) },
                showsMembers: showsMembers,
                hasNavigation: hasNavigation
            )
            let current = uiState.focusedArea.map { FocusAreas.Stop(area: $0, tile: $0 == .navigation || $0 == .members ? nil : uiState.focusedTile) }
            guard let stop = FocusAreas.adjacent(to: current, forward: forward, in: stops) else { return }
            if let tile = stop.tile, app.activeTileID != tile { app.activateTile(tile) }
            uiState.focus(stop.area, tile: stop.tile)
            return
        }
        let available = FocusAreas.available(
            hasBuffer: buffer != nil,
            // A compact layout's members panel shows for F6, as ⌥⌘4.
            showsMembers: showsMembers,
            hasNavigation: hasNavigation
        )
        guard let area = FocusAreas.adjacent(to: uiState.focusedArea, forward: forward, in: available) else { return }
        uiState.focus(area)
    }

    private var hasOtherUnread: Bool {
        app.orderedBuffers.contains { $0.id != app.selectedBufferID && ($0.unreadCount > 0 || $0.highlightCount > 0) }
    }

    // MARK: Buffers

    var markAllAsRead: VelaCommand {
        let app = app
        let hasUnread = app.sessions.contains { $0.totalUnread > 0 || $0.totalHighlights > 0 }
        return VelaCommand(
            id: "buffer.markAllRead", category: .buffer, title: "Mark All as Read",
            summary: "Clears unread counts and mentions on every network",
            keywords: ["clear", "unread", "mentions"], isEnabled: hasUnread
        ) {
            for session in app.sessions {
                for buffer in session.allBuffers where buffer.unreadCount > 0 || buffer.highlightCount > 0 {
                    session.markRead(buffer)
                }
            }
        }
    }

    /// Commands for the selected buffer (mark read, mute, media, leave, close).
    var selectedBufferCommands: [VelaCommand] {
        guard let buffer = app.selectedBuffer, let session = app.selectedSession else { return [] }
        let app = app
        var commands: [VelaCommand] = [
            VelaCommand(
                id: "buffer.markRead", category: .buffer, title: "Mark as Read",
                summary: "Clears the unread count and mentions here",
                keywords: ["clear", "unread"], isEnabled: buffer.unreadCount > 0 || buffer.highlightCount > 0
            ) { session.markRead(buffer) },
        ]
        guard buffer.kind != .server else { return commands }
        let mediaOn = app.isMediaEnabled(for: buffer.id)
        commands += [
            VelaCommand(
                id: "buffer.toggleMute", category: .buffer, title: buffer.isMuted ? "Unmute" : "Mute",
                summary: buffer.isMuted
                    ? "Shows unread counts and alerts for new messages here again"
                    : "Hides unread counts and alerts here, except for mentions",
                keywords: ["silence", "notifications"]
            ) { session.setMuted(!buffer.isMuted, for: buffer) },
            VelaCommand(
                id: "buffer.toggleMedia", category: .buffer,
                title: mediaOn ? "Disable Inline Media" : "Enable Inline Media",
                summary: mediaOn
                    ? "Stops showing pictures, videos and link previews here"
                    : "Shows pictures, videos and link previews here again",
                keywords: ["images", "previews"]
            ) { app.setMediaEnabled(!mediaOn, for: buffer.id) },
            Self.blurCommand(app: app, bufferID: buffer.id),
        ]
        commands += Self.membershipCommands(buffer: buffer, session: session, app: app, uiState: uiState)
        return commands
    }

    /// Leave #vela (or Join #vela), Hide #vela (a detached bouncer channel)
    /// and Remove #vela for a channel; Close for a conversation. Leave and
    /// Remove ask first while their settings are on; through a bouncer,
    /// Leave detaches. Static so tests can build them without a window.
    static func membershipCommands(buffer: BufferModel, session: NetworkSession, app: AppModel, uiState: UIState) -> [VelaCommand] {
        guard buffer.kind == .channel else {
            return [VelaCommand(
                id: "buffer.close", category: .buffer, title: "Close",
                summary: "Closes this private conversation and takes it out of the list",
                keywords: [buffer.name, "close conversation", "query"]
            ) { app.close(buffer) }]
        }
        let bouncer = session.isBouncer
        var commands = [session.isIn(buffer)
            ? VelaCommand(
                id: "channel.leave", category: .channel, title: "Leave \(buffer.name)",
                summary: bouncer
                    ? "Detaches the channel; your bouncer stays in and keeps history"
                    : "Leaves the channel but keeps it in the list, dimmed",
                keywords: bouncer ? ["part", "detach", "bouncer"] : ["part"]
            ) { ChannelActions.leave(buffer, app: app, uiState: uiState) }
            : VelaCommand(
                id: "channel.rejoin", category: .channel, title: "Join \(buffer.name)",
                summary: bouncer
                    ? "Reattaches the channel on your bouncer so it's live again"
                    : "Joins the channel again, now and each time you connect",
                keywords: ["rejoin", "enter", "attach", "reattach"], isEnabled: session.isConnected
            ) { ChannelActions.join(buffer, app: app) }]
        if session.canHide(buffer) {
            commands.append(VelaCommand(
                id: "channel.hide", category: .channel, title: "Hide \(buffer.name)",
                summary: "Takes it out of the list but leaves it on your bouncer",
                keywords: ["close", "detached", "bouncer"]
            ) { ChannelActions.hide(buffer, app: app) })
        }
        commands.append(VelaCommand(
            id: "channel.remove", category: .channel, title: "Remove \(buffer.name)",
            summary: bouncer
                ? "Leaves the channel so your bouncer forgets it too"
                : "Leaves the channel and takes it out of the list",
            keywords: ["close", "delete", "part", "auto-join"]
        ) { ChannelActions.remove(buffer, app: app, uiState: uiState) })
        return commands
    }

    /// "Show #vela (Libera.Chat)" for each hidden channel on every network,
    /// in the palette. One hidden this run is already there, as its Recently
    /// Closed command.
    var hiddenChannelCommands: [VelaCommand] { Self.hiddenChannelCommands(app: app) }

    static func hiddenChannelCommands(app: AppModel) -> [VelaCommand] {
        let inRecentlyClosed = Set(app.recentlyClosed.map(\.id))
        return app.hiddenChannels.compactMap { hidden, session in
            guard !inRecentlyClosed.contains(hidden.id) else { return nil }
            return VelaCommand(
                id: showCommandID(hidden.id), category: .channel,
                title: "Show \(hidden.name) (\(session.displayName))",
                summary: "Puts this hidden channel back in the list, still detached",
                keywords: ["hidden", "unhide", "detached", "bouncer"]
            ) { app.show(hidden) }
        }
    }

    private static func showCommandID(_ id: BufferID) -> String { "channel.show.\(id.description)" }

    /// Reopens the channel or conversation closed last; again goes further
    /// back. The menu names which kind it is.
    var reopenClosed: VelaCommand { Self.reopenClosed(app: app) }

    /// One command per recently closed channel or conversation, newest
    /// first: File → Recently Closed, and "Reopen #vela (Libera.Chat)" in
    /// the palette.
    var recentlyClosedCommands: [VelaCommand] { Self.recentlyClosedCommands(app: app) }

    /// Static so tests can build them without a window.
    static func reopenClosed(app: AppModel) -> VelaCommand {
        let latest = app.recentlyClosed.first
        return VelaCommand(
            id: "buffer.reopenClosed", category: .buffer, title: "Reopen Closed Channel",
            summary: "Brings back the channel or conversation you closed last",
            menuTitle: latest?.kind == .query ? "Reopen Closed Conversation" : "Reopen Closed Channel",
            shortcut: Shortcuts.reopenClosed,
            keywords: ["undo close", "recently closed", "restore", "removed", "conversation", "query", "tab"],
            isEnabled: latest != nil
        ) { app.reopenLastClosed() }
    }

    /// A hidden channel's is "Show #vela (Libera.Chat)" in the palette.
    static func recentlyClosedCommands(app: AppModel) -> [VelaCommand] {
        app.recentlyClosed.map { closed in
            let network = app.networkName(for: closed)
            if closed.wasHidden {
                return VelaCommand(
                    id: showCommandID(closed.id), category: .channel,
                    title: "Show \(closed.name) (\(network))",
                    summary: "Puts this hidden channel back in the list, still detached",
                    menuTitle: app.menuTitle(for: closed),
                    keywords: ["recently closed", "hidden", "unhide", "detached", "restore", "undo hide"]
                ) { app.reopen(closed) }
            }
            return VelaCommand(
                id: "buffer.reopen.\(closed.id.description)", category: .buffer,
                title: "Reopen \(closed.name) (\(network))",
                summary: closed.kind == .query
                    ? "Puts this closed conversation back where it was"
                    : "Puts this closed channel back where it was and joins it again",
                menuTitle: app.menuTitle(for: closed),
                keywords: ["recently closed", "restore", "undo close"]
            ) { app.reopen(closed) }
        }
    }

    /// "Blur Images" for one buffer, in the palette (the selected buffer)
    /// and buffer context menus. Checked while its images stay blurred until
    /// clicked; disabled (and checked) while a wider setting blurs them
    /// anyway, everywhere or on its whole network, which this can't undo.
    static func blurCommand(app: AppModel, bufferID: BufferID) -> VelaCommand {
        let inherited = app.settings[.mediaBlurImages] || app.isBlurred(forNetwork: bufferID.networkID)
        let blurred = app.isBlurred(for: bufferID)
        return VelaCommand(
            id: "buffer.toggleBlur", category: .buffer, title: "Blur Images",
            summary: "Blurs pictures here until you choose to see them",
            keywords: ["blur", "spoiler", "hide images", "click to show", "thumbnails", "channel"],
            isEnabled: !inherited, isChecked: inherited || blurred
        ) { app.setBlurred(!blurred, for: bufferID) }
    }

    /// "Blur Images on This Network", for network context menus.
    static func networkBlurCommand(app: AppModel, networkID: UUID) -> VelaCommand {
        let everywhere = app.settings[.mediaBlurImages]
        let blurred = app.isBlurred(forNetwork: networkID)
        return VelaCommand(
            id: "network.toggleBlur.\(networkID.uuidString)", category: .network, title: "Blur Images on This Network",
            summary: "Blurs pictures on this network until you choose to see them",
            keywords: ["blur", "spoiler", "hide images"],
            isEnabled: !everywhere, isChecked: everywhere || blurred, showsInPalette: false
        ) { app.setBlurred(!blurred, forNetwork: networkID) }
    }

    // MARK: Networks & channels

    var addNetwork: VelaCommand {
        VelaCommand(
            id: "network.add", category: .network, title: "Add Network…",
            summary: "Sets up a new IRC server or bouncer to connect to", shortcut: Shortcuts.addNetwork,
            keywords: ["server", "bouncer", "znc", "soju", "new"]
        ) { [context] in context.uiState.networkEditor = .new }
    }

    /// Find Channels (⌘J): search your networks and IRC, or join by name.
    /// It starts on the selected network, or the first that can join.
    var joinChannel: VelaCommand {
        let target = SidebarAddMenu.joinTarget(in: app)
        return VelaCommand(
            id: "channel.join", category: .channel, title: "Find Channels…",
            summary: "Searches for channels across IRC, or joins one by name",
            menuTitle: "Find Channels…",
            shortcut: Shortcuts.joinChannel, keywords: ["join", "enter", "channel", "search", "list", "browse"], isEnabled: target != nil
        ) { [context] in
            if let target { context.uiState.joinChannelNetwork = target.id }
        }
    }

    /// Discover: channels about what you're into, across IRC.
    var discover: VelaCommand {
        VelaCommand(
            id: "channel.discover", category: .channel, title: "Discover",
            summary: "Browses popular channels and topics from across IRC",
            keywords: ["find", "browse", "explore", "search", "topics", "popular", "channels", "erkstats"]
        ) { [context] in
            DiscoverActions.show(app: context.app, uiState: context.uiState)
        }
    }

    /// Puts the selected network's channels and private conversations back
    /// in alphabetical order after they've been dragged around.
    // MARK: Closing and moving tabs

    /// File → Close Tab (⌘W). In the main window, what the selected tab's ×
    /// does (asking first where that asks): "Remove Channel…", "Leave
    /// Channel…", "Hide Channel" or "Close Conversation", and nothing on a
    /// server console. In any other window (Settings, the theme editor),
    /// it closes that window, as ⌘W does everywhere else.
    ///
    /// On iPad (and iPhone with a keyboard), the window is the main one
    /// (`MobileRootView`): Close Tab does the same there. With Settings in
    /// front, it closes Settings, as ⌘W closes the Mac's Settings window.
    /// With another sheet or Activity in front of the conversation, or
    /// nothing to close (a console), it does nothing: the tab behind them
    /// stays (Done or Esc closes those). It's never dimmed there, as a
    /// dimmed ⌘W goes on to iPadOS's own Close Window
    /// (`UIWindowScene.performClose(_:)`), which would close Vela's window.
    /// With the image viewer open, on iPhone and iPad, it says Close Image
    /// (`closeTab(_:withTheViewerOpen:)`).
    func closeTab(inMainWindow: Bool) -> VelaCommand {
        #if os(iOS)
        let viewerOpen = ImageViewer.presence.isShowing
        #else
        let viewerOpen = false
        #endif
        return Self.closeTab(closesTheTab(inMainWindow: inMainWindow), withTheViewerOpen: viewerOpen)
    }

    /// Close Tab with the image viewer open: ⌘W closes the viewer alone
    /// (`MenuInvocation`), so the item says Close Image. The rest of it
    /// stays as it was, so once the viewer is gone it does what it did,
    /// whatever the menu made of it.
    static func closeTab(_ command: VelaCommand, withTheViewerOpen viewerOpen: Bool) -> VelaCommand {
        guard viewerOpen else { return command }
        var command = command
        command.menuTitle = "Close Image"
        return command
    }

    private func closesTheTab(inMainWindow: Bool) -> VelaCommand {
        guard inMainWindow else {
            #if os(macOS)
            return VelaCommand(
                id: "file.close", category: .view, title: "Close",
                summary: "Closes the window in front, like Settings or the theme editor",
                shortcut: Shortcuts.closeTab, showsInPalette: false
            ) { Self.closeKeyWindow() }
            #else
            // Enabled, so ⌘W stays Vela's (see above).
            let uiState = uiState
            return VelaCommand(
                id: "file.closeTab", category: .tabs, title: "Close Tab",
                summary: "Leaves, hides or closes the selected channel or conversation",
                menuTitle: uiState.showsSettingsInFront ? "Close Settings" : "Close Tab",
                shortcut: Shortcuts.closeTab, showsInPalette: false
            ) {
                // What's in front when it's pressed, as Done does.
                if uiState.showsSettingsInFront { uiState.showsSettings = false }
            }
            #endif
        }
        let app = app
        let uiState = uiState
        let action = app.selectedBuffer.flatMap { buffer in
            app.session(for: buffer.id.networkID).flatMap { ChannelActions.closeAction(for: buffer, in: $0, app: app) }
        }
        let asks = switch action {
        case .remove: settings[.channelsConfirmRemove]
        case .detach: settings[.channelsConfirmLeave]
        default: false
        }
        return VelaCommand(
            id: "file.closeTab", category: .tabs, title: "Close Tab",
            summary: "Leaves, hides or closes the selected channel or conversation",
            menuTitle: action.map { asks ? "\($0.title)…" : $0.title } ?? "Close Tab",
            shortcut: Shortcuts.closeTab, isEnabled: Self.closeTabAlwaysEnabled || action != nil,
            // The palette has Close, Leave, Remove and Hide already.
            showsInPalette: false
        ) {
            #if !os(macOS)
            // Never the tab behind a sheet or Activity, whatever the menu
            // made of it when it was drawn.
            guard !uiState.coversConversation, !uiState.isActivityShown else { return }
            #endif
            // The tab when it's pressed, not when the menu was drawn.
            guard let buffer = app.selectedBuffer else { return }
            ChannelActions.closeTab(buffer, app: app, uiState: uiState)
        }
    }

    /// iPhone and iPad: Close Tab is never dimmed, so ⌘W never reaches
    /// iPadOS's Close Window (`closeTab(inMainWindow:)`). The Mac's dims
    /// with nothing to close, as its menus do.
    static var closeTabAlwaysEnabled: Bool {
        #if os(macOS)
        false
        #else
        true
        #endif
    }

    /// File → Close Window (⇧⌘W).
    var closeWindow: VelaCommand {
        VelaCommand(
            id: "file.closeWindow", category: .view, title: "Close Window",
            summary: "Closes the window in front", shortcut: Shortcuts.closeWindow,
            showsInPalette: false
        ) { Self.closeKeyWindow() }
    }

    /// Closes the window in front (a Mac window; iOS scenes are closed by
    /// the system).
    private static func closeKeyWindow() {
        #if os(macOS)
        NSApp.keyWindow?.performClose(nil)
        #endif
    }

    /// The selected channel or conversation one place back or on among its
    /// siblings: "Left" and "Right" with tabs, "Up" and "Down" with the
    /// sidebar. Dimmed in Focus, which shows neither.
    func moveSelectedBuffer(forward: Bool) -> VelaCommand {
        let app = app
        let navigation = shownLayout.navigation
        let direction = navigation == .sidebar ? (forward ? "Down" : "Up") : (forward ? "Right" : "Left")
        let buffer = app.selectedBuffer
        var isEnabled = false
        if navigation != .focus, let buffer, buffer.kind != .server, let session = app.session(for: buffer.id.networkID) {
            let siblings = session.bufferSiblings(of: buffer)
            if let index = siblings.firstIndex(where: { $0.id == buffer.id }) {
                isEnabled = forward ? index < siblings.count - 1 : index > 0
            }
        }
        return VelaCommand(
            id: forward ? "tabs.moveForward" : "tabs.moveBack", category: .tabs,
            title: "Move \(buffer?.kind == .query ? "Conversation" : "Channel") \(direction)",
            summary: "Moves this \(buffer?.kind == .query ? "conversation" : "channel") one place "
                + (navigation == .sidebar ? "\(direction.lowercased()) in the sidebar" : "to the \(direction.lowercased())"),
            shortcut: forward ? Shortcuts.moveTabForward : Shortcuts.moveTabBack,
            keywords: ["reorder", "arrange", "order", "tab"], isEnabled: isEnabled
        ) {
            guard let buffer = app.selectedBuffer, buffer.kind != .server,
                  let session = app.session(for: buffer.id.networkID) else { return }
            withAnimation(Platform.reducesMotion ? nil : .snappy(duration: 0.25)) {
                session.moveBuffer(buffer, by: forward ? 1 : -1)
            }
        }
    }

    /// The selected network one place back or on among its siblings (a
    /// bouncer's networks among that bouncer's). Dimmed in Focus, which
    /// shows no networks to move.
    func moveSelectedNetwork(forward: Bool) -> VelaCommand {
        let app = app
        let navigation = shownLayout.navigation
        let direction = navigation == .sidebar ? (forward ? "Down" : "Up") : (forward ? "Right" : "Left")
        var isEnabled = false
        if navigation != .focus, let session = app.selectedSession {
            let siblings = app.networkSiblings(of: session.id)
            if let index = siblings.firstIndex(where: { $0.id == session.id }) {
                isEnabled = forward ? index < siblings.count - 1 : index > 0
            }
        }
        return VelaCommand(
            id: forward ? "network.moveForward" : "network.moveBack", category: .network,
            title: "Move Network \(direction)",
            summary: "Moves this network one place "
                + (navigation == .sidebar ? "\(direction.lowercased()) in the sidebar" : "to the \(direction.lowercased())"),
            shortcut: forward ? Shortcuts.moveNetworkForward : Shortcuts.moveNetworkBack,
            keywords: ["reorder", "arrange", "order", "server"], isEnabled: isEnabled
        ) {
            guard let session = app.selectedSession else { return }
            withAnimation(Platform.reducesMotion ? nil : .snappy(duration: 0.25)) {
                app.moveNetwork(session.id, by: forward ? 1 : -1)
            }
        }
    }

    var sortChannels: VelaCommand {
        let session = app.selectedSession
        return VelaCommand(
            id: "network.sortChannels", category: .network, title: "Sort Channels A–Z",
            summary: "Orders this network's channels and conversations by name",
            keywords: ["sort", "alphabetical", "order", "reorder", "abc", "conversations", "queries"]
                + (session.map { [$0.displayName] } ?? []),
            isEnabled: session.map { !$0.isBufferOrderAlphabetical } ?? false
        ) {
            guard let session else { return }
            withAnimation(Platform.reducesMotion ? nil : .snappy(duration: 0.25)) {
                session.sortBuffersAlphabetically()
            }
        }
    }

    /// Connect / Disconnect / Reconnect / Edit / Remove for one network.
    /// Menu titles are short ("Disconnect") since the Network menu acts on
    /// the selected network; palette titles name it.
    func networkCommands(for session: NetworkSession) -> [VelaCommand] {
        let state = session.connectionState
        let name = session.displayName
        let uiState = uiState
        let networkID = session.config.parentNetworkID ?? session.id
        let suffix = session.id.uuidString
        return [
            VelaCommand(
                id: "network.connect.\(suffix)", category: .network, title: "Connect \(name)",
                summary: "Goes online on \(name) and joins your saved channels",
                menuTitle: "Connect to \(name)", keywords: ["online"], isEnabled: state == .disconnected
            ) { session.connect() },
            VelaCommand(
                id: "network.disconnect.\(suffix)", category: .network, title: "Disconnect \(name)",
                summary: "Goes offline on \(name) until you connect again",
                menuTitle: "Disconnect", keywords: ["offline", "quit"], isEnabled: state != .disconnected
            ) { session.disconnect() },
            VelaCommand(
                id: "network.reconnect.\(suffix)", category: .network, title: "Reconnect \(name)",
                summary: "Drops the connection to \(name) and connects again now",
                menuTitle: "Reconnect", keywords: ["restart"]
            ) { session.reconnect() },
            VelaCommand(
                id: "network.channels.\(suffix)", category: .network, title: "All Channels on \(name)…",
                summary: "Lists every public channel on \(name) to search and join",
                menuTitle: "All Channels…", keywords: ["list", "browse", "find", "join"],
                isEnabled: session.isConnected && !session.isBouncerControl
            ) { [context] in ChannelListActions.open(session.id, uiState: context.uiState, openWindow: context.openWindow) },
            VelaCommand(
                id: "network.edit.\(suffix)", category: .network, title: "Edit \(name)…",
                summary: "Changes the server, nickname and other options for \(name)",
                menuTitle: "Edit Network…", keywords: ["settings", "configure", "server"]
            ) { uiState.networkEditor = .existing(networkID) },
            VelaCommand(
                id: "network.remove.\(suffix)", category: .network, title: "Remove \(name)…",
                summary: "Takes \(name) and its channels out of Vela, after asking",
                menuTitle: "Remove Network…", keywords: ["delete"]
            ) { uiState.networkPendingRemoval = networkID },
        ]
    }

    /// The Network menu's items when no network is selected: all disabled.
    static let placeholderNetworkTitles = ["Connect", "Disconnect", "Reconnect", "All Channels…", "Edit Network…", "Remove Network…"]

    // MARK: All

    /// Every command, for the palette (which hides disabled ones).
    var all: [VelaCommand] {
        var commands: [VelaCommand] = [
            goToConversation, searchMessages, findInConversation, activity,
            toggleSidebar, toggleMemberList, toggleChannelTitleBar, toggleActivityButton, toggleFullScreen,
        ]
        commands += activityCommands
        commands += presetCommands
        commands.append(tabsAtBottom)
        commands.append(toggleServerTabRow)
        commands += chatToggles
        commands += timestampPositionCommands
        commands += joinPartModes
        commands += unreadCommands
        commands += mediaCommands
        commands += [textBigger, textSmaller, textActualSize]
        commands += [selectTheme] + themeSwitchingCommands + highContrastCommands + [celebrateHolidays]
        // The theme editor and theme files are the Mac's for 2.0.
        #if os(macOS)
        commands += [themeEditor, importTheme, revealThemesFolder]
        #endif
        commands += [openSettings, searchSettings]
        #if os(macOS)
        commands.append(openSettingsJSON)
        #endif
        commands += aiSettingsCommands
        #if os(macOS)
        commands += integrationCommands
        #endif
        commands += [previousBuffer, nextBuffer, previousTab, nextTab, previousNetwork, nextNetwork, previousUnread, nextUnread]
        commands += [focusNavigation, focusMessages, focusInput, focusMembers, nextArea, previousArea]
        commands += tileCommands
        commands.append(emojiAndGIFs)
        commands.append(markAllAsRead)
        commands += selectedBufferCommands
        commands.append(reopenClosed)
        commands += recentlyClosedCommands
        commands += hiddenChannelCommands
        commands += typingCommands + messageBoxBorderCommands
        commands += catchUpCommands
        commands += aiModelCommands
        commands.append(recap)
        commands += recapCommands
        commands += translationCommands
        commands += historyCommands
        commands += chatLogCommands
        commands += accentCommands
        #if os(macOS)
        commands += appIconCommands
        #endif
        commands += dockCommands
        commands += [addNetwork, joinChannel, discover, sortChannels]
        commands += [moveSelectedBuffer(forward: false), moveSelectedBuffer(forward: true)]
        commands += [moveSelectedNetwork(forward: false), moveSelectedNetwork(forward: true)]
        for session in app.sessions {
            commands += networkCommands(for: session)
        }
        commands += [setUpVela, customizeAppearance, chooseNickname, whatsNew, support, privacyPolicy]
        commands += aboutCommands
        commands += updateChannelCommands
        commands += syncCommands
        commands += settingCommands
        commands.append(hiddenWordsCommand)
        commands.append(commandPalette)
        #if DEBUG && os(macOS)
        commands += developerCommands
        #endif
        return commands
    }
}
