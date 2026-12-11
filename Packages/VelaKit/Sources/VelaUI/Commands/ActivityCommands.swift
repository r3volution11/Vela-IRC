// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI
import VelaCore
import VelaStore

extension VelaCommandCatalog {
    /// Go → Activity (⇧⌘A): opens the Activity list, or closes it. It's the
    /// bell's popover, or a panel at the top of the window while the bell
    /// is hidden. Brings the main window forward, as the palette does.
    var activity: VelaCommand {
        let openWindow = context.openWindow
        return Self.activity(uiState: context.uiState) { openWindow(id: WindowID.main) }
    }

    /// Static, bringing the window forward through `bringForward`, so tests
    /// can build it.
    static func activity(uiState: UIState, bringForward: @escaping () -> Void) -> VelaCommand {
        VelaCommand(
            id: "go.activity", category: .go, title: "Activity",
            summary: "Opens or closes your list of mentions, highlight words and replies",
            shortcut: Shortcuts.activity,
            keywords: [
                "mentions", "highlights", "highlight words", "replies", "notifications", "bell", "inbox", "pings",
                "who mentioned me",
            ]
        ) {
            toggleActivity(uiState: uiState, bringForward: bringForward)
        }
    }

    static func toggleActivity(uiState: UIState, bringForward: () -> Void) {
        if uiState.isActivityShown {
            uiState.isActivityShown = false
            return
        }
        uiState.commandPalette = nil
        uiState.messageSearch = nil
        uiState.activityWantsKeyboard = true
        uiState.isActivityShown = true
        bringForward()
    }

    /// View → Show Activity Button (`activity.showButton`).
    var toggleActivityButton: VelaCommand { Self.toggleActivityButton(context.app.settings) }

    /// Static so tests can build it from a bare settings store.
    static func toggleActivityButton(_ settings: SettingsStore) -> VelaCommand {
        let isOn = settings[.activityShowButton]
        return VelaCommand(
            id: "view.toggleActivityButton", category: .view, title: "Show Activity Button",
            summary: "Shows or hides the Activity bell and its count of mentions",
            keywords: ["bell", "mentions", "highlights", "notifications", "badge", "toolbar", "hide", "toggle"],
            isChecked: isOn
        ) { settings[.activityShowButton] = !isOn }
    }

    /// The palette's Mark All Activity as Read and Clear Activity.
    var activityCommands: [VelaCommand] { Self.activityCommands(app: context.app) }

    static func activityCommands(app: AppModel) -> [VelaCommand] {
        let store = app.activity
        return [
            VelaCommand(
                id: "activity.markAllRead", category: .notifications, title: "Mark All Activity as Read",
                summary: "Clears the Activity count but keeps everything in the list",
                keywords: ["mentions", "highlights", "replies", "notifications", "bell", "clear badge", "unread"],
                isEnabled: store.unreadCount > 0
            ) { store.markAllRead() },
            VelaCommand(
                id: "activity.clear", category: .notifications, title: "Clear Activity",
                summary: "Empties the Activity list; your messages stay where they are",
                keywords: ["mentions", "highlights", "replies", "notifications", "bell", "remove", "delete", "empty"],
                isEnabled: !store.entries.isEmpty
            ) { app.clearActivity() },
        ]
    }
}
