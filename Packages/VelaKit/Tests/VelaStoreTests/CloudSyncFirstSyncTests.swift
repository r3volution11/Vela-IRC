// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing
import VelaFoundation
@testable import VelaStore

/// A device's first sync, before iCloud Drive has brought it the files the
/// person's other devices share. On a new iPhone, iCloud's listing of Vela's
/// folder can take a while to arrive (or not arrive at all, offline), so the
/// first sync can find the folder empty when it isn't.
///
/// Each test gives the new device its own view of iCloud: an empty folder at
/// first, standing in for a listing that hasn't arrived. Then iCloud catches
/// up, as it does when two devices made files of the same name: it keeps one
/// under the name and renames the other ("settings 2.json"). Which one keeps
/// the name isn't up to Vela, so both ways are tested.
@Suite("Cloud sync: a new device's first sync")
struct CloudSyncFirstSyncTests {
    typealias Device = CloudSyncTests.Device

    struct World {
        let folder: URL
        /// iCloud as the Mac, which has synced for a while, sees it.
        let cloud: URL
        /// iCloud as the new iPhone sees it before the listing arrives.
        let early: URL
        let mac: Device

        init() {
            folder = FileManager.default.temporaryDirectory.appending(path: "CloudSyncFirstSyncTests-\(UUID().uuidString)", directoryHint: .isDirectory)
            cloud = folder.appending(path: "iCloud", directoryHint: .isDirectory)
            early = folder.appending(path: "iCloud as the iPhone first sees it", directoryHint: .isDirectory)
            mac = Device("mac", in: folder, cloud: cloud)
        }

        /// The iPhone, seeing `cloud` (or, before the listing arrives, `early`).
        func iphone(listed: Bool) -> Device {
            Device("iphone", in: folder, cloud: listed ? cloud : early)
        }

        /// The Mac's settings, networks and theme, synced.
        func macHasSynced() throws {
            try mac.writeSettings("{\n  \"chat.fontSize\": 15,\n  \"appearance.theme\": \"Nord\",\n  \"identity.nick\": \"doug\",\n  \"sync.enabled\": true\n}\n")
            try mac.writeNetworks([["id": "A", "name": "Libera", "host": "irc.libera.chat", "port": 6697, "nick": "doug"]])
            try mac.writeTheme("Mine.json", "{\"name\": \"Mine\"}")
            _ = try mac.sync.sync()
        }

        /// The names in a folder of iCloud, sorted.
        func names(in url: URL) -> [String] {
            ((try? FileManager.default.contentsOfDirectory(atPath: url.path(percentEncoded: false))) ?? []).sorted()
        }

        /// iCloud catches up. `newcomerKeepsTheName`: the iPhone's files keep
        /// their names and the Mac's are renamed ("settings 2.json"); otherwise
        /// the other way around. Either way, both devices see the same folder
        /// from now on (`cloud`).
        func iCloudCatchesUp(newcomerKeepsTheName: Bool) throws {
            let fileManager = FileManager.default
            for name in names(in: early) {
                let theirs = cloud.appending(path: name)
                let mine = early.appending(path: name)
                guard fileManager.fileExists(atPath: theirs.path(percentEncoded: false)) else {
                    try fileManager.moveItem(at: mine, to: theirs)
                    continue
                }
                let url = URL(fileURLWithPath: name)
                let ext = url.pathExtension.isEmpty ? "" : ".\(url.pathExtension)"
                let renamed = cloud.appending(path: "\(url.deletingPathExtension().lastPathComponent) 2\(ext)")
                if newcomerKeepsTheName {
                    try fileManager.moveItem(at: theirs, to: renamed)
                    try fileManager.moveItem(at: mine, to: theirs)
                } else {
                    try fileManager.moveItem(at: mine, to: renamed)
                }
            }
        }
    }

    /// A new iPhone with nothing of its own yet: a nickname from Set Up
    /// Vela, and sync just turned on.
    private func newIPhone(_ world: World) throws -> Device {
        let iphone = world.iphone(listed: false)
        try iphone.writeSettings("{\n  \"identity.nick\": \"doug\",\n  \"sync.enabled\": true\n}\n")
        return iphone
    }

    // MARK: What the new device writes

    /// With no networks or themes of its own, the new device has nothing to
    /// share: it makes no empty networks.json or Themes folder that iCloud
    /// could take for the person's.
    @Test func aNewDeviceWithNothingToShareMakesNoEmptyCopies() throws {
        let world = World()
        defer { try? FileManager.default.removeItem(at: world.folder) }
        try world.macHasSynced()
        let iphone = try newIPhone(world)

        _ = try iphone.sync.sync()

        let made = world.names(in: world.early)
        #expect(!made.contains("networks.json"), "no empty networks.json")
        #expect(!made.contains("Themes"), "no empty Themes folder")
    }

    // MARK: iCloud keeps the new device's files under the names

    /// The new iPhone's settings.json, made before it could see the Mac's,
    /// keeps the name in iCloud. The Mac, and every device after it, keeps
    /// the person's settings: what the iPhone's file doesn't have isn't
    /// taken as removed.
    @Test func theNewDevicesSettingsDontResetEveryDevice() throws {
        let world = World()
        defer { try? FileManager.default.removeItem(at: world.folder) }
        try world.macHasSynced()
        let iphone = try newIPhone(world)
        _ = try iphone.sync.sync()

        try world.iCloudCatchesUp(newcomerKeepsTheName: true)
        _ = try world.mac.sync.sync()

        #expect(world.mac.settings["chat.fontSize"] == 15)
        #expect(world.mac.settings["appearance.theme"] == "Nord")
        #expect(world.mac.networkNames == ["Libera"])
        #expect(world.mac.theme("Mine.json") != nil)

        let caughtUp = world.iphone(listed: true)
        _ = try caughtUp.sync.sync()
        #expect(caughtUp.settings["chat.fontSize"] == 15, "the person's settings reach the iPhone")
        #expect(caughtUp.settings["appearance.theme"] == "Nord")
        #expect(caughtUp.networkNames == ["Libera"])
        #expect(caughtUp.theme("Mine.json") != nil)
    }

    /// A Mac in use that turns sync on for the first time has networks and
    /// themes of its own. If its copies keep the names in iCloud, the Mac
    /// that was syncing keeps its themes and networks and gets the other's.
    @Test func aNewDevicesThemesFolderDoesntRemoveEveryDevicesThemes() throws {
        let world = World()
        defer { try? FileManager.default.removeItem(at: world.folder) }
        try world.macHasSynced()
        let other = world.iphone(listed: false)
        try other.writeSettings("{\n  \"chat.fontSize\": 12\n}\n")
        try other.writeNetworks([["id": "B", "name": "OFTC", "host": "irc.oftc.net", "port": 6697, "nick": "doug"]])
        try other.writeTheme("Theirs.json", "{\"name\": \"Theirs\"}")
        _ = try other.sync.sync()

        try world.iCloudCatchesUp(newcomerKeepsTheName: true)
        _ = try world.mac.sync.sync()

        #expect(world.mac.theme("Mine.json") != nil, "the Mac keeps its theme")
        #expect(world.mac.theme("Theirs.json") != nil, "and gets the other's")
        #expect(Set(world.mac.networkNames) == ["Libera", "OFTC"])
        #expect(world.mac.settings["appearance.theme"] == "Nord")

        let caughtUp = world.iphone(listed: true)
        _ = try caughtUp.sync.sync()
        #expect(caughtUp.theme("Mine.json") != nil)
        #expect(Set(caughtUp.networkNames) == ["Libera", "OFTC"])
    }

    // MARK: iCloud keeps the Mac's files under the names

    /// The other way around: the Mac's files keep their names and the new
    /// iPhone's are renamed. The iPhone, which added the same server itself
    /// before turning sync on, ends up with one Libera, not two.
    @Test func theNewDeviceJoinsItsOwnNetworkToTheSharedOne() throws {
        let world = World()
        defer { try? FileManager.default.removeItem(at: world.folder) }
        try world.macHasSynced()
        let iphone = try newIPhone(world)
        try iphone.writeNetworks([["id": "P", "name": "Libera", "host": "irc.libera.chat", "port": 6697, "nick": "doug"]])
        _ = try iphone.sync.sync()

        try world.iCloudCatchesUp(newcomerKeepsTheName: false)
        let caughtUp = world.iphone(listed: true)
        _ = try caughtUp.sync.sync()
        _ = try world.mac.sync.sync()

        #expect(caughtUp.networkNames == ["Libera"], "joined, not listed twice")
        #expect(world.mac.networkNames == ["Libera"])
        #expect(caughtUp.settings["chat.fontSize"] == 15)
        #expect(caughtUp.theme("Mine.json") != nil)
        #expect(world.mac.settings["chat.fontSize"] == 15)
    }

    // MARK: Files iCloud has but hasn't brought yet

    /// iCloud keeps a placeholder for a file it hasn't downloaded, on
    /// systems that do (".settings.json.icloud"): the file waits for its
    /// download, and nothing is written in its place.
    @Test func aPlaceholderCountsAsTheFile() throws {
        let world = World()
        defer { try? FileManager.default.removeItem(at: world.folder) }
        let iphone = try newIPhone(world)
        try iphone.writeNetworks([["id": "P", "name": "Libera"]])
        try iphone.writeTheme("Theirs.json", "{}")
        let themes = world.early.appending(path: "Themes", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: themes, withIntermediateDirectories: true)
        for url in [world.early.appending(path: ".settings.json.icloud"), world.early.appending(path: ".networks.json.icloud"), themes.appending(path: ".Mine.json.icloud")] {
            try Data().write(to: url)
        }

        let report = try iphone.sync.sync()

        #expect(report.waitingForDownloads)
        #expect(!report.uploaded)
        #expect(world.names(in: world.early) == [".networks.json.icloud", ".settings.json.icloud", "Themes"])
        #expect(world.names(in: themes) == [".Mine.json.icloud"])
    }

    /// What iCloud lists but hasn't brought here at all yet waits too.
    @Test func whatICloudListsCountsAsThere() throws {
        let world = World()
        defer { try? FileManager.default.removeItem(at: world.folder) }
        let device = Device("iphone", in: world.folder, cloud: world.early)
        try device.writeSettings("{\n  \"identity.nick\": \"doug\"\n}\n")
        try device.writeNetworks([["id": "P", "name": "Libera"]])
        try device.writeTheme("Theirs.json", "{}")
        let listed = CloudSync(paths: device.sync.paths, cloud: world.early, conflicts: CloudSyncTests.FakeConflicts(), listed: ["settings.json", "networks.json", "Themes/Mine.json"])

        let report = try listed.sync()

        #expect(report.waitingForDownloads)
        #expect(!report.uploaded)
        #expect(world.names(in: world.early).isEmpty, "nothing written")
    }

    // MARK: Devices syncing with an older Vela

    /// Shared copies made before Vela 2.6 have no id, and devices that
    /// synced them kept no note of one: they're the copies those devices
    /// last synced.
    private func asIfSyncedByAnOlderVela(_ devices: [Device], cloud: URL) throws {
        let fileManager = FileManager.default
        for device in devices {
            for part in ["settings", "networks", "themes"] {
                try? fileManager.removeItem(at: device.sync.paths.state.appending(path: "\(part).copy.json"))
            }
            try strip(CloudSync.sharedCopyKey, from: device.sync.paths.state.appending(path: "settings.base.json"))
        }
        try strip(CloudSync.sharedCopyKey, from: cloud.appending(path: "settings.json"))
        try strip(CloudSync.networksCopyKey, from: cloud.appending(path: "networks.json"))
        try? fileManager.removeItem(at: cloud.appending(path: "Themes/\(CloudSync.themesCopyFile)"))
    }

    private func strip(_ key: String, from url: URL) throws {
        guard case .object(var object)? = try? JSONC.value(from: Data(contentsOf: url)) else { return }
        object.removeValue(forKey: key)
        try JSONValue.object(object).prettyPrinted().write(to: url)
    }

    /// After the update, devices that were syncing carry on as before: a
    /// removal on one still reaches the other.
    @Test func devicesSyncedByAnOlderVelaCarryOn() throws {
        let world = World()
        defer { try? FileManager.default.removeItem(at: world.folder) }
        try world.macHasSynced()
        try world.mac.writeNetworks([
            ["id": "A", "name": "Libera", "host": "irc.libera.chat", "port": 6697, "nick": "doug"],
            ["id": "B", "name": "OFTC", "host": "irc.oftc.net", "port": 6697, "nick": "doug"],
        ])
        try world.mac.writeTheme("Other.json", "{\"name\": \"Other\"}")
        _ = try world.mac.sync.sync()
        let iphone = world.iphone(listed: true)
        _ = try iphone.sync.sync()
        #expect(iphone.settings["chat.fontSize"] == 15)
        try asIfSyncedByAnOlderVela([world.mac, iphone], cloud: world.cloud)

        // On the Mac: the font size back to its default, a theme and a
        // network removed.
        try world.mac.writeSettings("{\n  \"appearance.theme\": \"Nord\",\n  \"identity.nick\": \"doug\",\n  \"sync.enabled\": true\n}\n")
        try FileManager.default.removeItem(at: world.mac.sync.paths.themes.appending(path: "Other.json"))
        try world.mac.writeNetworks([["id": "A", "name": "Libera", "host": "irc.libera.chat", "port": 6697, "nick": "doug"]])
        _ = try world.mac.sync.sync()
        _ = try iphone.sync.sync()

        #expect(iphone.settings["chat.fontSize"] == nil, "the reset reached the iPhone")
        #expect(iphone.theme("Other.json") == nil)
        #expect(iphone.networkNames == ["Libera"])
        #expect(iphone.theme("Mine.json") != nil)
        let shared = try String(contentsOf: world.cloud.appending(path: "settings.json"), encoding: .utf8)
        #expect(!shared.contains(CloudSync.sharedCopyKey), "an older copy is left without an id")

        // And the other way.
        var phone = iphone.settings
        phone.removeValue(forKey: "appearance.theme")
        try iphone.writeSettings(String(decoding: try JSONValue.object(phone).prettyPrinted(), as: UTF8.self))
        _ = try iphone.sync.sync()
        _ = try world.mac.sync.sync()
        #expect(world.mac.settings["appearance.theme"] == nil)
    }

    /// A Mac that synced an older copy still knows a new device's copy for
    /// another, even before it has noted any id.
    @Test func aNewDevicesCopyIsCaughtAfterTheUpdate() throws {
        let world = World()
        defer { try? FileManager.default.removeItem(at: world.folder) }
        try world.macHasSynced()
        try asIfSyncedByAnOlderVela([world.mac], cloud: world.cloud)
        let other = world.iphone(listed: false)
        try other.writeSettings("{\n  \"identity.nick\": \"doug\"\n}\n")
        try other.writeNetworks([["id": "B", "name": "OFTC", "host": "irc.oftc.net", "port": 6697, "nick": "doug"]])
        try other.writeTheme("Theirs.json", "{\"name\": \"Theirs\"}")
        _ = try other.sync.sync()

        try world.iCloudCatchesUp(newcomerKeepsTheName: true)
        _ = try world.mac.sync.sync()

        #expect(world.mac.settings["chat.fontSize"] == 15)
        #expect(world.mac.settings["appearance.theme"] == "Nord")
        #expect(world.mac.theme("Mine.json") != nil)
        #expect(world.mac.theme("Theirs.json") != nil)
        #expect(Set(world.mac.networkNames) == ["Libera", "OFTC"])
    }

    // MARK: A Mac on 2.5 and an iPhone on 2.6

    /// The Mac on 2.6 has synced two networks, two themes and its settings.
    private func macWithTwoOfEach(_ world: World) throws {
        try world.macHasSynced()
        try world.mac.writeNetworks([
            ["id": "A", "name": "Libera", "host": "irc.libera.chat", "port": 6697, "nick": "doug"],
            ["id": "B", "name": "OFTC", "host": "irc.oftc.net", "port": 6697, "nick": "doug"],
        ])
        try world.mac.writeTheme("Other.json", "{\"name\": \"Other\"}")
        _ = try world.mac.sync.sync()
        // Each shared copy has an id, for the older device to keep or drop.
        let settings = try JSONC.value(from: Data(contentsOf: world.cloud.appending(path: "settings.json")))
        let networks = try JSONC.value(from: Data(contentsOf: world.cloud.appending(path: "networks.json")))
        #expect(settings.objectValue?[CloudSync.sharedCopyKey]?.stringValue != nil)
        #expect(networks.objectValue?[CloudSync.networksCopyKey]?.stringValue != nil)
        #expect(FileManager.default.fileExists(atPath: world.cloud.appending(path: "Themes/\(CloudSync.themesCopyFile)").path(percentEncoded: false)))
    }

    /// What a device on 2.5 writes when it resets the text size, removes
    /// OFTC and removes the Other theme: it edits only what changed, so
    /// whatever else the shared copies have stays, the id among it, unless
    /// `dropsTheID` (a shared copy it made anew, or someone's edit in iCloud
    /// Drive).
    private func olderDeviceRemovesOneOfEach(_ cloud: URL, dropsTheID: Bool) throws {
        let settings = cloud.appending(path: "settings.json")
        guard case .object(var shared) = try JSONC.value(from: Data(contentsOf: settings)) else { throw CocoaError(.fileReadCorruptFile) }
        shared.removeValue(forKey: "chat.fontSize")
        if dropsTheID { shared.removeValue(forKey: CloudSync.sharedCopyKey) }
        try JSONValue.object(shared).prettyPrinted().write(to: settings)

        let networks = cloud.appending(path: "networks.json")
        guard case .object(var file) = try JSONC.value(from: Data(contentsOf: networks)),
              case .array(let list)? = file["networks"] else { throw CocoaError(.fileReadCorruptFile) }
        file["networks"] = .array(list.filter { $0.objectValue?["id"] != "B" })
        file["removedNetworks"] = .array([.object(["id": "B", "name": "OFTC", "removedAt": .string(ISODate.string(from: Date()))])])
        if dropsTheID { file.removeValue(forKey: CloudSync.networksCopyKey) }
        try JSONValue.object(file).prettyPrinted().write(to: networks)

        try FileManager.default.removeItem(at: cloud.appending(path: "Themes/Other.json"))
        if dropsTheID { try FileManager.default.removeItem(at: cloud.appending(path: "Themes/\(CloudSync.themesCopyFile)")) }
    }

    /// 2.5 keeps what it doesn't know in the shared copies (it edits only
    /// the settings that changed, keeps networks.json's other keys, and
    /// never touches a hidden file in Themes), so the ids stay, and its
    /// removals reach a device on 2.6 as before.
    @Test func anOlderDevicesRemovalsReachANewerOne() throws {
        let world = World()
        defer { try? FileManager.default.removeItem(at: world.folder) }
        try macWithTwoOfEach(world)

        try olderDeviceRemovesOneOfEach(world.cloud, dropsTheID: false)
        _ = try world.mac.sync.sync()

        #expect(world.mac.settings["chat.fontSize"] == nil, "the reset reached the Mac")
        #expect(world.mac.networkNames == ["Libera"])
        #expect(world.mac.theme("Other.json") == nil)
        #expect(world.mac.settings["appearance.theme"] == "Nord", "nothing else changed")
        #expect(world.mac.theme("Mine.json") != nil)
    }

    /// A shared copy without its id isn't the one the Mac synced, so the
    /// Mac joins it like a first sync. Nothing is deleted, and a network
    /// removed in it is still removed. But a setting reset, or a theme
    /// removed, in that same write isn't taken as removed: it comes back
    /// from the Mac, once. After that the copy without an id is the one the
    /// Mac knows, and removals reach it as before.
    @Test func aCopyThatLostItsIDLosesNothing() throws {
        let world = World()
        defer { try? FileManager.default.removeItem(at: world.folder) }
        try macWithTwoOfEach(world)

        try olderDeviceRemovesOneOfEach(world.cloud, dropsTheID: true)
        _ = try world.mac.sync.sync()

        #expect(world.mac.settings["appearance.theme"] == "Nord")
        #expect(world.mac.theme("Mine.json") != nil)
        #expect(world.mac.networkNames == ["Libera"], "the removed network is still removed")
        #expect(world.mac.settings["chat.fontSize"] == 15, "the reset comes back, once")
        #expect(world.mac.theme("Other.json") != nil, "the removed theme comes back, once")

        // Settled: the next removals reach the Mac.
        try olderDeviceRemovesOneOfEach(world.cloud, dropsTheID: false)
        _ = try world.mac.sync.sync()
        #expect(world.mac.settings["chat.fontSize"] == nil)
        #expect(world.mac.theme("Other.json") == nil)
        #expect(world.mac.theme("Mine.json") != nil)
    }
}
