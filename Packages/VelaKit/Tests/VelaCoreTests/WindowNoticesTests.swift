// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing
import VelaStore
@testable import VelaCore

/// The main window's cards (`WindowNotices`): once the launch settles, at a
/// calm moment, one at a time, at most one offer a launch, and each answer
/// kept on this device.
@MainActor
struct WindowNoticesTests {
    private let start = Date(timeIntervalSinceReferenceDate: 800_000_000)

    private func makeNotices(_ record: LaunchRecord = .inMemory()) -> WindowNotices {
        let notices = WindowNotices(record: record, version: "2.5.0")
        notices.windowAppeared(at: start)
        return notices
    }

    private func later(_ seconds: TimeInterval) -> Date { start.addingTimeInterval(seconds) }

    @Test func nothingShowsUntilTheLaunchSettles() {
        let notices = makeNotices()
        notices.update(candidates: [.setupOffer], isCalm: true, now: later(1))
        #expect(notices.shown == nil)
        notices.update(candidates: [.setupOffer], isCalm: true, now: later(WindowNotices.settleDelay))
        #expect(notices.shown == .setupOffer)
    }

    @Test func nothingShowsBeforeTheWindowAppears() {
        let notices = WindowNotices(record: .inMemory(), version: "2.5.0")
        notices.update(candidates: [.historyKept], isCalm: true, now: later(60))
        #expect(notices.shown == nil)
    }

    /// Typing, a sheet, the palette: the window says it isn't calm, and the
    /// card waits.
    @Test func waitsForACalmMoment() {
        let notices = makeNotices()
        notices.update(candidates: [.setupOffer], isCalm: false, now: later(10))
        #expect(notices.shown == nil)
        notices.update(candidates: [.setupOffer], isCalm: true, now: later(11))
        #expect(notices.shown == .setupOffer)
        // Showing, it stays though the window is busy again.
        notices.update(candidates: [.setupOffer], isCalm: false, now: later(12))
        #expect(notices.shown == .setupOffer)
    }

    /// An offer that went unanswered (it stopped applying a moment) doesn't
    /// come again the same launch, however long it waits.
    @Test func atMostOneOfferALaunch() {
        let notices = makeNotices()
        notices.update(candidates: [.setupOffer], isCalm: true, now: later(5))
        #expect(notices.shown == .setupOffer)
        notices.update(candidates: [], isCalm: true, now: later(6))
        #expect(notices.shown == nil)
        notices.update(candidates: [.setupOffer], isCalm: true, now: later(60))
        #expect(notices.shown == nil)
        #expect(!notices.mayShow([.setupOffer]))
        // Status still comes.
        #expect(notices.mayShow([.historyKept]))
    }

    /// Lasting app status isn't an offer: it comes whether or not an offer
    /// has, first of all, and the offer after it.
    @Test func statusComesFirstAndDoesNotCountAsTheOffer() {
        let notices = makeNotices()
        notices.update(candidates: [.historyKept, .setupOffer], isCalm: true, now: later(5))
        #expect(notices.shown == .historyKept)
        notices.answer(.historyKept, at: later(6))
        // A quiet moment after an answer, then the offer.
        notices.update(candidates: [.setupOffer], isCalm: true, now: later(7))
        #expect(notices.shown == nil)
        notices.update(candidates: [.setupOffer], isCalm: true, now: later(6 + WindowNotices.settleDelay))
        #expect(notices.shown == .setupOffer)
    }

    @Test func anAnswerSticksOnThisDevice() {
        let record = LaunchRecord.inMemory()
        let first = makeNotices(record)
        first.update(candidates: [.setupOffer], isCalm: true, now: later(5))
        first.answer(.setupOffer, at: later(6))
        #expect(record.isNoticeAnswered("setupGuide.upgradeOffer"))

        // The next launch: not again.
        let next = makeNotices(record)
        next.update(candidates: [.setupOffer], isCalm: true, now: later(60))
        #expect(next.shown == nil)
        #expect(!next.mayShow([.setupOffer]))
    }

    /// An offer left unanswered comes again at the next launch.
    @Test func anUnansweredOfferComesAgainNextLaunch() {
        let record = LaunchRecord.inMemory()
        let first = makeNotices(record)
        first.update(candidates: [.setupOffer], isCalm: true, now: later(5))
        #expect(first.shown == .setupOffer)
        let next = makeNotices(record)
        next.update(candidates: [.setupOffer], isCalm: true, now: later(5))
        #expect(next.shown == .setupOffer)
    }

    /// A card goes when it no longer applies (history was turned off, the
    /// setup guide was opened another way), answered or not.
    @Test func aCardGoesWhenItNoLongerApplies() {
        let notices = makeNotices()
        notices.update(candidates: [.historyKept], isCalm: true, now: later(5))
        #expect(notices.shown == .historyKept)
        notices.update(candidates: [], isCalm: true, now: later(6))
        #expect(notices.shown == nil)
        #expect(!notices.isAnswered(.historyKept))
    }

    // MARK: The history card

    @Test func historyCardForAnUpgraderWhoseHistoryWasKept() {
        let record = LaunchRecord.inMemory()
        record.recordEvent(HistorySaveMigration.keptHistoryEvent, version: "2.5.0")
        #expect(WindowNotices.historyKeptApplies(record: record, historySaved: true, version: "2.5.0"))
    }

    @Test func historyCardOnlyWhileItApplies() {
        // A new install: nothing was kept.
        #expect(!WindowNotices.historyKeptApplies(record: .inMemory(), historySaved: false, version: "2.5.0"))

        let record = LaunchRecord.inMemory()
        record.recordEvent(HistorySaveMigration.keptHistoryEvent, version: "2.5.0")
        // Kept, then turned off since: "Yours is still being saved" isn't true.
        #expect(!WindowNotices.historyKeptApplies(record: record, historySaved: false, version: "2.5.0"))
        // A later version doesn't repeat it.
        #expect(!WindowNotices.historyKeptApplies(record: record, historySaved: true, version: "2.6.0"))
    }

    @Test func historyCardStaysUntilOK() {
        let record = LaunchRecord.inMemory()
        let notices = makeNotices(record)
        notices.update(candidates: [.historyKept], isCalm: true, now: later(5))
        #expect(notices.shown == .historyKept)
        // Still there later, and at the next launch, until it's read.
        notices.update(candidates: [.historyKept], isCalm: false, now: later(600))
        #expect(notices.shown == .historyKept)
        let next = makeNotices(record)
        next.update(candidates: [.historyKept], isCalm: true, now: later(5))
        #expect(next.shown == .historyKept)
        next.answer(.historyKept, at: later(6))
        #expect(record.isNoticeAnswered(HistorySaveMigration.keptHistoryEvent))
        #expect(!next.mayShow([.historyKept]))
    }

    // MARK: The window size's card

    private static let narrowColumns = WindowNotice.sizeSwitch(SizeSwitchOffer(size: .narrow, own: .columns, shown: .grouped))
    private static let mediumColumns = WindowNotice.sizeSwitch(SizeSwitchOffer(size: .medium, own: .columns, shown: .grouped))

    /// It comes of something the person did, so it isn't the launch's one
    /// offer: it shows after another offer, and another can follow it.
    @Test func theSizeCardIsntTheLaunchsOffer() {
        let notices = makeNotices()
        notices.update(candidates: [.setupOffer], isCalm: true, now: later(5))
        notices.answer(.setupOffer, at: later(6))
        notices.update(candidates: [Self.narrowColumns], isCalm: true, now: later(10))
        notices.update(candidates: [Self.narrowColumns], isCalm: true, now: later(11))
        #expect(notices.shown == Self.narrowColumns)
        #expect(notices.mayShow([Self.mediumColumns]))
    }

    /// A second after it applies (and after the window appears), not the
    /// launch's three.
    @Test func theSizeCardWaitsASecond() {
        let notices = makeNotices()
        notices.update(candidates: [Self.narrowColumns], isCalm: true, now: later(0.5))
        notices.update(candidates: [Self.narrowColumns], isCalm: true, now: later(1.2))
        #expect(notices.shown == nil, "a second since it began to apply")
        notices.update(candidates: [Self.narrowColumns], isCalm: true, now: later(1.6))
        #expect(notices.shown == Self.narrowColumns)
    }

    /// Answered for one size and style; another size still asks.
    @Test func eachSizeAndStyleIsAnsweredOnItsOwn() {
        let record = LaunchRecord.inMemory()
        let notices = makeNotices(record)
        notices.update(candidates: [Self.narrowColumns], isCalm: true, now: later(5))
        notices.update(candidates: [Self.narrowColumns], isCalm: true, now: later(7))
        notices.answer(Self.narrowColumns, at: later(8))
        #expect(record.isNoticeAnswered("windowSize.messageStyle.narrow.columns"))
        #expect(!notices.mayShow([Self.narrowColumns]))
        #expect(notices.mayShow([Self.mediumColumns]))
        // The next launch, the same: answered for good on this device.
        let next = makeNotices(record)
        #expect(next.isAnswered(Self.narrowColumns))
        #expect(!next.isAnswered(Self.mediumColumns))
    }

    /// Wider again, it no longer applies: it fades out first, still shown
    /// while it's leaving, then goes once the window says it has faded,
    /// unanswered.
    @Test func theSizeCardGoesWhenTheSizeNoLongerApplies() {
        let record = LaunchRecord.inMemory()
        let notices = makeNotices(record)
        notices.update(candidates: [Self.narrowColumns], isCalm: true, now: later(5))
        notices.update(candidates: [Self.narrowColumns], isCalm: true, now: later(7))
        #expect(notices.shown == Self.narrowColumns)
        #expect(notices.leaving == nil)
        notices.update(candidates: [], isCalm: false, now: later(8))
        #expect(notices.shown == Self.narrowColumns, "fading out")
        #expect(notices.leaving == Self.narrowColumns)
        notices.left(Self.narrowColumns)
        #expect(notices.shown == nil)
        #expect(notices.leaving == nil)
        #expect(!record.isNoticeAnswered(Self.narrowColumns.answerID))
        #expect(record.event(SizeSwitchOffer(size: .narrow, own: .columns, shown: .grouped).timeoutEvent) == nil, "nor timed out")
        // Narrow again: it can come again, after its second.
        notices.update(candidates: [Self.narrowColumns], isCalm: true, now: later(12))
        #expect(notices.shown == nil)
        notices.update(candidates: [Self.narrowColumns], isCalm: true, now: later(14))
        #expect(notices.shown == Self.narrowColumns)
    }

    /// Leaving, it goes for good: applying again meanwhile doesn't hold
    /// it, nor move it, and nothing else comes until it's gone. Answered
    /// meanwhile, it goes at once, as any answered card does.
    @Test func aLeavingSizeCardGoesForGood() {
        let record = LaunchRecord.inMemory()
        let notices = makeNotices(record)
        let tile = TileID()
        let inTile = WindowNotice.sizeSwitch(SizeSwitchOffer(size: .narrow, own: .columns, shown: .grouped, tile: tile))
        notices.update(candidates: [inTile], isCalm: true, now: later(5))
        notices.update(candidates: [inTile], isCalm: true, now: later(7))
        #expect(notices.sizeCardTile == tile)
        notices.update(candidates: [], isCalm: true, now: later(8))
        #expect(notices.leaving == inTile)
        notices.update(candidates: [Self.narrowColumns, Self.mediumColumns], isCalm: true, now: later(20))
        #expect(notices.leaving == inTile, "still leaving")
        #expect(notices.shown == inTile)
        #expect(notices.sizeCardTile == tile, "where it was")
        // Another call to go than its own changes nothing.
        notices.left(Self.mediumColumns)
        #expect(notices.shown == inTile)
        notices.left(inTile)
        #expect(notices.shown == nil)

        notices.update(candidates: [Self.mediumColumns], isCalm: true, now: later(30))
        notices.update(candidates: [Self.mediumColumns], isCalm: true, now: later(32))
        #expect(notices.shown == Self.mediumColumns)
        notices.update(candidates: [], isCalm: true, now: later(33))
        #expect(notices.leaving == Self.mediumColumns)
        notices.answer(Self.mediumColumns, at: later(33.1))
        #expect(notices.shown == nil, "answered, at once")
        #expect(notices.leaving == nil)
        #expect(record.isNoticeAnswered(Self.mediumColumns.answerID))
    }

    /// Gone by itself, unanswered: the first time, it can come again at the
    /// next launch (not this one); the second, it counts as keeping Vela's
    /// pick, for good.
    @Test func aTimeoutCountsTheSecondTime() {
        let record = LaunchRecord.inMemory()
        let notices = makeNotices(record)
        notices.update(candidates: [Self.narrowColumns], isCalm: true, now: later(5))
        notices.update(candidates: [Self.narrowColumns], isCalm: true, now: later(7))
        notices.timedOut(Self.narrowColumns, at: later(15))
        #expect(notices.shown == nil)
        #expect(!record.isNoticeAnswered(Self.narrowColumns.answerID))
        #expect(!notices.mayShow([Self.narrowColumns]), "not again this launch")
        notices.update(candidates: [Self.narrowColumns], isCalm: true, now: later(60))
        #expect(notices.shown == nil)

        let second = makeNotices(record)
        #expect(second.mayShow([Self.narrowColumns]), "again at the next launch")
        second.update(candidates: [Self.narrowColumns], isCalm: true, now: later(5))
        second.update(candidates: [Self.narrowColumns], isCalm: true, now: later(7))
        #expect(second.shown == Self.narrowColumns)
        second.timedOut(Self.narrowColumns, at: later(15))
        #expect(record.isNoticeAnswered(Self.narrowColumns.answerID))
        #expect(!makeNotices(record).mayShow([Self.narrowColumns]))
    }

    /// Two tiles switched alike are one offer; the card follows the one
    /// it's about as the active tile changes.
    @Test func theSizeCardFollowsItsTile() {
        let notices = makeNotices()
        let first = TileID(), second = TileID()
        let inFirst = WindowNotice.sizeSwitch(SizeSwitchOffer(size: .narrow, own: .columns, shown: .grouped, tile: first))
        let inSecond = WindowNotice.sizeSwitch(SizeSwitchOffer(size: .narrow, own: .columns, shown: .grouped, tile: second))
        #expect(inFirst == inSecond)
        notices.update(candidates: [inFirst], isCalm: true, now: later(5))
        notices.update(candidates: [inFirst], isCalm: true, now: later(7))
        #expect(notices.sizeCardTile == first)
        notices.update(candidates: [inSecond], isCalm: false, now: later(8))
        #expect(notices.shown == inSecond)
        #expect(notices.sizeCardTile == second)
        notices.update(candidates: [Self.narrowColumns], isCalm: false, now: later(9))
        #expect(notices.sizeCardTile == nil, "where the window's cards go")
    }
}
