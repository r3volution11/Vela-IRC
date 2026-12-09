// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing
import VelaCore
import VelaStore
@testable import VelaUI

/// The message list's side of ignoring and hiding: ignored people's lines
/// left out, hidden ones collapsed (and quoted by no reply), the word
/// filter run once per line, VoiceOver's actions and rotors, and the
/// palette's Hidden Words.
@MainActor
@Suite("Hidden messages in the list")
struct HiddenMessageListTests {
    private let start = Date(timeIntervalSince1970: 1_800_000_000)

    private func message(_ nick: String, _ text: String, _ minute: Double, msgid: String? = nil, replyTo: String? = nil, isSelf: Bool = false) -> ChatLine {
        ChatLine(msgid: msgid, time: start.addingTimeInterval(minute * 60), kind: .message, nick: nick, userHost: "\(nick)@host", text: text, isSelf: isSelf, replyTo: replyTo)
    }

    private func lineItems(_ items: DisplayItems) -> [LineItem] {
        items.compactMap { if case .line(let item) = $0 { item } else { nil } }
    }

    private func options(_ hiding: LineHiding) -> MessageDisplayOptions {
        var options = MessageDisplayOptions()
        options.hiding = hiding
        return options
    }

    @Test func ignoredPeopleAreLeftOutAndHiddenLinesCollapsed() {
        let lines = [
            message("ada", "hello", 0),
            message("troll", "spam spam", 1),
            message("bob", "SPOILER: the end", 2),
            message("doug", "a spoiler of my own", 3, isSelf: true),
            message("ada", "bye", 4),
        ]
        let hiding = LineHiding(ignore: IgnoreMatcher(masks: ["troll"]), words: HiddenWordsFilter(words: ["spoiler"]))
        let items = lineItems(MessageDisplayCache().items(for: lines, options: options(hiding)))
        #expect(items.map(\.line.text) == ["hello", "SPOILER: the end", "a spoiler of my own", "bye"])
        #expect(items.map(\.isHidden) == [false, true, false, false])
        // A hidden line heads no group and joins none.
        #expect(items[1].isContinuation == false)
        #expect(items[3].isContinuation == false)
    }

    @Test func aReplyToAHiddenOrIgnoredMessageQuotesNothing() {
        let lines = [
            message("troll", "bait", 0, msgid: "a"),
            message("bob", "rude word", 1, msgid: "b"),
            message("ada", "re: bait", 2, replyTo: "a"),
            message("ada", "re: rude", 3, replyTo: "b"),
        ]
        let hiding = LineHiding(ignore: IgnoreMatcher(masks: ["troll"]), words: HiddenWordsFilter(words: ["rude"]))
        let items = lineItems(MessageDisplayCache().items(for: lines, options: options(hiding)))
        let replies = items.filter { $0.line.replyTo != nil }
        #expect(replies.map(\.reply) == [.unresolved, .unresolved])
    }

    @Test func messagesHiddenByHandToo() {
        let lines = [message("ada", "fine", 0, msgid: "x1"), message("ada", "also fine", 1)]
        let hiding = LineHiding(hiddenMessages: ["msgid:x1"])
        let items = lineItems(MessageDisplayCache().items(for: lines, options: options(hiding)))
        #expect(items.map(\.isHidden) == [true, false])
    }

    @Test func nothingHiddenCostsNothing() {
        let cache = MessageDisplayCache()
        let lines = (0..<50).map { message("ada", "line \($0)", Double($0)) }
        let items = lineItems(cache.items(for: lines, options: MessageDisplayOptions()))
        #expect(items.allSatisfy { !$0.isHidden })
        var builder = MessageDisplayBuilder(options: MessageDisplayOptions())
        builder.append(contentsOf: lines)
        #expect(builder.memo.words.isEmpty && builder.memo.ignored.isEmpty, "nothing looked up")
    }

    /// A rebuild (the New line moved, history loaded) reuses what the word
    /// filter found; a new filter looks again.
    @Test func theWordFilterRunsOncePerLine() {
        let cache = MessageDisplayCache()
        let lines = (0..<20).map { message("ada", $0 == 7 ? "a spoiler" : "line \($0)", Double($0)) }
        var first = options(LineHiding(words: HiddenWordsFilter(words: ["spoiler"])))
        _ = cache.items(for: lines, options: first)
        // The New line moves: rebuilt, with the same answers.
        first.unreadMarkerAfter = start.addingTimeInterval(5 * 60)
        let rebuilt = lineItems(cache.items(for: lines, options: first))
        #expect(cache.rebuildCount == 2)
        #expect(rebuilt.filter(\.isHidden).map(\.line.text) == ["a spoiler"])
        // A different filter: looked at again.
        let other = lineItems(cache.items(for: lines, options: options(LineHiding(words: HiddenWordsFilter(words: ["line"])))))
        #expect(other.filter(\.isHidden).count == 19)
    }

    @Test func revealingIsTheListsOwn() throws {
        let app = AppModel.demo()
        let session = try #require(app.sessions.first)
        let buffer = try #require(session.channels.first)
        let controller = MessageListController(buffer: buffer, session: session)
        let line = message("ada", "hidden", 0)
        let item = LineItem(line: line, isContinuation: false, isHidden: true)
        #expect(controller.isCollapsed(item))
        controller.reveal(line)
        #expect(!controller.isCollapsed(item))
        #expect(!controller.isCollapsed(LineItem(line: line, isContinuation: false)))
    }

    @Test func aHiddenRowSaysWhoItsFromNotWhatItSays() {
        let line = message("wren", "a very rude thing", 0)
        #expect(HiddenMessageRow.label(for: line) == "Hidden message from wren")
        let hidden = LineItem(line: line, isContinuation: false, isHidden: true)
        #expect(MessageRotor.messages.includes(hidden))
        #expect(MessageRotor.messages.label(for: hidden) == "Hidden message from wren")
        var mention = hidden
        mention.line.isHighlight = true
        #expect(!MessageRotor.mentions.includes(mention))
        let link = LineItem(line: message("wren", "rude https://example.com", 0), isContinuation: false, isHidden: true)
        #expect(!MessageRotor.links.includes(link))
    }

    @Test func someoneElsesMessageOffersReportAndHideToVoiceOver() {
        var context = MessageActionContext(nick: "wren")
        context.canReport = true
        let names = MessageAccessibility.actions(context).map(\.name)
        #expect(names == ["Copy Text", "Copy Nick", "Message wren", "Actions for wren…", "Report Message…", "Hide Messages Like This…"])
        var own = MessageActionContext(nick: "doug", isSelf: true)
        own.canReport = false
        #expect(!MessageAccessibility.actions(own).map(\.name).contains("Report Message…"))
    }

    @Test func theMessagesWordsToPickFrom() {
        #expect(HideWordsSheet.words(in: "Buy \u{02}CHEAP\u{02} pills, buy now! It's a scam: 100% a scam") == ["Buy", "CHEAP", "pills", "now", "It's", "scam"])
        #expect(HideWordsSheet.words(in: "🙂 a 1") == [])
    }

    @Test func selectedTextFillsInThePhraseWhenItsFromTheMessage() {
        let line = message("wren", "this is a  \u{02}rude\u{02} thing to say", 0)
        #expect(SelectedMessageText.phrase(" rude thing ", in: line) == "rude thing")
        #expect(SelectedMessageText.phrase("a rude", in: line) == "a rude")
        #expect(SelectedMessageText.phrase("something else", in: line) == nil)
        #expect(SelectedMessageText.phrase("   ", in: line) == nil)
    }

    @Test func thePalettesHiddenWordsOpensItsSettings() {
        var shown = 0
        let none = VelaCommandCatalog.hiddenWordsCommand(count: 0) { shown += 1 }
        #expect(none.title == "Hidden Words…")
        #expect(none.categoryTitle == "Messages")
        #expect(none.detail == nil)
        #expect(none.summary == SettingCommands.summaries["chat.hiddenWords"])
        #expect((none.summary ?? "").count <= VelaCommand.summaryLimit)
        none.perform()
        #expect(shown == 1)
        #expect(VelaCommandCatalog.hiddenWordsCommand(count: 3) {}.detail == "3")
        #expect(SettingCommands.covered.contains("chat.hiddenWords"))
        #expect(!SettingCommands.offers("chat.hiddenWords"))
    }

    @Test func theReportSheetSaysWhoDecides() {
        #expect(ReportSheet.lead(network: "Libera.Chat", isChannel: true) == "Libera.Chat's staff and this channel's operators decide who can take part. Vela doesn't run IRC networks.")
        #expect(ReportSheet.lead(network: "OFTC", isChannel: false) == "OFTC's staff decide who can take part. Vela doesn't run IRC networks.")
        #expect(ReportSheet.nothingFound(network: "Quiet", isChannel: true).contains("ask in the channel"))
        #expect(!ReportSheet.nothingFound(network: "Quiet", isChannel: false).contains("channel"))
    }
}
