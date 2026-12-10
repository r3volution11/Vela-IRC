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
        #expect(uiState.linkQuickConnect == QuickConnectOffer(channel: elsewhere))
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
        #expect(uiState.linkQuickConnect == QuickConnectOffer(channel: elsewhere))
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

    // MARK: irc:// and ircs:// links

    /// Join Channel, filled in with an irc:// link's key too; a link's
    /// Quick Connect or channel list closes it again.
    @Test func thePresenterFillsInTheKey() {
        let uiState = UIState()
        let network = UUID()
        AutomationPresenterBridge(uiState: uiState).offerToJoin("#secret", key: "hunter2", networkID: network)
        #expect(uiState.joinChannelPrefill == "#secret")
        #expect(uiState.joinChannelKeyPrefill == "hunter2")
        #expect(uiState.joinChannelNetwork == network)
        uiState.showLinkChannelList(UUID())
        #expect(uiState.joinChannelPrefill == nil)
        #expect(uiState.joinChannelKeyPrefill == nil)
        #expect(uiState.joinChannelNetwork == nil)
    }

    /// A network's channel list, for an ircs:// link to the network alone:
    /// what's in the way closes, and the window opens it.
    @Test func thePresenterAsksForAChannelList() {
        let uiState = UIState()
        let network = UUID()
        uiState.commandPalette = .commands
        uiState.messageSearch = MessageSearchRequest(query: "hi")
        AutomationPresenterBridge(uiState: uiState).showChannelList(networkID: network)
        #expect(uiState.linkChannelList == network)
        #expect(uiState.commandPalette == nil)
        #expect(uiState.messageSearch == nil)
    }

    /// Links clicked or tapped in Vela that open in Vela, whatever app the
    /// system would choose: channel links and IRC links. The rest go to the
    /// system.
    @Test func whichLinksOpenInVela() {
        for link in [
            "https://velairc.app/join/?server=irc.libera.chat&channel=%23vela",
            "vela://join?server=irc.libera.chat&channel=%23vela",
            "ircs://irc.libera.chat:6697/#linux",
            "irc://irc.example.org/",
            "IRCS://irc.libera.chat/alice,isuser",
            // Malformed, but Vela's to say so: never another app's.
            "ircs://user:pass@irc.libera.chat/#vela",
        ] {
            #expect(LinkEventHandler.opensInVela(URL(string: link)!), "\(link)")
        }
        for link in ["https://example.com/#vela", "irc6://irc.libera.chat/#vela", "mailto:a@example.com", "https://velairc.app/guide/"] {
            #expect(!LinkEventHandler.opensInVela(URL(string: link)!), "\(link)")
        }
    }

    @Test func anIRCLinkCanLaunchVela() {
        #expect(LinkEventHandler.launchURL(from: ["Vela", "--demo", "--open-url", "ircs://irc.libera.chat:6697/#linux"])
            == URL(string: "ircs://irc.libera.chat:6697/#linux"))
    }
}
