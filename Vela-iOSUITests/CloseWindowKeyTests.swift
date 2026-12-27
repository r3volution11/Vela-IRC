// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import XCTest

/// ⇧⌘W with a keyboard on iPad and iPhone: the Mac's Close Window isn't
/// in Vela's menus there, as Vela has one window, and the key doesn't go
/// on to iPadOS to close that window (which would end the app, as ⌘W did
/// in #156). Runs on an iPad or an iPhone Simulator.
@MainActor
final class CloseWindowKeyTests: XCTestCase {
    func testShiftCommandWLeavesTheWindowAndTheConversationOpen() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--demo"]
        app.launch()
        app.prepareForKeyboardShortcuts()
        let composer = app.textViews["composer"]
        let conversation = composer.label
        app.typeKey("w", modifierFlags: [.command, .shift])
        // For 2 seconds, Vela stays in front with the same conversation.
        // Reading `state` and `exists` doesn't relaunch an app that's
        // gone, as a tap would.
        let deadline = Date().addingTimeInterval(2)
        while Date() < deadline {
            XCTAssertEqual(app.state, .runningForeground, "Vela, still open after ⇧⌘W")
            XCTAssertTrue(composer.exists, "the message box, after ⇧⌘W")
            RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        }
        XCTAssertEqual(composer.label, conversation, "the same conversation, still open")
        // The keys are still in the message box.
        let before = (composer.value as? String) ?? ""
        app.typeKey("j", modifierFlags: [])
        expectation(for: NSPredicate(format: "value ==[c] %@", before + "j"), evaluatedWith: composer)
        waitForExpectations(timeout: 10)
    }
}
