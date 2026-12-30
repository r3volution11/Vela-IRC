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
/// size written only when its class changes. What views read changes only
/// when it commits:
/// - while a window's edge or a divider is dragged (``LiveChange/windowResize``,
///   ``LiveChange/paneDivider``, ``LiveChange/tileDivider``), as it goes,
///   like a CSS container query: the window's size when the window crosses
///   its line (its panes), and each tile's when that tile's own room
///   crosses its own, measured with the room it has then. A tile restyles
///   at most once a drag: a later crossing in it (the rail freeing room,
///   say) waits for the drag to end, when each tile settles to what fits.
///   With VoiceOver on, every restyle waits for the end, so its cursor
///   stays on the message it's on;
/// - through a turn (an iPhone or iPad turning, the Mac's window into or
///   out of full screen), nothing, until it's over: UIKit and AppKit
///   animate its layout, and rows restyled in that animation slid by
///   older messages;
/// - otherwise, a change commits after 150 ms without another;
/// - the first measure, a tile coming or going, and a new text size commit
///   at once.
///
/// **A part at a time.** Each commit is one transaction without animation,
/// so a restyle is laid out once, never animated; and the parts go at
/// least a frame apart (``stepDelay``), the panes first: the window's size
/// (the sidebar at its rail, the panels), then the tiles' (each tile's
/// message style and density, measured where the new panes left them),
/// then the card's: ``steppedTiles``, by which the window size's card
/// goes, even mid-drag, and with nothing live ``settledTiles``, by which
/// it comes (the card changes the room after the newest message). Laid
/// out in one pass, the panes and every row's style together cost the
/// lazy list several times what each costs alone.
///
/// Off (`WindowSizeFeature.isActive` for the run, or the person's Fit
/// layouts to the window, `navigation.fitToWindowSize`, ``setFits(_:)``),
/// nothing is measured and all stay empty, so Vela lays out as 2.6 does.
/// The person's switch is live: off, what was committed goes in one
/// transaction; on, the next measures commit at once, as at launch.
@Observable @MainActor
final class WindowSizes {
    /// What's live: a turn, through which nothing commits, or a drag, in
    /// which each part commits as its own room crosses its line.
    enum LiveChange: Hashable, Sendable {
        /// The Mac's window resized by its edge (`LiveResizeProbe`), or an
        /// iPad's resized in Stage Manager (`SizeTransitionProbe`).
        case windowResize
        /// The Mac's window going into or out of full screen.
        case fullScreen
        /// An iPhone or iPad turning, or its window changing size another
        /// way (`SizeTransitionProbe`).
        case sizeTransition
        /// The member list's divider dragged (`PaneDivider`).
        case paneDivider
        /// A divider between tiles dragged.
        case tileDivider

        /// The window's layout animates through it: nothing commits until
        /// it's over.
        var isTurn: Bool { self == .fullScreen || self == .sizeTransition }
    }

    /// Whether this run fits its layouts at all (`WindowSizeFeature`).
    @ObservationIgnored let isAvailable: Bool
    /// Fit layouts to the window (`navigation.fitToWindowSize`), as the
    /// window last heard it (``setFits(_:)``).
    private(set) var fits = true
    /// Whether the window's layouts fit its size: the run's switch and the
    /// person's. Observed: what reads it follows the person's switch.
    var isActive: Bool { isAvailable && fits }
    /// `--window-size narrow,short`: the size every tile and the window
    /// commit, whatever their measure, for screenshots.
    @ObservationIgnored let forced: WindowSize?

    /// The window's size, as last committed: nil until it's measured, and
    /// while off.
    private(set) var window: WindowSize? {
        didSet { diagWindow = window }
    }
    /// DIAG (temporary): `window`, unobserved.
    @ObservationIgnored private(set) var diagWindow: WindowSize?
    /// Each tile's size, as last committed (the window's one conversation
    /// is its one tile).
    private(set) var tiles: [TileID: TileSize] = [:]
    /// The tiles' sizes once they've settled: ``tiles`` a frame after their
    /// last commit, with nothing live. What the window size's card comes by
    /// (`WindowNoticeCandidates.sizeSwitch`), so it never comes during a
    /// drag, nor in the pass that restyles.
    private(set) var settledTiles: [TileID: TileSize] = [:]
    /// The tiles' sizes a frame after their last commit, live or not: what
    /// the window size's card goes by, so it goes with the style that
    /// brought it (Columns back, mid-drag too), but never in the pass that
    /// restyles. The decision of Dec 26 (#144): it goes with Columns.
    private(set) var steppedTiles: [TileID: TileSize] = [:]
    /// Goes up with each commit that changed something.
    private(set) var commitID = 0

    /// What's measured and not committed yet.
    @ObservationIgnored private(set) var pendingWindow: WindowSize?
    @ObservationIgnored private(set) var pendingTiles: [TileID: TileSize] = [:]
    @ObservationIgnored private var live: Set<LiveChange> = []
    @ObservationIgnored private var settleTask: Task<Void, Never>?
    /// The frame after a commit, before the next part goes.
    @ObservationIgnored private var step: Task<Void, Never>?
    /// The tiles restyled in the drag going on: each restyles once.
    @ObservationIgnored private var restyledThisDrag: Set<TileID> = []
    /// The em each was last measured at: a new one commits at once.
    @ObservationIgnored private var windowEm: Double?
    @ObservationIgnored private var tilesEm: Double?
    /// The window's size in points, as last measured.
    @ObservationIgnored private(set) var windowPoints: CGSize?
    @ObservationIgnored private var columnsInset: Double = 0
    /// Ends what the window never said ended (a turn into full screen that
    /// failed), so the sizes don't wait for good.
    @ObservationIgnored private var failsafes: [LiveChange: Task<Void, Never>] = [:]
    /// How long a turn into or out of full screen, or an iPhone's, may be
    /// live before it's taken as over.
    static let failsafeDelay: Duration = .seconds(3)

    /// How long a change waits for another before it commits.
    @ObservationIgnored var settleDelay: Duration = .milliseconds(150)
    /// How long a part waits after the one before: a frame at 60 Hz. A
    /// commit is laid out and drawn in the pass it's made in, so the next
    /// part comes once that frame has gone to the screen.
    @ObservationIgnored var stepDelay: Duration = .milliseconds(17)
    /// How it waits: tests wait on a clock of their own.
    @ObservationIgnored var sleep: @MainActor (Duration) async throws -> Void = { try await Task.sleep(for: $0) }
    /// Whether a tile shows differently at one size than at another: its
    /// message style or spacing. From the tile area, by its chat style
    /// (`ChatStyle.applyingWindowSize`); until then, any other size does.
    @ObservationIgnored var restyles: @MainActor (TileSize, TileSize) -> Bool = { $0 != $1 }
    /// While VoiceOver is on, a drag's restyles all wait for its end: a
    /// restyle makes each row anew, so VoiceOver's cursor on a message
    /// would move mid-drag. The panes still change as the window crosses.
    @ObservationIgnored var restylesWaitForTheEnd: @MainActor () -> Bool = { Platform.isVoiceOverRunning }
    /// Told as a drag starts (true), and once nothing's live any more and
    /// the parts it changed have committed (false): on the Mac, the
    /// message lists hold the row being read through it (``watchDrags(_:)``).
    @ObservationIgnored private var dragWatchers: [UUID: @MainActor (Bool) -> Void] = [:]
    /// The watchers were told a drag started, and not yet that it ended.
    @ObservationIgnored private var toldADrag = false

    init(isActive: Bool = WindowSizeFeature.isActive, forced: WindowSize? = nil) {
        self.isAvailable = isActive
        self.forced = isActive ? forced : nil
    }

    /// The person turned Fit layouts to the window on or off
    /// (`navigation.fitToWindowSize`; `VelaEnvironmentModifier` tells each
    /// window). Off, everything stops where it is: what waited is
    /// cancelled, a drag's lists let go of the rows they held, and the
    /// window and its tiles go back to no size, in one transaction without
    /// animation, so the panes and every tile's style are the person's own
    /// in the same pass (and the size card, no longer applying, fades out).
    /// On, the window and the tile area measure again, and the first
    /// measure commits at once, as at launch.
    func setFits(_ on: Bool) {
        guard on != fits else { return }
        guard isAvailable, !on else {
            // In a transaction without animation too: the first commit can
            // land in the same update, and the panes never slide for a
            // size.
            withoutAnimation { fits = on }
            return
        }
        settleTask?.cancel()
        settleTask = nil
        step?.cancel()
        step = nil
        for failsafe in failsafes.values { failsafe.cancel() }
        failsafes = [:]
        live = []
        restyledThisDrag = []
        if toldADrag {
            toldADrag = false
            tellDragWatchers(false)
        }
        pendingWindow = nil
        pendingTiles = [:]
        windowEm = nil
        tilesEm = nil
        windowPoints = nil
        apply {
            fits = false
            window = nil
            tiles = [:]
            settledTiles = [:]
            steppedTiles = [:]
        }
    }

    /// Something live is going on.
    var isLive: Bool { !live.isEmpty }

    /// Nothing live, nothing measured that isn't shown, and nothing more to
    /// come: the layout has settled, the card's sizes too.
    var isSettled: Bool {
        live.isEmpty && step == nil && settleTask == nil
            && pendingWindow == window && pendingTiles == tiles && settledTiles == tiles && steppedTiles == tiles
    }

    /// A part committed a frame ago, and the next waits for that frame.
    var isWaitingAFrame: Bool { step != nil }

    /// Something else changed the conversations' room in this pass (the
    /// size card going, mid-drag): in a drag, the next part waits a frame,
    /// so it's never laid out in the same pass.
    func holdAFrame() {
        guard isActive, commitsCrossings, step == nil else { return }
        afterAFrame()
    }

    /// Only drags are live: what crosses commits as it does.
    private var commitsCrossings: Bool {
        !live.isEmpty && !live.contains(where: \.isTurn)
    }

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
        DiagLog.log("measure window \(Int(size.width)) -> \(measured.width) step=\(step != nil)")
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
        DiagLog.log("measure tiles \(sizes.values.map { Int($0.width) }) -> \(measured.values.map { "\($0.size.width)/\($0.columnsFit)" }) step=\(step != nil)")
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
            let fit = WindowSizeRules.columnsFit(textWidth: columnsText(inTile: Double(size.width)), em: em, did: was?.columnsFit)
            let tileSize = forced ?? WindowSize(
                width: WindowSizeRules.width(Double(size.width), em: em, was: was?.size.width),
                isShort: WindowSizeRules.isShort(Double(size.height), em: em, was: was?.size.isShort)
            )
            measured[id] = TileSize(size: tileSize, columnsFit: fit)
        }
        return measured
    }

    /// How wide Columns' text is in a tile `width` points wide: the tile
    /// less its time and nick columns and the row's padding. The one place
    /// that says, for when the columns give way on their own.
    private func columnsText(inTile width: Double) -> Double {
        width - columnsInset
    }

    // MARK: Live changes

    /// `change` started: through a turn nothing commits until it's over; in
    /// a drag, each part as its own room crosses its line.
    func beginLive(_ change: LiveChange) {
        guard isActive else { return }
        if live.isEmpty { restyledThisDrag = [] }
        live.insert(change)
        settleTask?.cancel()
        settleTask = nil
        if !toldADrag, commitsCrossings {
            toldADrag = true
            tellDragWatchers(true)
        }
        // What the window may not say the end of.
        guard change.isTurn else { return }
        failsafes[change]?.cancel()
        let sleep = sleep
        failsafes[change] = Task { [weak self] in
            do { try await sleep(Self.failsafeDelay) } catch { return }
            guard !Task.isCancelled else { return }
            self?.endLive(change)
        }
    }

    /// `change` ended: what waited for it commits, a part at a time, and
    /// with nothing else live, each tile settles to what fits.
    func endLive(_ change: LiveChange) {
        failsafes.removeValue(forKey: change)?.cancel()
        guard isActive, live.remove(change) != nil else { return }
        if live.isEmpty { restyledThisDrag = [] }
        flush()
    }

    /// `watcher` is told as a drag that resizes the window's conversations
    /// starts (the window's edge, the member list's divider, a tile's), and
    /// once it's over and what it changed has committed: so a list up the
    /// conversation can hold the row being read by its id through it, and
    /// each frame lays out the same rows (`MessageListView.dragChanged`).
    /// Returns the token ``stopWatchingDrags(_:)`` takes.
    func watchDrags(_ watcher: @escaping @MainActor (_ isDragging: Bool) -> Void) -> UUID {
        let token = UUID()
        dragWatchers[token] = watcher
        return token
    }

    func stopWatchingDrags(_ token: UUID) {
        dragWatchers[token] = nil
    }

    private func tellDragWatchers(_ isDragging: Bool) {
        for watcher in dragWatchers.values { watcher(isDragging) }
    }

    // MARK: Committing

    private func changed(immediately: Bool) {
        if !live.isEmpty {
            // Through a turn, nothing; in a drag, what crossed.
            guard commitsCrossings else { return }
            if immediately { commit() } else { crossed() }
            return
        }
        if immediately {
            commit()
            return
        }
        // A frame after a commit: the next part goes once it's over.
        guard step == nil else { return }
        settleTask?.cancel()
        let delay = settleDelay
        let sleep = sleep
        settleTask = Task { [weak self] in
            do { try await sleep(delay) } catch { return }
            guard let self, !Task.isCancelled else { return }
            self.settleTask = nil
            self.flush()
        }
    }

    /// Something crossed its line in a drag: it commits now. On iPhone and
    /// iPad on the next turn, so it's never laid out inside an animation
    /// UIKit is laying the window's new size out in.
    private func crossed() {
        #if os(iOS)
        Task { [weak self] in self?.flush() }
        #else
        flush()
        #endif
    }

    /// Everything measured, now, in one transaction: the first measure, a
    /// new text size, a tile coming or going, which lay the window out anew
    /// anyway. The card's sizes follow a frame later.
    func commit() {
        guard live.isEmpty || commitsCrossings else { return }
        settleTask?.cancel()
        settleTask = nil
        step?.cancel()
        step = nil
        let next = tilesToCommit()
        guard pendingWindow != window || next != tiles else {
            flush()
            return
        }
        apply {
            window = pendingWindow
            commitTiles(next)
        }
        afterAFrame()
    }

    /// The next part that's changed, unless one committed a frame ago: the
    /// window's size (its panes), else the tiles', else the card's, which
    /// never change in the pass that committed: those it goes by, live or
    /// not, and with nothing live, those it comes by. Each commit waits a
    /// frame, then looks again.
    private func flush(afterStep: Bool = false) {
        if pendingWindow != window { DiagLog.log("flush afterStep=\(afterStep) step=\(step != nil) pendingWindow=\(pendingWindow.map { "\($0.width)" } ?? "nil")") }
        guard step == nil, live.isEmpty || commitsCrossings else { return }
        if pendingWindow != window {
            apply { window = pendingWindow }
            afterAFrame()
            return
        }
        let next = tilesToCommit()
        if next != tiles {
            apply { commitTiles(next) }
            afterAFrame()
            return
        }
        if steppedTiles != tiles {
            guard afterStep else {
                afterAFrame()
                return
            }
            steppedTiles = tiles
        }
        guard live.isEmpty else { return }
        // A drag's parts have all committed: the lists let go of the rows
        // they held through it.
        if toldADrag {
            toldADrag = false
            tellDragWatchers(false)
        }
        guard settledTiles != tiles else { return }
        if afterStep { settledTiles = tiles } else { afterAFrame() }
    }

    /// The tiles as they'll commit: as measured, except that in a drag a
    /// tile restyled once already keeps its look until the drag ends (and
    /// with VoiceOver on, every tile does).
    private func tilesToCommit() -> [TileID: TileSize] {
        guard !live.isEmpty else { return pendingTiles }
        var next = pendingTiles
        var waits: Bool?
        for (id, size) in pendingTiles {
            guard let shown = tiles[id], restyles(shown, size) else { continue }
            if restyledThisDrag.contains(id) {
                next[id] = shown
                continue
            }
            if waits == nil { waits = restylesWaitForTheEnd() }
            if waits == true { next[id] = shown }
        }
        return next
    }

    /// The tiles become `next`, noting, in a drag, each that restyles.
    private func commitTiles(_ next: [TileID: TileSize]) {
        if !live.isEmpty {
            for (id, size) in next {
                if let shown = tiles[id], restyles(shown, size) { restyledThisDrag.insert(id) }
            }
        }
        tiles = next
    }

    /// One commit, in a transaction without animation.
    private func apply(_ change: () -> Void) {
        let before = window
        withoutAnimation {
            change()
            commitID += 1
        }
        DiagLog.log("commit #\(commitID) window \(before.map { "\($0.width)" } ?? "nil")->\(window.map { "\($0.width)" } ?? "nil") tiles=\(tiles.values.map { "\($0.size.width)/\($0.columnsFit)" }) step=\(step != nil) live=\(!live.isEmpty)")
    }

    /// `change`, in a transaction that turns animations off, the views'
    /// own `.animation` too.
    private func withoutAnimation(_ change: () -> Void) {
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction, change)
    }

    /// The next part, a frame from now.
    private func afterAFrame(_ why: String = #function, line: Int = #line) {
        DiagLog.log("afterAFrame from line \(line) replacing=\(step != nil)")
        step?.cancel()
        let delay = stepDelay
        let sleep = sleep
        step = Task { [weak self] in
            DiagLog.log("step task started (from line \(line)) priority=\(Task.currentPriority)")
            do { try await sleep(delay) } catch { DiagLog.log("step task cancelled"); return }
            DiagLog.log("step task woke (from line \(line))")
            guard let self, !Task.isCancelled else { return }
            self.step = nil
            self.flush(afterStep: true)
        }
    }
}

/// DIAG (temporary): VELA_DIAG=1 traces, kept in memory (the last 600
/// lines) and printed by a test that fails; VELA_DIAG=print prints them.
enum DiagLog {
    nonisolated(unsafe) static let mode = ProcessInfo.processInfo.environment["VELA_DIAG"]
    nonisolated(unsafe) static let isOn = mode == "1" || mode == "print"
    nonisolated(unsafe) static let start = ProcessInfo.processInfo.systemUptime
    nonisolated(unsafe) static var lines: [String] = []
    static func log(_ message: @autoclosure () -> String) {
        guard isOn else { return }
        let line = "DIAGT \(Int((ProcessInfo.processInfo.systemUptime - start) * 1000)) \(message())"
        if mode == "print" { print(line) }
        lines.append(line)
        if lines.count > 600 { lines.removeFirst(lines.count - 600) }
    }
    static func reset() { lines = [] }
    static func dump() { for line in lines { print(line) } }
}

extension WindowSizes {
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
