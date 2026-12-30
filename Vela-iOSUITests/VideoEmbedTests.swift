// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import XCTest

/// Videos on iPhone play in the conversation: a YouTube player stays in
/// its message rather than jumping to full screen, and a video file gets
/// the system's controls.
///
/// They need the network: each posts its own link, a YouTube video and a
/// short clip from MDN's examples (the demo's own videos are files bundled
/// with the app, `DemoMedia`).
@MainActor
final class VideoEmbedTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() async throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--demo"]
        app.launch()
        self.app = app
        XCTAssertTrue(app.textViews["composer"].waitForExistence(timeout: 20), "the message box")
    }

    /// Posts a link in #vela, then goes back to the newest message.
    private func post(_ link: String) {
        let composer = app.textViews["composer"]
        composer.tap()
        composer.typeText("\(link)\n")
        let window = app.windows.firstMatch
        // The keyboard away, and back to the newest message.
        window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.2))
            .press(forDuration: 0.05, thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.97)))
        let jump = app.buttons["Jump to Present"]
        if jump.waitForExistence(timeout: 2) { jump.tap() }
    }

    func testYouTubePlaysInTheConversation() {
        post("https://www.youtube.com/watch?v=aqz-KE-bpKQ")
        let play = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Play video' AND label CONTAINS 'YouTube'")).firstMatch
        XCTAssertTrue(play.waitForExistence(timeout: 20), "the YouTube embed")
        play.tap()
        // Still in the message, with Vela's own buttons over it.
        XCTAssertTrue(app.buttons["Close player"].waitForExistence(timeout: 10), "playing inline")
        sleep(3)
        XCTAssertTrue(app.buttons["Close player"].isHittable, "not covered by a full-screen player")
        XCTAssertTrue(app.textViews["composer"].isHittable, "the conversation still there")
    }

    func testAVideoFileHasTheSystemControls() {
        post("https://interactive-examples.mdn.mozilla.net/media/cc0-videos/flower.mp4")
        let window = app.windows.firstMatch
        let play = app.buttons["Play video: flower.mp4"]
        XCTAssertTrue(play.waitForExistence(timeout: 20), "the file's embed")
        let frame = play.frame
        play.tap()
        sleep(2)
        window.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: frame.midX, dy: frame.midY)).tap()
        let skip = app.buttons["Go Forward 10 Seconds"]
        XCTAssertTrue(skip.waitForExistence(timeout: 5), "AVKit's controls")
    }
}
