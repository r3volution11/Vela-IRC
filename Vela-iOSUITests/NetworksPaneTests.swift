// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import XCTest

/// Settings → Networks on iPhone and iPad.
@MainActor
final class NetworksPaneTests: XCTestCase {
    /// Selecting a network adds Connect or Disconnect under the list; the
    /// page must still fit the screen (it grew past it, which looked like
    /// zooming in). Double-tapping opens the editor.
    func testSelectingANetworkKeepsThePageOnScreen() {
        let app = launchNetworksPane()

        // The row itself: on iPad, the sidebar beside Settings names the
        // network too.
        let row = networkRow("Libera.Chat", in: app)
        XCTAssertTrue(row.waitForExistence(timeout: 20), "the Libera.Chat row")
        let window = app.windows.firstMatch.frame
        row.tap()
        let disconnect = app.buttons["Disconnect"]
        XCTAssertTrue(disconnect.waitForExistence(timeout: 5), "Disconnect for the selected network")
        for element in [row, disconnect, app.buttons["Add Network…"]] {
            XCTAssertGreaterThanOrEqual(element.frame.minX, window.minX, "\(element) starts on screen")
            XCTAssertLessThanOrEqual(element.frame.maxX, window.maxX, "\(element) ends on screen")
        }

        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = "selected"
        shot.lifetime = .keepAlways
        add(shot)

        row.doubleTap()
        XCTAssertTrue(app.staticTexts["Edit “Libera.Chat”"].waitForExistence(timeout: 5), "the network editor")
    }

    /// Settings → Networks. (With a network's menu open, XCTest waits up to
    /// a minute for the app to settle before each step, which it never
    /// quite does in the Simulator: the menu tests take two minutes.)
    private func launchNetworksPane() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["--demo", "--settings-pane", "networks"]
        app.launch()
        return app
    }

    /// A network's row in the list, by its name ("OFTC, Disconnected").
    private func networkRow(_ name: String, in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "\(name), ")).firstMatch
    }

    private func shot(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    /// Touch and hold a network, then drag it: the list changes order in
    /// place, as iOS lists do (no sheet of its own any more), and the
    /// network stays where it was let go.
    func testDraggingANetworkMovesItInPlace() {
        let app = launchNetworksPane()

        let libera = networkRow("Libera.Chat", in: app)
        let ergo = networkRow("Ergo Testnet", in: app)
        XCTAssertTrue(libera.waitForExistence(timeout: 20), "the Libera.Chat row")
        XCTAssertTrue(ergo.exists, "the Ergo Testnet row")
        XCTAssertLessThan(libera.frame.minY, ergo.frame.minY, "Libera.Chat first, as the demo has it")
        XCTAssertFalse(app.buttons["Change Order…"].exists, "no Change Order… any more")

        // Ergo, held, then dragged above the middle of Libera.Chat's row.
        let start = ergo.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5))
        let target = libera.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.1))
        start.press(forDuration: 1.0, thenDragTo: target, withVelocity: .slow, thenHoldForDuration: 0.5)
        shot("dropped")

        XCTAssertTrue(ergo.waitForExistence(timeout: 5))
        let deadline = Date().addingTimeInterval(5)
        while ergo.frame.minY > libera.frame.minY, Date() < deadline {
            RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        }
        XCTAssertLessThan(ergo.frame.minY, libera.frame.minY, "Ergo Testnet first now")
        XCTAssertFalse(app.buttons["Edit Network…"].exists, "dragging closed the menu")
    }

    /// Touch and hold a network: its menu, Edit Network… first, which opens
    /// the editor the Edit… button does; then Connect or Disconnect, Move
    /// Network Up and Down, and Remove Network….
    func testTouchAndHoldShowsTheNetworksMenu() {
        let app = launchNetworksPane()

        let oftc = networkRow("OFTC", in: app)
        XCTAssertTrue(oftc.waitForExistence(timeout: 20), "the OFTC row")
        oftc.press(forDuration: 1.2)
        let edit = app.buttons["Edit Network…"]
        XCTAssertTrue(edit.waitForExistence(timeout: 5), "Edit Network… in the menu")
        for item in ["Move Network Up", "Move Network Down", "Remove Network…"] {
            XCTAssertTrue(app.buttons[item].exists, "\(item) in the menu")
        }
        XCTAssertTrue(app.buttons["Connect"].exists || app.buttons["Disconnect"].exists, "Connect or Disconnect")
        // Edit Network… comes first.
        for item in ["Move Network Up", "Remove Network…"] {
            XCTAssertLessThan(edit.frame.minY, app.buttons[item].frame.minY, "Edit Network… above \(item)")
        }
        shot("menu")

        edit.tap()
        XCTAssertTrue(app.staticTexts["Edit “OFTC”"].waitForExistence(timeout: 5), "the network editor")
    }

    /// Move Network Up in the menu moves it one place, as VoiceOver's Move
    /// Up does.
    func testMoveNetworkUpFromTheMenu() {
        let app = launchNetworksPane()

        let libera = networkRow("Libera.Chat", in: app)
        let oftc = networkRow("OFTC", in: app)
        XCTAssertTrue(oftc.waitForExistence(timeout: 20), "the OFTC row")
        XCTAssertLessThan(libera.frame.minY, oftc.frame.minY)
        oftc.press(forDuration: 1.2)
        let up = app.buttons["Move Network Up"]
        XCTAssertTrue(up.waitForExistence(timeout: 5), "Move Network Up")
        up.tap()
        let deadline = Date().addingTimeInterval(5)
        while oftc.frame.minY > libera.frame.minY, Date() < deadline {
            RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        }
        XCTAssertLessThan(oftc.frame.minY, libera.frame.minY, "OFTC first now")
    }
}
