// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppKit
import ObjectiveC

/// Runs `body` with `NSEvent.modifierFlags`, the keys held on the keyboard
/// right now, reporting just `flags`: for sending an event as if the
/// keyboard held its modifiers and nothing else.
///
/// SwiftUI's selectable text takes a click's modifiers from the keyboard
/// (`NSEvent.modifierFlags`), not from the event. So a click a test sent
/// while someone held ⌘ or ⇧ on the real keyboard (using the Mac during a
/// long test run) selected like a ⌘- or ⇧-click: a triple-click on a link
/// selected "see " (⌘) or nothing (⇧) rather than the line. `body` runs at
/// once, without suspending, so no other test's code sees the stand-in.
@MainActor
func withKeyboardModifiers(_ flags: NSEvent.ModifierFlags, _ body: () -> Void) {
    let method = class_getClassMethod(NSEvent.self, #selector(getter: NSEvent.modifierFlags))!
    let keyboard = method_getImplementation(method)
    let raw = flags.rawValue
    let held: @convention(block) (AnyObject) -> UInt = { _ in raw }
    let standIn = imp_implementationWithBlock(held)
    method_setImplementation(method, standIn)
    defer {
        method_setImplementation(method, keyboard)
        imp_removeBlock(standIn)
    }
    body()
}
