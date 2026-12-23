// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Observation
import SwiftUI
import VelaCore
import VelaStore

/// A window's size and each of its tiles', as `WindowSizeRules` classes
/// them (Narrow, Medium, Wide, and Short), for Vela 2.7's responsive
/// layouts. One per window (`UIState.windowSizes`).
///
/// **Measured, then committed.** The window and the tile area report their
/// sizes as they're laid out (`measure(window:em:)`, `measure(tiles:…)`),
/// from geometry they already have: arithmetic per frame, and a pending
/// size written only when its class changes. Nothing observed changes
/// until a commit, so nothing is restyled while a window is resized:
/// - while something is live (a window's live resize or a turn into or out
///   of full screen, an iPhone or iPad turning, a pane or tile divider
///   dragged), nothing commits until it ends (`endLive(_:)`);
/// - otherwise a change commits after 150 ms without another;
/// - the first measure, a tile coming or going, and a new text size commit
///   at once.
///
/// A commit sets ``window``, ``tiles`` and ``commitID`` together, in one
/// transaction without animation: a restyle is laid out once, never
/// animated. Off (`WindowSizeFeature.isActive`), nothing is measured and
/// both stay empty, so Vela lays out as 2.6 does.
///
/// **The panes follow the window, and the tiles the panes.** A new window
/// size can change the panes beside the tiles (the sidebar at its rail,
/// the panels: `PanePick`), and so the room the tiles have. A commit that
/// changes the window's size measures the tiles again where those panes
/// will leave them (``paneRoom(_:)``, from the window's layout), so the
/// panes and the messages' style are laid out in the one commit, not one
/// after the other.
@Observable @MainActor
final class WindowSizes {
    /// What's live: while any is, nothing commits.
    enum LiveChange: Hashable, Sendable {
        /// The Mac's window resized by its edge (`LiveResizeProbe`).
        case windowResize
        /// The Mac's window going into or out of full screen.
        case fullScreen
        /// An iPhone or iPad turning, or its window resized
        /// (`SizeTransitionProbe`).
        case sizeTransition
        /// The member list's divider dragged (`PaneDivider`).
        case paneDivider
        /// A divider between tiles dragged.
        case tileDivider
    }

    /// Whether the window's layouts fit its size (`WindowSizeFeature`).
    @ObservationIgnored let isActive: Bool
    /// `--window-size narrow,short`: the size every tile and the window
    /// commit, whatever their measure, for screenshots.
    @ObservationIgnored let forced: WindowSize?

    /// The window's size, as last committed: nil until it's measured, and
    /// while off.
    private(set) var window: WindowSize?
    /// Each tile's size, as last committed (the window's one conversation
    /// is its one tile).
    private(set) var tiles: [TileID: TileSize] = [:]
    /// Goes up with each commit that changed something.
    private(set) var commitID = 0

    /// What's measured and not committed yet.
    @ObservationIgnored private(set) var pendingWindow: WindowSize?
    @ObservationIgnored private(set) var pendingTiles: [TileID: TileSize] = [:]
    @ObservationIgnored private var live: Set<LiveChange> = []
    @ObservationIgnored private var settleTask: Task<Void, Never>?
    /// The em each was last measured at: a new one commits at once.
    @ObservationIgnored private var windowEm: Double?
    @ObservationIgnored private var tilesEm: Double?
    /// The window's size in points, as last measured.
    @ObservationIgnored private(set) var windowPoints: CGSize?
    /// The tile area's size in points, as last measured, and where each
    /// tile rests in an area of a size: from the tile area (`TileArea`),
    /// for ``predict(windowDelta:)``.
    @ObservationIgnored private(set) var tileAreaPoints: CGSize?
    @ObservationIgnored private var tileLayout: (@MainActor (CGSize) -> [TileID: CGSize])?
    /// How wide the panes beside the tiles are at a window size: from the
    /// window's layout (``paneRoom(_:)``).
    @ObservationIgnored fileprivate var paneRoomOf: (@MainActor (WindowSize?) -> Double)?
    @ObservationIgnored private var columnsInset: Double = 0
    /// Ends what the window never said ended (a turn into full screen that
    /// failed), so the sizes don't wait for good.
    @ObservationIgnored private var failsafes: [LiveChange: Task<Void, Never>] = [:]
    /// How long a turn into or out of full screen, or an iPhone's, may be
    /// live before it's taken as over.
    static let failsafeDelay: Duration = .seconds(3)

    /// How long a change waits for another before it commits.
    @ObservationIgnored var settleDelay: Duration = .milliseconds(150)
    /// How it waits: tests wait on a clock of their own.
    @ObservationIgnored var sleep: @MainActor (Duration) async throws -> Void = { try await Task.sleep(for: $0) }

    init(isActive: Bool = WindowSizeFeature.isActive, forced: WindowSize? = nil) {
        self.isActive = isActive
        self.forced = isActive ? forced : nil
    }

    /// Something live is going on.
    var isLive: Bool { !live.isEmpty }

    // MARK: Measuring

    /// The window laid out `size` big (on iPhone and iPad, inside the safe
    /// area), with text `em` points to the em (`ChatStyle.fontSize`).
    func measure(window size: CGSize, em: Double) {
        guard isActive else { return }
        windowPoints = size
        let newEm = windowEm.map { $0 != em } ?? false
        windowEm = em
        let was = pendingWindow ?? window
        let measured = forced ?? WindowSize(
            width: WindowSizeRules.width(Double(size.width), em: em, was: was?.width),
            isShort: WindowSizeRules.isShort(Double(size.height), em: em, was: was?.isShort)
        )
        guard measured != pendingWindow else { return }
        let isFirst = pendingWindow == nil && window == nil
        pendingWindow = measured
        changed(immediately: isFirst || newEm)
    }

    /// The window's last size at a new text size, `em` points to the em.
    func measureWindowAgain(em: Double) {
        guard let windowPoints else { return }
        measure(window: windowPoints, em: em)
    }

    /// The tiles laid out `sizes` big, as they rest (on iPhone, as without
    /// the keyboard), with text `em` points to the em; Columns' text is a
    /// tile's width less `columnsInset` (its time and nick columns and the
    /// row's padding).
    func measure(tiles sizes: [TileID: CGSize], em: Double, columnsInset: Double) {
        guard isActive else { return }
        let newEm = tilesEm.map { $0 != em } ?? false
        tilesEm = em
        self.columnsInset = columnsInset
        let measured = classified(sizes, em: em)
        guard measured != pendingTiles else { return }
        // A tile split off or closed: its new neighbors restyle with it.
        let newTiles = Set(measured.keys) != Set(pendingTiles.keys)
        pendingTiles = measured
        changed(immediately: newTiles || newEm)
    }

    /// Each tile's size at `sizes` points, with text `em` points to the em,
    /// from the size each had (the line's give).
    private func classified(_ sizes: [TileID: CGSize], em: Double) -> [TileID: TileSize] {
        var measured: [TileID: TileSize] = [:]
        for (id, size) in sizes {
            let was = pendingTiles[id] ?? tiles[id]
            let fit = WindowSizeRules.columnsFit(textWidth: Double(size.width) - columnsInset, em: em, did: was?.columnsFit)
            let tileSize = forced ?? WindowSize(
                width: WindowSizeRules.width(Double(size.width), em: em, was: was?.size.width),
                isShort: WindowSizeRules.isShort(Double(size.height), em: em, was: was?.size.isShort)
            )
            measured[id] = TileSize(size: tileSize, columnsFit: fit)
        }
        return measured
    }

    /// The tile area is `size` big, and `layout` says where each tile
    /// would rest in an area of another size: for ``predict(windowDelta:)``
    /// and for commits that change the panes.
    func tileArea(_ size: CGSize, layout: @escaping @MainActor (CGSize) -> [TileID: CGSize]) {
        guard isActive else { return }
        tileAreaPoints = size
        tileLayout = layout
    }

    /// How wide the panes beside the tiles (the sidebar or its rail, the
    /// member list) are in the window at a size (nil: as before it's
    /// measured), as its layout lays them out: from the window's layout,
    /// so a commit that changes the panes gives the tiles the room they'll
    /// have.
    func paneRoom(_ room: @escaping @MainActor (WindowSize?) -> Double) {
        guard isActive else { return }
        paneRoomOf = room
    }

    /// The window is about to change size by `delta` points (an iPhone or
    /// iPad turning): its sizes as they will be, committed at once, so the
    /// turn lays the new style out once, before it's drawn. The tile area
    /// changes by as much, and by what the panes beside it will take
    /// (``paneRoom(_:)``); the measures after the turn put right anything
    /// predicted wrong.
    func predict(windowDelta delta: CGSize) {
        guard isActive, let windowPoints, let windowEm else { return }
        measure(window: Self.size(windowPoints, plus: delta), em: windowEm)
        commit(tileAreaDelta: delta)
    }

    private static func size(_ size: CGSize, plus delta: CGSize) -> CGSize {
        CGSize(width: max(0, size.width + delta.width), height: max(0, size.height + delta.height))
    }

    // MARK: Live changes

    /// `change` started: nothing commits until it, and every other, ends.
    func beginLive(_ change: LiveChange) {
        guard isActive else { return }
        live.insert(change)
        settleTask?.cancel()
        settleTask = nil
        // What the window may not say the end of.
        guard change == .fullScreen || change == .sizeTransition else { return }
        failsafes[change]?.cancel()
        let sleep = sleep
        failsafes[change] = Task { [weak self] in
            do { try await sleep(Self.failsafeDelay) } catch { return }
            guard !Task.isCancelled else { return }
            self?.endLive(change)
        }
    }

    /// `change` ended: with nothing else live, what was measured commits.
    func endLive(_ change: LiveChange) {
        failsafes.removeValue(forKey: change)?.cancel()
        guard isActive, live.remove(change) != nil, live.isEmpty else { return }
        commit()
    }

    // MARK: Committing

    private func changed(immediately: Bool) {
        if immediately, live.isEmpty {
            commit()
            return
        }
        guard live.isEmpty else { return }
        settleTask?.cancel()
        let delay = settleDelay
        let sleep = sleep
        settleTask = Task { [weak self] in
            do { try await sleep(delay) } catch { return }
            guard let self, !Task.isCancelled, self.live.isEmpty else { return }
            self.commit()
        }
    }

    /// What's measured becomes what the window shows, in one transaction
    /// without animation. With the tile area `tileAreaDelta` bigger than as
    /// last measured (a turn's), and a new window size, whose panes may
    /// take more or less room, the tiles are measured again where they'll
    /// rest.
    func commit(tileAreaDelta: CGSize = .zero) {
        settleTask?.cancel()
        settleTask = nil
        let paneDelta = pendingWindow != window ? paneRoomChange() : 0
        if tileAreaDelta != .zero || paneDelta != 0, let tileAreaPoints, let tileLayout, let tilesEm {
            let area = Self.size(tileAreaPoints, plus: CGSize(width: tileAreaDelta.width + paneDelta, height: tileAreaDelta.height))
            pendingTiles = classified(tileLayout(area), em: tilesEm)
        }
        guard pendingWindow != window || pendingTiles != tiles else { return }
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            window = pendingWindow
            tiles = pendingTiles
            commitID += 1
        }
    }
}

extension WindowSizes {
    /// How much wider the tile area gets as the window goes from its
    /// committed size to the pending one: what the panes give up.
    fileprivate func paneRoomChange() -> Double {
        guard let paneRoomOf else { return 0 }
        let change = paneRoomOf(window) - paneRoomOf(pendingWindow)
        return abs(change) < 0.5 ? 0 : change
    }

    /// The message style the tile `id` shows at its size, or nil while the
    /// window sizes are off or the tile isn't measured yet: for what goes by
    /// the style on screen rather than the person's own (the palette's
    /// timestamp commands, the scroll benchmarks' reports).
    func shownLayout(in id: TileID, settings: SettingsStore) -> ChatLayout? {
        guard isActive, let size = tiles[id] else { return nil }
        return WindowSizeRules.messageStyle(own: settings[.chatLayout], at: size, chosen: BySizeChoices(settings: settings).messageStyle)
    }

    /// For the scroll benchmarks' reports, while the window sizes are on:
    /// the window's size, and the key tile's with the style it shows.
    func benchmarkConfig(app: AppModel) -> [String: Any] {
        guard isActive else { return [:] }
        var config: [String: Any] = ["windowSize": window?.description ?? "unmeasured"]
        if let tile = tiles[app.activeTileID] {
            config["tileSize"] = tile.size.description
            config["shownLayout"] = shownLayout(in: app.activeTileID, settings: app.settings)?.rawValue
        }
        return config
    }
}
