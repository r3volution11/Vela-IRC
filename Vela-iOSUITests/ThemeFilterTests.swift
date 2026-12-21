// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Vision
import XCTest

/// Settings → Appearance's theme filter (All, Dark, Light, High Contrast).
/// Beside "Theme" at its own width it was wider than every iPhone in
/// portrait: on a 375-point one (a 12 mini, an SE), most of High Contrast
/// ran off the screen's edge, and the title off the other. Each choice is
/// on the screen, its words whole, and a button VoiceOver names that says
/// when it's selected, at the standard and the largest text size.
///
/// And every other segmented row in Settings, read whole off the screen
/// the same way: under its title on an iPhone, the row's width was shared
/// equally among its choices, and a third of a 375-point one cut Message
/// Box's "Accent when typing" to "Accent when t…". Written for the
/// narrowest iPhones, and true on any:
///
///     xcodebuild test -project Vela.xcodeproj -scheme Vela-iOS \
///       -destination 'platform=iOS Simulator,name=iPhone SE (3rd generation)' \
///       -only-testing:Vela-iOSUITests/ThemeFilterTests
@MainActor
final class ThemeFilterTests: XCTestCase {
    private static let choices = ["All", "Dark", "Light", "High Contrast"]
    private static let largestText = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]

    func testEveryFilterIsOnTheScreenAndWhole() throws {
        try checkTheFilter(largestText: false)
    }

    func testEveryFilterIsOnTheScreenAndWholeAtTheLargestTextSize() throws {
        try checkTheFilter(largestText: true)
    }

    private func checkTheFilter(largestText: Bool) throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--demo", "--settings-pane", "appearance"] + (largestText ? Self.largestText : [])
        app.launch()
        let bar = app.navigationBars["Appearance"]
        XCTAssertTrue(bar.waitForExistence(timeout: 20), "Settings → Appearance")

        // The filter is the segmented control with High Contrast in it (the
        // message box's border has one too).
        let filter = app.segmentedControls.containing(NSPredicate(format: "label == 'High Contrast'")).firstMatch
        XCTAssertTrue(filter.waitForExistence(timeout: 10), "the theme filter")
        scrollIntoView(filter, below: bar, in: app)

        let window = app.windows.firstMatch.frame
        for choice in Self.choices {
            let button = filter.buttons[choice]
            XCTAssertTrue(button.exists, "\(choice), a button in the filter")
            XCTAssertGreaterThanOrEqual(button.frame.minX, window.minX, "\(choice) starts on the screen: \(button.frame) in \(window)")
            XCTAssertLessThanOrEqual(button.frame.maxX, window.maxX, "\(choice) ends on the screen: \(button.frame) in \(window)")
        }
        let title = app.staticTexts["Theme"]
        XCTAssertTrue(title.exists && title.frame.minX >= window.minX, "the section's title, on the screen")
        shot(largestText ? "filter, largest text" : "filter")

        // Whole, not cut short ("High Contr…"): read off the screen, as the
        // segments' labels are their titles whatever is drawn.
        let lines = try recognizedLines(in: filter.frame)
        let read = lines.joined(separator: " ")
        for choice in Self.choices {
            XCTAssertTrue(lines.contains { $0.contains(choice.replacingOccurrences(of: " ", with: "")) }, "\(choice) whole in the filter, which reads: \(read)")
        }
        XCTAssertFalse(read.contains("…") || read.contains("..."), "nothing cut short in the filter, which reads: \(read)")

        // Selectable, and saying so.
        XCTAssertTrue(filter.buttons["All"].isSelected, "All, selected as Appearance opens")
        filter.buttons["High Contrast"].tap()
        XCTAssertTrue(filter.buttons["High Contrast"].isSelected, "High Contrast, selected")
        XCTAssertFalse(filter.buttons["All"].isSelected, "All, no longer selected")
    }

    // MARK: Every segmented row

    func testEverySegmentedRowIsWhole() throws {
        try checkEverySegmentedRow(largestText: false)
    }

    func testEverySegmentedRowIsWholeAtTheLargestTextSize() throws {
        try checkEverySegmentedRow(largestText: true)
    }

    /// The panes with segmented rows on iPhone and iPad, each with choices
    /// that have to be among those read, so that a row that moves or goes is
    /// noticed. (Notifications' is the Mac's Dock, and Updates isn't in App
    /// Store builds.)
    private static let panes: [(id: String, title: String, expected: [String])] = [
        ("appearance", "Appearance", ["Accent when typing", "High Contrast"]),
        ("layout", "Layout", ["Rail and Channels", "Edge to Edge", "Hidden", "Title bar", "Always", "Header", "Show a line"]),
        ("messages", "Messages", ["24-hour", "Bottom", "Collapse", "Plus shades", "Jump to first unread"]),
        ("media", "Media", ["Thumbnail"]),
    ]

    private func checkEverySegmentedRow(largestText: Bool) throws {
        var problems: [String] = []
        for pane in Self.panes {
            let app = XCUIApplication()
            app.launchArguments = ["--demo", "--settings-pane", pane.id] + (largestText ? Self.largestText : [])
            app.launch()
            let bar = app.navigationBars[pane.title]
            XCTAssertTrue(bar.waitForExistence(timeout: 20), "Settings → \(pane.title)")
            let read = try readSegmentedRows(in: app, below: bar, pane: pane.title, problems: &problems)
            print("Segmented rows, \(pane.title)\(largestText ? ", largest text" : ""): read \(read.sorted())")
            for choice in pane.expected where !read.contains(choice) {
                problems.append("\(pane.title): no segmented row with \(choice) came into view to read")
            }
            app.terminate()
        }
        XCTAssertTrue(problems.isEmpty, problems.joined(separator: "\n"))
    }

    /// Scrolls the pane from its top to its end, a part of a screen at a
    /// time, and reads each segmented control the first time it's in full
    /// view: every choice a button on the screen, and its words whole where
    /// it's drawn. Opens Timestamps' other layouts on the way, whose rows are
    /// a little narrower. Returns the choices read.
    private func readSegmentedRows(in app: XCUIApplication, below bar: XCUIElement, pane: String, problems: inout [String]) throws -> Set<String> {
        let window = app.windows.firstMatch.frame
        let top = bar.frame.maxY + 4
        let bottom = window.maxY - 40
        var read = Set<String>()
        var checked = Set<String>()
        var openedOtherLayouts = false
        var lastPage: [CGRect] = []
        for _ in 0..<80 {
            let snapshot = try app.snapshot()
            let all = Self.descendants(of: snapshot)
            let page = all.filter { $0.elementType == .staticText }.map(\.frame)
            if page == lastPage { return read }
            lastPage = page

            for control in all where control.elementType == .segmentedControl {
                let frame = control.frame
                let buttons = Self.descendants(of: control).filter { $0.elementType == .button }
                let labels = buttons.map(\.label)
                let key = labels.joined(separator: "|") + " at \(Int(frame.minX)), \(Int(frame.width))"
                guard !labels.isEmpty, !checked.contains(key), frame.minY >= top, frame.maxY <= bottom else { continue }
                checked.insert(key)
                var wrong: [String] = []
                for button in buttons where button.frame.minX < window.minX || button.frame.maxX > window.maxX {
                    wrong.append("\(button.label) runs off the screen (\(button.frame))")
                }
                let drawn = try recognizedLines(in: frame).joined(separator: " ")
                for label in labels where !Self.letters(drawn).contains(Self.letters(label)) {
                    wrong.append("\(label) isn't whole")
                }
                if drawn.contains("…") || drawn.contains("...") { wrong.append("something is cut short") }
                if wrong.isEmpty {
                    read.formUnion(labels)
                } else {
                    problems.append("\(pane): \(labels.joined(separator: ", ")), which reads \"\(drawn)\": \(wrong.joined(separator: "; "))")
                    shot("\(pane), \(labels.joined(separator: ", "))")
                }
            }

            let showOthers = app.buttons["Show other layouts' timestamp positions"]
            if !openedOtherLayouts, showOthers.exists, showOthers.frame.minY >= top, showOthers.frame.maxY <= bottom {
                showOthers.tap()
                openedOtherLayouts = true
                lastPage = []
                continue
            }
            // Up by a little over half a screen, in which every control is
            // in full view at least once, with no fling.
            let start = app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.85))
            let end = app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3))
            start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.3)
        }
        XCTFail("\(pane) never came to its end")
        return read
    }

    private static func descendants(of node: XCUIElementSnapshot) -> [XCUIElementSnapshot] {
        node.children.flatMap { [$0] + descendants(of: $0) }
    }

    /// Just the letters and digits, lowercased: what text recognition reads
    /// the same whatever it makes of spaces and hyphens.
    private static func letters(_ text: String) -> String {
        String(text.lowercased().unicodeScalars.filter(CharacterSet.alphanumerics.contains).map(Character.init))
    }

    /// Drags the page up, a part of a screen at a time with no fling, until
    /// `element` is in full view under the navigation bar.
    private func scrollIntoView(_ element: XCUIElement, below bar: XCUIElement, in app: XCUIApplication) {
        let window = app.windows.firstMatch
        for _ in 0..<12 {
            let frame = element.frame
            if frame.minY >= bar.frame.maxY + 8, frame.maxY <= window.frame.maxY - 120 { return }
            let start = window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.75))
            let end = window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: frame.minY < bar.frame.maxY ? 0.95 : 0.45))
            start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.3)
        }
        XCTFail("the theme filter never came into view: \(element.frame)")
    }

    /// The lines of text on the screen in `frame`, spaces taken out.
    private func recognizedLines(in frame: CGRect) throws -> [String] {
        let image = XCUIScreen.main.screenshot().image
        let scale = image.scale
        let pixels = CGRect(x: frame.minX * scale, y: frame.minY * scale, width: frame.width * scale, height: frame.height * scale)
        let crop = try XCTUnwrap(image.cgImage?.cropping(to: pixels.integral), "the screen in \(frame)")
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = false
        try VNImageRequestHandler(cgImage: crop).perform([request])
        return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string.replacingOccurrences(of: " ", with: "") }
    }

    private func shot(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
