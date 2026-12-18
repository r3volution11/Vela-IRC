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

    @Test func atMostOneOfferALaunch() {
        let notices = makeNotices()
        notices.update(candidates: [.setupOffer, .contrastOffer(themeID: "dracula")], isCalm: true, now: later(5))
        #expect(notices.shown == .setupOffer)
        notices.answer(.setupOffer, at: later(6))
        // Not the second offer, however long it waits.
        notices.update(candidates: [.contrastOffer(themeID: "dracula")], isCalm: true, now: later(60))
        #expect(notices.shown == nil)
        #expect(!notices.mayShow([.contrastOffer(themeID: "dracula")]))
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
        first.update(candidates: [.contrastOffer(themeID: "dracula")], isCalm: true, now: later(5))
        first.answer(.contrastOffer(themeID: "dracula"), at: later(6))
        #expect(record.isNoticeAnswered("contrastOffer.dracula"))

        // The next launch: not again for Dracula; another theme can offer.
        let next = makeNotices(record)
        next.update(candidates: [.contrastOffer(themeID: "dracula")], isCalm: true, now: later(60))
        #expect(next.shown == nil)
        next.update(candidates: [.contrastOffer(themeID: "other")], isCalm: true, now: later(61))
        #expect(next.shown == .contrastOffer(themeID: "other"))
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

    /// Settings → Appearance showed the offer beside the theme as it was
    /// chosen: the main window never offers it for that theme.
    @Test func theContrastOfferShownInSettingsNeverComesInTheWindow() {
        let record = LaunchRecord.inMemory()
        let notices = makeNotices(record)
        notices.contrastOfferShownInSettings(themeID: "dracula")
        notices.update(candidates: [.contrastOffer(themeID: "dracula")], isCalm: true, now: later(10))
        #expect(notices.shown == nil)
        #expect(!notices.mayShow([.contrastOffer(themeID: "dracula")]))
        // Not at the next launch either.
        let next = makeNotices(record)
        next.update(candidates: [.contrastOffer(themeID: "dracula")], isCalm: true, now: later(10))
        #expect(next.shown == nil)
        // It isn't answered, though: Settings keeps showing it until it is.
        #expect(!next.isAnswered(.contrastOffer(themeID: "dracula")))
    }

    /// A card goes when it no longer applies (the theme changed, history
    /// was turned off), answered or not.
    @Test func aCardGoesWhenItNoLongerApplies() {
        let notices = makeNotices()
        notices.update(candidates: [.contrastOffer(themeID: "dracula")], isCalm: true, now: later(5))
        #expect(notices.shown == .contrastOffer(themeID: "dracula"))
        notices.update(candidates: [], isCalm: true, now: later(6))
        #expect(notices.shown == nil)
        #expect(!notices.isAnswered(.contrastOffer(themeID: "dracula")))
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
}
