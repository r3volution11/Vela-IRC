// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import SwiftUI
import Testing
import VelaCore
import VelaTheme
@testable import VelaUI

/// Which of the menu's commands act on the conversation, so that on
/// iPhone and iPad they wait while a sheet is over it
/// (`VelaCommand.actsOnTheConversation`, `MenuInvocation`). The iOS side
/// is in `Vela-iOSUITests/SheetCommandsTests.swift`.
@MainActor
@Suite("Commands for the conversation")
struct CommandsBehindSheetsTests {
    private func catalog() -> (VelaCommandCatalog, URL) {
        let themes = FileManager.default.temporaryDirectory.appending(path: "VelaCommandsBehindSheets-\(UUID().uuidString)")
        let catalog = VelaCommandCatalog(VelaCommandContext(
            app: .demo(), themeStore: ThemeStore(userThemesDirectory: themes), uiState: UIState(),
            openWindow: EnvironmentValues().openWindow,
            openSettings: EnvironmentValues().openSettings
        ))
        return (catalog, themes)
    }

    @Test func goAndThePaletteActOnTheConversation() {
        let (catalog, themes) = catalog()
        defer { try? FileManager.default.removeItem(at: themes) }
        let commands = [
            catalog.goToConversation, catalog.commandPalette, catalog.searchMessages, catalog.activity,
            catalog.previousTab, catalog.nextTab, catalog.previousBuffer, catalog.nextBuffer,
            catalog.previousNetwork, catalog.nextNetwork, catalog.previousUnread, catalog.nextUnread,
            catalog.focusNavigation, catalog.focusMessages, catalog.focusInput, catalog.focusMembers,
            catalog.nextArea, catalog.previousArea, catalog.emojiAndGIFs, catalog.reopenClosed,
            catalog.split, catalog.closeTile, catalog.nextTile,
        ]
        for command in commands {
            #expect(command.actsOnTheConversation, "\(command.id)")
        }
    }

    /// What has a place of its own, or changes Vela rather than the
    /// conversation, works while a sheet is open: the Theme menu, text
    /// size, Settings, a Recap, Add Network, What's New. File → Close Tab
    /// has its own answer under a sheet (`closeTab(inMainWindow:)`).
    @Test func theRestDoesNot() {
        let (catalog, themes) = catalog()
        defer { try? FileManager.default.removeItem(at: themes) }
        let commands = [
            catalog.selectTheme, catalog.textBigger, catalog.textSmaller, catalog.textActualSize,
            catalog.addNetwork, catalog.joinChannel, catalog.whatsNew, catalog.searchSettings,
            catalog.toggleSidebar, catalog.toggleMemberList, catalog.recap,
            catalog.closeTab(inMainWindow: true), catalog.closeTab(inMainWindow: false),
        ]
        for command in commands {
            #expect(!command.actsOnTheConversation, "\(command.id)")
        }
    }
}
