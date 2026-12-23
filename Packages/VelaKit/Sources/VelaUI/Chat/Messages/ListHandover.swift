// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import VelaCore

/// Where a message list was reading: following the newest line, or with
/// this row at the top.
enum ReadingPlace: Equatable, Sendable {
    case bottom
    case row(DisplayItemID)
}

/// Hands a message list's reading place to the list made in its place when
/// the layout around it changes, and keeps it for a list folded away.
///
/// Several changes make a conversation's list anew while the conversation
/// stays in the window:
///
/// - Tiling starting (the first split) or ending (closing down to one
///   tile): its tile's VoiceOver group comes and goes
///   (`TileAccessibility`), and with it the list's identity.
/// - The window's layout changing, iPhone's for the Mac's, as a Pro Max
///   turns (`MobileRootView`), or a new text size.
/// - The tiles folding to one, when the window gets too small for them
///   (`TileFit`), and unfolding again: the others' lists go meanwhile.
///
/// Rather than keep every list, the list that goes leaves where it was,
/// and the one that comes opens there (`MessageListView.listOpened`): the
/// same row at the top, or the bottom.
///
/// SwiftUI can bring the new list before the old one goes, or after, so
/// both are covered: a list still shown is asked, a list just gone left
/// its place. A list that went with its conversation still in the window
/// (`stays`) leaves a row it was reading for as long as the conversation
/// is there (`keepOnly(_:)`), and the bottom for a moment. Otherwise only a
/// list that's tiled where the other wasn't (or the other way round), and
/// only within a moment, takes it: a conversation closed, or switched
/// away from, opens again as `chat.openAt` says.
///
/// One per window (``UIState/listHandover``); a list registers while it's
/// on screen.
@MainActor
final class ListHandover {
    private struct Shown {
        let token: UUID
        let isTiled: Bool
        let place: () -> ReadingPlace?
        /// Where the list it replaced was reading.
        let handed: ReadingPlace?
    }

    private struct Left {
        let isTiled: Bool
        let place: ReadingPlace
        let at: ContinuousClock.Instant
        /// Its conversation stayed in the window as the list went.
        let stays: Bool

        /// Whether a list of the conversation, tiled or not, opens at
        /// `place` at `now`.
        func hands(to isTiled: Bool, at now: ContinuousClock.Instant) -> Bool {
            let isRecent = now - at < ListHandover.window
            if stays, case .row = place { return true }
            return isRecent && (stays || isTiled != self.isTiled)
        }
    }

    private var shown: [BufferID: Shown] = [:]
    private var left: [BufferID: Left] = [:]
    private let now: () -> ContinuousClock.Instant

    /// How long a list that went keeps its place for the one coming.
    static let window: Duration = .seconds(1)

    init(now: @escaping () -> ContinuousClock.Instant = { ContinuousClock.now }) {
        self.now = now
    }

    /// A list of `bufferID` came on screen, tiled or not; `place` tells
    /// where it's reading. Returns its token, and where the list it
    /// replaces was reading when tiling started or ended in between.
    func appeared(
        _ bufferID: BufferID,
        isTiled: Bool,
        place: @escaping () -> ReadingPlace?
    ) -> (token: UUID, place: ReadingPlace?) {
        var handed: ReadingPlace?
        if let old = shown[bufferID] {
            // Its list, still on screen: this one is taking its place.
            handed = old.place()
        } else if let gone = left[bufferID], gone.hands(to: isTiled, at: now()) {
            handed = gone.place
        }
        left[bufferID] = nil
        let token = UUID()
        shown[bufferID] = Shown(token: token, isTiled: isTiled, place: place, handed: handed)
        return (token, handed)
    }

    /// Whether the list of `bufferID` on screen follows its newest line.
    func isFollowing(_ bufferID: BufferID) -> Bool {
        shown[bufferID]?.place() == .bottom
    }

    /// The list with `token` left the screen, reading at `place`. `stays`:
    /// its conversation is still in the window, on screen or in a tile.
    /// A list that goes before it has a place of its own, its conversation
    /// still in the window (made for a layout in between as a Pro Max
    /// turns, and folded away at once), leaves the place it was handed.
    func disappeared(_ bufferID: BufferID, token: UUID, place: ReadingPlace?, stays: Bool = false) {
        guard let list = shown[bufferID], list.token == token else { return }
        shown[bufferID] = nil
        if let place = place ?? (stays ? list.handed : nil) {
            left[bufferID] = Left(isTiled: list.isTiled, place: place, at: now(), stays: stays)
        }
    }

    /// The conversations in the window now, on screen or in a tile: the
    /// places of the others are forgotten, so a conversation closed while
    /// its tile was folded away opens again as `chat.openAt` says.
    func keepOnly(_ bufferIDs: Set<BufferID>) {
        left = left.filter { bufferIDs.contains($0.key) }
    }
}
