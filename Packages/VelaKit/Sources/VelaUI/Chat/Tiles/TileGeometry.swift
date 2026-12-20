// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import CoreGraphics
import Foundation
import VelaCore
import VelaStore

/// Where tiles and their dividers go, worked out from the tree alone: what
/// `TileTreeLayout` places, what `TileFit` checks, where a click lands and
/// what a drop would do. Pure, so the window's layout is tested without a
/// window, as `TabFit` is.
nonisolated struct TileGeometry: Equatable, Sendable {
    /// One divider: between children `index` and `index + 1` of the split
    /// at `path`.
    struct Divider: Equatable, Hashable, Sendable {
        var path: [Int]
        var index: Int
        var axis: TileAxis
        /// The line (or, with a gap, the space) between the two.
        var frame: CGRect
        /// The split's whole length along its axis, less its dividers: what
        /// its fractions are shares of.
        var length: CGFloat
        /// The split's fractions, as laid out.
        var fractions: [Double]
        /// The tiles on either side nearest the divider, in reading order:
        /// the last before it and the first after it.
        var before: TileID
        var after: TileID

        var id: DividerID { DividerID(path: path, index: index) }
    }

    /// A divider's identity, kept as the tree changes around it as long as
    /// its split and place do.
    struct DividerID: Hashable, Sendable {
        var path: [Int]
        var index: Int
    }

    var tiles: [TileID: CGRect]
    var dividers: [Divider]

    /// Lays `root` out in `rect`. `spacing` is the room between tiles: a
    /// hairline's width, or the gap. `fractions` overrides splits' shares
    /// (a divider being dragged), by path.
    init(_ root: TileNode, in rect: CGRect, spacing: CGFloat, fractions: [[Int]: [Double]] = [:]) {
        var tiles: [TileID: CGRect] = [:]
        var dividers: [Divider] = []
        Self.place(root, path: [], in: rect, spacing: spacing, overrides: fractions, tiles: &tiles, dividers: &dividers)
        self.tiles = tiles
        self.dividers = dividers
    }

    private static func place(
        _ node: TileNode, path: [Int], in rect: CGRect, spacing: CGFloat, overrides: [[Int]: [Double]],
        tiles: inout [TileID: CGRect], dividers: inout [Divider]
    ) {
        switch node {
        case .tile(let tile):
            tiles[tile.id] = rect
        case .split(let split):
            let count = split.children.count
            let fractions = overrides[path].flatMap { $0.count == count ? $0 : nil } ?? split.fractions
            let horizontal = split.axis == .horizontal
            let total = horizontal ? rect.width : rect.height
            let length = max(0, total - spacing * CGFloat(count - 1))
            // Whole points, the last child taking what rounding leaves.
            var offset = horizontal ? rect.minX : rect.minY
            let end = horizontal ? rect.maxX : rect.maxY
            for (index, child) in split.children.enumerated() {
                let isLast = index == count - 1
                let size = isLast ? max(0, end - offset) : (length * fractions[index]).rounded()
                let childRect = horizontal
                    ? CGRect(x: offset, y: rect.minY, width: size, height: rect.height)
                    : CGRect(x: rect.minX, y: offset, width: rect.width, height: size)
                place(child, path: path + [index], in: childRect, spacing: spacing, overrides: overrides, tiles: &tiles, dividers: &dividers)
                offset += size
                if !isLast {
                    let frame = horizontal
                        ? CGRect(x: offset, y: rect.minY, width: spacing, height: rect.height)
                        : CGRect(x: rect.minX, y: offset, width: rect.width, height: spacing)
                    dividers.append(Divider(
                        path: path, index: index, axis: split.axis, frame: frame, length: length, fractions: fractions,
                        before: child.tiles.last!.id, after: split.children[index + 1].tiles.first!.id
                    ))
                    offset += spacing
                }
            }
        }
    }

    /// The tile under `point`, if any.
    func tile(at point: CGPoint) -> TileID? {
        tiles.first { $0.value.contains(point) }?.key
    }

    /// The window edges each tile touches, within `bounds` (the tiles' area).
    func edges(of id: TileID, in bounds: CGRect) -> TileEdges {
        guard let frame = tiles[id] else { return [] }
        var edges: TileEdges = []
        if frame.minX <= bounds.minX + 0.5 { edges.insert(.leading) }
        if frame.maxX >= bounds.maxX - 0.5 { edges.insert(.trailing) }
        if frame.minY <= bounds.minY + 0.5 { edges.insert(.top) }
        if frame.maxY >= bounds.maxY - 0.5 { edges.insert(.bottom) }
        return edges
    }
}

/// The edges of the tiles' area a tile touches.
nonisolated struct TileEdges: OptionSet, Hashable, Sendable {
    let rawValue: Int
    static let leading = TileEdges(rawValue: 1)
    static let trailing = TileEdges(rawValue: 2)
    static let top = TileEdges(rawValue: 4)
    static let bottom = TileEdges(rawValue: 8)
    static let all: TileEdges = [.leading, .trailing, .top, .bottom]
}

/// Whether the tiles fit in the window: each at least the smallest a tile
/// may be. When they don't, the window shows the active tile alone
/// ("folded"), with a way to the others, until it's big enough again.
nonisolated enum TileFit {
    /// The smallest a tile may be at the standard text size: room for a
    /// header, a few lines and the message box.
    static let baseMinimum = CGSize(width: 300, height: 220)

    /// The smallest a tile may be on iPhone at the standard text size, in
    /// the Mac's points. Narrower than elsewhere: two tiles side by side
    /// fit an iPhone SE in landscape (271 points each at its text size),
    /// and the header's buttons fold into its More menu where they must.
    /// It grows with the text, so the tiles fold to one at the
    /// accessibility sizes on every iPhone (446 points at the first of
    /// them, more than either of two tiles has on a Pro Max held either
    /// way), and from the second-largest standard size on an SE, whose
    /// screen is the smallest.
    static let phoneBaseMinimum = CGSize(width: 220, height: 220)

    /// The smallest tile, for text `scale` times the standard size (bigger
    /// text needs bigger tiles), on an iPhone (`isPhone`) or elsewhere.
    static func minimum(textScale scale: CGFloat, isPhone: Bool = false) -> CGSize {
        let scale = max(1, scale)
        let base = isPhone ? phoneBaseMinimum : baseMinimum
        return CGSize(width: (base.width * scale).rounded(), height: (base.height * scale).rounded())
    }

    /// The tiles as an iPhone lays them out (`TilingFeature.tilesFollowShape`):
    /// following the shape of their area, stacked when it's taller than
    /// wide (an iPhone upright) and side by side when it's wider (in
    /// landscape). Its two tiles are one split, whose axis this sets; the
    /// tree saved keeps its own, so turning the iPhone back puts them back.
    static func followingShape(_ root: TileNode, in size: CGSize) -> TileNode {
        guard case .split(var split) = root, size.width > 0, size.height > 0 else { return root }
        split.axis = size.height > size.width ? .vertical : .horizontal
        return .split(split)
    }

    /// An iPhone's two stacked tiles with the on-screen keyboard up: the
    /// one you aren't typing in (not `active`) folds to its header,
    /// `strip(tile)` points tall, or hides when that's 0 (an empty tile).
    /// Nil when `root` isn't two tiles stacked: in landscape they stay side
    /// by side.
    static func keyboardFold(of root: TileNode, active: TileID, strip: (Tile) -> CGFloat) -> TileFold? {
        guard case .split(let split) = root, split.axis == .vertical, split.children.count == 2,
              case .tile(let first) = split.children[0], case .tile(let second) = split.children[1],
              first.id == active || second.id == active
        else { return nil }
        let other = first.id == active ? second : first
        return TileFold(tile: other.id, length: max(0, strip(other).rounded(.up)))
    }

    /// Whether every tile of `root` can be at least `minimum` in `size`:
    /// as its shares say, or with them moved enough to make room
    /// (``fitted(_:in:minimum:spacing:)``).
    static func fits(_ root: TileNode, in size: CGSize, minimum: CGSize, spacing: CGFloat) -> Bool {
        fitted(root, in: size, minimum: minimum, spacing: spacing) != nil
    }

    /// `root` with each split's shares moved just enough for every tile to
    /// be at least `minimum` in `size` (a split gives its new tile half of
    /// its old one's room, which can be too little), the rest keeping their
    /// proportions; `root` itself when it fits as it is; nil when even that
    /// can't make room: then the tiles fold. What's laid out, not saved:
    /// the shares are saved only when a divider is dragged.
    static func fitted(_ root: TileNode, in size: CGSize, minimum: CGSize, spacing: CGFloat) -> TileNode? {
        fit(root, length: size, minimum: minimum, spacing: spacing)
    }

    /// What the window lays out: ``fitted(_:in:minimum:spacing:)``, or in a
    /// compact layout nil, always (folded). An iPad window that narrow (Split
    /// View, Slide Over, a small Stage Manager window) shows one
    /// conversation at a time, with the others a tap away in its header.
    /// (An iPhone's compact layout is its own, and fits its tiles as a
    /// window does: `TileArea` doesn't call it compact here.)
    static func fitted(_ root: TileNode, in size: CGSize, minimum: CGSize, spacing: CGFloat, isCompact: Bool) -> TileNode? {
        isCompact ? nil : fitted(root, in: size, minimum: minimum, spacing: spacing)
    }

    private static func fit(_ node: TileNode, length size: CGSize, minimum: CGSize, spacing: CGFloat) -> TileNode? {
        switch node {
        case .tile:
            return size.width >= minimum.width - 0.5 && size.height >= minimum.height - 0.5 ? node : nil
        case .split(var split):
            let horizontal = split.axis == .horizontal
            let total = horizontal ? size.width : size.height
            let length = total - spacing * CGFloat(split.children.count - 1)
            guard length > 0 else { return nil }
            let minimums = split.children.map { Double(extent(of: $0, along: split.axis, minimum: minimum, spacing: spacing) / length) }
            guard let fractions = clamped(split.fractions, minimums: minimums) else { return nil }
            var children: [TileNode] = []
            for (child, fraction) in zip(split.children, fractions) {
                let childLength = length * CGFloat(fraction)
                let childSize = horizontal ? CGSize(width: childLength, height: size.height) : CGSize(width: size.width, height: childLength)
                guard let fitted = fit(child, length: childSize, minimum: minimum, spacing: spacing) else { return nil }
                children.append(fitted)
            }
            split.children = children
            split.fractions = fractions
            return .split(split)
        }
    }

    /// `root` with the splits at the paths in `fractions` taking those
    /// shares (a divider being dragged).
    static func applying(_ fractions: [[Int]: [Double]], to root: TileNode) -> TileNode {
        guard !fractions.isEmpty else { return root }
        func visit(_ node: TileNode, path: [Int]) -> TileNode {
            guard case .split(var split) = node else { return node }
            if let shares = fractions[path], shares.count == split.children.count { split.fractions = shares }
            split.children = split.children.enumerated().map { visit($1, path: path + [$0]) }
            return .split(split)
        }
        return visit(root, path: [])
    }

    /// The node at `path` (child indices) under `root`.
    private static func node(at path: [Int], in root: TileNode) -> TileNode? {
        var node = root
        for index in path {
            guard case .split(let split) = node, split.children.indices.contains(index) else { return nil }
            node = split.children[index]
        }
        return node
    }

    /// The least room `node` needs along `axis`.
    private static func extent(of node: TileNode, along axis: TileAxis, minimum: CGSize, spacing: CGFloat) -> CGFloat {
        switch node {
        case .tile:
            return axis == .horizontal ? minimum.width : minimum.height
        case .split(let split):
            let extents = split.children.map { extent(of: $0, along: axis, minimum: minimum, spacing: spacing) }
            return split.axis == axis ? extents.reduce(0, +) + spacing * CGFloat(extents.count - 1) : extents.max() ?? 0
        }
    }

    /// `fractions` with each at least its minimum, the others shrinking in
    /// proportion to make room; nil when the minimums take more than all.
    static func clamped(_ fractions: [Double], minimums: [Double]) -> [Double]? {
        guard fractions.count == minimums.count, minimums.reduce(0, +) <= 1 + 1e-9 else { return nil }
        var result = fractions
        var pinned = Set<Int>()
        for _ in fractions.indices {
            let under = result.indices.filter { !pinned.contains($0) && result[$0] < minimums[$0] - 1e-9 }
            guard !under.isEmpty else { break }
            pinned.formUnion(under)
            let free = 1 - pinned.reduce(0) { $0 + minimums[$1] }
            let rest = result.indices.filter { !pinned.contains($0) }
            let restTotal = rest.reduce(0) { $0 + fractions[$1] }
            for index in pinned { result[index] = minimums[index] }
            for index in rest { result[index] = restTotal > 0 ? fractions[index] / restTotal * free : free / Double(rest.count) }
        }
        return result
    }

    /// The smallest share of a split of `length` a tile may have when a
    /// divider is dragged, so a drag never folds the tiles.
    static func minimumFraction(along axis: TileAxis, length: CGFloat, minimum: CGSize) -> Double {
        guard length > 0 else { return 0 }
        let side = axis == .horizontal ? minimum.width : minimum.height
        return min(0.45, Double(side / length))
    }

    /// `fractions` with the divider after child `index` moved by `delta`
    /// points along a split of `length`: the two children beside it grow
    /// and shrink, each kept at `minimum` (a share) or more, the others
    /// untouched.
    static func dragged(_ fractions: [Double], divider index: Int, by delta: CGFloat, length: CGFloat, minimum: Double) -> [Double] {
        guard fractions.indices.contains(index + 1) else { return fractions }
        let low = min(minimum, (fractions[index] + fractions[index + 1]) / 2)
        return dragged(fractions, divider: index, by: delta, length: length, minimums: (low, low))
    }

    /// `fractions` with the divider after child `index` moved by `delta`
    /// points, the child before it kept at `minimums.before` (a share) or
    /// more and the one after at `minimums.after`; where the two can't both
    /// have theirs, it stays put.
    static func dragged(
        _ fractions: [Double], divider index: Int, by delta: CGFloat, length: CGFloat, minimums: (before: Double, after: Double)
    ) -> [Double] {
        guard length > 0, fractions.indices.contains(index + 1) else { return fractions }
        let pair = fractions[index] + fractions[index + 1]
        let low = minimums.before
        let high = pair - minimums.after
        guard low <= high else { return fractions }
        var result = fractions
        let moved = min(high, max(low, fractions[index] + Double(delta / length)))
        result[index] = moved
        result[index + 1] = pair - moved
        return result
    }

    /// The smallest shares the two sides of `divider` may have as it's
    /// dragged: what ``fitted(_:in:minimum:spacing:)`` would keep them at
    /// (a side that's itself split along the divider's axis needs room for
    /// each of its tiles), so letting go never moves it.
    static func minimumFractions(
        beside divider: TileGeometry.Divider, in root: TileNode, minimum: CGSize, spacing: CGFloat
    ) -> (before: Double, after: Double) {
        guard divider.length > 0, case .split(let split)? = node(at: divider.path, in: root),
              split.children.indices.contains(divider.index + 1) else { return (0, 0) }
        func share(_ child: TileNode) -> Double {
            Double(extent(of: child, along: split.axis, minimum: minimum, spacing: spacing) / divider.length)
        }
        return (share(split.children[divider.index]), share(split.children[divider.index + 1]))
    }

    /// The ways the divider after child `index` can still move: none toward
    /// a side that's at its smallest share (`minimums`, from
    /// ``minimumFractions(beside:in:minimum:spacing:)``), within half a
    /// point of it. Its pointer shows them (`TileDivider`).
    static func directions(
        of fractions: [Double], divider index: Int, length: CGFloat, minimums: (before: Double, after: Double)
    ) -> TileDividerDirections {
        guard length > 0, fractions.indices.contains(index + 1) else { return [] }
        let slack = 0.5 / Double(length)
        var directions: TileDividerDirections = []
        if fractions[index] - minimums.before > slack { directions.insert(.towardStart) }
        if fractions[index + 1] - minimums.after > slack { directions.insert(.towardEnd) }
        return directions
    }
}

/// One of two stacked tiles kept to a strip `length` points tall, the other
/// taking the rest (`TileFit.keyboardFold(of:active:strip:)`). A strip of
/// 0 hides the tile, and the line between them with it.
nonisolated struct TileFold: Equatable, Sendable {
    var tile: TileID
    var length: CGFloat

    var hides: Bool { length <= 0 }

    /// Where `root`'s tiles and divider go in `rect` with the fold: as
    /// `TileGeometry` lays them out, the split's shares set so the folded
    /// tile is `length` tall (`root` as it is when it isn't the fold's
    /// split).
    func geometry(of root: TileNode, in rect: CGRect, spacing: CGFloat) -> TileGeometry {
        guard case .split(var split) = root, split.axis == .vertical, split.children.count == 2,
              let index = split.children.firstIndex(where: { $0.tiles.first?.id == tile })
        else { return TileGeometry(root, in: rect, spacing: spacing) }
        let spacing = hides ? 0 : spacing
        let room = max(1, rect.height - spacing)
        let share = Double(min(1, length / room))
        split.fractions = index == 0 ? [share, 1 - share] : [1 - share, share]
        return TileGeometry(.split(split), in: rect, spacing: spacing)
    }
}

/// The ways a divider between tiles can move: toward the start of its
/// split (left, or up) and toward its end (right, or down).
nonisolated struct TileDividerDirections: OptionSet, Hashable, Sendable {
    let rawValue: Int

    static let towardStart = TileDividerDirections(rawValue: 1)
    static let towardEnd = TileDividerDirections(rawValue: 2)
}

/// Where a conversation dragged over a tile would go, from where the
/// pointer is in it: an edge region splits the tile on that side; the
/// middle swaps or replaces. Pure, for `TileDropOverlay` and its tests.
nonisolated enum TileDropZone {
    /// How far into the tile, as a share of its width or height, an edge's
    /// region reaches.
    static let edgeShare: CGFloat = 0.3

    /// The drop at `point` in a tile of `frame`; nil outside it.
    static func drop(at point: CGPoint, in frame: CGRect) -> TileDrop? {
        guard frame.contains(point), frame.width > 0, frame.height > 0 else { return nil }
        let x = (point.x - frame.minX) / frame.width
        let y = (point.y - frame.minY) / frame.height
        // Distance to each edge, as a share of the tile's side along it.
        let distances: [(TileEdge, CGFloat)] = [(.leading, x), (.trailing, 1 - x), (.top, y), (.bottom, 1 - y)]
        let nearest = distances.min { $0.1 < $1.1 }!
        return nearest.1 < edgeShare ? .edge(nearest.0) : .middle
    }

    /// Whether a tile offers `drop`, with a zone and a label, to a
    /// conversation dragged over it (`draggingTiled`: one in a tile). While
    /// the tiles are parked, the window's one conversation offers no edge:
    /// a split brings the tiles back first, as Split Right does there, so
    /// it wouldn't be beside this one. Its middle replaces it, for a
    /// conversation that isn't in a tile; one that is shows the tiles.
    static func offers(_ drop: TileDrop, tilesParked: Bool, draggingTiled: Bool) -> Bool {
        guard tilesParked else { return true }
        return drop == .middle && !draggingTiled
    }

    /// What a drop at `drop` would fill, highlighted under the pointer:
    /// the half of the tile a split gives the new tile, or the whole tile.
    static func highlight(for drop: TileDrop, in frame: CGRect) -> CGRect {
        switch drop {
        case .middle: return frame
        case .edge(.leading): return CGRect(x: frame.minX, y: frame.minY, width: frame.width / 2, height: frame.height)
        case .edge(.trailing): return CGRect(x: frame.midX, y: frame.minY, width: frame.width / 2, height: frame.height)
        case .edge(.top): return CGRect(x: frame.minX, y: frame.minY, width: frame.width, height: frame.height / 2)
        case .edge(.bottom): return CGRect(x: frame.minX, y: frame.midY, width: frame.width, height: frame.height / 2)
        }
    }

    /// The label on the highlight: "Split Right", "Split Down"…, or for the
    /// middle "Swap" (the conversation is in a tile) or "Replace". On
    /// iPhone (`oneSplit`), whose one command is Split, every edge says
    /// "Split", the chip's glyph showing which half.
    static func label(for drop: TileDrop, swaps: Bool, oneSplit: Bool = TilingFeature.tilesFollowShape) -> String {
        switch drop {
        case .middle: swaps ? "Swap" : "Replace"
        case .edge where oneSplit: "Split"
        case .edge(.leading): "Split Left"
        case .edge(.trailing): "Split Right"
        case .edge(.top): "Split Up"
        case .edge(.bottom): "Split Down"
        }
    }
}
