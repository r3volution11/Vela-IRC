// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Testing
import VelaCore
import VelaStore
@testable import VelaUI

/// The demo arguments the site's videos use (`website/scripts/videos.sh`).
@MainActor
struct DemoVideoArgumentTests {
    /// `--settings-section vela-dawn`: where `--settings-pane` opens, and
    /// `apply` steps over it.
    @Test func settingsSectionIsReadAndSteppedOver() {
        #expect(DemoArguments.settingsSection(from: ["Vela", "--demo", "--settings-pane", "appearance", "--settings-section", "vela-dawn"]) == "vela-dawn")
        #expect(DemoArguments.settingsSection(from: ["Vela", "--demo", "--settings-section"]) == nil)
        #expect(DemoArguments.settingsSection(from: ["Vela", "--demo"]) == nil)
        let settings = AppModel.demo().settings
        DemoArguments.apply(["Vela", "--demo", "--settings-section", "vela-dawn", "--theme", "Nord"], to: settings)
        #expect(settings[.appearanceTheme] == "Nord")
    }

    /// Each `--select` picks a buffer in turn: the last is open, and an
    /// earlier one is where its network's tabs open.
    @Test func everySelectPicksInTurn() throws {
        let app = AppModel.demo()
        DemoArguments.selectBuffer(from: ["Vela", "--demo", "--select", "Ergo Testnet/#ergo", "--select", "#vela"], in: app)
        let libera = try #require(app.sessions.first { $0.buffer(named: "#vela") != nil })
        let ergo = try #require(app.sessions.first { $0.displayName == "Ergo Testnet" })
        #expect(app.selectedBufferID == libera.buffer(named: "#vela")?.id)
        #expect(app.lastSelectedBuffer(in: ergo).name == "#ergo")
    }

    /// One `--select` still picks just that buffer.
    @Test func oneSelectPicksThatBuffer() throws {
        let app = AppModel.demo()
        DemoArguments.selectBuffer(from: ["Vela", "--demo", "--select", "OFTC/#debian"], in: app)
        let oftc = try #require(app.sessions.first { $0.displayName == "OFTC" })
        #expect(app.selectedBufferID == oftc.buffer(named: "#debian")?.id)
    }
}
