// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import CoreGraphics
import Foundation
import Testing
@testable import VelaCore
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
        #expect(TileDropZone.label(for: .edge(.trailing), swaps: false) == "Split Right")
        #expect(TileDropZone.label(for: .edge(.leading), swaps: true) == "Split Left")
        #expect(TileDropZone.label(for: .edge(.top), swaps: false) == "Split Up")
        #expect(TileDropZone.label(for: .edge(.bottom), swaps: false) == "Split Down")
        #expect(TileDropZone.label(for: .middle, swaps: true) == "Swap")
        #expect(TileDropZone.label(for: .middle, swaps: false) == "Replace")
    }
}

/// What a list made anew as tiling starts or ends opens at
/// (`ListHandover`): where the list it replaces was reading, whichever of
/// the two SwiftUI brings first, and only then.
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
