// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing
@testable import VelaCore
@testable import VelaStore

/// Demo mode's iCloud sync (`--icloud`), which the Mac App Store previews
/// film: Settings → iCloud Sync as a build signed by Vela's team has it,
/// with a folder standing in for iCloud Drive and the keychain left alone.
@MainActor
@Suite("Demo mode's iCloud sync")
struct DemoCloudSyncTests {
    private func app(demo: Bool, keychain: Keychain, in folder: URL) throws -> AppModel {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let settings = SettingsStore(fileURL: folder.appending(path: "settings.json"))
        settings.saveDelay = .milliseconds(20)
        return AppModel(
            settings: settings,
            networkStore: NetworkConfigStore(fileURL: folder.appending(path: "networks.json")),
            database: nil,
            keychain: keychain,
            notifier: SilentNotifier(),
            isDemo: demo
        )
    }

    private func folder() -> URL {
        FileManager.default.temporaryDirectory.appending(path: "VelaDemoCloudSync-\(UUID().uuidString)", directoryHint: .isDirectory)
    }

    /// A build without Vela's keychain group (Vela Dev, signed ad hoc)
    /// still offers Passwords, as the App Store edition does.
    @Test func passwordsAreOffered() throws {
        let folder = folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let app = try app(demo: true, keychain: Keychain(store: MemorySecrets(canSync: false)), in: folder)
        app.enableDemoCloudSync()
        let sync = try #require(app.cloudSync)
        #expect(sync.canSyncPasswords)
    }

    /// Turning sync and Passwords on syncs the demo's files to the stand-in
    /// folder, and never moves a secret into iCloud Keychain.
    @Test func theKeychainIsLeftAlone() async throws {
        let folder = folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let keychain = Keychain.inMemory()
        let app = try app(demo: true, keychain: keychain, in: folder)
        app.enableDemoCloudSync()
        let sync = try #require(app.cloudSync)
        sync.localDelay = .milliseconds(20)
        // A setting that syncs: with only sync's own, there's nothing to share.
        app.settings.setValue(15, forKey: "chat.fontSize")
        app.settings[.syncEnabled] = true
        app.settings[.syncPasswords] = true
        try await waitUntil { sync.state == .upToDate }
        #expect(FileManager.default.fileExists(atPath: folder.appending(path: "iCloud Drive/settings.json").path(percentEncoded: false)))
        #expect(!keychain.syncsSecrets)
        app.settings[.syncEnabled] = false
    }

    /// Only demo runs get the stand-in: the app's own sync is the real one.
    @Test func onlyInDemoMode() throws {
        let folder = folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let app = try app(demo: false, keychain: .inMemory(), in: folder)
        app.enableDemoCloudSync()
        #expect(app.cloudSync == nil)
    }
}
