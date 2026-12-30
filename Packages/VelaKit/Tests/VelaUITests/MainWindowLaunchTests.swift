// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

#if os(macOS)
import AppKit
import Testing
@testable import VelaUI

/// The main window at every launch (`MainWindowLaunch`). What macOS does at
/// login and with saved window state can't happen in a test run, so the
/// launches themselves are checked in a VM (the pull requests for 2.0.1 and
/// #243 have the steps); this is the decision, and the delegate's steps it
/// takes.
@MainActor
@Suite("Main window at launch")
struct MainWindowLaunchTests {
    @Test func asksForTheWindowOnlyWhenItHasntAppeared() {
        var asked = 0
        #expect(MainWindowLaunch.openIfNeeded(hasAppeared: false) { asked += 1 })
        #expect(asked == 1)
        #expect(!MainWindowLaunch.openIfNeeded(hasAppeared: true) { asked += 1 })
        #expect(asked == 1)
    }

    @Test func swiftUIGetsAMomentToPresentItFirst() {
        #expect(MainWindowLaunch.grace >= .milliseconds(500))
        #expect(MainWindowLaunch.grace <= .seconds(2))
    }

    /// The window comes from the app delegate's reopen and untitled-window
    /// steps, as after a click on the Dock icon, with no Apple event (whose
    /// handling asks to bring Vela forward).
    @Test func opensTheWindowThroughTheDelegate() {
        let delegate = StandInDelegate()
        #expect(MainWindowLaunch.openWindow(app: NSApplication.shared, delegate: delegate))
        #expect(delegate.steps == ["reopen, no visible windows", "should open untitled", "open untitled"])
    }

    @Test func aDelegateThatTurnsTheReopenDownGetsNoWindow() {
        let delegate = StandInDelegate()
        delegate.handlesReopen = false
        #expect(!MainWindowLaunch.openWindow(app: NSApplication.shared, delegate: delegate))
        #expect(delegate.steps == ["reopen, no visible windows"])
    }

    @Test func noAppNoWindow() {
        let delegate = StandInDelegate()
        #expect(!MainWindowLaunch.openWindow(app: nil, delegate: delegate))
        #expect(delegate.steps.isEmpty)
    }
}

/// Records which of the delegate's window steps were taken.
@MainActor
private final class StandInDelegate: NSObject, NSApplicationDelegate {
    var steps: [String] = []
    var handlesReopen = true

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        steps.append("reopen, \(flag ? "visible windows" : "no visible windows")")
        return handlesReopen
    }

    func applicationShouldOpenUntitledFile(_ sender: NSApplication) -> Bool {
        steps.append("should open untitled")
        return true
    }

    func applicationOpenUntitledFile(_ sender: NSApplication) -> Bool {
        steps.append("open untitled")
        return true
    }
}
#endif
