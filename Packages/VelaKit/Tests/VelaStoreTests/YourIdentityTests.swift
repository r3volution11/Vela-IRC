// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing
@testable import VelaStore

/// Your Identity: the nickname and the rest every network uses unless it
/// sets its own, synced with the connection settings.
@MainActor
@Suite("Your Identity")
struct YourIdentityTests {
    private let identity = YourIdentity(nick: "doug", alternateNicks: ["dougie", "dg"], username: "dhardester", realName: "Doug C. Hardester")

    @Test func aNetworkWithoutItsOwnUsesIt() {
        let network = NetworkConfig(name: "Libera.Chat", host: "irc.libera.chat", nick: "", username: "", realname: "")
        let resolved = identity.resolve(network, fallbackNick: "vela1234")
        #expect(resolved.nick == "doug")
        #expect(resolved.alternateNicks == ["dougie", "dg"])
        #expect(resolved.username == "dhardester")
        #expect(resolved.realName == "Doug C. Hardester")
    }

    @Test func aNetworksOwnNickKeepsItsOwnBackups() {
        let network = NetworkConfig(name: "OFTC", host: "irc.oftc.net", nick: "dch", alternateNicks: [], username: "", realname: "")
        let resolved = identity.resolve(network, fallbackNick: "vela1234")
        #expect(resolved.nick == "dch")
        #expect(resolved.alternateNicks.isEmpty, "the identity's backups go with its nickname")
        #expect(resolved.username == "dhardester", "field by field")
    }

    @Test func anUpgradersNetworkIsUnchanged() {
        // Every 1.x network has a nickname, and its username and real name
        // (the nickname, when none was typed).
        let network = NetworkConfig(name: "Libera.Chat", host: "irc.libera.chat", nick: "olddoug", alternateNicks: ["olddoug2"])
        let resolved = identity.resolve(network, fallbackNick: "vela1234")
        #expect(resolved.nick == "olddoug")
        #expect(resolved.alternateNicks == ["olddoug2"])
        #expect(resolved.username == "olddoug")
        #expect(resolved.realName == "olddoug")
    }

    @Test func withNeitherTheFallback() {
        let network = NetworkConfig(name: "Test", host: "irc.test", nick: "", username: "", realname: "")
        let resolved = YourIdentity().resolve(network, fallbackNick: "vela1234")
        #expect(resolved.nick == "vela1234")
        #expect(resolved.username == "vela1234")
    }

    @Test func itSavesTidily() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "VelaIdentity-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let settings = SettingsStore(fileURL: folder.appending(path: "settings.json"), watchForChanges: false)
        YourIdentity(nick: " doug ", alternateNicks: ["dougie", "", "DOUG", "dougie", "dg"]).save(to: settings)
        #expect(settings[.identityNick] == "doug")
        #expect(settings[.identityAlternateNicks] == ["dougie", "dg"])
        #expect(YourIdentity(settings: settings).hasNick)
    }

    /// Someone who skipped Choose a Nickname: the first nickname they give
    /// becomes Your Nickname; one already set stays.
    @Test func theFirstNicknameGivenIsKept() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "VelaIdentity-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let settings = SettingsStore(fileURL: folder.appending(path: "settings.json"), watchForChanges: false)
        settings[.identityRealName] = "Doug C. Hardester"
        #expect(!YourIdentity.keepFirst(nick: "  ", settings: settings), "nothing given")
        #expect(YourIdentity.keepFirst(nick: " visitor ", settings: settings))
        #expect(settings[.identityNick] == "visitor")
        #expect(settings[.identityRealName] == "Doug C. Hardester", "nothing else changes")
        #expect(!YourIdentity.keepFirst(nick: "someoneelse", settings: settings))
        #expect(settings[.identityNick] == "visitor", "one already set stays")
    }

    @Test func itSyncsWithTheConnectionSettings() {
        for key in ["identity.nick", "identity.alternateNicks", "identity.username", "identity.realName"] {
            #expect(SyncGroup.group(forKey: key) == .connections, "\(key)")
            #expect(SettingsCategory.category(forKey: key) == .identity, "\(key)")
            #expect(SettingsCatalog.all.contains { $0.key == key }, "\(key)")
        }
        #expect(SettingsCategory.identity.paneID == "networks")
    }
}
