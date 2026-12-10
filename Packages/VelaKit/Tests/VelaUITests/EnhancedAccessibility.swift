// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppKit

/// VoiceOver's view of SwiftUI (the enhanced user interface), which hosted
/// tests turn on to read and press SwiftUI's accessibility elements. Suites
/// run side by side, so it's counted: a test switching it off when it's
/// done must not switch it off under another still reading its window,
/// which then sees a tree that stops updating (and on a busy machine, such
/// as CI's runner, waits for an element that never comes).
@MainActor
enum EnhancedAccessibility {
    private static var holders = 0
    private static let selector = NSSelectorFromString("accessibilitySetEnhancedUserInterfaceAttribute:")

    /// On, for as long as this caller needs it; pair with `end()`.
    static func begin() {
        holders += 1
        // The app, made here if no test has yet: a suite run on its own
        // (a filter) may start with this, before anything makes NSApp.
        if holders == 1 { NSApplication.shared.perform(selector, with: NSNumber(value: true)) }
    }

    /// Off again, once no one else needs it.
    static func end() {
        holders = max(0, holders - 1)
        if holders == 0 { NSApp.perform(selector, with: NSNumber(value: false)) }
    }
}
