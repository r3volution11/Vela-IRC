// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import VelaStore

// What's selected and what's on screen.
//
// The window shows one conversation, or with tiles several at once
// (``AppModel/tileGroup``; the layouts are in Tiles/). One of them is
// active: ``AppModel/selectedBufferID`` is always the active tile's
// conversation, so everything that acts on "the current conversation"
// (⌘W, the member list, AppleScript, Siri, Catch Me Up) acts on it.
//
// Every tile on screen counts as being read, as a conversation scrolled
// up does: its lines aren't unread, don't go to Activity and don't notify,
// and its read marker keeps up. So "on screen" is a set
// (``AppModel/shownBufferIDs``), and one function, `setScreen`, changes
// it, the selection and the tiles together; `screenChanged` then does
// what arriving on and leaving the screen do: a conversation leaving is
// read to its newest line, and one arriving gets its New marker and is
// read. Switching between tiles on screen changes neither.
//
// Without tiles (or with tiling off, `TilingFeature`) the screen is the
// selected conversation alone, and all of this works as it always has.
extension AppModel {
    // MARK: Reading

    /// The active tile: the group's while it's shown, otherwise the one
    /// tile the window shows the selected conversation in.
    public var activeTileID: TileID {
        if let group = tileGroup, group.isShown { return group.layout.activeTileID }
        return soloTileID
    }

    /// The tiles on screen, in reading order: the group's while it's
    /// shown, otherwise one tile with the selected conversation (or none).
    public var screenTiles: [Tile] {
        if let group = tileGroup, group.isShown { return group.layout.tiles }
        return [Tile(id: soloTileID, bufferID: selectedBufferID)]
    }

    /// Whether the tile group is on screen (not parked, not absent).
    public var areTilesShown: Bool { tileGroup?.isShown == true }

    /// Whether `id` is on screen, in a tile or as the one conversation,
    /// whether or not the window is active.
    public func isShown(_ id: BufferID) -> Bool {
        shownBufferIDs.contains(id)
    }

    /// Whether `id` is in a tile, shown or parked.
    public func isTiled(_ id: BufferID) -> Bool {
        tiledBufferIDs.contains(id)
    }

    /// The conversations on screen, in reading order.
    var screenBufferIDs: [BufferID] {
        if let group = tileGroup, group.isShown {
            if tilesFolded { return group.layout.activeTile.bufferID.map { [$0] } ?? [] }
            return group.layout.bufferIDs
        }
        return selectedBufferID.map { [$0] } ?? []
    }

    // MARK: SessionHost

    public func isBufferVisible(_ id: BufferID) -> Bool {
        isWindowActive && isShown(id)
    }

    /// Where replies with no conversation of their own go (WHOIS, CTCP,
    /// FAIL, an INVITE): the active tile's conversation if it's on
    /// `session`, else the most recently active tile on screen that is.
    public func activeBuffer(in session: NetworkSession) -> BufferModel? {
        if let id = selectedBufferID, id.networkID == session.id { return session.buffer(id: id) }
        guard let group = tileGroup, group.isShown else { return nil }
        for tileID in group.layout.activationOrder {
            if let id = group.layout.tile(tileID)?.bufferID, id.networkID == session.id, let buffer = session.buffer(id: id) {
                return buffer
            }
        }
        return nil
    }

    // MARK: Selecting

    /// Shows `buffer`: in its tile, if it's in one (showing parked tiles
    /// again); in place of the active tile's conversation while tiles are
    /// shown; otherwise on its own.
    public func select(_ buffer: BufferModel) {
        let id = buffer.id
        if var group = tileGroup {
            if let tile = group.layout.tile(showing: id) {
                guard !group.isShown || group.layout.activeTileID != tile.id || selectedBufferID != id else { return }
                group.isShown = true
                group.layout.activate(tile.id)
                setScreen(selection: id, group: group, arriving: buffer)
                return
            }
            if group.isShown {
                group.layout.show(id, in: group.layout.activeTileID)
                setScreen(selection: id, group: group, arriving: buffer)
                return
            }
        }
        guard selectedBufferID != id else { return }
        setScreen(selection: id, group: tileGroup, arriving: buffer)
    }

    /// Selects nothing, for a page that isn't a conversation (Discover),
    /// parking the tiles if they're shown. What leaves the screen is read
    /// to its newest line.
    public func clearSelection() {
        if var group = tileGroup, group.isShown {
            group.isShown = false
            setScreen(selection: nil, group: group)
            return
        }
        guard selectedBuffer != nil else { return }
        setScreen(selection: nil, group: tileGroup)
    }

    // MARK: Tiles

    /// Splits the active tile along `edge` (Split Right, Split Down),
    /// with `buffer` (or nothing) in the new tile, which becomes active.
    /// The first split makes the group, the one conversation on screen
    /// keeping its tile. A conversation already in a tile is selected
    /// there instead. Returns the new tile; nil at ``tileLimit``.
    @discardableResult
    public func split(_ edge: TileEdge = .trailing, showing buffer: BufferModel? = nil, beside tile: TileID? = nil) -> TileID? {
        if let buffer, tileGroup?.layout.tile(showing: buffer.id) != nil {
            select(buffer)
            return nil
        }
        var group = tileGroup ?? TileGroup(layout: TileLayout(solo: Tile(id: soloTileID, bufferID: selectedBufferID)))
        // Parked tiles come back first, as they were.
        group.isShown = true
        let new = Tile(bufferID: buffer?.id)
        let target = tile.flatMap { group.layout.tile($0)?.id } ?? group.layout.activeTileID
        guard group.layout.split(target, edge: edge, adding: new, limit: tileLimit) else { return nil }
        // The one tile is the group's now; the window's own tile, for when
        // the group is parked, is another.
        if tileGroup == nil { soloTileID = TileID() }
        setScreen(selection: buffer?.id, group: group, arriving: buffer)
        return new.id
    }

    /// Whether another tile fits: the split commands are disabled at the
    /// limit.
    public var canAddTile: Bool {
        (tileGroup?.layout.count ?? 1) < tileLimit
    }

    /// `buffer` in tile `id`, in place of what it showed, and that tile
    /// active (a drop on a tile's middle; the empty tile's choice). A
    /// conversation already in another tile is selected there instead.
    public func show(_ buffer: BufferModel, inTile id: TileID) {
        guard var group = tileGroup, group.isShown, group.layout.tile(id) != nil else {
            select(buffer)
            return
        }
        if let other = group.layout.tile(showing: buffer.id), other.id != id {
            select(buffer)
            return
        }
        group.layout.show(buffer.id, in: id)
        group.layout.activate(id)
        setScreen(selection: buffer.id, group: group, arriving: buffer)
    }

    /// A conversation dropped on tile `target` (dragged from a tab or the
    /// sidebar, or a tile's own tab): on an edge, it takes that side of the
    /// tile (moving its tile there, if it's in one); in the middle, it
    /// swaps places with the tile, or without a tile of its own, shows
    /// there instead. Without tiles, the window's one tile is the target.
    public func drop(_ buffer: BufferModel, on target: TileID, at drop: TileDrop) {
        let tiled = tileGroup?.layout.tile(showing: buffer.id)
        switch drop {
        case .edge(let edge):
            if let tiled, tileGroup?.isShown == true {
                guard tiled.id != target else { return }
                moveTile(tiled.id, to: edge, of: target)
                activateTile(tiled.id)
            } else if tiled != nil {
                select(buffer)
            } else {
                split(edge, showing: buffer, beside: target)
            }
        case .middle:
            if let tiled, tileGroup?.isShown == true {
                guard tiled.id != target else { return }
                swapTiles(tiled.id, target)
                activateTile(tiled.id)
            } else if tileGroup?.isShown == true {
                show(buffer, inTile: target)
            } else {
                select(buffer)
            }
        }
    }

    /// ⌘1–⌘6 while the tiles are on screen: tile `number` in reading order.
    /// False when there's no such tile, or the tiles aren't on screen.
    @discardableResult
    public func activateTile(number: Int) -> Bool {
        guard let group = tileGroup, group.isShown, group.layout.tiles.indices.contains(number - 1) else { return false }
        activateTile(group.layout.tiles[number - 1].id)
        return true
    }

    /// Tile Tab Stack: a network's conversations in tiles, as many as fit,
    /// in the order of its tabs (channels, then private conversations, the
    /// console last), in place of any tiles the window had. The one on
    /// screen, if it's among them, stays active. False with fewer than two.
    @discardableResult
    public func tileTabStack(_ session: NetworkSession) -> Bool {
        let buffers = Array((session.buffers + [session.serverBuffer]).prefix(tileLimit))
        guard buffers.count >= 2, tileLimit >= 2 else { return false }
        let activeBuffer = buffers.first { $0.id == selectedBufferID } ?? buffers[0]
        var layout = TileLayout(solo: Tile(id: soloTileID, bufferID: buffers[0].id))
        for buffer in buffers.dropFirst() {
            _ = layout.split(layout.tiles.last!.id, edge: .trailing, adding: Tile(bufferID: buffer.id), limit: tileLimit)
        }
        layout.arrange(buffers.count >= 4 ? .grid : .sideBySide)
        if let tile = layout.tile(showing: activeBuffer.id) { layout.activate(tile.id) }
        soloTileID = TileID()
        setScreen(selection: activeBuffer.id, group: TileGroup(layout: layout), arriving: activeBuffer)
        return true
    }

    /// Open in New Tile: `buffer` beside the active tile.
    @discardableResult
    public func openInNewTile(_ buffer: BufferModel) -> TileID? {
        split(.trailing, showing: buffer)
    }

    /// Makes tile `id` the active one (showing the tiles if they're parked).
    public func activateTile(_ id: TileID) {
        guard var group = tileGroup, group.layout.tile(id) != nil,
              !group.isShown || group.layout.activeTileID != id
        else { return }
        group.isShown = true
        group.layout.activate(id)
        setScreen(selection: nil, group: group)
    }

    /// Next Tile and Previous Tile, in reading order, wrapping around.
    public func selectAdjacentTile(forward: Bool) {
        guard let group = tileGroup, group.isShown,
              let next = group.layout.adjacent(to: group.layout.activeTileID, forward: forward)
        else { return }
        activateTile(next)
    }

    /// Close Tile: takes tile `id` away, keeping its conversation open.
    /// The tile active before it takes over; down to one tile, the window
    /// untiles. Beside an empty tile, the last other one, the empty tile
    /// goes instead: the window untiles to `id`'s conversation, rather than
    /// to nothing. Returns what puts it back (``reinsertTile(_:)``).
    @discardableResult
    public func closeTile(_ id: TileID) -> TileReinsertion? {
        if let layout = tileGroup.flatMap({ $0.isShown ? $0.layout : nil }), layout.count == 2,
           layout.tile(id)?.bufferID != nil,
           let other = layout.tiles.first(where: { $0.id != id }), other.bufferID == nil {
            return removeTile(other.id, selection: selectedBufferID)
        }
        return removeTile(id, selection: selectedBufferID)
    }

    /// Puts a closed tile back where it was (undo), in the tiles it came
    /// from, shown or parked as they are. Its conversation, if it has gone
    /// or is in another tile now, isn't: the tile comes back empty. False
    /// at ``tileLimit``, or when those tiles have gone: untiled since (or
    /// parked as they went down to one), or others made in their place.
    @discardableResult
    public func reinsertTile(_ reinsertion: TileReinsertion) -> Bool {
        var reinsertion = reinsertion
        let existing = tileGroup
        guard var group = groupToReinsert(reinsertion) else { return false }
        if let id = reinsertion.tile.bufferID, group.layout.tile(showing: id) != nil || buffer(for: id) == nil {
            reinsertion.tile.bufferID = nil
        }
        guard group.layout.reinsert(reinsertion, limit: tileLimit) else { return false }
        if existing == nil { soloTileID = TileID() }
        group.isShown = group.isShown || reinsertion.wasActive
        setScreen(selection: selectedBufferID, group: group)
        return true
    }

    /// The tiles a closed tile goes back into: the window's, if they're the
    /// ones it came from. Taking it out untiled the tiles on screen, they
    /// tile again while the window's one tile is still the one left,
    /// showing what it did. Otherwise none: it's never put in tiles made of
    /// whatever is on screen on its own.
    private func groupToReinsert(_ reinsertion: TileReinsertion) -> TileGroup? {
        guard let id = reinsertion.groupID else { return nil }
        if let group = tileGroup { return group.id == id ? group : nil }
        guard let left = reinsertion.tileLeft, soloTileID == left.id, selectedBufferID == left.bufferID else { return nil }
        return TileGroup(id: id, layout: TileLayout(solo: left))
    }

    /// Takes tile `id` out of the tiles, with `selection` the window's if
    /// they untile, and returns what puts it back (``reinsertTile(_:)``).
    private func removeTile(_ id: TileID, selection: BufferID?) -> TileReinsertion? {
        guard var group = tileGroup, var reinsertion = group.layout.remove(id) else { return nil }
        reinsertion.groupID = group.id
        // Down to one on screen, the window untiles, that tile staying on.
        if group.isShown, group.layout.count < 2 { reinsertion.tileLeft = group.layout.activeTile }
        setScreen(selection: selection, group: group)
        return reinsertion
    }

    /// Parks the tiles (a network's tab, Discover), showing `buffer` on its
    /// own, or nothing. A conversation in a tile can't be shown on its own:
    /// selecting it shows the tiles again.
    public func parkTiles(selecting buffer: BufferModel? = nil) {
        guard var group = tileGroup, group.isShown else {
            if let buffer { select(buffer) }
            return
        }
        if let buffer, group.layout.tile(showing: buffer.id) != nil {
            select(buffer)
            return
        }
        group.isShown = false
        setScreen(selection: buffer?.id, group: group, arriving: buffer)
    }

    /// The window is too small for its tiles, and shows the active one
    /// alone (`TileFit`), or it's big enough again. Folded, only the
    /// active tile's conversation is on screen: the others leave it (read
    /// to their newest lines) and come back with their New markers, as
    /// switching conversations does, and switching tiles does the same.
    public func setTilesFolded(_ folded: Bool) {
        guard tilesFolded != folded else { return }
        let old = screenBufferIDs
        tilesFolded = folded
        refreshTileSets()
        screenChanged(old: old, new: screenBufferIDs, arriving: nil)
    }

    /// Show Tiles: the parked tiles, as they were.
    public func showTiles() {
        guard var group = tileGroup, !group.isShown else { return }
        group.isShown = true
        setScreen(selection: nil, group: group)
    }

    /// Untile: the tiles go, the active tile's conversation staying on
    /// screen in the same tile.
    public func untile() {
        guard let group = tileGroup else { return }
        if group.isShown {
            soloTileID = group.layout.activeTileID
            setScreen(selection: group.layout.activeTile.bufferID, group: nil)
        } else {
            setScreen(selection: selectedBufferID, group: nil)
        }
    }

    /// Side by Side, Stacked, Grid: every tile again, with equal sizes.
    public func arrangeTiles(_ arrangement: TileArrangement) {
        guard var group = tileGroup else { return }
        group.layout.arrange(arrangement)
        setScreen(selection: selectedBufferID, group: group)
    }

    /// A divider was dragged, and let go: the split at `path` takes
    /// `fractions`, each at least `minimum`.
    public func setTileFractions(_ fractions: [Double], at path: [Int], minimum: Double = 0) {
        guard var group = tileGroup, group.layout.setFractions(fractions, at: path, minimum: minimum) else { return }
        setScreen(selection: selectedBufferID, group: group)
    }

    /// Swaps two tiles' places (a drop on a tile's middle).
    public func swapTiles(_ a: TileID, _ b: TileID) {
        guard var group = tileGroup, group.layout.swap(a, b) else { return }
        setScreen(selection: selectedBufferID, group: group)
    }

    /// Moves tile `id` to `edge` of tile `target` (a drop on a tile's edge).
    public func moveTile(_ id: TileID, to edge: TileEdge, of target: TileID) {
        guard var group = tileGroup, group.layout.move(id, to: edge, of: target) else { return }
        setScreen(selection: selectedBufferID, group: group)
    }

    /// The conversation you were last on in `session` that isn't in a
    /// tile: what its network's tab shows while the tiles are parked.
    public func lastUntiledBuffer(in session: NetworkSession) -> BufferModel {
        let last = lastSelectedBuffer(in: session)
        if !isTiled(last.id) { return last }
        return session.allBuffers.first { !isTiled($0.id) } ?? session.serverBuffer
    }

    // MARK: The one way the screen changes

    /// Sets the selection and the tiles together, and then does what
    /// leaving and arriving on screen do (`screenChanged`). While the tiles
    /// are shown, the selection is their active tile's conversation,
    /// whatever `selection` says. A group down to one tile untiles: shown,
    /// its tile stays on as the window's one tile. `arriving` is the buffer
    /// being selected, for its New marker and reading.
    func setScreen(selection: BufferID?, group: TileGroup?, arriving: BufferModel? = nil) {
        let wasActive = activeTileID
        defer { if activeTileID != wasActive { tileActivations &+= 1 } }
        var selection = selection
        var group = group
        if let current = group, current.layout.count < 2 {
            if current.isShown {
                soloTileID = current.layout.activeTileID
                selection = current.layout.activeTile.bufferID
            }
            group = nil
        }
        if let current = group, current.isShown { selection = current.layout.activeTile.bufferID }
        let old = screenBufferIDs
        let groupChanged = tileGroup != group
        if groupChanged { tileGroup = group }
        let selectionChanged = selectedBufferID != selection
        if selectionChanged { selectedBufferID = selection }
        refreshTileSets()
        if selectionChanged, let selection { noteSelected(selection) }
        screenChanged(old: old, new: screenBufferIDs, arriving: arriving)
        if groupChanged { saveTiles() }
    }

    /// Leaving the screen reads a conversation to its newest line (when
    /// the window is active: it was being read); arriving places its New
    /// marker and reads it. A conversation on screen before and after (the
    /// tile switched) is left as it is.
    private func screenChanged(old: [BufferID], new: [BufferID], arriving: BufferModel?) {
        let oldSet = Set(old)
        let newSet = Set(new)
        if isWindowActive {
            for id in old where !newSet.contains(id) {
                guard let session = session(for: id.networkID), let buffer = session.buffer(id: id) else { continue }
                session.markRead(buffer)
            }
        }
        for id in new where !oldSet.contains(id) {
            guard let buffer = (arriving?.id == id ? arriving : nil) ?? buffer(for: id) else { continue }
            prepareUnreadMarker(buffer)
            session(for: id.networkID)?.markRead(buffer)
        }
    }

    /// The window became active or stopped being: focusing reads what
    /// arrived meanwhile in every conversation on screen; losing focus
    /// records how far each was read, so its New marker goes above the next
    /// line.
    func windowActivityChanged() {
        for id in screenBufferIDs {
            guard let session = session(for: id.networkID), let buffer = session.buffer(id: id) else { continue }
            if isWindowActive { prepareUnreadMarker(buffer) }
            session.markRead(buffer)
        }
    }

    /// Updates the sets of conversations on screen and in tiles, only when
    /// they change: a divider dragged or a tile switched leaves them alone,
    /// and so the sidebar and the tabs too.
    private func refreshTileSets() {
        let tiled = Set(tileGroup?.layout.bufferIDs ?? [])
        let onScreen = tileGroup?.isShown == true
        let shown = onScreen ? Set(screenBufferIDs) : Set(selectedBufferID.map { [$0] } ?? [])
        if tiledBufferIDs != tiled { tiledBufferIDs = tiled }
        if shownBufferIDs != shown { shownBufferIDs = shown }
        if tilesOnScreen != onScreen { tilesOnScreen = onScreen }
        let count = tileGroup?.layout.count ?? 0
        if tileCount != count { tileCount = count }
        var marks: [BufferID: TileMark] = [:]
        for (index, tile) in (tileGroup?.layout.tiles ?? []).enumerated() {
            if let id = tile.bufferID { marks[id] = TileMark(number: index + 1, isShown: onScreen) }
        }
        if tileMarks != marks { tileMarks = marks }
    }

    private func buffer(for id: BufferID) -> BufferModel? {
        session(for: id.networkID)?.buffer(id: id)
    }

    // MARK: Conversations going away

    /// Takes the tile showing `bufferID` out, as its conversation closes or
    /// hides, and returns where it was (Recently Closed keeps it, and undo
    /// puts it back). The tile active before it takes over.
    func takeTile(showing bufferID: BufferID) -> TileReinsertion? {
        guard let tile = tileGroup?.layout.tile(showing: bufferID) else { return nil }
        return removeTile(tile.id, selection: selectedBufferID == bufferID ? nil : selectedBufferID)
    }

    /// Undoing a close: `buffer` goes back in its tile, active if it was.
    /// When it can't (the tiles are full, or gone: ``reinsertTile(_:)``),
    /// it's back as any conversation is, selected if it was.
    func reinsertClosedTile(_ slot: TileReinsertion, showing buffer: BufferModel, activating: Bool) {
        if tileGroup?.layout.tile(showing: buffer.id) != nil {
            if activating { select(buffer) }
            return
        }
        var reinsertion = slot
        reinsertion.tile.bufferID = buffer.id
        reinsertion.wasActive = activating
        if !reinsertTile(reinsertion), activating { select(buffer) }
    }

    /// A conversation closing some other way than ``close(_:reopenable:)``
    /// or ``hide(_:)``, while it's still in its network's list: its tile
    /// goes, with nothing to put back. If it was selected and that leaves
    /// the window with nothing, its neighbor is selected, as closing it
    /// does.
    func tileBufferClosing(_ buffer: BufferModel, in session: NetworkSession) {
        guard isTiled(buffer.id) else { return }
        let neighbor = selectedBufferID == buffer.id ? neighbor(of: buffer, in: session) : nil
        _ = takeTile(showing: buffer.id)
        selectNeighbor(neighbor, leavingTile: true)
    }

    /// A network is going (removed here or elsewhere): its conversations
    /// leave the screen and their tiles go. Called once its session is
    /// gone, so nothing of it is marked read.
    func removeFromScreen(network id: UUID) {
        var group = tileGroup
        group?.layout.prune { $0.networkID != id }
        let selection = selectedBufferID?.networkID == id ? nil : selectedBufferID
        guard group != tileGroup || selection != selectedBufferID else { return }
        setScreen(selection: selection, group: group)
    }

    // MARK: Saving and restoring

    /// Saves the tiles on this device (`LaunchRecord.tiles`), or forgets
    /// them with none. Vela Dev's Simulator network's tiles are left out.
    /// With tiling off, the record is never touched.
    func saveTiles() {
        guard tileLimit > 1 else { return }
        guard var group = tileGroup else {
            if launchRecord.tiles != nil { launchRecord.tiles = nil }
            return
        }
        #if DEBUG
        group.layout.prune { !DevSimulator.isSimulated($0.networkID) }
        #endif
        guard group.layout.count >= 2, let json = TileRecord(group: group).encoded() else {
            launchRecord.tiles = nil
            return
        }
        launchRecord.tiles = json
    }

    /// Opens the tiles Vela had when it last quit on this device, as
    /// ``start()`` restores the selection. Tiles whose conversations are
    /// gone are left out; with fewer than two left, or a record that can't
    /// be read, the record is forgotten.
    func restoreTiles() {
        guard tileLimit > 1, let json = launchRecord.tiles else { return }
        // Off (`navigation.restoreTiles`): Vela starts without them, and
        // the record goes once the window's tiles change.
        guard settings[.navigationRestoreTiles] else { return }
        guard var group = TileRecord.decode(json)?.group else {
            launchRecord.tiles = nil
            return
        }
        group.layout.prune { [self] id in buffer(for: id) != nil }
        group.layout.trim(to: tileLimit)
        guard group.layout.count >= 2, (try? group.layout.validate(limit: tileLimit)) != nil else {
            launchRecord.tiles = nil
            return
        }
        if group.layout.tile(soloTileID) != nil { soloTileID = TileID() }
        // The selection restored is in a tile: the tiles show, with its active.
        if !group.isShown, let selected = selectedBufferID, let tile = group.layout.tile(showing: selected) {
            group.isShown = true
            group.layout.activate(tile.id)
        }
        setScreen(selection: selectedBufferID, group: group)
    }
}
