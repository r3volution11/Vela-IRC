// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppKit
import Foundation
import Testing
import VelaCore
import VelaMedia
@testable import VelaUI

/// A player's view that counts its moves into and out of windows: AVKit's
/// player view rebuilds and shows its controls at each one (#246). AppKit
/// calls `viewDidMoveToWindow` for a move within the window too, which
/// AVKit lets pass, so only a change of window counts.
private final class WindowCountingView: NSView {
    private(set) var windowMoves = 0
    private weak var lastWindow: NSWindow?

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard window !== lastWindow else { return }
        lastWindow = window
        windowMoves += 1
    }
}

/// Stands in for a web view or AVKit player.
@MainActor
private final class FakeSurface: EmbedPlaybackSurface {
    let source: EmbedPlayerSource
    private let countingView = WindowCountingView(frame: NSRect(x: 0, y: 0, width: 10, height: 10))
    var view: NSView { countingView }
    /// How many times the view moved into or out of a window.
    var windowMoves: Int { countingView.windowMoves }
    var isInFullscreen = false
    var onEvent: ((EmbedPlaybackEvent) -> Void)?
    private(set) var pauseCount = 0
    private(set) var playCount = 0
    private(set) var isStopped = false

    init(source: EmbedPlayerSource) {
        self.source = source
    }

    func pause() { pauseCount += 1 }

    func play() { playCount += 1 }

    func stop() {
        isStopped = true
        view.removeFromSuperview()
    }
}

/// A store with fake surfaces and deferred work that runs only when asked.
@MainActor
private final class Harness {
    private(set) var surfaces: [FakeSurface] = []
    private var deferred: [@MainActor () -> Void] = []
    lazy var store = EmbedPlayerStore(
        makeSurface: { [unowned self] source in
            let surface = FakeSurface(source: source)
            surfaces.append(surface)
            return surface
        },
        deferral: { [unowned self] _, work in deferred.append(work) }
    )

    /// Runs deferred work, as if the grace period passed.
    func runDeferred() {
        while !deferred.isEmpty {
            let work = deferred
            deferred = []
            work.forEach { $0() }
        }
    }

    var hasDeferredWork: Bool { !deferred.isEmpty }

    @discardableResult
    func start(_ key: EmbedPlayerKey) -> FakeSurface {
        store.start(key, source: .file(URL(string: "https://example.com/\(key.linkID).mp4")!), info: info(key))
        return surface(key)
    }

    func surface(_ key: EmbedPlayerKey) -> FakeSurface {
        // swiftlint:disable:next force_cast
        store.surface(for: key) as! FakeSurface
    }

    func info(_ key: EmbedPlayerKey) -> EmbedPlayerInfo {
        EmbedPlayerInfo(
            linkURL: URL(string: "https://example.com/\(key.linkID).mp4")!,
            title: key.linkID,
            provider: nil,
            siteName: "example.com",
            aspectRatio: 16.0 / 9.0
        )
    }
}

private func key(_ name: String, line: UUID = UUID()) -> EmbedPlayerKey {
    EmbedPlayerKey(lineID: line, linkID: name)
}

@MainActor
@Suite("Embed player store")
struct EmbedPlayerStoreTests {
    // MARK: One at a time

    @Test func startingAPlayerPausesTheOthers() {
        let harness = Harness()
        let a = harness.start(key("a"))
        let b = harness.start(key("b"))
        #expect(a.pauseCount == 1)
        #expect(b.pauseCount == 0)

        // Pressing play in A's own controls pauses B.
        a.onEvent?(.startedPlaying)
        #expect(b.pauseCount == 1)
        #expect(a.pauseCount == 1)
    }

    @Test func startingALivePlayerAgainKeepsItsSurface() {
        let harness = Harness()
        let k = key("a")
        let a = harness.start(k)
        let again = harness.start(k)
        #expect(a === again)
        #expect(harness.surfaces.count == 1)
    }

    @Test func stoppingRemovesThePlayer() {
        let harness = Harness()
        let k = key("a")
        let a = harness.start(k)
        harness.store.stop(k)
        #expect(a.isStopped)
        #expect(!harness.store.isLive(k))
        #expect(harness.store.placement(of: k) == nil)
        #expect(a.onEvent == nil)
    }

    // MARK: LRU

    @Test func keepsAtMostThreeLivePlayers() {
        let harness = Harness()
        let keys = (0..<4).map { key("v\($0)") }
        let first = harness.start(keys[0])
        for k in keys.dropFirst() { harness.start(k) }
        #expect(first.isStopped)
        #expect(!harness.store.isLive(keys[0]))
        #expect(keys.dropFirst().allSatisfy { harness.store.isLive($0) })
        #expect(harness.store.placements.count == EmbedPlayerStore.liveLimit)
    }

    @Test func playingCountsAsUse() {
        let harness = Harness()
        let a = harness.start(key("a"))
        let b = harness.start(key("b"))
        harness.start(key("c"))
        a.onEvent?(.startedPlaying)
        harness.start(key("d"))
        #expect(!a.isStopped)
        #expect(b.isStopped)
    }

    @Test func neverEvictsTheExpandedPlayer() {
        let harness = Harness()
        let ka = key("a")
        let a = harness.start(ka)
        #expect(harness.store.expand(ka))
        let b = harness.start(key("b"))
        harness.start(key("c"))
        harness.start(key("d"))
        #expect(!a.isStopped)
        #expect(b.isStopped)
        #expect(harness.store.expandedKey == ka)
    }

    // MARK: Hosts

    @Test func hostAdoptsTheViewWhenPlacementMatches() {
        let harness = Harness()
        let k = key("a")
        let a = harness.start(k)
        let inline = NSView(frame: NSRect(x: 0, y: 0, width: 320, height: 180))
        let expanded = NSView(frame: NSRect(x: 0, y: 0, width: 800, height: 450))
        harness.store.attach(expanded, for: k, placement: .expanded)
        #expect(a.view.superview == nil)
        harness.store.attach(inline, for: k, placement: .inline)
        #expect(a.view.superview === inline)
        #expect(a.view.frame == inline.bounds)
        #expect(a.view.autoresizingMask == [.width, .height])
    }

    @Test func detachedPlayerPausesAfterTheGracePeriod() {
        let harness = Harness()
        let k = key("a")
        let a = harness.start(k)
        let row = NSView()
        harness.store.attach(row, for: k, placement: .inline)
        harness.store.detach(row, for: k)
        #expect(a.view.superview == nil)
        #expect(a.pauseCount == 0)
        #expect(harness.hasDeferredWork)
        harness.runDeferred()
        #expect(a.pauseCount == 1)
        #expect(harness.store.isLive(k))
    }

    @Test func rowRebuiltWithinTheGracePeriodKeepsPlaying() {
        let harness = Harness()
        let k = key("a")
        let a = harness.start(k)
        let oldRow = NSView()
        harness.store.attach(oldRow, for: k, placement: .inline)
        harness.store.detach(oldRow, for: k)
        let newRow = NSView()
        harness.store.attach(newRow, for: k, placement: .inline)
        #expect(a.view.superview === newRow)
        harness.runDeferred()
        #expect(a.pauseCount == 0)
    }

    @Test func newHostBeforeOldOneGoesAwayMovesTheViewAtOnce() {
        let harness = Harness()
        let k = key("a")
        let a = harness.start(k)
        let oldRow = NSView()
        let newRow = NSView()
        harness.store.attach(oldRow, for: k, placement: .inline)
        harness.store.attach(newRow, for: k, placement: .inline)
        #expect(a.view.superview === newRow)
        // An update of the old host doesn't take it back.
        harness.store.attach(oldRow, for: k, placement: .inline)
        #expect(a.view.superview === newRow)
        // The old host no longer holds the view, so it leaves it alone.
        harness.store.detach(oldRow, for: k)
        #expect(a.view.superview === newRow)
        #expect(!harness.hasDeferredWork)
        #expect(a.pauseCount == 0)
    }

    @Test func oldHostLeavingHandsTheViewToTheRemainingHost() {
        let harness = Harness()
        let k = key("a")
        let a = harness.start(k)
        let first = NSView()
        let second = NSView()
        harness.store.attach(first, for: k, placement: .inline)
        harness.store.attach(second, for: k, placement: .inline)
        harness.store.detach(second, for: k)
        #expect(a.view.superview === first)
        harness.runDeferred()
        #expect(a.pauseCount == 0)
    }

    // MARK: Staying in the window (#246)

    /// An offscreen window, and a row's host for `key` as `EmbedPlayerHost`
    /// makes it: registered before SwiftUI puts it in the window.
    private func window() -> NSWindow {
        let window = NSWindow(contentRect: NSRect(x: -4000, y: -4000, width: 640, height: 480), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = NSView(frame: NSRect(x: 0, y: 0, width: 640, height: 480))
        return window
    }

    private func row(for k: EmbedPlayerKey, in harness: Harness) -> EmbedPlayerContainerView {
        let row = EmbedPlayerContainerView(frame: NSRect(x: 0, y: 0, width: 320, height: 180))
        row.store = harness.store
        row.registration = (k, .inline)
        harness.store.attach(row, for: k, placement: .inline)
        return row
    }

    /// Switching to another conversation and back: the row goes and a new
    /// one comes, but the player never leaves its window. It waits there,
    /// hidden, and moves into the new row once that row is in the window,
    /// so AVKit isn't told it moved to a window and doesn't show its
    /// controls (before #246 it left with its row, and came back with the
    /// new one: two moves, and a flash of the controls).
    @Test func comingBackToAConversationNeverTakesThePlayerOutOfItsWindow() throws {
        let harness = Harness()
        let k = key("a")
        let a = harness.start(k)
        let window = window()
        defer { window.close() }
        let content = try #require(window.contentView)
        let oldRow = row(for: k, in: harness)
        content.addSubview(oldRow)
        #expect(a.view.superview === oldRow)
        #expect(a.view.window === window)
        let moves = a.windowMoves

        // Away: the row leaves the window, then SwiftUI dismantles it.
        oldRow.removeFromSuperview()
        harness.store.detach(oldRow, for: k)
        #expect(a.view.window === window, "the player left its window with its row")
        #expect(a.view.superview is EmbedPlayerParkingView)
        #expect(a.view.isHiddenOrHasHiddenAncestor, "a parked player shows")
        #expect(!EmbedPlayerStore.isHosted(a.view))
        // Without a host, it pauses after the grace, as before.
        harness.runDeferred()
        #expect(a.pauseCount == 1)
        #expect(harness.store.isLive(k))

        // Back: the new row is made, then put in the window.
        let newRow = row(for: k, in: harness)
        #expect(a.view.superview is EmbedPlayerParkingView, "it went into a row outside the window")
        content.addSubview(newRow)
        #expect(a.view.superview === newRow)
        #expect(a.view.frame == newRow.bounds)
        #expect(!a.view.isHiddenOrHasHiddenAncestor)
        #expect(a.windowMoves == moves, "the player moved to a window \(a.windowMoves - moves) times")
        #expect(a.pauseCount == 1, "coming back played or paused it")
    }

    /// A row rebuilt in place, its new host made before the old one goes:
    /// the player stays in the old row until the new one is in the window,
    /// then moves straight across, never parked and never paused.
    @Test func aRowRebuiltInPlaceHandsThePlayerAcrossInTheWindow() throws {
        let harness = Harness()
        let k = key("a")
        let a = harness.start(k)
        let window = window()
        defer { window.close() }
        let content = try #require(window.contentView)
        let oldRow = row(for: k, in: harness)
        content.addSubview(oldRow)
        let moves = a.windowMoves

        let newRow = row(for: k, in: harness)
        #expect(a.view.superview === oldRow, "it left a row in the window for one outside it")
        content.addSubview(newRow)
        #expect(a.view.superview === newRow)
        oldRow.removeFromSuperview()
        harness.store.detach(oldRow, for: k)
        #expect(a.view.superview === newRow)
        #expect(a.windowMoves == moves)
        #expect(!harness.hasDeferredWork)
        #expect(a.pauseCount == 0)
    }

    /// A muted loop (a Reddit "GIF") waiting in the parking view doesn't
    /// play when its spot is reported in view; it does once a row has it.
    @Test func aParkedLoopWaitsForItsRow() throws {
        let harness = Harness()
        let k = key("loop")
        harness.store.start(k, source: .silentLoop(URL(string: "https://example.com/loop.mp4")!), info: harness.info(k))
        let loop = harness.surface(k)
        let window = window()
        defer { window.close() }
        let content = try #require(window.contentView)
        let oldRow = row(for: k, in: harness)
        content.addSubview(oldRow)
        oldRow.removeFromSuperview()
        harness.store.detach(oldRow, for: k)
        #expect(loop.view.superview is EmbedPlayerParkingView)
        harness.store.inlineVisibilityChanged(k, isVisible: true)
        #expect(loop.playCount == 0)

        content.addSubview(row(for: k, in: harness))
        harness.store.inlineVisibilityChanged(k, isVisible: true)
        #expect(loop.playCount == 1)
    }

    /// One parking view per window, at the back, made only when needed.
    @Test func eachWindowHasOneParkingView() throws {
        let harness = Harness()
        let window = window()
        defer { window.close() }
        let content = try #require(window.contentView)
        for name in ["a", "b"] {
            let k = key(name)
            harness.start(k)
            let row = row(for: k, in: harness)
            content.addSubview(row)
            row.removeFromSuperview()
            harness.store.detach(row, for: k)
        }
        let parking = content.subviews.compactMap { $0 as? EmbedPlayerParkingView }
        #expect(parking.count == 1)
        #expect(parking.first?.subviews.count == 2)
        #expect(content.subviews.first === parking.first)
        #expect(parking.first?.isHidden == true)
        #expect(parking.first?.isAccessibilityElement() == false)
    }

    // MARK: Pause rules

    @Test func scrollingOutOfViewPausesInlinePlayers() {
        let harness = Harness()
        let k = key("a")
        let a = harness.start(k)
        harness.store.inlineVisibilityChanged(k, isVisible: true)
        #expect(a.pauseCount == 0)
        harness.store.inlineVisibilityChanged(k, isVisible: false)
        #expect(a.pauseCount == 1)
        #expect(harness.store.isLive(k))
    }

    @Test func scrollingTheLineAwayDoesNotPauseTheExpandedPlayer() {
        let harness = Harness()
        let k = key("a")
        let a = harness.start(k)
        harness.store.expand(k)
        harness.store.inlineVisibilityChanged(k, isVisible: false)
        #expect(a.pauseCount == 0)
    }

    @Test func switchingConversationsPausesAllAndCollapses() {
        let harness = Harness()
        let ka = key("a")
        let kb = key("b")
        let a = harness.start(ka)
        let b = harness.start(kb)
        harness.store.expand(kb)
        let pausesBefore = (a.pauseCount, b.pauseCount)
        #expect(harness.store.selectedBufferChanged())
        #expect(a.pauseCount == pausesBefore.0 + 1)
        #expect(b.pauseCount == pausesBefore.1 + 1)
        #expect(harness.store.expandedKey == nil)
        #expect(harness.store.placement(of: kb) == .inline)
        #expect(harness.store.isLive(ka) && harness.store.isLive(kb))
    }

    @Test func automaticPausesLeaveFullscreenPlayersAlone() {
        let harness = Harness()
        let k = key("a")
        let a = harness.start(k)
        let row = NSView()
        harness.store.attach(row, for: k, placement: .inline)
        a.isInFullscreen = true
        harness.store.inlineVisibilityChanged(k, isVisible: false)
        harness.store.selectedBufferChanged()
        // The row went away while the view was in the full-screen window.
        a.view.removeFromSuperview()
        harness.store.detach(row, for: k)
        harness.runDeferred()
        #expect(a.pauseCount == 0)
    }

    /// A divider between tiles dragged: a muted loop (a Reddit "GIF") that
    /// comes back into view meanwhile waits, and plays once it's let go.
    @Test func aLoopComingIntoViewDuringADividerDragWaitsForTheRelease() {
        let harness = Harness()
        let k = key("loop")
        harness.store.start(k, source: .silentLoop(URL(string: "https://example.com/loop.mp4")!), info: harness.info(k))
        let loop = harness.surface(k)
        harness.store.attach(NSView(), for: k, placement: .inline)
        harness.store.inlineVisibilityChanged(k, isVisible: false)
        let plays = loop.playCount

        harness.store.suspendForDrag()
        harness.store.inlineVisibilityChanged(k, isVisible: true)
        #expect(loop.playCount == plays, "held during the drag")

        harness.store.resumeAfterDrag { _ in true }
        #expect(loop.playCount > plays, "plays once it's let go")
    }

    @Test func stopAllStopsEverything() {
        let harness = Harness()
        let ka = key("a")
        let a = harness.start(ka)
        let b = harness.start(key("b"))
        harness.store.expand(ka)
        harness.store.stopAll()
        #expect(a.isStopped && b.isStopped)
        #expect(harness.store.placements.isEmpty)
        #expect(harness.store.expandedKey == nil)
    }

    @Test func theWindowsContentGoingAwayStopsEveryPlayer() {
        let harness = Harness()
        let a = harness.start(key("a"))
        let b = harness.start(key("b"))
        harness.store.windowContentDisappeared()
        #expect(a.isStopped && b.isStopped)
        #expect(harness.store.placements.isEmpty)
    }

    /// On iPhone and iPad, AVKit's full screen covers the window's content,
    /// and SwiftUI says the content disappeared: the player going full
    /// screen, and the others, stay (#250).
    @Test func aPlayerGoingFullScreenOverTheWindowsContentStopsNothing() {
        let harness = Harness()
        let ka = key("a"), kb = key("b")
        let a = harness.start(ka)
        let b = harness.start(kb)
        a.isInFullscreen = true
        harness.store.windowContentDisappeared()
        #expect(!a.isStopped && !b.isStopped)
        #expect(harness.store.isLive(ka) && harness.store.isLive(kb))
        // Out of full screen, the window closing stops them again.
        a.isInFullscreen = false
        harness.store.windowContentDisappeared()
        #expect(a.isStopped && b.isStopped)
    }

    // MARK: Expand and collapse

    @Test func expandMovesTheViewToTheExpandedHostAndBack() {
        let harness = Harness()
        let k = key("a")
        let a = harness.start(k)
        let row = NSView()
        harness.store.attach(row, for: k, placement: .inline)
        harness.store.inlineVisibilityChanged(k, isVisible: true)

        #expect(harness.store.expand(k))
        #expect(harness.store.placement(of: k) == .expanded)
        #expect(harness.store.expandedKey == k)
        // No expanded host yet: the view stays where it is.
        #expect(a.view.superview === row)

        // The overlay's host appears, then the row swaps its host for the placeholder.
        let overlay = NSView(frame: NSRect(x: 0, y: 0, width: 960, height: 540))
        harness.store.attach(overlay, for: k, placement: .expanded)
        #expect(a.view.superview === overlay)
        #expect(a.view.frame == overlay.bounds)
        harness.store.detach(row, for: k)
        #expect(a.view.superview === overlay)

        let result = harness.store.collapse()
        #expect(result == EmbedPlayerStore.CollapseResult(key: k, inlineSpotVisible: true))
        #expect(harness.store.placement(of: k) == .inline)
        #expect(harness.store.expandedKey == nil)

        // The row shows its host again, then the overlay goes away.
        let newRow = NSView()
        harness.store.attach(newRow, for: k, placement: .inline)
        #expect(a.view.superview === newRow)
        harness.store.detach(overlay, for: k)
        #expect(a.view.superview === newRow)
        harness.runDeferred()
        #expect(a.pauseCount == 0)
    }

    @Test func collapseReportsAnInlineSpotOutOfView() {
        let harness = Harness()
        let k = key("a")
        harness.start(k)
        harness.store.expand(k)
        harness.store.inlineSpotDisappeared(k)
        #expect(harness.store.collapse()?.inlineSpotVisible == false)
    }

    @Test func expandingAnotherPlayerReturnsTheFirst() {
        let harness = Harness()
        let ka = key("a")
        let kb = key("b")
        harness.start(ka)
        harness.start(kb)
        harness.store.expand(ka)
        harness.store.expand(kb)
        #expect(harness.store.expandedKey == kb)
        #expect(harness.store.placement(of: ka) == .inline)
        #expect(harness.store.placement(of: kb) == .expanded)
    }

    @Test func noExpandOrCollapseDuringFullscreen() {
        let harness = Harness()
        let ka = key("a")
        let kb = key("b")
        let a = harness.start(ka)
        harness.start(kb)
        a.isInFullscreen = true
        #expect(!harness.store.expand(kb))
        #expect(harness.store.expandedKey == nil)

        a.isInFullscreen = false
        harness.store.expand(ka)
        a.isInFullscreen = true
        #expect(harness.store.collapse() == nil)
        #expect(harness.store.expandedKey == ka)
    }

    @Test func fullscreenPlayerIsNotMovedUntilItExits() {
        let harness = Harness()
        let k = key("a")
        let a = harness.start(k)
        let row = NSView()
        harness.store.attach(row, for: k, placement: .inline)
        let fullscreenWindowContent = NSView()
        a.isInFullscreen = true
        fullscreenWindowContent.addSubview(a.view)
        // A rebuilt row registers while the player is in full screen.
        let newRow = NSView()
        harness.store.attach(newRow, for: k, placement: .inline)
        #expect(a.view.superview === fullscreenWindowContent)

        // Leaving full screen puts it back in the old row; the store moves it.
        a.isInFullscreen = false
        row.addSubview(a.view)
        a.onEvent?(.exitedFullscreen)
        harness.runDeferred()
        #expect(a.view.superview === newRow)
        #expect(a.pauseCount == 0)
    }

    @Test func expandStartsNothingByItself() {
        let harness = Harness()
        #expect(!harness.store.expand(key("a")))
        #expect(harness.store.collapse() == nil)
    }
}

/// With tiles, a player pauses only as its conversation leaves the
/// screen: switching between tiles on screen pauses nothing.
@MainActor
@Suite("Embed player store: what's on screen")
struct EmbedPlayerScreenTests {
    private let vela = BufferID(networkID: UUID(), foldedName: "#vela")
    private let swift = BufferID(networkID: UUID(), foldedName: "#swift")

    private func start(_ harness: Harness, _ key: EmbedPlayerKey, in buffer: BufferID?) -> FakeSurface {
        harness.store.start(
            key, source: .file(URL(string: "https://example.com/\(key.linkID).mp4")!), info: harness.info(key), bufferID: buffer
        )
        return harness.surface(key)
    }

    @Test func playersInConversationsStillOnScreenPlayOn() {
        let harness = Harness()
        let ka = key("a")
        let kb = key("b")
        let a = start(harness, ka, in: vela)
        let b = start(harness, kb, in: swift)
        let pausesBefore = (a.pauseCount, b.pauseCount)

        // Both tiles on screen: the tile switched, nothing pauses.
        #expect(!harness.store.screenChanged(shown: [vela, swift]))
        #expect(a.pauseCount == pausesBefore.0)
        #expect(b.pauseCount == pausesBefore.1)

        // #swift left: only its player pauses.
        harness.store.screenChanged(shown: [vela])
        #expect(a.pauseCount == pausesBefore.0)
        #expect(b.pauseCount == pausesBefore.1 + 1)
        #expect(harness.store.isLive(kb), "paused, not stopped")
    }

    @Test func anExpandedPlayerReturnsToItsLineOnlyAsItsConversationLeaves() {
        let harness = Harness()
        let ka = key("a")
        _ = start(harness, ka, in: vela)
        harness.store.expand(ka)
        #expect(!harness.store.screenChanged(shown: [vela, swift]))
        #expect(harness.store.expandedKey == ka)
        #expect(harness.store.bufferID(of: ka) == vela)
        #expect(harness.store.screenChanged(shown: [swift]))
        #expect(harness.store.expandedKey == nil)
        #expect(harness.store.placement(of: ka) == .inline)
    }

    @Test func aPlayerThatDidntSayWhereItIsPausesAsBefore() {
        let harness = Harness()
        let ka = key("a")
        let a = start(harness, ka, in: nil)
        let before = a.pauseCount
        harness.store.screenChanged(shown: [vela])
        #expect(a.pauseCount == before + 1)
        // Stopping forgets where it was.
        let kb = key("b")
        _ = start(harness, kb, in: swift)
        harness.store.stop(kb)
        #expect(harness.store.bufferID(of: kb) == nil)
    }
}
