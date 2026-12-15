// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import CoreGraphics
import Foundation
import VelaCore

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

    /// The smallest tile, for text `scale` times the standard size (bigger
    /// text needs bigger tiles).
    static func minimum(textScale scale: CGFloat) -> CGSize {
        let scale = max(1, scale)
        return CGSize(width: (baseMinimum.width * scale).rounded(), height: (baseMinimum.height * scale).rounded())
    }

    /// Whether every tile of `root` laid out in `size` is at least
    /// `minimum`.
    static func fits(_ root: TileNode, in size: CGSize, minimum: CGSize, spacing: CGFloat) -> Bool {
        let geometry = TileGeometry(root, in: CGRect(origin: .zero, size: size), spacing: spacing)
        return geometry.tiles.values.allSatisfy { $0.width >= minimum.width - 0.5 && $0.height >= minimum.height - 0.5 }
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
        guard length > 0, fractions.indices.contains(index + 1) else { return fractions }
        var result = fractions
        let pair = fractions[index] + fractions[index + 1]
        let low = min(minimum, pair / 2)
        let moved = min(pair - low, max(low, fractions[index] + Double(delta / length)))
        result[index] = moved
        result[index + 1] = pair - moved
        return result
    }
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
    /// middle "Swap" (the conversation is in a tile) or "Replace".
    static func label(for drop: TileDrop, swaps: Bool) -> String {
        switch drop {
        case .middle: swaps ? "Swap" : "Replace"
        case .edge(.leading): "Split Left"
        case .edge(.trailing): "Split Right"
        case .edge(.top): "Split Up"
        case .edge(.bottom): "Split Down"
        }
    }
}
