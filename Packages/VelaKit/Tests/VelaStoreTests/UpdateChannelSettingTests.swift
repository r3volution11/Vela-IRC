// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing
import VelaFoundation
@testable import VelaStore

/// `updates.channel`: Stable or Beta updates.
@Suite("Update channel setting")
struct UpdateChannelSettingTests {
    @Test func stableByDefault() {
        #expect(SettingKey<UpdateChannel>.updatesChannel.defaultValue == .stable)
        let descriptor = SettingsCatalog.descriptor(forKey: "updates.channel")
        #expect(descriptor?.defaultValue == .string("stable"))
        #expect(descriptor?.enumValues == ["stable", "beta"])
    }

    /// In the catalog, so the settings editor, the reference and
    /// settings.json's checks know it; on the Updates pane.
    @Test func knownOnTheUpdatesPane() {
        let keys = SettingsCatalog.all.map(\.key).filter { $0.hasPrefix("updates.") }
        #expect(keys == ["updates.checkAutomatically", "updates.installAutomatically", "updates.channel"])
        #expect(SettingsCategory.category(forKey: "updates.channel") == .updates)
        #expect(SettingsCatalog.descriptor(forKey: "updates.channel")?.title == "Updates: Channel")
        #expect(SettingsMetadata.enumLabel("stable") == "Stable")
        #expect(SettingsMetadata.enumLabel("beta") == "Beta")
        let schema = SettingsCatalog.jsonSchema().objectValue?["properties"]?.objectValue?["updates.channel"]?.objectValue
        #expect(schema?["enum"]?.arrayValue?.compactMap(\.stringValue) == ["stable", "beta"])
    }

    @MainActor @Test func readsAndWritesSettingsJSON() throws {
        let directory = try TemporaryDirectory()
        defer { directory.cleanup() }
        let url = directory.file("settings.json")
        try Data(#"{"updates.channel": "beta"}"#.utf8).write(to: url)
        let store = SettingsStore(fileURL: url, watchForChanges: false)
        #expect(store[.updatesChannel] == .beta)
        store[.updatesChannel] = .stable
        #expect(store[.updatesChannel] == .stable)
        store.reset(.updatesChannel)
        #expect(!store.isSet(.updatesChannel))
    }

    /// A channel this version doesn't know (an alpha, later) is a problem
    /// the validator names, and reads as the default.
    @MainActor @Test func unknownChannelsReadAsStable() throws {
        let directory = try TemporaryDirectory()
        defer { directory.cleanup() }
        let url = directory.file("settings.json")
        try Data(#"{"updates.channel": "alpha"}"#.utf8).write(to: url)
        let store = SettingsStore(fileURL: url, watchForChanges: false)
        #expect(store[.updatesChannel] == .stable)
        let problems = SettingsValidator.diagnostics(for: #"{"updates.channel": "alpha"}"#)
        #expect(problems.map(\.kind) == [.valueNotAllowed])
        #expect(problems.first?.key == "updates.channel")
        #expect(SettingsValidator.diagnostics(for: #"{"updates.channel": "beta"}"#).isEmpty)
    }
}
