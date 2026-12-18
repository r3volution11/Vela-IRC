// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Observation
import VelaStore

/// A card in the main window about Vela as a whole, not one conversation:
/// an offer, or app status that lasts until it's read. Notices follow one
/// formula: a sheet asks, a card offers, a capsule tells (CONTRIBUTING.md,
/// Notices). These are the cards.
public enum WindowNotice: Hashable, Sendable {
    /// Lasting app status: Vela kept saving this device's chat history as
    /// it upgraded (``HistorySaveMigration``).
    case historyKept
    /// An offer to someone upgrading from Vela 1: Set Up Vela's Customize
    /// Appearance (``SetupGuide/showsUpgradeOffer``).
    case setupOffer
    /// An offer: the theme in use is kept as its authors designed it, with
    /// lower contrast than Vela recommends in places
    /// (`ThemeAudit.asDesigned`). Per theme.
    case contrastOffer(themeID: String)

    /// An offer, rather than app status: at most one a launch, and answered
    /// once, whatever the answer.
    public var isOffer: Bool {
        switch self {
        case .historyKept: false
        case .setupOffer, .contrastOffer: true
        }
    }

    /// What its answer is stored under (``LaunchRecord/recordNoticeAnswered(_:version:)``).
    /// The setup offer keeps its own record in ``SetupGuide``.
    public var answerID: String {
        switch self {
        case .historyKept: HistorySaveMigration.keptHistoryEvent
        case .setupOffer: "setupGuide.upgradeOffer"
        case .contrastOffer(let id): "contrastOffer.\(id)"
        }
    }
}

/// Which window notice shows, and when: one card at a time, once the
/// launch settles, never while someone is typing or a sheet is up, and at
/// most one offer a launch. Each one's answer is remembered on this device
/// only (``LaunchRecord``), never synced.
///
/// The window says what could show (``update(candidates:isCalm:now:)``);
/// this decides. The card stays until it's answered, or until it no longer
/// applies (the theme changed, history was turned off).
@MainActor
@Observable
public final class WindowNotices {
    /// The card showing, if one is.
    public private(set) var shown: WindowNotice?
    /// Counts answers, so what's worked out from them is again.
    public private(set) var answers = 0

    @ObservationIgnored private let record: LaunchRecord
    @ObservationIgnored private let version: String
    /// When the window first appeared: nothing shows until the launch has
    /// settled (``settleDelay`` later).
    @ObservationIgnored private var windowAppearedAt: Date?
    /// An offer has shown this launch: no other until the next.
    @ObservationIgnored public private(set) var offeredThisLaunch = false
    /// After an answer, the next card waits as long as at launch.
    @ObservationIgnored private var quietUntil: Date?
    /// Contrast offers shown in Settings → Appearance this launch, by
    /// theme id: those never come again in the main window.
    @ObservationIgnored private var contrastSeenInSettings: Set<String> = []

    /// How long after the window appears, or after an answer, before a card.
    public static let settleDelay: TimeInterval = 3

    public init(record: LaunchRecord, version: String) {
        self.record = record
        self.version = version
    }

    /// The main window is on screen: the launch settles from here.
    public func windowAppeared(at now: Date = Date()) {
        if windowAppearedAt == nil { windowAppearedAt = now }
    }

    /// Whether `notice` was answered on this device.
    public func isAnswered(_ notice: WindowNotice) -> Bool {
        _ = answers
        return record.isNoticeAnswered(notice.answerID)
    }

    /// `notice` was answered (any button, OK or Not Now): it goes, for good
    /// on this device.
    public func answer(_ notice: WindowNotice, at now: Date = Date()) {
        record.recordNoticeAnswered(notice.answerID, version: version)
        answers += 1
        if shown == notice { shown = nil }
        quietUntil = now.addingTimeInterval(Self.settleDelay)
    }

    /// Settings → Appearance showed the contrast offer for `themeID`, beside
    /// the theme it's about: the main window never offers it for that theme
    /// (it didn't arrive some other way). Remembered on this device.
    public func contrastOfferShownInSettings(themeID: String) {
        guard contrastSeenInSettings.insert(themeID).inserted else { return }
        record.recordNoticeAnswered(Self.seenInSettingsID(themeID), version: version)
        if shown == .contrastOffer(themeID: themeID) { shown = nil }
    }

    /// Whether Settings has shown the contrast offer for `themeID`.
    public func contrastOfferWasShownInSettings(themeID: String) -> Bool {
        contrastSeenInSettings.contains(themeID) || record.isNoticeAnswered(Self.seenInSettingsID(themeID))
    }

    private static func seenInSettingsID(_ themeID: String) -> String {
        "contrastOffer.\(themeID).seenInSettings"
    }

    /// Works out what shows. `candidates` are the notices that apply now,
    /// in order (status first); `isCalm` says nobody's typing and nothing
    /// is over the window. A card showing stays while it applies, calm or
    /// not; a new one waits for calm, for the launch to settle and for the
    /// quiet after an answer.
    public func update(candidates: [WindowNotice], isCalm: Bool, now: Date = Date()) {
        let open = candidates.filter { !isAnswered($0) && !isSettledInSettings($0) }
        if let shown, !open.contains(shown) {
            self.shown = nil
        }
        guard shown == nil, isCalm, let appeared = windowAppearedAt,
              now.timeIntervalSince(appeared) >= Self.settleDelay,
              quietUntil.map({ now >= $0 }) ?? true else { return }
        guard let next = open.first(where: { !$0.isOffer || !offeredThisLaunch }) else { return }
        if next.isOffer { offeredThisLaunch = true }
        shown = next
    }

    /// Whether one of `candidates` could still show this launch: one not
    /// answered, and status, or an offer while none has shown yet.
    public func mayShow(_ candidates: [WindowNotice]) -> Bool {
        candidates.contains { !isAnswered($0) && !isSettledInSettings($0) && (!$0.isOffer || !offeredThisLaunch) }
    }

    private func isSettledInSettings(_ notice: WindowNotice) -> Bool {
        if case .contrastOffer(let id) = notice { return contrastOfferWasShownInSettings(themeID: id) }
        return false
    }

    // MARK: What applies

    /// The history card applies: Vela kept saving this device's history as
    /// it updated to this version, and it's still saved.
    public static func historyKeptApplies(record: LaunchRecord, historySaved: Bool, version: String) -> Bool {
        historySaved && record.event(HistorySaveMigration.keptHistoryEvent) == version
    }
}
