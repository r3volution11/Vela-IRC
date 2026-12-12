// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing
@testable import VelaCore
import VelaStore

/// Set Up Vela: when the guide starts by itself, where it goes, what Not
/// Now and Done keep, and that each device keeps its own progress.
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

    @Test func aFirstLaunchOpensTheFirstPage() {
        let guide = SetupGuide(record: .inMemory())
        #expect(guide.startAtLaunch(hasNetworks: false))
        #expect(guide.isShowing)
        #expect(guide.step == .start)
        #expect(!guide.canGoBack)
    }

    @Test func itConsidersStartingOncePerLaunch() {
        let guide = SetupGuide(record: .inMemory())
        #expect(guide.startAtLaunch(hasNetworks: false))
        guide.skip()
        // The main window appearing again (a reopened Mac window).
        let again = SetupGuide(record: .inMemory())
        #expect(!again.startAtLaunch(hasNetworks: true))
        #expect(!again.startAtLaunch(hasNetworks: false), "only the launch's first look counts")
    }

    @Test func networksAtLaunchKeepItClosed() {
        let guide = SetupGuide(record: .inMemory())
        #expect(!guide.startAtLaunch(hasNetworks: true))
        #expect(!guide.isShowing)
    }

    // MARK: The paths

    @Test func makeItYoursGoesThroughItsFourPagesToTheEnd() {
        let guide = SetupGuide(record: .inMemory())
        guide.open()
        guide.begin(.look)
        #expect(guide.step == .theme)
        #expect(guide.position?.index == 1 && guide.position?.count == 4)
        guide.next()
        #expect(guide.step == .layout)
        #expect(guide.isDone(.theme))
        #expect(!guide.isDone(.text))
        guide.next()
        guide.next()
        #expect(guide.step == .sidebar)
        guide.next()
        #expect(guide.step == .done)
        #expect(guide.progress.completedPaths == [.look])
        #expect(guide.position == nil)
    }

    @Test func backRetracesThePath() {
        let guide = SetupGuide(record: .inMemory())
        guide.open()
        guide.begin(.look)
        guide.next()
        guide.back()
        #expect(guide.step == .theme)
        guide.back()
        #expect(guide.step == .start)
        #expect(!guide.canGoBack)
    }

    @Test func theEndOffersTheOtherPathAndBackGoesThroughBoth() {
        let guide = SetupGuide(record: .inMemory())
        guide.open()
        guide.begin(.look)
        for _ in 0..<4 { guide.next() }
        guide.begin(.connect)
        #expect(guide.step == .connect)
        guide.back()
        #expect(guide.step == .done)
        guide.back()
        #expect(guide.step == .sidebar)
    }

    @Test func connectIsDoneWhenANetworkIsAdded() {
        let guide = SetupGuide(record: .inMemory())
        guide.open()
        guide.begin(.connect)
        guide.next()
        #expect(guide.step == .done, "skipping the page moves on")
        #expect(!guide.progress.completedPaths.contains(.connect), "but doesn't count as connected")
        guide.back()
        guide.networkAdded()
        #expect(guide.step == .done)
        #expect(guide.progress.completedPaths.contains(.connect))
    }

    @Test func aNetworkAddedElsewhereCountsToo() {
        let guide = SetupGuide(record: .inMemory())
        guide.open()
        guide.begin(.look)
        guide.networkAdded()
        #expect(guide.step == .theme, "it stays where it is")
        #expect(guide.progress.completedPaths.contains(.connect))
    }

    @Test func theListOfPagesJumpsAnywhere() {
        let guide = SetupGuide(record: .inMemory())
        guide.open()
        guide.jump(to: .text)
        #expect(guide.step == .text)
        guide.back()
        #expect(guide.step == .layout)
        guide.jump(to: .connect)
        guide.back()
        #expect(guide.step == .start)
    }

    // MARK: Not Now and Done

    @Test func notNowKeepsItsPlaceAndContinuesThere() {
        let record = LaunchRecord.inMemory()
        let guide = SetupGuide(record: record)
        guide.open()
        guide.begin(.look)
        guide.next()
        guide.skip()
        #expect(!guide.isShowing)
        #expect(guide.progress.outcome == .skipped)
        #expect(guide.canContinue)
        guide.open()
        #expect(guide.step == .layout)
        guide.back()
        #expect(guide.step == .theme, "Back works after resuming")
    }

    @Test func skippingFromTheFirstPageLeavesNothingToContinue() {
        let guide = SetupGuide(record: .inMemory())
        guide.open()
        guide.skip()
        #expect(guide.progress.outcome == .skipped)
        #expect(!guide.canContinue, "Set Up Vela, not Continue Setup")
    }

    @Test func doneStartsOverNextTime() {
        let record = LaunchRecord.inMemory()
        let guide = SetupGuide(record: record)
        guide.open()
        guide.begin(.look)
        for _ in 0..<4 { guide.next() }
        guide.finish()
        #expect(!guide.isShowing)
        #expect(record.setupGuide.outcome == .finished)
        #expect(record.setupGuide.step == nil)
        #expect(!guide.canContinue)
        guide.open()
        #expect(guide.step == .start)
        #expect(guide.progress.completedPaths.isEmpty)
        guide.skip()
        #expect(guide.progress.outcome == .finished, "Not Now after finishing keeps it finished")
    }

    // MARK: Each device's own

    @Test func progressIsKeptInTheDevicesLaunchRecord() {
        var defaults: [String: String] = [:]
        let record = LaunchRecord(read: { defaults[$0] }, write: { defaults[$0] = $1 })
        let guide = SetupGuide(record: record)
        guide.open()
        guide.begin(.look)
        guide.next()
        guide.skip()
        #expect(defaults["Vela.setupGuide.step"] == "layout")
        #expect(defaults["Vela.setupGuide.outcome"] == "skipped")

        // The next launch on this device.
        let next = SetupGuide(record: LaunchRecord(read: { defaults[$0] }, write: { defaults[$0] = $1 }))
        #expect(!next.startAtLaunch(hasNetworks: false), "put off: it doesn't start by itself")
        #expect(next.canContinue)
        next.open()
        #expect(next.step == .layout)
    }

    @Test func aLaunchThatQuitPartWayResumesWhereItWas() {
        let record = LaunchRecord.inMemory()
        let guide = SetupGuide(record: record)
        #expect(guide.startAtLaunch(hasNetworks: false))
        guide.begin(.look)
        guide.next()
        // Quit without Not Now or Done.
        let next = SetupGuide(record: record)
        #expect(next.startAtLaunch(hasNetworks: false))
        #expect(next.step == .layout)
    }

    @Test func nothingIsKeptInSettings() throws {
        // The progress keys are the launch record's, which never syncs:
        // none of them is a settings.json key.
        let keys = ["Vela.setupGuide.outcome", "Vela.setupGuide.step", "Vela.setupGuide.completedPaths", "Vela.setupGuide.upgradeOffer"]
        for key in keys {
            #expect(!SettingsCatalog.all.contains { $0.key == key })
        }
    }

    // MARK: The offer to upgraders

    @Test func anUpgraderFromVela1IsOfferedItOnce() {
        let record = LaunchRecord.inMemory()
        #expect(SetupGuideUpgradeOffer.run(isExistingInstall: true, previousVersion: "1.6.1", record: record, version: "2.0"))
        let guide = SetupGuide(record: record)
        #expect(guide.showsUpgradeOffer)
        guide.dismissUpgradeOffer()
        #expect(!guide.showsUpgradeOffer)
        // Later launches.
        #expect(!SetupGuideUpgradeOffer.run(isExistingInstall: true, previousVersion: "2.0", record: record, version: "2.0.1"))
        #expect(!SetupGuide(record: record).showsUpgradeOffer)
    }

    @Test func takingTheOfferAnswersIt() {
        let record = LaunchRecord.inMemory()
        SetupGuideUpgradeOffer.run(isExistingInstall: true, previousVersion: "1.6.1 Beta 2", record: record, version: "2.0")
        let guide = SetupGuide(record: record)
        guide.acceptUpgradeOffer()
        #expect(guide.isShowing)
        #expect(!guide.showsUpgradeOffer)
        guide.skip()
        #expect(!guide.showsUpgradeOffer, "answered, not shown again")
        #expect(record.setupGuide.upgradeOffer == .answered)
    }

    @Test func newInstallsAndVela2UpgradersAreNotOffered() {
        let fresh = LaunchRecord.inMemory()
        #expect(!SetupGuideUpgradeOffer.run(isExistingInstall: false, previousVersion: nil, record: fresh, version: "2.0"))
        #expect(!SetupGuide(record: fresh).showsUpgradeOffer)
        let beta = LaunchRecord.inMemory()
        #expect(!SetupGuideUpgradeOffer.run(isExistingInstall: true, previousVersion: "2.0 Beta 3", record: beta, version: "2.0"))
        #expect(!SetupGuide(record: beta).showsUpgradeOffer)
    }

    @Test func anInstallFromBeforeWhatsNewCountsAsVela1() {
        let record = LaunchRecord.inMemory()
        #expect(SetupGuideUpgradeOffer.run(isExistingInstall: true, previousVersion: nil, record: record, version: "2.0"))
    }

    @Test func theOfferWaitsWhileTheGuideIsOpen() {
        let record = LaunchRecord.inMemory()
        SetupGuideUpgradeOffer.run(isExistingInstall: true, previousVersion: "1.6.1", record: record, version: "2.0")
        let guide = SetupGuide(record: record)
        guide.open()
        #expect(!guide.showsUpgradeOffer)
    }
}
