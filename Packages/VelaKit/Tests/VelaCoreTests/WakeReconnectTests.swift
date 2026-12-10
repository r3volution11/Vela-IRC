// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing
@testable import VelaCore
import VelaIRC
import VelaStore

/// Waking the Mac, or coming back to Vela on iPhone and iPad, connects the
/// networks that were connected before only with Reconnect automatically
/// on, as Settings → Networks says.
@MainActor
@Suite("Waking reconnects only with Reconnect automatically on")
struct WakeReconnectTests {
    private func app(_ server: ScriptedServer, autoReconnect: Bool) async throws -> AppModel {
        let folder = FileManager.default.temporaryDirectory.appending(path: "VelaWakeReconnect-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let settings = SettingsStore(fileURL: folder.appending(path: "settings.json"), watchForChanges: false)
        settings[.connectionAutoReconnect] = autoReconnect
        let app = AppModel(
            settings: settings,
            networkStore: NetworkConfigStore(fileURL: folder.appending(path: "networks.json")),
            database: try VelaDatabase.inMemory(),
            keychain: .inMemory(),
            notifier: SilentNotifier()
        )
        app.start()
        await app.ready()
        app.transportFactory = server.factory.makeTransport
        return app
    }

    @Test(arguments: [true, false])
    func wakingFollowsTheSetting(autoReconnect: Bool) async throws {
        let server = ScriptedServer()
        let app = try await app(server, autoReconnect: autoReconnect)
        let config = NetworkConfig(name: "Libera.Chat", host: "irc.libera.chat", nick: "doug", autoJoin: [AutoJoinChannel(name: "#vela")])
        app.addNetwork(config, secrets: NetworkSecrets())
        let session = try #require(app.session(for: config.id))
        try await waitUntil { session.isConnected }

        app.systemWillSleep()
        try await waitUntil { session.connectionState == .disconnected }
        let transports = server.factory.transports.count

        app.systemDidWake()
        if autoReconnect {
            try await waitUntil { session.isConnected }
            #expect(server.factory.transports.count == transports + 1)
        } else {
            // Waking waits 2 seconds before it reconnects; give it longer.
            try await Task.sleep(for: .seconds(3))
            #expect(session.connectionState == .disconnected)
            #expect(server.factory.transports.count == transports)
        }
    }
}
