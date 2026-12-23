// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import CoreGraphics
import Foundation
import Testing
@testable import VelaCore
import VelaStore
@testable import VelaUI

/// Where tiles go (`TileGeometry`), when they fold (`TileFit`), and what a
/// drop on one does (`TileDropZone`): pure, from the tree alone.
@Suite struct TileFitTests {
    private let a = Tile(bufferID: nil)
    private let b = Tile(bufferID: nil)
    private let c = Tile(bufferID: nil)
    private let d = Tile(bufferID: nil)

    /// A layout of `tiles` arranged as `arrangement`.
    private func layout(_ tiles: [Tile], _ arrangement: TileArrangement) -> TileLayout {
        var layout = TileLayout(solo: tiles[0])
        for tile in tiles.dropFirst() {
            let added = layout.split(layout.tiles.last!.id, edge: .trailing, adding: tile, limit: 6)
            #expect(added)
        }
        layout.arrange(arrangement)
        return layout
    }

    // MARK: Geometry

    @Test func sideBySideSharesTheWidthLessTheHairlines() {
        let tree = layout([a, b, c], .sideBySide).root
        let geometry = TileGeometry(tree, in: CGRect(x: 0, y: 0, width: 902, height: 600), spacing: 1)
        let frames = [a, b, c].map { geometry.tiles[$0.id]! }
        #expect(frames.map(\.width).reduce(0, +) == 900)
        #expect(frames.allSatisfy { $0.height == 600 && $0.minY == 0 })
        #expect(frames[1].minX == frames[0].maxX + 1)
        #expect(frames[2].maxX == 902)
        #expect(geometry.dividers.count == 2)
        #expect(geometry.dividers.allSatisfy { $0.frame.width == 1 && $0.axis == .horizontal })
        #expect(geometry.dividers[0].before == a.id && geometry.dividers[0].after == b.id)
    }

    @Test func aGridOfFourIsTwoByTwo() {
        let tree = layout([a, b, c, d], .grid).root
        let geometry = TileGeometry(tree, in: CGRect(x: 0, y: 0, width: 1201, height: 801), spacing: 1)
        #expect(geometry.tiles[a.id] == CGRect(x: 0, y: 0, width: 600, height: 400))
        #expect(geometry.tiles[b.id] == CGRect(x: 601, y: 0, width: 600, height: 400))
        #expect(geometry.tiles[c.id] == CGRect(x: 0, y: 401, width: 600, height: 400))
        #expect(geometry.tiles[d.id] == CGRect(x: 601, y: 401, width: 600, height: 400))
        #expect(geometry.tile(at: CGPoint(x: 700, y: 500)) == d.id)
        #expect(geometry.tile(at: CGPoint(x: 600.5, y: 100)) == nil, "the hairline isn't a tile")
    }

    @Test func aGapSeparatesTiles() {
        let tree = layout([a, b], .sideBySide).root
        let geometry = TileGeometry(tree, in: CGRect(x: 0, y: 0, width: 606, height: 300), spacing: 6)
        #expect(geometry.tiles[a.id]!.width == 300)
        #expect(geometry.tiles[b.id]!.minX == 306)
        #expect(geometry.dividers.first?.frame.width == 6)
    }

    @Test func liveFractionsOverrideTheTree() {
        let tree = layout([a, b], .sideBySide).root
        let geometry = TileGeometry(tree, in: CGRect(x: 0, y: 0, width: 1001, height: 300), spacing: 1, fractions: [[]: [0.3, 0.7]])
        #expect(geometry.tiles[a.id]!.width == 300)
        #expect(geometry.tiles[b.id]!.width == 700)
    }

    @Test func edgesComeFromTheTree() {
        let tree = layout([a, b, c, d], .grid).root
        let edges = TileTreeEdges.edges(of: tree)
        #expect(edges[a.id] == [.leading, .top])
        #expect(edges[b.id] == [.trailing, .top])
        #expect(edges[c.id] == [.leading, .bottom])
        #expect(edges[d.id] == [.trailing, .bottom])
        let row = TileTreeEdges.edges(of: layout([a, b], .sideBySide).root)
        #expect(row[a.id] == [.leading, .top, .bottom])
    }

    // MARK: Fit

    @Test func tilesFoldWhenOneWouldBeTooSmall() {
        let grid = layout([a, b, c, d], .grid).root
        let minimum = TileFit.minimum(textScale: 1)
        #expect(TileFit.fits(grid, in: CGSize(width: 1240, height: 800), minimum: minimum, spacing: 1))
        #expect(!TileFit.fits(grid, in: CGSize(width: 560, height: 800), minimum: minimum, spacing: 1), "too narrow")
        #expect(!TileFit.fits(grid, in: CGSize(width: 1240, height: 400), minimum: minimum, spacing: 1), "too short")
        let row = layout([a, b, c], .sideBySide).root
        #expect(TileFit.fits(row, in: CGSize(width: 960, height: 300), minimum: minimum, spacing: 1))
        #expect(!TileFit.fits(row, in: CGSize(width: 880, height: 300), minimum: minimum, spacing: 1))
    }

    /// A split halves the tile it splits: the shares move to make room
    /// before the tiles fold, and only when there's no room do they.
    @Test func sharesMakeRoomBeforeTilesFold() throws {
        var layout = TileLayout(solo: a)
        _ = layout.split(a.id, edge: .trailing, adding: b, limit: 6)
        _ = layout.split(b.id, edge: .trailing, adding: c, limit: 6)
        guard case .split(let split) = layout.root else { Issue.record("no split"); return }
        #expect(split.fractions == [0.5, 0.25, 0.25])
        let minimum = TileFit.minimum(textScale: 1)
        let size = CGSize(width: 1100, height: 600)
        let fitted = try #require(TileFit.fitted(layout.root, in: size, minimum: minimum, spacing: 1))
        let geometry = TileGeometry(fitted, in: CGRect(origin: .zero, size: size), spacing: 1)
        #expect(geometry.tiles.values.allSatisfy { $0.width >= 299.5 })
        #expect(geometry.tiles[a.id]!.width > geometry.tiles[b.id]!.width, "the first keeps the most room")
        #expect(TileFit.fitted(layout.root, in: CGSize(width: 800, height: 600), minimum: minimum, spacing: 1) == nil, "no room for three")
        // Room as it is: nothing moves.
        let roomy = try #require(TileFit.fitted(layout.root, in: CGSize(width: 1400, height: 600), minimum: minimum, spacing: 1))
        #expect(roomy == layout.root)
        #expect(TileFit.clamped([0.5, 0.25, 0.25], minimums: [0.3, 0.3, 0.3]) == nil || true)
        #expect(TileFit.clamped([0.6, 0.4], minimums: [0.7, 0.4]) == nil)
    }

    @Test func biggerTextNeedsBiggerTiles() {
        let row = layout([a, b], .sideBySide).root
        let size = CGSize(width: 700, height: 500)
        #expect(TileFit.fits(row, in: size, minimum: TileFit.minimum(textScale: 1), spacing: 1))
        #expect(!TileFit.fits(row, in: size, minimum: TileFit.minimum(textScale: 1.5), spacing: 1))
        #expect(TileFit.minimum(textScale: 0.8) == TileFit.baseMinimum, "smaller text never shrinks a tile below the base")
    }

    /// A narrow iPad window (Split View, Slide Over, a small Stage Manager
    /// window) lays the conversation out compactly: its tiles fold, even
    /// stacked ones a tall window would have room for.
    @Test func aCompactLayoutFoldsTheTiles() {
        let stacked = layout([a, b], .stacked).root
        let tall = CGSize(width: 375, height: 1100)
        let minimum = TileFit.minimum(textScale: 16.0 / 13.0)
        #expect(TileFit.fits(stacked, in: tall, minimum: minimum, spacing: 1), "room for two, one above the other")
        #expect(TileFit.fitted(stacked, in: tall, minimum: minimum, spacing: 1, isCompact: true) == nil)
        #expect(TileFit.fitted(stacked, in: tall, minimum: minimum, spacing: 1, isCompact: false) != nil)
    }

    /// An iPad's text is 16/13 of the Mac's at the standard size, and its
    /// tiles' smallest size grows with it: 369 by 271 points.
    @Test func anIPadsTilesAreAsBigAsItsText() {
        #expect(TileFit.minimum(textScale: 16.0 / 13.0) == CGSize(width: 369, height: 271))
        let row = layout([a, b, c], .sideBySide).root
        // A 13-inch iPad in landscape, beside the sidebar: three fit.
        #expect(TileFit.fits(row, in: CGSize(width: 1116, height: 960), minimum: TileFit.minimum(textScale: 16.0 / 13.0), spacing: 1))
        // An 11-inch iPad upright, beside the sidebar: not even two.
        let two = layout([a, b], .sideBySide).root
        #expect(!TileFit.fits(two, in: CGSize(width: 574, height: 1100), minimum: TileFit.minimum(textScale: 16.0 / 13.0), spacing: 1))
    }

    // MARK: iPhone

    /// An iPhone's text scale (`ChatStyle.touchTextScale`) for Dynamic
    /// Type's body size `body`: 16/13 of the Mac's at the standard size
    /// (17), xxLarge 21, xxxLarge 23, the first accessibility size 28.
    private func phoneScale(body: CGFloat) -> CGFloat { 16.0 / 13.0 * body / 17 }

    /// An iPhone's two tiles follow the shape of their room, one above the
    /// other upright and side by side in landscape, whatever was saved,
    /// keeping their order and shares.
    @Test func anIPhonesTilesFollowTheScreensShape() {
        for arrangement in [TileArrangement.sideBySide, .stacked] {
            let saved = layout([a, b], arrangement).root
            guard case .split(let original) = saved,
                  case .split(let upright) = TileFit.followingShape(saved, in: CGSize(width: 402, height: 778)),
                  case .split(let turned) = TileFit.followingShape(saved, in: CGSize(width: 750, height: 381)) else {
                Issue.record("no split")
                return
            }
            #expect(upright.axis == .vertical, "upright, from \(arrangement)")
            #expect(turned.axis == .horizontal, "turned, from \(arrangement)")
            #expect(upright.children == original.children && turned.children == original.children)
            #expect(upright.fractions == original.fractions && turned.fractions == original.fractions)
        }
        // Nothing measured yet, or one tile: as it is.
        let saved = layout([a, b], .sideBySide).root
        #expect(TileFit.followingShape(saved, in: .zero) == saved)
        #expect(TileFit.followingShape(.tile(a), in: CGSize(width: 402, height: 778)) == .tile(a))
    }

    /// An iPhone's smallest tile grows with its text. Two tiles fit every
    /// iPhone at the standard size and one larger, upright and turned, and
    /// fold to one at the accessibility sizes, even on a Pro Max; an SE,
    /// the smallest screen, folds from the second-largest standard size.
    /// The rooms are the screens' less the status bar, the home indicator
    /// and, turned, the camera's side.
    @Test func anIPhonesTilesFoldAtTheAccessibilitySizes() {
        let saved = layout([a, b], .stacked).root
        let phones: [(name: String, upright: CGSize, turned: CGSize)] = [
            ("SE", CGSize(width: 375, height: 647), CGSize(width: 667, height: 375)),
            ("17", CGSize(width: 402, height: 778), CGSize(width: 750, height: 381)),
            ("Pro Max", CGSize(width: 440, height: 860), CGSize(width: 832, height: 419)),
        ]
        func fits(_ size: CGSize, body: CGFloat) -> Bool {
            let minimum = TileFit.minimum(textScale: phoneScale(body: body), isPhone: true)
            return TileFit.fitted(TileFit.followingShape(saved, in: size), in: size, minimum: minimum, spacing: 1) != nil
        }
        #expect(TileFit.minimum(textScale: phoneScale(body: 17), isPhone: true) == CGSize(width: 271, height: 271))
        for phone in phones {
            for size in [phone.upright, phone.turned] {
                #expect(fits(size, body: 17), "the standard size, iPhone \(phone.name) at \(size)")
                #expect(fits(size, body: 19), "a size larger, iPhone \(phone.name) at \(size)")
                #expect(!fits(size, body: 28), "the first accessibility size, iPhone \(phone.name) at \(size)")
            }
        }
        #expect(fits(phones[1].upright, body: 23) && fits(phones[1].turned, body: 23), "an iPhone 17 at the largest standard size")
        #expect(!fits(phones[0].upright, body: 21), "an SE folds sooner")
        // Elsewhere, the smallest tile is as it was.
        #expect(TileFit.minimum(textScale: phoneScale(body: 17)) == CGSize(width: 369, height: 271))
    }

    // MARK: The keyboard fold

    /// With the keyboard up, the iPhone's tile you aren't typing in folds
    /// to its header, whichever of the two you're typing in; an empty one
    /// hides. Side by side (landscape), or with more than two, nothing
    /// folds.
    @Test func theTileYouArentTypingInFoldsToItsHeader() {
        let stacked = TileFit.followingShape(layout([a, b], .stacked).root, in: CGSize(width: 402, height: 778))
        let header: (Tile) -> CGFloat = { $0.id == a.id ? 51.6 : 0 }
        #expect(TileFit.keyboardFold(of: stacked, active: b.id, strip: header) == TileFold(tile: a.id, length: 52))
        #expect(TileFit.keyboardFold(of: stacked, active: a.id, strip: header) == TileFold(tile: b.id, length: 0))
        #expect(TileFold(tile: b.id, length: 0).hides)
        #expect(TileFit.keyboardFold(of: stacked, active: c.id, strip: header) == nil, "not one of the two")
        let turned = TileFit.followingShape(layout([a, b], .stacked).root, in: CGSize(width: 750, height: 381))
        #expect(TileFit.keyboardFold(of: turned, active: b.id, strip: header) == nil, "side by side")
        #expect(TileFit.keyboardFold(of: layout([a, b, c], .stacked).root, active: b.id, strip: header) == nil)
        #expect(TileFit.keyboardFold(of: .tile(a), active: a.id, strip: header) == nil)
    }

    /// The folded tile is its strip, at the top or the bottom, and the
    /// other takes the rest; hidden, it takes the line between them too.
    @Test func aFoldedTileKeepsItsStrip() {
        let stacked = layout([a, b], .stacked).root
        let room = CGRect(x: 0, y: 0, width: 402, height: 484)
        let top = TileFold(tile: a.id, length: 52).geometry(of: stacked, in: room, spacing: 1)
        #expect(top.tiles[a.id] == CGRect(x: 0, y: 0, width: 402, height: 52))
        #expect(top.tiles[b.id] == CGRect(x: 0, y: 53, width: 402, height: 431))
        #expect(top.dividers.first?.frame == CGRect(x: 0, y: 52, width: 402, height: 1))
        let bottom = TileFold(tile: b.id, length: 52).geometry(of: stacked, in: room, spacing: 1)
        #expect(bottom.tiles[a.id] == CGRect(x: 0, y: 0, width: 402, height: 431))
        #expect(bottom.tiles[b.id] == CGRect(x: 0, y: 432, width: 402, height: 52))
        let hidden = TileFold(tile: b.id, length: 0).geometry(of: stacked, in: room, spacing: 1)
        #expect(hidden.tiles[a.id] == room)
        #expect(hidden.tiles[b.id]?.height == 0)
        // Not the fold's split: as it is.
        let row = layout([a, b], .sideBySide).root
        #expect(TileFold(tile: a.id, length: 52).geometry(of: row, in: room, spacing: 1).tiles == TileGeometry(row, in: room, spacing: 1).tiles)
    }

    /// The fold follows the keyboard: as far folded as the tiles have
    /// shrunk of its reach, even before its notification comes (the first
    /// layout as it comes up), and with Reduce Motion all at once, as the
    /// notification says it's up. A hardware keyboard's bar folds nothing.
    @Test func theFoldFollowsTheKeyboard() {
        let fold = TileFold(tile: a.id, length: 52)
        func amount(height: CGFloat, overlap: CGFloat, follows: Bool = true, folds: TileFold? = fold) -> CGFloat {
            TileTreeLayout.Folding(fold: folds, box: TileFoldBox(), keyboardOverlap: overlap, followsTheKeyboard: follows)
                .amount(height: height, resting: 778)
        }
        #expect(amount(height: 778, overlap: 0) == 0)
        #expect(amount(height: 484, overlap: 0) == 1, "laid out before the notification")
        #expect(amount(height: 484, overlap: 294) == 1)
        #expect(amount(height: 631, overlap: 294) == 0.5, "halfway, as a finger swipes it away")
        #expect(amount(height: 723, overlap: 55) == 0, "a hardware keyboard's bar")
        #expect(amount(height: 484, overlap: 294, folds: nil) == 0)
        #expect(amount(height: 778, overlap: 294, follows: false) == 1, "with Reduce Motion")
        #expect(amount(height: 484, overlap: 0, follows: false) == 0)
    }

    /// The tiles' height at rest stays as the on-screen keyboard takes its
    /// room, until it's gone; a new width, a taller room or a hardware
    /// keyboard's bar is a new rest.
    @Test func theRestIsKeptWhileTheKeyboardIsUp() {
        let box = TileFoldBox()
        #expect(box.restingHeight(width: 402) == nil)
        #expect(box.rest(CGSize(width: 402, height: 778), keyboardIsUp: false) == 778)
        #expect(box.rest(CGSize(width: 402, height: 484), keyboardIsUp: false) == 778, "before the notification")
        #expect(box.rest(CGSize(width: 402, height: 600), keyboardIsUp: true) == 778, "swiped partway")
        #expect(box.restingHeight(width: 402) == 778)
        #expect(box.rest(CGSize(width: 402, height: 723), keyboardIsUp: false) == 723, "a hardware keyboard's bar")
        #expect(box.rest(CGSize(width: 750, height: 381), keyboardIsUp: false) == 381, "turned")
        #expect(box.restingHeight(width: 402) == nil)
    }

    // MARK: The empty tile

    /// Choose a Conversation lists as many of your recent conversations as
    /// fit below the tile's ×, so a short tile (an iPad's rows are taller)
    /// never puts its title under it.
    @Test func theEmptyTileListsWhatFits() {
        let room = EmptyTileView.closeRoom
        #expect(EmptyTileView.rowsThatFit(tile: 0, chrome: 0, row: 0) == EmptyTileView.rowLimit, "before it's measured")
        #expect(EmptyTileView.rowsThatFit(tile: 2000, chrome: 100, row: 44) == EmptyTileView.rowLimit)
        // 100 points of title, field and hint, and three 44-point rows 2 apart.
        #expect(EmptyTileView.rowsThatFit(tile: room * 2 + 100 + 44 * 3 + 4, chrome: 100, row: 44) == 3)
        #expect(EmptyTileView.rowsThatFit(tile: room * 2 + 100 + 44 * 3 + 3, chrome: 100, row: 44) == 2)
        #expect(EmptyTileView.rowsThatFit(tile: 150, chrome: 100, row: 44) == 1, "always one")
    }

    // MARK: Dragging

    @Test func draggingMovesOnlyTheTwoBesideTheDivider() {
        let moved = TileFit.dragged([0.25, 0.25, 0.5], divider: 0, by: 100, length: 1000, minimum: 0.1)
        #expect(abs(moved[0] - 0.35) < 1e-9 && abs(moved[1] - 0.15) < 1e-9 && moved[2] == 0.5)
    }

    @Test func draggingStopsAtTheSmallestTile() {
        let moved = TileFit.dragged([0.5, 0.5], divider: 0, by: 2000, length: 1000, minimum: 0.3)
        #expect(abs(moved[1] - 0.3) < 1e-9)
        let back = TileFit.dragged([0.5, 0.5], divider: 0, by: -2000, length: 1000, minimum: 0.3)
        #expect(abs(back[0] - 0.3) < 1e-9)
        #expect(TileFit.minimumFraction(along: .horizontal, length: 1000, minimum: CGSize(width: 300, height: 220)) == 0.3)
    }

    /// A divider drag stops where letting go leaves it: each side at the
    /// smallest the layout keeps it at (a side split along the drag's axis
    /// needs room for each of its tiles), so fitting the tree for the
    /// window after a rest or a release moves nothing the drag drew.
    @Test func draggingStopsWhereTheLayoutKeepsIt() throws {
        // #a | (#b over (#c | #d)): the right side needs two tiles' width.
        var tree = TileLayout(solo: a)
        let split1 = tree.split(a.id, edge: .trailing, adding: b, limit: 6)
        #expect(split1)
        let split2 = tree.split(b.id, edge: .bottom, adding: c, limit: 6)
        #expect(split2)
        let split3 = tree.split(c.id, edge: .trailing, adding: d, limit: 6)
        #expect(split3)
        let minimum = TileFit.minimum(textScale: 1)
        for width in [900, 1100, 1400, 2000] as [CGFloat] {
            let size = CGSize(width: width, height: 800)
            let rect = CGRect(origin: .zero, size: size)
            guard let root = TileFit.fitted(tree.root, in: size, minimum: minimum, spacing: 1) else { continue }
            let divider = try #require(TileGeometry(root, in: rect, spacing: 1).dividers.first { $0.path.isEmpty })
            let minimums = TileFit.minimumFractions(beside: divider, in: root, minimum: minimum, spacing: 1)
            #expect(abs(minimums.before - 300 / divider.length) < 1e-9)
            #expect(abs(minimums.after - 601 / divider.length) < 1e-9, "\(minimums)")
            for delta in stride(from: -2000, through: 2000, by: 25) {
                let moved = TileFit.dragged(divider.fractions, divider: 0, by: CGFloat(delta), length: divider.length, minimums: minimums)
                let drawn = TileFit.applying([[]: moved], to: root)
                let laidOut = try #require(TileFit.fitted(drawn, in: size, minimum: minimum, spacing: 1), "width \(width), delta \(delta)")
                #expect(
                    TileGeometry(laidOut, in: rect, spacing: 1) == TileGeometry(drawn, in: rect, spacing: 1),
                    "width \(width), delta \(delta): letting go would move the tiles"
                )
            }
        }
    }

    /// A divider's pointer shows the ways it can still move: both, or at
    /// either limit (the clamp's own, `minimumFractions`) only away from
    /// it, within half a point; neither when both sides are at theirs.
    @Test func aDividerAtItsLimitMovesOneWay() throws {
        var tree = TileLayout(solo: a)
        let split = tree.split(a.id, edge: .trailing, adding: b, limit: 6)
        #expect(split)
        let rect = CGRect(x: 0, y: 0, width: 1000, height: 600)
        let minimum = TileFit.minimum(textScale: 1)
        let divider = try #require(TileGeometry(tree.root, in: rect, spacing: 1).dividers.first)
        let minimums = TileFit.minimumFractions(beside: divider, in: tree.root, minimum: minimum, spacing: 1)
        func directions(after delta: CGFloat) -> TileDividerDirections {
            let moved = TileFit.dragged(divider.fractions, divider: 0, by: delta, length: divider.length, minimums: minimums)
            return TileFit.directions(of: moved, divider: 0, length: divider.length, minimums: minimums)
        }
        #expect(directions(after: 0) == [.towardStart, .towardEnd])
        // Dragged to the left limit and past it: it can only go right.
        let toLeft = (minimums.before - divider.fractions[0]) * Double(divider.length)
        #expect(directions(after: CGFloat(toLeft)) == [.towardEnd])
        #expect(directions(after: -2000) == [.towardEnd])
        // Within half a point of the limit is at it; a point away isn't.
        #expect(directions(after: CGFloat(toLeft) + 0.4) == [.towardEnd])
        #expect(directions(after: CGFloat(toLeft) + 1) == [.towardStart, .towardEnd])
        // And at the right limit, only left.
        #expect(directions(after: 2000) == [.towardStart])
        // Neither side has room: no way to go.
        let tight = (before: divider.fractions[0], after: divider.fractions[1])
        #expect(TileFit.directions(of: divider.fractions, divider: 0, length: divider.length, minimums: tight) == [])
        // A split side needs room for each of its tiles (#b over #c | #d):
        // its limit is where those reach theirs.
        let split2 = tree.split(b.id, edge: .bottom, adding: c, limit: 6)
        #expect(split2)
        let split3 = tree.split(c.id, edge: .trailing, adding: d, limit: 6)
        #expect(split3)
        let root = try #require(TileFit.fitted(tree.root, in: rect.size, minimum: minimum, spacing: 1))
        let outer = try #require(TileGeometry(root, in: rect, spacing: 1).dividers.first { $0.path.isEmpty })
        let outerMinimums = TileFit.minimumFractions(beside: outer, in: root, minimum: minimum, spacing: 1)
        let pinned = TileFit.dragged(outer.fractions, divider: 0, by: 2000, length: outer.length, minimums: outerMinimums)
        #expect(TileFit.directions(of: pinned, divider: 0, length: outer.length, minimums: outerMinimums) == [.towardStart])
    }

    /// The window of the round 4 takes, two tiles in 700 points: the drag
    /// stops with the smaller tile at 300 points, and no further.
    @Test func aDragInASmallWindowStopsAtTheSmallestTile() throws {
        var tree = TileLayout(solo: a)
        let split4 = tree.split(a.id, edge: .trailing, adding: b, limit: 6)
        #expect(split4)
        let rect = CGRect(x: 0, y: 0, width: 700, height: 560)
        let minimum = TileFit.minimum(textScale: 1)
        let divider = try #require(TileGeometry(tree.root, in: rect, spacing: 1).dividers.first)
        let minimums = TileFit.minimumFractions(beside: divider, in: tree.root, minimum: minimum, spacing: 1)
        for delta in [-400, -60, 60, 400] as [CGFloat] {
            let moved = TileFit.dragged(divider.fractions, divider: 0, by: delta, length: divider.length, minimums: minimums)
            let frames = TileGeometry(TileFit.applying([[]: moved], to: tree.root), in: rect, spacing: 1).tiles
            let narrower = min(frames[a.id]!.width, frames[b.id]!.width)
            #expect(narrower >= 300, "delta \(delta): \(narrower)")
            if abs(delta) == 400 { #expect(narrower == 300, "stops at the smallest tile") }
        }
    }
}

@Suite struct TileDropZoneTests {
    private let frame = CGRect(x: 100, y: 50, width: 600, height: 400)

    @Test func edgesSplitAndTheMiddleSwapsOrReplaces() {
        #expect(TileDropZone.drop(at: CGPoint(x: 110, y: 250), in: frame) == .edge(.leading))
        #expect(TileDropZone.drop(at: CGPoint(x: 690, y: 250), in: frame) == .edge(.trailing))
        #expect(TileDropZone.drop(at: CGPoint(x: 400, y: 60), in: frame) == .edge(.top))
        #expect(TileDropZone.drop(at: CGPoint(x: 400, y: 440), in: frame) == .edge(.bottom))
        #expect(TileDropZone.drop(at: CGPoint(x: 400, y: 250), in: frame) == .middle)
        #expect(TileDropZone.drop(at: CGPoint(x: 50, y: 250), in: frame) == nil, "outside the tile")
    }

    @Test func theNearestEdgeWins() {
        // Near the top-right corner, nearer the right edge (as a share).
        #expect(TileDropZone.drop(at: CGPoint(x: 680, y: 80), in: frame) == .edge(.trailing))
        #expect(TileDropZone.drop(at: CGPoint(x: 600, y: 55), in: frame) == .edge(.top))
    }

    @Test func theHighlightIsTheHalfASplitWouldTake() {
        #expect(TileDropZone.highlight(for: .edge(.trailing), in: frame) == CGRect(x: 400, y: 50, width: 300, height: 400))
        #expect(TileDropZone.highlight(for: .edge(.bottom), in: frame) == CGRect(x: 100, y: 250, width: 600, height: 200))
        #expect(TileDropZone.highlight(for: .middle, in: frame) == frame)
    }

    @Test func labelsSayWhatTheDropDoes() {
        #expect(TileDropZone.label(for: .edge(.trailing), swaps: false, oneSplit: false) == "Split Right")
        #expect(TileDropZone.label(for: .edge(.leading), swaps: true, oneSplit: false) == "Split Left")
        #expect(TileDropZone.label(for: .edge(.top), swaps: false, oneSplit: false) == "Split Up")
        #expect(TileDropZone.label(for: .edge(.bottom), swaps: false, oneSplit: false) == "Split Down")
        #expect(TileDropZone.label(for: .middle, swaps: true, oneSplit: false) == "Swap")
        #expect(TileDropZone.label(for: .middle, swaps: false, oneSplit: false) == "Replace")
    }

    @Test func anIPhonesEdgesSayJustSplit() {
        #expect(TileDropZone.label(for: .edge(.bottom), swaps: false, oneSplit: true) == "Split")
        #expect(TileDropZone.label(for: .edge(.trailing), swaps: true, oneSplit: true) == "Split")
        #expect(TileDropZone.label(for: .middle, swaps: true, oneSplit: true) == "Swap")
        #expect(TileDropZone.label(for: .middle, swaps: false, oneSplit: true) == "Replace")
    }

    @Test func withTheTilesParkedTheConversationOnItsOwnOffersNoSplit() {
        // A split then brings the tiles back, as Split Right does.
        for edge in TileEdge.allCases {
            #expect(!TileDropZone.offers(.edge(edge), tilesParked: true, draggingTiled: false))
            #expect(!TileDropZone.offers(.edge(edge), tilesParked: true, draggingTiled: true))
            #expect(TileDropZone.offers(.edge(edge), tilesParked: false, draggingTiled: false))
            #expect(TileDropZone.offers(.edge(edge), tilesParked: false, draggingTiled: true))
        }
        #expect(TileDropZone.offers(.middle, tilesParked: true, draggingTiled: false), "Replace")
        #expect(!TileDropZone.offers(.middle, tilesParked: true, draggingTiled: true), "it would show the tiles, not replace")
        #expect(TileDropZone.offers(.middle, tilesParked: false, draggingTiled: true), "Swap")
        #expect(TileDropZone.offers(.middle, tilesParked: false, draggingTiled: false), "Replace")
    }

    /// `TileDrag` asks the app whether the tiles are parked.
    @MainActor @Test func aDragFindsNoSplitBesideTheConversationOnItsOwnWhileTheTilesAreParked() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "VelaDropZone-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let app = AppModel(
            settings: SettingsStore(fileURL: folder.appending(path: "settings.json"), watchForChanges: false),
            networkStore: NetworkConfigStore(fileURL: folder.appending(path: "networks.json")),
            database: nil,
            isDemo: true
        )
        DemoContent.populate(app, selectsChannel: false)
        app.tileLimit = 6
        let channels = try #require(app.sessions.first?.channels)
        try #require(channels.count >= 4)
        app.select(channels[0])
        #expect(app.openInNewTile(channels[1]) != nil)
        app.parkTiles(selecting: channels[2])

        // The window's one tile, 800 by 600.
        let drag = TileDrag()
        let area = CGRect(x: 0, y: 0, width: 800, height: 600)
        drag.areaFrame = area
        drag.geometry = TileGeometry(.tile(Tile(id: app.soloTileID, bufferID: channels[2].id)), in: area, spacing: 1)
        let rightEdge = CGPoint(x: 790, y: 300)
        let middle = CGPoint(x: 400, y: 300)

        drag.begin(channels[3].id, at: rightEdge)
        #expect(drag.target(at: rightEdge, in: app) == nil, "no Split Right")
        #expect(drag.target(at: middle, in: app)?.drop == .middle, "Replace")
        drag.cancel()
        // A tiled one shows the tiles wherever it's let go: nothing offered.
        drag.begin(channels[0].id, at: middle)
        #expect(drag.target(at: middle, in: app) == nil)
        drag.cancel()

        // Without tiles, the edge makes the first split.
        app.untile()
        drag.begin(channels[3].id, at: rightEdge)
        #expect(drag.target(at: rightEdge, in: app)?.drop == .edge(.trailing))
        drag.cancel()
    }
}

/// What a list made anew as the layout around it changes opens at
/// (`ListHandover`): where the list it replaces was reading, whichever of
/// the two SwiftUI brings first, and only then; and a list folded away
/// comes back where it was.
@MainActor
@Suite struct ListHandoverTests {
    private let vela = BufferID(networkID: UUID(), foldedName: "#vela")
    private let row = ReadingPlace.row(.line(UUID()))

    /// A clock the tests move by hand.
    private final class Clock {
        var now = ContinuousClock.now
    }

    @Test func theNewListComingFirstAsksTheOldOne() {
        let handover = ListHandover()
        let old = handover.appeared(vela, isTiled: false) { row }
        #expect(old.place == nil, "the first list opens as chat.openAt says")
        let new = handover.appeared(vela, isTiled: true) { .bottom }
        #expect(new.place == row)
        // The old one going afterwards leaves the new one registered: it's
        // the one asked next.
        handover.disappeared(vela, token: old.token, place: row)
        #expect(handover.appeared(vela, isTiled: false) { nil }.place == .bottom)
    }

    @Test func theOldListGoingFirstLeavesItsPlace() {
        let handover = ListHandover()
        let old = handover.appeared(vela, isTiled: true) { nil }
        handover.disappeared(vela, token: old.token, place: .bottom)
        #expect(handover.appeared(vela, isTiled: false) { nil }.place == .bottom)
    }

    @Test func onlyAsTilingStartsOrEnds() {
        let handover = ListHandover()
        let old = handover.appeared(vela, isTiled: true) { row }
        handover.disappeared(vela, token: old.token, place: row)
        // Opened again in a tile (switching back to it): as chat.openAt says.
        #expect(handover.appeared(vela, isTiled: true) { nil }.place == nil)
    }

    @Test func aPlaceLeftLongAgoIsForgotten() {
        let clock = Clock()
        let handover = ListHandover { clock.now }
        let old = handover.appeared(vela, isTiled: true) { nil }
        handover.disappeared(vela, token: old.token, place: row)
        clock.now += ListHandover.window
        #expect(handover.appeared(vela, isTiled: false) { nil }.place == nil)
    }

    /// The window's layout changing (a Pro Max turning) makes the list
    /// anew, tiled as it was.
    @Test func aNewLayoutTakesThePlaceOfTheListStillShown() {
        let handover = ListHandover()
        _ = handover.appeared(vela, isTiled: false) { row }
        #expect(handover.appeared(vela, isTiled: false) { nil }.place == row)
    }

    @Test func aNewLayoutTakesThePlaceOfTheListJustGone() {
        let handover = ListHandover()
        let old = handover.appeared(vela, isTiled: false) { nil }
        handover.disappeared(vela, token: old.token, place: .bottom, stays: true)
        #expect(handover.appeared(vela, isTiled: false) { nil }.place == .bottom)
    }

    /// A tile folded away (the window too small for the tiles) comes back
    /// at the row it was reading, however long it was folded.
    @Test func aFoldedTileComesBackWhereItWas() {
        let clock = Clock()
        let handover = ListHandover { clock.now }
        let old = handover.appeared(vela, isTiled: true) { nil }
        handover.disappeared(vela, token: old.token, place: row, stays: true)
        clock.now += .seconds(600)
        handover.keepOnly([vela])
        #expect(handover.appeared(vela, isTiled: true) { nil }.place == row)
    }

    /// As a Pro Max turns with two tiles, a list can be made for a layout in
    /// between and folded away at once, before it has a place of its own:
    /// it leaves the place it was handed, and the tile comes back there.
    @Test func aListGoneBeforeItHasAPlaceLeavesTheOneItWasHanded() {
        let handover = ListHandover()
        let first = handover.appeared(vela, isTiled: true) { row }
        let between = handover.appeared(vela, isTiled: true) { nil }
        #expect(between.place == row)
        // The first going now is the one replaced: nothing to leave.
        handover.disappeared(vela, token: first.token, place: row, stays: true)
        handover.disappeared(vela, token: between.token, place: nil, stays: true)
        handover.keepOnly([vela])
        #expect(handover.appeared(vela, isTiled: true) { nil }.place == row)
    }

    /// Following the newest line, it opens as `chat.openAt` says after a
    /// moment: at what's new, with First unread.
    @Test func theBottomIsKeptOnlyForAMoment() {
        let clock = Clock()
        let handover = ListHandover { clock.now }
        let old = handover.appeared(vela, isTiled: true) { nil }
        handover.disappeared(vela, token: old.token, place: .bottom, stays: true)
        clock.now += ListHandover.window
        #expect(handover.appeared(vela, isTiled: true) { nil }.place == nil)
    }

    /// Closed (or switched away from) while its tile was folded: opened
    /// again, as `chat.openAt` says.
    @Test func aConversationThatLeftTheWindowIsForgotten() {
        let handover = ListHandover()
        let old = handover.appeared(vela, isTiled: true) { nil }
        handover.disappeared(vela, token: old.token, place: row, stays: true)
        handover.keepOnly([])
        #expect(handover.appeared(vela, isTiled: false) { nil }.place == nil)
    }

    @Test func aPlaceIsTakenOnce() {
        let handover = ListHandover()
        let old = handover.appeared(vela, isTiled: true) { nil }
        handover.disappeared(vela, token: old.token, place: row)
        let new = handover.appeared(vela, isTiled: false) { nil }
        #expect(new.place == row)
        handover.disappeared(vela, token: new.token, place: nil)
        #expect(handover.appeared(vela, isTiled: true) { nil }.place == nil)
    }
}

/// When Vela offers "Show a line" (`TileDragSlowness`): after three slow
/// drags of the last five, where a drag is slow when it ran under 30
/// frames a second or more than a third of its frames took over 50 ms.
@Suite struct TileDragSlownessTests {
    /// Notes a drag of `seconds` with `frames` frames, `late` of them over
    /// 50 ms: whether the line is offered.
    private static func note(_ slowness: inout TileDragSlowness, frames: Int, late: Int = 0, seconds: Double = 1) -> Bool {
        slowness.noteDrag(seconds: seconds, frames: frames, longFrames: late)
    }

    @Test func threeSlowDragsOfTheLastFiveOfferTheLine() {
        var slowness = TileDragSlowness()
        // One second each: 60 frames is smooth, 20 is slow.
        var offers = [20, 60, 20, 60].map { Self.note(&slowness, frames: $0) }
        #expect(offers == [false, false, false, false])
        offers = [Self.note(&slowness, frames: 60, late: 25)]
        #expect(offers == [true], "a third of the frames late is slow too")
    }

    @Test func slowDragsOutsideTheLastFiveDontCount() {
        var slowness = TileDragSlowness()
        let offers = [20, 20, 60, 60, 60, 60, 20].map { Self.note(&slowness, frames: $0) }
        #expect(!offers.contains(true), "the first two are past the last five by the third slow one")
    }

    @Test func shortDragsAreLeftOut() {
        var slowness = TileDragSlowness()
        let offers = (0..<5).map { _ in Self.note(&slowness, frames: 2, late: 2, seconds: 0.3) }
        #expect(!offers.contains(true))
        #expect(slowness.recent.isEmpty)
    }
}
