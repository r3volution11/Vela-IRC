// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import XCTest

/// Stills and clips of the step-back prototype (`--stepback a|b|c`), for
/// Doug C. Hardester to pick a look. Only with `VELA_STEPBACK_OUT` set
/// (`TEST_RUNNER_VELA_STEPBACK_OUT` in xcodebuild's environment):
///
/// - `VELA_STEPBACK_LOOKS`: "a,b,c" by default.
/// - `VELA_STEPBACK_THEMES`: "Vela Night,Vela Day" by default.
/// - `VELA_STEPBACK_SIZE`: "ax" for the largest text size, else the default.
/// - `VELA_STEPBACK_NARROW`: a window this many points wide (Windowed Apps,
///   by its corner); full size without it.
/// - `VELA_STEPBACK_PREFIX`: the start of each file's name.
/// - `VELA_STEPBACK_EXTRA`: more launch arguments, split on "|".
/// - `VELA_VIDEO_MARKERS`: a clip of each look, paced for a person, with
///   markers for the script that records the screen.
@MainActor
final class StepBackPrototypeTests: XCTestCase {
    private var app: XCUIApplication!
    private let environment = ProcessInfo.processInfo.environment
    private var out: URL!

    override func setUp() async throws {
        let path = environment["VELA_STEPBACK_OUT"]
        try XCTSkipUnless(path != nil, "Only for the step-back prototype's shots")
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "iPad only")
        out = URL(fileURLWithPath: path!)
        continueAfterFailure = false
    }

    private var looks: [String] { (environment["VELA_STEPBACK_LOOKS"] ?? "a,b,c").split(separator: ",").map(String.init) }
    private var themes: [String] { (environment["VELA_STEPBACK_THEMES"] ?? "Vela Night,Vela Day").split(separator: ",").map(String.init) }
    private var prefix: String { environment["VELA_STEPBACK_PREFIX"] ?? "ipad" }

    private func launch(look: String, theme: String) {
        app?.terminate()
        let app = XCUIApplication()
        var arguments = ["--demo", "--stepback", look, "--set", "appearance.theme=\(theme)"]
        if environment["VELA_STEPBACK_SIZE"] == "ax" {
            arguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        }
        if let extra = environment["VELA_STEPBACK_EXTRA"], !extra.isEmpty {
            arguments += extra.split(separator: "|").map(String.init)
        }
        app.launchArguments = arguments
        app.launch()
        self.app = app
        XCTAssertTrue(app.textViews["composer"].waitForExistence(timeout: 30), "the message box")
        narrowIfAsked()
    }

    /// Drags the window's corner in until it's about as wide as asked, or
    /// without a width, out until it fills the screen.
    private func narrowIfAsked() {
        let window = app.windows.firstMatch
        guard let wanted = environment["VELA_STEPBACK_NARROW"].flatMap(Double.init) else {
            let screen = XCUIApplication(bundleIdentifier: "com.apple.springboard").frame.width
            for _ in 0..<3 where window.frame.width < screen - 1 {
                let frame = window.frame
                let origin = app.coordinate(withNormalizedOffset: .zero)
                origin.withOffset(CGVector(dx: frame.maxX - 12, dy: frame.maxY - 12))
                    .press(forDuration: 0.8, thenDragTo: origin.withOffset(CGVector(dx: screen - 2, dy: frame.maxY - 12)))
                waitForStill()
                print("stepback: window \(frame) -> \(window.frame), to the screen's \(screen)")
            }
            XCTAssertGreaterThanOrEqual(window.frame.width, screen - 1, "the window fills the screen")
            return
        }
        // The corner's grip sits a little in from the window's corner. A
        // window filling the screen shrinks about its middle as its corner
        // is dragged in, by twice the drag, and a smaller one dragged out
        // fills the screen again: so one drag from the full size, measured,
        // and another try from the full size if it missed.
        let inset = 12.0
        let full = window.frame.width
        var extra = 13.0
        for _ in 0..<6 where abs(window.frame.width - wanted) > 16 {
            let frame = window.frame
            let origin = app.coordinate(withNormalizedOffset: .zero)
            let corner = origin.withOffset(CGVector(dx: frame.maxX - inset, dy: frame.maxY - inset))
            let isFull = frame.width >= full - 1
            let drag = isFull ? (frame.width + extra - wanted) / 2 : -60
            corner.press(forDuration: 0.8, thenDragTo: origin.withOffset(CGVector(dx: frame.maxX - inset - drag, dy: frame.maxY - inset)))
            waitForStill()
            if isFull, window.frame.width < full - 1 { extra = window.frame.width - frame.width + 2 * drag }
            print("stepback: window \(frame) -> \(window.frame), drag \(drag)")
        }
        XCTAssertLessThan(abs(window.frame.width - wanted), 40, "a window \(wanted) points wide, not \(window.frame.width)")
    }

    private func element(_ label: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", label)).firstMatch
    }

    private var memberListButton: XCUIElement { element("Member List") }
    private var showSidebar: XCUIElement { element("Show Sidebar") }
    private var memberListDivider: XCUIElement { element("Member list width") }

    /// Waits until the window's elements stop moving: an animation done.
    private func waitForStill(timeout: TimeInterval = 5) {
        var last = ""
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            RunLoop.current.run(until: Date().addingTimeInterval(0.25))
            let now = [memberListButton, showSidebar, memberListDivider, app.textViews["composer"]]
                .map { $0.exists ? "\($0.frame)" : "-" }.joined(separator: " ")
            if now == last { return }
            last = now
        }
    }

    private func save(_ name: String) {
        waitForStill()
        let base = out.appendingPathComponent(name)
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: base.appendingPathExtension("png"))
        try? app.debugDescription.write(to: base.appendingPathExtension("txt"), atomically: true, encoding: .utf8)
    }

    private func slug(_ theme: String) -> String {
        theme.lowercased().replacingOccurrences(of: "vela ", with: "")
    }

    /// For each look and theme: the start, the member list opened (the
    /// sidebar steps back), and the strip tapped (the sidebar forward, the
    /// list put away).
    func testStills() throws {
        try XCTSkipIf(environment["VELA_VIDEO_MARKERS"] != nil, "clips run testClips")
        for look in looks {
            for theme in themes {
                launch(look: look, theme: theme)
                let name = "\(prefix)-\(look)-\(slug(theme))"
                XCTAssertTrue(memberListButton.waitForExistence(timeout: 10))
                XCTAssertFalse(memberListDivider.exists, "the member list starts hidden where there's no room")
                save("\(name)-0-start")
                memberListButton.tap()
                XCTAssertTrue(memberListDivider.waitForExistence(timeout: 5), "the member list, shown")
                XCTAssertTrue(showSidebar.waitForExistence(timeout: 5), "the strip's way back")
                save("\(name)-1-open")
                showSidebar.tap()
                XCTAssertTrue(memberListDivider.waitForNonExistence(timeout: 5), "the member list, put away")
                XCTAssertFalse(showSidebar.exists, "the sidebar, forward")
                save("\(name)-2-after")
            }
        }
    }

    // MARK: Clips

    private func mark(_ line: String) {
        guard let path = environment["VELA_VIDEO_MARKERS"], let file = FileHandle(forWritingAtPath: path) else { return }
        file.seekToEndOfFile()
        file.write(Data("\(line)\n".utf8))
        try? file.close()
    }

    private func pause(_ seconds: TimeInterval) {
        RunLoop.current.run(until: Date().addingTimeInterval(seconds))
    }

    /// Each look in real time: the member list opened, so the sidebar steps
    /// back, then the strip tapped.
    func testClips() throws {
        guard let markers = environment["VELA_VIDEO_MARKERS"] else { throw XCTSkip("clips only") }
        for look in looks {
            let theme = themes[0]
            launch(look: look, theme: theme)
            XCTAssertTrue(memberListButton.waitForExistence(timeout: 10))
            waitForStill()
            let name = "\(prefix)-\(look)-\(slug(theme))"
            let frame = app.windows.firstMatch.frame
            mark("\(name) ready \(frame.minX) \(frame.minY) \(frame.width) \(frame.height)")
            let deadline = Date().addingTimeInterval(30)
            while !FileManager.default.fileExists(atPath: "\(markers).go-\(name)"), Date() < deadline { pause(0.1) }
            pause(1.2)
            memberListButton.tap()
            XCTAssertTrue(showSidebar.waitForExistence(timeout: 5))
            pause(2.0)
            showSidebar.tap()
            XCTAssertTrue(memberListDivider.waitForNonExistence(timeout: 5))
            pause(1.8)
            mark("\(name) end")
            let stopped = Date().addingTimeInterval(30)
            while !FileManager.default.fileExists(atPath: "\(markers).done-\(name)"), Date() < stopped { pause(0.1) }
        }
    }
}
