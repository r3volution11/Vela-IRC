// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import XCTest

/// A video file's own full screen on iPhone and iPad (#250). AVKit presents
/// it over the window's content, which SwiftUI reports as the content going
/// away, and Vela took that for the window closing: the player closed as it
/// filled the screen, and its thumbnail came back. Now it plays full screen,
/// and AVKit's Close puts it back in its line, still open.
///
/// It plays the demo's own clip in #vela (`rail-narrow.mp4`, bundled with
/// the app), so it needs no network.
@MainActor
final class VideoFullScreenTests: XCTestCase {
    func testAVideoFilePlaysFullScreenAndComesBackToItsLine() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--demo", "--window-sizes", "off", "--select", "#vela"]
        app.launch()
        let thumbnail = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Play video: rail-narrow'")).firstMatch
        XCTAssertTrue(thumbnail.waitForExistence(timeout: 30), "the clip's thumbnail")
        // Up the conversation to wren's clip, clear of the title bar and
        // the message box.
        let window = app.windows.firstMatch
        let middle = window.frame.insetBy(dx: 0, dy: window.frame.height * 0.2)
        func inMiddle(_ element: XCUIElement) -> Bool {
            element.exists && middle.contains(CGPoint(x: element.frame.midX, y: element.frame.midY))
        }
        for _ in 0..<12 where !inMiddle(thumbnail) {
            let swipe = thumbnail.frame.midY < middle.minY ? CGVector(dx: 0, dy: 0.25) : CGVector(dx: 0, dy: -0.25)
            window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
                .press(forDuration: 0.05, thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5 + swipe.dy)))
        }
        XCTAssertTrue(inMiddle(thumbnail), "the clip in view")

        thumbnail.tap()
        let expand = app.buttons["Expand video"]
        XCTAssertTrue(expand.waitForExistence(timeout: 15), "the clip playing in its line")
        let player = expand.frame.union(app.buttons["Close player"].frame)

        // AVKit's controls, with a tap on the video below Vela's buttons.
        let fullScreen = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'full screen'")).firstMatch
        if !fullScreen.waitForExistence(timeout: 1) {
            window.coordinate(withNormalizedOffset: .zero)
                .withOffset(CGVector(dx: player.midX - 80, dy: player.maxY + 50))
                .tap()
        }
        XCTAssertTrue(fullScreen.waitForExistence(timeout: 5), "AVKit's full screen button")
        fullScreen.tap()

        // Full screen: AVKit's own controls, and the clip still open. A tap
        // near the top shows the controls (one in the middle can land on
        // AVKit's play button).
        let close = app.buttons["Close"]
        if !close.waitForExistence(timeout: 2) {
            window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.15)).tap()
        }
        XCTAssertTrue(close.waitForExistence(timeout: 5), "AVKit's full screen, with its Close button")
        XCTAssertFalse(thumbnail.exists, "the player wasn't closed as it filled the screen")
        XCTAssertTrue(app.buttons["Pause"].exists, "the clip playing full screen")

        close.tap()
        XCTAssertTrue(expand.waitForExistence(timeout: 10), "back in its line, still open")
        XCTAssertTrue(app.buttons["Close player"].exists, "Vela's own buttons over it again")
        XCTAssertFalse(thumbnail.exists, "not its thumbnail")
        XCTAssertEqual(app.state, .runningForeground)
    }
}
