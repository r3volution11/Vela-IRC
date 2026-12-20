// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation

// Tiles: several conversations side by side in one window, as a browser
// tiles its tabs. These are the plain values: what's where, and the
// operations that move tiles about while keeping every rule below. The
// app's side (what's selected, what's on screen and read) is in
// AppModel+Tiles.swift.
//
// The rules, which every operation keeps and `TileLayout.validate(limit:)`
// checks (a saved layout that breaks one isn't restored):
//
// - There's always at least one tile, and never more than the limit.
// - No conversation is in two tiles.
// - Every split has two or more children, and never one split inside
//   another on the same axis (side by side in side by side is one split).
// - A split's fractions are positive and add up to 1.

/// A tile's identity. A tile keeps it through splits, swaps and
/// arrangements, so its message list is never built again.
nonisolated public struct TileID: Hashable, Sendable, Codable, CustomStringConvertible {
    public let rawValue: UUID

    public init(_ rawValue: UUID = UUID()) {
        self.rawValue = rawValue
    }

    public init(from decoder: any Decoder) throws {
        rawValue = try decoder.singleValueContainer().decode(UUID.self)
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }

    public var description: String { rawValue.uuidString }
}

/// One tile: what it shows. An empty tile (`bufferID` nil) waits for a
/// conversation, as a new one does after Split Right.
nonisolated public struct Tile: Hashable, Sendable, Codable, Identifiable {
    public var id: TileID
    public var bufferID: BufferID?

    public init(id: TileID = TileID(), bufferID: BufferID? = nil) {
        self.id = id
        self.bufferID = bufferID
    }
}

/// Which way a split lays its children out.
nonisolated public enum TileAxis: String, Sendable, Codable {
    /// Side by side, leading to trailing.
    case horizontal
    /// Stacked, top to bottom.
    case vertical
}

/// A side of a tile: where a new tile goes when one is split (Split Right
/// is `.trailing`, Split Down `.bottom`), or a dropped one lands.
nonisolated public enum TileEdge: String, Sendable, Codable, CaseIterable {
    case leading, trailing, top, bottom

    /// The axis a split along this edge lays out on.
    public var axis: TileAxis {
        switch self {
        case .leading, .trailing: .horizontal
        case .top, .bottom: .vertical
        }
    }

    /// Whether a tile on this edge comes after the one it's beside, in
    /// reading order.
    public var isAfter: Bool { self == .trailing || self == .bottom }

    /// The edge on `axis` before (`after` false) or after a tile.
    static func on(_ axis: TileAxis, after: Bool) -> TileEdge {
        switch axis {
        case .horizontal: after ? .trailing : .leading
        case .vertical: after ? .bottom : .top
        }
    }
}

/// The arrangements that lay every tile out again with equal sizes.
nonisolated public enum TileArrangement: String, Sendable, Codable, CaseIterable {
    /// One row.
    case sideBySide
    /// One column.
    case stacked
    /// `ceil(√n)` columns, row by row; the last row's tiles stretch to fill it.
    case grid
}

/// A split: two or more children laid out along `axis`, each taking its
/// fraction of the room.
nonisolated public struct TileSplit: Hashable, Sendable, Codable {
    public var axis: TileAxis
    public var children: [TileNode]
    public var fractions: [Double]

    public init(axis: TileAxis, children: [TileNode], fractions: [Double]) {
        self.axis = axis
        self.children = children
        self.fractions = fractions
    }

    /// `children` with equal shares.
    public init(axis: TileAxis, equal children: [TileNode]) {
        self.init(axis: axis, children: children, fractions: Array(repeating: 1 / Double(children.count), count: children.count))
    }
}

/// A node of the tile tree: a tile, or a split of more nodes.
nonisolated public enum TileNode: Hashable, Sendable {
    case tile(Tile)
    case split(TileSplit)

    /// Every tile under this node, in reading order: leading to trailing,
    /// top to bottom.
    public var tiles: [Tile] {
        var result: [Tile] = []
        collectTiles(into: &result)
        return result
    }

    private func collectTiles(into result: inout [Tile]) {
        switch self {
        case .tile(let tile): result.append(tile)
        case .split(let split): for child in split.children { child.collectTiles(into: &result) }
        }
    }

    /// The node at `path` (child indices from here).
    subscript(path: some Collection<Int>) -> TileNode? {
        guard let first = path.first else { return self }
        guard case .split(let split) = self, split.children.indices.contains(first) else { return nil }
        return split.children[first][path.dropFirst()]
    }

    /// The path to the tile `id`, if it's under this node.
    func path(to id: TileID) -> [Int]? {
        switch self {
        case .tile(let tile):
            return tile.id == id ? [] : nil
        case .split(let split):
            for (index, child) in split.children.enumerated() {
                if let rest = child.path(to: id) { return [index] + rest }
            }
            return nil
        }
    }

    /// The path to the node whose tiles are exactly `ids`, in order.
    func path(toNodeWith ids: [TileID]) -> [Int]? {
        guard tiles.map(\.id) == ids else {
            guard case .split(let split) = self else { return nil }
            for (index, child) in split.children.enumerated() {
                if let rest = child.path(toNodeWith: ids) { return [index] + rest }
            }
            return nil
        }
        return []
    }

    /// Replaces the node at `path` with `transform`'s result.
    mutating func update(at path: some Collection<Int>, _ transform: (inout TileNode) -> Void) {
        guard let first = path.first else {
            transform(&self)
            return
        }
        guard case .split(var split) = self, split.children.indices.contains(first) else { return }
        split.children[first].update(at: path.dropFirst(), transform)
        self = .split(split)
    }

    /// The tree with the rules restored: a split of one child becomes the
    /// child, a split inside a split on the same axis gives its children
    /// to the outer one (sized by its own share), and fractions are scaled
    /// to add up to 1.
    func normalized() -> TileNode {
        guard case .split(let split) = self else { return self }
        var children: [TileNode] = []
        var fractions: [Double] = []
        for (child, fraction) in zip(split.children, split.fractions) {
            let child = child.normalized()
            if case .split(let inner) = child, inner.axis == split.axis {
                children += inner.children
                fractions += inner.fractions.map { $0 * fraction }
            } else {
                children.append(child)
                fractions.append(fraction)
            }
        }
        guard children.count > 1 else { return children.first ?? self }
        return .split(TileSplit(axis: split.axis, children: children, fractions: TileLayout.normalizedFractions(fractions)))
    }
}

extension TileNode: Codable {
    private enum CodingKeys: String, CodingKey {
        case tile, split
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        if let tile = try container.decodeIfPresent(Tile.self, forKey: .tile) {
            self = .tile(tile)
        } else if let split = try container.decodeIfPresent(TileSplit.self, forKey: .split) {
            self = .split(split)
        } else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "A tile node is a tile or a split"))
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .tile(let tile): try container.encode(tile, forKey: .tile)
        case .split(let split): try container.encode(split, forKey: .split)
        }
    }
}

/// What it takes to put a removed tile back where it was: Close Tile's
/// undo, and closing a tiled conversation's (Recently Closed keeps it).
nonisolated public struct TileReinsertion: Hashable, Sendable {
    /// The tile, with its id, so its place in the activation order and its
    /// views come back.
    public var tile: Tile
    /// The tiles of the neighbor it was beside, in reading order: one tile,
    /// or a split's.
    var anchor: [TileID]
    /// Which side of the neighbor it was on.
    var edge: TileEdge
    /// Its share of the split it was in.
    var fraction: Double
    /// Whether it was the active tile.
    public var wasActive: Bool
    /// The group it was taken from (``TileGroup/id``), when the app took
    /// it: it goes back only into that one, never into tiles made since.
    var groupID: UUID?
    /// When taking it out untiled the tiles on screen, the tile left on as
    /// the window's one tile: they tile again while it's still that tile,
    /// showing what it did.
    var tileLeft: Tile?
}

/// Tiles and how they're laid out: the tree, the active tile, and the order
/// tiles were last active in (closing the active tile activates the one
/// before it, as closing a browser tab does).
nonisolated public struct TileLayout: Hashable, Sendable {
    public private(set) var root: TileNode
    public private(set) var activeTileID: TileID
    /// Every tile once, most recently active first.
    public private(set) var activationOrder: [TileID]

    /// One tile, `tile`, active.
    public init(solo tile: Tile) {
        root = .tile(tile)
        activeTileID = tile.id
        activationOrder = [tile.id]
    }

    /// A layout as it is: `validate(limit:)` says whether it keeps the rules.
    init(root: TileNode, activeTileID: TileID, activationOrder: [TileID]) {
        self.root = root
        self.activeTileID = activeTileID
        self.activationOrder = activationOrder
    }

    // MARK: Reading

    /// Every tile, in reading order: leading to trailing, top to bottom.
    public var tiles: [Tile] { root.tiles }

    public var count: Int { tiles.count }

    public var activeTile: Tile {
        tile(activeTileID) ?? tiles[0]
    }

    public func tile(_ id: TileID) -> Tile? {
        tiles.first { $0.id == id }
    }

    /// The tile showing `bufferID`: never more than one.
    public func tile(showing bufferID: BufferID) -> Tile? {
        tiles.first { $0.bufferID == bufferID }
    }

    /// The conversations in the tiles, in reading order (empty tiles left out).
    public var bufferIDs: [BufferID] {
        tiles.compactMap(\.bufferID)
    }

    /// The tile after (or before) `id` in reading order, wrapping around:
    /// Next Tile and Previous Tile.
    public func adjacent(to id: TileID, forward: Bool) -> TileID? {
        let ids = tiles.map(\.id)
        guard ids.count > 1, let index = ids.firstIndex(of: id) else { return nil }
        return ids[(index + (forward ? 1 : -1) + ids.count) % ids.count]
    }

    // MARK: Changing

    /// Makes `id` the active tile. False if there's no such tile.
    @discardableResult
    public mutating func activate(_ id: TileID) -> Bool {
        guard tile(id) != nil else { return false }
        activeTileID = id
        activationOrder.removeAll { $0 == id }
        activationOrder.insert(id, at: 0)
        return true
    }

    /// Puts `bufferID` (or nothing) in tile `id`. False when there's no
    /// such tile, or another tile shows that conversation.
    @discardableResult
    public mutating func show(_ bufferID: BufferID?, in id: TileID) -> Bool {
        guard let path = root.path(to: id) else { return false }
        if let bufferID, let other = tile(showing: bufferID), other.id != id { return false }
        root.update(at: path) { node in
            if case .tile(var tile) = node {
                tile.bufferID = bufferID
                node = .tile(tile)
            }
        }
        return true
    }

    /// Splits tile `id` along `edge`, putting `new` on that side of it, and
    /// activates `new`. Beside a tile in a split on the same axis, `new`
    /// joins that split and the two share the tile's room; otherwise the
    /// tile becomes a split of two halves. False at `limit`, when `new`'s
    /// id or conversation is already in a tile, or there's no tile `id`.
    @discardableResult
    public mutating func split(_ id: TileID, edge: TileEdge, adding new: Tile, limit: Int) -> Bool {
        guard count < limit, tile(new.id) == nil, let path = root.path(to: id) else { return false }
        if let bufferID = new.bufferID, tile(showing: bufferID) != nil { return false }
        insert(.tile(new), beside: path, edge: edge, fraction: nil)
        activationOrder.append(new.id)
        activate(new.id)
        return true
    }

    /// Takes tile `id` out. Its room goes to the tiles that shared its
    /// split, in proportion; a split left with one child gives way to it.
    /// The tile active before it takes over if it was active. Returns what
    /// it takes to put it back, or nil for the last tile, which stays.
    @discardableResult
    public mutating func remove(_ id: TileID) -> TileReinsertion? {
        guard count > 1, let path = root.path(to: id), let index = path.last,
              case .split(let parent)? = root[path.dropLast()], case .tile(let tile)? = root[path]
        else { return nil }
        let after = index > 0
        let neighbor = parent.children[after ? index - 1 : index + 1]
        let reinsertion = TileReinsertion(
            tile: tile,
            anchor: neighbor.tiles.map(\.id),
            edge: .on(parent.axis, after: after),
            fraction: parent.fractions[index],
            wasActive: activeTileID == id
        )
        removeNode(at: path)
        activationOrder.removeAll { $0 == id }
        if activeTileID == id, let next = activationOrder.first { activeTileID = next }
        return reinsertion
    }

    /// Puts a removed tile back beside the neighbor it had, with the share
    /// it had, or as near as the tiles now allow: beside one of that
    /// neighbor's tiles, or failing that beside the active tile. Activates
    /// it if it was active. False at `limit`, or when its id or conversation
    /// is in a tile already.
    @discardableResult
    public mutating func reinsert(_ reinsertion: TileReinsertion, limit: Int) -> Bool {
        let new = reinsertion.tile
        guard count < limit, tile(new.id) == nil else { return false }
        if let bufferID = new.bufferID, tile(showing: bufferID) != nil { return false }
        if let path = root.path(toNodeWith: reinsertion.anchor) {
            insert(.tile(new), beside: path, edge: reinsertion.edge, fraction: reinsertion.fraction)
        } else {
            let present = reinsertion.anchor.filter { tile($0) != nil }
            let besideID = (reinsertion.edge.isAfter ? present.last : present.first) ?? activeTileID
            guard let path = root.path(to: besideID) else { return false }
            insert(.tile(new), beside: path, edge: present.isEmpty ? .trailing : reinsertion.edge, fraction: nil)
        }
        activationOrder.append(new.id)
        if reinsertion.wasActive { activate(new.id) }
        return true
    }

    /// Swaps tiles `a` and `b`, each keeping its conversation (a drop on a
    /// tile's middle). False unless both are there and differ.
    @discardableResult
    public mutating func swap(_ a: TileID, _ b: TileID) -> Bool {
        guard a != b, let pathA = root.path(to: a), let pathB = root.path(to: b),
              case .tile(let tileA)? = root[pathA], case .tile(let tileB)? = root[pathB]
        else { return false }
        root.update(at: pathA) { $0 = .tile(tileB) }
        root.update(at: pathB) { $0 = .tile(tileA) }
        return true
    }

    /// Moves tile `id` to `edge` of tile `target` (a drop on a tile's edge),
    /// taking half of `target`'s room. False unless both are there and differ.
    @discardableResult
    public mutating func move(_ id: TileID, to edge: TileEdge, of target: TileID) -> Bool {
        guard id != target, let path = root.path(to: id), case .tile(let moving)? = root[path], tile(target) != nil else { return false }
        removeNode(at: path)
        guard let targetPath = root.path(to: target) else { return false }
        insert(.tile(moving), beside: targetPath, edge: edge, fraction: nil)
        return true
    }

    /// Sets the shares of the split at `path` (a divider was dragged),
    /// each at least `minimum` (as a share of the split) and together 1.
    /// False when there's no split there or the count doesn't match.
    @discardableResult
    public mutating func setFractions(_ fractions: [Double], at path: [Int], minimum: Double = 0) -> Bool {
        guard case .split(var split)? = root[path], fractions.count == split.children.count,
              fractions.allSatisfy({ $0.isFinite && $0 > 0 })
        else { return false }
        split.fractions = Self.clamped(Self.normalizedFractions(fractions), minimum: minimum)
        root.update(at: path) { $0 = .split(split) }
        return true
    }

    /// Lays every tile out again, in reading order, with equal shares (Side
    /// by Side, Stacked, Grid).
    public mutating func arrange(_ arrangement: TileArrangement) {
        let nodes = tiles.map(TileNode.tile)
        switch arrangement {
        case .sideBySide:
            root = Self.line(nodes, axis: .horizontal)
        case .stacked:
            root = Self.line(nodes, axis: .vertical)
        case .grid:
            let columns = Int(Double(nodes.count).squareRoot().rounded(.up))
            let rows = stride(from: 0, to: nodes.count, by: columns).map { start in
                Self.line(Array(nodes[start..<min(start + columns, nodes.count)]), axis: .horizontal)
            }
            root = Self.line(rows, axis: .vertical)
        }
    }

    /// Takes out the tiles whose conversations `keeps` says are gone, and
    /// returns their ids. When every tile would go, one stays, empty.
    @discardableResult
    public mutating func prune(keeping keeps: (BufferID) -> Bool) -> [TileID] {
        var removed: [TileID] = []
        for tile in tiles {
            guard let bufferID = tile.bufferID, !keeps(bufferID) else { continue }
            if remove(tile.id) != nil {
                removed.append(tile.id)
            } else {
                show(nil, in: tile.id)
            }
        }
        return removed
    }

    /// Takes out the tiles active longest ago until there are at most
    /// `limit` (a layout restored on a device that holds fewer).
    mutating func trim(to limit: Int) {
        while count > max(1, limit), let oldest = activationOrder.last {
            guard remove(oldest) != nil else { return }
        }
    }

    // MARK: Rules

    /// Why a layout breaks the rules.
    public enum Problem: Error, Equatable {
        case noTiles
        case overLimit
        case repeatedTile
        case repeatedConversation
        case splitWithOneChild
        case sameAxisNested
        case badFractions
        case badActivation
    }

    /// Checks every rule, and with a `limit`, the tile count.
    public func validate(limit: Int? = nil) throws(Problem) {
        let tiles = tiles
        guard !tiles.isEmpty else { throw .noTiles }
        if let limit, tiles.count > limit { throw .overLimit }
        let ids = tiles.map(\.id)
        guard Set(ids).count == ids.count else { throw .repeatedTile }
        let buffers = tiles.compactMap(\.bufferID)
        guard Set(buffers).count == buffers.count else { throw .repeatedConversation }
        try Self.validate(root, parentAxis: nil)
        guard ids.contains(activeTileID), activationOrder.count == ids.count, Set(activationOrder) == Set(ids),
              activationOrder.first == activeTileID
        else { throw .badActivation }
    }

    private static func validate(_ node: TileNode, parentAxis: TileAxis?) throws(Problem) {
        guard case .split(let split) = node else { return }
        guard split.children.count >= 2 else { throw .splitWithOneChild }
        guard split.axis != parentAxis else { throw .sameAxisNested }
        guard split.fractions.count == split.children.count,
              split.fractions.allSatisfy({ $0.isFinite && $0 > 0 }),
              abs(split.fractions.reduce(0, +) - 1) < 1e-6
        else { throw .badFractions }
        for child in split.children { try validate(child, parentAxis: split.axis) }
    }

    // MARK: Helpers

    /// Puts `node` beside the node at `path`, on `edge`. With a `fraction`,
    /// `node` takes that share and the rest keep theirs in proportion;
    /// without one, `node` takes half of its neighbor's.
    private mutating func insert(_ node: TileNode, beside path: [Int], edge: TileEdge, fraction: Double?) {
        if let index = path.last, case .split(var parent)? = root[path.dropLast()], parent.axis == edge.axis {
            let at = edge.isAfter ? index + 1 : index
            if let fraction {
                let share = min(max(fraction, 0.01), 0.99)
                parent.fractions = parent.fractions.map { $0 * (1 - share) }
                parent.fractions.insert(share, at: at)
            } else {
                let half = parent.fractions[index] / 2
                parent.fractions[index] = half
                parent.fractions.insert(half, at: at)
            }
            parent.children.insert(node, at: at)
            root.update(at: path.dropLast()) { $0 = .split(parent) }
        } else {
            let share = fraction.map { min(max($0, 0.01), 0.99) } ?? 0.5
            root.update(at: path) { existing in
                let children = edge.isAfter ? [existing, node] : [node, existing]
                let fractions = edge.isAfter ? [1 - share, share] : [share, 1 - share]
                existing = .split(TileSplit(axis: edge.axis, children: children, fractions: fractions))
            }
        }
        root = root.normalized()
    }

    /// Takes the node at `path` out of its split, its share going to the
    /// rest in proportion.
    private mutating func removeNode(at path: [Int]) {
        guard let index = path.last, case .split(var parent)? = root[path.dropLast()] else { return }
        parent.children.remove(at: index)
        parent.fractions.remove(at: index)
        parent.fractions = Self.normalizedFractions(parent.fractions)
        root.update(at: path.dropLast()) { $0 = .split(parent) }
        root = root.normalized()
    }

    /// `nodes` in one split along `axis` with equal shares, or the node
    /// itself when there's one.
    private static func line(_ nodes: [TileNode], axis: TileAxis) -> TileNode {
        nodes.count == 1 ? nodes[0] : .split(TileSplit(axis: axis, equal: nodes))
    }

    /// `fractions` scaled to add up to 1.
    static func normalizedFractions(_ fractions: [Double]) -> [Double] {
        let total = fractions.reduce(0, +)
        guard total > 0, total.isFinite else { return Array(repeating: 1 / Double(fractions.count), count: fractions.count) }
        return fractions.map { $0 / total }
    }

    /// `fractions` (adding up to 1) with each at least `minimum`, the rest
    /// shrinking in proportion to make room. With no room for every
    /// minimum, equal shares.
    static func clamped(_ fractions: [Double], minimum: Double) -> [Double] {
        guard minimum > 0 else { return fractions }
        guard minimum * Double(fractions.count) < 1 else {
            return Array(repeating: 1 / Double(fractions.count), count: fractions.count)
        }
        var result = fractions
        var pinned = Set<Int>()
        // Each pass pins what's under the minimum; at most one per tile.
        for _ in fractions.indices {
            let under = result.indices.filter { !pinned.contains($0) && result[$0] < minimum }
            guard !under.isEmpty else { break }
            pinned.formUnion(under)
            let free = 1 - minimum * Double(pinned.count)
            let rest = result.indices.filter { !pinned.contains($0) }
            let restTotal = rest.reduce(0) { $0 + fractions[$1] }
            for index in pinned { result[index] = minimum }
            for index in rest { result[index] = restTotal > 0 ? fractions[index] / restTotal * free : free / Double(rest.count) }
        }
        return result
    }
}

extension TileLayout: Codable {
    private enum CodingKeys: String, CodingKey {
        case root, activeTile, activationOrder
    }

    /// A saved layout, checked: one that breaks a rule throws.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        root = try container.decode(TileNode.self, forKey: .root)
        activeTileID = try container.decode(TileID.self, forKey: .activeTile)
        activationOrder = try container.decode([TileID].self, forKey: .activationOrder)
        do {
            try validate()
        } catch {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Tile layout breaks a rule: \(error)"))
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(root, forKey: .root)
        try container.encode(activeTileID, forKey: .activeTile)
        try container.encode(activationOrder, forKey: .activationOrder)
    }
}
