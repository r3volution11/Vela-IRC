// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI
import VelaCore
import VelaStore

/// Hiding and showing the channel title bar (`ChatHeaderView`: the name,
/// member count and topic) with tabs.
///
/// It's not a setting of its own: hiding it moves the tabs into the title
/// bar (`tabs.placement = titleBar`), where the topic sits behind the ⓘ
/// button, and showing it puts them back at the top or the bottom, wherever
/// they were last shown this session (`UIState.stripTabPlacement`), or at
/// the top. So **Settings → Layout → Placement** shows the change. With the
/// sidebar the title bar always shows, and there's nothing to offer.
///
/// It goes by the layout the window shows (`ShownWindowLayout`). Where
/// that's one chosen for the window's size (Settings → Layout → By Window
/// Size), it's that size's choice that changes, between Tabs on Top and
/// Tabs in Title Bar.
///
/// Offered by right-clicking the title bar (`channelTitleBarMenu()`), the
/// empty space in the title bar with tabs in it (`titleBarTabStripArea()`),
/// and **View → Show Channel Title Bar**.
@MainActor
enum ChannelTitleBar {
    static let hideTitle = "Hide Channel Title Bar"
    static let showTitle = "Show Channel Title Bar"

    /// Whether the channel title bar is on screen: always with the
    /// sidebar, and with tabs anywhere but the title bar, or in the title
    /// bar where they don't fit and another layout shows
    /// (`TitleBarFallback`).
    static func isShown(_ settings: SettingsStore, uiState: UIState? = nil) -> Bool {
        let shown = shown(settings, uiState: uiState)
        return !(shown.navigation == .tabs && shown.tabPlacement == .titleBar) || showsFallback(settings, uiState: uiState)
    }

    /// The window's layout as it shows: the person's own without a
    /// `uiState` to say the window's size.
    private static func shown(_ settings: SettingsStore, uiState: UIState?) -> ShownWindowLayout {
        uiState?.shownWindowLayout(settings: settings) ?? ShownWindowLayout(settings: settings, window: nil)
    }

    /// The layout tabs in the title bar give way to is showing.
    private static func showsFallback(_ settings: SettingsStore, uiState: UIState?) -> Bool {
        guard let uiState, uiState.titleBarFit.isActive else { return false }
        return settings[.tabsTitleBarFallback] != .none
    }

    /// Hide Channel Title Bar applies: tabs at the top or the bottom.
    static func canHide(_ settings: SettingsStore, uiState: UIState? = nil) -> Bool {
        let shown = shown(settings, uiState: uiState)
        return shown.navigation == .tabs && shown.tabPlacement != .titleBar
    }

    /// Show Channel Title Bar applies: tabs in the title bar, and showing
    /// there (not given way to another layout).
    static func canShow(_ settings: SettingsStore, uiState: UIState? = nil) -> Bool {
        let shown = shown(settings, uiState: uiState)
        return shown.navigation == .tabs && shown.tabPlacement == .titleBar && !showsFallback(settings, uiState: uiState)
    }

    /// Where showing the title bar puts the tabs: back where they were, or
    /// at the top when that isn't known.
    static func restoredPlacement(remembered: TabStackPlacement?) -> TabStackPlacement {
        guard let remembered, remembered != .titleBar else { return .top }
        return remembered
    }

    /// Moves the tabs into the title bar, remembering where they were.
    static func hide(settings: SettingsStore, uiState: UIState) {
        guard canHide(settings, uiState: uiState) else { return }
        uiState.noteStripTabPlacement(shown(settings, uiState: uiState).tabPlacement)
        move(to: .titleBar, settings: settings, uiState: uiState)
    }

    /// Puts the tabs back at the top or the bottom.
    static func show(settings: SettingsStore, uiState: UIState) {
        guard canShow(settings, uiState: uiState) else { return }
        move(to: restoredPlacement(remembered: uiState.stripTabPlacement), settings: settings, uiState: uiState)
    }

    /// View → Show Channel Title Bar.
    static func toggle(settings: SettingsStore, uiState: UIState) {
        if isShown(settings, uiState: uiState) {
            hide(settings: settings, uiState: uiState)
        } else {
            show(settings: settings, uiState: uiState)
        }
    }

    /// No animation, like the other ways of moving the tabs: the message
    /// list keeps its place (pinned to the newest line, it stays there) and
    /// is laid out once, not on every frame of a transition.
    private static func move(to placement: TabStackPlacement, settings: SettingsStore, uiState: UIState) {
        // The tabs are drawn anew in their new place. The keyboard goes
        // with them if it was on them; anywhere else, nothing it's on moves.
        let keyboardOnTabs = uiState.focusedArea == .navigation
        let shown = shown(settings, uiState: uiState)
        if let size = shown.chosenFor {
            // The size's own choice: Tabs on Top or Tabs in Title Bar (it
            // has no tabs at the bottom).
            let choice: WindowLayoutBySize = placement == .titleBar ? .tabsInTitleBar : .tabsOnTop
            if size.isShort, settings[.navigationLayoutBySizeShort] != .automatic {
                settings[.navigationLayoutBySizeShort] = choice
            } else {
                settings[.navigationLayoutBySize(size.width)] = choice
            }
        } else {
            settings[.tabsPlacement] = placement
        }
        if keyboardOnTabs { uiState.focus(.navigation) }
    }
}

// MARK: - Menus

extension View {
    /// The channel title bar's right-click menu: **Copy Link** for a
    /// channel (and **Share…** on iPhone and iPad), and **Hide Channel
    /// Title Bar** with tabs at the top or the bottom. On iPhone and iPad,
    /// a long press also offers **Commands…** and **Go to Conversation…**,
    /// the palette without a keyboard, **Find in Conversation…**, the
    /// system's find bar, and **Settings…**, beside the gear (the
    /// sidebar's, or without one, the header's).
    func channelTitleBarMenu() -> some View {
        modifier(ChannelTitleBarMenu())
    }

    /// Empty space in the title bar with tabs in it (`tabs.placement =
    /// titleBar`), behind and between the tabs: it drags the window, a
    /// double-click zooms it, and right-clicking it offers **Show Channel
    /// Title Bar**. The tabs and buttons in front keep their own clicks and
    /// menus.
    func titleBarTabStripArea() -> some View {
        modifier(TitleBarTabStripArea())
    }
}

private struct ChannelTitleBarMenu: ViewModifier {
    @Environment(AppModel.self) private var app
    @Environment(UIState.self) private var uiState
    @Environment(\.tileContext) private var tileContext

    func body(content: Content) -> some View {
        content.contextMenu {
            // One of several tiles: its own items first, and its own
            // channel's link (not the active tile's).
            if tileContext.isTiled, let id = tileContext.id {
                // On iPad, with Side by Side, Stacked and Grid: there's
                // often no menu bar at hand there.
                TileMenuItems(tile: id, arrangements: !Platform.isMac)
                Divider()
                TileChannelLinkMenuItems(tile: id)
            } else {
                #if os(iOS)
                SelectedConversationMenuItems(part: .topRow)
                #else
                SelectedConversationMenuItems(part: .all)
                #endif
            }
            #if os(iOS)
            Group {
                if let bufferID = app.selectedBufferID {
                    Button("Find in Conversation…", systemImage: "text.magnifyingglass") { uiState.showConversationFind(bufferID: bufferID) }
                }
                Button("Go to Conversation…", systemImage: "magnifyingglass") { uiState.commandPalette = .buffers }
                Button("Commands…", systemImage: "command") { CommandField.open(.commands, uiState: uiState) }
                Button("Settings…", systemImage: "gearshape") { uiState.showsSettings = true }
                if !tileContext.isTiled, let buffer = app.selectedBuffer {
                    Divider()
                    Menu(buffer.name, systemImage: buffer.kind == .channel ? "number" : "bubble.left") {
                        SelectedConversationMenuItems(part: .rest)
                    }
                }
            }
            .menuIcons(.main)
            #endif
            if ChannelTitleBar.canHide(app.settings) {
                Divider()
                Button(ChannelTitleBar.hideTitle) {
                    ChannelTitleBar.hide(settings: app.settings, uiState: uiState)
                }
            }
        }
    }
}

/// The open conversation's menu, as the sidebar and the tabs have it,
/// worked out as the menu opens.
private struct SelectedConversationMenuItems: View {
    @Environment(AppModel.self) private var app
    let part: BufferContextMenuItems.Part

    var body: some View {
        if let buffer = app.selectedBuffer, let session = app.selectedSession {
            BufferContextMenuItems(buffer: buffer, session: session, isOpenConversation: true, part: part)
        }
    }
}

/// A tile's channel's Copy Link and Share…, from its header's menu.
private struct TileChannelLinkMenuItems: View {
    @Environment(AppModel.self) private var app
    let tile: TileID

    var body: some View {
        if let id = app.tileGroup?.layout.tile(tile)?.bufferID, let session = app.session(for: id.networkID),
           let buffer = session.buffer(id: id), buffer.kind == .channel {
            ChannelLinkMenuItems(buffer: buffer, session: session)
        }
    }
}

private struct TitleBarTabStripArea: ViewModifier {
    @Environment(AppModel.self) private var app
    @Environment(UIState.self) private var uiState

    func body(content: Content) -> some View {
        content
            .windowTitleBarArea()
            .contextMenu {
                Button(ChannelTitleBar.showTitle) {
                    ChannelTitleBar.show(settings: app.settings, uiState: uiState)
                }
            }
    }
}
