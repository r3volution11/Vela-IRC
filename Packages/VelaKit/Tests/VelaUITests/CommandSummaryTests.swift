// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import SwiftUI
import Testing
import VelaCore
import VelaFoundation
import VelaStore
import VelaTheme
@testable import VelaUI

/// The palette reaches everything, and every command says what it does:
/// summaries, the settings it sets, and the menus it matches.
@MainActor
@Suite("Command palette: everywhere")
struct CommandSummaryTests {
    private func catalog(_ app: AppModel, uiState: UIState = UIState()) -> (VelaCommandCatalog, URL) {
        let themes = FileManager.default.temporaryDirectory.appending(path: "VelaCommandSummaryTests-\(UUID().uuidString)")
        let catalog = VelaCommandCatalog(VelaCommandContext(
            app: app, themeStore: ThemeStore(userThemesDirectory: themes), uiState: uiState,
            openWindow: EnvironmentValues().openWindow,
            openSettings: EnvironmentValues().openSettings
        ))
        return (catalog, themes)
    }

    /// Every command the catalog builds, with a channel, a conversation
    /// and a network console selected in turn (each adds its own).
    private func everyCommand() -> [VelaCommand] {
        let app = AppModel.demo()
        let (catalog, themes) = catalog(app)
        defer { try? FileManager.default.removeItem(at: themes) }
        var commands = catalog.all
        let buffers = app.sessions.flatMap(\.allBuffers)
        for kind in [BufferKind.query, .server] {
            if let buffer = buffers.first(where: { $0.kind == kind }) {
                app.select(bufferID: buffer.id)
                commands += catalog.all
            }
        }
        var seen = Set<String>()
        return commands.filter { seen.insert($0.id).inserted }
    }

    // MARK: Summaries

    @Test func everyCommandSaysWhatItDoes() {
        let commands = everyCommand()
        #expect(commands.count > 150)
        for command in commands {
            guard let summary = command.summary else {
                Issue.record("\(command.id) (\(command.paletteTitle)) has no summary")
                continue
            }
            #expect(!summary.isEmpty, "\(command.id)")
            #expect(summary.count <= VelaCommand.summaryLimit, "\(command.id): \(summary.count) characters")
            #expect(!summary.hasSuffix("."), "\(command.id): no final period")
            #expect(summary.first?.isUppercase == true, "\(command.id): starts with a capital")
            #expect(summary != command.title, "\(command.id): says more than the title")
        }
    }

    @Test func voiceOverReadsTheNameThenTheSummary() throws {
        let command = VelaCommand(
            id: "view.toggleMemberList", category: .view, title: "Toggle Member List",
            summary: "Shows or hides the people in the channel"
        ) {}
        let items = PaletteSource.commandItems([command], history: [])
        let row = try #require(PaletteRanker.rows(for: items, query: "", list: .commands).first)
        #expect(CommandPaletteView.accessibilityLabel(for: row) == "View: Toggle Member List, Shows or hides the people in the channel")
    }

    // MARK: Search

    private var searchable: [VelaCommand] {
        [
            VelaCommand(id: "view.toggleMemberList", category: .view, title: "Toggle Member List", summary: "Shows or hides the people in the channel") {},
            VelaCommand(id: "people.find", category: .go, title: "People Finder", summary: "Finds someone") {},
            VelaCommand(id: "chat.toggleAvatars", category: .chat, title: "Toggle Avatars", summary: "Shows pictures or initials beside names") {},
        ]
    }

    @Test func summariesMatchFromAWordStartBelowNames() {
        let items = PaletteSource.commandItems(searchable, history: [])
        let rows = PaletteRanker.rows(for: items, query: "people", list: .commands)
        // The name match first, then the one found only in its summary.
        #expect(rows.map(\.id) == ["people.find", "view.toggleMemberList"])
        #expect(rows[1].labelMatches.isEmpty)
        // Across words, spaces ignored like the rest of the palette.
        #expect(PaletteRanker.rows(for: items, query: "or initials", list: .commands).map(\.id) == ["chat.toggleAvatars"])
        // Not from the middle of a word, and not for one or two letters.
        #expect(PaletteRanker.rows(for: items, query: "hannel", list: .commands).isEmpty)
        #expect(!FuzzySummary("Shows the people").contains(FuzzyMatcher.prepareQuery("sh")))
        #expect(FuzzySummary("Shows the people").contains(FuzzyMatcher.prepareQuery("sho")))
    }

    @Test func choicesStartOnTheOneInEffect() {
        let actions = PaletteActions(title: "Clock", items: [
            PaletteAction(id: "12h", title: "12-Hour", isChecked: false) {},
            PaletteAction(id: "24h", title: "24-Hour", isChecked: true) {},
        ], returnsFocusTo: .messageBox)
        let rows = PaletteRanker.rows(for: PaletteSource.actionItems(actions), query: "", list: .actions)
        #expect(PaletteRanker.initialSelection(in: rows, list: .actions, query: "") == 1)
    }

    @Test func summaryLinesFollowTheWidthAndTextSize() {
        #expect(PaletteMetrics.summaryLines(.large, isCompactWidth: false) == 1)
        #expect(PaletteMetrics.summaryLines(.large, isCompactWidth: true) == nil)
        #expect(PaletteMetrics.summaryLines(.accessibility2, isCompactWidth: true) == nil)
        #expect(PaletteMetrics.summaryLines(.accessibility2, isCompactWidth: false) == nil)
    }

    // MARK: Settings

    /// Every switch and choice is decided: a command of its own, left out
    /// on purpose, or offered with a summary.
    @Test func everySwitchAndChoiceIsInThePalette() {
        for descriptor in SettingsCatalog.all where SettingCommands.Kind(descriptor) != nil {
            let key = descriptor.key
            let decided = [
                SettingCommands.covered.contains(key),
                SettingCommands.excluded.contains(key),
                SettingCommands.summaries[key] != nil,
            ].filter { $0 }.count
            #expect(decided == 1, "\(key): covered, excluded or summarized, exactly once")
        }
        for key in SettingCommands.summaries.keys {
            #expect(SettingsCatalog.all.contains { $0.key == key }, "\(key) isn't a setting")
        }
    }

    @Test func aSwitchTurnsOnAndOff() throws {
        let settings = SettingsStore(fileURL: FileManager.default.temporaryDirectory.appending(path: "VelaSettingCommands-\(UUID().uuidString).json"))
        let key = try #require(SettingCommands.summaries.keys.first { key in
            guard let descriptor = SettingsCatalog.all.first(where: { $0.key == key }), case .toggle = SettingCommands.Kind(descriptor) else { return false }
            return SettingCommands.offers(key)
        })
        let command = try #require(VelaCommandCatalog.settingCommands(settings: settings, uiState: UIState()).first { $0.id == "setting.\(key)" })
        let before = command.isChecked ?? false
        command.perform()
        #expect(settings.value(forKey: key) == .bool(!before))
        #expect(command.summary == SettingCommands.summaries[key])
    }

    @Test func aChoiceListsItsValuesWithTheCurrentOneChecked() throws {
        let settings = SettingsStore(fileURL: FileManager.default.temporaryDirectory.appending(path: "VelaSettingCommands-\(UUID().uuidString).json"))
        let uiState = UIState()
        let descriptor = try #require(SettingsCatalog.all.first { descriptor in
            guard case .choice = SettingCommands.Kind(descriptor) else { return false }
            // Not one Vela decides until it's set, which ticks nothing yet.
            return SettingCommands.offers(descriptor.key) && !SettingCommands.decidesUntilSet(descriptor.key, settings: settings)
        })
        let command = try #require(VelaCommandCatalog.settingCommands(settings: settings, uiState: uiState).first { $0.id == "setting.\(descriptor.key)" })
        #expect(command.title.hasSuffix("…"))
        #expect(command.detail != nil, "the value in effect, beside the name")
        command.perform()
        guard case .actions(let actions) = uiState.commandPalette else {
            Issue.record("a choice opens its values")
            return
        }
        #expect(actions.items.filter { $0.isChecked == true }.count == 1)
        let other = try #require(actions.items.first { $0.isChecked == false })
        other.perform()
        #expect(settings.value(forKey: descriptor.key) != nil)
        #expect(settings.value(forKey: descriptor.key) != descriptor.defaultValue)
    }

    @Test func settingCommandsAreInThePaletteUnderTheirSettingsGroup() {
        let app = AppModel.demo()
        let (catalog, themes) = catalog(app)
        defer { try? FileManager.default.removeItem(at: themes) }
        let settings = catalog.all.filter { $0.id.hasPrefix("setting.") }
        #expect(!settings.isEmpty)
        let groups = Set(SettingsCategory.allCases.map(\.title))
        for command in settings {
            #expect(groups.contains(command.paletteCategory), "\(command.id): \(command.paletteCategory)")
        }
        // Not twice: a setting with a command of its own isn't repeated.
        #expect(!settings.contains { $0.id == "setting.chat.showTimestamps" })
    }

    @Test func choiceTitlesAreCapitalCase() {
        #expect(SettingCommands.Kind.titleCase("Mentions and highlight words") == "Mentions and Highlight Words")
        #expect(SettingCommands.Kind.titleCase("Up to 99+") == "Up to 99+")
        #expect(SettingCommands.Kind.titleCase("12-hour") == "12-hour")
    }

    // MARK: Menus

    /// What the menu bar shows, by the catalog member each menu item
    /// reads. `everyMenuItemIsListedHere` keeps this in step with the
    /// menu files.
    private func menuCommands(_ catalog: VelaCommandCatalog, app: AppModel) -> [String: [VelaCommand]] {
        var menus: [String: [VelaCommand]] = [
            "addNetwork": [catalog.addNetwork], "joinChannel": [catalog.joinChannel], "discover": [catalog.discover],
            "reopenClosed": [catalog.reopenClosed], "recentlyClosedCommands": catalog.recentlyClosedCommands,
            "showChatLogs": [catalog.showChatLogs], "searchSettings": [catalog.searchSettings],
            "closeTab": [catalog.closeTab(inMainWindow: true)], "closeWindow": [catalog.closeWindow],
            "searchMessages": [catalog.searchMessages],
            "findInConversation": [catalog.findInConversation], "findNext": [catalog.findNext], "findPrevious": [catalog.findPrevious],
            "emojiAndGIFs": [catalog.emojiAndGIFs], "typingCommand": TextCheckingToggle.allCases.map(catalog.typingCommand),
            "commandPalette": [catalog.commandPalette],
            "toggleSidebar": [catalog.toggleSidebar], "toggleMemberList": [catalog.toggleMemberList],
            "toggleChannelTitleBar": [catalog.toggleChannelTitleBar], "toggleActivityButton": [catalog.toggleActivityButton],
            "presetCommands": PresetAxis.allCases.flatMap(catalog.presetCommands(for:)),
            "tabsAtBottom": [catalog.tabsAtBottom], "toggleServerTabRow": [catalog.toggleServerTabRow],
            "joinPartModes": catalog.joinPartModes,
            "textBigger": [catalog.textBigger], "textSmaller": [catalog.textSmaller], "textActualSize": [catalog.textActualSize],
            "goToConversation": [catalog.goToConversation], "activity": [catalog.activity],
            "previousBuffer": [catalog.previousBuffer], "nextBuffer": [catalog.nextBuffer],
            "previousTab": [catalog.previousTab], "nextTab": [catalog.nextTab],
            "previousNetwork": [catalog.previousNetwork], "nextNetwork": [catalog.nextNetwork],
            "previousUnread": [catalog.previousUnread], "nextUnread": [catalog.nextUnread],
            "markAllAsRead": [catalog.markAllAsRead], "recap": [catalog.recap],
            "focusNavigation": [catalog.focusNavigation], "focusMessages": [catalog.focusMessages],
            "focusInput": [catalog.focusInput], "focusMembers": [catalog.focusMembers],
            "nextArea": [catalog.nextArea], "previousArea": [catalog.previousArea],
            "networkCommands": app.sessions.flatMap(catalog.networkCommands(for:)),
            "sortChannels": [catalog.sortChannels],
            "moveSelectedBuffer": [catalog.moveSelectedBuffer(forward: false), catalog.moveSelectedBuffer(forward: true)],
            "moveSelectedNetwork": [catalog.moveSelectedNetwork(forward: false), catalog.moveSelectedNetwork(forward: true)],
            "whatsNew": [catalog.whatsNew], "support": [catalog.support], "privacyPolicy": [catalog.privacyPolicy],
            "selectTheme": [catalog.selectTheme], "themeSwitchingCommands": catalog.themeSwitchingCommands,
            "highContrastCommands": catalog.highContrastCommands, "themeEditor": [catalog.themeEditor],
            "importTheme": [catalog.importTheme], "revealThemesFolder": [catalog.revealThemesFolder],
            "openSettingsJSON": [catalog.openSettingsJSON],
            "splitRight": [catalog.splitRight], "splitDown": [catalog.splitDown], "closeTile": [catalog.closeTile],
            // An iPhone's one Split, in place of Split Right and Split Down.
            "split": TilingFeature.tilesFollowShape ? [catalog.split] : [],
            "previousTile": [catalog.previousTile], "nextTile": [catalog.nextTile],
            "arrangeTiles": TileArrangement.allCases.map(catalog.arrangeTiles),
            "tileTabStack": [catalog.tileTabStack], "untile": [catalog.untile], "showTiles": [catalog.showTiles],
        ]
        #if DEBUG
        menus["developer"] = catalog.developerCommands
        #endif
        return menus
    }

    /// Commands only a menu shows, each with why.
    private let menuOnly: Set<String> = [
        // The palette is already open.
        "view.commandPalette",
        // The palette names what closing does: Leave, Hide, Remove or
        // Close the selected channel or conversation.
        "file.closeTab",
        // It would close the window the palette is in.
        "file.closeWindow",
        // Only while finding, from the find bar's own keys and buttons.
        "chat.findNext", "chat.findPrevious",
        // One palette switch for both, Use Smart Quotes and Dashes.
        "input.toggleSmartQuotes", "input.toggleSmartDashes",
    ]

    @Test func everyMenuCommandIsInThePalette() {
        let app = AppModel.demo()
        let (catalog, themes) = catalog(app)
        defer { try? FileManager.default.removeItem(at: themes) }
        let palette = Set(catalog.all.filter(\.showsInPalette).map(\.id))
        for (member, commands) in menuCommands(catalog, app: app) {
            for command in commands where !menuOnly.contains(command.id) {
                #expect(palette.contains(command.id), "\(member): \(command.id) (\(command.resolvedMenuTitle)) is in a menu but not the palette")
            }
        }
    }

    /// Every catalog member a menu file reads is in `menuCommands`, so a
    /// new menu item can't skip the comparison.
    @Test func everyMenuItemIsListedHere() throws {
        let sources = URL(filePath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "Sources/VelaUI")
        let files = ["Commands/VelaCommands.swift", "Commands/ThemeCommands.swift", "Commands/TypingCommands.swift", "DevTools/DeveloperCommands.swift"]
        let app = AppModel.demo()
        let (catalog, themes) = catalog(app)
        defer { try? FileManager.default.removeItem(at: themes) }
        var listed = Set(menuCommands(catalog, app: app).keys)
        listed.formUnion(["context", "append", "developerCommands"])
        let developer = ["inspectElement", "layoutOutlines", "performanceHUD", "removeSimulator"]
        let pattern = /commands\.([a-zA-Z]+)/
        for file in files {
            let text = try String(contentsOf: sources.appending(path: file), encoding: .utf8)
            for match in text.matches(of: pattern) {
                let member = String(match.1)
                if file.hasPrefix("DevTools"), developer.contains(member) || member.hasPrefix("simulate") { continue }
                #expect(listed.contains(member), "\(file) shows commands.\(member) in a menu: add it to menuCommands")
            }
        }
    }
}

/// File → Close Tab (⌘W) on the Mac: dimmed with nothing to close, as its
/// menus are, and Close in any other window, such as Settings. (iPhone and
/// iPad keep it on, so iPadOS's Close Window never takes ⌘W, and close
/// Settings with it: `KeyboardActionsTests` in the iOS UI tests checks
/// that.)
@MainActor
@Suite("Close Tab")
struct CloseTabCommandTests {
    @Test func theMacDimsItWithNothingToClose() throws {
        let app = AppModel.demo()
        let themes = FileManager.default.temporaryDirectory.appending(path: "VelaCloseTabTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: themes) }
        let catalog = VelaCommandCatalog(VelaCommandContext(
            app: app, themeStore: ThemeStore(userThemesDirectory: themes), uiState: UIState(),
            openWindow: EnvironmentValues().openWindow,
            openSettings: EnvironmentValues().openSettings
        ))
        #expect(!VelaCommandCatalog.closeTabAlwaysEnabled)
        let buffers = app.sessions.flatMap(\.allBuffers)
        let console = try #require(buffers.first { $0.kind == .server })
        app.select(bufferID: console.id)
        #expect(!catalog.closeTab(inMainWindow: true).isEnabled, "a console has no ×")
        let query = try #require(buffers.first { $0.kind == .query })
        app.select(bufferID: query.id)
        let close = catalog.closeTab(inMainWindow: true)
        #expect(close.isEnabled)
        #expect(close.resolvedMenuTitle == "Close Conversation")
    }

    @Test func theMacClosesAnyOtherWindowInFront() throws {
        let app = AppModel.demo()
        let themes = FileManager.default.temporaryDirectory.appending(path: "VelaCloseTabTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: themes) }
        let catalog = VelaCommandCatalog(VelaCommandContext(
            app: app, themeStore: ThemeStore(userThemesDirectory: themes), uiState: UIState(),
            openWindow: EnvironmentValues().openWindow,
            openSettings: EnvironmentValues().openSettings
        ))
        let close = catalog.closeTab(inMainWindow: false)
        #expect(close.id == "file.close")
        #expect(close.resolvedMenuTitle == "Close")
        #expect(close.isEnabled)
    }

    /// With the image viewer open (iPhone and iPad), the item says Close
    /// Image, and keeps the rest: ⌘W, the same command, and what it does
    /// once the viewer is gone. Closed, it's the tab's action again.
    @Test func itSaysCloseImageWithTheViewerOpen() throws {
        let app = AppModel.demo()
        let themes = FileManager.default.temporaryDirectory.appending(path: "VelaCloseTabTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: themes) }
        let catalog = VelaCommandCatalog(VelaCommandContext(
            app: app, themeStore: ThemeStore(userThemesDirectory: themes), uiState: UIState(),
            openWindow: EnvironmentValues().openWindow,
            openSettings: EnvironmentValues().openSettings
        ))
        let query = try #require(app.sessions.flatMap(\.allBuffers).first { $0.kind == .query })
        app.select(bufferID: query.id)
        let tab = catalog.closeTab(inMainWindow: true)
        let viewer = VelaCommandCatalog.closeTab(tab, withTheViewerOpen: true)
        #expect(viewer.resolvedMenuTitle == "Close Image")
        #expect(viewer.id == tab.id)
        #expect(viewer.shortcut == tab.shortcut)
        #expect(viewer.isEnabled == tab.isEnabled)
        #expect(VelaCommandCatalog.closeTab(tab, withTheViewerOpen: false).resolvedMenuTitle == "Close Conversation")
    }
}
