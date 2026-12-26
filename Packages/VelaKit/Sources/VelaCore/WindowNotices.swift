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
    /// An offer when a window's size has Vela show another message style
    /// than the person's (Vela 2.7's window sizes): "Messages are in Modern
    /// here: Columns needs a wider window", with Keep Columns. Not counted
    /// against the one offer a launch, since it comes of something the
    /// person did (resized the window, turned the iPhone); answered once
    /// for each size and style, and goes by itself after a few moments
    /// (``timedOut(_:at:)``).
    case sizeSwitch(SizeSwitchOffer)

    /// An offer, rather than app status: at most one a launch (but a size's
    /// switch), and answered once, whatever the answer.
    public var isOffer: Bool {
        switch self {
        case .historyKept: false
        case .setupOffer, .sizeSwitch: true
        }
    }

    /// The card for a window's size (``sizeSwitch(_:)``).
    public var isSizeSwitch: Bool {
        if case .sizeSwitch = self { true } else { false }
    }

    /// What its answer is stored under (``LaunchRecord/recordNoticeAnswered(_:version:)``).
    /// The setup offer keeps its own record in ``SetupGuide``.
    public var answerID: String {
        switch self {
        case .historyKept: HistorySaveMigration.keptHistoryEvent
        case .setupOffer: "setupGuide.upgradeOffer"
        case .sizeSwitch(let offer): offer.recordID
        }
    }
}

/// What the size card offers back: in windows (or tiles) `size` wide,
/// Vela shows `shown` (Modern) in place of the person's own `own`
/// (Columns). Answered once on each device for each size and style
/// (``recordID``), the way "when it matters" has it: a first iPhone after
/// a Mac asks again.
public struct SizeSwitchOffer: Hashable, Sendable {
    public var size: WidthClass
    public var own: ChatLayout
    public var shown: ChatLayout
    /// The tile it's about, where the card goes when it's the active one;
    /// not part of what the offer is (two tiles switched alike are one
    /// offer).
    public var tile: TileID?

    public init(size: WidthClass, own: ChatLayout, shown: ChatLayout, tile: TileID? = nil) {
        self.size = size
        self.own = own
        self.shown = shown
        self.tile = tile
    }

    /// "windowSize.messageStyle.narrow.columns".
    public var recordID: String { "windowSize.messageStyle.\(size.rawValue).\(own.rawValue)" }

    /// Recorded the first time the card goes by itself unanswered
    /// (``WindowNotices/timedOut(_:at:)``).
    public var timeoutEvent: String { "\(recordID).timedOut" }

    public static func == (lhs: SizeSwitchOffer, rhs: SizeSwitchOffer) -> Bool {
        lhs.size == rhs.size && lhs.own == rhs.own && lhs.shown == rhs.shown
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(size)
        hasher.combine(own)
        hasher.combine(shown)
    }
}

/// Which window notice shows, and when: one card at a time, once the
/// launch settles, never while someone is typing or a sheet is up, and at
/// most one offer a launch. Each one's answer is remembered on this device
/// only (``LaunchRecord``), never synced.
///
/// The window says what could show (``update(candidates:isCalm:now:)``);
/// this decides. The card stays until it's answered, or until it no longer
/// applies (history was turned off).
///
/// The size card (``WindowNotice/sizeSwitch(_:)``) is the exception that
/// comes of what the person did: it isn't held to one offer a launch, it
/// waits ``sizeSwitchSettle`` (a second) once it applies rather than the
/// launch's three, and unanswered it goes by itself (``timedOut(_:at:)``).
/// No longer applying (Columns back), it fades out first, as when it goes
/// by itself: it's ``leaving`` until the window says it has faded
/// (``left(_:)``).
@MainActor
@Observable
public final class WindowNotices {
    /// The card showing, if one is.
    public private(set) var shown: WindowNotice?
    /// Counts answers, so what's worked out from them is again.
    public private(set) var answers = 0
    /// The tile the size card is in, while it shows: the one it's about
    /// when that's the active tile (``SizeSwitchOffer/tile``), or nil for
    /// where the window's cards go.
    public private(set) var sizeCardTile: TileID?
    /// The size card showing, going because it no longer applies: still
    /// ``shown`` while it fades out, where it is, then gone (``left(_:)``).
    /// It goes for good: applying again meanwhile doesn't hold it, and
    /// nothing is recorded, so it can come again later.
    public private(set) var leaving: WindowNotice?

    @ObservationIgnored private let record: LaunchRecord
    @ObservationIgnored private let version: String
    /// When the window first appeared: nothing shows until the launch has
    /// settled (``settleDelay`` later).
    @ObservationIgnored private var windowAppearedAt: Date?
    /// An offer has shown this launch: no other until the next.
    @ObservationIgnored public private(set) var offeredThisLaunch = false
    /// After an answer, the next card waits as long as at launch.
    @ObservationIgnored private var quietUntil: Date?
    /// When each size card began to apply: it shows a moment after.
    @ObservationIgnored private var sizeSwitchSince: [WindowNotice: Date] = [:]
    /// Size cards that went by themselves this launch: not again until the
    /// next.
    @ObservationIgnored private var timedOutThisLaunch: Set<String> = []

    /// How long after the window appears, or after an answer, before a card.
    public static let settleDelay: TimeInterval = 3
    /// How long a size card waits once its size applies (and after the
    /// window appears): long enough for a resize or a turn to rest.
    public static let sizeSwitchSettle: TimeInterval = 1

    public init(record: LaunchRecord, version: String) {
        self.record = record
        self.version = version
    }

    /// The main window is on screen: the launch settles from here.
    public func windowAppeared(at now: Date = Date()) {
        if windowAppearedAt == nil { windowAppearedAt = now }
    }

    /// Whether `notice` was answered on this device (or, a size card, went
    /// by itself this launch).
    public func isAnswered(_ notice: WindowNotice) -> Bool {
        _ = answers
        return record.isNoticeAnswered(notice.answerID) || timedOutThisLaunch.contains(notice.answerID)
    }

    /// `notice` was answered (any button, OK or Not Now): it goes, for good
    /// on this device.
    public func answer(_ notice: WindowNotice, at now: Date = Date()) {
        record.recordNoticeAnswered(notice.answerID, version: version)
        answers += 1
        if shown == notice { hide() }
        quietUntil = now.addingTimeInterval(Self.settleDelay)
    }

    /// Works out what shows. `candidates` are the notices that apply now,
    /// in order (status first); `isCalm` says nobody's typing and nothing
    /// is over the window. A card showing stays while it applies, calm or
    /// not; a new one waits for calm, for the launch to settle and for the
    /// quiet after an answer. A card that no longer applies goes at once,
    /// but the size card, which fades out first (``leaving``).
    public func update(candidates: [WindowNotice], isCalm: Bool, now: Date = Date()) {
        let open = candidates.filter { !isAnswered($0) }
        if let shown, shown != leaving, !open.contains(shown) {
            if shown.isSizeSwitch { leaving = shown } else { hide() }
        }
        // The size card follows the tile it's about as the active tile
        // changes; going, it stays where it is.
        if let shown, shown != leaving, case .sizeSwitch(let offer)? = open.first(where: { $0 == shown }) {
            moveSizeCard(to: offer.tile)
        }
        // When each size card began to apply, for its moment's wait.
        let sizeCards = Set(open.filter(\.isSizeSwitch))
        sizeSwitchSince = sizeSwitchSince.filter { sizeCards.contains($0.key) }
        for card in sizeCards where sizeSwitchSince[card] == nil { sizeSwitchSince[card] = now }
        guard shown == nil, isCalm, let appeared = windowAppearedAt,
              quietUntil.map({ now >= $0 }) ?? true else { return }
        let next = open.first { notice in
            if notice.isSizeSwitch {
                return now.timeIntervalSince(appeared) >= Self.sizeSwitchSettle
                    && sizeSwitchSince[notice].map { now.timeIntervalSince($0) >= Self.sizeSwitchSettle } == true
            }
            return now.timeIntervalSince(appeared) >= Self.settleDelay && (!notice.isOffer || !offeredThisLaunch)
        }
        guard let next else { return }
        if next.isOffer, !next.isSizeSwitch { offeredThisLaunch = true }
        if case .sizeSwitch(let offer) = next { moveSizeCard(to: offer.tile) }
        shown = next
    }

    private func moveSizeCard(to tile: TileID?) {
        if sizeCardTile != tile { sizeCardTile = tile }
    }

    /// No card shows.
    private func hide() {
        shown = nil
        if leaving != nil { leaving = nil }
    }

    /// The size card that no longer applied has faded out (``leaving``):
    /// it goes, unanswered, and with nothing recorded.
    public func left(_ notice: WindowNotice) {
        guard leaving == notice, shown == notice else { return }
        hide()
    }

    /// Whether one of `candidates` could still show this launch: one not
    /// answered, and status, a size card, or an offer while none has shown
    /// yet.
    public func mayShow(_ candidates: [WindowNotice]) -> Bool {
        candidates.contains { !isAnswered($0) && (!$0.isOffer || $0.isSizeSwitch || !offeredThisLaunch) }
    }

    /// The size card `notice` went by itself, unanswered: it goes, and not
    /// again this launch. The first time records nothing more than that it
    /// happened; the second, in a later launch, counts as keeping what
    /// Vela picked, and it's answered for good on this device.
    public func timedOut(_ notice: WindowNotice, at now: Date = Date()) {
        guard case .sizeSwitch(let offer) = notice else { return }
        if record.event(offer.timeoutEvent) != nil {
            record.recordNoticeAnswered(notice.answerID, version: version)
        } else {
            record.recordEvent(offer.timeoutEvent, version: version)
        }
        timedOutThisLaunch.insert(notice.answerID)
        answers += 1
        if shown == notice { hide() }
        quietUntil = now.addingTimeInterval(Self.settleDelay)
    }

    // MARK: What applies

    /// The history card applies: Vela kept saving this device's history as
    /// it updated to this version, and it's still saved.
    public static func historyKeptApplies(record: LaunchRecord, historySaved: Bool, version: String) -> Bool {
        historySaved && record.event(HistorySaveMigration.keptHistoryEvent) == version
    }
}
