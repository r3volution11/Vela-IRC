// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing
@testable import VelaCore
import VelaStore

/// Already Use Vela?: a new iPhone's first launch, choosing Sync with
/// iCloud, with a Mac that has shared its settings, networks and a theme.
/// Above all, the new iPhone never changes or removes what's in iCloud:
/// each test compares iCloud's folder, byte for byte, before and after,
/// however late iCloud answers, or if it never does. Then the networks
/// come over, the guide closes and the conversation opens.
///
/// iCloud is a plain folder here, and its listing (`CloudListing`) is
/// answered by hand, as in `CloudSyncControllerTests`.
@MainActor
@Suite("Already Use Vela? (first launch with iCloud sync)")
struct FirstLaunchSyncTests {
    typealias FakeICloud = CloudSyncControllerTests.FakeICloud

    /// Two devices' folders and iCloud's.
    @MainActor
    struct World {
        let folder = FileManager.default.temporaryDirectory.appending(path: "VelaFirstLaunchSync-\(UUID().uuidString)", directoryHint: .isDirectory)
        var cloud: URL { folder.appending(path: "iCloud", directoryHint: .isDirectory) }
        /// Where iCloud's files wait while the iPhone can't see them yet.
        var notHereYet: URL { folder.appending(path: "Not downloaded yet", directoryHint: .isDirectory) }

        /// The Mac, which has synced for a while: a nickname and other
        /// settings, two networks (unless `networks` is false) and a theme
        /// of its own, shared.
        func macHasSynced(networks: Bool = true) throws {
            let mac = folder.appending(path: "mac", directoryHint: .isDirectory)
            let themes = mac.appending(path: "Themes", directoryHint: .isDirectory)
            try FileManager.default.createDirectory(at: themes, withIntermediateDirectories: true)
            try """
            {
              "identity.nick": "doug",
              "identity.alternateNicks": ["doug_"],
              "chat.fontSize": 17,
              "appearance.theme": "Mine",
              "sync.enabled": true
            }

            """.write(to: mac.appending(path: "settings.json"), atomically: true, encoding: .utf8)
            if networks {
                let store = NetworkConfigStore(fileURL: mac.appending(path: "networks.json"))
                store.upsert(NetworkConfig(name: "Libera.Chat", host: "irc.libera.chat", nick: "", autoConnect: false))
                store.upsert(NetworkConfig(name: "OFTC", host: "irc.oftc.net", nick: "", autoConnect: false))
            }
            try "{\"name\": \"Mine\"}".write(to: themes.appending(path: "Mine.json"), atomically: true, encoding: .utf8)
            let paths = CloudSyncPaths(
                settings: mac.appending(path: "settings.json"),
                networks: mac.appending(path: "networks.json"),
                themes: themes,
                state: mac.appending(path: "Sync", directoryHint: .isDirectory)
            )
            _ = try CloudSync(paths: paths, cloud: cloud, account: "test").sync()
        }

        /// Every file in iCloud's folder (hidden ones too), by path.
        func icloud() -> [String: Data] {
            Self.files(in: cloud)
        }

        /// What iCloud's listing says is there.
        func listing() -> Set<String> {
            var paths = Set(icloud().keys)
            for path in paths where path.contains("/") { paths.insert(String(path.prefix { $0 != "/" })) }
            return paths
        }

        static func files(in root: URL) -> [String: Data] {
            let base = root.resolvingSymlinksInPath().path(percentEncoded: false)
            guard let walker = FileManager.default.enumerator(at: root, includingPropertiesForKeys: [.isRegularFileKey]) else { return [:] }
            var files: [String: Data] = [:]
            for case let url as URL in walker {
                guard (try? url.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true else { continue }
                let path = url.resolvingSymlinksInPath().path(percentEncoded: false)
                let relative = String(path.dropFirst(base.count)).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
                files[relative] = try? Data(contentsOf: url)
            }
            return files
        }

        /// iCloud hasn't brought its files to the iPhone yet.
        func takeICloudAway() throws {
            try FileManager.default.moveItem(at: cloud, to: notHereYet)
        }

        /// iCloud brings them.
        func bringICloudBack() throws {
            try FileManager.default.moveItem(at: notHereYet, to: cloud)
        }

        func remove() {
            try? FileManager.default.removeItem(at: folder)
        }
    }

    /// The new iPhone, launched for the first time: no files of its own,
    /// sync off, the guide opened as Vela opens it.
    @MainActor
    struct IPhone {
        let app: AppModel
        let sync: CloudSyncController
        let icloud: FakeICloud
        let arrivals: Counter
        var guide: SetupGuide { app.setupGuide }
        var firstLaunch: FirstLaunchSync { app.firstLaunchSync }
        var root: URL

        /// This device's own files (settings, networks, themes, and the
        /// sync's last copies).
        func files() -> [String: Data] { World.files(in: root) }
    }

    @MainActor
    final class Counter {
        var count = 0
    }

    private func newIPhone(
        in world: World,
        location: CloudLocation? = nil,
        looksAvailable: Bool = true,
        configure: (CloudSyncController) -> Void = { _ in }
    ) async throws -> IPhone {
        let root = world.folder.appending(path: "iphone", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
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
        let cloud = world.cloud
        let sync = CloudSyncController(app: app, paths: paths) { location ?? .folder(cloud, account: "test") }
        sync.localDelay = .milliseconds(50)
        sync.remoteDelay = .milliseconds(50)
        sync.listingSettle = .milliseconds(50)
        sync.looksAvailable = { looksAvailable }
        let icloud = FakeICloud()
        sync.startListing = { icloud.start($0, $1) }
        configure(sync)
        app.cloudSync = sync
        let arrivals = Counter()
        app.firstLaunchSync.onArrival = { arrivals.count += 1 }
        app.firstLaunchSync.patience = .milliseconds(100)
        app.start()
        await app.ready()
        // As Vela opens it (`SetupGuideLaunch.prepare`), with the page up.
        app.setupGuide.startAtLaunch(hasNetworks: !app.networkStore.networks.isEmpty, asksAboutSync: app.firstLaunchSync.isOffered)
        return IPhone(app: app, sync: sync, icloud: icloud, arrivals: arrivals, root: root)
    }

    /// The listing the sync asked for (not the look for networks before it).
    private func syncListing(of iphone: IPhone) async throws -> CloudSyncControllerTests.FakeListing {
        try await waitUntil { !iphone.icloud.listings.isEmpty && iphone.sync.state != .off }
        return try #require(iphone.icloud.listings.last)
    }

    /// iCloud answers at last, with `paths`: the listing the sync is waiting
    /// on now (one it gave up on stays unanswered), until `done`.
    private func iCloudAnswers(_ iphone: IPhone, with paths: Set<String>, until done: @escaping @MainActor () -> Bool) async throws {
        try await waitUntil {
            if let current = iphone.icloud.listings.last, current.paths == nil, !current.stopped { current.answer(paths) }
            return done()
        }
    }

    /// The networks came, the guide closed and the first one's console is
    /// open, and the iPhone has iCloud's settings and theme.
    private func expectArrived(_ iphone: IPhone) async throws {
        try await waitUntil { !iphone.guide.isShowing && iphone.app.sessions.count == 2 }
        #expect(iphone.app.sessions.map(\.config.name) == ["Libera.Chat", "OFTC"])
        #expect(iphone.guide.progress.outcome == .finished)
        #expect(iphone.app.selectedBufferID == iphone.app.sessions.first?.serverBuffer.id, "the conversation opens")
        #expect(iphone.arrivals.count == 1, "a capsule says where they came from")
        #expect(!iphone.firstLaunch.isWaiting)
        try await waitUntil { iphone.app.settings[.chatFontSize] == 17 }
        #expect(iphone.app.settings[.identityNick] == "doug", "the nickname came too: no Choose a Nickname")
        #expect(iphone.files()["Themes/Mine.json"] != nil)
    }

    // MARK: Asking

    @Test func whereICloudIsAvailableTheFirstLaunchAsksFirst() async throws {
        let world = World()
        defer { world.remove() }
        let iphone = try await newIPhone(in: world)
        #expect(iphone.firstLaunch.isOffered)
        #expect(iphone.guide.step == .sync)
        #expect(iphone.guide.steps == [.sync, .nick])
        #expect(iphone.firstLaunch.phase == .asking)
        #expect(!iphone.app.settings[.syncEnabled], "asking turns nothing on")
    }

    @Test func whereICloudIsntAvailableItStartsWithTheNickname() async throws {
        let world = World()
        defer { world.remove() }
        let iphone = try await newIPhone(in: world, looksAvailable: false)
        #expect(!iphone.firstLaunch.isOffered)
        #expect(iphone.guide.step == .nick)
        #expect(iphone.guide.steps == [.nick])
    }

    /// The quick look said yes, the full one (off the main thread) says no:
    /// on to Choose a Nickname, by itself.
    @Test func iCloudMissingAfterAllGoesOnToTheNickname() async throws {
        let world = World()
        defer { world.remove() }
        let iphone = try await newIPhone(in: world, location: .unavailable)
        #expect(iphone.guide.step == .sync)
        iphone.firstLaunch.pageAppeared()
        try await waitUntil { iphone.guide.step == .nick }
        #expect(iphone.guide.isShowing)
        #expect(!iphone.app.settings[.syncEnabled])
    }

    @Test func setUpThisDeviceIsChooseANicknameAsBefore() async throws {
        let world = World()
        defer { world.remove() }
        try world.macHasSynced()
        let before = world.icloud()
        let iphone = try await newIPhone(in: world)
        iphone.firstLaunch.setUpHere()
        #expect(iphone.guide.step == .nick)
        #expect(iphone.guide.isLastStep, "Continue ends the guide")
        #expect(!iphone.app.settings[.syncEnabled])
        #expect(world.icloud() == before)
    }

    // MARK: Sync with iCloud

    /// iCloud answers late: the first sync gives up for now, having written
    /// nothing, says it's taking a while, and once iCloud answers, brings
    /// everything, leaving iCloud exactly as it was.
    @Test func iCloudAnsweringLateBringsEverythingAndChangesNothing() async throws {
        let world = World()
        defer { world.remove() }
        try world.macHasSynced()
        let before = world.icloud()
        let iphone = try await newIPhone(in: world) {
            $0.listingTimeout = .milliseconds(200)
            $0.listingRetry = .milliseconds(300)
        }
        iphone.firstLaunch.pageAppeared()

        iphone.firstLaunch.chooseSync()
        #expect(iphone.app.settings[.syncEnabled])
        #expect(iphone.firstLaunch.phase == .bringing)
        #expect(iphone.guide.isShowing && iphone.guide.step == .sync, "the page waits")
        // Gave up for now (or, if it didn't wait, synced).
        try await waitUntil { iphone.sync.state == .downloading || iphone.sync.lastSynced != nil }
        #expect(world.icloud() == before, "nothing written while iCloud hasn't answered")
        #expect(iphone.app.sessions.isEmpty)
        #expect(iphone.firstLaunch.phase == .bringing, "Downloading from iCloud… is still bringing them")
        try await waitUntil { iphone.firstLaunch.isTakingLong }

        // A later try's listing answers.
        iphone.sync.listingTimeout = .seconds(60)
        try await iCloudAnswers(iphone, with: world.listing()) { !iphone.app.sessions.isEmpty }
        try await expectArrived(iphone)
        #expect(world.icloud() == before, "iCloud is as the Mac left it")
    }

    /// iCloud never answers, and none of its files are on the iPhone yet
    /// (#92's new device): nothing is ever written to it, even once the
    /// person has chosen a nickname here; the page keeps bringing the
    /// networks and says it's taking a while, and Set Up This iPhone still
    /// goes on. When iCloud finally answers, it wins: the nickname chosen
    /// meanwhile gives way to iCloud's, and iCloud is as it was.
    @Test func iCloudThatNeverAnswersIsNeverWrittenTo() async throws {
        let world = World()
        defer { world.remove() }
        try world.macHasSynced()
        let before = world.icloud()
        let listed = world.listing()
        try world.takeICloudAway()
        let iphone = try await newIPhone(in: world) {
            $0.listingTimeout = .milliseconds(100)
            $0.listingRetry = .milliseconds(100)
        }

        iphone.firstLaunch.chooseSync()
        // Gave up for now (or, if it didn't wait, synced).
        try await waitUntil { iphone.sync.state == .downloading || iphone.sync.lastSynced != nil }
        #expect(iphone.firstLaunch.phase == .bringing)
        try await waitUntil { iphone.firstLaunch.isTakingLong }

        // Set Up This iPhone, then a nickname, as Choose a Nickname saves it.
        iphone.firstLaunch.setUpHere()
        #expect(iphone.guide.step == .nick)
        #expect(iphone.app.settings[.syncEnabled], "sync stays on: the networks still come")
        iphone.app.settings[.identityNick] = "newphone"
        iphone.guide.next()
        #expect(!iphone.guide.isShowing, "on to the welcome screen")
        // Asked, gave up and asked again, several times over, with a
        // nickname of its own to share all the while.
        let asked = iphone.icloud.listings.count
        let synced = iphone.sync.lastSynced
        try await waitUntil { iphone.icloud.listings.count >= asked + 3 || iphone.sync.lastSynced != synced }
        #expect(World.files(in: world.cloud).isEmpty, "nothing made in iCloud's folder")
        #expect(iphone.files()["Sync/settings.base.json"] == nil, "no sync has happened")
        #expect(iphone.firstLaunch.isWaiting)

        // At last.
        try world.bringICloudBack()
        iphone.sync.listingTimeout = .seconds(60)
        try await iCloudAnswers(iphone, with: listed) { iphone.app.sessions.count == 2 && iphone.arrivals.count > 0 }
        #expect(iphone.arrivals.count == 1)
        #expect(iphone.app.selectedBufferID == iphone.app.sessions.first?.serverBuffer.id)
        try await waitUntil { iphone.app.settings[.identityNick] == "doug" }
        #expect(world.icloud() == before, "the first sync takes iCloud's side")
    }

    /// iCloud lists the Mac's files but hasn't downloaded them to the
    /// iPhone: they're waited for, and no copy of the iPhone's own is made
    /// in their place.
    @Test func filesICloudListsButHasntBroughtAreWaitedFor() async throws {
        let world = World()
        defer { world.remove() }
        try world.macHasSynced()
        let before = world.icloud()
        let listed = world.listing()
        try world.takeICloudAway()
        let iphone = try await newIPhone(in: world)

        iphone.firstLaunch.chooseSync()
        let listing = try await syncListing(of: iphone)
        listing.answer(listed)
        try await waitUntil { iphone.sync.state == .downloading }
        #expect(World.files(in: world.cloud).isEmpty, "nothing made in iCloud's folder")
        #expect(iphone.firstLaunch.phase == .bringing)

        try world.bringICloudBack()
        // iCloud's change notice, once the download is done.
        listing.answer(listed)
        try await expectArrived(iphone)
        #expect(world.icloud() == before)
    }

    /// The #92 race: iCloud's first listing comes back empty while the
    /// Mac's files are on their way. The new iPhone, with nothing of its
    /// own, makes no shared copies to take their place (which, renamed by
    /// iCloud, reset settings and removed themes on other devices); the
    /// page says there's nothing yet, with no dead end; and when the files
    /// arrive, they come over.
    @Test func anEmptyLookingICloudIsNeverFilledWithThisDevicesDefaults() async throws {
        let world = World()
        defer { world.remove() }
        try world.macHasSynced()
        let before = world.icloud()
        let listed = world.listing()
        try world.takeICloudAway()
        let iphone = try await newIPhone(in: world)

        iphone.firstLaunch.chooseSync()
        let listing = try await syncListing(of: iphone)
        listing.answer([])
        try await waitUntil { iphone.firstLaunch.phase == .nothingYet }
        #expect(World.files(in: world.cloud).isEmpty, "no settings.json, networks.json or Themes of the iPhone's")
        #expect(iphone.guide.step == .sync, "the page stays, offering Set Up This iPhone")
        #expect(iphone.firstLaunch.isWaiting, "and still watches for the networks")

        try world.bringICloudBack()
        listing.answer(listed)
        try await expectArrived(iphone)
        #expect(world.icloud() == before)
    }

    /// The Mac shares settings and a theme but no networks (its Networks
    /// switch off): they come over, the page says there are no networks
    /// yet, and Set Up This iPhone goes on to Choose a Nickname, with
    /// iCloud's nickname in it.
    @Test func noNetworksInICloudOffersToSetUpThisDevice() async throws {
        let world = World()
        defer { world.remove() }
        try world.macHasSynced(networks: false)
        let before = world.icloud()
        let iphone = try await newIPhone(in: world)

        iphone.firstLaunch.chooseSync()
        let listing = try await syncListing(of: iphone)
        listing.answer(world.listing())
        try await waitUntil { iphone.firstLaunch.phase == .nothingYet }
        #expect(iphone.app.settings[.chatFontSize] == 17)
        #expect(iphone.app.settings[.identityNick] == "doug")
        #expect(world.icloud() == before)
        #expect(iphone.arrivals.count == 0)

        iphone.firstLaunch.setUpHere()
        #expect(iphone.guide.step == .nick)
    }

    /// Sync with iCloud with no one signed in (or iCloud Drive off): the
    /// page says what to do, and Set Up This iPhone still goes on.
    @Test func chosenWithoutICloudSaysWhatToDo() async throws {
        let world = World()
        defer { world.remove() }
        let iphone = try await newIPhone(in: world, location: .unavailable)
        iphone.firstLaunch.chooseSync()
        try await waitUntil { iphone.firstLaunch.phase == .unavailable }
        #expect(iphone.guide.step == .sync)
        iphone.firstLaunch.setUpHere()
        #expect(iphone.guide.step == .nick)
        #expect(World.files(in: world.cloud).isEmpty)
    }

    /// Sync turned on another way while the page is up (the palette,
    /// Settings) is an answer too: the page brings the networks, and
    /// closes once they're here.
    @Test func syncTurnedOnAnotherWayIsAnAnswerToo() async throws {
        let world = World()
        defer { world.remove() }
        try world.macHasSynced()
        let before = world.icloud()
        let iphone = try await newIPhone(in: world)
        iphone.firstLaunch.pageAppeared()
        iphone.app.settings[.syncEnabled] = true
        try await waitUntil { iphone.firstLaunch.isWaiting }
        #expect(iphone.firstLaunch.phase == .bringing)
        let listing = try await syncListing(of: iphone)
        listing.answer(world.listing())
        try await expectArrived(iphone)
        #expect(world.icloud() == before)
    }

    /// Turned off in Settings while it waits: the wait ends, and the page
    /// asks again.
    @Test func turningSyncOffEndsTheWait() async throws {
        let world = World()
        defer { world.remove() }
        let iphone = try await newIPhone(in: world)
        iphone.firstLaunch.chooseSync()
        #expect(iphone.firstLaunch.isWaiting)
        iphone.app.settings[.syncEnabled] = false
        try await waitUntil { !iphone.firstLaunch.isWaiting }
        #expect(iphone.firstLaunch.phase == .asking)
    }

    /// A new device has only its networks' consoles until they connect:
    /// the first channel opens once it's joined, if the console is still
    /// what's open.
    @Test func theFirstChannelOpensOnceItsJoined() async throws {
        let world = World()
        defer { world.remove() }
        try world.macHasSynced()
        let iphone = try await newIPhone(in: world)
        iphone.firstLaunch.chooseSync()
        let listing = try await syncListing(of: iphone)
        listing.answer(world.listing())
        try await expectArrived(iphone)

        let channel = try #require(iphone.app.sessions.first).ensureBuffer(name: "#vela", kind: .channel, persist: false)
        try await waitUntil { iphone.app.selectedBufferID == channel.id }
    }

    // MARK: The empty sidebar's card

    /// The empty sidebar's Turn On iCloud Sync is left out while Already
    /// Use Vela? is on screen, asking or found (and once Sync is chosen,
    /// sync is on): the page asks already. Answered with Set Up, or where
    /// the page isn't shown, the card offers it as before.
    @Test func theSidebarDoesntOfferSyncWhileThePageAsks() async throws {
        let world = World()
        defer { world.remove() }
        try world.macHasSynced()
        let iphone = try await newIPhone(in: world)
        iphone.firstLaunch.pageAppeared()
        try await waitUntil { iphone.sync.isAvailable == true && iphone.firstLaunch.networksFound }
        #expect(iphone.firstLaunch.isOnScreen)
        #expect(!iphone.firstLaunch.sidebarOffersSync, "asking, with another device's networks found")

        iphone.firstLaunch.setUpHere()
        #expect(iphone.guide.step == .nick)
        #expect(!iphone.firstLaunch.isOnScreen)
        #expect(iphone.firstLaunch.sidebarOffersSync, "answered with Set Up: offered as before")
        iphone.guide.finish()
        #expect(iphone.firstLaunch.sidebarOffersSync, "and after the guide")
    }

    @Test func theSidebarOffersSyncWhereThePageIsntShown() async throws {
        let world = World()
        defer { world.remove() }
        let iphone = try await newIPhone(in: world, looksAvailable: false)
        #expect(iphone.guide.step == .nick)
        iphone.sync.lookForSharedNetworks()
        try await waitUntil { iphone.sync.isAvailable == true }
        #expect(!iphone.firstLaunch.isOnScreen)
        #expect(iphone.firstLaunch.sidebarOffersSync)
    }

    @Test func theSidebarDoesntOfferSyncWhileThePageBrings() async throws {
        let world = World()
        defer { world.remove() }
        let iphone = try await newIPhone(in: world)
        iphone.firstLaunch.pageAppeared()
        try await waitUntil { iphone.sync.isAvailable == true }
        iphone.firstLaunch.chooseSync()
        #expect(iphone.firstLaunch.phase == .bringing)
        #expect(!iphone.firstLaunch.sidebarOffersSync)
    }

    // MARK: Finding another device's networks

    /// With sync off, the page learns from iCloud's listing that another
    /// device's networks are there before any of iCloud's files are on this
    /// device, reading and writing nothing.
    @Test func iCloudsListingSaysNetworksAreThere() async throws {
        let world = World()
        defer { world.remove() }
        try world.macHasSynced()
        let listed = world.listing()
        try world.takeICloudAway()
        let iphone = try await newIPhone(in: world)

        iphone.firstLaunch.pageAppeared()
        try await waitUntil { iphone.sync.sharedNetworksFound == false && iphone.icloud.listings.count == 1 }
        #expect(!iphone.firstLaunch.networksFound)
        let look = try #require(iphone.icloud.listings.first)
        look.answer(listed)
        #expect(iphone.firstLaunch.networksFound)
        #expect(look.stopped, "once found, it stops asking")
        #expect(iphone.sync.state == .off)
        #expect(World.files(in: world.cloud).isEmpty)
    }
}
