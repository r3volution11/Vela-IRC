// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing
@testable import VelaCore
import VelaIRC
import VelaStore

/// soju's list of its networks (`soju.im/bouncer-networks`): only the
/// control connection's adds networks. soju 0.11 sends the list to a
/// network's own connection too, and Vela 2.5 added the network again
/// from it, under itself; what 2.5 saved like that goes at launch.
@MainActor
@Suite("soju's network list")
struct SojuNetworkListTests {
    private func app(_ networks: [NetworkConfig]) async throws -> (AppModel, URL) {
        let folder = FileManager.default.temporaryDirectory.appending(path: "VelaSojuNetworks-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let store = NetworkConfigStore(fileURL: folder.appending(path: "networks.json"))
        for network in networks { store.upsert(network) }
        let app = AppModel(
            settings: SettingsStore(fileURL: folder.appending(path: "settings.json"), watchForChanges: false),
            networkStore: store,
            database: try VelaDatabase.inMemory(),
            keychain: .inMemory(),
            notifier: SilentNotifier()
        )
        app.start()
        await app.ready()
        return (app, folder)
    }

    private let control = NetworkConfig(name: "Bouncer", host: "bouncer.invalid", nick: "doug", autoConnect: false, bouncerKind: .soju)

    private func network(_ name: String, id: String, under parent: UUID) -> NetworkConfig {
        NetworkConfig(name: name, host: "bouncer.invalid", nick: "doug", autoConnect: false, bouncerKind: .soju, parentNetworkID: parent, bouncerNetworkID: id)
    }

    /// The list as soju sends it when a connection registers: every
    /// network, in one batch.
    private func sojuLists(_ lines: String..., to session: NetworkSession) {
        let batch = IRCBatch(id: "n1", type: "soju.im/bouncer-networks", params: [], parentID: nil)
        session.handle(.batchStarted(batch))
        for line in lines { session.handle(.message(IRCMessage(line: "@batch=n1 " + line)!, batch: batch)) }
        session.handle(.batchEnded(batch))
    }

    @Test func aNetworksOwnConnectionDoesntListTheBouncersNetworks() {
        let host = FakeHost()
        let child = network("ergo", id: "1", under: control.id)
        let session = NetworkSession(config: child, database: nil)
        session.host = host
        sojuLists(":soju.test BOUNCER NETWORK 1 name=ergo;host=ergo.test;state=connected", to: session)
        // …or a change to it, outside a batch.
        session.handle(.message(IRCMessage(line: ":soju.test BOUNCER NETWORK 2 name=other;host=other.test")!, batch: nil))
        #expect(host.bouncerNetworks.isEmpty)
        #expect(session.bouncerNetworks.isEmpty)
    }

    @Test func aNetworkIsntAddedAgainUnderItself() async throws {
        let child = network("ergo", id: "1", under: control.id)
        let (app, folder) = try await app([control, child])
        defer { try? FileManager.default.removeItem(at: folder) }
        let controlSession = try #require(app.session(for: control.id))
        let childSession = try #require(app.session(for: child.id))

        sojuLists(":soju.test BOUNCER NETWORK 1 name=ergo;host=ergo.test", to: controlSession)
        // soju's welcome on the network's own connection.
        sojuLists(":soju.test BOUNCER NETWORK 1 name=ergo;host=ergo.test", to: childSession)
        // And told directly, as a host that isn't the session would be.
        app.session(childSession, didUpdateBouncerNetworks: controlSession.bouncerNetworks)
        #expect(app.networkStore.networks.map(\.id) == [control.id, child.id])
        #expect(app.sessions.count == 2)

        // The control connection still adds a network soju has added.
        sojuLists(
            ":soju.test BOUNCER NETWORK 1 name=ergo;host=ergo.test",
            ":soju.test BOUNCER NETWORK 2 name=libera;host=libera.test",
            to: controlSession
        )
        let added = try #require(app.networkStore.networks.first { $0.bouncerNetworkID == "2" })
        #expect(added.parentNetworkID == control.id)
        #expect(added.name == "libera")
        app.session(for: added.id)?.shutdown()
    }

    /// An entry of its own, logged in as `username/network`: soju binds the
    /// connection to that network and says so (`BOUNCER_NETID`), then lists
    /// every network all the same.
    private let direct = NetworkConfig(name: "Libera", host: "bouncer.invalid", nick: "alice", autoConnect: false)

    private func binds(_ session: NetworkSession, to id: String?) {
        var support = ISupport()
        support.apply(["CHANTYPES=#", "NETWORK=Libera.Chat"] + (id.map { ["BOUNCER_NETID=\($0)"] } ?? []))
        session.handle(.isupportChanged(support))
    }

    @Test func aLoginToOneNetworkDoesntAddItAgain() async throws {
        let (app, folder) = try await app([direct])
        defer { try? FileManager.default.removeItem(at: folder) }
        let session = try #require(app.session(for: direct.id))
        binds(session, to: "1")
        sojuLists(
            ":soju.test BOUNCER NETWORK 1 name=libera;host=libera.test",
            ":soju.test BOUNCER NETWORK 2 name=ergo;host=ergo.test",
            to: session
        )
        session.handle(.message(IRCMessage(line: ":soju.test BOUNCER NETWORK 1 state=connected")!, batch: nil))
        #expect(app.networkStore.networks.map(\.id) == [direct.id])
        #expect(app.sessions.map(\.id) == [direct.id])
        #expect(!session.isBouncerControl)
    }

    @Test func aCopyUnderALoginToOneNetworkGoesOnceItConnects() async throws {
        var copy = direct
        copy.id = UUID()
        copy.parentNetworkID = direct.id
        copy.bouncerNetworkID = "1"
        // One from when the entry was set to soju: it has its own history.
        let older = network("libera", id: "1", under: direct.id)
        let (app, folder) = try await app([direct, copy, older])
        defer { try? FileManager.default.removeItem(at: folder) }
        #expect(app.sessions.count == 3)
        binds(try #require(app.session(for: direct.id)), to: "1")
        #expect(Set(app.networkStore.networks.map(\.id)) == [direct.id, older.id])
        #expect(Set(app.sessions.map(\.id)) == [direct.id, older.id])
    }

    /// Logged in to soju itself, with no bouncer chosen: the list is the
    /// only way to its networks.
    @Test func aLoginToSojuItselfStillListsItsNetworks() async throws {
        let (app, folder) = try await app([direct])
        defer { try? FileManager.default.removeItem(at: folder) }
        let session = try #require(app.session(for: direct.id))
        binds(session, to: nil)
        sojuLists(":soju.test BOUNCER NETWORK 1 name=libera;host=libera.test", to: session)
        let child = try #require(app.networkStore.networks.first { $0.parentNetworkID == direct.id })
        #expect(child.bouncerNetworkID == "1")
        app.session(for: child.id)?.shutdown()
        // Connecting again keeps it.
        binds(session, to: nil)
        #expect(app.networkStore.networks.count == 2)
    }

    @Test func networksSavedUnderANetworkGoAtLaunch() async throws {
        let child = network("ergo", id: "1", under: control.id)
        let other = network("libera", id: "2", under: control.id)
        let direct = NetworkConfig(name: "Example", host: "irc.example.invalid", nick: "doug", autoConnect: false)
        // As 2.5 saved them: the network again under its own connection,
        // and again under that copy's.
        let copy = network("ergo", id: "1", under: child.id)
        let copyOfCopy = network("ergo", id: "1", under: copy.id)
        let (app, folder) = try await app([control, child, other, direct, copy, copyOfCopy])
        defer { try? FileManager.default.removeItem(at: folder) }

        let kept = [control.id, child.id, other.id, direct.id]
        #expect(app.networkStore.networks.map(\.id) == kept)
        #expect(Set(app.sessions.map(\.id)) == Set(kept))
        // Gone from the file too.
        let saved = NetworkConfigStore(fileURL: app.networkStore.fileURL)
        try saved.load()
        #expect(saved.networks.map(\.id) == kept)
    }

    @Test func aNetworkSavedUnderANetworkElsewhereGoes() async throws {
        let child = network("ergo", id: "1", under: control.id)
        let (app, folder) = try await app([control, child])
        defer { try? FileManager.default.removeItem(at: folder) }

        // Another device, still on 2.5, synced one in (iCloud).
        let elsewhere = NetworkConfigStore(fileURL: app.networkStore.fileURL)
        try elsewhere.load()
        elsewhere.upsert(network("ergo", id: "1", under: child.id))
        app.reloadNetworks()
        #expect(app.networkStore.networks.map(\.id) == [control.id, child.id])
        #expect(Set(app.sessions.map(\.id)) == [control.id, child.id])
    }
}
