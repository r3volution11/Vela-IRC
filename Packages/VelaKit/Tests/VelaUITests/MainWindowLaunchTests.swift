// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

#if os(macOS)
import Testing
@testable import VelaUI

/// The main window at every launch (`MainWindowLaunch`). What macOS does at
/// login and with saved window state can't happen in a test run, so the
/// launches themselves are checked in a VM (the pull request for 2.0.1 has
/// the script); this is the decision.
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
}
#endif
