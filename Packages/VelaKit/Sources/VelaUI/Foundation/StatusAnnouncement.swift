// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

#if os(macOS)
import AppKit
#else
import UIKit
#endif
import Foundation

/// What changed on screen without the VoiceOver cursor going there, said
/// by VoiceOver: a network dropping and coming back, a Recap finishing,
/// how many messages a search found, the nick Tab put in. Someone looking
/// sees these; someone listening wouldn't know.
///
/// Rare and only on a real change: callers post once per change, never
/// for what's already there at launch or loaded from history. Nothing is
/// posted unless VoiceOver is running, and the same words posted twice in
/// a row within a second (two windows seeing one change) are said once.
///
/// Unlike `KeyboardAnnouncement`, which says where the keyboard went and
/// cuts in at once, these wait their turn by default, so they don't cut
/// off the letter just typed or the row just read.
@MainActor
enum StatusAnnouncement {
    enum Priority {
        /// Waits for what VoiceOver is saying.
        case normal
        /// Cuts in: the answer to a key just pressed (Tab's completion).
        case immediate
    }

    private static var last: (text: String, time: Date)?

    static func post(_ text: String, priority: Priority = .normal) {
        guard !text.isEmpty, Platform.isVoiceOverRunning else { return }
        let now = Date()
        if let last, last.text == text, now.timeIntervalSince(last.time) < 1 { return }
        last = (text, now)
        #if os(macOS)
        let level: NSAccessibilityPriorityLevel = priority == .immediate ? .high : .medium
        NSAccessibility.post(
            element: NSApp as Any,
            notification: .announcementRequested,
            userInfo: [.announcement: text, .priority: level.rawValue]
        )
        #else
        let level: UIAccessibilityPriority = priority == .immediate ? .high : .default
        let announcement = NSAttributedString(string: text, attributes: [.accessibilitySpeechAnnouncementPriority: level])
        UIAccessibility.post(notification: .announcement, argument: announcement)
        #endif
    }

    /// "1 message" or "3 messages".
    nonisolated static func count(_ count: Int, _ singular: String, _ plural: String) -> String {
        "\(count) \(count == 1 ? singular : plural)"
    }
}
