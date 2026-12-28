// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Vision
import XCTest

/// Settings → Messages' font pickers at the larger text sizes (#69). On a
/// 375-point iPhone (a 12 mini, an SE), the Monospace font's "SF Mono
/// (System)" broke onto a second line at XXXL and AX1, which the picker cut
/// off at its bottom, and at AX XXXL the Font's "System" broke into "Sys"
/// and "tem" while the Monospace font showed one letter. Each choice is on
/// the screen and reads whole, with the title and choice VoiceOver had
/// before. At AX XXXL another font can be chosen. Written for the narrowest
/// iPhones, and true on any:
///
///     xcodebuild test -project Vela.xcodeproj -scheme Vela-iOS \
///       -destination 'platform=iOS Simulator,name=iPhone SE (3rd generation)' \
///       -only-testing:Vela-iOSUITests/FontPickerTests
@MainActor
final class FontPickerTests: XCTestCase {
    private static let pickers = [(title: "Chat font", choice: "System"), (title: "Monospace font", choice: "SF Mono (System)")]

    override func setUp() async throws {
        continueAfterFailure = false
    }

    func testThePickersReadWholeAtXXXL() throws {
        try checkThePickers(at: "UICTContentSizeCategoryXXXL")
    }

    func testThePickersReadWholeAtAX1() throws {
        try checkThePickers(at: "UICTContentSizeCategoryAccessibilityM")
    }

    func testThePickersReadWholeAtTheLargestTextSize() throws {
        let app = try checkThePickers(at: "UICTContentSizeCategoryAccessibilityXXXL")

        // Where "SF Mono (System)" takes two lines, it's still a menu of
        // the fonts, and a choice in it is the setting.
        element("Monospace font", in: app).tap()
        let menlo = app.buttons["Menlo"].firstMatch
        XCTAssertTrue(menlo.waitForExistence(timeout: 10), "Menlo, in the Monospace font's menu")
        shot("the Monospace font's menu, largest text")
        menlo.tap()
        let chosen = app.buttons["Monospace font, Menlo"].firstMatch
        XCTAssertTrue(chosen.waitForExistence(timeout: 10), "Menlo, chosen")
    }

    @discardableResult
    private func checkThePickers(at size: String) throws -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["--demo", "--settings-pane", "messages", "-UIPreferredContentSizeCategoryName", size]
        app.launch()
        let bar = app.navigationBars["Messages"]
        XCTAssertTrue(bar.waitForExistence(timeout: 20), "Settings → Messages")
        let window = app.windows.firstMatch.frame
        var problems: [String] = []
        for (title, choice) in Self.pickers {
            let picker = element(title, in: app)
            XCTAssertTrue(picker.waitForExistence(timeout: 10), title)
            scrollIntoView(picker, below: bar, in: app)
            // What VoiceOver says, as iOS's picker has it: the title and the
            // choice, in one label.
            XCTAssertEqual(picker.label, "\(title), \(choice)", "\(title)'s name for VoiceOver")
            let frame = picker.frame
            if frame.minX < window.minX || frame.maxX > window.maxX {
                problems.append("\(title) runs off the screen: \(frame) in \(window)")
            }
            // Whole where it's drawn, read off the screen: every word of the
            // choice, each line whole words of it ("Sys-" over "tem" isn't),
            // nothing cut short.
            let lines = try recognizedLines(in: frame.insetBy(dx: -4, dy: 0).intersection(window))
            let words = Set(choice.split(separator: " ").map { Self.letters(String($0)) })
            let read = lines.joined(separator: " / ")
            print("\(title) at \(size): \(frame), reads \(read)")
            if Self.letters(lines.joined()) != Self.letters(choice) {
                problems.append("\(title) isn't whole: it reads \"\(read)\"")
            } else if lines.contains(where: { line in
                // (The chevrons can read as "~" or "<>": no letters.)
                !line.split(separator: " ").map { Self.letters(String($0)) }.allSatisfy { $0.isEmpty || words.contains($0) }
            }) {
                problems.append("\(title) breaks inside a word: \"\(read)\"")
            }
            if read.contains("…") || read.contains("...") {
                problems.append("\(title) is cut short: \"\(read)\"")
            }
        }
        shot("the font pickers at \(size)")
        XCTAssertTrue(problems.isEmpty, problems.joined(separator: "\n"))
        return app
    }

    /// The picker VoiceOver calls `title` (and its choice).
    private func element(_ title: String, in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "\(title), ")).firstMatch
    }

    /// Drags the page up, a part of a screen at a time with no fling, until
    /// `element` is in full view under the navigation bar.
    private func scrollIntoView(_ element: XCUIElement, below bar: XCUIElement, in app: XCUIApplication) {
        let window = app.windows.firstMatch
        for _ in 0..<40 {
            let frame = element.frame
            if element.isHittable, frame.minY >= bar.frame.maxY + 8, frame.maxY <= window.frame.maxY - 60 { return }
            let start = window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.75))
            let end = window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: frame.minY < bar.frame.maxY ? 0.95 : 0.4))
            start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.3)
        }
        XCTFail("\(element.label) never came into view: \(element.frame)")
    }

    /// Just the letters and digits, lowercased: what text recognition reads
    /// the same whatever it makes of spaces and brackets.
    private static func letters(_ text: String) -> String {
        String(text.lowercased().unicodeScalars.filter(CharacterSet.alphanumerics.contains).map(Character.init))
    }

    /// The lines of text on the screen in `frame`.
    private func recognizedLines(in frame: CGRect) throws -> [String] {
        let image = XCUIScreen.main.screenshot().image
        let scale = image.scale
        let pixels = CGRect(x: frame.minX * scale, y: frame.minY * scale, width: frame.width * scale, height: frame.height * scale)
        let crop = try XCTUnwrap(image.cgImage?.cropping(to: pixels.integral), "the screen in \(frame)")
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = false
        try VNImageRequestHandler(cgImage: crop).perform([request])
        return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }
    }

    private func shot(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
