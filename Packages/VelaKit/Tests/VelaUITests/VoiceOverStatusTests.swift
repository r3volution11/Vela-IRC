// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import SwiftUI
import Testing
import VelaCore
@testable import VelaIntelligence
import VelaIRC
import VelaStore
@testable import VelaUI

/// What VoiceOver hears outside the message list: status that changes on
/// its own (a network dropping, a search finishing, a Recap done), Tab's
/// completions, the pane dividers as adjustable controls, and the iPhone
/// tab overview's cards.
@Suite("VoiceOver status and controls")
struct VoiceOverStatusTests {
    // MARK: Connection

    @Test func launchingAndConnectingIsQuiet() {
        var announcer = ConnectionAnnouncer()
        let libera = UUID()
        // Opened at launch, then connecting for the first time.
        for state in [IRCConnectionState.disconnected, .connecting, .registering, .connected] {
            #expect(announcer.observe(networkID: libera, name: "Libera", state: state) == nil)
        }
    }

    @Test func aDropAndAReconnectAreSaidOnceEach() {
        var announcer = ConnectionAnnouncer()
        let libera = UUID()
        _ = announcer.observe(networkID: libera, name: "Libera", state: .connected)
        #expect(announcer.observe(networkID: libera, name: "Libera", state: .disconnected) == "Libera went offline")
        // Trying again is still offline: nothing more.
        #expect(announcer.observe(networkID: libera, name: "Libera", state: .connecting) == nil)
        #expect(announcer.observe(networkID: libera, name: "Libera", state: .registering) == nil)
        #expect(announcer.observe(networkID: libera, name: "Libera", state: .connected) == "Libera is back online")
        #expect(announcer.observe(networkID: libera, name: "Libera", state: .connected) == nil)
    }

    @Test func aReconnectStraightToConnectingIsADrop() {
        var announcer = ConnectionAnnouncer()
        let libera = UUID()
        _ = announcer.observe(networkID: libera, name: "Libera", state: .connected)
        #expect(announcer.observe(networkID: libera, name: "Libera", state: .connecting) == "Libera went offline")
    }

    @Test func switchingNetworksIsQuiet() {
        var announcer = ConnectionAnnouncer()
        let libera = UUID(), oftc = UUID()
        _ = announcer.observe(networkID: libera, name: "Libera", state: .connected)
        // Opening a conversation on a network that's offline says nothing…
        #expect(announcer.observe(networkID: oftc, name: "OFTC", state: .disconnected) == nil)
        // …nor when it connects: it wasn't a drop seen here.
        #expect(announcer.observe(networkID: oftc, name: "OFTC", state: .connected) == nil)
        // A drop on the first network, then switching away before it's
        // back: switching back to it, connected, says nothing either.
        _ = announcer.observe(networkID: libera, name: "Libera", state: .connected)
        #expect(announcer.observe(networkID: libera, name: "Libera", state: .disconnected) == "Libera went offline")
        _ = announcer.observe(networkID: oftc, name: "OFTC", state: .connected)
        #expect(announcer.observe(networkID: libera, name: "Libera", state: .connected) == nil)
    }

    // MARK: The main window's cards

    /// Said once as it comes, at normal priority: its words, and that it's
    /// an offer below the messages. A one-line card's words end in a full
    /// stop already.
    @MainActor @Test func cardsAreSaidAsTheyCome() {
        let actions = WindowNoticeActions(app: .demo(), uiState: UIState())
        let size = WindowNotice.sizeSwitch(SizeSwitchOffer(size: .narrow, own: .columns, shown: .grouped))
        #expect(actions.words(size).arrivalAnnouncement == "Messages are in Modern here: Columns needs a wider window. An offer below the messages.")
        #expect(actions.words(.setupOffer).arrivalAnnouncement == "Make Vela 2 Yours. An offer below the messages.")
    }

    /// The window size's card goes by itself after a few moments, and a
    /// little after the pointer or the keyboard leaves it; never while
    /// it's held, nor with VoiceOver or Switch Control on.
    @MainActor @Test func theSizeCardStaysWhileVoiceOverIsOn() {
        #expect(SizeSwitchCardTimer.wait(isHeld: false, wasHeld: false, assistive: false) == .seconds(8))
        #expect(SizeSwitchCardTimer.wait(isHeld: true, wasHeld: false, assistive: false) == nil)
        #expect(SizeSwitchCardTimer.wait(isHeld: false, wasHeld: true, assistive: false) == .seconds(3))
        #expect(SizeSwitchCardTimer.wait(isHeld: false, wasHeld: false, assistive: true) == nil)
        #expect(SizeSwitchCardTimer.wait(isHeld: false, wasHeld: true, assistive: true) == nil)
        #expect(SizeSwitchCardTimer.isAssistive(voiceOver: true, switchControl: false))
        #expect(SizeSwitchCardTimer.isAssistive(voiceOver: false, switchControl: true))
    }

    // MARK: Completion

    @Test func tabSaysTheNickAndWhereItIsAmongTheChoices() {
        #expect(ComposerSuggestions.completionAnnouncement("wren: ", index: 1, count: 5) == "wren, 2 of 5")
        #expect(ComposerSuggestions.completionAnnouncement("wren ", index: 0, count: 1) == "wren")
        #expect(ComposerSuggestions.completionAnnouncement("/join ", index: 0, count: 3) == "/join, 1 of 3")
        #expect(ComposerSuggestions.completionAnnouncement("#vela ", index: 2, count: 3) == "#vela, 3 of 3")
    }

    @Test func theSuggestionBarSaysHowManyAndTheFirst() {
        let many = ComposerSuggestions(word: "wr", candidates: ["wren: ", "wright: ", "wrex: "])
        #expect(many.announcement == "3 suggestions, first wren")
        let one = ComposerSuggestions(word: "wr", candidates: ["wren "])
        #expect(one.announcement == "Suggestion: wren")
        #expect(ComposerSuggestions(word: "wr", candidates: []).announcement.isEmpty)
    }

    @Test func settingsJSONCompletionsReadAsTheRowShows() throws {
        let text = "{\n    \"chat.fon\"\n}"
        let caret = (text as NSString).range(of: "chat.fon").location + 8
        let context = SettingsCompletion.context(in: text, at: caret)
        let items = JSONCompletionModel.filtered(JSONCompletionModel.items(for: context, suggestions: { _ in [] }), for: context)
        let fontSize = try #require(items.first { $0.label == "chat.fontSize" })
        let spoken = JSONCompletionPopup.spokenText(for: fontSize)
        #expect(spoken.hasPrefix("chat.fontSize, "))
        #expect(!spoken.contains("already in settings.json"))
        var set = fontSize
        set.isSet = true
        #expect(JSONCompletionPopup.spokenText(for: set).hasSuffix(", already in settings.json"))
    }

    // MARK: Search and Recap

    @Test func searchSaysHowManyMessagesItFound() {
        #expect(MessageSearch.resultsAnnouncement(count: 0) == "No messages found")
        #expect(MessageSearch.resultsAnnouncement(count: 1) == "1 message found")
        #expect(MessageSearch.resultsAnnouncement(count: 12) == "12 messages found")
        #expect(MessageSearch.resultsAnnouncement(count: MessageSearch.limit) == "\(MessageSearch.limit) newest messages found")
    }

    @Test func recapSaysWhenItsWrittenOrWhyNot() {
        #expect(RecapWindowContent.announcement(from: .running, to: .done) == "Recap ready")
        #expect(RecapWindowContent.announcement(from: .running, to: .failed(.rateLimited))
            == "Couldn't write the Recap. Apple Intelligence is busy. Try again in a moment.")
        // Stop is your own doing; nor is opening an old one news.
        #expect(RecapWindowContent.announcement(from: .running, to: .stopped) == nil)
        #expect(RecapWindowContent.announcement(from: .idle, to: .done) == nil)
        let plan = RecapPlan(passes: 3, transcriptTokens: 9000, estimatedSeconds: 120)
        #expect(RecapWindowContent.announcement(from: .estimating, to: .confirming(plan)) == nil)
        #expect(RecapWindowContent.announcement(from: .confirming(plan), to: .running) == nil)
    }

    // MARK: Pane dividers

    @Test func dividerStepsStayWithinTheLimits() {
        let range = 120.0...320.0
        #expect(PaneDivider.steppedWidth(200, wider: true, range: range) == 200 + PaneDivider.step)
        #expect(PaneDivider.steppedWidth(200, wider: false, range: range) == 200 - PaneDivider.step)
        #expect(PaneDivider.steppedWidth(315, wider: true, range: range) == 320)
        #expect(PaneDivider.steppedWidth(320, wider: true, range: range) == 320)
        #expect(PaneDivider.steppedWidth(124, wider: false, range: range) == 120)
        #expect(PaneDivider.steppedWidth(120, wider: false, range: range) == 120)
    }

    @Test func arrowsMoveTheDividerTheWayTheyPoint() {
        // The sidebar, left of its divider: → widens it.
        #expect(PaneDivider.widens(rightArrow: true, edge: .leading))
        #expect(!PaneDivider.widens(rightArrow: false, edge: .leading))
        // The member list, right of its divider: ← widens it.
        #expect(PaneDivider.widens(rightArrow: false, edge: .trailing))
        #expect(!PaneDivider.widens(rightArrow: true, edge: .trailing))
    }

    // MARK: Tab overview

    @Test func overviewCardsReadAsOneSentence() {
        #expect(TabOverviewDescriptions.card(name: "#vela", status: "2 mentions, 5 unread", lastNick: "wren", lastText: "see you there", empty: "Nothing new")
            == "#vela, 2 mentions, 5 unread, wren: see you there")
        #expect(TabOverviewDescriptions.card(name: "#quiet", status: "", lastNick: nil, lastText: nil, empty: "Nothing new")
            == "#quiet, Nothing new")
        #expect(TabOverviewDescriptions.card(name: "Libera", status: "disconnected", lastNick: nil, lastText: "*** Notice", empty: "Network console")
            == "Libera, disconnected, *** Notice")
    }

    @Test func overviewNetworksSayTheirConnection() {
        #expect(TabOverviewDescriptions.network(name: "Libera", connection: .connected) == "Libera, Connected")
        #expect(TabOverviewDescriptions.network(name: "OFTC", connection: .registering) == "OFTC, Connecting")
        #expect(TabOverviewDescriptions.network(name: "OFTC", connection: .disconnected) == "OFTC, Disconnected")
    }
}
