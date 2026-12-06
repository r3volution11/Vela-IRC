// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Testing
import VelaCore
import VelaStore
@testable import VelaUI

/// The compact layout's demo argument (iPhone, narrow iPad windows).
@MainActor
struct CompactLayoutTests {
    @Test func panelArgumentOpensThatPanel() {
        #expect(DemoArguments.compactPanel(from: ["Vela", "--demo", "--panel", "sidebar"]) == .sidebar)
        #expect(DemoArguments.compactPanel(from: ["Vela", "--demo", "--panel", "members"]) == .members)
        #expect(DemoArguments.compactPanel(from: ["Vela", "--demo", "--panel", "nope"]) == nil)
        #expect(DemoArguments.compactPanel(from: ["Vela", "--demo", "--panel"]) == nil)
        #expect(DemoArguments.compactPanel(from: ["Vela", "--demo"]) == nil)
    }

    /// `apply` steps over the panel's name rather than reading it as an
    /// argument of its own.
    @Test func applySkipsThePanelName() {
        let settings = AppModel.demo().settings
        DemoArguments.apply(["Vela", "--demo", "--panel", "sidebar", "--theme", "Nord"], to: settings)
        #expect(settings[.appearanceTheme] == "Nord")
    }
}
