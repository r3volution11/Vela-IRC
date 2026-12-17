// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation

/// What became of the media in chat lines, kept while Vela runs, so it
/// holds when a line's row is made again: switching conversations or tabs,
/// scrolling far away and back, or closing the window and opening another.
///
/// - **GIFs:** a pause or a play someone pressed (the GIF badge, the big ▶,
///   the menus, VoiceOver's action, the full-size viewer's Play and Pause;
///   a Reddit "GIF"'s ▶ and Pause Animation). Automatic pauses (scrolled
///   out of view, Reduce Motion, a tile holding still) are never stored:
///   they're decided again each time, on top of this choice
///   (`GIFPlayback`). The full-size viewer opens as it says
///   (`ImageViewerItem.playsWhenOpened`).
/// - **Videos:** where a player was when Vela closed it without being asked
///   (a fourth player started, the window closed), so playing it again
///   picks up there (`EmbedPlayerStore`).
///
/// Keyed by line and link (`EmbedPlayerKey`), so the same GIF posted twice
/// is two GIFs. Nothing is written to disk or synced. Each kind keeps the
/// `countLimit` most recently used entries; a row reads one when it's made.
@MainActor
final class MediaPlaybackMemory {
    static let shared = MediaPlaybackMemory()

    /// Entries of each kind: a few hundred GIFs and videos, a few bytes each.
    static let countLimit = 400

    private var animationChoices: MemoCache<EmbedPlayerKey, Bool>
    private var videoPositions: MemoCache<EmbedPlayerKey, Double>

    init(countLimit: Int = MediaPlaybackMemory.countLimit) {
        animationChoices = MemoCache(countLimit: countLimit)
        videoPositions = MemoCache(countLimit: countLimit)
    }

    // MARK: GIFs

    /// Play (true) or pause (false), as someone last pressed it for this
    /// GIF; nil if they never did.
    func animationChoice(for key: EmbedPlayerKey?) -> Bool? {
        guard let key else { return nil }
        return animationChoices.value(for: key)
    }

    /// Someone pressed play or pause. Only for a press: never an automatic
    /// pause.
    func rememberAnimationChoice(_ playing: Bool, for key: EmbedPlayerKey?) {
        guard let key else { return }
        animationChoices.insert(playing, for: key)
    }

    var animationChoiceCount: Int { animationChoices.count }

    // MARK: Videos

    /// Seconds into the video where its player was when Vela closed it.
    func videoPosition(for key: EmbedPlayerKey) -> Double? {
        videoPositions.value(for: key)
    }

    func rememberVideoPosition(_ seconds: Double, for key: EmbedPlayerKey) {
        videoPositions.insert(seconds, for: key)
    }

    /// The video starts over next time: someone stopped it, or it picked up
    /// where it was.
    func forgetVideoPosition(for key: EmbedPlayerKey) {
        videoPositions.removeValue(for: key)
    }

    var videoPositionCount: Int { videoPositions.count }
}

extension GIFPlayback {
    /// The play or pause someone chose for a GIF: one pressed on its row,
    /// else one remembered from before the row was made again
    /// (`MediaPlaybackMemory`). With Reduce Motion a remembered play waits
    /// for another press, so nothing moves by itself; a remembered pause
    /// holds either way.
    static func choice(pressed: Bool?, remembered: Bool?, reduceMotion: Bool) -> Bool? {
        if let pressed { return pressed }
        if remembered == true, reduceMotion { return nil }
        return remembered
    }
}

/// Where a video can pick up again: at least a second in, and not at its
/// end (which starts over). Nil otherwise.
nonisolated enum VideoResume {
    static func position(seconds: Double, duration: Double?) -> Double? {
        guard seconds.isFinite, seconds >= 1 else { return nil }
        if let duration, duration.isFinite, duration > 0, seconds >= duration - 1 { return nil }
        return seconds
    }
}
