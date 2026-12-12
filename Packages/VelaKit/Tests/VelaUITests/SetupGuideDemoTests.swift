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

/// How the setup guide starts in demo mode and from the app's ways in,
/// Choose a Nickname's fields and its ways straight past it, and the
/// welcome screen's buttons.
@MainActor
@Suite("Setup guide: ways in and demo arguments")
struct SetupGuideDemoTests {
    @Test func theDemosPageArgument() {
        #expect(SetupGuideDemo.step(from: ["Vela", "--demo", "--setup-guide", "nick"]) == .nick)
        #expect(SetupGuideDemo.step(from: ["Vela", "--setup-guide", "theme"]) == nil, "demo mode only")
        #expect(SetupGuideDemo.step(from: ["Vela", "--demo", "--setup-guide", "connect"]) == nil, "gone in 2.0's guide")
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
        #expect(asked.setupGuide.step == .theme, "as if reached through Customize Appearance")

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
        DemoArguments.apply(["Vela", "--demo", "--setup-guide", "theme", "--welcome-search", "rust", "--theme", "Nord"], to: settings)
        #expect(settings[.appearanceTheme] == "Nord")
    }

    /// Help: Set Up Vela…, Customize Appearance… and Choose a Nickname… in
    /// the palette (CommandSummaryTests checks their summaries with the
    /// rest).
    @Test func thePaletteOpensTheGuide() throws {
        let themes = FileManager.default.temporaryDirectory.appending(path: "VelaSetupGuideTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: themes) }
        for (id, title, flow, step) in [
            ("help.setUpVela", "Help: Set Up Vela…", SetupGuideFlow.setUp, SetupGuideStep.nick),
            ("help.customizeAppearance", "Help: Customize Appearance…", .look, .theme),
            ("help.chooseNickname", "Help: Choose a Nickname…", .nick, .nick),
        ] {
            let app = AppModel.demo()
            let catalog = VelaCommandCatalog(VelaCommandContext(
                app: app, themeStore: ThemeStore(userThemesDirectory: themes), uiState: UIState(),
                openWindow: EnvironmentValues().openWindow,
                openSettings: EnvironmentValues().openSettings
            ))
            let command = try #require(catalog.all.first { $0.id == id })
            #expect(command.paletteTitle == title)
            command.perform()
            #expect(app.setupGuide.isShowing, "\(id)")
            #expect(app.setupGuide.flow == flow, "\(id)")
            #expect(app.setupGuide.step == step, "\(id)")
        }
    }

    /// The empty sidebar's card: Set Up Vela, or Customize Appearance for
    /// someone with a nickname already, which Set Up Vela would ask again.
    @Test func theCardOffersWhatsLeft() {
        let app = AppModel.demo(networks: false)
        #expect(SetupGuideLaunch.preferredFlow(app: app) == .setUp)
        app.settings[.identityNick] = "doug"
        #expect(SetupGuideLaunch.preferredFlow(app: app) == .look)
    }

    /// Choose a Nickname checks as you type, and Continue saves Your
    /// Nickname.
    @Test func chooseANicknameSavesYourNickname() {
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

    /// The first launch's ways past Choose a Nickname: each closes the
    /// guide for good, saves nothing, and Set Up a Bouncer… and Add a
    /// Network… open Add Network on their paths.
    @Test func theWaysPastChooseANickname() {
        let expected: [NickPageExit: NetworkEditorTarget?] = [.skip: nil, .bouncer: .newBouncer, .network: .newDirect]
        for exit in NickPageExit.allCases {
            let app = AppModel.demo(networks: false)
            let uiState = UIState()
            app.setupGuide.open(.firstLaunch)
            uiState.nickPageModel(app: app).nick = "doug"
            exit.take(app: app, uiState: uiState)
            #expect(!app.setupGuide.isShowing, "\(exit)")
            #expect(app.setupGuide.progress.outcome == .skipped, "it doesn't start by itself again")
            #expect(uiState.networkEditor == expected[exit] ?? nil, "\(exit)")
            #expect(!app.identity.hasNick, "nothing from the page is kept")
        }
        #expect(NickPageExit.allCases.map(\.title) == ["Skip", "Set Up a Bouncer…", "Add a Network…"])
    }

    /// Opening Choose a Nickname again starts from Your Nickname as it is
    /// now, not from what was typed the last time.
    @Test func chooseANicknameStartsFromYourNickname() {
        let app = AppModel.demo(networks: false)
        let uiState = UIState()
        uiState.nickPageModel(app: app).nick = "typed"
        app.settings[.identityNick] = "doug"
        SetupGuideLaunch.open(.nick, app: app, uiState: uiState)
        #expect(uiState.nickPageModel(app: app).nick == "doug")
    }

    /// The welcome screen's nickname button: what it's for, then once
    /// there's one, the nickname and Change.
    @Test func theWelcomeNicknameButton() {
        #expect(WelcomeSetupButtons.nickTitle(nick: "") == "Choose a Nickname")
        #expect(WelcomeSetupButtons.nickLine(nick: "") == "What people see you as on IRC")
        #expect(WelcomeSetupButtons.nickTitle(nick: "doug") == "doug")
        #expect(WelcomeSetupButtons.nickLine(nick: "doug") == "Your nickname · Change")
    }

    /// The network editor's first network, for someone who skipped Choose
    /// a Nickname: its nickname becomes Your Nickname. Not a bouncer's.
    @Test func aFirstNetworksNicknameIsKept() {
        let app = AppModel.demo(networks: false)
        let bouncer = NetworkConfig(name: "soju", host: "bnc.example.org", nick: "doug_bnc", bouncerKind: .soju)
        #expect(!NetworkEditorView.keepFirstNick(of: bouncer, settings: app.settings))
        #expect(!app.identity.hasNick)
        let direct = NetworkConfig(name: "Libera.Chat", host: "irc.libera.chat", nick: "doug")
        #expect(NetworkEditorView.keepFirstNick(of: direct, settings: app.settings))
        #expect(app.identity.nick == "doug")
        let another = NetworkConfig(name: "OFTC", host: "irc.oftc.net", nick: "dch")
        #expect(!NetworkEditorView.keepFirstNick(of: another, settings: app.settings), "only while it's empty")
        #expect(app.identity.nick == "doug")
    }

    @Test func addANetworkSkipsTheChooser() {
        #expect(NetworkEditorTarget.newDirect.isNew)
        #expect(NetworkEditorTarget.newDirect.id == "new-direct")
    }
}
