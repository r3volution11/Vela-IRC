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

/// The looks still being chosen, picked by demo arguments, how the setup
/// guide starts in demo mode, and the demo's typed search.
@MainActor
@Suite("Setup guide: demo arguments")
struct SetupGuideDesignTests {
    @Test func demoArgumentsPickEachLook() {
        for page in SetupGuideDesign.NickPage.allCases {
            for prompt in SetupGuideDesign.NickPrompt.allCases {
                let design = SetupGuideDesign(arguments: ["Vela", "--demo", "--nick-page", page.rawValue, "--nick-prompt", prompt.rawValue])
                #expect(design == SetupGuideDesign(nickPage: page, nickPrompt: prompt))
            }
        }
    }

    @Test func outsideDemoModeTheDefaultsHold() {
        let design = SetupGuideDesign(arguments: ["Vela", "--nick-page", "c", "--nick-prompt", "b"])
        #expect(design == SetupGuideDesign())
        #expect(SetupGuideDesign.demoStep(from: ["Vela", "--setup-guide", "theme"]) == nil)
    }

    @Test func unknownValuesAreIgnored() {
        #expect(SetupGuideDesign(arguments: ["Vela", "--demo", "--nick-page", "z"]) == SetupGuideDesign())
        #expect(SetupGuideDesign(arguments: ["Vela", "--demo", "--nick-prompt"]) == SetupGuideDesign())
        #expect(SetupGuideDesign.demoStep(from: ["Vela", "--demo", "--setup-guide", "connect"]) == nil, "gone in 2.0's guide")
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
        #expect(asked.setupGuide.step == .theme, "as if reached through Make Vela Yours")

        let nick = AppModel.demo(networks: false)
        SetupGuideLaunch.prepare(app: nick, arguments: ["Vela", "--demo", "--no-networks", "--setup-guide", "nick"], isAutomated: true)
        #expect(nick.setupGuide.step == .nick)
        #expect(nick.setupGuide.flow == .firstLaunch)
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
        DemoArguments.apply(["Vela", "--demo", "--setup-guide", "theme", "--nick-page", "b", "--nick-prompt", "a", "--welcome-search", "rust", "--theme", "Nord"], to: settings)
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
        #expect(app.setupGuide.flow == .setUp, "your nickname, then the look pages")
        #expect(app.setupGuide.step == .nick)
    }

    /// The empty sidebar's card: Set Up Vela, or Make Vela Yours for
    /// someone with a nickname already, which Set Up Vela would ask again.
    @Test func theCardOffersWhatsLeft() {
        let app = AppModel.demo(networks: false)
        #expect(SetupGuideLaunch.preferredFlow(app: app) == .setUp)
        app.settings[.identityNick] = "doug"
        #expect(SetupGuideLaunch.preferredFlow(app: app) == .look)
    }

    /// Your Nickname checks as you type, and Continue saves Your Identity.
    @Test func yourNicknameSavesYourIdentity() {
        let app = AppModel.demo(networks: false)
        let model = NickPageModel(identity: app.identity, prefill: "")
        #expect(model.nickProblem == nil, "nothing to say before you type")
        #expect(!model.commit(to: app.settings))
        #expect(model.nickProblem == "Choose a nickname, or Skip.")
        model.nick = "1doug"
        #expect(model.nickProblem == "Nicknames can't start with a digit or - # & : $")
        model.nick = "doug"
        model.backups = ["DOUG"]
        #expect(model.backupProblem(0) == "That's your nickname already.")
        model.backups = ["dougie"]
        model.addBackup()
        model.backups[1] = "dougie"
        #expect(model.backupProblem(1) == "That's a backup already.")
        model.backups[1] = "dg"
        model.addBackup()
        model.addBackup()
        #expect(model.backups.count == NickPageModel.maxBackups, "three at most")
        #expect(model.commit(to: app.settings))
        #expect(app.identity == YourIdentity(nick: "doug", alternateNicks: ["dougie", "dg"]))
    }

    /// Look C's tokens: Return or a comma makes one; a bad one says why.
    @Test func backupTokens() {
        let model = NickPageModel(identity: YourIdentity(nick: "doug"), prefill: "")
        model.newToken = "dougie"
        #expect(model.addToken() == nil)
        model.newToken = "doug"
        #expect(model.addToken() == "That's your nickname already.")
        model.newToken = "dg,"
        #expect(model.addToken() == nil)
        #expect(model.backups == ["dougie", "dg"])
        #expect(model.newToken.isEmpty)
    }
}
