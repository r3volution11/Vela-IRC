// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import CoreGraphics
import Foundation
import Observation
import Testing
@testable import VelaCore
import VelaStore
import VelaTestKit
@testable import VelaUI

/// A window's sizes as they're measured and committed (`WindowSizes`):
/// nothing observed changes while a resize is live, and one commit at its
/// end; a change otherwise commits once it settles; the first measure, a
/// new text size and a tile coming or going commit at once; a turn
/// commits once it ends; and while off, nothing at all.
@MainActor
@Suite("Window sizes")
struct WindowSizesTests {
    /// A clock the test moves on: a sleep ends when the test says.
    @MainActor
    final class ManualClock {
        private(set) var ticks = 0
        /// Sleeps going on, and begun.
        private(set) var sleepers = 0
        private(set) var started = 0

        func sleep(_ duration: Duration) async throws {
            let start = ticks
            sleepers += 1
            started += 1
            defer { sleepers -= 1 }
            while ticks == start {
                try Task.checkCancellation()
                try await Task.sleep(for: .milliseconds(2))
            }
            try Task.checkCancellation()
        }

        func advance() { ticks += 1 }
    }

    private func sizes(clock: ManualClock, isActive: Bool = true, forced: WindowSize? = nil) -> WindowSizes {
        let sizes = WindowSizes(isActive: isActive, forced: forced)
        sizes.sleep = { try await clock.sleep($0) }
        return sizes
    }

    /// Whether anything a view reads changes while `body` runs.
    private func changesObserved(of sizes: WindowSizes, during body: () -> Void) -> Bool {
        // Told synchronously, on the main thread, by the mutation.
        nonisolated final class Flag: @unchecked Sendable {
            var isOn = false
        }
        let changed = Flag()
        withObservationTracking {
            _ = sizes.window
            _ = sizes.tiles
            _ = sizes.commitID
        } onChange: {
            changed.isOn = true
        }
        body()
        return changed.isOn
    }

    private let tile = TileID()
    private let other = TileID()

    // MARK: Committing

    @Test func theFirstMeasureCommitsAtOnce() {
        let clock = ManualClock()
        let sizes = sizes(clock: clock)
        sizes.measure(window: CGSize(width: 1180, height: 740), em: 13)
        #expect(sizes.window == WindowSize(width: .wide))
        #expect(sizes.commitID == 1)
        sizes.measure(tiles: [tile: CGSize(width: 808, height: 700)], em: 13, columnsInset: 219)
        #expect(sizes.tiles[tile] == TileSize(size: WindowSize(width: .medium), columnsFit: true))
        #expect(sizes.commitID == 2)
    }

    /// A live resize from 1180 to 640 points in 30 steps: nothing a view
    /// reads changes on the way, and its end commits once.
    @Test func nothingChangesWhileLiveAndTheEndCommitsOnce() {
        let clock = ManualClock()
        let sizes = sizes(clock: clock)
        sizes.measure(window: CGSize(width: 1180, height: 740), em: 13)
        sizes.measure(tiles: [tile: CGSize(width: 808, height: 700)], em: 13, columnsInset: 219)
        let before = sizes.commitID

        sizes.beginLive(.windowResize)
        let changed = changesObserved(of: sizes) {
            for step in 0...30 {
                let width = 1180 - Double(step) * (1180 - 640) / 30
                sizes.measure(window: CGSize(width: width, height: 740), em: 13)
                sizes.measure(tiles: [tile: CGSize(width: width - 372, height: 700)], em: 13, columnsInset: 219)
            }
        }
        #expect(!changed, "a view would have been restyled during the resize")
        #expect(sizes.commitID == before)
        #expect(sizes.pendingWindow == WindowSize(width: .medium))
        #expect(sizes.pendingTiles[tile]?.size.width == .narrow)
        #expect(clock.sleepers == 0, "nothing waits to commit while it's live")

        let ended = changesObserved(of: sizes) { sizes.endLive(.windowResize) }
        #expect(ended)
        #expect(sizes.commitID == before + 1)
        #expect(sizes.window == WindowSize(width: .medium))
        #expect(sizes.tiles[tile] == TileSize(size: WindowSize(width: .narrow), columnsFit: false))
    }

    /// Two things live at once (the window resized while a divider is
    /// dragged): the commit waits for both.
    @Test func theCommitWaitsForEverythingLive() {
        let clock = ManualClock()
        let sizes = sizes(clock: clock)
        sizes.measure(window: CGSize(width: 1180, height: 740), em: 13)
        sizes.beginLive(.windowResize)
        sizes.beginLive(.paneDivider)
        sizes.measure(window: CGSize(width: 700, height: 740), em: 13)
        sizes.endLive(.windowResize)
        #expect(sizes.window == WindowSize(width: .wide))
        sizes.endLive(.paneDivider)
        #expect(sizes.window == WindowSize(width: .medium))
        // Ending what wasn't live does nothing.
        let commits = sizes.commitID
        sizes.endLive(.tileDivider)
        #expect(sizes.commitID == commits)
    }

    /// Not live (a member list shown, a window tiled): a change commits
    /// once nothing else has changed for a moment, and a change in the
    /// meantime waits again.
    @Test func aChangeCommitsOnceItSettles() async {
        let clock = ManualClock()
        let sizes = sizes(clock: clock)
        sizes.measure(tiles: [tile: CGSize(width: 808, height: 700)], em: 13, columnsInset: 219)
        let before = sizes.commitID

        sizes.measure(tiles: [tile: CGSize(width: 500, height: 700)], em: 13, columnsInset: 219)
        #expect(sizes.commitID == before)
        #expect(await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(5)) { clock.sleepers == 1 })
        sizes.measure(tiles: [tile: CGSize(width: 1000, height: 700)], em: 13, columnsInset: 219)
        // The first wait called off, the second begun.
        #expect(await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(5)) { clock.started == 2 && clock.sleepers == 1 })
        #expect(sizes.commitID == before)

        clock.advance()
        #expect(await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(5)) { sizes.commitID == before + 1 })
        #expect(sizes.tiles[tile]?.size.width == .wide)
        // Only one commit, for the last.
        #expect(await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(5)) { clock.sleepers == 0 })
        #expect(sizes.commitID == before + 1)
    }

    /// A size measured back to what's shown before it settles commits
    /// nothing.
    @Test func aChangeUndoneBeforeItSettlesCommitsNothing() async {
        let clock = ManualClock()
        let sizes = sizes(clock: clock)
        sizes.measure(window: CGSize(width: 1180, height: 740), em: 13)
        let before = sizes.commitID
        sizes.measure(window: CGSize(width: 700, height: 740), em: 13)
        sizes.measure(window: CGSize(width: 1180, height: 740), em: 13)
        #expect(await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(5)) { clock.started == 2 && clock.sleepers == 1 })
        clock.advance()
        #expect(await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(5)) { clock.sleepers == 0 })
        #expect(sizes.commitID == before)
        #expect(sizes.window == WindowSize(width: .wide))
    }

    @Test func aNewTextSizeCommitsAtOnce() {
        let clock = ManualClock()
        let sizes = sizes(clock: clock)
        sizes.measure(window: CGSize(width: 640, height: 420), em: 13)
        #expect(sizes.window == WindowSize(width: .medium))
        sizes.measureWindowAgain(em: 18)
        #expect(sizes.window == WindowSize(width: .narrow, isShort: true))
        sizes.measure(tiles: [tile: CGSize(width: 640, height: 380)], em: 13, columnsInset: 219)
        sizes.measure(tiles: [tile: CGSize(width: 640, height: 380)], em: 18, columnsInset: 219)
        #expect(sizes.tiles[tile]?.size == WindowSize(width: .narrow, isShort: true))
    }

    /// Splitting or closing a tile restyles its neighbors with it.
    @Test func aTileComingOrGoingCommitsAtOnce() {
        let clock = ManualClock()
        let sizes = sizes(clock: clock)
        sizes.measure(tiles: [tile: CGSize(width: 1000, height: 700)], em: 13, columnsInset: 219)
        sizes.measure(tiles: [tile: CGSize(width: 500, height: 700), other: CGSize(width: 499, height: 700)], em: 13, columnsInset: 219)
        #expect(sizes.tiles[tile]?.size.width == .narrow)
        #expect(sizes.tiles[other]?.size.width == .narrow)
        sizes.measure(tiles: [other: CGSize(width: 1000, height: 700)], em: 13, columnsInset: 219)
        #expect(sizes.tiles[tile] == nil)
        #expect(sizes.tiles[other]?.size.width == .wide)
    }

    /// The give at a line: back and forth across 520 points, a Narrow tile
    /// stays Narrow until 546.
    @Test func aTileKeepsItsClassForAWhile() {
        let clock = ManualClock()
        let sizes = sizes(clock: clock)
        sizes.measure(tiles: [tile: CGSize(width: 500, height: 700)], em: 13, columnsInset: 219)
        sizes.beginLive(.windowResize)
        for width in [519.0, 521, 530, 545, 521] {
            sizes.measure(tiles: [tile: CGSize(width: width, height: 700)], em: 13, columnsInset: 219)
        }
        sizes.endLive(.windowResize)
        #expect(sizes.tiles[tile]?.size.width == .narrow)
    }

    /// `--window-size narrow,short`: every size is it, Columns' room still
    /// measured.
    @Test func aForcedSizeIsEverySize() {
        let clock = ManualClock()
        let sizes = sizes(clock: clock, forced: WindowSize(width: .narrow, isShort: true))
        sizes.measure(window: CGSize(width: 1400, height: 900), em: 13)
        sizes.measure(tiles: [tile: CGSize(width: 1200, height: 860)], em: 13, columnsInset: 219)
        #expect(sizes.window == WindowSize(width: .narrow, isShort: true))
        #expect(sizes.tiles[tile] == TileSize(size: WindowSize(width: .narrow, isShort: true), columnsFit: true))
    }

    @Test func offNothingIsMeasured() {
        let clock = ManualClock()
        let sizes = sizes(clock: clock, isActive: false, forced: WindowSize(width: .narrow))
        let changed = changesObserved(of: sizes) {
            sizes.measure(window: CGSize(width: 400, height: 300), em: 13)
            sizes.measure(tiles: [tile: CGSize(width: 400, height: 300)], em: 13, columnsInset: 219)
            sizes.beginLive(.windowResize)
            sizes.endLive(.windowResize)
            sizes.beginLive(.sizeTransition)
            sizes.endLive(.sizeTransition)
        }
        #expect(!changed)
        #expect(sizes.window == nil)
        #expect(sizes.tiles.isEmpty)
        #expect(sizes.commitID == 0)
        #expect(sizes.forced == nil)
    }

    // MARK: A turn

    private func layout(_ tiles: [Tile], _ arrangement: TileArrangement) -> TileLayout {
        var layout = TileLayout(solo: tiles[0])
        for tile in tiles.dropFirst() {
            _ = layout.split(layout.tiles.last!.id, edge: .trailing, adding: tile, limit: 6)
        }
        layout.arrange(arrangement)
        return layout
    }

    /// An iPad's tiles turned upright from sideways: nothing a view reads
    /// changes as the turn lays them out at their new sizes (UIKit animates
    /// that layout, and rows restyled in it showed other messages than the
    /// newest as the list slid to them), and the turn's end commits once,
    /// at the sizes they came to rest at.
    @Test(arguments: [2, 4])
    func aTurnCommitsOnceItEnds(count: Int) {
        let clock = ManualClock()
        let sizes = sizes(clock: clock)
        let tiles = (0..<count).map { _ in Tile(bufferID: nil) }
        let layout = layout(tiles, count == 4 ? .grid : .sideBySide)
        let minimum = TileFit.minimum(textScale: 16.0 / 13, isPhone: false)
        let rest: @MainActor (CGSize) -> [TileID: CGSize] = { area in
            TileArea.restingSizes(
                layout, solo: tiles[0], size: area, minimum: minimum, spacing: 1, foldsAlways: false, followsShape: false
            )
        }
        // Sideways: 1180 × 776, the tiles' area the whole width.
        let sideways = CGSize(width: 1180, height: 700)
        sizes.measure(window: CGSize(width: 1180, height: 776), em: 16)
        sizes.tileArea(sideways, layout: rest)
        sizes.measure(tiles: rest(sideways), em: 16, columnsInset: 219)
        let before = sizes.commitID

        sizes.beginLive(.sizeTransition)
        let uprightArea = CGSize(width: 820, height: 1060)
        let upright = rest(uprightArea)
        #expect(upright.count == count)
        let changed = changesObserved(of: sizes) {
            sizes.measure(window: CGSize(width: 820, height: 1136), em: 16)
            sizes.tileArea(uprightArea, layout: rest)
            sizes.measure(tiles: upright, em: 16, columnsInset: 219)
        }
        #expect(!changed, "a tile would have been restyled during the turn")
        #expect(sizes.commitID == before)
        #expect(clock.sleepers == 0, "nothing waits to commit while it turns")

        sizes.endLive(.sizeTransition)
        #expect(sizes.commitID == before + 1, "one commit, once it's over")
        #expect(sizes.window == WindowSize(width: .medium))
        for tile in tiles {
            let width = upright[tile.id].map { WindowSizeRules.width(Double($0.width), em: 16, was: nil) }
            #expect(width != nil)
            #expect(sizes.tiles[tile.id]?.size.width == width)
        }
        if count == 2 {
            // 410 points each upright: Narrow, Columns with no room.
            #expect(sizes.tiles[tiles[0].id] == TileSize(size: WindowSize(width: .narrow), columnsFit: false))
        }
    }

    // MARK: The panes follow the window

    /// A Mac window resized from Wide to Medium: its sidebar steps back to
    /// its rail beside the member list, so the commit that makes it Medium
    /// gives the conversation the rail's room, not the sidebar's it was
    /// measured with, and one commit lays out the panes and the style.
    @Test func aCommitThatChangesThePanesMeasuresTheTilesWhereTheyWillRest() {
        let clock = ManualClock()
        let sizes = sizes(clock: clock)
        // The sidebar 201 points wide, 57 at its rail, the list 172, at 13
        // points to the em.
        sizes.paneRoom { size in
            (size?.width == .wide || size == nil ? 201 : 57) + 172
        }
        let solo: @MainActor (CGSize) -> [TileID: CGSize] = { [tile] area in [tile: area] }
        sizes.measure(window: CGSize(width: 1180, height: 760), em: 13)
        sizes.tileArea(CGSize(width: 807, height: 760), layout: solo)
        sizes.measure(tiles: solo(CGSize(width: 807, height: 760)), em: 13, columnsInset: 190)
        #expect(sizes.window == WindowSize(width: .wide))
        #expect(sizes.tiles[tile] == TileSize(size: WindowSize(width: .medium), columnsFit: true))

        // Resized live to 800: beside the whole sidebar, the conversation
        // would be 427 points, Narrow; at the rail it's 571, Medium, and
        // Columns' text has 381 (29 em).
        let before = sizes.commitID
        sizes.beginLive(.windowResize)
        sizes.measure(window: CGSize(width: 800, height: 760), em: 13)
        sizes.tileArea(CGSize(width: 427, height: 760), layout: solo)
        sizes.measure(tiles: solo(CGSize(width: 427, height: 760)), em: 13, columnsInset: 190)
        #expect(sizes.pendingTiles[tile]?.size.width == .narrow, "as measured")
        sizes.endLive(.windowResize)
        #expect(sizes.commitID == before + 1, "one commit")
        #expect(sizes.window == WindowSize(width: .medium))
        #expect(sizes.tiles[tile] == TileSize(size: WindowSize(width: .medium), columnsFit: true), "where the rail leaves it")

        // Laid out at the rail, the measure agrees: nothing more commits.
        sizes.tileArea(CGSize(width: 571, height: 760), layout: solo)
        sizes.measure(tiles: solo(CGSize(width: 571, height: 760)), em: 13, columnsInset: 190)
        #expect(clock.sleepers == 0)
        #expect(sizes.commitID == before + 1)
    }

    /// Without a change of size, the panes' room isn't asked.
    @Test func aCommitAtTheSameSizeLeavesTheTilesAsMeasured() {
        let clock = ManualClock()
        let sizes = sizes(clock: clock)
        var asked = 0
        sizes.paneRoom { _ in
            asked += 1
            return 0
        }
        let solo: @MainActor (CGSize) -> [TileID: CGSize] = { [tile] area in [tile: area] }
        sizes.measure(window: CGSize(width: 1180, height: 760), em: 13)
        sizes.tileArea(CGSize(width: 807, height: 760), layout: solo)
        asked = 0
        sizes.measure(tiles: solo(CGSize(width: 807, height: 760)), em: 13, columnsInset: 190)
        #expect(sizes.tiles[tile]?.size.width == .medium)
        #expect(asked == 0)
    }

    // MARK: Demo arguments

    /// `--window-size narrow,short` holds every size, in demo mode only;
    /// `apply` steps over it and `--window-sizes`.
    @Test func theDemosSizeArguments() {
        #expect(DemoArguments.forcedWindowSize(from: ["Vela", "--demo", "--window-size", "narrow"]) == WindowSize(width: .narrow))
        #expect(DemoArguments.forcedWindowSize(from: ["Vela", "--demo", "--window-size", "medium,short"]) == WindowSize(width: .medium, isShort: true))
        #expect(DemoArguments.forcedWindowSize(from: ["Vela", "--demo", "--window-size", "wide,tall"]) == nil)
        #expect(DemoArguments.forcedWindowSize(from: ["Vela", "--demo", "--window-size", "short"]) == nil)
        #expect(DemoArguments.forcedWindowSize(from: ["Vela", "--demo", "--window-size"]) == nil)
        #expect(DemoArguments.forcedWindowSize(from: ["Vela", "--window-size", "narrow"]) == nil, "demo mode's")
        let settings = AppModel.demo().settings
        DemoArguments.apply(["Vela", "--demo", "--window-sizes", "on", "--window-size", "narrow", "--theme", "Nord"], to: settings)
        #expect(settings[.appearanceTheme] == "Nord")
    }

    /// Off, a chat style reads none of the choices: the same style as
    /// 2.6's, whatever settings.json says.
    @Test func offTheChatStyleHasNoChoices() throws {
        let app = AppModel.demo()
        app.settings[.chatLayoutBySizeNarrow] = .columns
        app.settings[.chatDensityBySizeShort] = .compact
        app.settings.choose(.comfortable)
        let style = ChatStyle(settings: app.settings)
        #expect(style.bySize == BySizeChoices())
        #expect(style.densityChoice == nil)
        #expect(style.spacingScale == 1)
        #expect(BySizeChoices(settings: app.settings).messageStyle.narrow == .columns)
    }
}
