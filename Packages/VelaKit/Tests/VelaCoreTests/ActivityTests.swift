// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing
@testable import VelaCore
import VelaIRC
import VelaStore

// MARK: - Helpers

/// A session host that keeps what sessions tell Activity.
@MainActor
private final class ActivityHost: SessionHost {
    struct Recorded {
        let line: ChatLine
        let bufferID: BufferID
        let reason: ActivityReason
        let word: String?
    }

    var visible: BufferID?
    var behavior = SessionBehavior()
    var recorded: [Recorded] = []
    var reads: [(bufferID: BufferID, time: Date)] = []
    var notable = 0

    func clientConfig(for session: NetworkSession) -> IRCClientConfig { IRCClientConfig(host: "irc.test", nick: session.config.nick) }
    func isBufferVisible(_ id: BufferID) -> Bool { visible == id }
    func activeBuffer(in session: NetworkSession) -> BufferModel? { nil }
    func session(_ session: NetworkSession, didReceiveNotable line: ChatLine, in buffer: BufferModel) { notable += 1 }
    func session(_ session: NetworkSession, didUpdateBouncerNetworks networks: [BouncerNetwork]) {}
    func sessionDidChangeConfig(_ session: NetworkSession) {}
    func sessionDidChangeUnreadCounts(_ session: NetworkSession) {}

    func session(_ session: NetworkSession, didReceiveActivity line: ChatLine, in buffer: BufferModel, reason: ActivityReason, matchedWord: String?) {
        recorded.append(Recorded(line: line, bufferID: buffer.id, reason: reason, word: matchedWord))
    }

    func session(_ session: NetworkSession, didMarkRead buffer: BufferModel, upTo time: Date) {
        reads.append((buffer.id, time))
    }
}

/// Posts nothing; remembers what it was asked to post.
@MainActor
private final class RecordingNotifier: Notifier {
    var lines: [LineReference?] = []
    func post(title: String, subtitle: String, body: String, bufferID: BufferID, line: LineReference?, playSound: Bool) {
        lines.append(line)
    }
}

private let base = Date(timeIntervalSince1970: 1_800_000_000)

private func stamp(_ date: Date) -> String {
    let formatter = ISO8601DateFormatter()
    formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    return formatter.string(from: date)
}

@MainActor
private func configure(_ session: NetworkSession) {
    session.nick = "doug"
    session.connectionState = .connected
    var support = ISupport()
    support.apply(["PREFIX=(ov)@+", "CHANTYPES=#", "CASEMAPPING=rfc1459"])
    session.isupport = support
}

@MainActor
private func feed(_ session: NetworkSession, _ lines: String..., batch: IRCBatch? = nil) {
    for line in lines { session.handle(.message(IRCMessage(line: line)!, batch: batch)) }
}

/// A chathistory batch for `target` with `lines`, as `(seconds after base, nick, text)`.
@MainActor
private func replay(_ session: NetworkSession, _ target: String, id: String = "b1", _ lines: [(Double, String, String)]) {
    let batch = IRCBatch(id: id, type: "chathistory", params: [target], parentID: nil)
    session.handle(.batchStarted(batch))
    for (index, line) in lines.enumerated() {
        feed(session, "@time=\(stamp(base.addingTimeInterval(line.0)));msgid=\(id)-\(index);batch=\(id) :\(line.1)!u@host PRIVMSG \(target) :\(line.2)", batch: batch)
    }
    session.handle(.batchEnded(batch))
}

/// A session in #vela and #swift, hosted by `host` (sessions hold their
/// host weakly: keep it).
@MainActor
private func makeSession(_ host: ActivityHost) -> NetworkSession {
    let session = NetworkSession(config: NetworkConfig(name: "Libera.Chat", host: "irc.test", nick: "doug"), database: nil)
    session.host = host
    configure(session)
    feed(session, ":doug!d@host JOIN #vela", ":doug!d@host JOIN #swift")
    return session
}

// MARK: - Recording

/// What sessions tell Activity: mentions, highlight words and replies to
/// you in channels you weren't looking at, or replayed after where you'd read.
@MainActor
@Suite("Activity: what's recorded")
struct ActivityRecordingTests {
    @Test func aMentionOffScreenIsRecorded() throws {
        let host = ActivityHost()
        let session = makeSession(host)
        feed(session, "@msgid=m1 :ada!a@host PRIVMSG #vela :doug: the build is green")
        let recorded = try #require(host.recorded.first)
        #expect(host.recorded.count == 1)
        #expect(recorded.bufferID == session.buffer(named: "#vela")?.id)
        #expect(recorded.reason == .nick)
        #expect(recorded.word == nil)
        #expect(recorded.line.msgid == "m1")
        #expect(host.notable == 1)
    }

    @Test func aMentionInTheChannelOnScreenIsNot() throws {
        let host = ActivityHost()
        let session = makeSession(host)
        host.visible = session.buffer(named: "#vela")?.id
        feed(session, ":ada!a@host PRIVMSG #vela :doug: look at this")
        #expect(session.buffer(named: "#vela")?.lines.last?.isHighlight == true)
        #expect(host.recorded.isEmpty)
        // Somewhere else, it is.
        feed(session, ":ada!a@host PRIVMSG #swift :doug: and this")
        #expect(host.recorded.count == 1)
    }

    @Test func ownLinesPrivateMessagesKicksAndTheConsoleAreNeverRecorded() throws {
        let host = ActivityHost()
        let session = makeSession(host)
        feed(session,
             ":doug!d@host PRIVMSG #vela :doug: a note to self",
             ":ada!a@host PRIVMSG doug :hey doug, got a minute?",
             ":ada!a@host NOTICE doug :doug, a notice",
             ":irc.test NOTICE doug :doug, welcome to the server",
             ":NickServ!s@services NOTICE doug :doug is registered",
             ":ada!a@host INVITE doug #secret",
             ":ada!a@host KICK #swift doug :doug, out")
        #expect(session.buffer(named: "ada")?.highlightCount == 1)
        #expect(session.buffer(named: "#swift")?.lines.last?.kind == .kick)
        #expect(host.recorded.isEmpty)
    }

    @Test func highlightWordsSayWhichWordAsWritten() throws {
        let host = ActivityHost()
        host.behavior.highlightWords = ["deploy"]
        let session = makeSession(host)
        session.config.highlightWords = ["release"]
        session.behaviorDidChange()
        feed(session,
             ":ada!a@host PRIVMSG #vela :Deploy is done",
             ":ada!a@host PRIVMSG #vela :the RELEASE notes are up",
             ":ada!a@host PRIVMSG #vela :deploy it, doug")
        #expect(host.recorded.map(\.reason) == [.word, .word, .nick])
        #expect(host.recorded.map(\.word) == ["Deploy", "RELEASE", nil])
    }

    @Test func theMatcherSaysWhatMatched() {
        let matcher = HighlightMatcher(nick: "doug", words: ["vela", "deploy now"])
        #expect(matcher.match("hey doug") == .nick)
        #expect(matcher.match("Vela 1.6 is out") == .word("Vela"))
        #expect(matcher.match("we'll DEPLOY NOW") == .word("DEPLOY NOW"))
        // Your nick anywhere wins over a word before it.
        #expect(matcher.match("vela time, Doug") == .nick)
        #expect(matcher.match("doughnuts and velaro") == nil)
        #expect(HighlightMatcher(nick: "", words: ["vela"]).match("Vela!") == .word("Vela"))
        #expect(HighlightMatcher(nick: "doug", words: []).match("vela") == nil)
        #expect(HighlightMatcher(nick: "", words: []).match("anything") == nil)
    }

    /// Global highlight words come from the host, which a session is made
    /// without: setting it brings them in.
    @Test func settingTheHostBringsItsWords() {
        let host = ActivityHost()
        host.behavior.highlightWords = ["deploy"]
        let session = NetworkSession(config: NetworkConfig(name: "Libera.Chat", host: "irc.test", nick: "doug"), database: nil)
        #expect(!session.highlightMatcher.matches("deploy now"))
        session.host = host
        #expect(session.highlightMatcher.matches("deploy now"))
    }

    // MARK: Replies

    @Test func aReplyToYourLineIsAMention() throws {
        let host = ActivityHost()
        let session = makeSession(host)
        let vela = try #require(session.buffer(named: "#vela"))
        feed(session,
             "@msgid=own :doug!d@host PRIVMSG #vela :anyone up for a review?",
             "@msgid=r1;+draft/reply=own :ada!a@host PRIVMSG #vela :sure, send it over",
             "@msgid=theirs :bob!b@host PRIVMSG #vela :lunch?",
             "@msgid=r2;+draft/reply=theirs :ada!a@host PRIVMSG #vela :yes please")
        let reply = try #require(vela.line(withMsgid: "r1"))
        #expect(reply.isHighlight)
        #expect(vela.line(withMsgid: "r2")?.isHighlight == false)
        #expect(vela.highlightCount == 1)
        #expect(host.notable == 1)
        #expect(host.recorded.map(\.reason) == [.reply])
        #expect(host.recorded.first?.line.id == reply.id)
    }

    /// A reply that also says your nick is in Activity as a reply.
    @Test func aReplyThatSaysYourNickIsAReply() {
        let host = ActivityHost()
        let session = makeSession(host)
        feed(session,
             "@msgid=own :doug!d@host PRIVMSG #vela :anyone up for a review?",
             "@msgid=r1;+draft/reply=own :ada!a@host PRIVMSG #vela :doug: sure")
        #expect(host.recorded.map(\.reason) == [.reply])
    }

    @Test func withRepliesOffAReplyIsOnlyAMentionIfItSaysSo() throws {
        let host = ActivityHost()
        host.behavior.highlightReplies = false
        let session = makeSession(host)
        let vela = try #require(session.buffer(named: "#vela"))
        feed(session,
             "@msgid=own :doug!d@host PRIVMSG #vela :anyone up for a review?",
             "@msgid=r1;+draft/reply=own :ada!a@host PRIVMSG #vela :sure, send it over",
             "@msgid=r2;+draft/reply=own :bob!b@host PRIVMSG #vela :doug: me too")
        #expect(vela.line(withMsgid: "r1")?.isHighlight == false)
        #expect(vela.highlightCount == 1)
        #expect(host.recorded.map(\.reason) == [.nick])
    }

    /// Only in channels: a reply in a private conversation is counted by
    /// its tab, as every private message is.
    @Test func repliesInPrivateAreNotMentions() throws {
        let host = ActivityHost()
        let session = makeSession(host)
        feed(session,
             "@msgid=own :doug!d@host PRIVMSG ada :are you around?",
             "@msgid=r1;+draft/reply=own :ada!a@host PRIVMSG doug :yes")
        #expect(session.buffer(named: "ada")?.line(withMsgid: "r1")?.isHighlight == false)
        #expect(host.recorded.isEmpty)
    }

    // MARK: Replays

    @Test func replayedMentionsAfterTheReadPositionAreRecorded() throws {
        let host = ActivityHost()
        let session = makeSession(host)
        let vela = try #require(session.buffer(named: "#vela"))
        vela.lastReadAt = base.addingTimeInterval(10)
        replay(session, "#vela", [
            (5, "carol", "doug: seen before you left"),
            (20, "carol", "doug: missed this one"),
            (30, "alice", "nothing for you"),
            (40, "doug", "doug: your own, from another client"),
        ])
        #expect(host.recorded.map(\.line.text) == ["doug: missed this one"])
        #expect(host.recorded.first?.line.isHistory == true)
        // Never notified: old news.
        #expect(host.notable == 0)
    }

    @Test func replaysWithoutAReadPositionOrOnScreenAreNot() throws {
        let host = ActivityHost()
        let session = makeSession(host)
        // Never read (joining reads it from then): everything replayed
        // stays read.
        try #require(session.buffer(named: "#vela")).lastReadAt = nil
        replay(session, "#vela", [(20, "carol", "doug: before you ever read it")])
        // On screen.
        let swift = try #require(session.buffer(named: "#swift"))
        swift.lastReadAt = base
        host.visible = swift.id
        replay(session, "#swift", id: "b2", [(20, "carol", "doug: while you watch")])
        #expect(host.recorded.isEmpty)
    }

    @Test func historyFromScrollingUpIsNotRecorded() throws {
        let host = ActivityHost()
        let session = makeSession(host)
        let vela = try #require(session.buffer(named: "#vela"))
        vela.lastReadAt = base
        session.requestOlderHistory(for: vela, before: base.addingTimeInterval(100))
        replay(session, "#vela", [(20, "carol", "doug: older")])
        #expect(host.recorded.isEmpty)
        // A later batch of missed lines is.
        replay(session, "#vela", id: "b2", [(200, "carol", "doug: missed")])
        #expect(host.recorded.map(\.line.text) == ["doug: missed"])
    }

    /// Muting a channel stops its banners, not its Activity.
    @Test func mutedChannelsAreRecorded() throws {
        let host = ActivityHost()
        let session = makeSession(host)
        session.setMuted(true, for: try #require(session.buffer(named: "#vela")))
        feed(session, ":ada!a@host PRIVMSG #vela :doug: even here")
        #expect(host.recorded.count == 1)
    }

    // MARK: Reading

    @Test func readingAChannelTellsTheHostEvenWithNothingToClear() throws {
        let host = ActivityHost()
        let session = makeSession(host)
        let vela = try #require(session.buffer(named: "#vela"))
        feed(session, "@time=\(stamp(base)) :ada!a@host PRIVMSG #vela :doug: hi")
        session.markRead(vela)
        session.markRead(vela)
        #expect(host.reads.count == 2)
        #expect(host.reads.allSatisfy { $0.bufferID == vela.id && $0.time == base })
        session.markRead(vela, upTo: base.addingTimeInterval(60))
        #expect(host.reads.last?.time == base.addingTimeInterval(60))
        // Private conversations have nothing in Activity.
        feed(session, ":ada!a@host PRIVMSG doug :psst")
        session.markRead(try #require(session.buffer(named: "ada")))
        #expect(host.reads.count == 3)
    }
}

// MARK: - The store

@MainActor
@Suite("Activity: the list")
struct ActivityStoreTests {
    private let channel = BufferID(networkID: UUID(), foldedName: "#vela")

    private func entry(_ minute: Int, msgid: String? = nil, in bufferID: BufferID? = nil, isRead: Bool = false) -> ActivityEntry {
        ActivityEntry(
            id: UUID(), bufferID: bufferID ?? channel, channel: "#vela", networkName: "Libera.Chat", msgid: msgid,
            time: base.addingTimeInterval(Double(minute) * 60), nick: "ada", text: "doug: \(minute)", reason: .nick, isRead: isRead
        )
    }

    // MARK: Expiry

    @Test func readingStampsTheTimeAndUnreadingClearsIt() {
        let store = ActivityStore()
        let readTime = base.addingTimeInterval(3_600)
        store.now = { readTime }
        let mention = entry(1)
        store.record(mention)
        #expect(store.entry(id: mention.id)?.readAt == nil)
        store.markRead(mention.id)
        #expect(store.entry(id: mention.id)?.readAt == readTime)
        store.markUnread(mention.id)
        #expect(store.entry(id: mention.id)?.readAt == nil)
    }

    /// Read ones go `keepRead` after they were read (not after they were
    /// said); unread ones `keepUnread` after they were said.
    @Test func entriesExpireReadFromReadingUnreadFromArriving() {
        let store = ActivityStore()
        let day: TimeInterval = 86_400
        let now = base.addingTimeInterval(40 * day)
        // Said 35 days ago but read just now: stays.
        let oldButJustRead = ActivityEntry(
            id: UUID(), bufferID: channel, channel: "#vela", networkName: "Libera.Chat",
            time: now.addingTimeInterval(-35 * day), nick: "ada", text: "just read", reason: .nick,
            isRead: true, readAt: now.addingTimeInterval(-60)
        )
        let readFourDaysAgo = ActivityEntry(
            id: UUID(), bufferID: channel, channel: "#vela", networkName: "Libera.Chat",
            time: now.addingTimeInterval(-5 * day), nick: "ada", text: "read long ago", reason: .nick,
            isRead: true, readAt: now.addingTimeInterval(-4 * day)
        )
        let unreadOld = ActivityEntry(
            id: UUID(), bufferID: channel, channel: "#vela", networkName: "Libera.Chat",
            time: now.addingTimeInterval(-31 * day), nick: "ada", text: "unread, a month old", reason: .nick
        )
        let unreadRecent = ActivityEntry(
            id: UUID(), bufferID: channel, channel: "#vela", networkName: "Libera.Chat",
            time: now.addingTimeInterval(-29 * day), nick: "ada", text: "unread, 29 days", reason: .nick
        )
        store.load([oldButJustRead, readFourDaysAgo, unreadOld, unreadRecent])
        store.now = { now }
        var changes: [ActivityChange] = []
        store.onChange = { changes.append($0) }

        let keepRead = ActivityLifetime.threeDays.duration
        let keepUnread = ActivityLifetime.month.duration
        #expect(store.nextExpiry(keepRead: keepRead, keepUnread: keepUnread) == unreadOld.time.addingTimeInterval(30 * day))
        store.removeExpired(keepRead: keepRead, keepUnread: keepUnread)
        #expect(Set(store.entries.map(\.text)) == ["just read", "unread, 29 days"])
        #expect(store.unreadCount == 1)
        #expect(changes == [.removed(ids: [readFourDaysAgo.id, unreadOld.id])])
        // Next: the unread one, a day from now.
        #expect(store.nextExpiry(keepRead: keepRead, keepUnread: keepUnread) == unreadRecent.time.addingTimeInterval(30 * day))

        // Forever keeps everything.
        store.removeExpired(keepRead: nil, keepUnread: nil)
        #expect(store.entries.count == 2)
        #expect(store.nextExpiry(keepRead: nil, keepUnread: nil) == nil)
        #expect(ActivityLifetime.forever.duration == nil)
    }

    @Test func duplicatesByMsgidAreRecordedOnce() {
        let store = ActivityStore()
        #expect(store.record(entry(1, msgid: "m1")))
        // A bouncer's copy of the line, with another id.
        #expect(!store.record(entry(1, msgid: "m1")))
        // The same msgid in another channel is another line.
        #expect(store.record(entry(1, msgid: "m1", in: BufferID(networkID: channel.networkID, foldedName: "#swift"))))
        #expect(store.entries.count == 2)
    }

    @Test func theListKeepsTheNewest() {
        let store = ActivityStore()
        var changes: [ActivityChange] = []
        store.onChange = { changes.append($0) }
        let entries = (0..<(ActivityStore.limit + 10)).map { entry($0) }
        for entry in entries { store.record(entry) }
        #expect(store.entries.count == ActivityStore.limit)
        #expect(store.unreadCount == ActivityStore.limit)
        #expect(store.entries.first?.id == entries.last?.id)
        #expect(store.entries.last?.id == entries[10].id)
        let dropped = changes.flatMap { change -> [UUID] in
            if case .removed(let ids) = change { ids } else { [] }
        }
        #expect(dropped == entries.prefix(10).map(\.id))
        // Older than everything kept: not added.
        #expect(!store.record(entry(-1)))
    }

    @Test func mergingKeepsWhatWasRecordedMeanwhile() {
        let store = ActivityStore()
        let live = entry(30, msgid: "m1")
        store.record(live)
        store.markRead(live.id)
        var changes: [ActivityChange] = []
        store.onChange = { changes.append($0) }
        let savedCopy = entry(30, msgid: "m1")
        let saved = [entry(20), savedCopy, entry(10, isRead: true)]
        store.merge(saved)
        #expect(store.entries.map(\.id) == [live.id, saved[0].id, saved[2].id])
        #expect(store.entries.first?.isRead == true)
        #expect(store.unreadCount == 1)
        #expect(changes.isEmpty)
    }

    @Test func readingAChannelMarksItsEntriesUpToThen() {
        let store = ActivityStore()
        let other = BufferID(networkID: channel.networkID, foldedName: "#swift")
        let first = entry(1), second = entry(2), elsewhere = entry(1, in: other)
        for entry in [first, second, elsewhere] { store.record(entry) }
        store.markRead(in: channel, upTo: first.time)
        #expect(store.entry(id: first.id)?.isRead == true)
        #expect(store.entry(id: second.id)?.isRead == false)
        #expect(store.entry(id: elsewhere.id)?.isRead == false)
        #expect(store.unreadCount == 2)
    }
}

// MARK: - The app

@MainActor
private struct AppFixture {
    let app: AppModel
    let session: NetworkSession
    let notifier: RecordingNotifier
    let folder: URL

    var vela: BufferModel { session.buffer(named: "#vela")! }
    var swift: BufferModel { session.buffer(named: "#swift")! }

    func cleanup() { try? FileManager.default.removeItem(at: folder) }

    func mention(_ text: String, in channel: String = "#vela", msgid: String, minute: Double = 0, nick: String = "ada") {
        feed(session, "@time=\(stamp(base.addingTimeInterval(minute * 60)));msgid=\(msgid) :\(nick)!u@host PRIVMSG \(channel) :\(text)")
    }
}

/// A real (not demo) app on `database` with one network in #vela and
/// #swift, nothing selected. No Dock, no keychain, no notifications.
@MainActor
private func makeApp(database: VelaDatabase? = nil, save: Bool = false) throws -> AppFixture {
    let folder = FileManager.default.temporaryDirectory.appending(path: "VelaActivity-\(UUID().uuidString)", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let settings = SettingsStore(fileURL: folder.appending(path: "settings.json"), watchForChanges: false)
    settings.saveDelay = .seconds(60)
    settings[.historySave] = save
    let notifier = RecordingNotifier()
    let app = AppModel(
        settings: settings,
        networkStore: NetworkConfigStore(fileURL: folder.appending(path: "networks.json")),
        database: database,
        keychain: .inMemory(),
        notifier: notifier
    )
    app.stopDockUpdates()
    let session = NetworkSession(config: NetworkConfig(name: "Libera.Chat", host: "irc.test", nick: "doug"), database: nil)
    configure(session)
    app.installDemoSessions([session], selectsChannel: false)
    feed(session, ":doug!d@host JOIN #vela", ":doug!d@host JOIN #swift")
    return AppFixture(app: app, session: session, notifier: notifier, folder: folder)
}

private func saved(_ text: String, minute: Double, network: UUID, channel: String = "#vela", msgid: String? = nil, isRead: Bool = false) -> ActivityRecord {
    ActivityRecord(
        id: UUID(), networkID: network, bufferName: channel, channel: channel, networkName: "Libera.Chat", msgid: msgid,
        time: base.addingTimeInterval(minute * 60), nick: "ada", text: text, reason: "nick", isRead: isRead
    )
}

@MainActor
@Suite("Activity: in the app", .serialized)
struct ActivityAppTests {
    @Test func mentionsGoInTheListWithTheirChannelAndNetwork() throws {
        let fixture = try makeApp()
        defer { fixture.cleanup() }
        fixture.mention("\u{02}doug\u{02}: the build is green", msgid: "m1")
        let line = try #require(fixture.vela.line(withMsgid: "m1"))
        let entry = try #require(fixture.app.activity.entries.first)
        #expect(fixture.app.activity.entries.count == 1)
        #expect(fixture.app.activity.unreadCount == 1)
        #expect(entry.id == line.id)
        #expect(entry.bufferID == fixture.vela.id)
        #expect(entry.channel == "#vela")
        #expect(entry.networkName == "Libera.Chat")
        #expect(entry.nick == "ada")
        #expect(entry.text == "doug: the build is green")
        #expect(entry.reason == .nick)
        #expect(entry.line == LineReference(id: line.id, time: line.time, msgid: "m1"))
    }

    /// `notifications.highlights` is about banners only.
    @Test func withHighlightNotificationsOffMentionsAreStillRecorded() throws {
        let fixture = try makeApp()
        defer { fixture.cleanup() }
        fixture.app.settings[.notifyHighlights] = false
        fixture.mention("doug: quiet please", msgid: "m1")
        #expect(fixture.notifier.lines.isEmpty)
        #expect(fixture.app.activity.entries.count == 1)
    }

    @Test func readingAChannelMarksItsMentionsRead() throws {
        let fixture = try makeApp()
        defer { fixture.cleanup() }
        fixture.mention("doug: one", msgid: "m1", minute: 1)
        fixture.mention("doug: two", msgid: "m2", minute: 2)
        fixture.mention("doug: over here", in: "#swift", msgid: "m3", minute: 1)
        fixture.mention("doug: and here", in: "#swift", msgid: "m4", minute: 2)
        #expect(fixture.app.activity.unreadCount == 4)

        fixture.app.select(fixture.vela)
        #expect(fixture.app.activity.unreadCount == 2)
        let vela = fixture.vela.id
        let inVela = fixture.app.activity.entries.filter { $0.bufferID == vela }
        #expect(inVela.count == 2)
        #expect(inVela.allSatisfy { $0.isRead })

        // Siri's "mark as read" up to one message.
        fixture.session.markRead(fixture.swift, upTo: base.addingTimeInterval(60))
        #expect(fixture.app.activity.unreadCount == 1)
        #expect(fixture.app.activity.entries.first { !$0.isRead }?.text == "doug: and here")
    }

    @Test func aBouncersCopyOfAMentionIsntRecordedAgain() throws {
        let fixture = try makeApp()
        defer { fixture.cleanup() }
        fixture.mention("doug: once", msgid: "m1", minute: 5)
        fixture.vela.lastReadAt = base
        let batch = IRCBatch(id: "b1", type: "chathistory", params: ["#vela"], parentID: nil)
        fixture.session.handle(.batchStarted(batch))
        feed(fixture.session, "@time=\(stamp(base.addingTimeInterval(300)));msgid=m1;batch=b1 :ada!u@host PRIVMSG #vela :doug: once", batch: batch)
        fixture.session.handle(.batchEnded(batch))
        #expect(fixture.app.activity.entries.count == 1)
    }

    @Test func closingRemovingAndRedactingRemoveEntriesButLeavingDoesnt() throws {
        let fixture = try makeApp()
        defer { fixture.cleanup() }
        let app = fixture.app
        fixture.mention("doug: redacted soon", msgid: "m1", minute: 1)
        fixture.mention("doug: still here", msgid: "m2", minute: 2)
        fixture.mention("doug: in swift", in: "#swift", msgid: "m3", minute: 3)
        #expect(app.activity.entries.count == 3)

        feed(fixture.session, ":ada!u@host REDACT #vela m1")
        #expect(app.activity.entries.map(\.text) == ["doug: in swift", "doug: still here"])

        // Left, but still in the list: its mentions stay.
        app.leave(fixture.swift)
        #expect(app.activity.entries.count == 2)

        app.close(fixture.vela)
        #expect(app.activity.entries.map(\.text) == ["doug: in swift"])
        #expect(app.activity.unreadCount == 1)

        app.removeNetwork(id: fixture.session.id)
        #expect(app.activity.entries.isEmpty)
        #expect(app.activity.unreadCount == 0)
    }

    // MARK: Undo

    @Test func clearAllUndoesWithEveryEntryAsItWasAndRedoes() async throws {
        let database = try VelaDatabase.inMemory()
        let fixture = try makeApp(database: database, save: true)
        defer { fixture.cleanup() }
        let app = fixture.app
        let undoManager = activityUndoManager(for: app)
        fixture.mention("doug: one", msgid: "m1", minute: 1)
        fixture.mention("doug: two", msgid: "m2", minute: 2)
        fixture.mention("doug: three", in: "#swift", msgid: "m3", minute: 3)
        app.activity.markRead(try #require(app.activity.entries.last).id)
        let before = app.activity.entries

        activityEvent(undoManager) { app.clearActivity() }
        #expect(app.activity.entries.isEmpty)
        #expect(undoManager.undoActionName == "Clear Activity")
        await app.activityWritesFinished()
        #expect(try await database.latestActivity(limit: 10).isEmpty)

        undoManager.undo()
        #expect(app.activity.entries == before)
        #expect(app.activity.unreadCount == 2)
        await app.activityWritesFinished()
        let rows = try await database.latestActivity(limit: 10)
        #expect(rows.map(\.text) == ["doug: three", "doug: two", "doug: one"])
        #expect(rows.map(\.isRead) == [false, false, true])

        #expect(undoManager.canRedo)
        undoManager.redo()
        #expect(app.activity.entries.isEmpty)
        #expect(app.activity.unreadCount == 0)
    }

    @Test func removingAnEntryUndoes() throws {
        let fixture = try makeApp()
        defer { fixture.cleanup() }
        let app = fixture.app
        let undoManager = activityUndoManager(for: app)
        fixture.mention("doug: one", msgid: "m1", minute: 1)
        fixture.mention("doug: two", msgid: "m2", minute: 2)
        let removed = try #require(app.activity.entries.last)

        activityEvent(undoManager) { app.removeActivity(removed.id) }
        #expect(app.activity.entries.map(\.text) == ["doug: two"])
        #expect(undoManager.undoActionName == "Remove from Activity")

        undoManager.undo()
        #expect(app.activity.entries.map(\.text) == ["doug: two", "doug: one"])
        #expect(app.activity.unreadCount == 2)
        undoManager.redo()
        #expect(app.activity.entries.map(\.text) == ["doug: two"])
    }

    /// Closing a channel takes its mentions out; ⌘Z, or reopening it,
    /// brings them back as they were.
    @Test func reopeningAClosedChannelBringsItsEntriesBack() throws {
        let fixture = try makeApp()
        defer { fixture.cleanup() }
        let app = fixture.app
        let undoManager = activityUndoManager(for: app)
        fixture.mention("doug: in vela", msgid: "m1", minute: 1)
        fixture.mention("doug: in swift", in: "#swift", msgid: "m2", minute: 2)
        let vela = fixture.vela.id

        activityEvent(undoManager) { app.close(fixture.vela) }
        #expect(app.activity.entries.map(\.text) == ["doug: in swift"])
        undoManager.undo()
        #expect(app.activity.entries.map(\.text) == ["doug: in swift", "doug: in vela"])
        #expect(app.activity.entries.last?.bufferID == vela)

        activityEvent(undoManager) { app.close(fixture.vela) }
        #expect(app.activity.entries.count == 1)
        // Reopened with nothing saved, the channel has no lines yet, so
        // selecting it doesn't read past its mentions: they stay unread.
        app.reopenLastClosed()
        #expect(app.activity.entries.count == 2)
        #expect(app.activity.unreadCount == 2)
    }

    @Test func restoringSkipsWhatsThereAndKeepsTheNewest() {
        let store = ActivityStore()
        let buffer = BufferID(networkID: UUID(), foldedName: "#vela")
        func entry(_ minute: Double, msgid: String? = nil, isRead: Bool = false) -> ActivityEntry {
            ActivityEntry(
                id: UUID(), bufferID: buffer, channel: "#vela", networkName: "Libera.Chat", msgid: msgid,
                time: base.addingTimeInterval(minute * 60), nick: "ada", text: "\(minute)", reason: .nick, isRead: isRead
            )
        }
        let kept = entry(2, msgid: "m2")
        store.load([kept])
        var changes: [ActivityChange] = []
        store.onChange = { changes.append($0) }
        let older = entry(1, isRead: true)
        let newer = entry(3)
        let copy = entry(2.5, msgid: "m2")
        store.restore([older, newer, copy, kept])
        #expect(store.entries.map(\.text) == ["3.0", "2.0", "1.0"])
        #expect(store.unreadCount == 2)
        #expect(changes == [.inserted([older, newer])])
    }

    // MARK: Expiry

    /// The times come from Settings; what expires leaves the database
    /// too, and a shorter time applies at once.
    @Test func expiredEntriesLeaveTheListAndTheDatabase() async throws {
        let database = try VelaDatabase.inMemory()
        let fixture = try makeApp(database: database, save: true)
        defer { fixture.cleanup() }
        let app = fixture.app
        #expect(app.settings[.activityKeepRead] == .threeDays)
        #expect(app.settings[.activityKeepUnread] == .month)
        fixture.mention("doug: read", msgid: "m1", minute: 1)
        fixture.mention("doug: unread", msgid: "m2", minute: 2)
        let read = try #require(app.activity.entries.last)
        app.activity.now = { base.addingTimeInterval(3_600) }
        app.activity.markRead(read.id)

        // Two days after it was read: still there.
        app.activity.now = { base.addingTimeInterval(3_600 + 2 * 86_400) }
        app.expireActivity()
        #expect(app.activity.entries.count == 2)

        // An hour for read ones: it's gone, from disk too.
        app.settings[.activityKeepRead] = .hour
        app.expireActivity()
        #expect(app.activity.entries.map(\.text) == ["doug: unread"])
        await app.activityWritesFinished()
        #expect(try await database.latestActivity(limit: 10).map(\.text) == ["doug: unread"])

        // Forever for unread ones keeps the rest, however old.
        app.settings[.activityKeepUnread] = .forever
        app.activity.now = { base.addingTimeInterval(400 * 86_400) }
        app.expireActivity()
        #expect(app.activity.entries.count == 1)
        app.settings[.activityKeepUnread] = .week
        app.expireActivity()
        #expect(app.activity.entries.isEmpty)
    }

    // MARK: Highlight settings

    @Test func editingGlobalHighlightWordsReachesAConnectedNetwork() async throws {
        let fixture = try makeApp()
        defer { fixture.cleanup() }
        fixture.app.observeHighlightSettings()
        fixture.app.settings[.highlightWords] = ["deploy"]
        try await waitUntil { fixture.session.highlightMatcher.matches("deploy now") }
        fixture.mention("Deploy is done", msgid: "m1")
        #expect(fixture.vela.line(withMsgid: "m1")?.isHighlight == true)
        let entry = try #require(fixture.app.activity.entries.first)
        #expect(entry.reason == .word)
        #expect(entry.matchedWord == "Deploy")

        fixture.app.settings[.highlightWords] = []
        try await waitUntil { !fixture.session.highlightMatcher.matches("deploy now") }
    }

    @Test func turningRepliesOffApplies() throws {
        let fixture = try makeApp()
        defer { fixture.cleanup() }
        feed(fixture.session, "@msgid=own :doug!d@host PRIVMSG #vela :anyone up for a review?")
        fixture.app.settings[.highlightReplies] = false
        feed(fixture.session, "@msgid=r1;+draft/reply=own :ada!a@host PRIVMSG #vela :sure")
        fixture.app.settings[.highlightReplies] = true
        feed(fixture.session, "@msgid=r2;+draft/reply=own :bob!b@host PRIVMSG #vela :me too")
        #expect(fixture.vela.line(withMsgid: "r1")?.isHighlight == false)
        #expect(fixture.vela.line(withMsgid: "r2")?.isHighlight == true)
        #expect(fixture.app.activity.entries.map(\.reason) == [.reply])
    }

    // MARK: Notifications

    @Test func notificationsCarryTheirLineAndClickingOneShowsIt() throws {
        let fixture = try makeApp()
        defer { fixture.cleanup() }
        fixture.mention("doug: look", msgid: "m1")
        let line = try #require(fixture.vela.line(withMsgid: "m1"))
        let reference = LineReference(id: line.id, time: line.time, msgid: "m1")
        #expect(fixture.notifier.lines == [reference])

        fixture.app.notificationClicked(fixture.vela.id, line: reference)
        #expect(fixture.app.showRequest?.bufferID == fixture.vela.id)
        #expect(fixture.app.showRequest?.line == reference)
    }

    @Test func aNotificationsPayloadRoundTrips() throws {
        let bufferID = BufferID(networkID: UUID(), foldedName: "#vela")
        let line = LineReference(id: UUID(), time: Date(timeIntervalSince1970: 1_800_000_000.25), msgid: "m1")
        func target(_ line: LineReference?) -> (bufferID: BufferID, line: LineReference?)? {
            let info = UserNotificationNotifier.userInfo(bufferID: bufferID, line: line)
            #expect(PropertyListSerialization.propertyList(info, isValidFor: .binary))
            return UserNotificationNotifier.target(from: info)
        }
        #expect(target(line)?.bufferID == bufferID)
        #expect(target(line)?.line == line)
        var noMsgid = line
        noMsgid.msgid = nil
        #expect(target(noMsgid)?.line == noMsgid)
        #expect(target(nil)?.bufferID == bufferID)
        #expect(target(nil)?.line == nil)
        // From before notifications carried their line.
        let older: [AnyHashable: Any] = ["networkID": bufferID.networkID.uuidString, "buffer": "#vela"]
        #expect(UserNotificationNotifier.target(from: older)?.bufferID == bufferID)
        #expect(UserNotificationNotifier.target(from: older)?.line == nil)
        #expect(UserNotificationNotifier.target(from: ["buffer": "#vela"]) == nil)
    }

    // MARK: Saving

    @Test func savingWritesEntriesThatLoadAfterARelaunch() async throws {
        let database = try VelaDatabase.inMemory()
        let first = try makeApp(database: database, save: true)
        defer { first.cleanup() }
        #expect(first.app.historyStorage == .saveAndLoad)
        first.mention("\u{1D}doug\u{1D}: read me", msgid: "m1", minute: 1)
        first.mention("doug: removed", msgid: "m2", minute: 2)
        first.mention("doug: unread", in: "#swift", msgid: "m3", minute: 3)
        let entries = first.app.activity.entries
        first.app.activity.markRead(entries[2].id)
        first.app.activity.remove(entries[1].id)
        await first.app.activityWritesFinished()
        let rows = try await database.latestActivity(limit: 10)
        #expect(rows.map(\.text) == ["doug: unread", "doug: read me"])
        #expect(rows.map(\.isRead) == [false, true])

        let relaunched = try makeApp(database: database, save: true)
        defer { relaunched.cleanup() }
        await relaunched.app.loadActivity()
        let loaded = relaunched.app.activity.entries
        let kept = first.app.activity.entries
        #expect(loaded.map(\.id) == kept.map(\.id))
        #expect(loaded.map(\.bufferID) == kept.map(\.bufferID))
        #expect(loaded.map(\.text) == kept.map(\.text))
        #expect(loaded.map(\.msgid) == kept.map(\.msgid))
        #expect(loaded.map(\.isRead) == [false, true])
        #expect(zip(loaded, kept).allSatisfy { abs($0.time.timeIntervalSince($1.time)) < 0.001 })
        #expect(relaunched.app.activity.unreadCount == 1)

        // Clear All empties the table.
        relaunched.app.activity.removeAll()
        await relaunched.app.activityWritesFinished()
        #expect(try await database.latestActivity(limit: 10).isEmpty)
    }

    /// Saving off with history kept: what's saved loads and takes reads and
    /// removals, but nothing new is saved.
    @Test func keptHistoryLoadsButSavesNothingNew() async throws {
        let database = try VelaDatabase.inMemory()
        let network = UUID()
        try await database.append([MessageRecord(networkID: network, bufferName: "#vela", time: base, kind: "message", text: "kept")])
        let old = saved("doug: from before", minute: -60, network: network)
        let older = saved("doug: from long before", minute: -120, network: network)
        try await database.insertActivity([old, older])

        let fixture = try makeApp(database: database, save: false)
        defer { fixture.cleanup() }
        #expect(fixture.app.historyStorage == .loadOnly)
        await fixture.app.loadActivity()
        #expect(fixture.app.activity.entries.map(\.text) == ["doug: from before", "doug: from long before"])

        fixture.mention("doug: new", msgid: "m1")
        fixture.app.activity.markRead(old.id)
        fixture.app.activity.remove(older.id)
        await fixture.app.activityWritesFinished()
        let rows = try await database.latestActivity(limit: 10)
        #expect(rows.map(\.text) == ["doug: from before"])
        #expect(rows.first?.isRead == true)
        #expect(fixture.app.activity.entries.count == 2)
    }

    @Test func withNothingSavedTheDatabaseIsntUsed() async throws {
        let database = try VelaDatabase.inMemory()
        let leftover = saved("doug: left over", minute: -60, network: UUID())
        try await database.insertActivity([leftover])

        let fixture = try makeApp(database: database, save: false)
        defer { fixture.cleanup() }
        #expect(fixture.app.historyStorage == .memoryOnly)
        await fixture.app.loadActivity()
        #expect(fixture.app.activity.entries.isEmpty)
        fixture.mention("doug: in memory", msgid: "m1")
        fixture.app.activity.markAllRead()
        fixture.app.activity.removeAll()
        await fixture.app.activityWritesFinished()
        #expect(try await database.latestActivity(limit: 10) == [leftover])
    }

    @Test func loadingKeepsWhatWasRecordedMeanwhile() async throws {
        let database = try VelaDatabase.inMemory()
        let fixture = try makeApp(database: database, save: true)
        defer { fixture.cleanup() }
        let network = fixture.session.id
        // Saved last time: an older mention, a copy of the one about to come
        // in again, and one older than retention keeps.
        fixture.app.settings[.historyRetentionDays] = 30
        let savedCopy = saved("doug: again", minute: 10, network: network, msgid: "m1")
        try await database.insertActivity([
            saved("doug: older", minute: -5, network: network),
            savedCopy,
            ActivityRecord(
                id: UUID(), networkID: network, bufferName: "#vela", channel: "#vela", networkName: "Libera.Chat",
                time: Date().addingTimeInterval(-40 * 86_400), nick: "ada", text: "doug: ancient", reason: "nick"
            ),
        ])

        fixture.mention("doug: again", msgid: "m1", minute: 10)
        fixture.mention("doug: newest", in: "#swift", msgid: "m2", minute: 20)
        let recorded = fixture.app.activity.entries
        await fixture.app.loadActivity()
        #expect(fixture.app.activity.entries.map(\.text) == ["doug: newest", "doug: again", "doug: older"])
        #expect(fixture.app.activity.entries.prefix(2).map(\.id) == recorded.map(\.id))
        #expect(fixture.app.activity.unreadCount == 3)
    }

    @Test func deletingSavedHistoryKeepsTheListOnScreen() async throws {
        let database = try VelaDatabase.inMemory()
        let fixture = try makeApp(database: database, save: true)
        defer { fixture.cleanup() }
        fixture.mention("doug: hello", msgid: "m1")
        await fixture.app.activityWritesFinished()
        #expect(try await database.storageCounts().activity == 1)
        try await fixture.app.deleteSavedHistory()
        #expect(try await database.storageCounts().activity == 0)
        #expect(fixture.app.activity.entries.count == 1)
    }

    @Test func closingAChannelDeletesItsSavedEntries() async throws {
        let database = try VelaDatabase.inMemory()
        let fixture = try makeApp(database: database, save: true)
        defer { fixture.cleanup() }
        fixture.mention("doug: in vela", msgid: "m1")
        fixture.mention("doug: in swift", in: "#swift", msgid: "m2")
        await fixture.app.activityWritesFinished()
        fixture.app.close(fixture.vela)
        await fixture.app.activityWritesFinished()
        #expect(try await database.latestActivity(limit: 10).map(\.text) == ["doug: in swift"])
    }
}

/// An undo manager that groups only where a test says.
@MainActor
private func activityUndoManager(for app: AppModel) -> UndoManager {
    let undoManager = UndoManager()
    undoManager.groupsByEvent = false
    app.undoManager = undoManager
    return undoManager
}

@MainActor
private func activityEvent(_ undoManager: UndoManager, _ body: () -> Void) {
    undoManager.beginUndoGrouping()
    defer { undoManager.endUndoGrouping() }
    body()
}
