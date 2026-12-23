// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing
@testable import VelaCore
import VelaStore
@testable import VelaUI

/// `--demo-busy`, as `DemoArguments` reads it: a flag with no value.
@MainActor
@Suite("--demo-busy")
struct DemoBusyArgumentTests {
    @Test func readsTheFlag() {
        #expect(DemoArguments.isBusy(["Vela", "--demo", "--demo-busy"]))
        #expect(!DemoArguments.isBusy(["Vela", "--demo"]))
        #expect(!DemoArguments.isBusy(["Vela", "--demo", "--demo-clock", "9:41"]))
    }

    /// It takes no value, so the argument after it is read as its own:
    /// `--demo-busy --layout tabsOnTop` still puts the tabs on top.
    @Test func applyReadsTheArgumentAfterIt() {
        let settings = AppModel.demo(busy: true).settings
        DemoArguments.apply(["Vela", "--demo", "--demo-busy", "--layout", "tabsOnTop", "--demo-busy", "--theme", "Nord"], to: settings)
        #expect(settings[.navigationStyle] == .tabs)
        #expect(settings[.tabsPlacement] == .top)
        #expect(settings[.appearanceTheme] == "Nord")
    }
}
