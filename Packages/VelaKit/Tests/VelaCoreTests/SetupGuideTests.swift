// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing
@testable import VelaCore
import VelaStore

/// Set Up Vela: when the guide starts by itself, its four ways through,
/// what Skip and Done keep, and that each device keeps its own progress.
@MainActor
@Suite("Setup guide")
struct SetupGuideTests {
    // MARK: Starting

    @Test func startsByItselfOnlyWithNoNetworksAndNoOutcome() {
        #expect(SetupGuide.startsAtLaunch(hasNetworks: false, progress: SetupGuideProgress()))
        #expect(!SetupGuide.startsAtLaunch(hasNetworks: true, progress: SetupGuideProgress()))
        #expect(!SetupGuide.startsAtLaunch(hasNetworks: false, progress: SetupGuideProgress(outcome: .skipped)))
        #expect(!SetupGuide.startsAtLaunch(hasNetworks: false, progress: SetupGuideProgress(outcome: .finished)))
    }

    /// A first launch asks for a nickname, and that's all: then the
    /// welcome screen.
    @Test func aFirstLaunchAsksForANicknameOnly() {
        let guide = SetupGuide(record: .inMemory())
        #expect(guide.startAtLaunch(hasNetworks: false))
        #expect(guide.isShowing)
        #expect(guide.flow == .firstLaunch)
        #expect(guide.step == .nick)
        #expect(guide.isLastStep)
        #expect(!guide.canGoBack)
        guide.next()
        #expect(!guide.isShowing, "on to the welcome screen")
        #expect(guide.progress.outcome == .finished)
        #expect(guide.progress.completedPaths == [.nick])
    }

    /// Where iCloud is available, a first launch asks Already Use Vela?
    /// first; Set Up This Mac goes on to Choose a Nickname, whose Continue
    /// ends the guide as before. Its pages count no steps.
    @Test func aFirstLaunchWithICloudAsksAboutSyncFirst() {
        let guide = SetupGuide(record: .inMemory())
        #expect(guide.startAtLaunch(hasNetworks: false, asksAboutSync: true))
        #expect(guide.asksAboutSync)
        #expect(guide.flow == .firstLaunch)
        #expect(guide.steps == [.sync, .nick])
        #expect(guide.step == .sync)
        #expect(!guide.isLastStep)
        guide.next()
        #expect(guide.step == .nick)
        #expect(guide.isLastStep)
        #expect(guide.progress.completedPaths == [.sync])
        guide.next()
        #expect(!guide.isShowing)
        #expect(guide.progress.outcome == .finished)
        #expect(guide.progress.completedPaths == [.sync, .nick])
    }

    /// Only the first launch asks: Set Up Vela… and the welcome screen's
    /// ways in never do.
    @Test func onlyTheFirstLaunchAsksAboutSync() {
        #expect(SetupGuideFlow.setUp.steps(asksAboutSync: true) == [.nick, .theme, .layout, .text, .sidebar])
        #expect(SetupGuideFlow.nick.steps(asksAboutSync: true) == [.nick])
        #expect(SetupGuideFlow.look.steps(asksAboutSync: true) == [.theme, .layout, .text, .sidebar])
        let guide = SetupGuide(record: .inMemory())
        guide.open(.setUp)
        #expect(!guide.asksAboutSync)
        #expect(guide.step == .nick)
    }

    /// A launch that quit while Already Use Vela? was up (or after Set Up
    /// This Mac, before Continue) asks again.
    @Test func aLaunchThatQuitOnTheSyncQuestionAsksAgain() {
        var defaults: [String: String] = [:]
        let record = LaunchRecord(read: { defaults[$0] }, write: { defaults[$0] = $1 })
        let guide = SetupGuide(record: record)
        guide.startAtLaunch(hasNetworks: false, asksAboutSync: true)
        #expect(defaults["Vela.setupGuide.step"] == "sync")
        guide.next()
        let next = SetupGuide(record: LaunchRecord(read: { defaults[$0] }, write: { defaults[$0] = $1 }))
        #expect(next.startAtLaunch(hasNetworks: false, asksAboutSync: true))
        #expect(next.step == .sync)
    }

    @Test func itConsidersStartingOncePerLaunch() {
        let guide = SetupGuide(record: .inMemory())
        #expect(!guide.startAtLaunch(hasNetworks: true))
        #expect(!guide.startAtLaunch(hasNetworks: false), "only the launch's first look counts")
        #expect(!guide.isShowing)
    }

    // MARK: The ways through

    @Test func setUpVelaIsTheNicknameThenTheLookPages() {
        let guide = SetupGuide(record: .inMemory())
        guide.open(.setUp)
        #expect(guide.steps == [.nick, .theme, .layout, .text, .sidebar])
        #expect(guide.step == .nick)
        #expect(guide.position == (1, 5))
        guide.next()
        #expect(guide.step == .theme)
        #expect(guide.progress.completedPaths == [.nick])
        guide.back()
        #expect(guide.step == .nick)
        for _ in 0..<5 { guide.next() }
        #expect(!guide.isShowing)
        #expect(guide.progress.completedPaths == [.nick, .look])
    }

    @Test func customizeAppearanceIsTheFourLookPages() {
        let guide = SetupGuide(record: .inMemory())
        guide.open(.look)
        #expect(guide.step == .theme)
        #expect(guide.position == (1, 4))
        #expect(!guide.canGoBack)
        guide.next()
        guide.next()
        #expect(guide.step == .text)
        guide.next()
        #expect(guide.isLastStep)
        guide.next()
        #expect(!guide.isShowing, "back where you were")
        #expect(guide.progress.completedPaths.contains(.look))
    }

    // MARK: Skip, Not Now and Done

    /// The welcome screen's Choose a Nickname: the nickname page alone,
    /// then back.
    @Test func chooseANicknameIsTheNicknameAlone() {
        let guide = SetupGuide(record: .inMemory())
        guide.open(.nick)
        #expect(guide.steps == [.nick])
        #expect(guide.step == .nick)
        #expect(guide.isLastStep)
        guide.next()
        #expect(!guide.isShowing, "back to the welcome screen")
        #expect(guide.progress.completedPaths == [.nick])
    }

    @Test func customizeAppearanceResumesWhereItWasLeft() {
        let record = LaunchRecord.inMemory()
        let guide = SetupGuide(record: record)
        guide.open(.look)
        guide.next()
        guide.skip()
        #expect(guide.progress.outcome == .skipped)
        guide.open(.look)
        #expect(guide.step == .layout)
        // Finished, it starts at the beginning next time.
        guide.next()
        guide.next()
        guide.next()
        #expect(!guide.isShowing)
        guide.open(.look)
        #expect(guide.step == .theme)
    }

    @Test func skippingTheNicknameStillShowsTheWelcomeScreenAfter() {
        let guide = SetupGuide(record: .inMemory())
        guide.startAtLaunch(hasNetworks: false)
        guide.skip()
        #expect(!guide.isShowing)
        #expect(guide.progress.outcome == .skipped, "it doesn't start by itself again")
        #expect(!guide.progress.completedPaths.contains(.nick))
    }

    // MARK: Each device's own

    @Test func progressIsKeptInTheDevicesLaunchRecord() {
        var defaults: [String: String] = [:]
        let record = LaunchRecord(read: { defaults[$0] }, write: { defaults[$0] = $1 })
        let guide = SetupGuide(record: record)
        guide.open(.look)
        guide.next()
        guide.skip()
        #expect(defaults["Vela.setupGuide.step"] == "layout")
        #expect(defaults["Vela.setupGuide.outcome"] == "skipped")

        // The next launch on this device.
        let next = SetupGuide(record: LaunchRecord(read: { defaults[$0] }, write: { defaults[$0] = $1 }))
        #expect(!next.startAtLaunch(hasNetworks: false), "put off: it doesn't start by itself")
        next.open(.look)
        #expect(next.step == .layout)
    }

    @Test func aLaunchThatQuitBeforeAnsweringAsksAgain() {
        let record = LaunchRecord.inMemory()
        let guide = SetupGuide(record: record)
        #expect(guide.startAtLaunch(hasNetworks: false))
        // Quit without Continue or Skip.
        let next = SetupGuide(record: record)
        #expect(next.startAtLaunch(hasNetworks: false))
        #expect(next.step == .nick)
    }

    @Test func nothingIsKeptInSettings() {
        let keys = ["Vela.setupGuide.outcome", "Vela.setupGuide.step", "Vela.setupGuide.completedPaths", "Vela.setupGuide.upgradeOffer"]
        for key in keys {
            #expect(!SettingsCatalog.all.contains { $0.key == key })
        }
    }

    @Test func oldProgressReadsAsNone() {
        // Vela 2's betas kept "start" and "connect".
        let record = LaunchRecord.inMemory(["Vela.setupGuide.step": "connect", "Vela.setupGuide.completedPaths": "look,connect"])
        #expect(record.setupGuide.step == nil)
        #expect(record.setupGuide.completedPaths == [.look])
    }

    // MARK: The offer to upgraders

    @Test func anUpgraderFromVela1IsOfferedItOnce() {
        let record = LaunchRecord.inMemory()
        #expect(SetupGuideUpgradeOffer.run(isExistingInstall: true, previousVersion: "1.6.1", record: record, version: "2.0"))
        let guide = SetupGuide(record: record)
        #expect(guide.showsUpgradeOffer)
        guide.dismissUpgradeOffer()
        #expect(!guide.showsUpgradeOffer)
        #expect(!SetupGuideUpgradeOffer.run(isExistingInstall: true, previousVersion: "2.0", record: record, version: "2.0.1"))
        #expect(!SetupGuide(record: record).showsUpgradeOffer)
    }

    /// They have their nicknames: the offer opens the look pages only.
    @Test func takingTheOfferOpensMakeVelaYours() {
        let record = LaunchRecord.inMemory()
        SetupGuideUpgradeOffer.run(isExistingInstall: true, previousVersion: "1.6.1 Beta 2", record: record, version: "2.0")
        let guide = SetupGuide(record: record)
        guide.acceptUpgradeOffer()
        #expect(guide.isShowing)
        #expect(guide.flow == .look)
        #expect(guide.step == .theme)
        #expect(!guide.showsUpgradeOffer)
        guide.skip()
        #expect(!guide.showsUpgradeOffer, "answered, not shown again")
        #expect(record.setupGuide.upgradeOffer == .answered)
    }

    @Test func newInstallsAndVela2UpgradersAreNotOffered() {
        let fresh = LaunchRecord.inMemory()
        #expect(!SetupGuideUpgradeOffer.run(isExistingInstall: false, previousVersion: nil, record: fresh, version: "2.0"))
        let beta = LaunchRecord.inMemory()
        #expect(!SetupGuideUpgradeOffer.run(isExistingInstall: true, previousVersion: "2.0 Beta 3", record: beta, version: "2.0"))
        #expect(SetupGuideUpgradeOffer.run(isExistingInstall: true, previousVersion: nil, record: .inMemory(), version: "2.0"),
                "an install from before What's New counts as Vela 1")
    }
}
