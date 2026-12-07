// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing
import VelaStore
@testable import VelaUI

/// iCloud sync in the command palette.
@MainActor
@Suite("iCloud sync commands")
struct SyncCommandTests {
    private func settings() -> SettingsStore {
        let url = FileManager.default.temporaryDirectory.appending(path: "VelaSyncCommands-\(UUID().uuidString).json")
        let store = SettingsStore(fileURL: url, watchForChanges: false)
        store.saveDelay = .seconds(60)
        return store
    }

    @Test func turningSyncOnAddsSyncNow() {
        let settings = settings()
        var synced = 0, shown = 0
        func commands() -> [VelaCommand] {
            VelaCommandCatalog.syncCommands(settings: settings, isAvailable: true, syncNow: { synced += 1 }, showSettings: { shown += 1 })
        }
        #expect(commands().map(\.paletteTitle) == ["iCloud: Sync with iCloud", "iCloud: Show Sync Settings"])
        #expect(commands().first?.isChecked == false)
        commands()[0].perform()
        #expect(settings[.syncEnabled])
        #expect(commands().map(\.paletteTitle) == ["iCloud: Sync with iCloud", "iCloud: Sync Now", "iCloud: Show Sync Settings"])
        commands()[1].perform()
        commands()[2].perform()
        #expect(synced == 1 && shown == 1)
    }

    @Test func aBuildWithoutICloudHasNone() {
        #expect(VelaCommandCatalog.syncCommands(settings: settings(), isAvailable: false, syncNow: {}, showSettings: {}).isEmpty)
    }
}
