// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import XCTest

extension XCUIApplication {
    /// Gets a freshly launched Vela ready for shortcuts typed with
    /// `typeKey` and ⌘, ⌥, ⇧ or ⌃: call it after `launch()`, before the
    /// first one. It leaves the keyboard in the message box, where it is
    /// with a keyboard anyway.
    ///
    /// Why: the iOS 26 Simulator stops passing the modifier keys to an app
    /// that XCUITest has quit and launched again in the same run, which is
    /// every test's launch but the first. ⌥⌘1 arrives as a plain 1 (the ⌥
    /// and ⌘ presses never reach the app), so no shortcut can match, and
    /// a test that passes alone fails after another one. They come back
    /// once a text view in the app has taken a key, so this taps the
    /// message box and presses → (nothing, in an empty one). iOS 27 passes
    /// them on every launch; there this changes nothing.
    func prepareForKeyboardShortcuts(file: StaticString = #filePath, line: UInt = #line) {
        let composer = textViews["composer"]
        XCTAssertTrue(composer.waitForExistence(timeout: 20), "the message box", file: file, line: line)
        composer.tap()
        typeKey(.rightArrow, modifierFlags: [])
    }
}
