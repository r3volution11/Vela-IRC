// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import XCTest

/// The message box on iPhone with the on-screen keyboard: Return sends, and
/// autocorrect leaves IRC syntax alone while still correcting prose.
///
/// Typed by tapping keys, as a person would: `typeText` never autocorrects.
/// "teh" is the probe, a word iOS always corrects to "the". Texts compare
/// without case: the keyboard capitalizes as iOS's own settings say, and
/// what matters is that it didn't respell anything.
///
/// Run them on a Simulator with the on-screen keyboard (the default for
/// `xcodebuild test`):
///
///     xcodebuild test -project Vela.xcodeproj -scheme Vela-iOS \
///       -destination 'platform=iOS Simulator,name=iPhone 17'
@MainActor
final class ComposerAutocorrectTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() async throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--demo"]
        app.launch()
        self.app = app
        let composer = app.textViews["composer"]
        XCTAssertTrue(composer.waitForExistence(timeout: 20), "the message box")
        composer.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 10), "the on-screen keyboard")
        dismissKeyboardTips()
    }

    // MARK: Cases

    /// The control: with nothing protected, autocorrect is on and corrects.
    func testProseIsStillCorrected() {
        check("teh cat ", expect: "the cat ")
    }

    func testAddressKeepsItsSpelling() {
        check("teh: hi ", expect: "teh: hi ")
    }

    func testMessageTargetKeepsItsSpelling() {
        check("/msg teh hi ", expect: "/msg teh hi ")
    }

    /// What follows a /msg target is prose again.
    func testProseAfterTheTargetIsCorrected() {
        check("/msg teh teh cat ", expect: "/msg teh the cat ")
    }

    func testChannelKeepsItsSpelling() {
        check("#teh ", expect: "#teh ")
    }

    func testCommandArgumentsKeepTheirSpelling() {
        check("/jion #teh ", expect: "/jion #teh ")
    }

    func testLinkKeepsItsSpelling() {
        check("https://exmaple.com ", expect: "https://exmaple.com ")
    }

    func testEmojiCodeKeepsItsSpelling() {
        check(":teh: ", expect: ":teh: ")
    }

    func testReturnSends() {
        tapKeys("hello")
        XCTAssertEqual(settledText().lowercased(), "hello")
        tapReturn()
        XCTAssertEqual(settledText(), "", "Return should send the message and empty the box")
    }

    // MARK: Helpers

    private func check(_ typed: String, expect expected: String, file: StaticString = #filePath, line: UInt = #line) {
        tapKeys(typed)
        XCTAssertEqual(settledText().lowercased(), expected.lowercased(), "typing \(typed.debugDescription)", file: file, line: line)
    }

    private var text: String {
        let value = app.textViews["composer"].value as? String ?? ""
        // An empty text view reports its placeholder's absence as "".
        return value
    }

    /// The text once it stops changing: a correction can land a beat after
    /// the keystroke.
    private func settledText(timeout: TimeInterval = 2) -> String {
        var last = text
        var stableSince = Date()
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            RunLoop.current.run(until: Date().addingTimeInterval(0.15))
            let now = text
            if now != last {
                last = now
                stableSince = Date()
            } else if Date().timeIntervalSince(stableSince) > 0.6 {
                break
            }
        }
        return last
    }

    /// The keyboard's first-use cards ("slide to type" and the like).
    private func dismissKeyboardTips() {
        for label in ["Continue", "OK", "Not Now"] {
            let button = app.buttons[label]
            if button.exists, button.isHittable { button.tap() }
        }
    }

    private func key(_ identifier: String) -> XCUIElement {
        app.keyboards.firstMatch.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    private func tapKeys(_ string: String) {
        for character in string {
            tapKey(character)
        }
    }

    private func tapReturn() {
        for id in ["send", "Send", "Return", "return"] where tryTap(id) {
            return
        }
        XCTFail("no Return key")
    }

    /// Taps the key for `character`, switching between the letters,
    /// numbers and symbols as needed. Letters may show shifted.
    private func tapKey(_ character: Character) {
        let ids = character == " " ? ["space"] : [String(character), String(character).uppercased()]
        if ids.contains(where: tryTap) { return }
        for _ in 0..<3 {
            if key("q").exists || key("Q").exists {
                key("more").tap()       // letters → numbers
            } else if key("1").exists {
                key("shift").tap()      // numbers → symbols
            } else {
                key("more").tap()       // symbols → letters
            }
            if ids.contains(where: tryTap) { return }
        }
        XCTFail("no key for \(String(character).debugDescription)")
    }

    private func tryTap(_ identifier: String) -> Bool {
        let element = key(identifier)
        guard element.exists, element.isHittable else { return false }
        element.tap()
        return true
    }
}
