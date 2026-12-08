// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI
import VelaCore
import VelaStore

extension VelaCommandCatalog {
    /// iCloud sync in the palette: "iCloud: Sync with iCloud" (on or off),
    /// "iCloud: Sync Now" while it's on, and "iCloud: Show Sync Settings".
    /// Left out of a build without Vela's iCloud container.
    var syncCommands: [VelaCommand] {
        guard let sync = context.app.cloudSync else { return [] }
        let uiState = context.uiState
        let openSettings = context.openSettings
        return Self.syncCommands(
            settings: context.app.settings,
            isAvailable: sync.isAvailable != false && sync.state != .notInThisBuild,
            syncNow: { sync.syncNow() },
            showSettings: {
                uiState.settingsEditor.requestedPane = .sync
                openSettings()
            }
        )
    }

    /// Static so tests can build them from a bare settings store.
    static func syncCommands(
        settings: SettingsStore,
        isAvailable: Bool,
        syncNow: @escaping () -> Void,
        showSettings: @escaping () -> Void
    ) -> [VelaCommand] {
        guard isAvailable else { return [] }
        let isOn = settings[.syncEnabled]
        var commands = [
            VelaCommand(
                id: "icloud.toggleSync", category: .iCloud, title: "Sync with iCloud",
                summary: "Shares your networks, passwords and settings across your devices",
                keywords: ["icloud", "sync", "devices", "iphone", "ipad", "mac", "share", "backup", "toggle"],
                isChecked: isOn
            ) { settings[.syncEnabled] = !isOn },
        ]
        if isOn {
            commands.append(VelaCommand(
                id: "icloud.syncNow", category: .iCloud, title: "Sync Now",
                summary: "Sends and fetches changes from iCloud right away",
                keywords: ["icloud", "sync", "refresh", "update", "upload", "download"]
            ) { syncNow() })
        }
        commands.append(VelaCommand(
            id: "icloud.settings", category: .iCloud, title: "Show Sync Settings",
            summary: "Shows what syncs and whether it's up to date",
            keywords: ["icloud", "sync", "settings", "what syncs", "devices", "preferences"]
        ) { showSettings() })
        return commands
    }
}
