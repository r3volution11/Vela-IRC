// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing
@testable import VelaStore

/// Vela Night is the default from 2.0; people upgrading keep their look.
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

    @Test func aNewInstallStartsOnVelaNightWhateverTheSystem() throws {
        let settings = try settings()
        let record = LaunchRecord.inMemory()
        #expect(!ThemeDefaultsMigration.run(settings: settings, isExistingInstall: false, record: record, version: "2.0"))
        #expect(settings[.appearanceTheme] == "Vela Night")
        #expect(settings[.appearanceFollowSystem] == false)
    }

    @Test func anUpgraderKeepsWhatTheyHad() throws {
        let settings = try settings("{\n  // Mine\n  \"chat.fontSize\": 15\n}\n")
        let record = LaunchRecord.inMemory()
        #expect(ThemeDefaultsMigration.run(settings: settings, isExistingInstall: true, record: record, version: "2.0"))
        #expect(settings[.appearanceTheme] == "Palenight")
        #expect(settings[.appearancePreferredDarkTheme] == "Palenight")
        #expect(settings[.appearancePreferredLightTheme] == "Lighter")
        #expect(settings[.appearanceFollowSystem] == true)
        #expect(settings.fileText().contains("// Mine"))
        // Once.
        settings[.appearanceTheme] = "Nord"
        #expect(!ThemeDefaultsMigration.run(settings: settings, isExistingInstall: true, record: record, version: "2.0"))
        #expect(settings[.appearanceTheme] == "Nord")
    }

    @Test func whatAnUpgraderChoseIsLeftAlone() throws {
        let settings = try settings("{\n  \"appearance.theme\": \"Dracula\",\n  \"appearance.followSystem\": false\n}\n")
        ThemeDefaultsMigration.run(settings: settings, isExistingInstall: true, record: LaunchRecord.inMemory(), version: "2.0")
        #expect(settings[.appearanceTheme] == "Dracula")
        #expect(settings[.appearanceFollowSystem] == false)
        #expect(settings[.appearancePreferredDarkTheme] == "Palenight", "unset, so it keeps the old default")
    }
}
