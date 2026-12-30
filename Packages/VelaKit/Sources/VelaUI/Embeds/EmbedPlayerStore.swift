// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

#if os(macOS)
import AppKit
#else
import UIKit
#endif
import AVFoundation
import AVKit
import Observation
import SwiftUI
import VelaCore
import VelaMedia
import WebKit

// MARK: - Keys and descriptions

/// One link's media (`EmbedLink.id`) in one chat line: its video player,
/// or what became of its GIF (`MediaPlaybackMemory`).
struct EmbedPlayerKey: Hashable, Sendable {
    var lineID: UUID
    var linkID: String
}

/// Where a live player is shown.
enum EmbedPlayerPlacement: Hashable, Sendable {
    /// In its chat line.
    case inline
    /// Filling the window (`ExpandedVideoOverlay`).
    case expanded
}

/// What a player plays.
enum EmbedPlayerSource: Hashable {
    /// A provider's player (YouTube, Vimeo, …) in a web view.
    case embed(EmbedInfo)
    /// A video file (or HLS stream), in AVKit.
    case file(URL)
    /// A video without sound that loops like a GIF: muted, no controls.
    case silentLoop(URL)

    /// The same video, starting `seconds` in, for a provider's player that
    /// takes its start time in its address. Files seek once they start
    /// instead (`EmbedPlaybackSurface.seek(to:)`).
    func starting(at seconds: Double) -> EmbedPlayerSource {
        guard case .embed(let embed) = self else { return self }
        return .embed(embed.starting(at: Int(seconds)))
    }

    /// A player with sound, not a GIF.
    var hasSound: Bool {
        switch self {
        case .embed(let embed): embed.isGIF != true
        case .file: true
        case .silentLoop: false
        }
    }
}

/// What the expanded view shows around a player.
struct EmbedPlayerInfo: Hashable {
    /// The link as posted, for "Open in Browser".
    var linkURL: URL
    var title: String?
    /// The provider, for embeds; nil for video files.
    var provider: EmbedProvider?
    /// The provider's name, or the file's host.
    var siteName: String
    /// Width / height.
    var aspectRatio: CGFloat
}

/// What a playback surface reports to the store.
enum EmbedPlaybackEvent: Hashable {
    /// Media started playing, including when the user pressed play in the
    /// provider's own controls.
    case startedPlaying
    /// The player left its own full screen.
    case exitedFullscreen
}

/// Something that plays and has a view to host: a provider's player in a
/// web view, or an AVKit player. Tests use a fake.
@MainActor
protocol EmbedPlaybackSurface: AnyObject {
    /// The view hosts adopt. It moves between hosts and is never hidden
    /// itself; while no host shows it, it waits in its window's parking
    /// view (`EmbedPlayerParkingView`), which is.
    var view: PlatformView { get }
    /// In the player's own full screen, where the view belongs to the
    /// system's full-screen window: it isn't moved, and nothing pauses it.
    var isInFullscreen: Bool { get }
    var onEvent: ((EmbedPlaybackEvent) -> Void)? { get set }
    /// Seconds into the video, for picking up there if the player is
    /// closed now (`VideoResume`); nil to start over (a loop, the start or
    /// the end, or not known).
    var resumePosition: Double? { get }
    func pause()
    /// Plays again after a pause: a muted loop coming back into view.
    func play()
    /// Moves to `seconds` in, just after it was made: a player Vela closed
    /// picking up where it was.
    func seek(to seconds: Double)
    /// Stops playback and loading for good and removes the view from its superview.
    func stop()
    /// Holds still while a tile's divider is dragged, remembering whether it
    /// was playing.
    func suspendForDrag()
    /// After the drag: plays on if it was playing and `plays`, else stays
    /// paused.
    func resumeAfterDrag(plays: Bool)
}

extension EmbedPlaybackSurface {
    func suspendForDrag() { pause() }
    func resumeAfterDrag(plays: Bool) {}
}

extension EmbedPlaybackSurface {
    var resumePosition: Double? { nil }
    func play() {}
    func seek(to seconds: Double) {}
}

// MARK: - Store

/// Owns the live video players, so a player outlives the chat row it's
/// shown in: rows are rebuilt and recycled while scrolling, and a player
/// moves between its line and the expanded view without reloading.
///
/// Rules:
/// - **One at a time.** Starting a player, or media starting in one (the
///   user pressed play in the provider's controls), pauses every other
///   player with sound. A muted loop (a Reddit "GIF") is a GIF: it neither
///   pauses nor is paused by the others.
/// - **At most `liveLimit` live players.** Starting another stops the least
///   recently used one (never the expanded one or one in full screen); its
///   line shows the thumbnail again.
/// - **Hosts.** `EmbedPlayerHost`s register for a player and a placement;
///   the player's view goes into the most recently registered host for its
///   current placement, in the same run-loop turn, which WebKit doesn't
///   notice (no reload, no pause).
/// - **A player stays in its window.** Once its view is in a window, it
///   moves only between views in that window: a host leaving the window
///   (its row rebuilt, its conversation switched away from) hands the view
///   to the window's hidden parking view (`EmbedPlayerParkingView`), and a
///   new host takes it once that host is in the window too. AVKit's player
///   view shows its controls each time it moves into a window (Mac:
///   `-[AVPlayerView viewDidMoveToWindow]` calls `showControlsTemporarily`),
///   so a player taken out and put back flashed its controls at every
///   return to its conversation (#246), and rebuilt them for nothing.
/// - **Pausing.** A player is paused when its line scrolls out of view,
///   when its conversation leaves the screen (switching between tiles on
///   screen pauses nothing), or when it is left without a
///   host (out of any view, or parked) for `adoptionGrace` (a row rebuilt
///   while visible re-adopts it well within that). Paused players stay
///   live, so scrolling back shows them paused in place, as they were left;
///   the user presses play to resume.
/// - **Closing the window** stops every player (Mac: the window closes; iPhone
///   and iPad: its scene goes away). The window's content going away
///   (`windowContentDisappeared()`) stops them too, except while a player is
///   in its own full screen: on iPhone and iPad, AVKit's full screen covers
///   the window's content, which SwiftUI reports as going away (#250).
/// - **Picking up again.** A player Vela closed by itself (the live limit,
///   the window closing) is remembered where it was
///   (`MediaPlaybackMemory`), and starts there when played again. One the
///   user stops (×, "Stop Video") starts over.
/// - **Muted loops play like GIFs.** Paused out of view, they play again as
///   their spot comes back into view, unless the user paused them ("Pause
///   Animation", kept in `MediaPlaybackMemory`) or Reduce Motion is on.
/// - Nothing moves, collapses or pauses a player that is in its own full screen.
@MainActor
@Observable
final class EmbedPlayerStore {
    static let shared = EmbedPlayerStore()

    /// Live players (each a web content process or a streaming AVPlayer).
    static let liveLimit = 3
    /// How long a player may be without a host before it pauses.
    static let adoptionGrace: Duration = .milliseconds(300)

    typealias SurfaceFactory = @MainActor (EmbedPlayerSource) -> any EmbedPlaybackSurface
    typealias Deferral = @MainActor (Duration, @escaping @MainActor () -> Void) -> Void

    /// Live players and where each is shown. Views read this.
    private(set) var placements: [EmbedPlayerKey: EmbedPlayerPlacement] = [:]
    /// The player filling the window, if any.
    private(set) var expandedKey: EmbedPlayerKey?
    /// Muted loops the user paused ("Pause Animation"). Menus read this.
    private(set) var heldLoops: Set<EmbedPlayerKey> = []

    private struct Entry {
        var source: EmbedPlayerSource
        var info: EmbedPlayerInfo
        var surface: any EmbedPlaybackSurface
        var lastUsed: UInt64
    }

    private struct HostRecord {
        weak var container: PlatformView?
        var placement: EmbedPlayerPlacement
    }

    @ObservationIgnored private var entries: [EmbedPlayerKey: Entry] = [:]
    /// Registered hosts per player, oldest first.
    @ObservationIgnored private var hosts: [EmbedPlayerKey: [HostRecord]] = [:]
    /// Whether each live player's spot in its line was last reported in view
    /// (unknown counts as in view).
    @ObservationIgnored private var inlineSpotVisible: [EmbedPlayerKey: Bool] = [:]
    /// The conversation each live player's line is in, as it started:
    /// what decides whether it's on screen.
    @ObservationIgnored private var buffers: [EmbedPlayerKey: BufferID] = [:]
    @ObservationIgnored private var clock: UInt64 = 0
    @ObservationIgnored private let makeSurface: SurfaceFactory
    @ObservationIgnored private let deferral: Deferral
    /// Where players Vela closed by itself were.
    @ObservationIgnored private let memory: MediaPlaybackMemory
    @ObservationIgnored private weak var hostWindow: PlatformWindow?
    @ObservationIgnored private var windowCloseObserver: (any NSObjectProtocol)?

    init(
        makeSurface: @escaping SurfaceFactory = EmbedPlayerStore.makeLiveSurface,
        deferral: @escaping Deferral = EmbedPlayerStore.mainQueueDeferral,
        memory: MediaPlaybackMemory = .shared
    ) {
        self.makeSurface = makeSurface
        self.deferral = deferral
        self.memory = memory
    }

    isolated deinit {
        if let windowCloseObserver { NotificationCenter.default.removeObserver(windowCloseObserver) }
    }

    // MARK: Reading

    func isLive(_ key: EmbedPlayerKey) -> Bool { placements[key] != nil }

    func placement(of key: EmbedPlayerKey) -> EmbedPlayerPlacement? { placements[key] }

    func info(for key: EmbedPlayerKey) -> EmbedPlayerInfo? { entries[key]?.info }

    func surface(for key: EmbedPlayerKey) -> (any EmbedPlaybackSurface)? { entries[key]?.surface }

    /// The conversation `key`'s line is in, as it started.
    func bufferID(of key: EmbedPlayerKey) -> BufferID? { buffers[key] }

    /// Some player is in its own full screen.
    var isAnyInFullscreen: Bool {
        entries.values.contains { $0.surface.isInFullscreen }
    }

    /// The window the expanded player is shown in.
    var expandedHostWindow: PlatformWindow? {
        guard let key = expandedKey else { return nil }
        return target(for: key, placement: .expanded)?.window
    }

    // MARK: Playing

    /// Starts `key`'s player (inline) and pauses every other. A player that
    /// is already live is left as it is. `bufferID` is the conversation its
    /// line is in (``screenChanged(shown:)``).
    func start(_ key: EmbedPlayerKey, source: EmbedPlayerSource, info: EmbedPlayerInfo, bufferID: BufferID? = nil) {
        if let bufferID { buffers[key] = bufferID }
        if entries[key] != nil {
            touch(key)
            return
        }
        #if os(iOS)
        if source.hasSound { EmbedAudio.playbackStarted() }
        #endif
        // A player Vela closed by itself picks up where it was.
        let resumeAt = memory.videoPosition(for: key)
        memory.forgetVideoPosition(for: key)
        let surface = makeSurface(resumeAt.map(source.starting(at:)) ?? source)
        if let resumeAt { surface.seek(to: resumeAt) }
        surface.onEvent = { [weak self] event in self?.handle(event, for: key) }
        entries[key] = Entry(source: source, info: info, surface: surface, lastUsed: tick())
        placements[key] = .inline
        if case .silentLoop = source {
            // ▶ on a loop's facade is a press of play, like a GIF's.
            memory.rememberAnimationChoice(true, for: key)
        } else {
            pauseOthersWithSound(except: key)
        }
        enforceLimit(keeping: key)
        place(key)
    }

    /// Stops `key`'s player for good; its line shows the thumbnail again,
    /// and playing it starts over.
    func stop(_ key: EmbedPlayerKey) {
        memory.forgetVideoPosition(for: key)
        if heldLoops.contains(key) { heldLoops.remove(key) }
        guard let entry = entries.removeValue(forKey: key) else { return }
        if expandedKey == key { expandedKey = nil }
        placements[key] = nil
        inlineSpotVisible[key] = nil
        buffers[key] = nil
        entry.surface.onEvent = nil
        entry.surface.stop()
        #if os(iOS)
        if entry.source.hasSound, !entries.values.contains(where: { $0.source.hasSound }) {
            EmbedAudio.playbackEnded()
        }
        #endif
    }

    /// Closes every player (the window closed), remembering where each was.
    func stopAll() {
        for key in Array(entries.keys) { close(key) }
    }

    /// The main window's content went away (its `onDisappear`). Its window
    /// closing does that, and closes every player. A player's own full
    /// screen does too on iPhone and iPad: AVKit presents it over the
    /// window's content, and SwiftUI says the content disappeared as it
    /// does. That closes nothing, or the player would close the moment it
    /// filled the screen (#250); the content comes back when it leaves.
    /// The window going away for real still closes them all
    /// (`noteHostWindow`).
    func windowContentDisappeared() {
        guard !isAnyInFullscreen else { return }
        stopAll()
    }

    /// Closes `key`'s player without being asked: playing it again picks
    /// up where it was.
    private func close(_ key: EmbedPlayerKey) {
        let position = entries[key]?.surface.resumePosition
        stop(key)
        if let position { memory.rememberVideoPosition(position, for: key) }
    }

    func pause(_ key: EmbedPlayerKey) {
        entries[key]?.surface.pause()
    }

    /// The user paused or played a muted loop (a Reddit "GIF"): it holds
    /// until they press again, and is remembered for its line like a GIF's
    /// press (`MediaPlaybackMemory`).
    func setLoopPlaying(_ playing: Bool, for key: EmbedPlayerKey) {
        guard let entry = entries[key], case .silentLoop = entry.source else { return }
        memory.rememberAnimationChoice(playing, for: key)
        if playing {
            if heldLoops.contains(key) { heldLoops.remove(key) }
            entry.surface.play()
        } else {
            heldLoops.insert(key)
            entry.surface.pause()
        }
    }

    func isLoopHeld(_ key: EmbedPlayerKey) -> Bool { heldLoops.contains(key) }

    /// Pauses every player but `key`. Automatic pauses leave a player in
    /// its own full screen alone.
    func pauseAll(except key: EmbedPlayerKey? = nil, includingFullscreen: Bool = false) {
        for (other, entry) in entries where other != key {
            if !includingFullscreen && entry.surface.isInFullscreen { continue }
            entry.surface.pause()
        }
    }

    // MARK: Expanding

    /// Shows `key`'s player filling the window. Not while a player is in
    /// its own full screen.
    @discardableResult
    func expand(_ key: EmbedPlayerKey) -> Bool {
        guard entries[key] != nil, !isAnyInFullscreen else { return false }
        if let current = expandedKey, current != key {
            placements[current] = .inline
            place(current)
        }
        expandedKey = key
        placements[key] = .expanded
        touch(key)
        place(key)
        return true
    }

    struct CollapseResult: Hashable {
        var key: EmbedPlayerKey
        /// The player's spot in its line was in view, so there's no need to
        /// scroll back to it.
        var inlineSpotVisible: Bool
    }

    /// Returns the expanded player to its line. Nil when nothing is
    /// expanded or a player is in its own full screen.
    @discardableResult
    func collapse() -> CollapseResult? {
        guard let key = expandedKey, !isAnyInFullscreen else { return nil }
        expandedKey = nil
        if entries[key] != nil {
            placements[key] = .inline
            place(key)
        }
        return CollapseResult(key: key, inlineSpotVisible: inlineSpotVisible[key] ?? true)
    }

    // MARK: Hosts

    /// A host for `key` at `placement` appeared (or updated). The player's
    /// view moves into the newest host for its current placement.
    func attach(_ container: PlatformView, for key: EmbedPlayerKey, placement: EmbedPlayerPlacement) {
        var records = hosts[key, default: []].filter { $0.container != nil }
        if let index = records.firstIndex(where: { $0.container === container }) {
            if records[index].placement != placement {
                records.remove(at: index)
                records.append(HostRecord(container: container, placement: placement))
            }
        } else {
            records.append(HostRecord(container: container, placement: placement))
        }
        hosts[key] = records
        if let window = container.window { noteHostWindow(window) }
        place(key)
    }

    /// A host for `key` went away. It gives up the player's view only if it
    /// still holds it (parked, if the host is still in a window); the view
    /// moves to another host if there is one, and the player pauses if none
    /// adopts it within `adoptionGrace`.
    func detach(_ container: PlatformView, for key: EmbedPlayerKey) {
        hosts[key]?.removeAll { $0.container == nil || $0.container === container }
        if hosts[key]?.isEmpty == true { hosts[key] = nil }
        guard let entry = entries[key] else { return }
        let view = entry.surface.view
        if view.superview === container, !entry.surface.isInFullscreen {
            if let window = container.window {
                park(view, in: window)
            } else {
                view.removeFromSuperview()
            }
        }
        place(key)
        if !Self.isHosted(view) {
            deferral(Self.adoptionGrace) { [weak self] in self?.adoptionGraceEnded(for: key) }
        }
    }

    /// `container`, a host for `key`, is about to leave its window: its row
    /// is going away, or its conversation is leaving the screen. If it
    /// holds the player's view, the view stays in the window, parked,
    /// rather than leaving with it, so coming back moves it within the
    /// window and AVKit doesn't show its controls again (#246).
    func hostWillLeaveWindow(_ container: PlatformView, for key: EmbedPlayerKey) {
        guard let entry = entries[key], !entry.surface.isInFullscreen, let window = container.window else { return }
        let view = entry.surface.view
        guard view.superview === container else { return }
        park(view, in: window)
    }

    /// `container`, a host for `key`, moved into a window: it takes the
    /// player's view now if it's the host for its placement (`place`
    /// waits for a host to be in the player's window).
    func hostMovedToWindow(_ container: PlatformView, for key: EmbedPlayerKey) {
        if let window = container.window { noteHostWindow(window) }
        place(key)
    }

    /// A host's container moved into a window: closing that window (on
    /// iPhone and iPad, its scene going away) stops every player, one in
    /// its own full screen too.
    func noteHostWindow(_ window: PlatformWindow) {
        guard window !== hostWindow else { return }
        hostWindow = window
        if let windowCloseObserver { NotificationCenter.default.removeObserver(windowCloseObserver) }
        #if os(macOS)
        windowCloseObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.willCloseNotification, object: window, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.stopAll() }
        }
        #else
        windowCloseObserver = window.windowScene.map { scene in
            NotificationCenter.default.addObserver(
                forName: UIScene.didDisconnectNotification, object: scene, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.stopAll() }
            }
        }
        #endif
    }

    // MARK: Pause rules

    /// The player's spot in its line scrolled into or out of view. Out of
    /// view pauses an inline player; back in view, a muted loop plays again
    /// unless the user paused it or Reduce Motion is on.
    func inlineVisibilityChanged(_ key: EmbedPlayerKey, isVisible: Bool, reduceMotion: Bool = false) {
        guard let entry = entries[key] else { return }
        inlineSpotVisible[key] = isVisible
        if isVisible {
            resumeLoop(key, reduceMotion: reduceMotion)
            return
        }
        guard placements[key] == .inline, !entry.surface.isInFullscreen else { return }
        entry.surface.pause()
    }

    /// Plays a muted loop again as it comes back into view, as a GIF does:
    /// only one the user started and hasn't paused, never with Reduce Motion.
    private func resumeLoop(_ key: EmbedPlayerKey, reduceMotion: Bool) {
        guard !isHeldForDrag, let entry = entries[key], case .silentLoop = entry.source, !heldLoops.contains(key), !reduceMotion,
              placements[key] == .inline, Self.isHosted(entry.surface.view)
        else { return }
        entry.surface.play()
    }

    /// The player's spot in its line left the screen (its row was recycled).
    /// Only remembered, for scrolling back after collapsing: a row rebuilt
    /// in place also disappears, and the adoption grace handles pausing.
    func inlineSpotDisappeared(_ key: EmbedPlayerKey) {
        guard entries[key] != nil else { return }
        inlineSpotVisible[key] = false
    }

    /// A tile's divider is being dragged: every player holds still, and a
    /// muted loop coming into view meanwhile waits for the drag to end.
    func suspendForDrag() {
        isHeldForDrag = true
        for entry in entries.values where !entry.surface.isInFullscreen { entry.surface.suspendForDrag() }
    }

    /// The drag ended: what was playing plays on where `plays` says for
    /// its conversation, and so does a muted loop that came into view
    /// during the drag.
    func resumeAfterDrag(plays: (BufferID?) -> Bool) {
        isHeldForDrag = false
        for (key, entry) in entries where !entry.surface.isInFullscreen {
            let allowed = plays(buffers[key])
            entry.surface.resumeAfterDrag(plays: allowed)
            if allowed, inlineSpotVisible[key] == true { resumeLoop(key, reduceMotion: false) }
        }
    }

    /// Between `suspendForDrag()` and `resumeAfterDrag(plays:)`.
    @ObservationIgnored private(set) var isHeldForDrag = false

    /// The selected conversation changed, with no tiles to say what's on
    /// screen: the expanded player returns to its line and every player
    /// pauses. Returns whether a player was expanded.
    @discardableResult
    func selectedBufferChanged() -> Bool {
        screenChanged(shown: [])
    }

    /// What's on screen changed to `shown` (the conversation, or each
    /// tile's): players whose conversations left pause, and an expanded one
    /// among them returns to its line. Players in conversations still on
    /// screen play on, so switching tiles pauses nothing. A player that
    /// didn't say where it is counts as gone. Returns whether a player was
    /// expanded.
    @discardableResult
    func screenChanged(shown: Set<BufferID>) -> Bool {
        func isOnScreen(_ key: EmbedPlayerKey) -> Bool {
            buffers[key].map(shown.contains) ?? false
        }
        var collapsed = false
        if let key = expandedKey, !isOnScreen(key), !(entries[key]?.surface.isInFullscreen ?? false) {
            expandedKey = nil
            collapsed = true
            if entries[key] != nil {
                placements[key] = .inline
                place(key)
            }
        }
        for (key, entry) in entries where !isOnScreen(key) && !entry.surface.isInFullscreen {
            entry.surface.pause()
        }
        return collapsed
    }

    // MARK: Internals

    private func handle(_ event: EmbedPlaybackEvent, for key: EmbedPlayerKey) {
        guard entries[key] != nil else { return }
        switch event {
        case .startedPlaying:
            touch(key)
            if entries[key]?.source.hasSound == true { pauseOthersWithSound(except: key) }
        case .exitedFullscreen:
            // WebKit/AVKit put the view back where it was; it may belong
            // somewhere else by now.
            deferral(.zero) { [weak self] in
                guard let self, let entry = self.entries[key] else { return }
                self.place(key)
                if !Self.isHosted(entry.surface.view) {
                    self.deferral(Self.adoptionGrace) { [weak self] in self?.adoptionGraceEnded(for: key) }
                }
            }
        }
    }

    private func adoptionGraceEnded(for key: EmbedPlayerKey) {
        guard let entry = entries[key], !Self.isHosted(entry.surface.view), !entry.surface.isInFullscreen else { return }
        entry.surface.pause()
    }

    /// In a host: in some view, and not waiting in a parking view.
    static func isHosted(_ view: PlatformView) -> Bool {
        guard let superview = view.superview else { return false }
        return !(superview is EmbedPlayerParkingView)
    }

    /// Moves `view` into `window`'s parking view, where it waits, hidden
    /// and out of VoiceOver's reach, without leaving the window.
    private func park(_ view: PlatformView, in window: PlatformWindow) {
        guard let parking = EmbedPlayerParkingView.parkingView(in: window), view.superview !== parking else { return }
        // addSubview takes it out of its host in the same turn, and the
        // window doesn't change, so AppKit and UIKit don't tell it it moved
        // to a window. Its frame stays as it was, for its next host.
        parking.addSubview(view)
    }

    /// The newest live host for `key` at `placement`.
    private func target(for key: EmbedPlayerKey, placement: EmbedPlayerPlacement) -> PlatformView? {
        hosts[key]?.last { $0.placement == placement && $0.container != nil }?.container
    }

    /// The host `view` goes into for `placement`: the newest. A view in a
    /// window stays in it: the newest host in that window, else in another
    /// window; a host not in any window yet takes it once it is
    /// (`hostMovedToWindow`), and until then it stays where it is.
    private func destination(for key: EmbedPlayerKey, placement: EmbedPlayerPlacement, view: PlatformView) -> PlatformView? {
        let candidates = (hosts[key] ?? []).filter { $0.placement == placement && $0.container != nil }
        guard let window = view.window else { return candidates.last?.container }
        return candidates.last { $0.container?.window === window }?.container
            ?? candidates.last { $0.container?.window != nil }?.container
    }

    /// Moves `key`'s view into the newest host for its placement. Without
    /// one it stays where it is.
    private func place(_ key: EmbedPlayerKey) {
        guard let entry = entries[key], let placement = placements[key], !entry.surface.isInFullscreen,
              let target = destination(for: key, placement: placement, view: entry.surface.view)
        else { return }
        let view = entry.surface.view
        let moved = view.superview !== target
        if moved {
            // addSubview takes it out of its old host in the same turn.
            target.addSubview(view)
        }
        #if os(macOS)
        view.autoresizingMask = [.width, .height]
        #else
        view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        #endif
        if view.frame != target.bounds { view.frame = target.bounds }
        if moved, placement == .expanded {
            // Keys go to the player, not the chat input hidden behind it
            // (Return would send whatever was typed there). The new host
            // may not be in its window yet.
            deferral(.zero) { [weak self] in self?.focusExpandedPlayer(key) }
        }
    }

    private func focusExpandedPlayer(_ key: EmbedPlayerKey) {
        #if os(macOS)
        guard expandedKey == key, let view = entries[key]?.surface.view, let window = view.window else { return }
        window.makeFirstResponder(view)
        #endif
    }

    private func enforceLimit(keeping key: EmbedPlayerKey) {
        while entries.count > Self.liveLimit {
            let candidates = entries.filter { candidate, entry in
                candidate != key && candidate != expandedKey && !entry.surface.isInFullscreen
            }
            guard let oldest = candidates.min(by: { $0.value.lastUsed < $1.value.lastUsed })?.key else { return }
            close(oldest)
        }
    }

    /// One at a time: players with sound but `key` pause, even in their own
    /// full screen. Muted loops play on.
    private func pauseOthersWithSound(except key: EmbedPlayerKey) {
        for (other, entry) in entries where other != key && entry.source.hasSound {
            entry.surface.pause()
        }
    }

    private func tick() -> UInt64 {
        clock &+= 1
        return clock
    }

    private func touch(_ key: EmbedPlayerKey) {
        entries[key]?.lastUsed = tick()
    }
}

// MARK: - Live surfaces

extension EmbedPlayerStore {
    /// Demo mode's video files play from the app's bundle (`DemoMedia`).
    static func makeLiveSurface(_ source: EmbedPlayerSource) -> any EmbedPlaybackSurface {
        switch source {
        case .embed(let embed): WebPlayerSurface(embed: embed)
        case .file(let url): FilePlayerSurface(url: DemoMedia.playableURL(for: url))
        case .silentLoop(let url): FilePlayerSurface(url: url, loops: true)
        }
    }

    static func mainQueueDeferral(_ delay: Duration, _ work: @escaping @MainActor () -> Void) {
        Task { @MainActor in
            if delay > .zero { try? await Task.sleep(for: delay) }
            work()
        }
    }
}

/// A YouTube/Vimeo/Twitch/Streamable player.
///
/// Loads `EmbedPlayerHTML` with its https `baseURL` (without that origin the
/// iframe has no Referer and YouTube refuses to play: error 153). Playback
/// starts without another click, fullscreen is allowed, nothing is persisted
/// (non-persistent data store), and any navigation away from the player —
/// "Watch on YouTube", channel links — opens in the default browser instead.
///
/// A script in its own content world reports media starting in any frame
/// (the provider's iframe included), so pressing play in the provider's
/// controls pauses the other players, and where the video is (as it pauses,
/// and once a second while it plays), so a player Vela closes can pick up
/// there. It sends nothing anywhere else.
final class WebPlayerSurface: NSObject, EmbedPlaybackSurface, WKNavigationDelegate, WKUIDelegate {
    let webView: EmbedWebView
    var view: PlatformView { webView }
    var onEvent: ((EmbedPlaybackEvent) -> Void)?
    var isInFullscreen: Bool { webView.fullscreenState != .notInFullscreen }

    private var fullscreenObservation: NSKeyValueObservation?
    private var wasInFullscreen = false
    /// Where the video was at its last report: seconds in, and its length.
    private var reportedTime: (seconds: Double, duration: Double)?

    var resumePosition: Double? {
        reportedTime.flatMap { VideoResume.position(seconds: $0.seconds, duration: $0.duration) }
    }

    private static let world = WKContentWorld.world(name: "VelaPlayer")
    private static let messageName = "velaPlayback"
    private static let playReporter = """
    (() => {
      const isMedia = (target) => target && (target.tagName === 'VIDEO' || target.tagName === 'AUDIO');
      const post = (message) => {
        try { window.webkit.messageHandlers.\(messageName).postMessage(message); } catch (error) {}
      };
      let reported = 0;
      const reportTime = (media) => {
        if (!(media.duration > 0) || !isFinite(media.duration)) return;
        reported = Date.now();
        post({ time: media.currentTime, duration: media.duration });
      };
      document.addEventListener('play', (event) => {
        if (isMedia(event.target)) post('play');
      }, true);
      document.addEventListener('pause', (event) => {
        if (isMedia(event.target)) reportTime(event.target);
      }, true);
      document.addEventListener('timeupdate', (event) => {
        if (isMedia(event.target) && Date.now() - reported >= 1000) reportTime(event.target);
      }, true);
    })();
    """

    init(embed: EmbedInfo) {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        configuration.mediaTypesRequiringUserActionForPlayback = []
        configuration.allowsAirPlayForMediaPlayback = true
        #if os(iOS)
        // In the conversation, as on the Mac and iPad, rather than jumping
        // to full screen on iPhone; the player's own button goes there.
        configuration.allowsInlineMediaPlayback = true
        #endif
        configuration.preferences.isElementFullscreenEnabled = true
        configuration.preferences.javaScriptCanOpenWindowsAutomatically = false
        let messages = PlaybackMessageProxy()
        configuration.userContentController.addUserScript(WKUserScript(
            source: Self.playReporter, injectionTime: .atDocumentStart, forMainFrameOnly: false, in: Self.world
        ))
        configuration.userContentController.add(messages, contentWorld: Self.world, name: Self.messageName)

        webView = EmbedWebView(frame: .zero, configuration: configuration)
        super.init()
        messages.onPlay = { [weak self] in self?.onEvent?(.startedPlaying) }
        messages.onTime = { [weak self] seconds, duration in self?.reportedTime = (seconds, duration) }
        webView.navigationDelegate = self
        webView.uiDelegate = self
        webView.underPageBackgroundColor = .black
        webView.allowsBackForwardNavigationGestures = false
        let label = "\(embed.provider.displayName) player\(embed.title.map { ": \($0)" } ?? "")"
        #if os(macOS)
        webView.allowsMagnification = false
        webView.autoresizingMask = [.width, .height]
        webView.setAccessibilityLabel(label)
        #else
        webView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        webView.accessibilityLabel = label
        #endif
        fullscreenObservation = webView.observe(\.fullscreenState, options: [.new]) { @Sendable [weak self] _, _ in
            Task { @MainActor [weak self] in self?.fullscreenStateChanged() }
        }
        webView.loadHTMLString(EmbedPlayerHTML.html(for: embed, autoplay: true), baseURL: EmbedPlayerHTML.baseURL)
    }

    func pause() {
        webView.pauseAllMediaPlayback(completionHandler: nil)
    }

    func suspendForDrag() {
        // Suspended, WebKit resumes exactly what was playing.
        webView.setAllMediaPlaybackSuspended(true, completionHandler: nil)
    }

    func resumeAfterDrag(plays: Bool) {
        if !plays { webView.pauseAllMediaPlayback(completionHandler: nil) }
        webView.setAllMediaPlaybackSuspended(false, completionHandler: nil)
    }

    func stop() {
        fullscreenObservation = nil
        onEvent = nil
        webView.pauseAllMediaPlayback(completionHandler: nil)
        webView.stopLoading()
        webView.navigationDelegate = nil
        webView.uiDelegate = nil
        webView.configuration.userContentController.removeAllScriptMessageHandlers()
        webView.configuration.userContentController.removeAllUserScripts()
        webView.removeFromSuperview()
    }

    private func fullscreenStateChanged() {
        let inFullscreen = isInFullscreen
        defer { wasInFullscreen = inFullscreen }
        if wasInFullscreen, !inFullscreen { onEvent?(.exitedFullscreen) }
    }

    // MARK: WKNavigationDelegate, WKUIDelegate

    func webView(
        _ webView: WKWebView,
        decidePolicyFor navigationAction: WKNavigationAction,
        decisionHandler: @escaping @MainActor @Sendable (WKNavigationActionPolicy) -> Void
    ) {
        // The player iframe (and anything inside it) may navigate freely.
        guard navigationAction.targetFrame?.isMainFrame ?? false else {
            decisionHandler(.allow)
            return
        }
        let url = navigationAction.request.url
        if url == nil || url == EmbedPlayerHTML.baseURL || url?.scheme == "about" {
            decisionHandler(.allow)
            return
        }
        // Something tried to replace the player page itself: hand it to the browser.
        if navigationAction.navigationType == .linkActivated, let url, url.scheme == "https" || url.scheme == "http" {
            Platform.open(url)
        }
        decisionHandler(.cancel)
    }

    func webView(
        _ webView: WKWebView,
        createWebViewWith configuration: WKWebViewConfiguration,
        for navigationAction: WKNavigationAction,
        windowFeatures: WKWindowFeatures
    ) -> WKWebView? {
        // target=_blank links ("Watch on YouTube") open in the browser.
        if let url = navigationAction.request.url, url.scheme == "https" || url.scheme == "http" {
            Platform.open(url)
        }
        return nil
    }
}

/// Receives the play reports. It holds its surface only weakly (through
/// `onPlay`), so the content controller, which retains it, doesn't keep the
/// surface alive.
private final class PlaybackMessageProxy: NSObject, WKScriptMessageHandler {
    var onPlay: (() -> Void)?
    /// Seconds in, and the video's length.
    var onTime: ((Double, Double) -> Void)?

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        if message.body as? String == "play" {
            onPlay?()
        } else if let report = message.body as? [String: Any],
                  let seconds = (report["time"] as? NSNumber)?.doubleValue,
                  let duration = (report["duration"] as? NSNumber)?.doubleValue {
            onTime?(seconds, duration)
        }
    }
}

#if os(macOS)
/// A video file in AVKit, playing as soon as it's created. Never created
/// before the user clicks play, so nothing streams until then. With `loops`
/// (a Reddit "GIF") it's muted, has no controls and starts over at the end.
final class FilePlayerSurface: NSObject, EmbedPlaybackSurface, @preconcurrency AVPlayerViewDelegate {
    let player: AVPlayer
    let playerView: EmbedAVPlayerView
    var view: NSView { playerView }
    var onEvent: ((EmbedPlaybackEvent) -> Void)?
    private(set) var isInFullscreen = false

    private var statusObservation: NSKeyValueObservation?
    private var loopObserver: (any NSObjectProtocol)?
    /// A muted loop, which has nowhere to pick up from.
    fileprivate let loops: Bool

    init(url: URL, loops: Bool = false) {
        player = AVPlayer(url: url)
        self.loops = loops
        player.preventsDisplaySleepDuringVideoPlayback = !loops
        playerView = EmbedAVPlayerView()
        super.init()
        playerView.player = player
        playerView.controlsStyle = loops ? .none : .floating
        if loops {
            player.isMuted = true
            player.actionAtItemEnd = .none
            loopObserver = NotificationCenter.default.addObserver(
                forName: AVPlayerItem.didPlayToEndTimeNotification, object: player.currentItem, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.player.seek(to: .zero)
                    self?.player.play()
                }
            }
        }
        playerView.showsFullScreenToggleButton = true
        playerView.autoresizingMask = [.width, .height]
        playerView.delegate = self
        statusObservation = player.observe(\.timeControlStatus, options: [.old, .new]) { @Sendable [weak self] _, change in
            guard change.newValue == .playing, change.oldValue != .playing else { return }
            Task { @MainActor [weak self] in self?.onEvent?(.startedPlaying) }
        }
        player.play()
    }

    func pause() {
        player.pause()
    }

    private var playedBeforeDrag = false

    func suspendForDrag() {
        playedBeforeDrag = player.rate > 0
        player.pause()
    }

    func resumeAfterDrag(plays: Bool) {
        if plays, playedBeforeDrag { player.play() }
        playedBeforeDrag = false
    }

    func stop() {
        statusObservation = nil
        if let loopObserver { NotificationCenter.default.removeObserver(loopObserver) }
        loopObserver = nil
        onEvent = nil
        player.pause()
        player.replaceCurrentItem(with: nil)
        playerView.player = nil
        playerView.delegate = nil
        playerView.removeFromSuperview()
    }

    func playerViewWillEnterFullScreen(_ playerView: AVPlayerView) {
        isInFullscreen = true
    }

    func playerViewDidExitFullScreen(_ playerView: AVPlayerView) {
        isInFullscreen = false
        onEvent?(.exitedFullscreen)
    }
}

/// An AVKit player view that passes scroll gestures on to the chat, like `EmbedWebView`.
final class EmbedAVPlayerView: AVPlayerView {
    override func scrollWheel(with event: NSEvent) {
        nextResponder?.scrollWheel(with: event)
    }
}
#else
/// A video file in AVKit's player, with its controls and full screen,
/// playing as soon as it's created. Never created before the user taps
/// play, so nothing streams until then. With `loops` (a Reddit "GIF") it's
/// muted, has no controls and starts over at the end, as on the Mac.
final class FilePlayerSurface: NSObject, EmbedPlaybackSurface, @preconcurrency AVPlayerViewControllerDelegate {
    let player: AVPlayer
    private let controller = AVPlayerViewController()
    private let hostView: PlayerControllerHostView
    var view: PlatformView { hostView }
    var onEvent: ((EmbedPlaybackEvent) -> Void)?
    private(set) var isInFullscreen = false

    private var statusObservation: NSKeyValueObservation?
    private var loopObserver: (any NSObjectProtocol)?
    /// A muted loop, which has nowhere to pick up from.
    fileprivate let loops: Bool

    init(url: URL, loops: Bool = false) {
        player = AVPlayer(url: url)
        self.loops = loops
        hostView = PlayerControllerHostView(controller: controller)
        super.init()
        controller.player = player
        controller.showsPlaybackControls = !loops
        controller.videoGravity = .resizeAspect
        // Picture in Picture would need Vela to play audio in the
        // background, which it doesn't.
        controller.allowsPictureInPicturePlayback = false
        controller.delegate = self
        hostView.isInFullscreen = { [weak self] in self?.isInFullscreen ?? false }
        if loops {
            player.isMuted = true
            player.actionAtItemEnd = .none
            loopObserver = NotificationCenter.default.addObserver(
                forName: AVPlayerItem.didPlayToEndTimeNotification, object: player.currentItem, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.player.seek(to: .zero)
                    self?.player.play()
                }
            }
        }
        statusObservation = player.observe(\.timeControlStatus, options: [.old, .new]) { @Sendable [weak self] _, change in
            guard change.newValue == .playing, change.oldValue != .playing else { return }
            Task { @MainActor [weak self] in self?.onEvent?(.startedPlaying) }
        }
        player.play()
    }

    func pause() {
        player.pause()
    }

    private var playedBeforeDrag = false

    func suspendForDrag() {
        playedBeforeDrag = player.rate > 0
        player.pause()
    }

    func resumeAfterDrag(plays: Bool) {
        if plays, playedBeforeDrag { player.play() }
        playedBeforeDrag = false
    }

    func stop() {
        statusObservation = nil
        if let loopObserver { NotificationCenter.default.removeObserver(loopObserver) }
        loopObserver = nil
        onEvent = nil
        player.pause()
        player.replaceCurrentItem(with: nil)
        controller.player = nil
        controller.delegate = nil
        hostView.release()
        hostView.removeFromSuperview()
    }

    // MARK: AVPlayerViewControllerDelegate

    func playerViewController(
        _ playerViewController: AVPlayerViewController,
        willBeginFullScreenPresentationWithAnimationCoordinator coordinator: any UIViewControllerTransitionCoordinator
    ) {
        isInFullscreen = true
    }

    func playerViewController(
        _ playerViewController: AVPlayerViewController,
        willEndFullScreenPresentationWithAnimationCoordinator coordinator: any UIViewControllerTransitionCoordinator
    ) {
        coordinator.animate(alongsideTransition: nil) { [weak self] context in
            guard let self, !context.isCancelled else { return }
            isInFullscreen = false
            onEvent?(.exitedFullscreen)
        }
    }
}

/// Holds an `AVPlayerViewController`'s view, and makes the controller a
/// child of the view controller it's shown in, as AVKit's full screen
/// needs. The player store moves this view between the message's line and
/// the expanded player; the controller follows it.
final class PlayerControllerHostView: UIView {
    private let controller: AVPlayerViewController
    /// While the player is full screen, AVKit holds its view elsewhere.
    var isInFullscreen: () -> Bool = { false }

    init(controller: AVPlayerViewController) {
        self.controller = controller
        super.init(frame: .zero)
        backgroundColor = .black
        controller.view.frame = bounds
        controller.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        addSubview(controller.view)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        guard !isInFullscreen() else { return }
        if window != nil {
            adoptByOwner()
        } else {
            release()
        }
    }

    /// Moved within its window (into its window's parking view, or from
    /// there into a row): UIKit doesn't say it moved to a window, so the
    /// controller follows here, to the view controller it's shown in now.
    override func didMoveToSuperview() {
        super.didMoveToSuperview()
        guard window != nil, !isInFullscreen() else { return }
        adoptByOwner()
    }

    /// Makes the controller a child of the view controller this view is
    /// shown in, if it isn't already.
    private func adoptByOwner() {
        guard let parent = owningViewController(), controller.parent !== parent else { return }
        release()
        parent.addChild(controller)
        controller.didMove(toParent: parent)
    }

    /// Takes the controller out of the view controller it was a child of.
    func release() {
        guard controller.parent != nil else { return }
        controller.willMove(toParent: nil)
        controller.removeFromParent()
    }

    private func owningViewController() -> UIViewController? {
        var responder: UIResponder? = superview
        while let current = responder {
            if let viewController = current as? UIViewController { return viewController }
            responder = current.next
        }
        return nil
    }
}

/// iPhone and iPad: a video you play has sound even with the Ring/Silent
/// switch on silent, as in other video apps, and audio from other apps
/// (music) pauses for it, resuming when the last such player stops. A
/// muted loop (a "GIF") changes nothing.
enum EmbedAudio {
    static func playbackStarted() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .moviePlayback)
        try? session.setActive(true)
    }

    static func playbackEnded() {
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}
#endif

extension FilePlayerSurface {
    var resumePosition: Double? {
        guard !loops else { return nil }
        return VideoResume.position(seconds: player.currentTime().seconds, duration: player.currentItem?.duration.seconds)
    }

    func play() {
        player.play()
    }

    func seek(to seconds: Double) {
        player.seek(to: CMTime(seconds: seconds, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
    }
}

// MARK: - Host

/// An empty container that shows a live player's view when the player's
/// placement matches its own. The store decides where the view goes; this
/// only registers and unregisters, and says when its container leaves or
/// joins a window (`EmbedPlayerContainerView`). It never pauses or stops
/// anything.
#if os(macOS)
struct EmbedPlayerHost: NSViewRepresentable {
    let key: EmbedPlayerKey
    let placement: EmbedPlayerPlacement
    var store: EmbedPlayerStore = .shared

    func makeNSView(context: Context) -> EmbedPlayerContainerView {
        let container = EmbedPlayerContainerView()
        container.store = store
        container.registration = (key, placement)
        store.attach(container, for: key, placement: placement)
        return container
    }

    func updateNSView(_ container: EmbedPlayerContainerView, context: Context) {
        if let old = container.registration, old.key != key {
            store.detach(container, for: old.key)
        }
        container.store = store
        container.registration = (key, placement)
        store.attach(container, for: key, placement: placement)
    }

    static func dismantleNSView(_ container: EmbedPlayerContainerView, coordinator: ()) {
        guard let registration = container.registration else { return }
        container.registration = nil
        container.store?.detach(container, for: registration.key)
    }
}
#else
struct EmbedPlayerHost: UIViewRepresentable {
    let key: EmbedPlayerKey
    let placement: EmbedPlayerPlacement
    var store: EmbedPlayerStore = .shared

    func makeUIView(context: Context) -> EmbedPlayerContainerView {
        let container = EmbedPlayerContainerView()
        container.store = store
        container.registration = (key, placement)
        store.attach(container, for: key, placement: placement)
        return container
    }

    func updateUIView(_ container: EmbedPlayerContainerView, context: Context) {
        if let old = container.registration, old.key != key {
            store.detach(container, for: old.key)
        }
        container.store = store
        container.registration = (key, placement)
        store.attach(container, for: key, placement: placement)
    }

    static func dismantleUIView(_ container: EmbedPlayerContainerView, coordinator: ()) {
        guard let registration = container.registration else { return }
        container.registration = nil
        container.store?.detach(container, for: registration.key)
    }
}
#endif

/// `EmbedPlayerHost`'s view. Subviews are sized with autoresizing masks:
/// Auto Layout constraints break the player's own full screen.
final class EmbedPlayerContainerView: PlatformView {
    weak var store: EmbedPlayerStore?
    var registration: (key: EmbedPlayerKey, placement: EmbedPlayerPlacement)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        autoresizesSubviews = true
        #if os(macOS)
        setAccessibilityElement(false)
        #else
        isAccessibilityElement = false
        #endif
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    // Leaving its window, it parks the player's view there first (before
    // AppKit or UIKit tell the view it's leaving), and back in a window it
    // takes the view again: the view never leaves the window (#246).
    #if os(macOS)
    override func viewWillMove(toWindow newWindow: NSWindow?) {
        if newWindow !== window, let registration { store?.hostWillLeaveWindow(self, for: registration.key) }
        super.viewWillMove(toWindow: newWindow)
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        windowArrived()
    }
    #else
    override func willMove(toWindow newWindow: UIWindow?) {
        if newWindow !== window, let registration { store?.hostWillLeaveWindow(self, for: registration.key) }
        super.willMove(toWindow: newWindow)
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        windowArrived()
    }
    #endif

    private func windowArrived() {
        guard let window else { return }
        if let registration {
            store?.hostMovedToWindow(self, for: registration.key)
        } else {
            store?.noteHostWindow(window)
        }
    }
}

/// Where a live player's view waits, hidden, while no host in its window
/// shows it (`EmbedPlayerStore`): one per window, made the first time a
/// player there needs it, at the back of the window's content view. Hidden,
/// it draws nothing, takes no clicks and is out of VoiceOver's reach, and
/// the view in it keeps its size for its next host.
final class EmbedPlayerParkingView: PlatformView {
    override init(frame: CGRect) {
        super.init(frame: frame)
        isHidden = true
        #if os(macOS)
        setAccessibilityElement(false)
        #else
        isAccessibilityElement = false
        isUserInteractionEnabled = false
        #endif
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    /// `window`'s parking view, made if it has none. Nil for a window
    /// without a content view.
    static func parkingView(in window: PlatformWindow) -> EmbedPlayerParkingView? {
        #if os(macOS)
        guard let root = window.contentView else { return nil }
        #else
        // In the root view controller's view, so a player's controller
        // stays a child of a controller whose view holds it (iOS).
        let root: UIView = window.rootViewController?.viewIfLoaded ?? window
        #endif
        if let existing = root.subviews.lazy.compactMap({ $0 as? EmbedPlayerParkingView }).first { return existing }
        let parking = EmbedPlayerParkingView(frame: .zero)
        #if os(macOS)
        root.addSubview(parking, positioned: .below, relativeTo: nil)
        #else
        root.insertSubview(parking, at: 0)
        #endif
        return parking
    }
}
