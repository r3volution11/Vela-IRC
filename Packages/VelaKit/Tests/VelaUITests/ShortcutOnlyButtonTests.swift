// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing
@testable import VelaUI

/// Buttons that are there only for their keyboard shortcuts are never Tab
/// stops on the Mac (`shortcutOnly()`).
///
/// With keyboard navigation on (System Settings → Keyboard), the Mac stops
/// at every button, drawn or not. The nine ⌘1…⌘9 buttons nobody sees, in
/// the middle of the main window, took nine presses of Tab between the
/// sidebar and Set Up Vela's pages, with no ring and nothing on screen
/// changing; Settings, About and What's New had stops of the same kind.
///
/// SwiftUI moves the focus on Tab only in a window that's really key, and
/// making a test window key would take the keyboard from the person at the
/// Mac, so a hosted window can't press its way through. This holds the
/// cause instead: every invisible shortcut button is made with
/// `shortcutOnly()`, which takes it out of the Tab order. Pressing through
/// the real app is checked in the macOS 26 and 27 VMs.
@Suite("Shortcut-only buttons")
struct ShortcutOnlyButtonTests {
    /// A button hidden with `.opacity(0)` or `.hidden()` a few lines after
    /// its `.keyboardShortcut(`, rather than with `.shortcutOnly()`.
    @Test func everyInvisibleShortcutButtonIsShortcutOnly() throws {
        let repository = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent()
        let folders = ["Packages/VelaKit/Sources", "Vela", "Vela-iOS", "Vela-AppStore"].map { repository.appendingPathComponent($0) }
        var shortcutOnly = 0
        for folder in folders {
            let files = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: nil)
            while let file = files?.nextObject() as? URL {
                guard file.pathExtension == "swift", file.lastPathComponent != "ShortcutOnly.swift" else { continue }
                let lines = try String(contentsOf: file, encoding: .utf8)
                    .components(separatedBy: .newlines)
                    .map { $0.trimmingCharacters(in: .whitespaces) }
                shortcutOnly += lines.filter { $0.contains(".shortcutOnly()") }.count
                for (index, line) in lines.enumerated() where line.contains(".keyboardShortcut(") {
                    // What follows it: its own modifiers, and those of the
                    // stack it's in (after the stack's closing braces).
                    let after = lines[(index + 1)...].prefix(8).prefix { $0.hasPrefix(".") || $0.hasPrefix("}") }
                    let hidden = after.first { $0.hasPrefix(".opacity(0)") || $0.hasPrefix(".hidden()") }
                    #expect(hidden == nil, "\(file.lastPathComponent):\(index + 1): a shortcut's button hidden with \(hidden ?? ""), not .shortcutOnly()")
                }
            }
        }
        #expect(shortcutOnly >= 6, "the scan found the buttons it's about")
    }
}
