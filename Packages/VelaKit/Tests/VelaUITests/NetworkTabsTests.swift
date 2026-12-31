// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppKit
import Foundation
import SwiftUI
import Testing
import VelaCore
import VelaStore
@testable import VelaUI

/// The network row's tabs: a soju bouncer has none beside its networks'.
@MainActor
@Suite("Network tabs")
struct NetworkTabsTests {
    private let bouncer = NetworkConfig(name: "Bouncer", host: "bouncer.invalid", nick: "alice", autoConnect: false, bouncerKind: .soju, sortOrder: 0)
    private let direct = NetworkConfig(name: "Direct", host: "irc.invalid", nick: "alice", autoConnect: false, sortOrder: 3)

    private func network(_ name: String, id: String, order: Int) -> NetworkConfig {
        NetworkConfig(
            name: name, host: "bouncer.invalid", nick: "alice", autoConnect: false, bouncerKind: .soju,
            parentNetworkID: bouncer.id, bouncerNetworkID: id, sortOrder: order
        )
    }

    private func app(_ networks: [NetworkConfig]) async throws -> AppModel {
        let folder = FileManager.default.temporaryDirectory.appending(path: "VelaNetworkTabs-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let store = NetworkConfigStore(fileURL: folder.appending(path: "networks.json"))
        for network in networks { store.upsert(network) }
        let app = AppModel(
            settings: SettingsStore(fileURL: folder.appending(path: "settings.json"), watchForChanges: false),
            networkStore: store, database: try VelaDatabase.inMemory(), keychain: .inMemory(), notifier: SilentNotifier()
        )
        app.start()
        await app.ready()
        return app
    }

    private func tabs(_ app: AppModel) -> [String] { TabActions.networkTabs(app: app).map(\.config.name) }

    @Test func aBouncerHasNoTabBesideItsNetworks() async throws {
        let libera = network("Libera", id: "1", order: 1)
        let app = try await app([bouncer, libera])
        app.select(try #require(app.session(for: libera.id)).serverBuffer)
        #expect(tabs(app) == ["Libera"])
        // Its console on screen: a tab, so it's clear what's shown.
        app.select(try #require(app.session(for: bouncer.id)).serverBuffer)
        #expect(tabs(app) == ["Bouncer", "Libera"])
    }

    @Test func aBouncerWithNoNetworksHasItsTab() async throws {
        let app = try await app([bouncer, direct])
        app.select(try #require(app.session(for: direct.id)).serverBuffer)
        #expect(tabs(app) == ["Bouncer", "Direct"])
    }

    @Test func nextNetworkPassesTheBouncerBy() async throws {
        let libera = network("Libera", id: "1", order: 1)
        let oftc = network("OFTC", id: "2", order: 2)
        let app = try await app([bouncer, libera, oftc])
        app.select(try #require(app.session(for: libera.id)).serverBuffer)
        for expected in [oftc.id, libera.id, oftc.id] {
            app.selectAdjacentNetwork(forward: true)
            #expect(app.selectedBufferID?.networkID == expected)
        }
        app.selectAdjacentNetwork(forward: false)
        #expect(app.selectedBufferID?.networkID == libera.id)
        // From the bouncer's own console, on to its networks.
        app.select(try #require(app.session(for: bouncer.id)).serverBuffer)
        app.selectAdjacentNetwork(forward: true)
        #expect(app.selectedBufferID?.networkID == libera.id)
    }
}

extension LinkSelectionTests {
    /// What Network row shows, in the main window: ↑ from the channel tabs
    /// goes to the network row when there is one.
    @MainActor
    @Suite("Network row, hosted", .serialized)
    struct NetworkRowHostedTests {
        private func reachesNetworkRow(_ mode: ServerTabRowMode) async throws -> Bool {
            let hosted = try await KeyboardHostedWindow.show { app in
                app.settings[.navigationStyle] = .tabs
                app.settings[.tabsPlacement] = .top
                app.settings[.tabsServerRow] = mode
            }
            defer { hosted.close() }
            #expect(hosted.app.sessions.count > 1)
            hosted.uiState.focus(.navigation)
            try await hosted.settle()
            let before = hosted.app.selectedBufferID?.networkID
            try await hosted.press(.up)
            try await hosted.press(.right)
            return hosted.app.selectedBufferID?.networkID != before
        }

        @Test func hiddenHasNoRowWithSeveralNetworks() async throws {
            #expect(try await reachesNetworkRow(.auto))
            #expect(try await reachesNetworkRow(.always))
            #expect(try await !reachesNetworkRow(.hidden))
        }
    }
}
