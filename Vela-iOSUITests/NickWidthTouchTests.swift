// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import XCTest

/// The format editor's Nick width on iPhone and iPad (#111): one stepper
/// for VoiceOver, "Nick width" with the width as its value, whose steps
/// are made in the template's field as typing is, so ⌘Z (or a shake)
/// takes back the typing and the steps in turn and the cursor stays where
/// it was; and at the largest text size, each part of the row is on a
/// line of its own, there above the keyboard. Run them with an iPhone
/// Simulator:
///
///     xcodebuild test -project Vela.xcodeproj -scheme Vela-iOS \
///       -destination 'platform=iOS Simulator,name=iPhone 17 Pro' \
///       -only-testing:Vela-iOSUITests/NickWidthTouchTests
@MainActor
final class NickWidthTouchTests: XCTestCase {
    private var app: XCUIApplication!

    private func launch(_ arguments: [String] = []) {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = [
            "--demo", "--settings-pane", "messages", "--set", "chat.layout=custom", "--set", "chat.customFormat=custom",
            "--set", "chat.messageTemplate=[{time}] <{nick:8}> {text}", "--format-editor",
        ] + arguments
        app.launch()
        self.app = app
        XCTAssertTrue(stepper.waitForExistence(timeout: 30), "the Nick width stepper")
    }

    private var stepper: XCUIElement { app.steppers["Nick width"] }
    private var template: String { (app.textFields["Message format"].value as? String) ?? "" }

    private func waitUntil(_ condition: @autoclosure () -> Bool, _ message: @autoclosure () -> String, timeout: TimeInterval = 15,
                           file: StaticString = #filePath, line: UInt = #line) {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if condition() { return }
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        }
        XCTFail(message(), file: file, line: line)
    }

    private func expect(_ expected: String, width: String, _ message: String, file: StaticString = #filePath, line: UInt = #line) {
        waitUntil(template == expected && stepper.value as? String == width,
                  "\(message): \(template), \(String(describing: stepper.value))", file: file, line: line)
    }

    func testTheStepsAreTheFieldsOwnToUndo() {
        launch()
        XCTAssertEqual(stepper.label, "Nick width")
        XCTAssertEqual(stepper.value as? String, "8 characters")
        XCTAssertFalse(app.staticTexts["Nick width"].exists, "the label is read once, as the stepper's")
        XCTAssertFalse(app.staticTexts["8 characters"].exists, "and so is the value")

        // The editor opens with the field typed in, the cursor at its end;
        // an arrow puts the keys on a hardware keyboard's path, for ⌘Z.
        app.typeKey(.rightArrow, modifierFlags: [])
        app.typeKey("x", modifierFlags: [])
        expect("[{time}] <{nick:8}> {text}x", width: "8 characters", "typed")
        stepper.buttons["Increment"].tap()
        expect("[{time}] <{nick:9}> {text}x", width: "9 characters", "a step up")
        app.typeKey("y", modifierFlags: [])
        expect("[{time}] <{nick:9}> {text}xy", width: "9 characters", "typing goes on where the cursor was")

        app.typeKey("z", modifierFlags: .command)
        expect("[{time}] <{nick:9}> {text}x", width: "9 characters", "Undo takes back the typing")
        app.typeKey("z", modifierFlags: .command)
        expect("[{time}] <{nick:8}> {text}x", width: "8 characters", "then the step")
        app.typeKey("z", modifierFlags: .command)
        expect("[{time}] <{nick:8}> {text}", width: "8 characters", "then the typing before it")
        app.typeKey("z", modifierFlags: [.command, .shift])
        app.typeKey("z", modifierFlags: [.command, .shift])
        expect("[{time}] <{nick:9}> {text}x", width: "9 characters", "Redo makes them again")

        stepper.buttons["Decrement"].tap()
        expect("[{time}] <{nick:8}> {text}x", width: "8 characters", "a step down")
        stepper.buttons["Decrement"].tap()
        expect("[{time}] <{nick:7}> {text}x", width: "7 characters", "another")
        app.typeKey("z", modifierFlags: .command)
        expect("[{time}] <{nick:8}> {text}x", width: "8 characters", "each step is an Undo of its own")
    }

    /// At the largest text size the label, the value and the stepper are
    /// each on a line of their own, at the leading edge, the value whole;
    /// they scroll into sight above the keyboard, and the stepper still
    /// steps.
    func testTheRowAtTheLargestTextSize() throws {
        launch(["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        let window = app.windows.firstMatch
        for _ in 0..<8 where !stepper.isHittable {
            window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.4))
                .press(forDuration: 0.05, thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.34)))
        }
        waitUntil(stepper.isHittable, "the stepper in sight above the keyboard")
        let screen = XCUIScreen.main.screenshot()
        let shot = XCTAttachment(screenshot: screen)
        shot.name = "nick-width-largest-text"
        shot.lifetime = .keepAlways
        add(shot)

        // The two lines above the stepper, read off the screen (they're
        // hidden from VoiceOver, which reads them as the stepper's): the
        // label, then the value, whole on one line, with the stepper under
        // it at the same edge.
        let above = CGRect(x: 0, y: stepper.frame.minY - 240, width: window.frame.width, height: 240)
        let lines = try ScreenText.located(in: above, of: screen.image).suffix(2)
        XCTAssertEqual(lines.map { $0.text }, ["Nick width", "8 characters"], "\(lines)")
        if let value = lines.last {
            XCTAssertLessThanOrEqual(value.frame.maxY, stepper.frame.minY, "the stepper is under the value")
            XCTAssertEqual(stepper.frame.minX, value.frame.minX, accuracy: 12, "at the value's edge")
        }
        stepper.buttons["Increment"].tap()
        expect("[{time}] <{nick:9}> {text}", width: "9 characters", "a step up")
    }
}
