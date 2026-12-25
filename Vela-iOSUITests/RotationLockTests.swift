// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import XCTest

/// Settings → Layout → Rotate on iPhone (`navigation.rotation`): With the
/// iPhone turns Vela as the iPhone turns; Upright Only keeps it upright and
/// Sideways Only on its side, however the iPhone is held; and choosing one
/// while Vela is the other way round turns it at once. An iPad window can't
/// lock its rotation, so iPad has no Rotate row. Run them with an iPhone
/// Simulator (and an iPad one for the iPad's test):
///
///     xcodebuild test -project Vela.xcodeproj -scheme Vela-iOS \
///       -destination 'platform=iOS Simulator,name=iPhone 17' \
///       -only-testing:Vela-iOSUITests/RotationLockTests
@MainActor
final class RotationLockTests: XCTestCase {
    private var app: XCUIApplication!
    private static var isPhone: Bool { UIDevice.current.userInterfaceIdiom == .phone }

    override func setUp() async throws {
        continueAfterFailure = false
    }

    override func tearDown() async throws {
        // The next test (and the next class) starts upright.
        XCUIDevice.shared.orientation = .portrait
    }

    /// The demo, held `orientation`, with `arguments` added; Settings →
    /// Layout open at Rotate with `inSettings`.
    private func launch(held orientation: UIDeviceOrientation = .portrait, inSettings: Bool = false, _ arguments: [String] = []) {
        XCUIDevice.shared.orientation = orientation
        let app = XCUIApplication()
        app.launchArguments = ["--demo", "--demo-clock", "9:41"]
            + (inSettings ? ["--settings-pane", "layout", "--settings-section", "iphone-narrow"] : [])
            + arguments
        app.launch()
        self.app = app
        if inSettings {
            XCTAssertTrue(app.navigationBars["Layout"].waitForExistence(timeout: 30), "Settings → Layout")
        } else {
            XCTAssertTrue(app.textViews["composer"].firstMatch.waitForExistence(timeout: 30), "the conversation")
        }
    }

    private func shot(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    private var window: XCUIElement { app.windows.firstMatch }

    /// Which way round Vela is, from its window: upright or sideways once
    /// it's settled at the screen's corner, and turning while UIKit turns
    /// it (a half turn, from one side to the other, passes through frames
    /// that are neither).
    private enum Shape { case upright, sideways, turning }

    private var shape: Shape {
        let frame = window.frame
        guard abs(frame.minX) < 1, abs(frame.minY) < 1 else { return .turning }
        return frame.height > frame.width ? .upright : .sideways
    }

    private var isUpright: Bool { shape == .upright }
    private var isSideways: Bool { shape == .sideways }

    private func waitUntil(_ condition: @autoclosure () -> Bool, _ message: @autoclosure () -> String, timeout: TimeInterval = 15,
                           file: StaticString = #filePath, line: UInt = #line) {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if condition() { return }
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        }
        XCTFail(message(), file: file, line: line)
    }

    /// `condition` holds all through `duration`: well past the time UIKit
    /// takes to turn the screen (about half a second), checked every tenth
    /// of a second.
    private func keeps(_ condition: @autoclosure () -> Bool, for duration: TimeInterval = 3, _ message: @autoclosure () -> String,
                       file: StaticString = #filePath, line: UInt = #line) {
        let end = Date().addingTimeInterval(duration)
        while Date() < end {
            if !condition() {
                XCTFail("\(message()): \(window.frame)", file: file, line: line)
                return
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        }
    }

    /// The Rotate row's control, which VoiceOver reads as "Rotate" with
    /// the row's detail for its hint (the title above it is hidden from
    /// VoiceOver, as it labels the control).
    private var rotateControl: XCUIElement { app.segmentedControls["Rotate"].firstMatch }

    /// One of Rotate's three choices, a segment VoiceOver reads by name.
    private func choice(_ name: String) -> XCUIElement {
        rotateControl.buttons[name].firstMatch
    }

    private func choose(_ name: String, file: StaticString = #filePath, line: UInt = #line) {
        let button = choice(name)
        XCTAssertTrue(button.waitForExistence(timeout: 10), "Rotate's \(name)", file: file, line: line)
        button.tap()
        waitUntil(button.isSelected, "\(name), chosen", file: file, line: line)
    }

    // MARK: iPhone

    /// The row, first under iPhone and Narrow Windows, with its three
    /// choices and With the iPhone chosen; choosing Upright Only there
    /// while Vela is sideways turns it upright at once, and it stays
    /// upright as the iPhone turns; With the iPhone then turns it with the
    /// iPhone again.
    func testUprightOnlyTurnsVelaUprightAndKeepsItThere() throws {
        try XCTSkipUnless(Self.isPhone, "iPhone only")
        launch(held: .landscapeLeft, inSettings: true)
        waitUntil(isSideways, "with the iPhone, sideways: \(window.frame)")
        XCTAssertTrue(rotateControl.waitForExistence(timeout: 10), "the Rotate row")
        XCTAssertEqual(rotateControl.buttons.allElementsBoundByIndex.map(\.label), ["With the iPhone", "Upright Only", "Sideways Only"],
                       "Rotate's choices, in order")
        XCTAssertTrue(choice("With the iPhone").isSelected, "With the iPhone by default")
        // First in its section: above the Sidebar row's choices.
        XCTAssertLessThan(choice("Upright Only").frame.maxY, app.buttons["Rail"].firstMatch.frame.minY, "Rotate comes first")
        shot("with the iPhone, sideways")

        choose("Upright Only")
        waitUntil(isUpright, "Upright Only turns Vela upright, with the iPhone still on its side: \(window.frame)")
        shot("upright only, iPhone sideways")
        XCUIDevice.shared.orientation = .landscapeRight
        keeps(isUpright, "Upright Only, iPhone turned the other way")
        XCUIDevice.shared.orientation = .portrait
        keeps(isUpright, "Upright Only, iPhone upright")
        XCUIDevice.shared.orientation = .landscapeLeft
        keeps(isUpright, "Upright Only, iPhone on its side again")

        choose("With the iPhone")
        waitUntil(isSideways, "With the iPhone turns Vela to the iPhone's side again: \(window.frame)")
        XCUIDevice.shared.orientation = .portrait
        waitUntil(isUpright, "and back upright with the iPhone: \(window.frame)")
    }

    /// Sideways Only: chosen while upright, Vela turns on its side at once,
    /// and stays sideways, upright or turned either way.
    func testSidewaysOnlyTurnsVelaSidewaysAndKeepsItThere() throws {
        try XCTSkipUnless(Self.isPhone, "iPhone only")
        launch(inSettings: true)
        waitUntil(isUpright, "upright to start: \(window.frame)")
        choose("Sideways Only")
        waitUntil(isSideways, "Sideways Only turns Vela on its side, with the iPhone upright: \(window.frame)")
        shot("sideways only, iPhone upright")
        keeps(isSideways, "Sideways Only, iPhone upright")
        // On either side, Vela may turn half round to stay the right way up
        // for the reader, but it's never upright.
        for side in [UIDeviceOrientation.landscapeRight, .landscapeLeft] {
            XCUIDevice.shared.orientation = side
            keeps(shape != .upright, "Sideways Only, iPhone on its side (\(side.rawValue))")
            waitUntil(isSideways, "settled sideways: \(window.frame)")
        }
        XCUIDevice.shared.orientation = .portrait
        keeps(isSideways, "Sideways Only, iPhone upright again")
    }

    /// The setting holds from launch: with Upright Only in settings.json,
    /// Vela opens upright on an iPhone held sideways, and stays so; with
    /// Sideways Only, sideways on one held upright.
    func testTheChoiceHoldsFromLaunch() throws {
        try XCTSkipUnless(Self.isPhone, "iPhone only")
        launch(held: .landscapeLeft, ["--set", "navigation.rotation=upright"])
        waitUntil(isUpright, "opened upright: \(window.frame)")
        keeps(isUpright, "Upright Only from launch, iPhone sideways")
        shot("launched upright only, iPhone sideways")
        app.terminate()

        launch(held: .portrait, ["--set", "navigation.rotation=sideways"])
        waitUntil(isSideways, "opened sideways: \(window.frame)")
        keeps(isSideways, "Sideways Only from launch, iPhone upright")
        XCUIDevice.shared.orientation = .landscapeRight
        keeps(shape != .upright, "Sideways Only, iPhone turned to its other side")
        waitUntil(isSideways, "settled sideways: \(window.frame)")
    }

    /// With the iPhone, as Vela always was: it turns with the iPhone, and
    /// never upside down.
    func testWithTheIPhoneTurnsWithIt() throws {
        try XCTSkipUnless(Self.isPhone, "iPhone only")
        launch()
        waitUntil(isUpright, "upright: \(window.frame)")
        XCUIDevice.shared.orientation = .landscapeLeft
        waitUntil(isSideways, "turned sideways with the iPhone: \(window.frame)")
        XCUIDevice.shared.orientation = .landscapeRight
        keeps(shape != .upright, "on its other side")
        waitUntil(isSideways, "settled on its other side: \(window.frame)")
        XCUIDevice.shared.orientation = .portrait
        waitUntil(isUpright, "upright again: \(window.frame)")
    }

    // MARK: iPad

    /// An iPad window can't lock its rotation: no Rotate row, and the
    /// setting changes nothing.
    func testIPadHasNoRotateRow() throws {
        try XCTSkipIf(Self.isPhone, "iPad only")
        launch(inSettings: true, ["--set", "navigation.rotation=upright"])
        XCTAssertTrue(app.buttons["Rail"].firstMatch.waitForExistence(timeout: 10), "iPhone and Narrow Windows' Sidebar row")
        XCTAssertFalse(rotateControl.exists, "no Rotate row on iPad")
        XCTAssertFalse(app.buttons["Upright Only"].exists)
        XCUIDevice.shared.orientation = .landscapeLeft
        waitUntil(isSideways, "an iPad turns whatever navigation.rotation says: \(window.frame)")
    }
}
