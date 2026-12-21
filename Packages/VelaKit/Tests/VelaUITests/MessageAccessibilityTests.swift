// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import SwiftUI
import Testing
@testable import VelaCore
import VelaIntelligence
import VelaStore
@testable import VelaUI

/// What VoiceOver says about messages and events, the actions a message
/// offers, the rotors and the mentions it says as they arrive.
@MainActor
@Suite("VoiceOver in the messages")
struct MessageAccessibilityTests {
    private static let time = Date(timeIntervalSince1970: 1_800_000_000)
    private var spokenTime: String { MessageAccessibility.spokenTime(Self.time) }

    private func line(
        _ nick: String?, _ text: String, kind: ChatLineKind = .message, isSelf: Bool = false,
        isHighlight: Bool = false, isRedacted: Bool = false, isHistory: Bool = false, userHost: String? = nil
    ) -> ChatLine {
        ChatLine(
            msgid: UUID().uuidString, time: Self.time, kind: kind, nick: nick, userHost: userHost, text: text,
            isSelf: isSelf, isHighlight: isHighlight, isRedacted: isRedacted, isHistory: isHistory
        )
    }

    private func label(_ line: ChatLine, showsTime: Bool = false, _ change: (inout MessageAccessibility) -> Void = { _ in }) -> String {
        var description = MessageAccessibility(line: line, showsTime: showsTime)
        change(&description)
        return description.label
    }

    // MARK: Messages

    @Test func aMessageIsWhoThenWhatTheySaid() {
        #expect(label(line("alice", "hello \u{02}there\u{02}")) == "alice, hello there")
        #expect(label(line("doug", "hi all", isSelf: true)) == "You, hi all")
        #expect(label(line("alice", "gone", isRedacted: true)) == "alice, message deleted")
        #expect(label(line("ChanServ", "You are now identified", kind: .notice)) == "Notice from ChanServ, You are now identified")
        #expect(label(line(nil, "Welcome", kind: .notice)) == "Notice, Welcome")
    }

    /// The nick once: "alice waves", not "alice, alice waves".
    @Test func anActionSaysTheNickOnce() {
        #expect(label(line("alice", "waves", kind: .action)) == "alice waves")
        #expect(label(line("doug", "waves back", kind: .action, isSelf: true)) == "doug waves back")
    }

    @Test func aMentionSaysSoAfterTheText() {
        #expect(label(line("alice", "doug: the build is green", isHighlight: true)) == "alice, doug: the build is green, mentions you")
        // Your own line that says your nick isn't a mention of you.
        #expect(label(line("doug", "doug is here", isSelf: true, isHighlight: true)) == "You, doug is here")
    }

    /// The custom layout's `{mode}` is said as a word after the name, as
    /// the member list says it ("@" would be "at"); its `{account}` after
    /// what goes with the message, before the time.
    @Test func aCustomFormatsModeAndAccountAreSaidInWords() {
        let rank: (inout MessageAccessibility) -> Void = { $0.rank = "operator" }
        #expect(label(line("alice", "hello"), rank) == "alice, operator, hello")
        #expect(label(line("alice", "waves", kind: .action), rank) == "alice, operator, waves")
        #expect(label(line("ChanServ", "hi", kind: .notice), rank) == "Notice from ChanServ, operator, hi")
        #expect(label(line("doug", "hi all", isSelf: true), rank) == "You, operator, hi all")
        #expect(label(line("alice", "gone", isRedacted: true), rank) == "alice, operator, message deleted")
        let account = label(line("alice", "doug: the build is green", isHighlight: true), showsTime: true) {
            $0.rank = "voiced"
            $0.account = "alice_dev"
        }
        #expect(account == "alice, voiced, doug: the build is green, mentions you, logged in as alice_dev, \(spokenTime)")
        // Nothing when there's nothing to say.
        #expect(label(line("alice", "hello")) { $0.account = "" } == "alice, hello")
    }

    /// The time comes last, and only while the list shows times.
    @Test func theTimeComesLastWhileTimesAreShown() {
        #expect(label(line("alice", "hello"), showsTime: true) == "alice, hello, \(spokenTime)")
        #expect(label(line("alice", "hello"), showsTime: false) == "alice, hello")
        #expect(label(line("alice", "gone", isRedacted: true), showsTime: true) == "alice, message deleted, \(spokenTime)")
    }

    @Test func aReplySaysWhatItRepliesTo() {
        let parent = line("bob", "did the build pass?\nand the tests?")
        #expect(label(line("alice", "yes")) { $0.reply = .resolved(parent) } == "alice, yes, replying to bob: did the build pass?")
        #expect(label(line("alice", "yes")) { $0.reply = .unresolved } == "alice, yes, replying to an earlier message")
        let mine = line("doug", "lunch?", isSelf: true)
        #expect(label(line("alice", "sure")) { $0.reply = .resolved(mine) } == "alice, sure, replying to you: lunch?")
        let deleted = line("bob", "oops", isRedacted: true)
        #expect(label(line("alice", "what?")) { $0.reply = .resolved(deleted) } == "alice, what?, replying to bob's deleted message")
        let action = line("bob", "waves", kind: .action)
        #expect(label(line("alice", "hi")) { $0.reply = .resolved(action) } == "alice, hi, replying to bob waves")
    }

    @Test func aTranslationIsSaidWithItsLanguage() {
        let spanish = Locale.Language(identifier: "es")
        let name = spanish.translationDisplayName()
        let message = line("marisol", "¡Qué envidia!")
        #expect(label(message) { $0.translation = .translated("How jealous!", from: spanish) } == "marisol, ¡Qué envidia!, translated from \(name): How jealous!")
        #expect(label(message) { $0.translation = .translating(from: spanish) } == "marisol, ¡Qué envidia!, translating from \(name)")
        #expect(label(message) { $0.translation = .failed(from: spanish) } == "marisol, ¡Qué envidia!, couldn't translate from \(name)")
    }

    @Test func reactionsSayWhoReactedWithWhat() {
        let one = [ReactionSummary(emoji: "👍", nicks: ["bob"], includesSelf: false)]
        #expect(MessageAccessibility.reactionsPhrase(one, selfNick: "doug") == "1 reaction: 👍 from bob")
        let several = [
            ReactionSummary(emoji: "👍", nicks: ["alice", "Doug"], includesSelf: true),
            ReactionSummary(emoji: "🎉", nicks: ["bob"], includesSelf: false),
        ]
        #expect(MessageAccessibility.reactionsPhrase(several, selfNick: "doug") == "3 reactions: 👍 from you and alice; 🎉 from bob")
        #expect(MessageAccessibility.reactionsPhrase([], selfNick: "doug") == nil)
        #expect(MessageAccessibility.reactionsPhrase([ReactionSummary(emoji: "👍", nicks: [], includesSelf: false)], selfNick: "doug") == nil)
        // Up to three by name.
        #expect(MessageAccessibility.people(["a", "b", "c"], selfNick: "doug") == "a, b and c")
        #expect(MessageAccessibility.people(["a", "b", "c", "doug", "e"], selfNick: "doug") == "you, a, b and 2 others")
        #expect(MessageAccessibility.people(["a", "b", "c", "d"], selfNick: "doug") == "a, b, c and 1 other")
    }

    /// Who, what, then what goes with it, the time last.
    @Test func aReplyWithReactionsReadsInOrder() {
        let parent = line("bob", "did the build pass?")
        let reply = line("alice", "yes, it's green", isHighlight: true)
        let text = label(reply, showsTime: true) {
            $0.reply = .resolved(parent)
            $0.reactions = [ReactionSummary(emoji: "👍", nicks: ["bob", "doug"], includesSelf: true)]
            $0.selfNick = "doug"
        }
        #expect(text == "alice, yes, it's green, mentions you, replying to bob: did the build pass?, 2 reactions: 👍 from you and bob, \(spokenTime)")
    }

    // MARK: Events

    /// What happened first, the time last, and a join's user@host left out.
    @Test func anEventSaysWhatHappenedThenWhen() {
        let join = line("dee", "dee (~d@host.example) joined #vela", kind: .join, userHost: "~d@host.example")
        #expect(label(join, showsTime: true) == "dee joined #vela, \(spokenTime)")
        #expect(label(join) == "dee joined #vela")
        let part = line("dee", "dee left #vela (bye)", kind: .part, userHost: "~d@host.example")
        #expect(label(part) == "dee left #vela (bye)")
        let topic = line("alice", "alice changed the topic to \u{02}Release day\u{02}", kind: .topic)
        #expect(label(topic, showsTime: true) == "alice changed the topic to Release day, \(spokenTime)")
    }

    /// The note a channel gets when it's rejoined on a network that can't
    /// send what was missed reads as the sentence it is.
    @Test func theReconnectNoteReadsAsItsWritten() {
        let note = line(nil, NetworkSession.reconnectedNote(after: 125), kind: .info)
        #expect(label(note) == "Reconnected after 2 minutes; messages from then may be missing")
        #expect(label(note, showsTime: true) == "Reconnected after 2 minutes; messages from then may be missing, \(spokenTime)")
    }

    // MARK: The label for a row

    @Test func theControllerAddsTheReplyReactionsAndTranslation() {
        let session = NetworkSession(config: NetworkConfig(name: "Test", host: "irc.test", nick: "doug"), database: nil)
        session.capabilities.insert("message-tags")
        let buffer = BufferModel(id: BufferID(networkID: UUID(), foldedName: "#vela"), name: "#vela", kind: .channel)
        let controller = MessageListController(buffer: buffer, session: session)
        let parent = line("bob", "did the build pass?")
        let reply = line("alice", "yes")
        buffer.setReaction(msgid: reply.msgid!, nick: "doug", emoji: "👍", active: true)
        let item = LineItem(line: reply, isContinuation: false, reply: .resolved(parent))
        let spanish = Locale.Language(identifier: "es")
        let description = controller.accessibility(for: item, translation: .translated(text: "sí", source: spanish), showsTime: false)
        #expect(description.reply == .resolved(parent))
        #expect(description.translation == .translated("sí", from: spanish))
        #expect(description.reactions.map(\.emoji) == ["👍"])
        #expect(description.selfNick == "doug")
        #expect(controller.accessibilityLabel(for: item, translation: nil, showsTime: false)
            == "alice, yes, replying to bob: did the build pass?, 1 reaction: 👍 from you")
        // A hidden translation says nothing; a deleted message has nothing around it.
        #expect(controller.accessibility(for: item, translation: .hidden, showsTime: false).translation == nil)
        var deleted = item
        deleted.line.isRedacted = true
        #expect(controller.accessibility(for: deleted, translation: nil, showsTime: false).reactions.isEmpty)
    }

    /// The custom layout's `{mode}` and `{account}`: a row looks its sender
    /// up only while the format shows them, says their status in words,
    /// and runs again when it changes, alone.
    @Test func theControllerLooksSendersUpForACustomFormat() throws {
        let session = NetworkSession(config: NetworkConfig(name: "Test", host: "irc.test", nick: "doug"), database: nil)
        let buffer = BufferModel(id: BufferID(networkID: UUID(), foldedName: "#vela"), name: "#vela", kind: .channel)
        buffer.setMember(Member(nick: "Alice", prefixes: "@+", account: "alice_dev"), forKey: "alice")
        buffer.setMember(Member(nick: "bob"), forKey: "bob")
        buffer.setMember(Member(nick: "doug", prefixes: "+"), forKey: "doug")
        let alice = line("ALICE", "hello")
        var tagged = line("bob", "tagged")
        tagged.account = "bobby"
        let bob = line("bob", "hi")
        let mine = line("doug", "hey", isSelf: true)
        buffer.insertSorted([alice, tagged, bob, mine])
        let controller = MessageListController(buffer: buffer, session: session)

        // The format shows neither: nothing is looked up.
        controller.prepareSenders(nil, statusCount: buffer.memberStatusCount)
        #expect(controller.sender(of: alice) == .unknown)

        let lookup = MessageListController.SenderLookup(
            showsMode: true, showsAccount: true, caseMapping: .rfc1459, modes: ["@": "o", "+": "v"], selfAccount: "doug"
        )
        controller.prepareSenders(lookup, statusCount: buffer.memberStatusCount)
        #expect(controller.sender(of: alice) == MessageSender(mode: "@", rank: "operator", account: "alice_dev"))
        #expect(controller.sender(of: tagged) == MessageSender(account: "bobby"), "the line's own account tag first")
        #expect(controller.sender(of: bob) == MessageSender())
        #expect(controller.sender(of: mine) == MessageSender(mode: "+", rank: "voiced", account: "doug"), "your own account")
        var onlyMode = lookup
        onlyMode.showsAccount = false
        controller.prepareSenders(onlyMode, statusCount: buffer.memberStatusCount)
        #expect(controller.sender(of: alice) == MessageSender(mode: "@", rank: "operator"))
        controller.prepareSenders(lookup, statusCount: buffer.memberStatusCount)

        // VoiceOver says the rank, never the symbol.
        let item = LineItem(line: alice, isContinuation: false, reply: nil)
        #expect(controller.accessibilityLabel(for: item, translation: nil, showsTime: false, sender: controller.sender(of: alice))
            == "ALICE, operator, hello, logged in as alice_dev")

        // Bob is voiced: only his rows run again.
        func stamp(_ line: ChatLine) -> Int { controller.textStamp(for: .line(LineItem(line: line, isContinuation: false, reply: nil))) }
        #expect([alice, tagged, bob, mine].map(stamp) == [0, 0, 0, 0])
        buffer.updateMember(forKey: "bob") { $0.prefixes = "+" }
        controller.prepareSenders(lookup, statusCount: buffer.memberStatusCount)
        #expect(stamp(alice) == 0 && stamp(mine) == 0)
        #expect(stamp(bob) != 0 && stamp(tagged) == stamp(bob))
        #expect(controller.sender(of: bob).rank == "voiced")
        // Away changes nothing they show.
        let before = (buffer.memberStatusCount, controller.textStampRevision)
        buffer.updateMember(forKey: "alice") { $0.isAway = true }
        controller.prepareSenders(lookup, statusCount: buffer.memberStatusCount)
        #expect((buffer.memberStatusCount, controller.textStampRevision) == before)
        // Everyone at once (they left): every row that shows them as they
        // are now runs again, here all of them (none recorded a status).
        let stamps = [alice, tagged, bob, mine].map(stamp)
        buffer.removeAllMembers()
        controller.prepareSenders(lookup, statusCount: buffer.memberStatusCount)
        #expect(zip(stamps, [alice, tagged, bob, mine].map(stamp)).allSatisfy { $0 != $1 })
        #expect(controller.sender(of: alice) == MessageSender(), "gone, so no status")
    }

    /// `{mode}` shows the status a line came with (`ChatLine.senderStatus`)
    /// before its sender's status now, and VoiceOver says the one shown. A
    /// change in someone's status runs again only their rows that show it
    /// as it is now: lines that recorded nothing, or came without an
    /// account while the format shows one.
    @Test func aStatusRecordedAsTheLineCameComesFirst() throws {
        let session = NetworkSession(config: NetworkConfig(name: "Test", host: "irc.test", nick: "doug"), database: nil)
        let buffer = BufferModel(id: BufferID(networkID: UUID(), foldedName: "#vela"), name: "#vela", kind: .channel)
        buffer.setMember(Member(nick: "alice", prefixes: "+", account: "alice"), forKey: "alice")
        var opped = line("alice", "when she was an operator")
        opped.senderStatus = "@"
        var plain = line("alice", "when she had none")
        plain.senderStatus = ""
        var signed = line("alice", "with her account")
        signed.senderStatus = "@"
        signed.account = "alice"
        let old = line("alice", "from before it was recorded")
        let lines = [opped, plain, signed, old]
        buffer.insertSorted(lines)
        let controller = MessageListController(buffer: buffer, session: session)
        let mode = MessageListController.SenderLookup(
            showsMode: true, showsAccount: false, caseMapping: .rfc1459, modes: ["@": "o", "+": "v"], selfAccount: nil
        )
        controller.prepareSenders(mode, statusCount: buffer.memberStatusCount)
        #expect(controller.sender(of: opped) == MessageSender(mode: "@", rank: "operator"))
        #expect(controller.sender(of: plain) == MessageSender(), "none, when it came")
        #expect(controller.sender(of: old) == MessageSender(mode: "+", rank: "voiced"), "hers now")

        // VoiceOver says the status shown.
        func spoken(_ line: ChatLine) -> String {
            controller.accessibilityLabel(
                for: LineItem(line: line, isContinuation: false, reply: nil), translation: nil, showsTime: false, sender: controller.sender(of: line)
            )
        }
        #expect(spoken(opped) == "alice, operator, when she was an operator")
        #expect(spoken(plain) == "alice, when she had none")
        #expect(spoken(old) == "alice, voiced, from before it was recorded")

        // She's made an operator: only the line that recorded nothing runs
        // again.
        func stamp(_ line: ChatLine) -> Int { controller.textStamp(for: .line(LineItem(line: line, isContinuation: false, reply: nil))) }
        var stamps = lines.map(stamp)
        buffer.updateMember(forKey: "alice") { $0.prefixes = "@" }
        controller.prepareSenders(mode, statusCount: buffer.memberStatusCount)
        #expect(zip(stamps, lines.map(stamp)).map { $0 != $1 } == [false, false, false, true])
        #expect(controller.sender(of: old).mode == "@")
        #expect(controller.sender(of: plain).mode == "")

        // She leaves: the recorded statuses stay, and only that line runs
        // again, without a new text generation.
        stamps = lines.map(stamp)
        let generation = controller.textGeneration
        buffer.removeMember(forKey: "alice")
        controller.prepareSenders(mode, statusCount: buffer.memberStatusCount)
        #expect(zip(stamps, lines.map(stamp)).map { $0 != $1 } == [false, false, false, true])
        #expect(controller.sender(of: opped).mode == "@")
        #expect(controller.sender(of: old) == MessageSender())
        stamps = lines.map(stamp)
        buffer.removeAllMembers()
        buffer.replaceMembers(["alice": Member(nick: "alice", prefixes: "+", account: "alice")])
        controller.prepareSenders(mode, statusCount: buffer.memberStatusCount)
        #expect(zip(stamps, lines.map(stamp)).map { $0 != $1 } == [false, false, false, true], "a burst too")
        #expect(controller.textGeneration == generation)

        // With `{account}` too, a line that came without one follows hers.
        let both = MessageListController.SenderLookup(
            showsMode: true, showsAccount: true, caseMapping: .rfc1459, modes: ["@": "o", "+": "v"], selfAccount: nil
        )
        controller.prepareSenders(both, statusCount: buffer.memberStatusCount)
        #expect(controller.sender(of: opped) == MessageSender(mode: "@", rank: "operator", account: "alice"))
        stamps = lines.map(stamp)
        buffer.updateMember(forKey: "alice") { $0.account = "alice_dev" }
        controller.prepareSenders(both, statusCount: buffer.memberStatusCount)
        #expect(zip(stamps, lines.map(stamp)).map { $0 != $1 } == [true, true, false, true])
        #expect(controller.sender(of: opped) == MessageSender(mode: "@", rank: "operator", account: "alice_dev"))
        #expect(controller.sender(of: signed) == MessageSender(mode: "@", rank: "operator", account: "alice"), "its own, both")
    }

    // MARK: Actions

    private func context(_ change: (inout MessageActionContext) -> Void) -> MessageActionContext {
        var context = MessageActionContext(nick: "alice")
        context.canReply = true
        context.canReact = true
        context.opensReactionPicker = true
        context.frequentReactions = ["❤️", "🎉", "👍"]
        context.isConnected = true
        change(&context)
        return context
    }

    @Test func aMessageOffersWhatItsMenusDo() {
        let link = URL(string: "https://example.com/build")!
        let names = MessageAccessibility.actions(context {
            $0.repliesToLoadedMessage = true
            $0.translation = .offered
            $0.links = [(link, "https://example.com/build"), (URL(string: "irc://irc.test/%23vela")!, "#vela")]
            $0.webLinks = [link]
        }).map(\.name)
        #expect(names == [
            "Reply", "React with ❤️", "React with 🎉", "React with 👍", "Add Reaction",
            "Show Original Message", "Translate", "Copy Text",
            "Open https://example.com/build", "Open #vela", "Copy Link",
            "Copy Nick", "Message alice", "Whois alice", "Actions for alice…",
        ])
    }

    @Test func yourOwnMessageOffersDeleteNotMessageOrWhois() {
        let names = MessageAccessibility.actions(context {
            $0.nick = "doug"
            $0.isSelf = true
            $0.canDelete = true
            $0.canReact = false
        }).map(\.name)
        #expect(names == ["Reply", "Copy Text", "Copy Nick", "Actions for doug…", "Delete Message"])
    }

    @Test func reactionsAreAddedOrTakenBack() {
        let actions = MessageAccessibility.reactionActions(
            existing: [
                ReactionSummary(emoji: "🎉", nicks: ["doug"], includesSelf: true),
                ReactionSummary(emoji: "👀", nicks: ["bob"], includesSelf: false),
            ],
            frequent: ["❤️", "🎉", "👍"]
        )
        #expect(actions == [.removeReaction("🎉"), .react("👀"), .react("❤️"), .react("👍")])
        #expect(actions.map(\.name) == ["Remove 🎉", "React with 👀", "React with ❤️", "React with 👍"])
    }

    @Test func aTranslationsActionsFollowItsState() {
        func names(_ translation: MessageActionContext.Translation) -> [String] {
            MessageAccessibility.actions(context {
                $0.canReply = false
                $0.canReact = false
                $0.nick = nil
                $0.translation = translation
            }).map(\.name)
        }
        #expect(names(.none) == ["Copy Text"])
        #expect(names(.offered) == ["Translate", "Copy Text"])
        #expect(names(.translating) == ["Hide Translation", "Copy Text"])
        #expect(names(.translated) == ["Translate Again", "Hide Translation", "Copy Text"])
        #expect(names(.failed) == ["Try Again", "Hide Translation", "Copy Text"])
    }

    /// iPhone and iPad: Select Text and Share Link; several links are
    /// named, and one posted twice is offered once.
    @Test func linksAreNamedWhenThereAreSeveral() {
        let one = URL(string: "https://example.com/one")!
        let two = URL(string: "https://example.org/two")!
        let names = MessageAccessibility.actions(context {
            $0.canReply = false
            $0.canReact = false
            $0.nick = nil
            $0.selectsText = true
            $0.sharesLinks = true
            $0.links = [(one, one.absoluteString), (two, two.absoluteString), (one, one.absoluteString)]
            $0.webLinks = [one, two, one]
        }).map(\.name)
        #expect(names == [
            "Copy Text", "Select Text",
            "Open https://example.com/one", "Open https://example.org/two",
            "Copy Link example.com/one", "Share Link example.com/one…",
            "Copy Link example.org/two", "Share Link example.org/two…",
        ])
    }

    @Test func aDeletedMessageOffersNothingToCopy() {
        let names = MessageAccessibility.actions(context {
            $0.isRedacted = true
            $0.canReact = false
            $0.repliesToLoadedMessage = true
            $0.webLinks = [URL(string: "https://example.com")!]
        }).map(\.name)
        #expect(names == ["Reply", "Copy Nick", "Message alice", "Whois alice", "Actions for alice…"])
    }

    // MARK: Rotors

    private func items(_ lines: [ChatLine]) -> DisplayItems {
        MessageDisplayCache().items(for: lines, options: MessageDisplayOptions())
    }

    private var rotorLines: [ChatLine] {
        var lines = [
            line("ann", "hello"),
            line("bob", "doug: look at https://example.com/build", isHighlight: true),
            line("cy", "cy (~c@host) joined #vela", kind: .join, userHost: "~c@host"),
            line("cy", "waves", kind: .action),
            line("alice", "topic is https://vela.example", kind: .topic),
            line("dee", "doug, ping", isHighlight: true),
        ]
        for index in lines.indices { lines[index].time = Self.time.addingTimeInterval(Double(index)) }
        return lines
    }

    @Test func rotorsListTheirMessagesOldestFirst() {
        let lines = rotorLines
        let items = items(lines)
        #expect(MessageRotor.messages.entries(in: items).map(\.label) == [
            "ann: hello", "bob: doug: look at https://example.com/build", "cy waves", "dee: doug, ping",
        ])
        #expect(MessageRotor.mentions.entries(in: items).map(\.id) == [lines[1].id, lines[5].id])
        // Links: messages and events with web links, named by the link.
        #expect(MessageRotor.links.entries(in: items).map(\.label) == ["bob: example.com/build", "vela.example"])
    }

    @Test func aRotorGoesFromOneOfItsRowsToTheNext() {
        let lines = rotorLines
        let items = items(lines)
        func index(of line: ChatLine) -> Int? { items.firstIndex { $0.id == .line(line.id) } }
        let first = index(of: lines[1])
        let second = index(of: lines[5])
        #expect(MessageRotor.mentions.next(from: nil, forward: true, in: items) == first)
        #expect(MessageRotor.mentions.next(from: first, forward: true, in: items) == second)
        #expect(MessageRotor.mentions.next(from: second, forward: true, in: items) == nil)
        #expect(MessageRotor.mentions.next(from: nil, forward: false, in: items) == second)
        #expect(MessageRotor.mentions.next(from: second, forward: false, in: items) == first)
        // Filtered by what's typed in the Mac's rotor menu.
        #expect(MessageRotor.messages.next(from: nil, forward: true, in: items, filter: "PING") == second)
        // The keyboard selects messages only, not a topic's link.
        let topic = index(of: lines[4])
        #expect(MessageRotor.links.next(from: first, forward: true, in: items) == topic)
        #expect(MessageRotor.links.next(from: first, forward: true, in: items, messagesOnly: true) == nil)
    }

    /// Worked out when asked, and kept until the lines change.
    @Test func rotorEntriesAreMadeOncePerChange() {
        let session = NetworkSession(config: NetworkConfig(name: "Test", host: "irc.test", nick: "doug"), database: nil)
        let buffer = BufferModel(id: BufferID(networkID: UUID(), foldedName: "#vela"), name: "#vela", kind: .channel)
        buffer.insertSorted(rotorLines)
        let controller = MessageListController(buffer: buffer, session: session)
        _ = controller.displayCache.items(for: buffer.lines, options: MessageDisplayOptions())
        #expect(controller.rotorEntriesMade == 0)
        #expect(controller.rotorEntries(.mentions).count == 2)
        #expect(controller.rotorEntries(.mentions).count == 2)
        #expect(controller.rotorEntriesMade == 1)
        var newer = line("eve", "doug!", isHighlight: true)
        newer.time = Self.time.addingTimeInterval(100)
        buffer.insertSorted([newer])
        _ = controller.displayCache.items(for: buffer.lines, options: MessageDisplayOptions())
        #expect(controller.rotorEntries(.mentions).count == 3)
        #expect(controller.rotorEntriesMade == 2)
    }

    // MARK: Saying new mentions

    @Test func newMentionsAreTrackedAsTheyArrive() {
        let earlier = [line("ann", "hello")]
        var tracker = LineTracker(lines: earlier)
        let mention = line("bob", "doug: ping", isHighlight: true)
        let mine = line("doug", "doug here", isSelf: true, isHighlight: true)
        let plain = line("cy", "hi")
        let replayed = line("dee", "doug: old news", isHighlight: true, isHistory: true)
        let change = tracker.update(earlier + [mention, mine, plain, replayed])
        #expect(change.mentions.map(\.id) == [mention.id])
        // Nothing new: nothing to say.
        #expect(tracker.update(earlier + [mention, mine, plain, replayed]).mentions.isEmpty)
        // History inserted above isn't new.
        var older = line("eve", "doug: from yesterday", isHighlight: true)
        older.time = Self.time.addingTimeInterval(-86_400)
        #expect(tracker.update([older] + earlier + [mention, mine, plain, replayed]).mentions.isEmpty)
    }

    @Test func mentionsAreSaidOnlyWhenAskedForAndRead() {
        let mention = line("alice", "hey doug, the build is \u{02}green\u{02}", isHighlight: true)
        func text(isOn: Bool = true, voiceOver: Bool = true, reading: Bool = true) -> String? {
            MentionAnnouncement.text(for: [mention], isOn: isOn, isVoiceOverRunning: voiceOver, isReading: reading)
        }
        #expect(text() == "alice: hey doug, the build is green")
        #expect(text(isOn: false) == nil)
        #expect(text(voiceOver: false) == nil)
        #expect(text(reading: false) == nil)
        // Not your own, not history, not a line that isn't a mention.
        for line in [
            line("doug", "doug!", isSelf: true, isHighlight: true),
            line("bob", "doug!", isHighlight: true, isHistory: true),
            line("bob", "hello"),
            line("bob", "doug (~d@h) joined", kind: .join, isHighlight: true),
        ] {
            #expect(MentionAnnouncement.text(for: [line], isOn: true, isVoiceOverRunning: true, isReading: true) == nil)
        }
    }

    @Test func severalMentionsAreSaidTogether() {
        let lines = [
            line("alice", "doug?", isHighlight: true),
            line("bob", "waves at doug", kind: .action, isHighlight: true),
            line("cy", "doug, ping", isHighlight: true),
            line("dee", "doug!!", isHighlight: true),
            line("eve", "doug", isHighlight: true),
        ]
        #expect(MentionAnnouncement.text(for: Array(lines.prefix(3)), isOn: true, isVoiceOverRunning: true, isReading: true)
            == "alice: doug? bob waves at doug. cy: doug, ping")
        #expect(MentionAnnouncement.text(for: lines, isOn: true, isVoiceOverRunning: true, isReading: true)
            == "alice: doug? bob waves at doug. cy: doug, ping. And 2 more mentions")
    }

    /// With tiles, the mentions in a tile on screen that isn't the active
    /// one are said with its conversation's name first; the active tile's
    /// as they always were, and nothing for a tile folded out of sight.
    @Test func aTileThatIsntActiveNamesItsConversation() throws {
        let mention = line("alice", "hey doug, the build is green", isHighlight: true)
        #expect(MentionAnnouncement.text(for: [mention], isOn: true, isVoiceOverRunning: true, isReading: true, conversation: "#swift")
            == "#swift: alice: hey doug, the build is green")
        let more = [mention, line("bob", "waves at doug", kind: .action, isHighlight: true)]
        #expect(MentionAnnouncement.text(for: more, isOn: true, isVoiceOverRunning: true, isReading: true, conversation: "#swift")
            == "#swift: alice: hey doug, the build is green. bob waves at doug")
        #expect(MentionAnnouncement.text(for: [mention], isOn: true, isVoiceOverRunning: true, isReading: false, conversation: "#swift") == nil)

        let app = AppModel.demo()
        let session = try #require(app.sessions.first { $0.displayName == "Libera.Chat" })
        let vela = try #require(session.buffer(named: "#vela"))
        let swift = try #require(session.buffer(named: "#swift"))
        app.isWindowActive = true
        app.select(vela)
        // One conversation on screen: no name.
        #expect(MentionAnnouncer.conversationName(for: vela, in: session, app: app) == nil)
        #expect(app.split(.trailing, showing: swift) != nil)
        #expect(app.activateTile(number: 1))
        // Two tiles, #vela's active: #swift's mentions are named.
        #expect(MentionAnnouncer.conversationName(for: vela, in: session, app: app) == nil)
        #expect(MentionAnnouncer.conversationName(for: swift, in: session, app: app) == "#swift")
        #expect(app.activateTile(number: 2))
        #expect(MentionAnnouncer.conversationName(for: vela, in: session, app: app) == "#vela")
        #expect(MentionAnnouncer.conversationName(for: swift, in: session, app: app) == nil)
        // Folded to one, #vela isn't on screen: it isn't read, so nothing
        // is said for it (`isReading`), and #swift alone isn't named.
        app.setTilesFolded(true)
        #expect(!app.isBufferVisible(vela.id))
        #expect(MentionAnnouncer.conversationName(for: swift, in: session, app: app) == nil)
    }
}
