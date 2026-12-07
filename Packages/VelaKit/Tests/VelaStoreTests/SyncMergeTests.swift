// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing
import VelaFoundation
@testable import VelaStore

/// iCloud sync's three-way merges: what changed on one side since the last
/// sync is taken from that side, so two devices changing different things
/// never undo each other.
@Suite("Sync merges")
struct SyncMergeTests {
    private let scope = SyncScope()

    // MARK: settings.json

    @Test func changesToDifferentKeysBothSurvive() {
        let base: [String: JSONValue] = ["chat.fontSize": 13, "appearance.theme": "Palenight"]
        let local: [String: JSONValue] = ["chat.fontSize": 15, "appearance.theme": "Palenight"]
        let remote: [String: JSONValue] = ["chat.fontSize": 13, "appearance.theme": "Nord"]
        let merged = SyncMerge.settings(base: base, local: local, remote: remote, conflicts: .remote, scope: scope)
        #expect(merged.local == ["chat.fontSize": 15, "appearance.theme": "Nord"])
        #expect(merged.remote == merged.local)
    }

    @Test func aKeyChangedOnBothSidesGoesToTheNewer() {
        let base: [String: JSONValue] = ["chat.fontSize": 13]
        for winner in [SyncMerge.Winner.local, .remote] {
            let merged = SyncMerge.settings(base: base, local: ["chat.fontSize": 15], remote: ["chat.fontSize": 17], conflicts: winner, scope: scope)
            #expect(merged.local["chat.fontSize"] == (winner == .local ? 15 : 17))
        }
    }

    @Test func removingAKeyRemovesItEverywhere() {
        let base: [String: JSONValue] = ["chat.fontSize": 15, "chat.showAvatars": true]
        // Removed here, so back to its default; the other side didn't touch it.
        let merged = SyncMerge.settings(base: base, local: ["chat.showAvatars": true], remote: base, conflicts: .remote, scope: scope)
        #expect(merged.local == ["chat.showAvatars": true])
        #expect(merged.remote == ["chat.showAvatars": true])
        // Removed there, unchanged here.
        let downloaded = SyncMerge.settings(base: base, local: base, remote: ["chat.fontSize": 15], conflicts: .remote, scope: scope)
        #expect(downloaded.local == ["chat.fontSize": 15])
    }

    /// The layout stays on each device (by default): this device's stays,
    /// and the one another device left in iCloud passes along untouched.
    @Test func deviceOnlySettingsStayOnEachSide() {
        let local: [String: JSONValue] = ["navigation.style": "tabs", "sync.enabled": true, "chat.fontSize": 15]
        let remote: [String: JSONValue] = ["navigation.style": "sidebar", "chat.fontSize": 13]
        let merged = SyncMerge.settings(base: remote, local: local, remote: remote, conflicts: .remote, scope: scope)
        #expect(merged.local == ["navigation.style": "tabs", "sync.enabled": true, "chat.fontSize": 15])
        #expect(merged.remote == ["navigation.style": "sidebar", "chat.fontSize": 15])
    }

    /// A device joining with its own settings: iCloud's win where both set
    /// something, and what only this device set is shared.
    @Test func aDevicesFirstSyncTakesICloudsChoices() {
        let local: [String: JSONValue] = ["appearance.theme": "Dracula", "media.blurImages": true]
        let remote: [String: JSONValue] = ["appearance.theme": "Nord"]
        let merged = SyncMerge.settings(base: nil, local: local, remote: remote, conflicts: .remote, scope: scope)
        #expect(merged.local == ["appearance.theme": "Nord", "media.blurImages": true])
        #expect(merged.remote == merged.local)
        // The very first device: everything it syncs is shared.
        let first = SyncMerge.settings(base: nil, local: local, remote: nil, conflicts: .remote, scope: scope)
        #expect(first.remote == local)
    }

    @Test func peopleChooseWhatStaysOnTheirDevice() {
        let scope = SyncScope(settings: [
            "sync.deviceOnly": .array([.string("themes")]),
            "sync.deviceOnlyKeys": .array([.string("chat.fontSize")]),
        ])
        #expect(!scope.syncs("appearance.theme"))
        #expect(!scope.syncs("appearance.preferredDarkTheme"), "day and night themes stay with it")
        #expect(scope.syncs("appearance.messageBoxBorder"), "the message box border is a Messages setting")
        #expect(!scope.syncs("chat.fontSize"))
        #expect(scope.syncs("chat.showAvatars"))
        #expect(scope.syncs("navigation.style"), "layout syncs once it's not kept")
        #expect(!scope.syncs("sync.networks"), "sync settings are each device's own")
        #expect(!scope.syncs("updates.channel"))
        #expect(scope.syncs("unknown.key"), "keys in no group sync")
    }

    @Test func theDefaultsKeepWhatUsuallyDiffersPerDevice() {
        for key in ["navigation.style", "sidebar.width", "tabs.placement", "memberList.visible", "dock.showBadge",
                    "input.autocorrect", "appearance.appIcon", "history.save", "logging.enabled"] {
            #expect(!scope.syncs(key), "\(key) stays")
        }
        for key in ["appearance.theme", "appearance.colorCustomizations", "chat.layout", "media.linkPreviews",
                    "notifications.highlights", "highlight.words", "intelligence.providers", "channels.confirmLeave"] {
            #expect(scope.syncs(key), "\(key) syncs")
        }
    }

    // MARK: networks.json

    private func network(_ id: String, _ name: String, modified: Double = 0, extra: [String: JSONValue] = [:]) -> JSONValue {
        var object: [String: JSONValue] = ["id": .string(id), "name": .string(name), "modifiedAt": .number(modified)]
        object.merge(extra) { _, new in new }
        return .object(object)
    }

    private func names(_ networks: [JSONValue]) -> [String] {
        networks.compactMap { if case .object(let o) = $0, case .string(let n)? = o["name"] { n } else { nil } }
    }

    @Test func networksChangedOnEachSideBothSurvive() {
        let base = [network("A", "Libera"), network("B", "OFTC")]
        let local = [network("A", "Libera.Chat", modified: 5), network("B", "OFTC")]
        let remote = [network("A", "Libera"), network("B", "OFTC (bouncer)", modified: 6), network("C", "Ergo")]
        let merged = SyncMerge.networks(base: base, local: local, remote: remote, conflicts: .remote)
        #expect(names(merged.local) == ["Libera.Chat", "OFTC (bouncer)", "Ergo"])
        #expect(merged.remote == merged.local)
    }

    @Test func aRemovalSpreadsUnlessTheOtherSideEditedIt() {
        let base = [network("A", "Libera"), network("B", "OFTC")]
        // A removed here; B removed there but renamed here.
        let local = [network("B", "OFTC renamed", modified: 9)]
        let remote = [network("A", "Libera")]
        let merged = SyncMerge.networks(base: base, local: local, remote: remote, conflicts: .remote)
        #expect(names(merged.local) == ["OFTC renamed"])
        #expect(names(merged.remote) == ["OFTC renamed"])
    }

    private func removal(_ id: String, at seconds: Double) -> JSONValue {
        .object(["id": .string(id), "removedAt": .number(seconds)])
    }

    /// Missing from the shared copy with nobody having removed it (another
    /// device wrote it from an older copy): it's shared again, never removed
    /// here, since its history would go with it.
    @Test func aNetworkMissingWithoutARemovalIsSharedAgain() {
        let base = [network("A", "Libera", modified: 10), network("B", "OFTC", modified: 10)]
        let merged = SyncMerge.networks(base: base, local: base, remote: [network("B", "OFTC", modified: 10)], conflicts: .remote)
        #expect(names(merged.local) == ["Libera", "OFTC"])
        #expect(names(merged.remote) == ["Libera", "OFTC"])
    }

    @Test func aRemovalIsRecordedAndReachesTheOtherDevice() {
        let now = Date(timeIntervalSince1970: 1_000)
        let base = [network("A", "Libera", modified: 10), network("B", "OFTC", modified: 10)]
        // Removed here: recorded in the shared copy.
        let here = SyncMerge.networks(base: base, local: [network("B", "OFTC", modified: 10)], remote: base, conflicts: .remote, now: now)
        #expect(names(here.remote) == ["OFTC"])
        guard case .object(let entry)? = here.removed.first else { Issue.record("no removal"); return }
        #expect(entry["id"] == "A")
        #expect(entry["name"] == "Libera")

        // The other device, which still has it, removes it too.
        let there = SyncMerge.networks(base: base, local: base, remote: here.remote, removed: here.removed, conflicts: .remote, now: now)
        #expect(names(there.local) == ["OFTC"])
        #expect(there.removed == here.removed)
    }

    @Test func anEditAfterARemovalWins() {
        let base = [network("A", "Libera", modified: 10)]
        let edited = [network("A", "Libera.Chat", modified: 500)]
        let merged = SyncMerge.networks(base: base, local: edited, remote: [], removed: [removal("A", at: 100)], conflicts: .remote, now: Date(timeIntervalSince1970: 1_000))
        #expect(names(merged.remote) == ["Libera.Chat"])
        #expect(merged.removed.isEmpty, "it's back")
    }

    /// A shared version older than the one last synced here was written
    /// from an older copy: this device's stays.
    @Test func anOlderSharedVersionIsPassedOver() {
        let base = [network("A", "Libera.Chat", modified: 200)]
        let merged = SyncMerge.networks(base: base, local: base, remote: [network("A", "Libera", modified: 100)], conflicts: .remote)
        #expect(names(merged.local) == ["Libera.Chat"])
        #expect(names(merged.remote) == ["Libera.Chat"])
    }

    @Test func removalsAreForgottenAfterHalfAYear() {
        let now = Date(timeIntervalSince1970: SyncMerge.removalMemory + 10_000)
        let merged = SyncMerge.networks(base: [], local: [], remote: [], removed: [removal("A", at: 1)], conflicts: .remote, now: now)
        #expect(merged.removed.isEmpty)
    }

    @Test func aNetworkEditedOnBothSidesGoesToTheLaterEdit() {
        let base = [network("A", "Libera")]
        let local = [network("A", "Libera here", modified: 100)]
        let remote = [network("A", "Libera there", modified: 200)]
        #expect(names(SyncMerge.networks(base: base, local: local, remote: remote, conflicts: .local).local) == ["Libera there"])
        let later = [network("A", "Libera here", modified: 300)]
        #expect(names(SyncMerge.networks(base: base, local: later, remote: remote, conflicts: .remote).local) == ["Libera here"])
    }

    /// The dates as Vela writes them, with fractional seconds.
    @Test func theLaterEditIsFoundFromVelasOwnDates() throws {
        let earlier = Date(timeIntervalSince1970: 1_800_000_000.25)
        let later = earlier.addingTimeInterval(0.5)
        func edited(_ name: String, at date: Date) throws -> JSONValue {
            var config = NetworkConfig(id: UUID(uuidString: "6B1E2C6A-63D6-4A39-9B55-0A3C2E6C1D10")!, name: name, host: "irc.libera.chat", nick: "doug")
            config.modifiedAt = date
            return try JSONDecoder().decode(JSONValue.self, from: JSONEncoder().encode(config))
        }
        let base = [try edited("Libera", at: Date(timeIntervalSince1970: 0))]
        let merged = SyncMerge.networks(base: base, local: [try edited("Here", at: later)], remote: [try edited("There", at: earlier)], conflicts: .remote)
        #expect(names(merged.local) == ["Here"])
    }

    /// Edited on both sides, different fields: both edits stay.
    @Test func aNetworkEditedOnBothSidesKeepsBothFields() {
        let base = [network("A", "Libera", extra: ["sortOrder": 0, "nick": "doug"])]
        let local = [network("A", "Libera.Chat", modified: 100, extra: ["sortOrder": 0, "nick": "doug"])]
        let remote = [network("A", "Libera", modified: 200, extra: ["sortOrder": 3, "nick": "dch"])]
        let merged = SyncMerge.networks(base: base, local: local, remote: remote, conflicts: .local)
        guard case .object(let result) = merged.local[0] else { Issue.record("no network"); return }
        #expect(result["name"] == "Libera.Chat")
        #expect(result["sortOrder"] == 3)
        #expect(result["nick"] == "dch")
        #expect(result["modifiedAt"] == 200, "the later edit's date")
    }

    /// Libera added on the iPhone by hand before sync was turned on there:
    /// its first sync joins it to the Mac's Libera instead of listing it
    /// twice. The iPhone keeps its own id (its history), and so does a
    /// bouncer network under it.
    @Test func aNetworkAddedOnBothDevicesIsJoinedOnTheFirstSync() {
        let server: [String: JSONValue] = ["host": "irc.libera.chat", "port": 6697, "nick": "doug"]
        let mac = [network("MAC", "Libera.Chat", modified: 5, extra: server),
                   network("MAC-CHILD", "libera", extra: ["parentNetworkID": "MAC", "bouncerNetworkID": "7"])]
        let iphone = [network("PHONE", "Libera", modified: 1, extra: server.merging(["nick": "Doug"]) { _, new in new }),
                      network("PHONE-CHILD", "libera", extra: ["parentNetworkID": "PHONE", "bouncerNetworkID": "7"]),
                      network("OTHER", "OFTC", extra: ["host": "irc.oftc.net", "port": 6697, "nick": "doug"])]
        let merged = SyncMerge.networks(base: nil, local: iphone, remote: mac, conflicts: .remote)
        #expect(names(merged.local) == ["Libera.Chat", "libera", "OFTC"])
        guard case .object(let joined) = merged.local[0], case .object(let child) = merged.local[1] else { Issue.record("no networks"); return }
        #expect(joined["id"] == "PHONE")
        #expect(joined["syncID"] == "MAC")
        #expect(child["parentNetworkID"] == "PHONE")
        #expect(names(merged.remote) == ["Libera.Chat", "libera", "OFTC"])
        if case .object(let shared) = merged.remote[0] {
            #expect(shared["id"] == "MAC")
            #expect(shared["syncID"] == nil, "the shared copy never takes a device's syncID")
        }
        if case .object(let sharedChild) = merged.remote[1] { #expect(sharedChild["parentNetworkID"] == "MAC") }

        // Later, the Mac removes it: the iPhone's goes too.
        let base = merged.remote
        let removedHere = SyncMerge.networks(base: base, local: [base[2]], remote: base, conflicts: .remote)
        let there = SyncMerge.networks(base: base, local: merged.local, remote: removedHere.remote, removed: removedHere.removed, conflicts: .remote)
        #expect(names(there.local) == ["OFTC"])
    }

    /// A soju bouncer's networks: each device makes its own, with its own
    /// id, so they're matched by bouncer network, never duplicated, and each
    /// device keeps its id (its history is filed under it).
    @Test func aBouncersNetworksMatchAcrossDevices() {
        let child: [String: JSONValue] = ["parentNetworkID": "P", "bouncerNetworkID": "7"]
        let base = [network("P", "soju"), network("here-id", "libera", extra: child)]
        let local = [network("P", "soju"), network("here-id", "libera", extra: child)]
        let remote = [network("P", "soju"), network("there-id", "Libera.Chat", modified: 3, extra: child)]
        let merged = SyncMerge.networks(base: base, local: local, remote: remote, conflicts: .remote)
        #expect(names(merged.local) == ["soju", "Libera.Chat"])
        if case .object(let mine) = merged.local[1] { #expect(mine["id"] == "here-id") }
        if case .object(let shared) = merged.remote[1] { #expect(shared["id"] == "there-id") }
    }

    @Test func certificatesAndQueuedPartsStayOnEachDevice() {
        let base = [network("A", "Libera")]
        let local = [network("A", "Libera", extra: ["clientCertificateRef": "bXluZQ==", "pendingParts": .array([.string("#old")])])]
        let remote = [network("A", "Libera", extra: ["clientCertificateRef": "dGhlaXJz"])]
        let merged = SyncMerge.networks(base: base, local: local, remote: remote, conflicts: .remote)
        if case .object(let mine) = merged.local[0] {
            #expect(mine["clientCertificateRef"] == "bXluZQ==")
            #expect(mine["pendingParts"] == .array([.string("#old")]))
        }
        if case .object(let shared) = merged.remote[0] {
            #expect(shared["clientCertificateRef"] == "dGhlaXJz", "another device's stays as it left it")
            #expect(shared["pendingParts"] == nil)
        }
    }

    // MARK: Themes

    @Test func themesSyncFileByFile() {
        let base = ["Same.json": "1", "Mine.json": "1", "Theirs.json": "1", "Gone here.json": "1", "Gone there.json": "1", "Both.json": "1"]
        let local = ["Same.json": "1", "Mine.json": "2", "Theirs.json": "1", "Gone there.json": "1", "Both.json": "2", "New here.json": "1"]
        let remote = ["Same.json": "1", "Mine.json": "1", "Theirs.json": "2", "Gone here.json": "1", "Both.json": "3", "New there.json": "1"]
        let actions = SyncMerge.themes(base: base, local: local, remote: remote, conflicts: ["Both.json": .local])
        #expect(actions == [
            "Mine.json": .upload,
            "Theirs.json": .download,
            "Gone here.json": .deleteRemote,
            "Gone there.json": .deleteLocal,
            "Both.json": .conflict(.local),
            "New here.json": .upload,
            "New there.json": .download,
        ])
    }
}
