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

/// A window's sizes as they're measured and committed (`WindowSizes`): in
/// a drag, each part commits as its own room crosses its line, and a tile
/// restyles once a drag; a turn commits once it ends; a change otherwise
/// commits once it settles; the first measure, a new text size and a tile
/// coming or going commit at once; the panes, the tiles and the card's
/// sizes go a frame apart, in that order; and while off, nothing at all.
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
            _ = sizes.settledTiles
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

    /// Ends the frame between two parts, and waits for the next to go.
    private func nextFrame(_ clock: ManualClock) async {
        #expect(await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(2)) { clock.sleepers > 0 }, "something waits")
        let started = clock.started
        clock.advance()
        _ = await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(2)) { clock.sleepers == 0 || clock.started > started }
    }

    /// Columns, as a tile at each size shows it: Modern where it doesn't
    /// fit (`WindowSizeRules.messageStyle`).
    private func columnsRestyles(_ from: TileSize, _ to: TileSize) -> Bool {
        let none = BySizeChoices().messageStyle
        return WindowSizeRules.messageStyle(own: .columns, at: from, chosen: none) != WindowSizeRules.messageStyle(own: .columns, at: to, chosen: none)
    }

    /// A drag from 1180 to 640 points: the tile commits as its own room
    /// crosses its line, before the window's does; the window's crossing
    /// waits the frame after; the sizes the card goes by follow a frame
    /// after that, and those it comes by wait for the drag to end, and a
    /// frame more.
    @Test func aDragCommitsEachPartAsItsOwnRoomCrosses() async {
        let clock = ManualClock()
        let sizes = sizes(clock: clock)
        sizes.measure(window: CGSize(width: 1180, height: 740), em: 13)
        sizes.measure(tiles: [tile: CGSize(width: 808, height: 700)], em: 13, columnsInset: 219)
        await nextFrame(clock)
        #expect(sizes.settledTiles == sizes.tiles)
        let before = sizes.commitID

        sizes.beginLive(.windowResize)
        // 1000: the tile 628 points, Medium with room for Columns' text:
        // nothing crosses.
        let quiet = changesObserved(of: sizes) {
            sizes.measure(window: CGSize(width: 1000, height: 740), em: 13)
            sizes.measure(tiles: [tile: CGSize(width: 628, height: 700)], em: 13, columnsInset: 219)
        }
        #expect(!quiet)
        // 872: the tile 500 points, Narrow: it commits now, the window
        // (67 em, Medium) a frame later.
        let crossed = changesObserved(of: sizes) {
            sizes.measure(tiles: [tile: CGSize(width: 500, height: 700)], em: 13, columnsInset: 219)
        }
        #expect(crossed)
        #expect(sizes.commitID == before + 1)
        #expect(sizes.tiles[tile] == TileSize(size: WindowSize(width: .narrow), columnsFit: false))
        sizes.measure(window: CGSize(width: 872, height: 740), em: 13)
        #expect(sizes.window == WindowSize(width: .wide), "not in the tile's pass")
        #expect(sizes.steppedTiles[tile]?.size.width == .medium, "not in the tile's pass")
        await nextFrame(clock)
        #expect(sizes.window == WindowSize(width: .medium))
        #expect(sizes.commitID == before + 2)
        #expect(sizes.steppedTiles[tile]?.size.width == .medium, "not in the panes' pass")
        await nextFrame(clock)
        #expect(sizes.steppedTiles == sizes.tiles, "what the card goes by, a frame after")
        #expect(sizes.settledTiles[tile]?.size.width == .medium, "what it comes by waits for the drag")
        #expect(clock.sleepers == 0, "nothing waits while it's live")

        sizes.endLive(.windowResize)
        #expect(sizes.settledTiles[tile]?.size.width == .medium, "not in the let-go's pass")
        await nextFrame(clock)
        #expect(sizes.settledTiles == sizes.tiles)
        #expect(sizes.commitID == before + 2, "nothing more to commit at the end")
        #expect(sizes.isSettled)
    }

    /// The member list's case, 1180 to 740 points and back as one drag: the
    /// sidebar 201 points wide (57 at its rail, in a Medium window) and the
    /// member list 172, so the conversation is the window less 373 (229 at
    /// the rail). Going narrower, Columns gives way to Modern at 916, and
    /// the rail at 883 would bring it back: that waits, so the drag shows
    /// Modern from 916 on. Coming back it would be Columns at 793, then
    /// Modern beside the sidebar at 910, then Columns from 917: all of that
    /// waits for the end too, which restyles once. Never Columns, Modern,
    /// Columns in a drag.
    @Test func theMemberListDragRestylesOnceAndSettlesAtTheEnd() async {
        let clock = ManualClock()
        let sizes = sizes(clock: clock)
        sizes.restyles = columnsRestyles
        func panes() -> Double { (sizes.window?.width == .wide ? 201 : 57) + 172 }
        func at(_ width: Double) async {
            sizes.measure(window: CGSize(width: width, height: 760), em: 13)
            while sizes.isWaitingAFrame { await nextFrame(clock) }
            sizes.measure(tiles: [tile: CGSize(width: width - panes(), height: 760)], em: 13, columnsInset: 219)
            while sizes.isWaitingAFrame { await nextFrame(clock) }
        }
        let none = BySizeChoices().messageStyle
        func shown() -> ChatLayout? { sizes.tiles[tile].map { WindowSizeRules.messageStyle(own: .columns, at: $0, chosen: none) } }
        await at(1180)
        #expect(shown() == .columns)

        sizes.beginLive(.windowResize)
        var styles: [ChatLayout?] = [shown()]
        var widths: [Double] = []
        for width in Array(stride(from: 1180.0, through: 740, by: -1)) + Array(stride(from: 741.0, through: 1180, by: 1)) {
            await at(width)
            if shown() != styles.last {
                styles.append(shown())
                widths.append(width)
            }
        }
        #expect(styles == [.columns, .grouped], "one restyle in the drag, at \(widths)")
        #expect(widths == [916])
        #expect(sizes.window == WindowSize(width: .wide))
        sizes.endLive(.windowResize)
        #expect(shown() == .columns, "the end settles it to what fits")
        #expect(sizes.tiles == sizes.pendingTiles)
    }

    /// The same drag in two, each let go at its end: each restyles once,
    /// narrower and wider.
    @Test(arguments: [(1180.0, 740.0, [ChatLayout.columns, .grouped], [916.0]), (740.0, 1180.0, [.grouped, .columns], [793.0])])
    func eachWayRestylesOnce(from: Double, to: Double, expected: [ChatLayout], at expectedWidths: [Double]) async {
        let clock = ManualClock()
        let sizes = sizes(clock: clock)
        sizes.restyles = columnsRestyles
        func panes() -> Double { (sizes.window?.width == .wide ? 201 : 57) + 172 }
        func at(_ width: Double) async {
            sizes.measure(window: CGSize(width: width, height: 760), em: 13)
            while sizes.isWaitingAFrame { await nextFrame(clock) }
            sizes.measure(tiles: [tile: CGSize(width: width - panes(), height: 760)], em: 13, columnsInset: 219)
            while sizes.isWaitingAFrame { await nextFrame(clock) }
        }
        let none = BySizeChoices().messageStyle
        func shown() -> ChatLayout? { sizes.tiles[tile].map { WindowSizeRules.messageStyle(own: .columns, at: $0, chosen: none) } }
        await at(from)
        // The tile as it rests beside the panes it has.
        await at(from)
        sizes.beginLive(.windowResize)
        var styles: [ChatLayout?] = [shown()]
        var widths: [Double] = []
        for width in stride(from: from, through: to, by: from < to ? 1 : -1) {
            await at(width)
            if shown() != styles.last {
                styles.append(shown())
                widths.append(width)
            }
        }
        sizes.endLive(.windowResize)
        while sizes.isWaitingAFrame { await nextFrame(clock) }
        #expect(styles == expected)
        #expect(widths == expectedWidths)
        #expect(shown() == expected.last, "nothing more at the end")
    }

    /// Let go at 913 points, the sidebar back and too little room beside it
    /// for Columns' text, once the drag from 740 restyled to Columns at
    /// 800: Modern waited for the end, which settles the tile once, and the
    /// card's sizes a frame after that.
    @Test func theLetGoSettlesTheTileThenTheCard() async {
        let clock = ManualClock()
        let sizes = sizes(clock: clock)
        sizes.restyles = columnsRestyles
        sizes.measure(window: CGSize(width: 740, height: 760), em: 13)
        sizes.measure(tiles: [tile: CGSize(width: 511, height: 760)], em: 13, columnsInset: 219)
        await nextFrame(clock)
        sizes.beginLive(.windowResize)
        sizes.measure(tiles: [tile: CGSize(width: 571, height: 760)], em: 13, columnsInset: 219)
        #expect(sizes.tiles[tile] == TileSize(size: WindowSize(width: .medium), columnsFit: true), "Columns, at 800")
        await nextFrame(clock)
        sizes.measure(window: CGSize(width: 913, height: 760), em: 13)
        #expect(sizes.window == WindowSize(width: .wide))
        await nextFrame(clock)
        sizes.measure(tiles: [tile: CGSize(width: 540, height: 760)], em: 13, columnsInset: 219)
        #expect(sizes.tiles[tile]?.columnsFit == true, "Modern again waits for the end")
        #expect(sizes.pendingTiles[tile]?.columnsFit == false)
        let commits = sizes.commitID

        sizes.endLive(.windowResize)
        #expect(sizes.commitID == commits + 1)
        #expect(sizes.tiles[tile] == TileSize(size: WindowSize(width: .medium), columnsFit: false))
        #expect(sizes.settledTiles[tile]?.size.width == .narrow, "the card's sizes not in the restyle's pass")
        #expect(sizes.steppedTiles[tile]?.columnsFit == true, "the card's sizes not in the restyle's pass")
        await nextFrame(clock)
        #expect(sizes.settledTiles == sizes.tiles)
        #expect(sizes.steppedTiles == sizes.tiles)
        #expect(sizes.isSettled)
    }

    // MARK: The card, through a drag

    /// The window size's card as the window would offer it now.
    private func card(_ app: AppModel, _ sizes: WindowSizes) -> SizeSwitchOffer? {
        WindowNoticeCandidates.sizeSwitch(app: app, sizes: sizes)
    }

    private static let narrowCard = SizeSwitchOffer(size: .narrow, own: .columns, shown: .grouped)

    /// A demo window in Columns, its one conversation `width` points wide
    /// (511: Narrow, so Modern; 571: Medium with room for Columns' text),
    /// settled.
    private func columnsWindow(_ clock: ManualClock, at width: Double) async -> (AppModel, WindowSizes, TileID) {
        let sizes = sizes(clock: clock)
        sizes.restyles = columnsRestyles
        sizes.restylesWaitForTheEnd = { false }
        let app = AppModel.demo()
        app.settings[.chatLayout] = .columns
        let tile = app.activeTileID
        sizes.measure(window: CGSize(width: width + 229, height: 760), em: 13)
        sizes.measure(tiles: [tile: CGSize(width: width, height: 760)], em: 13, columnsInset: 219)
        await nextFrame(clock)
        return (app, sizes, tile)
    }

    /// Columns back mid-drag (#144, the maintainer's decision of Dec 26):
    /// the card may go while the drag goes on, a frame after the restyle
    /// that brought Columns back, never in its pass.
    @Test func theCardGoesWithColumnsMidDrag() async {
        let clock = ManualClock()
        let (app, sizes, tile) = await columnsWindow(clock, at: 511)
        #expect(card(app, sizes) == Self.narrowCard, "Modern, settled: the card applies")

        sizes.beginLive(.windowResize)
        sizes.measure(tiles: [tile: CGSize(width: 571, height: 760)], em: 13, columnsInset: 219)
        #expect(sizes.tiles[tile] == TileSize(size: WindowSize(width: .medium), columnsFit: true), "Columns back, mid-drag")
        #expect(card(app, sizes) == Self.narrowCard, "not in the restyle's pass")
        await nextFrame(clock)
        #expect(sizes.isLive)
        #expect(sizes.settledTiles[tile]?.size.width == .narrow, "what it comes by waits for the end")
        #expect(card(app, sizes) == nil, "a frame after the restyle, mid-drag: it goes")

        sizes.endLive(.windowResize)
        await nextFrame(clock)
        #expect(card(app, sizes) == nil)
        #expect(sizes.isSettled)
    }

    /// Modern mid-drag: the card never comes while the drag goes on, nor in
    /// the let-go's pass, but a frame after it.
    @Test func theCardNeverComesMidDrag() async {
        let clock = ManualClock()
        let (app, sizes, tile) = await columnsWindow(clock, at: 571)
        #expect(card(app, sizes) == nil, "Columns")

        sizes.beginLive(.windowResize)
        sizes.measure(tiles: [tile: CGSize(width: 511, height: 760)], em: 13, columnsInset: 219)
        #expect(sizes.tiles[tile]?.size.width == .narrow, "Modern, mid-drag")
        await nextFrame(clock)
        #expect(sizes.steppedTiles == sizes.tiles)
        #expect(card(app, sizes) == nil, "held, mid-drag: it doesn't come")

        sizes.endLive(.windowResize)
        #expect(card(app, sizes) == nil, "not in the let-go's pass")
        await nextFrame(clock)
        #expect(card(app, sizes) == Self.narrowCard, "settled: it applies")
    }

    /// With VoiceOver on, Columns waits for the drag's end, and so the card
    /// stays through the drag: it goes a frame after the let-go's restyle.
    @Test func withVoiceOverTheCardGoesAFrameAfterTheLetGo() async {
        let clock = ManualClock()
        let (app, sizes, tile) = await columnsWindow(clock, at: 511)
        sizes.restylesWaitForTheEnd = { true }
        sizes.beginLive(.windowResize)
        sizes.measure(tiles: [tile: CGSize(width: 571, height: 760)], em: 13, columnsInset: 219)
        #expect(sizes.tiles[tile]?.columnsFit == false, "Columns waits for the end")
        #expect(clock.sleepers == 0)
        #expect(card(app, sizes) == Self.narrowCard)

        sizes.endLive(.windowResize)
        #expect(sizes.tiles[tile]?.columnsFit == true, "Columns, at the end")
        #expect(card(app, sizes) == Self.narrowCard, "not in the restyle's pass")
        await nextFrame(clock)
        #expect(card(app, sizes) == nil)
    }

    /// Two Narrow tiles in Modern, and Columns back in the active one as a
    /// tile divider is dragged: the card about it goes, and doesn't move to
    /// the other while the drag goes on (moving there is coming there).
    /// Once it's let go, the other's applies, where the window's cards go.
    @Test func midDragTheCardDoesntMoveToAnotherTile() async throws {
        let clock = ManualClock()
        let sizes = sizes(clock: clock)
        sizes.restyles = columnsRestyles
        sizes.restylesWaitForTheEnd = { false }
        let app = AppModel.demo()
        app.settings[.chatLayout] = .columns
        let session = try #require(app.sessions.first { $0.displayName == "Libera.Chat" })
        app.select(try #require(session.buffer(named: "#vela")))
        _ = app.split(.trailing, showing: try #require(session.buffer(named: "#swift")))
        _ = app.activateTile(number: 1)
        let ids = app.screenTiles.map(\.id)
        try #require(ids.count == 2)
        let (first, second) = (ids[0], ids[1])
        #expect(app.activeTileID == first)
        sizes.measure(window: CGSize(width: 1251, height: 760), em: 13)
        sizes.measure(tiles: [first: CGSize(width: 511, height: 760), second: CGSize(width: 511, height: 760)], em: 13, columnsInset: 219)
        await nextFrame(clock)
        #expect(card(app, sizes)?.tile == first)

        sizes.beginLive(.tileDivider)
        sizes.measure(tiles: [first: CGSize(width: 600, height: 760), second: CGSize(width: 422, height: 760)], em: 13, columnsInset: 219)
        #expect(sizes.tiles[first]?.columnsFit == true, "Columns back in the first")
        await nextFrame(clock)
        #expect(card(app, sizes) == nil, "the card goes, and doesn't move mid-drag")

        sizes.endLive(.tileDivider)
        await nextFrame(clock)
        let after = try #require(card(app, sizes), "the second tile's, once it's let go")
        #expect(after == Self.narrowCard)
        #expect(after.tile == nil, "where the window's cards go")
    }

    /// With VoiceOver on, a drag's restyles wait for its end (the rows
    /// made anew would move its cursor), its other changes of size don't.
    @Test func withVoiceOverADragsRestylesWaitForTheEnd() async {
        let clock = ManualClock()
        let sizes = sizes(clock: clock)
        sizes.restyles = columnsRestyles
        sizes.restylesWaitForTheEnd = { true }
        sizes.measure(window: CGSize(width: 1180, height: 760), em: 13)
        sizes.measure(tiles: [tile: CGSize(width: 1000, height: 760)], em: 13, columnsInset: 219)
        await nextFrame(clock)
        sizes.beginLive(.windowResize)
        // Wide to Medium, still Columns: that commits.
        sizes.measure(tiles: [tile: CGSize(width: 800, height: 760)], em: 13, columnsInset: 219)
        #expect(sizes.tiles[tile] == TileSize(size: WindowSize(width: .medium), columnsFit: true))
        await nextFrame(clock)
        // Modern: that waits.
        sizes.measure(tiles: [tile: CGSize(width: 500, height: 760)], em: 13, columnsInset: 219)
        #expect(sizes.tiles[tile] == TileSize(size: WindowSize(width: .medium), columnsFit: true))
        sizes.endLive(.windowResize)
        #expect(sizes.tiles[tile] == TileSize(size: WindowSize(width: .narrow), columnsFit: false), "at the end")
    }

    /// A turn into full screen while the window's edge is dragged: nothing
    /// commits until the turn's over; then the drag's crossings commit.
    @Test func aTurnHoldsWhatADragCommits() async {
        let clock = ManualClock()
        let sizes = sizes(clock: clock)
        sizes.measure(window: CGSize(width: 1180, height: 740), em: 13)
        await nextFrame(clock)
        sizes.beginLive(.windowResize)
        sizes.beginLive(.fullScreen)
        sizes.measure(window: CGSize(width: 700, height: 740), em: 13)
        #expect(sizes.window == WindowSize(width: .wide))
        sizes.endLive(.fullScreen)
        #expect(sizes.window == WindowSize(width: .medium))
        sizes.endLive(.windowResize)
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
        await nextFrame(clock)
        #expect(clock.started == 1)
        let before = sizes.commitID

        sizes.measure(tiles: [tile: CGSize(width: 500, height: 700)], em: 13, columnsInset: 219)
        #expect(sizes.commitID == before)
        #expect(await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(5)) { clock.sleepers == 1 })
        sizes.measure(tiles: [tile: CGSize(width: 1000, height: 700)], em: 13, columnsInset: 219)
        // The first wait called off, the second begun.
        #expect(await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(5)) { clock.started == 3 && clock.sleepers == 1 })
        #expect(sizes.commitID == before)

        clock.advance()
        #expect(await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(5)) { sizes.commitID == before + 1 })
        #expect(sizes.tiles[tile]?.size.width == .wide)
        // Only one commit, for the last; the card's sizes a frame later.
        #expect(sizes.settledTiles[tile]?.size.width == .medium)
        await nextFrame(clock)
        #expect(sizes.settledTiles[tile]?.size.width == .wide)
        #expect(clock.sleepers == 0)
        #expect(sizes.commitID == before + 1)
    }

    /// A size measured back to what's shown before it settles commits
    /// nothing.
    @Test func aChangeUndoneBeforeItSettlesCommitsNothing() async {
        let clock = ManualClock()
        let sizes = sizes(clock: clock)
        sizes.measure(window: CGSize(width: 1180, height: 740), em: 13)
        await nextFrame(clock)
        let before = sizes.commitID
        sizes.measure(window: CGSize(width: 700, height: 740), em: 13)
        sizes.measure(window: CGSize(width: 1180, height: 740), em: 13)
        #expect(await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(5)) { clock.started == 3 && clock.sleepers == 1 })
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
    /// newest as the list slid to them), and the turn's end commits the
    /// window's size, then the tiles' a frame later, at the sizes they came
    /// to rest at.
    @Test(arguments: [2, 4])
    func aTurnCommitsOnceItEnds(count: Int) async {
        let clock = ManualClock()
        let sizes = sizes(clock: clock)
        let tiles = (0..<count).map { _ in Tile(bufferID: nil) }
        let layout = layout(tiles, count == 4 ? .grid : .sideBySide)
        let minimum = TileFit.minimum(textScale: 16.0 / 13, isPhone: false)
        // Where each tile rests in an area of a size.
        let rest: @MainActor (CGSize) -> [TileID: CGSize] = { area in
            let fitted = TileArea.arranged(
                layout, size: area, fitSize: area, minimum: minimum, spacing: 1, foldsAlways: false, followsShape: false
            ).fitted
            return TileGeometry(fitted ?? layout.root, in: CGRect(origin: .zero, size: area), spacing: 1).tiles.mapValues(\.size)
        }
        // Sideways: 1180 × 776, the tiles' area the whole width.
        let sideways = CGSize(width: 1180, height: 700)
        sizes.measure(window: CGSize(width: 1180, height: 776), em: 16)
        sizes.measure(tiles: rest(sideways), em: 16, columnsInset: 219)
        await nextFrame(clock)
        let before = sizes.commitID

        sizes.beginLive(.sizeTransition)
        let uprightArea = CGSize(width: 820, height: 1060)
        let upright = rest(uprightArea)
        #expect(upright.count == count)
        let changed = changesObserved(of: sizes) {
            sizes.measure(window: CGSize(width: 820, height: 1136), em: 16)
            sizes.measure(tiles: upright, em: 16, columnsInset: 219)
        }
        #expect(!changed, "a tile would have been restyled during the turn")
        #expect(sizes.commitID == before)
        #expect(clock.sleepers == 0, "nothing waits to commit while it turns")

        sizes.endLive(.sizeTransition)
        #expect(sizes.commitID == before + 1, "the window's size, once it's over")
        #expect(sizes.window == WindowSize(width: .medium))
        // The tiles a frame later, if they changed (two upright are Narrow
        // as they were sideways).
        let tilesChanged = sizes.tiles != sizes.pendingTiles
        #expect(tilesChanged == (count == 4))
        await nextFrame(clock)
        #expect(sizes.commitID == before + (tilesChanged ? 2 : 1))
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

    // MARK: The panes, then the tiles

    /// A Mac window zoomed from Wide to Medium (no live resize): its
    /// sidebar steps back to its rail beside the member list. The window's
    /// size commits first, so the rail is laid out; the tiles a frame
    /// later, measured where the rail left them: the conversation never
    /// shows Modern beside the whole sidebar.
    @Test func thePanesCommitAFrameBeforeTheTiles() async {
        let clock = ManualClock()
        let sizes = sizes(clock: clock)
        sizes.measure(window: CGSize(width: 1180, height: 760), em: 13)
        sizes.measure(tiles: [tile: CGSize(width: 807, height: 760)], em: 13, columnsInset: 190)
        await nextFrame(clock)
        #expect(sizes.tiles[tile] == TileSize(size: WindowSize(width: .medium), columnsFit: true))

        // 800: beside the whole sidebar the conversation is 427 points,
        // Narrow; at the rail it's 571, Medium, and Columns' text has 381
        // (29 em).
        let before = sizes.commitID
        sizes.measure(window: CGSize(width: 800, height: 760), em: 13)
        sizes.measure(tiles: [tile: CGSize(width: 427, height: 760)], em: 13, columnsInset: 190)
        #expect(sizes.commitID == before)
        await nextFrame(clock)
        #expect(sizes.commitID == before + 1, "the window's size alone")
        #expect(sizes.window == WindowSize(width: .medium))
        #expect(sizes.tiles[tile]?.size.width == .medium)
        // Laid out at the rail.
        sizes.measure(tiles: [tile: CGSize(width: 571, height: 760)], em: 13, columnsInset: 190)
        #expect(sizes.commitID == before + 1, "not in the panes' pass")
        await nextFrame(clock)
        #expect(sizes.tiles[tile] == TileSize(size: WindowSize(width: .medium), columnsFit: true), "where the rail leaves it")
        #expect(sizes.commitID == before + 1, "nothing to commit: it never left Columns")
        #expect(sizes.isSettled)
    }

    /// The same as a live resize: the window crosses and commits, and the
    /// tiles measured in that pass beside the whole sidebar wait the frame,
    /// by which the rail's measure has come.
    @Test func aDragsPanesCommitAFrameBeforeItsTiles() async {
        let clock = ManualClock()
        let sizes = sizes(clock: clock)
        sizes.measure(window: CGSize(width: 1180, height: 760), em: 13)
        sizes.measure(tiles: [tile: CGSize(width: 807, height: 760)], em: 13, columnsInset: 190)
        await nextFrame(clock)
        sizes.beginLive(.windowResize)
        let before = sizes.commitID
        sizes.measure(window: CGSize(width: 800, height: 760), em: 13)
        #expect(sizes.commitID == before + 1)
        sizes.measure(tiles: [tile: CGSize(width: 427, height: 760)], em: 13, columnsInset: 190)
        #expect(sizes.tiles[tile]?.size.width == .medium, "not in the panes' pass")
        sizes.measure(tiles: [tile: CGSize(width: 571, height: 760)], em: 13, columnsInset: 190)
        await nextFrame(clock)
        #expect(sizes.tiles[tile] == TileSize(size: WindowSize(width: .medium), columnsFit: true))
        #expect(sizes.commitID == before + 1)
        sizes.endLive(.windowResize)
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

    /// Off (`--window-sizes off`), a chat style reads none of the choices:
    /// the same style as 2.6's, whatever settings.json says.
    @Test func offTheChatStyleHasNoChoices() throws {
        let app = AppModel.demo()
        app.settings[.chatLayoutBySizeNarrow] = .columns
        app.settings[.chatDensityBySizeShort] = .compact
        app.settings.choose(.comfortable)
        let style = ChatStyle(settings: app.settings, windowSizes: false)
        #expect(style.bySize == BySizeChoices())
        #expect(style.densityChoice == nil)
        #expect(style.spacingScale == 1)
        #expect(BySizeChoices(settings: app.settings).messageStyle.narrow == .columns)
    }

    // MARK: Fit layouts to the window

    /// Off (`navigation.fitToWindowSize`), what was committed goes in one
    /// transaction, and nothing measured afterwards commits: the window
    /// lays out as 2.6 does. Its readers are told, in the same change.
    @Test func turningTheSwitchOffClearsTheSizes() async {
        let clock = ManualClock()
        let sizes = sizes(clock: clock)
        sizes.measure(window: CGSize(width: 480, height: 700), em: 13)
        sizes.measure(tiles: [tile: CGSize(width: 440, height: 650)], em: 13, columnsInset: 219)
        await nextFrame(clock)
        #expect(sizes.window?.width == .narrow)
        #expect(sizes.tiles[tile]?.size.width == .narrow)
        let before = sizes.commitID
        let told = changesObserved(of: sizes) { sizes.setFits(false) }
        #expect(told)
        #expect(!sizes.isActive)
        #expect(sizes.window == nil)
        #expect(sizes.tiles.isEmpty && sizes.settledTiles.isEmpty && sizes.steppedTiles.isEmpty)
        #expect(sizes.commitID == before + 1, "one commit")
        #expect(sizes.isSettled, "nothing waits")
        #expect(!sizes.isWaitingAFrame)
        // Measures while off commit nothing.
        sizes.measure(window: CGSize(width: 1180, height: 740), em: 13)
        sizes.measure(tiles: [tile: CGSize(width: 808, height: 700)], em: 13, columnsInset: 219)
        sizes.beginLive(.windowResize)
        #expect(!sizes.isLive)
        #expect(sizes.window == nil && sizes.tiles.isEmpty)
        #expect(sizes.commitID == before + 1)
        #expect(sizes.shownLayout(in: tile, settings: AppModel.demo().settings) == nil)
    }

    /// On again, the first measures commit at once, as at launch, and Vela
    /// picks for the size again.
    @Test func turningTheSwitchOnCommitsTheNextMeasureAtOnce() async {
        let clock = ManualClock()
        let sizes = sizes(clock: clock)
        sizes.setFits(false)
        #expect(sizes.commitID == 1)
        sizes.measure(window: CGSize(width: 480, height: 700), em: 13)
        #expect(sizes.window == nil)
        sizes.setFits(true)
        #expect(sizes.isActive)
        #expect(sizes.window == nil, "nothing until it's measured")
        sizes.measure(window: CGSize(width: 480, height: 700), em: 13)
        #expect(sizes.window?.width == .narrow, "at once")
        sizes.measure(tiles: [tile: CGSize(width: 440, height: 650)], em: 13, columnsInset: 219)
        #expect(sizes.tiles[tile]?.size.width == .narrow, "at once: new tiles")
    }

    /// Off in the middle of a drag: it ends where it is. The lists that
    /// held their rows through it let go, nothing it waited for commits
    /// later, and the turn's failsafe never fires.
    @Test func turningTheSwitchOffMidDragEndsTheDrag() async {
        let clock = ManualClock()
        let sizes = sizes(clock: clock)
        var told: [Bool] = []
        _ = sizes.watchDrags { told.append($0) }
        sizes.measure(window: CGSize(width: 1180, height: 740), em: 13)
        sizes.measure(tiles: [tile: CGSize(width: 808, height: 700)], em: 13, columnsInset: 219)
        await nextFrame(clock)
        sizes.beginLive(.windowResize)
        #expect(told == [true])
        sizes.measure(window: CGSize(width: 680, height: 740), em: 13)
        // A turn too, with its failsafe waiting.
        sizes.beginLive(.fullScreen)
        sizes.setFits(false)
        #expect(told == [true, false], "let go")
        #expect(!sizes.isLive)
        sizes.endLive(.windowResize)
        #expect(sizes.window == nil && sizes.tiles.isEmpty)
        #expect(sizes.isSettled)
        // Nothing left to sleep on: no part waits for a frame.
        try? await Task.sleep(for: .milliseconds(20))
        #expect(clock.sleepers == 0)
    }

    /// A run with the window sizes off (`--window-sizes off`) stays off,
    /// whatever the switch says.
    @Test func theSwitchCantTurnOnARunWithoutThem() {
        let clock = ManualClock()
        let sizes = sizes(clock: clock, isActive: false)
        sizes.setFits(true)
        #expect(!sizes.isActive)
        sizes.setFits(false)
        sizes.setFits(true)
        sizes.measure(window: CGSize(width: 680, height: 700), em: 13)
        #expect(sizes.window == nil)
    }

    /// The chat style follows the switch: off, it reads none of the
    /// choices for each size, as with `--window-sizes off`; on, it does.
    /// The choices stay in the settings either way.
    @Test func theChatStyleFollowsTheSwitch() {
        let app = AppModel.demo()
        app.settings[.chatLayoutBySizeNarrow] = .columns
        app.settings.choose(.comfortable)
        app.settings[.navigationFitToWindowSize] = false
        let off = ChatStyle(settings: app.settings)
        #expect(off.bySize == BySizeChoices())
        #expect(off.densityChoice == nil)
        #expect(app.settings[.chatLayoutBySizeNarrow] == .columns, "kept")
        app.settings[.navigationFitToWindowSize] = true
        let on = ChatStyle(settings: app.settings)
        #expect(on.bySize.messageStyle.narrow == .columns)
        #expect(on.densityChoice == PresetChoice.comfortable.id)
        // A window's own say wins: the style changes with its sizes.
        #expect(ChatStyle(settings: app.settings, windowSizes: false).bySize == BySizeChoices())
    }

    /// On, as in every build since 2.7 (and in these tests), a chat style
    /// carries the choices and the density they're made from.
    @Test func onTheChatStyleHasTheChoices() throws {
        #expect(WindowSizeFeature.isActive)
        let app = AppModel.demo()
        app.settings[.chatLayoutBySizeNarrow] = .columns
        app.settings[.chatDensityBySizeShort] = .compact
        app.settings.choose(.comfortable)
        let style = ChatStyle(settings: app.settings)
        #expect(style.bySize == BySizeChoices(settings: app.settings))
        #expect(style.bySize.messageStyle.narrow == .columns)
        #expect(style.bySize.shortDensity == .compact)
        #expect(style.densityChoice == PresetChoice.comfortable.id)
    }
}
