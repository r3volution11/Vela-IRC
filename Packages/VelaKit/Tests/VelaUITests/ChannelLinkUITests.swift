// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing
@testable import VelaCore
@testable import VelaIntents
@testable import VelaUI

/// The window's half of channel links: Quick Connect asked for, what it
/// closes and what it waits for, `--open-url`, and the words for a server
/// Vela doesn't know.
@MainActor
@Suite("Channel links in the window")
struct ChannelLinkUITests {
    private var elsewhere: DiscoveredChannel {
        AppModel.demo(networks: false).discovery.channel(for: JoinLink(channel: "#x", host: "irc.example.org")!)
    }

    /// What has nothing to lose closes; Quick Connect is asked for.
    @Test func quickConnectClosesWhatsInTheWay() {
        let uiState = UIState()
        uiState.joinChannelNetwork = UUID()
        uiState.joinChannelPrefill = "#a"
        uiState.commandPalette = .commands
        uiState.messageSearch = MessageSearchRequest(query: "hi")
        #expect(!uiState.isShowingSheetWithWork)
        uiState.showLinkQuickConnect(elsewhere)
        #expect(uiState.joinChannelNetwork == nil)
        #expect(uiState.joinChannelPrefill == nil)
        #expect(uiState.commandPalette == nil)
        #expect(uiState.messageSearch == nil)
        #expect(uiState.linkQuickConnect == elsewhere)
    }

    /// A sheet with something typed in it stays: Quick Connect waits.
    @Test func sheetsWithWorkStay() {
        let uiState = UIState()
        uiState.networkEditor = .new
        uiState.showLinkQuickConnect(elsewhere)
        #expect(uiState.networkEditor == .new)
        #expect(uiState.isShowingSheetWithWork)
        uiState.networkEditor = nil
        #expect(!uiState.isShowingSheetWithWork)
    }

    /// The router's presenter: Quick Connect, and Vela to the front.
    @Test func thePresenterAsksForQuickConnect() {
        let uiState = UIState()
        AutomationPresenterBridge(uiState: uiState).offerQuickConnect(elsewhere)
        #expect(uiState.linkQuickConnect == elsewhere)
    }

    @Test func openURLLaunchArgument() {
        #expect(LinkEventHandler.launchURL(from: ["Vela", "--demo", "--open-url", "https://velairc.app/join/?server=irc.libera.chat&channel=%23vela"])
            == URL(string: "https://velairc.app/join/?server=irc.libera.chat&channel=%23vela"))
        #expect(LinkEventHandler.launchURL(from: ["Vela", "--demo"]) == nil)
        #expect(LinkEventHandler.launchURL(from: ["Vela", "--open-url"]) == nil)
    }

    @Test func whatQuickConnectSaysOfAnUnknownServer() {
        let text = QuickConnectText.unknownServer(elsewhere.network)
        #expect(text == "Vela doesn't know this network. Anyone can make a link to any server: connect only if irc.example.org is the one you expect.")
    }
}
