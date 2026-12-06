// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import XCTest

/// KLIPY's logos on iPhone and iPad, which can't read KLIPY's SVG files:
/// "Powered by KLIPY" under the picker's GIFs, and the watermark on a sent
/// GIF, both drawn from the PNGs beside the SVGs. Needs the network and a
/// KLIPY key (Config/Secrets.xcconfig); skipped without results.
@MainActor
final class GIFAttributionTests: XCTestCase {
    func testThePickerAndASentGIFShowKLIPYsLogos() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--demo"]
        app.launch()

        let button = app.buttons["Emoji and GIFs"]
        XCTAssertTrue(button.waitForExistence(timeout: 20), "the picker button")
        button.tap()
        let gifsTab = app.buttons["GIFs tab"]
        XCTAssertTrue(gifsTab.waitForExistence(timeout: 10), "the GIFs tab")
        gifsTab.tap()

        // KLIPY's trending GIFs, its logo under them (text instead when the
        // logo can't be drawn, which is what this checks against).
        let logo = app.images["Powered by KLIPY"]
        let text = app.staticTexts["Powered by KLIPY"]
        guard logo.waitForExistence(timeout: 30) || text.exists else {
            throw XCTSkip("No GIFs from KLIPY (no network or no key)")
        }
        XCTAssertTrue(logo.exists, "KLIPY's logo, not text")
        XCTAssertFalse(text.exists, "the logo, not its text")
        XCTAssertGreaterThan(logo.frame.width, logo.frame.height * 4, "the whole logo, about 6 times as wide as it's tall")
        // The GIFs are the picture-sized buttons above the logo.
        let tabs = gifsTab.frame
        let gifs = app.popovers.firstMatch.buttons.allElementsBoundByIndex.filter {
            $0.frame.width > 50 && $0.frame.height > 50 && $0.frame.minY > tabs.maxY && $0.frame.maxY < logo.frame.minY
        }
        let firstGIF = try XCTUnwrap(gifs.first, "a GIF in the picker")
        attach("picker")

        // Sent, the GIF shows KLIPY's watermark in its corner (VoiceOver
        // skips it, so the picture is the check).
        firstGIF.tap()
        let send = app.buttons["Send message"]
        XCTAssertTrue(send.waitForExistence(timeout: 10), "the send button")
        send.tap()
        sleep(4)
        attach("sent")
    }

    private func attach(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
