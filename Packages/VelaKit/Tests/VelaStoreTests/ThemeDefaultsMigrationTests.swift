// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing
import VelaFoundation
@testable import VelaStore

/// Vela Night is the default from 2.0; people upgrading keep their look,
/// and their old theme settings move to the new keys.
@MainActor
@Suite("Theme defaults in 2.0")
struct ThemeDefaultsMigrationTests {
    private func settings(_ text: String? = nil) throws -> SettingsStore {
        let folder = FileManager.default.temporaryDirectory.appending(path: "VelaThemeDefaults-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appending(path: "settings.json")
        if let text { try text.write(to: url, atomically: true, encoding: .utf8) }
        return SettingsStore(fileURL: url, watchForChanges: false)
    }

    /// As the app starts: the settings migration, then the defaults.
    @discardableResult
    private func launch(_ settings: SettingsStore, existing: Bool, record: LaunchRecord = .inMemory()) -> Bool {
        settings.applyMigrations()
        return ThemeDefaultsMigration.run(settings: settings, isExistingInstall: existing, record: record, version: "2.0")
    }

    @Test func aNewInstallStartsOnVelaNightWhateverTheSystem() throws {
        let settings = try settings()
        #expect(!launch(settings, existing: false))
        #expect(settings[.appearanceTheme] == "Vela Night")
        #expect(settings[.appearanceSwitching] == .fixed)
        #expect(settings[.appearanceDayTheme] == "Vela Day", "ready if they pick a way to switch")
        #expect(settings[.appearanceNightTheme] == "Vela Night")
    }

    @Test func anUpgraderOnTheOldDefaultsKeepsWhatTheySaw() throws {
        let settings = try settings("{\n  // Mine\n  \"chat.fontSize\": 15\n}\n")
        let record = LaunchRecord.inMemory()
        #expect(launch(settings, existing: true, record: record))
        #expect(settings[.appearanceTheme] == "Palenight")
        #expect(settings[.appearanceNightTheme] == "Palenight")
        #expect(settings[.appearanceDayTheme] == "Lighter")
        #expect(settings[.appearanceSwitching] == .system)
        #expect(settings.fileText().contains("// Mine"))
        // Once.
        settings[.appearanceTheme] = "Nord"
        #expect(!ThemeDefaultsMigration.run(settings: settings, isExistingInstall: true, record: record, version: "2.0"))
        #expect(settings[.appearanceTheme] == "Nord")
    }

    @Test func anUpgraderWhoTurnedOffFollowingKeepsOneTheme() throws {
        let settings = try settings("{\n  \"appearance.theme\": \"Dracula\",\n  \"appearance.followSystem\": false\n}\n")
        launch(settings, existing: true)
        #expect(settings[.appearanceTheme] == "Dracula")
        #expect(settings[.appearanceSwitching] == .fixed, "their choice, though it's the new default")
        #expect(settings[.appearanceNightTheme] == "Palenight", "unset, so it keeps the old default")
        #expect(settings.value(forKey: "appearance.followSystem") == nil)
    }

    @Test func oldDayAndNightThemesMoveToTheNewKeys() throws {
        let settings = try settings("""
        {
          "appearance.followSystem": true,
          "appearance.preferredDarkTheme": "Nord",
          "appearance.preferredLightTheme": "Solarized Light"
        }
        """)
        launch(settings, existing: true)
        #expect(settings[.appearanceSwitching] == .system)
        #expect(settings[.appearanceNightTheme] == "Nord")
        #expect(settings[.appearanceDayTheme] == "Solarized Light")
        #expect(settings[.appearanceTheme] == "Palenight", "unset, so it keeps the old default")
        for key in ["appearance.followSystem", "appearance.preferredDarkTheme", "appearance.preferredLightTheme"] {
            #expect(settings.value(forKey: key) == nil, "\(key) is gone")
        }
    }

    @Test func theRenameKeepsNewKeysAndIsIdempotent() {
        var values: [String: JSONValue] = [
            "appearance.followSystem": false,
            "appearance.preferredDarkTheme": "Nord",
            "appearance.nightTheme": "Vela Midnight",
        ]
        SettingsMigration.Rule.themeSwitchingKeys.apply(to: &values)
        #expect(values == ["appearance.switching": "fixed", "appearance.nightTheme": "Vela Midnight"])
        let once = values
        SettingsMigration.Rule.themeSwitchingKeys.apply(to: &values)
        #expect(values == once)
    }
}
