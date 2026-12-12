// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import SwiftUI
import Testing
@testable import VelaCore
import VelaStore
import VelaTheme
@testable import VelaUI

/// Find Your People's looks still being chosen, picked by demo arguments,
/// how the setup guide starts in demo mode, and the demo's typed search.
@MainActor
@Suite("Setup guide: demo arguments")
struct SetupGuideDesignTests {
    @Test func demoArgumentsPickEachLook() {
        for results in SetupGuideDesign.Results.allCases {
            let design = SetupGuideDesign(arguments: ["Vela", "--demo", "--welcome-results", results.rawValue])
            #expect(design == SetupGuideDesign(results: results))
        }
    }

    @Test func outsideDemoModeTheDefaultHolds() {
        let design = SetupGuideDesign(arguments: ["Vela", "--welcome-results", "r3"])
        #expect(design == SetupGuideDesign())
        #expect(SetupGuideDesign.demoStep(from: ["Vela", "--setup-guide", "theme"]) == nil)
    }

    @Test func unknownValuesAreIgnored() {
        #expect(SetupGuideDesign(arguments: ["Vela", "--demo", "--welcome-results", "a1"]) == SetupGuideDesign())
        #expect(SetupGuideDesign(arguments: ["Vela", "--demo", "--welcome-results"]) == SetupGuideDesign())
        #expect(SetupGuideDesign.demoStep(from: ["Vela", "--demo", "--setup-guide", "nowhere"]) == nil)
    }

    /// `--welcome-search rust`: the first welcome search starts typed, its
    /// field taking the focus once, with the demo's channels about it.
    @Test func theDemosSearchStartsTyped() async throws {
        #expect(DemoArguments.welcomeSearch(from: ["Vela", "--demo", "--welcome-search", "rust"]) == "rust")
        let app = AppModel.demo(networks: false)
        let uiState = UIState()
        uiState.demoSearch = "rust"
        let model = uiState.setupGuideSearch(discovery: app.discovery)
        #expect(model.query == "rust")
        #expect(model.hasRequest)
        #expect(uiState.takeDemoSearchFocus())
        #expect(!uiState.takeDemoSearchFocus(), "once")
        #expect(uiState.demoSearch == nil, "taken by the first search only")
        let found = try await app.discovery.searchOtherNetworks("rust")
        #expect(found.map(\.name).contains("##rust"))
    }

    @Test func demoModeOpensTheGuideOnlyWhenAsked() {
        let plain = AppModel.demo(networks: false)
        SetupGuideLaunch.prepare(app: plain, arguments: ["Vela", "--demo", "--no-networks"], isAutomated: true)
        #expect(!plain.setupGuide.isShowing, "the welcome screen's shots stay as they were")

        let asked = AppModel.demo(networks: false)
        SetupGuideLaunch.prepare(app: asked, arguments: ["Vela", "--demo", "--no-networks", "--setup-guide", "layout"], isAutomated: true)
        #expect(asked.setupGuide.isShowing)
        #expect(asked.setupGuide.step == .layout)
        asked.setupGuide.back()
        #expect(asked.setupGuide.step == .theme, "as if reached through Make It Yours")
    }

    @Test func theUpgradeOfferForDemoShots() {
        let app = AppModel.demo()
        SetupGuideLaunch.prepare(app: app, arguments: ["Vela", "--demo", "--setup-guide-offer"], isAutomated: true)
        #expect(app.setupGuide.showsUpgradeOffer)
    }

    /// `apply` steps over the guide's values rather than reading them as
    /// arguments of their own.
    @Test func applySkipsTheValues() {
        let settings = AppModel.demo().settings
        DemoArguments.apply(["Vela", "--demo", "--setup-guide", "theme", "--welcome-results", "r2", "--welcome-search", "rust", "--theme", "Nord"], to: settings)
        #expect(settings[.appearanceTheme] == "Nord")
    }

    /// Help: Set Up Vela… in the palette opens the guide where it was
    /// left (CommandSummaryTests checks its summary with the rest).
    @Test func thePaletteOpensTheGuide() throws {
        let app = AppModel.demo()
        let themes = FileManager.default.temporaryDirectory.appending(path: "VelaSetupGuideTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: themes) }
        let catalog = VelaCommandCatalog(VelaCommandContext(
            app: app, themeStore: ThemeStore(userThemesDirectory: themes), uiState: UIState(),
            openWindow: EnvironmentValues().openWindow,
            openSettings: EnvironmentValues().openSettings
        ))
        let command = try #require(catalog.all.first { $0.id == "help.setUpVela" })
        #expect(command.paletteTitle == "Help: Set Up Vela…")
        command.perform()
        #expect(app.setupGuide.isShowing)
        #expect(app.setupGuide.step == .start)
    }
}
