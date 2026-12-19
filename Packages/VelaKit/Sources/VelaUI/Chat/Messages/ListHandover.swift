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
/// tiling starts or ends.
///
/// Tiling starting (the first split) or ending (closing down to one tile)
/// makes the remaining conversation's list anew: its tile's VoiceOver
/// group comes and goes (`TileAccessibility`), and with it the list's
/// identity. Rather than a group around every conversation, the list that
/// goes leaves where it was, and the one that comes opens there
/// (`MessageListView.listOpened`): the same row at the top, or the bottom.
///
/// SwiftUI can bring the new list before the old one goes, or after, so
/// both are covered: a list still shown is asked, a list just gone left
/// its place. Only a list that's tiled where the other wasn't (or the
/// other way round), and only within a moment, takes it: a conversation
/// opened again later opens as `chat.openAt` says.
///
/// One per window (``UIState/listHandover``); a list registers while it's
/// on screen.
@MainActor
final class ListHandover {
    private struct Shown {
        let token: UUID
        let isTiled: Bool
        let place: () -> ReadingPlace?
    }

    private struct Left {
        let isTiled: Bool
        let place: ReadingPlace
        let at: ContinuousClock.Instant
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
        if let old = shown[bufferID], old.isTiled != isTiled {
            handed = old.place()
        } else if let gone = left[bufferID], gone.isTiled != isTiled, now() - gone.at < Self.window {
            handed = gone.place
        }
        left[bufferID] = nil
        let token = UUID()
        shown[bufferID] = Shown(token: token, isTiled: isTiled, place: place)
        return (token, handed)
    }

    /// Whether the list of `bufferID` on screen follows its newest line.
    func isFollowing(_ bufferID: BufferID) -> Bool {
        shown[bufferID]?.place() == .bottom
    }

    /// The list with `token` left the screen, reading at `place`.
    func disappeared(_ bufferID: BufferID, token: UUID, place: ReadingPlace?) {
        guard let list = shown[bufferID], list.token == token else { return }
        shown[bufferID] = nil
        if let place {
            left[bufferID] = Left(isTiled: list.isTiled, place: place, at: now())
        }
    }
}
