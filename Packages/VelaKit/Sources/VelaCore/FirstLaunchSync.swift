// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Observation
import VelaStore

/// Already Use Vela?: the first launch's question about iCloud sync, before
/// Choose a Nickname, and what follows the answer.
///
/// - **It asks where iCloud is available** (``isOffered``): this build has
///   Vela's iCloud container and someone is signed in with iCloud Drive on.
///   Elsewhere the first launch starts with Choose a Nickname, as before. If
///   iCloud turns out not to be there after all while it's asking, it goes
///   on to Choose a Nickname by itself.
/// - **Sync with iCloud** (``chooseSync()``) turns on `sync.enabled`, and
///   nothing else: the sync itself is `CloudSyncController`'s, whose first
///   sync waits for iCloud's listing of Vela's folder and writes nothing
///   until then, so a new device can't take a folder iCloud hasn't filled in
///   yet for an empty one (#92). The page then waits, however long iCloud
///   takes. Once networks come from iCloud, the guide closes, the first
///   conversation opens, and ``onArrival`` says so (a capsule).
/// - **Set Up This Mac** (or iPhone, or iPad): Choose a Nickname, as before.
///   After Sync with iCloud, sync stays on, and the networks still come over
///   when iCloud sends them.
/// - **What the page says meanwhile** is ``phase``, read from the sync's
///   state, so a launch that quit while waiting picks up where it was.
///   Nothing here is saved: `sync.enabled` is, and the guide's progress.
@MainActor
@Observable
public final class FirstLaunchSync {
    /// Where the answer is.
    public enum Phase: Equatable, Sendable {
        /// Asking: Sync with iCloud or Set Up This Mac.
        case asking
        /// Sync with iCloud chosen: bringing the networks over.
        case bringing
        /// iCloud answered, and has no networks from another device (yet).
        case nothingYet
        /// Sync with iCloud chosen, but iCloud isn't there: no one is signed
        /// in, iCloud Drive is off, or this build has no iCloud container.
        case unavailable
    }

    /// The app it belongs to (`AppModel.firstLaunchSync`).
    @ObservationIgnored weak var app: AppModel?
    /// How long it brings the networks before saying iCloud can take a
    /// while on a new device.
    @ObservationIgnored public var patience: Duration = .seconds(30)
    /// How long after the networks come it opens the first channel, once
    /// it's joined, if the network's console is still what's open.
    @ObservationIgnored public var followsFirstChannelFor: Duration = .seconds(120)
    /// Bringing the networks has taken longer than ``patience``.
    public private(set) var isTakingLong = false
    /// Sync with iCloud was chosen, and the networks aren't here yet.
    public private(set) var isWaiting = false
    /// The networks came from iCloud: the window says so, in a capsule.
    @ObservationIgnored public var onArrival: (@MainActor () -> Void)?
    /// Demo mode: what Sync with iCloud brings, and when
    /// (``AppModel/prepareFirstLaunchSyncDemo(networks:slow:)``).
    @ObservationIgnored var demoArrival: (delay: Duration, bring: @MainActor () -> Void)?

    @ObservationIgnored private var patienceTask: Task<Void, Never>?
    @ObservationIgnored private var demoTask: Task<Void, Never>?
    @ObservationIgnored private var watchingPage = false
    /// The conversation opened on arrival, until its first channel is.
    @ObservationIgnored private var followed: BufferID?
    @ObservationIgnored private var followUntil: ContinuousClock.Instant?

    public init() {}

    // MARK: Asking

    /// Whether a first launch asks Already Use Vela? on this device: iCloud
    /// sync is in this build and looks available (a quick look, for the
    /// main thread as Vela starts).
    public var isOffered: Bool {
        guard let sync = app?.cloudSync else { return false }
        return sync.looksAvailable()
    }

    /// Already Use Vela? is on screen: the first launch's guide, on its
    /// page, whatever it says (asking, found, bringing).
    public var isOnScreen: Bool {
        guard let guide = app?.setupGuide else { return false }
        return guide.isShowing && guide.step == .sync
    }

    /// Whether the empty sidebar's card offers Turn On iCloud Sync: where
    /// iCloud is there and sync is off, but not while Already Use Vela? is
    /// on screen, which asks already. Once it's answered with Set Up This
    /// Mac, or where it isn't shown, the card offers it as before.
    public var sidebarOffersSync: Bool {
        guard let app, let sync = app.cloudSync else { return false }
        return !app.settings[.syncEnabled] && sync.isAvailable == true && !isOnScreen
    }

    /// Another device's networks are in iCloud: the page says so.
    public var networksFound: Bool {
        app?.cloudSync?.sharedNetworksFound == true
    }

    /// Where the answer is, from `sync.enabled` and the sync's state.
    public var phase: Phase {
        guard let app, app.settings[.syncEnabled], let sync = app.cloudSync else { return .asking }
        switch sync.state {
        case .iCloudUnavailable, .notInThisBuild:
            return .unavailable
        case .upToDate where sync.lastSynced != nil && app.sessions.isEmpty:
            return .nothingYet
        case .off, .syncing, .downloading, .upToDate:
            return .bringing
        }
    }

    /// As the page shows: looks for another device's networks in iCloud,
    /// and, while it's still asking, goes on to Choose a Nickname if iCloud
    /// isn't available after all. Sync turned on another way while it's up
    /// (the palette, Settings; the empty sidebar's card doesn't offer it
    /// then, ``sidebarOffersSync``) is an answer too.
    public func pageAppeared() {
        guard let app, let sync = app.cloudSync else { return }
        if phase == .asking { sync.lookForSharedNetworks() }
        watchPage()
    }

    // MARK: Answering

    /// Sync with iCloud: turns iCloud sync on (as the welcome screen's
    /// button and Settings do), and waits for the networks.
    public func chooseSync() {
        guard let app, app.cloudSync != nil else { return }
        app.settings[.syncEnabled] = true
        startWaiting()
    }

    /// Set Up This Mac (or iPhone, or iPad): on to Choose a Nickname. Sync
    /// stays as it is: on, if it was chosen, so the networks still come.
    public func setUpHere() {
        guard let guide = app?.setupGuide, guide.isShowing, guide.step == .sync else { return }
        guide.next()
    }

    // MARK: Waiting

    /// Waits for networks from iCloud, however long they take.
    func startWaiting() {
        guard !isWaiting, let app else { return }
        isWaiting = true
        isTakingLong = false
        patienceTask?.cancel()
        let patience = self.patience
        patienceTask = Task { [weak self] in
            try? await Task.sleep(for: patience)
            guard !Task.isCancelled, let self, self.isWaiting else { return }
            self.isTakingLong = true
        }
        if let demo = demoArrival {
            demoTask = Task { [weak self] in
                try? await Task.sleep(for: demo.delay)
                guard !Task.isCancelled, let self, self.isWaiting else { return }
                demo.bring()
                self.check()
            }
        }
        watchForNetworks(app)
        check()
    }

    private func stopWaiting() {
        isWaiting = false
        isTakingLong = false
        patienceTask?.cancel()
        patienceTask = nil
        demoTask?.cancel()
        demoTask = nil
    }

    private func watchForNetworks(_ app: AppModel) {
        guard isWaiting else { return }
        withObservationTracking {
            _ = app.sessions.count
            _ = app.cloudSync?.broughtNetworks
            _ = app.settings[.syncEnabled]
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in
                guard let self, let app = self.app else { return }
                self.check()
                self.watchForNetworks(app)
            }
        }
    }

    /// The networks came, or sync was turned off meanwhile (Settings →
    /// iCloud Sync), which ends the wait.
    private func check() {
        guard isWaiting, let app else { return }
        guard app.settings[.syncEnabled] else { return stopWaiting() }
        guard !app.sessions.isEmpty, app.cloudSync?.broughtNetworks == true else { return }
        arrive(app)
    }

    /// The networks are here: the guide closes wherever it is (Choose a
    /// Nickname too, after Set Up This Mac: they came with the nickname),
    /// the first conversation opens, and the window says where they came
    /// from.
    private func arrive(_ app: AppModel) {
        stopWaiting()
        let guide = app.setupGuide
        if guide.isShowing, guide.flow == .firstLaunch { guide.finish() }
        if app.selectedBufferID == nil, let first = app.orderedBuffers.first {
            app.select(first)
            follow(first.id, in: app)
        }
        onArrival?()
    }

    /// A new device has only its networks' consoles until they connect: the
    /// first channel opens once it's joined, if the console is still what's
    /// open.
    private func follow(_ console: BufferID, in app: AppModel) {
        guard app.orderedBuffers.first?.kind != .channel else { return }
        followed = console
        followUntil = .now + followsFirstChannelFor
        watchForFirstChannel(app)
    }

    private func watchForFirstChannel(_ app: AppModel) {
        guard let followed, let followUntil else { return }
        guard app.selectedBufferID == followed, ContinuousClock.now < followUntil else {
            self.followed = nil
            return
        }
        if let channel = app.orderedBuffers.first(where: { $0.kind == .channel }) {
            app.select(channel)
            self.followed = nil
            return
        }
        withObservationTracking {
            _ = app.orderedBuffers.count
            _ = app.selectedBufferID
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in
                guard let self, let app = self.app else { return }
                self.watchForFirstChannel(app)
            }
        }
    }

    /// While the page is up: sync turned on (here or another way) waits for
    /// the networks; iCloud turning out not to be available (the full look,
    /// off the main thread, after the quick one) while it's still asking
    /// goes on to Choose a Nickname.
    private func watchPage() {
        guard !watchingPage, let app, let sync = app.cloudSync else { return }
        guard app.setupGuide.isShowing, app.setupGuide.step == .sync else { return }
        if app.settings[.syncEnabled] { startWaiting() }
        if sync.isAvailable == false, phase == .asking { return setUpHere() }
        watchingPage = true
        withObservationTracking {
            _ = app.settings[.syncEnabled]
            _ = sync.isAvailable
            _ = app.setupGuide.step
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in
                self?.watchingPage = false
                self?.watchPage()
            }
        }
    }
}

// MARK: - Demo mode

extension AppModel {
    /// Demo mode's Already Use Vela? (`--setup-guide sync`), on the demo's
    /// stand-in for iCloud Drive (``enableDemoCloudSync()``): with
    /// `networks`, another device's networks are in iCloud, and Sync with
    /// iCloud brings the demo's after two seconds; with `slow`, iCloud never
    /// answers, so the page keeps bringing them; with neither, iCloud has
    /// nothing, and the page says so. Nothing connects, and nothing outside
    /// the demo's own temporary folder is read or written.
    public func prepareFirstLaunchSyncDemo(networks: Bool, slow: Bool) {
        guard isDemo else { return }
        enableDemoCloudSync()
        guard let sync = cloudSync else { return }
        sync.looksAvailable = { true }
        if networks || slow {
            // iCloud hasn't listed the folder yet: the sync waits, as on a
            // new device, and writes nothing.
            sync.startListing = { _, _ in UnansweredListing() }
        }
        if networks {
            sync.showSharedNetworksForDemo()
            firstLaunchSync.demoArrival = (.seconds(2), { [weak self, weak sync] in
                guard let self else { return }
                DemoContent.populate(self)
                sync?.noteNetworksBroughtForDemo()
            })
        }
    }
}

/// Demo mode's iCloud that hasn't listed the folder yet, and never does.
@MainActor
private final class UnansweredListing: CloudListing {
    var paths: Set<String>? { nil }
    func stop() {}
}
