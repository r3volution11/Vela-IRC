// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI
import VelaCore

/// What a tile's views know about the tile they're in: which one, whether
/// it's the active one, where it is among the tiles and the window's
/// edges, and whether it hosts the window's accessories (the Activity bell,
/// the tabs). Set by the chat column for each tile it shows.
///
/// Performance: the message list never reads this, so switching tiles runs
/// only the bodies of what does (the header), never a list's or its rows'.
/// A list knows its tile by ``EnvironmentValues/tileID``, which doesn't
/// change.
struct TileContext: Equatable {
    var id: TileID?
    var isActive: Bool
    /// Its place in reading order, and how many tiles there are.
    var index: Int
    var count: Int
    /// The window's edges the tile touches.
    var edges: Edge.Set
    /// It shows what the window has once: the bell (and whether it folds
    /// into the header's More menu), the tabs.
    var hostsAccessories: Bool
    /// One of several tiles on screen, rather than the window's one
    /// conversation: the tab stacks are the window's, above or below the
    /// tiles, and each tile has a header of its own.
    var isTiled = false
    /// The tiles don't fit, so the window shows this one, the active one,
    /// alone (`TileFit`), with a way to the others in its header.
    var isFolded = false
    /// On iPhone, with the on-screen keyboard up for the other tile: this
    /// one is folded to its header (or hidden, when it's empty), a button
    /// that switches to it (`TileFit.keyboardFold`). What's under the
    /// header is out of sight, and out of VoiceOver's reach.
    var isFoldedToHeader = false
    /// Room the header leaves before its title, for the window's buttons
    /// when they sit over it; nil for the usual margin.
    var leadingInset: CGFloat?
    /// Its header is in the window's top strip, so dragging it drags the
    /// window. Only the top row's headers do, and none under tabs.
    var dragsWindow = true

    /// Outside a tile (a view on its own, as tests and previews show one):
    /// the whole window, active.
    static let standalone = TileContext(id: nil, isActive: true, index: 0, count: 1, edges: .all, hostsAccessories: true)

    /// "Tile 2 of 4", for VoiceOver.
    var placeDescription: String { "Tile \(index + 1) of \(count)" }
}

/// What a tile is in the window, apart from whether it's active: what the
/// tile's own body reads (``TileView``), so switching tiles doesn't run it
/// (and remake its message list's view) but only the header's and the
/// small views that show which tile is active.
struct TileRole: Equatable {
    var isTiled: Bool
    var hostsAccessories: Bool
    /// The tile in the window's bottom-trailing corner: the main window's
    /// card shows there, once, where it would beside one conversation
    /// (`WindowNoticeCard`).
    var holdsWindowCard = true

    static let standalone = TileRole(isTiled: false, hostsAccessories: true)
}

/// Whether a tile's motion and media go on. Always in the active tile (and
/// in the window's one conversation); in the others as
/// `navigation.animateOtherTiles` and `navigation.playMediaInOtherTiles`
/// say. Reduce Motion still holds motion still wherever it does.
///
/// Read only by the small views that move (the typing dots, a GIF, a
/// placeholder's pulse, a fade): with both settings on it never changes,
/// so switching tiles runs none of them.
struct TileMotion: Equatable, Sendable {
    /// The typing dots, fades and the room the typing line makes move.
    var animates = true
    /// GIFs loop and videos play.
    var playsMedia = true
    /// A divider is being dragged: media holds its frame until it's let
    /// go, silently. Unlike `playsMedia`, nothing shows it as paused (a
    /// GIF's badge stays as it was): ▶ is for Reduce Motion and a pause
    /// someone chose.
    var holdsForDrag = false
}

extension EnvironmentValues {
    /// The tile these views are in (``TileContext/standalone`` outside one).
    @Entry var tileContext = TileContext.standalone
    /// ``tileContext`` without what changes as tiles are switched.
    @Entry var tileRole = TileRole.standalone
    /// The id of the tile these views are in; nil outside one, where they
    /// take every request as the window's one conversation did. Set apart
    /// from ``tileContext`` so the lists that read it don't run again as
    /// the active tile changes.
    @Entry var tileID: TileID?
    /// How many rendered lines each message list keeps
    /// (`MessageTextCache`): the window's budget, shared by its tiles.
    @Entry var textCacheCapacity = MessageTextCache.capacity(forTiles: 1)
    /// Whether this tile's motion and media go on (``TileMotion``).
    @Entry var tileMotion = TileMotion()
    /// This tile's frame in the tiles' area as it's laid out now: what a
    /// divider drag's effects move from (`TileDragShift`). Set with the
    /// layout itself, so when a drag's rest saves the shares, the effects
    /// start from the new frames in the same update as the tiles move
    /// there, never from the old ones on top of the new.
    @Entry var tileLaidOutFrame: CGRect?
}

/// The keyboard requests of one tile: its message box takes the focus
/// (``focus``, ``typing``) or opens its picker (``picker``) when its count
/// goes up. Each tile's InputBar watches only its own.
@Observable
final class TileRequests {
    var focus = 0
    var typing = 0
    var picker = 0
    /// `AppModel.tileActivations` as the newest focus request was made:
    /// whether another tile became active after it (`TypingGate`).
    @ObservationIgnored var focusStamp = 0
}

/// A jump to a line (a reply's quote, a search result, a notification,
/// Catch Me Up), for the message list showing `bufferID`. Without one, the
/// list that has the line takes it.
public struct LineJump: Equatable, Sendable {
    public var bufferID: BufferID?
    public var lineID: UUID

    public init(bufferID: BufferID?, lineID: UUID) {
        self.bufferID = bufferID
        self.lineID = lineID
    }

    /// Whether the list showing `buffer` takes it.
    func isFor(_ buffer: BufferID) -> Bool {
        bufferID.map { $0 == buffer } ?? true
    }
}
