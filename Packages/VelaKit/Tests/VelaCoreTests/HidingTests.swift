// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing
@testable import VelaCore
import VelaIRC
import VelaStore

// The word filter (`chat.hiddenWords`), messages hidden by hand, and
// ignoring someone (Vela's block): what's matched, and what a hidden or
// ignored line never does (notify, count as unread, go to Activity).

@Suite("The word filter")
struct HiddenWordsFilterTests {
    @Test func anEmptyListHidesNothing() {
        let filter = HiddenWordsFilter(words: [])
        #expect(filter.isEmpty)
        #expect(!filter.matches("anything at all"))
        #expect(HiddenWordsFilter(words: ["", "   "]).isEmpty)
    }

    @Test func caseAndAccentsDontMatter() {
        let filter = HiddenWordsFilter(words: ["Café"])
        #expect(filter.matches("meet at the cafe"))
        #expect(filter.matches("THE CAFÉ IS OPEN"))
        #expect(filter.matches("café"))
        let plain = HiddenWordsFilter(words: ["naive"])
        #expect(plain.matches("that's a bit Naïve"))
    }

    @Test func onlyWholeWords() {
        let filter = HiddenWordsFilter(words: ["cat"])
        #expect(filter.matches("my cat."))
        #expect(filter.matches("cat"))
        #expect(filter.matches("(cat)"))
        #expect(!filter.matches("category"))
        #expect(!filter.matches("concat"))
        #expect(!filter.matches("cat_food"))
        #expect(!filter.matches("cat2"))
    }

    @Test func phrasesMatchAcrossAnySpaces() {
        let filter = HiddenWordsFilter(words: ["spoiler  alert"])
        #expect(filter.words == ["spoiler  alert"])
        #expect(filter.matches("big SPOILER alert here"))
        #expect(filter.matches("spoiler    alert"))
        #expect(!filter.matches("spoiler, alert"))
        #expect(!filter.matches("spoilers alert"))
    }

    @Test func formattingCodesDontHideAWord() {
        let filter = HiddenWordsFilter(words: ["scam"])
        #expect(filter.matches("total \u{02}scam\u{02} link"))
        #expect(filter.matches("\u{03}04sc\u{0F}am"))
    }

    @Test func wordsWithPunctuationAtTheEnds() {
        let filter = HiddenWordsFilter(words: [":)", "c++"])
        #expect(filter.matches("hi:)"))
        #expect(filter.matches("I like c++ a lot"))
        #expect(!filter.matches("I like c+ a lot"))
    }

    @Test func otherScripts() {
        let filter = HiddenWordsFilter(words: ["привет", "ｓｐａｍ"])
        #expect(filter.matches("ну ПРИВЕТ всем"))
        #expect(!filter.matches("приветствую"))
        // Full-width letters fold to their plain forms.
        #expect(filter.matches("buy spam now"))
    }

    @Test func wordsAreTidiedAndComparedAsSet() {
        #expect(HiddenWordsFilter.normalized("  two   words ") == "two words")
        #expect(HiddenWordsFilter.normalized(" \n ") == nil)
        #expect(HiddenWordsFilter(words: ["a", "b"]) == HiddenWordsFilter(words: ["a", "b"]))
        #expect(HiddenWordsFilter(words: ["a"]) != HiddenWordsFilter(words: ["a", "b"]))
    }
}

@Suite("Hiding lines")
struct LineHidingTests {
    private func line(_ nick: String, _ text: String, msgid: String? = nil, isSelf: Bool = false, kind: ChatLineKind = .message) -> ChatLine {
        ChatLine(msgid: msgid, kind: kind, nick: nick, userHost: "\(nick)@host", text: text, isSelf: isSelf)
    }

    @Test func yourOwnLinesAreNeverHiddenOrIgnored() {
        let hiding = LineHiding(ignore: IgnoreMatcher(masks: ["doug"]), words: HiddenWordsFilter(words: ["secret"]))
        let own = line("doug", "a secret", isSelf: true)
        #expect(!hiding.excludes(own))
        #expect(!hiding.isHidden(own))
        #expect(!hiding.isIgnored(own))
    }

    @Test func ignoredHiddenAndByHand() {
        let byHand = line("kenji", "fine", msgid: "m9")
        let hiding = LineHiding(
            ignore: IgnoreMatcher(masks: ["*!*@spam.host"]),
            words: HiddenWordsFilter(words: ["buy"]),
            hiddenMessages: [LineHiding.key(for: byHand)]
        )
        #expect(hiding.isIgnored(ChatLine(kind: .message, nick: "x", userHost: "x@spam.host", text: "hi")))
        #expect(!hiding.isIgnored(line("ada", "hi")))
        #expect(hiding.isHidden(line("ada", "Buy now")))
        #expect(hiding.isHidden(byHand))
        #expect(!hiding.isHidden(line("ada", "hello")))
        // Events are never hidden.
        #expect(!hiding.isHidden(line("ada", "buy", kind: .join)))
        #expect(LineHiding.none.isEmpty)
        #expect(!hiding.isEmpty)
    }

    @Test func aMessageHiddenByHandIsKnownByItsMsgid() {
        let id = UUID()
        #expect(LineHiding.key(msgid: "abc", id: id) == "msgid:abc")
        #expect(LineHiding.key(msgid: nil, id: id) == id.uuidString)
        // A bouncer's copy has another id but the same msgid.
        let copy = ChatLine(msgid: "abc", kind: .message, nick: "ada", text: "hi")
        #expect(LineHiding(hiddenMessages: ["msgid:abc"]).isHidden(copy))
    }
}

// MARK: - A session

@MainActor
private func makeSession(host: FakeHost = FakeHost()) -> (NetworkSession, FakeHost) {
    let session = NetworkSession(config: NetworkConfig(name: "Test", host: "irc.test", nick: "doug"), database: nil)
    session.host = host
    session.nick = "doug"
    session.connectionState = .connected
    var support = ISupport()
    support.apply(["PREFIX=(ov)@+", "CHANTYPES=#", "CASEMAPPING=rfc1459", "MODES=3"])
    session.isupport = support
    return (session, host)
}

@MainActor
private func feed(_ session: NetworkSession, _ lines: String...) {
    for line in lines { session.handle(.message(IRCMessage(line: line)!, batch: nil)) }
}

@MainActor
@Suite("Ignoring someone")
struct IgnoreSessionTests {
    @Test func theirTypingAndReactionsNeverArriveAndOpenNothing() throws {
        let (session, host) = makeSession()
        feed(session, ":doug!d@host JOIN #vela")
        session.execute(.ignore("troll"), in: session.serverBuffer)
        feed(
            session,
            "@+typing=active :troll!t@bad TAGMSG #vela",
            "@+typing=active :troll!t@bad TAGMSG doug",
            "@+draft/reply=m1;+draft/react=👎 :troll!t@bad TAGMSG #vela",
            ":troll!t@bad INVITE doug #trap"
        )
        let vela = try #require(session.buffer(named: "#vela"))
        #expect(vela.typingNicks.isEmpty)
        #expect(session.buffer(named: "troll") == nil, "no conversation opened")
        #expect(!session.serverBuffer.lines.contains { $0.kind == .invite })
        #expect(host.ignored.count == 1)
        // Someone else still can.
        feed(session, "@+typing=active :ada!a@host TAGMSG #vela")
        #expect(vela.typingNicks == ["ada"])
    }

    @Test func ignoringClearsTheirTypingAndUnreadAtOnce() throws {
        let (session, host) = makeSession()
        feed(
            session,
            ":doug!d@host JOIN #vela",
            ":troll!t@bad PRIVMSG #vela :one",
            ":troll!t@bad PRIVMSG #vela :doug: two",
            ":ada!a@host PRIVMSG #vela :hello",
            "@+typing=active :troll!t@bad TAGMSG #vela",
            ":troll!t@bad PRIVMSG doug :psst"
        )
        let vela = try #require(session.buffer(named: "#vela"))
        let query = try #require(session.buffer(named: "troll"))
        #expect(vela.unreadCount == 3)
        #expect(vela.highlightCount == 1)
        #expect(query.unreadCount == 1)
        #expect(vela.typingNicks == ["troll"])

        let target = session.userMenuTarget(nick: "troll", in: vela)
        session.perform(.ignore, on: [target], in: vela)
        #expect(vela.typingNicks.isEmpty)
        #expect(vela.unreadCount == 1, "ada's line is still unread")
        #expect(vela.highlightCount == 0)
        #expect(query.unreadCount == 0)
        #expect(query.highlightCount == 0)
        #expect(host.unreadChanges > 0)
        // Their lines stay, to come back when they're unignored.
        #expect(vela.lines.filter { $0.nick == "troll" }.count == 2)
        #expect(session.excludes(vela.lines.first { $0.nick == "troll" }!, in: vela))

        // New lines from them never arrive.
        feed(session, ":troll!t@bad PRIVMSG #vela :three")
        #expect(vela.lines.filter { $0.nick == "troll" }.count == 2)

        session.perform(.unignore, on: [session.userMenuTarget(nick: "troll", in: vela)], in: vela)
        #expect(!session.excludes(vela.lines.first { $0.nick == "troll" }!, in: vela))
        feed(session, ":troll!t@bad PRIVMSG #vela :four")
        #expect(vela.lines.last?.text == "four")
    }

    @Test func theMatcherIsMadeOnlyWhenTheMasksChange() {
        let (session, _) = makeSession()
        let before = session.ignoreMatcher
        session.behaviorDidChange()
        #expect(session.ignoreMatcher == before)
        session.execute(.ignore("troll"), in: session.serverBuffer)
        #expect(session.ignoreMatcher.masks == ["troll"])
    }
}

@MainActor
@Suite("Hidden messages in a session")
struct HiddenMessageSessionTests {
    @Test func aHiddenMessageIsKeptButNeverNotifiesOrCounts() throws {
        let host = FakeHost()
        host.lineHiding = LineHiding(words: HiddenWordsFilter(words: ["spoiler"]))
        let (session, _) = makeSession(host: host)
        feed(
            session,
            ":doug!d@host JOIN #vela",
            ":ada!a@host PRIVMSG #vela :doug: SPOILER the butler did it",
            ":ada!a@host PRIVMSG doug :a spoiler for you",
            ":ada!a@host PRIVMSG #vela :doug: no spoilers here"
        )
        let vela = try #require(session.buffer(named: "#vela"))
        let query = try #require(session.buffer(named: "ada"))
        #expect(vela.lines.filter { $0.kind == .message }.count == 2, "kept, to show collapsed")
        #expect(vela.unreadCount == 1)
        #expect(vela.highlightCount == 1)
        #expect(query.unreadCount == 0)
        #expect(host.notable.map(\.text) == ["doug: no spoilers here"])
    }

    @Test func markingReadUpToAMessageCountsNoHiddenOnes() throws {
        let host = FakeHost()
        let (session, _) = makeSession(host: host)
        feed(
            session,
            ":doug!d@host JOIN #vela",
            ":ada!a@host PRIVMSG #vela :one",
            ":ada!a@host PRIVMSG #vela :spoiler two",
            ":ada!a@host PRIVMSG #vela :three"
        )
        let vela = try #require(session.buffer(named: "#vela"))
        #expect(vela.unreadCount == 3)
        let previous = host.lineHiding
        host.lineHiding = LineHiding(words: HiddenWordsFilter(words: ["spoiler"]))
        session.hidingDidGrow(from: previous, to: host.lineHiding)
        #expect(vela.unreadCount == 2)
        session.markRead(vela, upTo: vela.lines[1].time)
        #expect(vela.unreadCount <= 2)
    }

    @Test func hidingMoreOnlyDiscountsWhatWasCounted() throws {
        let host = FakeHost()
        host.lineHiding = LineHiding(words: HiddenWordsFilter(words: ["alpha"]))
        let (session, _) = makeSession(host: host)
        feed(
            session,
            ":doug!d@host JOIN #vela",
            ":ada!a@host PRIVMSG #vela :alpha",
            ":ada!a@host PRIVMSG #vela :beta",
            ":ada!a@host PRIVMSG #vela :gamma"
        )
        let vela = try #require(session.buffer(named: "#vela"))
        #expect(vela.unreadCount == 2)
        let previous = host.lineHiding
        host.lineHiding = LineHiding(words: HiddenWordsFilter(words: ["alpha", "beta"]))
        session.hidingDidGrow(from: previous, to: host.lineHiding)
        // alpha never counted; only beta comes off.
        #expect(vela.unreadCount == 1)
    }
}

// MARK: - The app

@MainActor
private final class Notifications: Notifier {
    var bodies: [String] = []
    func post(title: String, subtitle: String, body: String, bufferID: BufferID, line: LineReference?, playSound: Bool) {
        bodies.append(body)
    }
}

@MainActor
private struct AppFixture {
    let app: AppModel
    let session: NetworkSession
    let notifications: Notifications
    let record: LaunchRecord
    let folder: URL

    var vela: BufferModel { session.buffer(named: "#vela")! }

    func cleanup() { try? FileManager.default.removeItem(at: folder) }
}

@MainActor
private func makeApp(record: LaunchRecord = .inMemory()) throws -> AppFixture {
    let folder = FileManager.default.temporaryDirectory.appending(path: "VelaHiding-\(UUID().uuidString)", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let settings = SettingsStore(fileURL: folder.appending(path: "settings.json"), watchForChanges: false)
    settings.saveDelay = .seconds(60)
    let notifications = Notifications()
    let app = AppModel(
        settings: settings,
        networkStore: NetworkConfigStore(fileURL: folder.appending(path: "networks.json")),
        database: nil,
        keychain: .inMemory(),
        notifier: notifications,
        launchRecord: record
    )
    app.stopDockUpdates()
    let (session, _) = makeSession()
    app.installDemoSessions([session], selectsChannel: false)
    feed(session, ":doug!d@host JOIN #vela")
    return AppFixture(app: app, session: session, notifications: notifications, record: record, folder: folder)
}

@MainActor
@Suite("Hiding in the app", .serialized)
struct HidingAppTests {
    @Test func theFilterIsEmptyByDefaultAndCompiledOnChange() throws {
        let fixture = try makeApp()
        defer { fixture.cleanup() }
        #expect(fixture.app.settings[.chatHiddenWords].isEmpty)
        #expect(fixture.app.hiddenWords.isEmpty)
        #expect(fixture.app.lineHiding.isEmpty)
        #expect(fixture.app.addHiddenWord("  Spoiler   Alert ") == "Spoiler Alert")
        #expect(fixture.app.hiddenWords.words == ["Spoiler Alert"])
        // Again, in another case and with accents: not added twice.
        fixture.app.addHiddenWord("spoiler alert")
        #expect(fixture.app.settings[.chatHiddenWords] == ["Spoiler Alert"])
        #expect(fixture.app.addHiddenWord("  ") == nil)
    }

    @Test func aChangeMadeElsewhereIsPickedUp() async throws {
        let fixture = try makeApp()
        defer { fixture.cleanup() }
        fixture.app.settings[.chatHiddenWords] = ["boo"]
        try await waitUntil { fixture.app.hiddenWords.words == ["boo"] }
        #expect(fixture.app.hiddenWords.matches("BOO!"))
    }

    @Test func hiddenMentionsNeitherNotifyNorGoToActivity() throws {
        let fixture = try makeApp()
        defer { fixture.cleanup() }
        fixture.app.addHiddenWord("scam")
        feed(fixture.session, ":ada!a@host PRIVMSG #vela :doug: free scam coins")
        feed(fixture.session, ":ada!a@host PRIVMSG #vela :doug: hello")
        #expect(fixture.app.activity.entries.map(\.text) == ["doug: hello"])
        #expect(fixture.vela.highlightCount == 1)
    }

    @Test func hidingAWordTakesItsMentionsOutOfActivity() throws {
        let fixture = try makeApp()
        defer { fixture.cleanup() }
        feed(fixture.session, ":ada!a@host PRIVMSG #vela :doug: free scam coins")
        feed(fixture.session, ":ada!a@host PRIVMSG #vela :doug: hello")
        #expect(fixture.app.activity.entries.count == 2)
        #expect(fixture.vela.unreadCount == 2)
        fixture.app.addHiddenWord("SCAM")
        #expect(fixture.app.activity.entries.map(\.text) == ["doug: hello"])
        #expect(fixture.vela.unreadCount == 1)
    }

    @Test func ignoringSomeoneTakesTheirMentionsOutOfActivity() throws {
        let fixture = try makeApp()
        defer { fixture.cleanup() }
        feed(fixture.session, ":troll!t@bad PRIVMSG #vela :doug: you there?")
        feed(fixture.session, ":ada!a@host PRIVMSG #vela :doug: hello")
        #expect(fixture.app.activity.entries.count == 2)
        let target = fixture.session.userMenuTarget(nick: "troll", in: fixture.vela)
        fixture.session.perform(.ignore, on: [target], in: fixture.vela)
        #expect(fixture.app.activity.entries.map(\.nick) == ["ada"])
    }

    @Test func aMessageHiddenByHandStaysHidden() throws {
        let record = LaunchRecord.inMemory()
        let fixture = try makeApp(record: record)
        defer { fixture.cleanup() }
        feed(fixture.session, "@msgid=x1 :ada!a@host PRIVMSG #vela :doug: something rude")
        let line = try #require(fixture.vela.line(withMsgid: "x1"))
        #expect(fixture.app.activity.entries.count == 1)
        fixture.app.hideMessage(line)
        #expect(fixture.app.isHiddenByHand(line))
        #expect(fixture.app.activity.entries.isEmpty)
        #expect(fixture.vela.unreadCount == 0)
        #expect(record.hiddenMessages == ["msgid:x1"])
        #expect(fixture.session.excludes(line, in: fixture.vela))

        // Kept for the next launch.
        let next = try makeApp(record: record)
        defer { next.cleanup() }
        #expect(next.app.isHiddenByHand(line))

        fixture.app.unhideMessage(line)
        #expect(!fixture.app.isHiddenByHand(line))
        #expect(record.hiddenMessages.isEmpty)
    }

    @Test func onlyTheNewestHiddenMessagesAreKept() {
        let record = LaunchRecord.inMemory()
        record.hiddenMessages = (0..<(LaunchRecord.hiddenMessageLimit + 5)).map { "msgid:\($0)" }
        #expect(record.hiddenMessages.count == LaunchRecord.hiddenMessageLimit)
        #expect(record.hiddenMessages.first == "msgid:5")
    }
}
