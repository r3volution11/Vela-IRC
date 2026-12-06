// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing
@testable import VelaCore
import VelaStore

/// networks.json changed by something other than the app (iCloud sync):
/// the app follows, and its own changes go on top of it, never over it.
@MainActor
@Suite("Networks changed elsewhere")
struct NetworkReloadTests {
    private func app(_ networks: [NetworkConfig]) async throws -> (AppModel, URL) {
        let folder = FileManager.default.temporaryDirectory.appending(path: "VelaNetworkReload-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let store = NetworkConfigStore(fileURL: folder.appending(path: "networks.json"))
        for network in networks { store.upsert(network) }
        let settings = SettingsStore(fileURL: folder.appending(path: "settings.json"), watchForChanges: false)
        settings.saveDelay = .seconds(60)
        let app = AppModel(settings: settings, networkStore: store, database: try VelaDatabase.inMemory(), keychain: .inMemory(), notifier: SilentNotifier())
        app.start()
        await app.ready()
        return (app, folder)
    }

    /// The file as another device's sync would leave it.
    private func elsewhere(_ app: AppModel) throws -> NetworkConfigStore {
        let store = NetworkConfigStore(fileURL: app.networkStore.fileURL)
        try store.load()
        return store
    }

    private func network(_ name: String) -> NetworkConfig {
        NetworkConfig(name: name, host: "irc.example.invalid", nick: "doug", autoConnect: false)
    }

    @Test func networksAddedChangedAndRemovedElsewhereFollow() async throws {
        let libera = network("Libera"), oftc = network("OFTC")
        let (app, folder) = try await app([libera, oftc])
        defer { try? FileManager.default.removeItem(at: folder) }

        let other = try elsewhere(app)
        var renamed = libera
        renamed.name = "Libera.Chat"
        other.upsert(renamed)
        other.remove(id: oftc.id)
        other.upsert(network("Ergo"))

        app.reloadNetworks()
        #expect(app.sessions.map(\.config.name) == ["Libera.Chat", "Ergo"])
        #expect(app.session(for: oftc.id) == nil)
    }

    @Test func aChangeHereGoesOnTopOfOneMadeElsewhere() async throws {
        let libera = network("Libera")
        let (app, folder) = try await app([libera])
        defer { try? FileManager.default.removeItem(at: folder) }

        // Synced in, and not yet picked up, when a change is made here.
        try elsewhere(app).upsert(network("Ergo"))
        app.moveNetwork(libera.id, by: 1)
        app.networkStore.upsert(network("OFTC"))

        #expect(Set(try elsewhere(app).networks.map(\.name)) == ["Libera", "Ergo", "OFTC"])
        app.reloadNetworks()
        #expect(Set(app.sessions.map(\.config.name)) == ["Libera", "Ergo", "OFTC"])
    }
}
