// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import CryptoKit
import Foundation
import Observation
import VelaFoundation
import VelaStore

/// Where iCloud sync keeps the shared copies on this device, or why there's
/// nowhere.
nonisolated public enum CloudLocation: Sendable, Equatable {
    /// This build has no iCloud container (a contributor's build, signed
    /// without Vela's team), so sync isn't available in it.
    case notInThisBuild
    /// iCloud Drive is off, or no one is signed in to iCloud.
    case unavailable
    /// The shared folder, and who's signed in (a digest of the ubiquity
    /// identity token).
    case folder(URL, account: String?)

    /// The Info.plist key naming the build's iCloud container.
    public static let containerKey = "VelaICloudContainer"

    /// Vela's folder in its iCloud container: the container's Documents
    /// folder, which iCloud Drive shows as "Vela" (or "Vela Dev"), so the
    /// shared files can be edited in any app. Can block on first use: call
    /// it off the main thread.
    public static func iCloud(container: String? = Bundle.main.object(forInfoDictionaryKey: containerKey) as? String) -> CloudLocation {
        guard let container, container.hasPrefix("iCloud.") else { return .notInThisBuild }
        guard let token = FileManager.default.ubiquityIdentityToken else { return .unavailable }
        guard let url = FileManager.default.url(forUbiquityContainerIdentifier: container) else { return .notInThisBuild }
        let account = (try? NSKeyedArchiver.archivedData(withRootObject: token, requiringSecureCoding: false))
            .map { SHA256.hash(data: $0).map { String(format: "%02x", $0) }.joined() }
        return .folder(url.appending(path: "Documents", directoryHint: .isDirectory), account: account)
    }
}

/// Runs iCloud sync in the app (`sync.*` settings): once at launch and on
/// becoming active, a moment after settings, networks or themes change
/// here, and when iCloud brings a change from another device. One sync at a
/// time, off the main thread; afterwards the networks and settings follow
/// what it changed (themes follow by themselves: the theme store watches
/// its folder).
@MainActor
@Observable
public final class CloudSyncController {
    public enum State: Equatable, Sendable {
        /// `sync.enabled` is off on this device.
        case off
        /// Sync isn't available in this build (see `CloudLocation`).
        case notInThisBuild
        /// iCloud Drive is off, or no one is signed in to iCloud.
        case iCloudUnavailable
        /// Syncing now.
        case syncing
        /// Waiting for iCloud to download what another device shared.
        case downloading
        /// Everything here is in iCloud, and iCloud's is here, as of
        /// `lastSynced`.
        case upToDate
    }

    public private(set) var state: State = .off
    /// When the last sync finished.
    public private(set) var lastSynced: Date?
    /// What couldn't sync last time, and why (an invalid file, say).
    public private(set) var problems: [String] = []
    /// The shared folder in iCloud Drive, once known.
    public private(set) var folder: URL?
    /// Whether sync can be turned on here: this build has Vela's iCloud
    /// container and iCloud Drive is on. Nil until ``lookForSharedNetworks()``
    /// or a sync has found out.
    public private(set) var isAvailable: Bool?
    /// Whether another device has already shared networks in iCloud, so
    /// turning sync on brings them here (the welcome screen says so). Nil
    /// until ``lookForSharedNetworks()`` has looked.
    public private(set) var sharedNetworksFound: Bool?

    /// How long after a change here a sync starts, so a burst of changes
    /// syncs once.
    @ObservationIgnored public var localDelay: Duration = .seconds(2)
    /// How long after iCloud's change notice a sync starts.
    @ObservationIgnored public var remoteDelay: Duration = .milliseconds(500)
    /// Whether coming back to Vela syncs at once. Off only in tests that
    /// time the pause before a sync: `AppLifecycle` is the whole process's,
    /// so another suite's "became active", running alongside, would
    /// otherwise sync early (CI, 2.6's release pull request).
    @ObservationIgnored var syncsWhenActive = true

    @ObservationIgnored private weak var app: AppModel?
    @ObservationIgnored private let settings: SettingsStore
    @ObservationIgnored private let paths: CloudSyncPaths
    @ObservationIgnored private let locate: @Sendable () -> CloudLocation
    @ObservationIgnored private var started = false
    @ObservationIgnored private var running = false
    @ObservationIgnored private var runAgain = false
    @ObservationIgnored private var scheduled: Task<Void, Never>?
    @ObservationIgnored private var themesWatcher: FileWatcher?
    @ObservationIgnored private var query: NSMetadataQuery?
    @ObservationIgnored private var queryObservers: [NSObjectProtocol] = []
    @ObservationIgnored private var identityObserver: NSObjectProtocol?
    @ObservationIgnored private var lifecycle: AppLifecycle.Observation?
    @ObservationIgnored private var passwordsSynced: Bool?
    /// This launch has noted that sync is off (`stop()`).
    @ObservationIgnored private var paused = false
    /// Turns password sync on and off in order, off the main thread.
    @ObservationIgnored private let keychainQueue = DispatchQueue(label: "vela.cloudsync.keychain", qos: .utility)
    /// Demo mode's stand-in (`AppModel.enableDemoCloudSync()`): passwords
    /// can sync, as in a build signed by Vela's team, but the keychain is
    /// never touched. Set before ``start()``.
    @ObservationIgnored var passwordsStandIn = false

    /// - Parameters:
    ///   - locate: Finds the shared folder (`CloudLocation.iCloud()` in the
    ///     app; a plain folder in tests). Runs off the main thread.
    public init(app: AppModel, paths: CloudSyncPaths, locate: @escaping @Sendable () -> CloudLocation = { CloudLocation.iCloud() }) {
        self.app = app
        self.settings = app.settings
        self.paths = paths
        self.locate = locate
    }

    /// The app's own files, with the last synced copies in a Sync folder
    /// beside them.
    public static func livePaths() -> CloudSyncPaths {
        CloudSyncPaths(
            settings: AppPaths.settingsURL,
            networks: AppPaths.networksURL,
            themes: AppPaths.themesDirectory,
            state: AppPaths.root.appending(path: "Sync", directoryHint: .isDirectory)
        )
    }

    private var isEnabled: Bool { settings[.syncEnabled] }

    /// Starts watching for changes, and syncs if sync is on. Safe to call
    /// more than once.
    public func start() {
        guard !started else { return }
        started = true
        observeSettings()
        observeNetworks()
        lifecycle = AppLifecycle.observe { [weak self] event in
            if event == .becameActive, self?.syncsWhenActive == true { self?.schedule(after: .zero) }
        }
        identityObserver = NotificationCenter.default.addObserver(forName: .NSUbiquityIdentityDidChange, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { [weak self] in self?.schedule(after: .zero) }
        }
        let themes = FileWatcher(directory: paths.themes, latency: 0.5) { _ in
            Task { @MainActor [weak self] in self?.localChange() }
        }
        try? FileManager.default.createDirectory(at: paths.themes, withIntermediateDirectories: true)
        themes.start()
        themesWatcher = themes
        updatePasswordSync()
        schedule(after: .zero)
    }

    /// Syncs now (Settings → iCloud Sync → Sync Now).
    public func syncNow() {
        schedule(after: .zero)
    }

    /// With sync off, finds out whether it's available and whether another
    /// device has shared networks, for the welcome screen's offer. Looks
    /// only at what's in iCloud Drive's folder on this device; nothing is
    /// read or written. Once is enough.
    public func lookForSharedNetworks() {
        guard sharedNetworksFound == nil, !isEnabled else { return }
        let locate = self.locate
        Task {
            let found = await Task.detached(priority: .utility) { () -> (available: Bool, networks: Bool) in
                guard case .folder(let folder, _) = locate() else { return (false, false) }
                let file = folder.appending(path: "networks.json").path(percentEncoded: false)
                return (true, FileManager.default.fileExists(atPath: file))
            }.value
            isAvailable = found.available
            sharedNetworksFound = found.networks
        }
    }

    // MARK: Triggers

    private func observeSettings() {
        withObservationTracking {
            _ = settings.fileRevision
            _ = settings[.syncEnabled]
            _ = settings[.syncNetworks]
            _ = settings[.syncThemes]
            _ = settings[.syncPasswords]
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.updatePasswordSync()
                self.localChange()
                self.observeSettings()
            }
        }
    }

    private func observeNetworks() {
        guard let app else { return }
        withObservationTracking {
            _ = app.networkStore.networks
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in
                self?.localChange()
                self?.observeNetworks()
            }
        }
    }

    private func localChange() {
        guard isEnabled else {
            if state != .off { stop() }
            return
        }
        // Just turned on: syncing, not "Off", through the pause before it.
        if state == .off { state = .syncing }
        schedule(after: localDelay)
    }

    /// Passwords, SASL secrets, channel keys and AI keys sync through
    /// iCloud Keychain with `sync.enabled` and `sync.passwords`. Also run
    /// once at launch with sync off: it's what moves a Mac's secrets out of
    /// the login keychain.
    private func updatePasswordSync() {
        guard !passwordsStandIn else { return }
        let on = isEnabled && settings[.syncPasswords]
        guard on != passwordsSynced, let keychain = app?.keychain else { return }
        passwordsSynced = on
        keychainQueue.async { keychain.setSyncsSecrets(on) }
    }

    /// Whether passwords can sync in this build (it has the keychain group).
    public var canSyncPasswords: Bool { passwordsStandIn || (app?.keychain.canSyncSecrets ?? false) }

    /// Syncs after `delay`, unless another change comes first (then after
    /// that one's delay). A sync already running runs again when it's done.
    private func schedule(after delay: Duration) {
        guard isEnabled else {
            stop()
            return
        }
        scheduled?.cancel()
        scheduled = Task { [weak self] in
            if delay > .zero {
                try? await Task.sleep(for: delay)
                guard !Task.isCancelled else { return }
            }
            self?.run()
        }
    }

    /// Sync turned off: stop listening to iCloud, and note it, so turning
    /// it back on doesn't spread what's removed here meanwhile
    /// (`CloudSync.pause`).
    private func stop() {
        scheduled?.cancel()
        scheduled = nil
        stopQuery()
        if !paused {
            // An empty file, written before sync can be turned back on.
            paused = true
            CloudSync.pause(paths)
        }
        state = .off
        problems = []
    }

    // MARK: Syncing

    private enum Outcome: Sendable {
        case location(CloudLocation)
        case synced(CloudSyncReport, folder: URL)
        case failed(String, folder: URL)
    }

    private func run() {
        guard isEnabled else { return stop() }
        paused = false
        guard !running else {
            runAgain = true
            return
        }
        running = true
        if state != .upToDate { state = .syncing }
        // What's waiting to be saved goes to the file first.
        settings.flush()
        let parts = CloudSync.Parts(networks: settings[.syncNetworks], themes: settings[.syncThemes])
        let paths = self.paths
        let locate = self.locate
        Task {
            let outcome = await Task.detached(priority: .utility) { () -> Outcome in
                let location = locate()
                guard case .folder(let folder, let account) = location else { return .location(location) }
                do {
                    let report = try CloudSync(paths: paths, cloud: folder, account: account).sync(parts)
                    return .synced(report, folder: folder)
                } catch {
                    return .failed(error.localizedDescription, folder: folder)
                }
            }.value
            finish(outcome)
        }
    }

    private func finish(_ outcome: Outcome) {
        running = false
        switch outcome {
        case .location(let location):
            stopQuery()
            folder = nil
            isAvailable = false
            state = location == .unavailable ? .iCloudUnavailable : .notInThisBuild
        case .failed(let message, let folder):
            isAvailable = true
            watchCloud(folder)
            problems = [message]
            state = .upToDate
        case .synced(let report, let folder):
            isAvailable = true
            watchCloud(folder)
            if report.settingsChanged { settings.reload() }
            if report.networksChanged { app?.reloadNetworks() }
            problems = report.problems
            lastSynced = Date()
            state = report.waitingForDownloads ? .downloading : .upToDate
            if report.needsAnotherSync { runAgain = true }
        }
        if !isEnabled { stop() }
        if runAgain {
            runAgain = false
            schedule(after: .milliseconds(500))
        }
    }

    // MARK: iCloud's change notices

    /// Listens for files in the shared folder changing (another device's
    /// sync, an edit in iCloud Drive, a download finishing).
    private func watchCloud(_ folder: URL) {
        self.folder = folder
        guard query == nil, FileManager.default.ubiquityIdentityToken != nil else { return }
        let query = NSMetadataQuery()
        query.searchScopes = [NSMetadataQueryUbiquitousDocumentsScope]
        query.predicate = NSPredicate(format: "%K LIKE '*'", NSMetadataItemFSNameKey)
        for name in [Notification.Name.NSMetadataQueryDidFinishGathering, .NSMetadataQueryDidUpdate] {
            let token = NotificationCenter.default.addObserver(forName: name, object: query, queue: .main) { _ in
                MainActor.assumeIsolated { [weak self] in
                    guard let self, self.isEnabled else { return }
                    self.schedule(after: self.remoteDelay)
                }
            }
            queryObservers.append(token)
        }
        query.start()
        self.query = query
    }

    private func stopQuery() {
        query?.stop()
        query = nil
        for token in queryObservers { NotificationCenter.default.removeObserver(token) }
        queryObservers = []
    }
}

extension AppModel {
    /// Demo mode's iCloud sync (`--icloud`): available, with a folder in
    /// the demo's own temporary folder standing in for iCloud Drive, and
    /// passwords offered as a build signed by Vela's team offers them,
    /// without touching the keychain (the App Store previews show Settings
    /// → iCloud Sync as the App Store edition has it).
    public func enableDemoCloudSync() {
        guard isDemo, cloudSync == nil else { return }
        let root = settings.fileURL.deletingLastPathComponent()
        let cloud = root.appending(path: "iCloud Drive", directoryHint: .isDirectory)
        let paths = CloudSyncPaths(
            settings: settings.fileURL,
            networks: networkStore.fileURL,
            themes: root.appending(path: "Themes", directoryHint: .isDirectory),
            state: root.appending(path: "Sync", directoryHint: .isDirectory)
        )
        let sync = CloudSyncController(app: self, paths: paths) { .folder(cloud, account: "demo") }
        sync.passwordsStandIn = true
        cloudSync = sync
        sync.start()
    }
}
