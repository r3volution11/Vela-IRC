// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing
import VelaFoundation
@testable import VelaStore

@Suite("Celebrate holidays setting")
struct CelebrateHolidaysSettingTests {
    let key = SettingKey.appearanceCelebrateHolidays

    @Test func isOnByDefault() {
        #expect(key.key == "appearance.celebrateHolidays")
        #expect(key.defaultValue == true)
        #expect(key.value(from: nil) == true)
        #expect(key.value(from: .bool(false)) == false)
        // A wrong value falls back to the default.
        #expect(key.value(from: .string("no")) == true)
    }

    @Test func isDocumentedUnderAppearance() throws {
        let descriptor = try #require(SettingsCatalog.descriptor(forKey: "appearance.celebrateHolidays"))
        #expect(descriptor.defaultValue == .bool(true))
        #expect(descriptor.settingsCategory == .appearance)
        #expect(descriptor.settingsCategory?.paneID == "appearance")
        #expect(descriptor.title == "Appearance: Celebrate Holidays")
        #expect(descriptor.summary.contains("December"))
        #expect(descriptor.summary.contains("on this device"))
        #expect(SettingsCatalog.defaultSettingsDocument().contains("\"appearance.celebrateHolidays\": true"))
    }

    @Test func syncsWithTheThemes() {
        #expect(SyncGroup.group(forKey: "appearance.celebrateHolidays") == .themes)
    }

    @MainActor
    @Test func readsAndWritesThroughTheStore() throws {
        let directory = try TemporaryDirectory()
        defer { directory.cleanup() }
        let store = SettingsStore(fileURL: directory.file("settings.json"), watchForChanges: false)
        #expect(store[.appearanceCelebrateHolidays])
        #expect(!store.isSet(.appearanceCelebrateHolidays))
        store[.appearanceCelebrateHolidays] = false
        #expect(store.value(forKey: "appearance.celebrateHolidays") == .bool(false))
        store.reset(.appearanceCelebrateHolidays)
        #expect(store[.appearanceCelebrateHolidays])
    }
}
