// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation

/// How long iPhone and iPad's Undo notice stays (`UndoNotice`), and what
/// VoiceOver says as it comes. Apart from the view, so tests on the Mac
/// can check it.
nonisolated enum UndoNoticeTimer {
    /// Long enough to see it and reach it, short enough not to linger over
    /// the conversation.
    static let duration: Duration = .seconds(5)
    /// With VoiceOver, finding the notice takes longer than seeing it.
    static let voiceOverDuration: Duration = .seconds(10)
    /// Once VoiceOver's cursor or the pointer leaves it: a moment more,
    /// rather than going the instant they do.
    static let afterHold: Duration = .seconds(3)

    /// How long the notice waits before going: never while it's held
    /// (VoiceOver's cursor or the pointer on it; nil), a little after it was
    /// held, and otherwise its full time.
    static func wait(isHeld: Bool, wasHeld: Bool, voiceOver: Bool) -> Duration? {
        if isHeld { return nil }
        if wasHeld { return afterHold }
        return voiceOver ? voiceOverDuration : duration
    }

    /// What VoiceOver says as the notice comes: what happened, and that it
    /// can be undone. "Left #vela. Undo available."
    static func announcement(_ message: String) -> String {
        "\(message). Undo available."
    }
}
