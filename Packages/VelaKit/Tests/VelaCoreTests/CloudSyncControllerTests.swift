// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing
@testable import VelaCore
import VelaStore

/// iCloud sync in the app: two apps (a Mac and an iPhone) sharing a folder
/// that stands in for iCloud Drive. A change in one reaches the other's
/// networks and settings with no help.
@MainActor
@Suite("iCloud sync in the app")
struct CloudSyncControllerTests {
    struct Device {
        let app: AppModel
        let sync: CloudSyncController
    }

    /// - Parameter listing: Stands in for iCloud's listing of the folder; by
    ///   default there's none (a plain folder isn't in iCloud).
    private func device(
        _ name: String,
        in folder: URL,
        cloud: URL,
        syncing: Bool = true,
        settings text: String = "{\n  \"sync.enabled\": true\n}\n",
        listing: @escaping @MainActor (URL, @escaping @MainActor () -> Void) -> (any CloudListing)? = { _, _ in nil },
        configure: (CloudSyncController) -> Void = { _ in }
    ) async throws -> Device {
        let root = folder.appending(path: name, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        if syncing {
            try text.write(to: root.appending(path: "settings.json"), atomically: true, encoding: .utf8)
        }
        let settings = SettingsStore(fileURL: root.appending(path: "settings.json"))
        settings.saveDelay = .milliseconds(20)
        let app = AppModel(
            settings: settings,
            networkStore: NetworkConfigStore(fileURL: root.appending(path: "networks.json")),
            database: try VelaDatabase.inMemory(),
            keychain: .inMemory(),
            notifier: SilentNotifier()
        )
        let paths = CloudSyncPaths(
            settings: settings.fileURL,
            networks: app.networkStore.fileURL,
            themes: root.appending(path: "Themes", directoryHint: .isDirectory),
            state: root.appending(path: "Sync", directoryHint: .isDirectory)
        )
        let sync = CloudSyncController(app: app, paths: paths) { .folder(cloud, account: "test") }
        sync.localDelay = .milliseconds(50)
        sync.startListing = listing
        configure(sync)
        app.cloudSync = sync
        app.start()
        await app.ready()
        return Device(app: app, sync: sync)
    }

    private func folders() -> (URL, URL) {
        let folder = FileManager.default.temporaryDirectory.appending(path: "VelaCloudSync-\(UUID().uuidString)", directoryHint: .isDirectory)
        return (folder, folder.appending(path: "iCloud", directoryHint: .isDirectory))
    }

    /// Waits for `condition`, for up to five seconds.
    private func eventually(_ condition: () -> Bool) async -> Bool {
        for _ in 0..<250 {
            if condition() { return true }
            try? await Task.sleep(for: .milliseconds(20))
        }
        return condition()
    }

    private func network(_ name: String) -> NetworkConfig {
        NetworkConfig(name: name, host: "irc.example.invalid", nick: "doug", autoConnect: false)
    }

    @Test func aNetworkAddedOnOneDeviceAppearsOnTheOther() async throws {
        let (folder, cloud) = folders()
        defer { try? FileManager.default.removeItem(at: folder) }
        let mac = try await device("mac", in: folder, cloud: cloud)
        let iphone = try await device("iphone", in: folder, cloud: cloud)

        mac.app.addNetwork(network("Libera"), secrets: NetworkSecrets())
        #expect(await eventually {
            (try? String(contentsOf: cloud.appending(path: "networks.json"), encoding: .utf8))?.contains("Libera") == true
        })
        // iCloud's change notice, which a plain folder doesn't send.
        iphone.sync.syncNow()
        #expect(await eventually { iphone.app.sessions.map(\.config.name) == ["Libera"] })
        #expect(iphone.sync.state == .upToDate)
    }

    @Test func aSettingChangedOnOneDeviceReachesTheOther() async throws {
        let (folder, cloud) = folders()
        defer { try? FileManager.default.removeItem(at: folder) }
        let mac = try await device("mac", in: folder, cloud: cloud)
        let iphone = try await device("iphone", in: folder, cloud: cloud)

        mac.app.settings[.chatFontSize] = 17
        #expect(await eventually {
            (try? String(contentsOf: cloud.appending(path: "settings.json"), encoding: .utf8))?.contains("17") == true
        })
        iphone.sync.syncNow()
        #expect(await eventually { iphone.app.settings[.chatFontSize] == 17 })
        // Each device's own choices stay its own.
        #expect(iphone.app.settings.isSet(.syncEnabled))
    }

    /// A new iPhone, before sync is on: it can tell that the Mac has
    /// shared networks, without reading or writing anything.
    @Test func aNewDeviceFindsSharedNetworksBeforeSyncing() async throws {
        let (folder, cloud) = folders()
        defer { try? FileManager.default.removeItem(at: folder) }
        let mac = try await device("mac", in: folder, cloud: cloud)
        mac.app.addNetwork(network("Libera"), secrets: NetworkSecrets())
        #expect(await eventually { FileManager.default.fileExists(atPath: cloud.appending(path: "networks.json").path(percentEncoded: false)) })

        let iphone = try await device("iphone", in: folder, cloud: cloud, syncing: false)
        iphone.sync.lookForSharedNetworks()
        #expect(await eventually { iphone.sync.sharedNetworksFound == true })
        #expect(iphone.sync.isAvailable == true)
        #expect(iphone.app.sessions.isEmpty, "nothing comes over until sync is on")
        #expect(iphone.sync.state == .off)
    }

    @Test func nothingSyncsUntilItsTurnedOn() async throws {
        let (folder, cloud) = folders()
        defer { try? FileManager.default.removeItem(at: folder) }
        let mac = try await device("mac", in: folder, cloud: cloud, syncing: false)
        mac.app.addNetwork(network("Libera"), secrets: NetworkSecrets())
        try await Task.sleep(for: .milliseconds(300))
        #expect(mac.sync.state == .off)
        #expect(!FileManager.default.fileExists(atPath: cloud.path(percentEncoded: false)))

        mac.app.settings[.syncEnabled] = true
        #expect(await eventually { mac.sync.state == .upToDate })
        #expect(FileManager.default.fileExists(atPath: cloud.appending(path: "networks.json").path(percentEncoded: false)))
    }

    /// Turned on, the status says it's syncing straight away, not "Off"
    /// through the pause a change waits before syncing.
    @Test func turnedOnItSaysSyncingAtOnce() async throws {
        let (folder, cloud) = folders()
        defer { try? FileManager.default.removeItem(at: folder) }
        let mac = try await device("mac", in: folder, cloud: cloud, syncing: false)
        mac.sync.localDelay = .seconds(120)
        mac.sync.remoteDelay = .seconds(120)
        // Another suite's "became active" would sync at once, inside the pause.
        mac.sync.syncsWhenActive = false
        #expect(mac.sync.state == .off)

        mac.app.settings[.syncEnabled] = true
        #expect(await eventually { mac.sync.state == .syncing })
        #expect(!FileManager.default.fileExists(atPath: cloud.appending(path: "settings.json").path(percentEncoded: false)), "still in the pause")
        mac.sync.syncNow()
        #expect(await eventually { mac.sync.state == .upToDate })

        mac.app.settings[.syncEnabled] = false
        #expect(await eventually { mac.sync.state == .off })
    }

    // MARK: A first sync waits for iCloud's listing

    /// iCloud's listing, answered by hand.
    @MainActor
    final class FakeListing: CloudListing {
        var paths: Set<String>?
        let changed: @MainActor () -> Void
        private(set) var stopped = false

        init(changed: @escaping @MainActor () -> Void) {
            self.changed = changed
        }

        func answer(_ paths: Set<String>) {
            self.paths = paths
            changed()
        }

        func stop() { stopped = true }
    }

    /// Each listing the controller starts, newest last.
    @MainActor
    final class FakeICloud {
        var listings: [FakeListing] = []

        func start(_ folder: URL, _ changed: @escaping @MainActor () -> Void) -> (any CloudListing)? {
            let listing = FakeListing(changed: changed)
            listings.append(listing)
            return listing
        }
    }

    private static let nickAndSync = "{\n  \"identity.nick\": \"doug\",\n  \"sync.enabled\": true\n}\n"

    /// A new iPhone's first sync waits for iCloud to list the folder, and
    /// writes nothing until then; once it has, and a moment has passed for
    /// what comes right after, it syncs.
    @Test func aFirstSyncWaitsForICloudsListing() async throws {
        let (folder, cloud) = folders()
        defer { try? FileManager.default.removeItem(at: folder) }
        let icloud = FakeICloud()
        let iphone = try await device("iphone", in: folder, cloud: cloud, settings: Self.nickAndSync, listing: { icloud.start($0, $1) }) {
            $0.listingSettle = .milliseconds(100)
            $0.listingTimeout = .seconds(60)
        }

        try await waitUntil(timeout: .seconds(30)) { icloud.listings.count == 1 }
        #expect(iphone.sync.state == .syncing, "the welcome screen says it's bringing the networks")
        try await Task.sleep(for: .milliseconds(300))
        #expect(!FileManager.default.fileExists(atPath: cloud.appending(path: "settings.json").path(percentEncoded: false)), "nothing written before iCloud answers")

        icloud.listings[0].answer([])
        try await waitUntil(timeout: .seconds(30)) { iphone.sync.state == .upToDate }
        #expect(FileManager.default.fileExists(atPath: cloud.appending(path: "settings.json").path(percentEncoded: false)))
    }

    /// iCloud never answers: the first sync gives up for now, without
    /// writing anything, and asks again a little later.
    @Test func aFirstSyncGivesUpWhenICloudDoesntAnswer() async throws {
        let (folder, cloud) = folders()
        defer { try? FileManager.default.removeItem(at: folder) }
        let icloud = FakeICloud()
        let iphone = try await device("iphone", in: folder, cloud: cloud, settings: Self.nickAndSync, listing: { icloud.start($0, $1) }) {
            $0.listingSettle = .milliseconds(50)
            $0.listingTimeout = .milliseconds(200)
            $0.listingRetry = .milliseconds(400)
        }

        try await waitUntil(timeout: .seconds(30)) { iphone.sync.state == .downloading }
        #expect(icloud.listings.first?.stopped == true)
        #expect(!FileManager.default.fileExists(atPath: cloud.path(percentEncoded: false)), "nothing written")

        try await waitUntil(timeout: .seconds(30)) { icloud.listings.count >= 2 }
        icloud.listings.last?.answer([])
        try await waitUntil(timeout: .seconds(30)) { iphone.sync.state == .upToDate }
        #expect(FileManager.default.fileExists(atPath: cloud.appending(path: "settings.json").path(percentEncoded: false)))
    }

    /// What iCloud lists, but hasn't brought here yet, is waited for: the
    /// new iPhone doesn't make its own networks.json in the meantime.
    @Test func whatICloudListsIsWaitedFor() async throws {
        let (folder, cloud) = folders()
        defer { try? FileManager.default.removeItem(at: folder) }
        let icloud = FakeICloud()
        let iphone = try await device("iphone", in: folder, cloud: cloud, settings: Self.nickAndSync, listing: { icloud.start($0, $1) }) {
            $0.listingSettle = .milliseconds(50)
        }
        iphone.app.addNetwork(network("Libera"), secrets: NetworkSecrets())

        try await waitUntil(timeout: .seconds(30)) { icloud.listings.count == 1 }
        icloud.listings[0].answer(["settings.json", "networks.json"])
        try await waitUntil(timeout: .seconds(30)) { iphone.sync.state == .downloading }
        #expect(!FileManager.default.fileExists(atPath: cloud.appending(path: "networks.json").path(percentEncoded: false)))
        #expect(!FileManager.default.fileExists(atPath: cloud.appending(path: "settings.json").path(percentEncoded: false)))
    }
}
