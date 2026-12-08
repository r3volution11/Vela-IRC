// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import SwiftUI
import Testing
import VelaCore
import VelaTheme
@testable import VelaUI

/// The keyboard on iPhone and iPad, as far as the Mac can check it: the
/// keys as UIKit sends them, and the compact layout's panels, which the
/// menus' Toggle Sidebar and Toggle Member List, ⌥⌘1, ⌥⌘4 and F6 show and
/// put away. The views themselves are checked by the iOS UI tests
/// (PadFocusTests, CompactPanelTests).
@MainActor
@Suite("Keyboard on iPhone and iPad")
struct MobileKeyboardTests {
    // MARK: Keys

    private func key(_ usage: Int, _ characters: String, _ modifiers: NavigationModifiers = []) -> NavigationKey? {
        NavigationKey(hidUsage: usage, modifiers: modifiers, characters: characters)
    }

    @Test func keysAsUIKitSendsThem() {
        #expect(key(0x52, "UIKeyInputUpArrow") == .up)
        #expect(key(0x51, "UIKeyInputDownArrow") == .down)
        #expect(key(0x50, "UIKeyInputLeftArrow") == .left)
        #expect(key(0x4F, "UIKeyInputRightArrow") == .right)
        #expect(key(0x4A, "UIKeyInputHome") == .home)
        #expect(key(0x4D, "UIKeyInputEnd") == .end)
        #expect(key(0x4B, "UIKeyInputPageUp") == .pageUp)
        #expect(key(0x4E, "UIKeyInputPageDown") == .pageDown)
        #expect(key(0x28, "\r") == .return)
        #expect(key(0x58, "\r") == .return)
        #expect(key(0x29, "UIKeyInputEscape") == .escape)
        #expect(key(0x2C, " ") == .space)
        // The context-menu key, and ⇧F10 (F10 alone is nothing here).
        #expect(key(0x65, "") == .menu)
        #expect(key(0x43, "UIKeyInputF10", .shift) == .menu)
        #expect(key(0x43, "UIKeyInputF10") == nil)
    }

    @Test func lettersAreTextAndShortcutsGoOn() {
        #expect(key(0x04, "a") == .text("a"))
        #expect(key(0x04, "A", .shift) == .text("A"))
        // ⌘, ⌃ and ⌥ go on to the menus, with letters and arrows alike.
        #expect(key(0x04, "a", .command) == nil)
        #expect(key(0x04, "a", .control) == nil)
        #expect(key(0x52, "UIKeyInputUpArrow", .option) == nil)
        #expect(key(0x52, "UIKeyInputUpArrow", .shift) == nil)
        // Tab and Delete aren't the areas'.
        #expect(key(0x2B, "\t") == nil)
        #expect(key(0x2A, "\u{8}") == nil)
    }

    /// ⌘., which iPadOS takes as Esc, comes as the "." key typing UIKit's
    /// name for Esc; other keys with no character type their names too,
    /// which aren't text to filter or type-select with.
    @Test func keysThatTypeTheirNames() {
        #expect(key(0x37, "UIKeyInputEscape") == .escape)
        #expect(key(0x3F, "UIKeyInputF6") == nil)
        #expect(key(0x3F, "UIKeyInputF6", .shift) == nil)
    }

    // MARK: The messages' keys

    private func messageKey(
        _ usage: Int, _ characters: String, _ modifiers: NavigationModifiers = [], ignoring: String? = nil
    ) -> MessageKeyCommand? {
        MessageKeyCommand.command(
            hidUsage: usage, modifiers: modifiers, characters: characters,
            charactersIgnoringModifiers: ignoring ?? characters
        )
    }

    /// The messages' keys (⌥⌘2) as UIKit sends them.
    @Test func messageKeysAsUIKitSendsThem() {
        #expect(messageKey(0x52, "UIKeyInputUpArrow") == .previous)
        #expect(messageKey(0x51, "UIKeyInputDownArrow") == .next)
        #expect(messageKey(0x4B, "UIKeyInputPageUp") == .pageUp)
        #expect(messageKey(0x4E, "UIKeyInputPageDown") == .pageDown)
        #expect(messageKey(0x4A, "UIKeyInputHome") == .first)
        #expect(messageKey(0x4D, "UIKeyInputEnd") == .last)
        #expect(messageKey(0x28, "\r") == .activate)
        #expect(messageKey(0x58, "\r") == .activate)
        #expect(messageKey(0x2C, " ") == .showMenu)
        #expect(messageKey(0x65, "") == .showMenu)
        #expect(messageKey(0x43, "UIKeyInputF10", .shift) == .showMenu)
        #expect(messageKey(0x29, "UIKeyInputEscape") == .leave)
        #expect(messageKey(0x15, "r") == .reply)
        #expect(messageKey(0x08, "e") == .react)
        #expect(messageKey(0x06, "c") == .copy)
        #expect(messageKey(0x06, "c", .command) == .copy)
        #expect(messageKey(0x18, "u") == .userMenu)
        #expect(messageKey(0x17, "t") == .translate)
        // Other characters go to the message box; shortcuts and the keys
        // that move the caret aren't the messages'.
        #expect(messageKey(0x1B, "x") == .type)
        #expect(messageKey(0x15, "R", .shift) == .type)
        #expect(messageKey(0x2B, "\t") == nil)
        #expect(messageKey(0x2A, "\u{8}") == nil)
        #expect(messageKey(0x50, "UIKeyInputLeftArrow") == nil)
        #expect(messageKey(0x52, "UIKeyInputUpArrow", .option) == nil)
        #expect(messageKey(0x1F, "2", [.option, .command]) == nil)
        #expect(messageKey(0x15, "r", .control) == nil)
        #expect(messageKey(0x29, "UIKeyInputEscape", .shift) == nil)
    }

    /// ⌘., which iPadOS takes as Esc, comes as the "." key typing UIKit's
    /// name for Esc: in the messages it's Esc (back to the message box),
    /// where it used to be typed there as "UIKeyInputEscape". Keys with no
    /// character of their own type their names too: nothing to type.
    @Test func messagesTakeCommandPeriodAsEscape() {
        #expect(messageKey(0x37, "UIKeyInputEscape") == .leave)
        #expect(messageKey(0x37, "UIKeyInputEscape", .command, ignoring: ".") == .leave)
        #expect(messageKey(0x3F, "UIKeyInputF6") == nil)
        #expect(messageKey(0x3F, "UIKeyInputF6", .shift) == nil)
        #expect(messageKey(0x45, "UIKeyInputF12") == nil)
        // A "." is still typed.
        #expect(messageKey(0x37, ".") == .type)
    }

    // MARK: Compact panels

    @Test func thePanelForEachArea() {
        #expect(CompactPanels.panel(focusing: .navigation, current: nil, hasSidebarPanel: true, isChannel: true) == .sidebar)
        #expect(CompactPanels.panel(focusing: .members, current: .sidebar, hasSidebarPanel: true, isChannel: true) == .members)
        // The messages and the message box are under the panels.
        #expect(CompactPanels.panel(focusing: .messages, current: .members, hasSidebarPanel: true, isChannel: true) == nil)
        #expect(CompactPanels.panel(focusing: .messageBox, current: .sidebar, hasSidebarPanel: true, isChannel: true) == nil)
        // With tabs there's no sidebar to show: they're in the conversation.
        #expect(CompactPanels.panel(focusing: .navigation, current: .members, hasSidebarPanel: false, isChannel: true) == nil)
        // A conversation or a console has no members: nothing changes.
        #expect(CompactPanels.panel(focusing: .members, current: nil, hasSidebarPanel: true, isChannel: false) == nil)
        #expect(CompactPanels.panel(focusing: .members, current: .sidebar, hasSidebarPanel: true, isChannel: false) == .sidebar)

        #expect(CompactPanels.toggled(nil, .sidebar) == .sidebar)
        #expect(CompactPanels.toggled(.sidebar, .sidebar) == nil)
        #expect(CompactPanels.toggled(.members, .sidebar) == .sidebar)
        #expect(CompactPanels.area(of: .sidebar) == .navigation)
        #expect(CompactPanels.area(of: .members) == .members)
    }

    @Test func theKeyboardGoingElsewherePutsAPanelAway() {
        let state = UIState()
        state.isCompactLayout = true
        state.compactPanel = .sidebar
        state.focus(.navigation)
        #expect(state.compactPanel == .sidebar, "the panel the keyboard goes into stays")
        state.focus(.messages)
        #expect(state.compactPanel == nil, "the messages it covered")
        #expect(state.focusRequest?.area == .messages)
        state.compactPanel = .members
        state.focus(.navigation)
        #expect(state.compactPanel == nil, "the sidebar's shows instead (MobileRootView)")
        state.compactPanel = .members
        state.focus(.messageBox)
        #expect(state.compactPanel == nil)

        // The Mac's window, and iPad's with room: no panels to put away.
        let wide = UIState()
        wide.compactPanel = .members
        wide.focus(.messages)
        #expect(wide.compactPanel == .members)
    }

    @Test func showingTheSidebarsPanelStartsOnTheConversationsNetwork() {
        let state = UIState()
        let network = UUID()
        state.railNetwork = UUID()
        state.toggleCompactPanel(.sidebar, selectedNetwork: network)
        #expect(state.compactPanel == .sidebar)
        #expect(state.railNetwork == network)
        state.toggleCompactPanel(.sidebar, selectedNetwork: network)
        #expect(state.compactPanel == nil)
        state.toggleCompactPanel(.members, selectedNetwork: network)
        #expect(state.compactPanel == .members)
    }

    // MARK: The menus' commands

    private func catalog(_ app: AppModel, _ uiState: UIState, themes: URL) -> VelaCommandCatalog {
        VelaCommandCatalog(VelaCommandContext(
            app: app, themeStore: ThemeStore(userThemesDirectory: themes), uiState: uiState,
            openWindow: EnvironmentValues().openWindow,
            openSettings: EnvironmentValues().openSettings
        ))
    }

    /// ⇧⌘M and ⌃⌘S on iPhone: the panels, with the keyboard in them, and
    /// back to the message box; the synced settings stay as they were.
    @Test func toggleCommandsShowThePanelsInACompactLayout() async throws {
        let app = AppModel.demo()
        await app.ready()
        let themes = FileManager.default.temporaryDirectory.appending(path: "VelaMobileKeyboard-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: themes) }
        let channel = try #require(app.selectedBuffer)
        try #require(channel.kind == .channel)
        app.settings[.navigationStyle] = .sidebar
        app.settings[.memberListVisible] = false
        app.settings[.sidebarCollapsed] = false
        let uiState = UIState()
        uiState.isCompactLayout = true

        var members = catalog(app, uiState, themes: themes).toggleMemberList
        #expect(members.menuTitle == "Show Member List")
        #expect(members.isEnabled)
        members.perform()
        #expect(uiState.compactPanel == .members)
        #expect(uiState.focusRequest?.area == .members, "the keyboard goes into the panel")
        #expect(app.settings[.memberListVisible] == false, "the setting is the wide layouts'")

        members = catalog(app, uiState, themes: themes).toggleMemberList
        #expect(members.menuTitle == "Hide Member List")
        let token = uiState.focusInputToken
        members.perform()
        #expect(uiState.compactPanel == nil)
        #expect(uiState.focusInputToken == token &+ 1, "back to the message box")

        let sidebar = catalog(app, uiState, themes: themes).toggleSidebar
        #expect(sidebar.menuTitle == "Show Sidebar")
        sidebar.perform()
        #expect(uiState.compactPanel == .sidebar)
        #expect(uiState.railNetwork == channel.id.networkID)
        #expect(uiState.focusRequest?.area == .navigation)
        #expect(app.settings[.sidebarCollapsed] == false)

        // ⌥⌘4 shows the members' panel without the setting.
        catalog(app, uiState, themes: themes).focusMembers.perform()
        #expect(uiState.compactPanel == nil, "the sidebar's goes for the members' (MobileRootView shows it)")
        #expect(uiState.focusRequest?.area == .members)
        #expect(app.settings[.memberListVisible] == false)

        // The wide layouts' commands are as they were.
        uiState.isCompactLayout = false
        let wide = catalog(app, uiState, themes: themes)
        #expect(wide.toggleSidebar.menuTitle == "Collapse Sidebar")
        wide.toggleMemberList.perform()
        #expect(app.settings[.memberListVisible] == true)
    }

    /// F6 counts the members' panel in a compact layout, as ⌥⌘4 does,
    /// whatever the wide layouts' setting.
    @Test func f6GoesToTheMembersPanel() async throws {
        let app = AppModel.demo()
        await app.ready()
        try #require(app.selectedBuffer?.kind == .channel)
        app.settings[.memberListVisible] = false
        let uiState = UIState()
        uiState.setFocused(.messageBox, true)

        VelaCommandCatalog.focusAdjacentArea(forward: true, app: app, uiState: uiState, settings: app.settings)
        #expect(uiState.focusRequest?.area == .navigation, "wide, with the member list hidden: round to the sidebar")

        uiState.isCompactLayout = true
        VelaCommandCatalog.focusAdjacentArea(forward: true, app: app, uiState: uiState, settings: app.settings)
        #expect(uiState.focusRequest?.area == .members)
    }
}
