// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation

/// What became of the media in chat lines, kept while Vela runs, so it
/// holds when a line's row is made again: switching conversations or tabs,
/// scrolling far away and back, or closing the window and opening another.
///
/// - **GIFs:** a pause or a play someone pressed (the GIF badge, the big ▶,
///   the menus, VoiceOver's action). Automatic pauses (scrolled out of
///   view, Reduce Motion, a tile holding still) are never stored: they're
///   decided again each time, on top of this choice (`GIFPlayback`).
///
/// Keyed by line and link (`EmbedPlayerKey`), so the same GIF posted twice
/// is two GIFs. Nothing is written to disk or synced. It keeps the
/// `countLimit` most recently used entries; a row reads one when it's made.
@MainActor
final class MediaPlaybackMemory {
    static let shared = MediaPlaybackMemory()

    /// A few hundred GIFs, a few bytes each.
    static let countLimit = 400

    private var animationChoices: MemoCache<EmbedPlayerKey, Bool>

    init(countLimit: Int = MediaPlaybackMemory.countLimit) {
        animationChoices = MemoCache(countLimit: countLimit)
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
