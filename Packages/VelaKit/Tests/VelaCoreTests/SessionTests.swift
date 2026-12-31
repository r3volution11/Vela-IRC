// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Observation
import Testing
@testable import VelaCore
import VelaIRC
import VelaStore
import VelaTestKit

@MainActor
final class FakeHost: SessionHost {
    var visible: BufferID?
    var notable: [ChatLine] = []
    var bouncerNetworks: [BouncerNetwork] = []
    var configChanges = 0
    var behavior = SessionBehavior()
    /// The word filter and messages hidden by hand, as the app's.
    var lineHiding = LineHiding.none
    /// What each ignore said was ignored.
    var ignored: [LineHiding] = []
    var unreadChanges = 0
    var factory: MockTransportFactory?
    /// The keepalive, off unless a test needs it.
    var pingInterval: Duration = .zero
    var pingTimeout: Duration = .zero
    /// How long registration waits for a nickname to be chosen.
    var nickAnswerTimeout: Duration = .seconds(600)
    /// Whether history is saved and loaded (`history.save`).
    var historyStorage: HistoryStorage = .saveAndLoad
    /// Connects where the network's settings say (its server, port and
    /// TLS), rather than to `irc.test` without TLS.
    var usesNetworkAddress = false

    func clientConfig(for session: NetworkSession) -> IRCClientConfig {
        var config = IRCClientConfig(host: "irc.test", port: 6667, useTLS: false, nick: session.config.nick)
        if usesNetworkAddress {
            config.host = session.config.host
            config.port = session.config.port
            config.useTLS = session.config.useTLS
        }
        config.alternateNicks = session.config.alternateNicks
        config.nickAnswerTimeout = nickAnswerTimeout
        config.pingInterval = pingInterval
        config.pingTimeout = pingTimeout
        config.floodPolicy = .disabled
        return config
    }

    func isBufferVisible(_ id: BufferID) -> Bool { visible == id }
    func activeBuffer(in session: NetworkSession) -> BufferModel? { visible.flatMap { session.buffer(id: $0) } }
    func session(_ session: NetworkSession, didReceiveNotable line: ChatLine, in buffer: BufferModel) { notable.append(line) }
    func session(_ session: NetworkSession, didUpdateBouncerNetworks networks: [BouncerNetwork]) { bouncerNetworks = networks }
    func sessionDidChangeConfig(_ session: NetworkSession) { configChanges += 1 }
    func sessionDidChangeUnreadCounts(_ session: NetworkSession) { unreadChanges += 1 }
    func session(_ session: NetworkSession, didIgnore hiding: LineHiding) { ignored.append(hiding) }
}

@MainActor
private func makeSession(host: FakeHost = FakeHost(), autoJoin: [String] = []) -> (NetworkSession, FakeHost) {
    let config = NetworkConfig(name: "Test", host: "irc.test", nick: "doug", autoJoin: autoJoin.map { AutoJoinChannel(name: $0) })
    let session = NetworkSession(config: config, database: nil, transportFactory: host.factory?.makeTransport)
    session.host = host
    session.nick = "doug"
    session.connectionState = .connected
    var support = ISupport()
    support.apply(["PREFIX=(ov)@+", "CHANTYPES=#", "CASEMAPPING=rfc1459"])
    session.isupport = support
    return (session, host)
}

@MainActor
private func feed(_ session: NetworkSession, _ lines: String..., batch: IRCBatch? = nil) {
    for line in lines {
        session.handle(.message(IRCMessage(line: line)!, batch: batch))
    }
}

@MainActor
@Suite("NetworkSession")
struct SessionTests {
    @Test func selfJoinCreatesJoinedChannelAndNamesPopulateMembers() {
        let (session, _) = makeSession()
        feed(session,
             ":doug!d@host JOIN #vela",
             ":irc.test 353 doug = #vela :@alice +bob doug",
             ":irc.test 366 doug #vela :End of /NAMES list.")
        let buffer = try! #require(session.buffer(named: "#VELA"))
        #expect(buffer.isJoined)
        #expect(buffer.kind == .channel)
        #expect(buffer.members.map(\.nick) == ["alice", "bob", "doug"])
        #expect(buffer.members.first?.prefixes == "@")
    }

    @Test func messagesMentioningNickAreHighlightsAndCountUnread() {
        let (session, host) = makeSession()
        feed(session, ":doug!d@host JOIN #vela")
        feed(session, ":alice!a@host PRIVMSG #vela :hey doug, look at this", ":bob!b@host PRIVMSG #vela :doughnuts are great")
        let buffer = try! #require(session.buffer(named: "#vela"))
        let chat = buffer.lines.filter { $0.kind == .message }
        #expect(chat.count == 2)
        #expect(chat[0].isHighlight)
        #expect(!chat[1].isHighlight)
        #expect(buffer.unreadCount == 2)
        #expect(buffer.highlightCount == 1)
        #expect(host.notable.count == 1)
    }

    @Test func visibleBufferDoesNotAccumulateUnread() {
        let (session, host) = makeSession()
        feed(session, ":doug!d@host JOIN #vela")
        host.visible = session.buffer(named: "#vela")?.id
        feed(session, ":alice!a@host PRIVMSG #vela :hi")
        #expect(session.buffer(named: "#vela")?.unreadCount == 0)
    }

    @Test func privateMessageOpensQueryAndNotifies() {
        let (session, host) = makeSession()
        feed(session, ":Alice!a@host PRIVMSG doug :psst")
        let query = try! #require(session.buffer(named: "alice"))
        #expect(query.kind == .query)
        #expect(query.lines.last?.text == "psst")
        #expect(query.highlightCount == 1)
        #expect(host.notable.count == 1)
    }

    @Test func actionsAndCTCP() {
        let (session, _) = makeSession()
        feed(session, ":doug!d@host JOIN #vela", ":alice!a@host PRIVMSG #vela :\u{1}ACTION waves\u{1}")
        let line = try! #require(session.buffer(named: "#vela")?.lines.last)
        #expect(line.kind == .action)
        #expect(line.text == "waves")
    }

    @Test func partQuitNickAndModeUpdateMembers() {
        let (session, _) = makeSession()
        feed(session,
             ":doug!d@host JOIN #vela",
             ":irc.test 353 doug = #vela :alice bob carol doug",
             ":irc.test 366 doug #vela :End",
             ":alice!a@host PART #vela :bye",
             ":bob!b@host QUIT :gone",
             ":carol!c@host NICK caroline",
             ":op!o@host MODE #vela +o caroline")
        let buffer = try! #require(session.buffer(named: "#vela"))
        #expect(buffer.members.map(\.nick) == ["caroline", "doug"])
        #expect(buffer.member(named: "caroline")?.prefixes == "@")
        #expect(buffer.lines.map(\.kind).suffix(4) == [.part, .quit, .nick, .mode])
    }

    @Test func selfPartMarksChannelNotJoined() {
        let (session, _) = makeSession()
        feed(session, ":doug!d@host JOIN #vela", ":doug!d@host PART #vela")
        #expect(session.buffer(named: "#vela")?.isJoined == false)
    }

    @Test func topicNumericsAndTopicChanges() {
        let (session, _) = makeSession()
        feed(session,
             ":doug!d@host JOIN #vela",
             ":irc.test 332 doug #vela :Welcome to Vela",
             ":irc.test 333 doug #vela alice!a@host 1700000000")
        let buffer = try! #require(session.buffer(named: "#vela"))
        #expect(buffer.topic == "Welcome to Vela")
        #expect(buffer.topicSetBy == "alice")
        feed(session, ":bob!b@host TOPIC #vela :New topic")
        #expect(buffer.topic == "New topic")
    }

    /// `/mode` in a channel asks for its modes: the answer shows there.
    @Test func modeQueryShowsModesAndCreationInTheChannel() {
        let (session, _) = makeSession()
        feed(session, ":doug!d@host JOIN #vela")
        let buffer = try! #require(session.buffer(named: "#vela"))
        session.submit("/mode", in: buffer)
        feed(session, ":irc.test 324 doug #Vela +Cnstl 50", ":irc.test 329 doug #vela 1700000000")
        let created = Date(timeIntervalSince1970: 1_700_000_000).formatted(date: .abbreviated, time: .shortened)
        #expect(buffer.lines.suffix(2).map(\.text) == ["Modes: +Cnstl 50", "Created \(created)"])
        #expect(buffer.lines.suffix(2).allSatisfy { $0.kind == .mode })
        #expect(buffer.modes == "+Cnstl 50")

        // Answered: the same reply again (a bouncer replaying it) stays quiet.
        let count = buffer.lines.count
        feed(session, ":irc.test 324 doug #vela +Cnst", ":irc.test 329 doug #vela 1700000000")
        #expect(buffer.lines.count == count)
        #expect(buffer.modes == "+Cnst")
    }

    @Test func unrequestedModeReplyOnlyUpdatesModes() {
        let (session, _) = makeSession()
        feed(session, ":doug!d@host JOIN #vela")
        let buffer = try! #require(session.buffer(named: "#vela"))
        let count = buffer.lines.count
        let serverCount = session.serverBuffer.lines.count
        feed(session, ":irc.test 324 doug #vela +nt", ":irc.test 329 doug #vela 1700000000")
        #expect(buffer.modes == "+nt")
        #expect(buffer.lines.count == count)
        #expect(session.serverBuffer.lines.count == serverCount)
    }

    @Test func modeQueryForAChannelYoureNotInShowsInTheActiveBuffer() {
        let (session, host) = makeSession()
        feed(session, ":doug!d@host JOIN #vela")
        let vela = try! #require(session.buffer(named: "#vela"))
        host.visible = vela.id
        session.submit("/mode #other", in: vela)
        feed(session, ":irc.test 324 doug #other +nt", ":irc.test 329 doug #other 1700000000")
        let created = Date(timeIntervalSince1970: 1_700_000_000).formatted(date: .abbreviated, time: .shortened)
        #expect(session.buffer(named: "#other") == nil)
        #expect(vela.lines.suffix(2).map(\.text) == ["Modes of #other: +nt", "#other was created \(created)"])
    }

    @Test func typingIndicatorsAndReactions() {
        let (session, _) = makeSession()
        feed(session,
             ":doug!d@host JOIN #vela",
             "@msgid=m1 :alice!a@host PRIVMSG #vela :ship it",
             "@+typing=active :bob!b@host TAGMSG #vela",
             "@+draft/react=🚀;+draft/reply=m1 :bob!b@host TAGMSG #vela",
             "@+draft/react=🚀;+draft/reply=m1 :doug!d@host TAGMSG #vela")
        let buffer = try! #require(session.buffer(named: "#vela"))
        #expect(buffer.typingNicks == ["bob"])
        let reactions = buffer.reactions(for: "m1")
        #expect(reactions.count == 1)
        #expect(reactions.first?.nicks == ["bob", "doug"])
        #expect(reactions.first?.includesSelf == true)

        feed(session, "@+draft/unreact=🚀;+draft/reply=m1 :bob!b@host TAGMSG #vela")
        #expect(buffer.reactions(for: "m1").first?.nicks == ["doug"])

        // A message from the typer clears their typing state.
        feed(session, ":bob!b@host PRIVMSG #vela :done")
        #expect(buffer.typingNicks.isEmpty)
    }

    /// Whether typing can reach us settles once the server has said what it
    /// refuses, and stays while there's no connection.
    @Test func whetherTypingArrivesFollowsTheConnection() async throws {
        let (session, _) = makeSession()
        session.connectionState = .connected
        #expect(!session.receivesTyping)
        session.handle(.capabilitiesChanged(["message-tags"]))
        #expect(!session.receivesTyping, "before the server has said which tags it refuses")
        try await waitUntil { session.receivesTyping }

        // Everything refused but typing, as some networks have it.
        session.handle(.isupportChanged(ISupport(tokens: ["CLIENTTAGDENY=*,-typing"])))
        session.handle(.capabilitiesChanged(["message-tags"]))
        try await Task.sleep(for: .milliseconds(1500))
        #expect(session.receivesTyping)

        session.handle(.isupportChanged(ISupport(tokens: ["CLIENTTAGDENY=typing"])))
        try await waitUntil { !session.receivesTyping }
        session.handle(.isupportChanged(ISupport()))
        try await waitUntil { session.receivesTyping }

        // A bouncer that doesn't pass tags on.
        session.handle(.capabilitiesChanged(["server-time"]))
        try await waitUntil { !session.receivesTyping }
        session.handle(.capabilitiesChanged(["message-tags"]))
        try await waitUntil { session.receivesTyping }

        session.connectionState = .disconnected
        session.handle(.capabilitiesChanged([]))
        try await Task.sleep(for: .milliseconds(1500))
        #expect(session.receivesTyping, "the last connection's answer stays")
    }

    @Test func redactionMarksLine() {
        let (session, _) = makeSession()
        feed(session, ":doug!d@host JOIN #vela", "@msgid=m9 :alice!a@host PRIVMSG #vela :oops", ":alice!a@host REDACT #vela m9")
        #expect(session.buffer(named: "#vela")?.lines.last?.isRedacted == true)
    }

    /// History is inserted in time order. What's older than the read
    /// position (here, joining started it) stays read, and so does history
    /// in a buffer with no read position at all. Newer history counts as
    /// unread; see ReplayedUnreadTests.
    @Test func historyFromBeforeTheReadPositionStaysRead() {
        let (session, host) = makeSession()
        feed(session, ":doug!d@host JOIN #vela", ":alice!a@host PRIVMSG #vela :live message")
        let buffer = try! #require(session.buffer(named: "#vela"))
        #expect(buffer.lastReadAt != nil)
        let unreadBefore = buffer.unreadCount
        let batch = IRCBatch(id: "b1", type: "chathistory", params: ["#vela"], parentID: nil)
        session.handle(.batchStarted(batch))
        feed(session,
             "@time=2020-01-01T00:00:01.000Z;msgid=h1;batch=b1 :carol!c@host PRIVMSG #vela :old one doug",
             "@time=2020-01-01T00:00:02.000Z;msgid=h2;batch=b1 :carol!c@host PRIVMSG #vela :old two",
             batch: batch)
        session.handle(.batchEnded(batch))
        let texts = buffer.lines.filter { $0.kind == .message }.map(\.text)
        #expect(texts == ["old one doug", "old two", "live message"])
        #expect(buffer.unreadCount == unreadBefore)
        #expect(buffer.highlightCount == 0)
        #expect(host.notable.isEmpty)
        #expect(buffer.lines.first(where: { $0.msgid == "h1" })?.isHistory == true)

        // No read position: everything replayed stays read.
        let fresh = IRCBatch(id: "b2", type: "chathistory", params: ["#fresh"], parentID: nil)
        session.handle(.batchStarted(fresh))
        feed(session, "@time=2030-01-01T00:00:01.000Z;msgid=f1;batch=b2 :carol!c@host PRIVMSG #fresh :hi doug", batch: fresh)
        session.handle(.batchEnded(fresh))
        let channel = try! #require(session.buffer(named: "#fresh"))
        #expect(channel.lastReadAt == nil)
        #expect(channel.lines.count == 1)
        #expect(channel.unreadCount == 0)
        #expect(channel.highlightCount == 0)
        #expect(host.notable.isEmpty)
    }

    @Test func localEchoWithoutEchoMessage() {
        let (session, _) = makeSession()
        feed(session, ":doug!d@host JOIN #vela")
        session.handle(.sent(IRCMessage(command: "PRIVMSG", params: ["#vela", "hello"])))
        let line = try! #require(session.buffer(named: "#vela")?.lines.last)
        #expect(line.isSelf)
        #expect(line.text == "hello")
    }

    @Test func noLocalEchoWhenEchoMessageEnabled() {
        let (session, _) = makeSession()
        session.capabilities = ["echo-message"]
        feed(session, ":doug!d@host JOIN #vela")
        let count = session.buffer(named: "#vela")!.lines.count
        session.handle(.sent(IRCMessage(command: "PRIVMSG", params: ["#vela", "hello"])))
        #expect(session.buffer(named: "#vela")!.lines.count == count)
    }

    /// Observation tells of a new line before it's added; the lines'
    /// revision tells after, with the line there. The message list reads
    /// both (`BufferModel.linesRevision`).
    @Test func theLinesRevisionTellsOfALineOnceItsThere() {
        let (session, _) = makeSession()
        feed(session, ":doug!d@host JOIN #vela", ":alice!a@host PRIVMSG #vela :hi")
        let buffer = try! #require(session.buffer(named: "#vela"))
        let toldOfLines = LastLine(), toldOfRevision = LastLine()
        withObservationTracking { _ = buffer.lines } onChange: {
            MainActor.assumeIsolated { toldOfLines.text = buffer.lines.last?.text }
        }
        withObservationTracking { _ = buffer.linesRevision } onChange: {
            MainActor.assumeIsolated { toldOfRevision.text = buffer.lines.last?.text }
        }
        feed(session, ":alice!a@host PRIVMSG #vela :anyone here?")
        #expect(toldOfLines.text == "hi")
        #expect(toldOfRevision.text == "anyone here?")
    }

    @Test func ignoredUsersAreDropped() {
        let (session, _) = makeSession()
        session.config.ignoreMasks = ["spammer"]
        session.behaviorDidChange()
        feed(session, ":doug!d@host JOIN #vela", ":spammer!s@bad PRIVMSG #vela :buy now", ":alice!a@host PRIVMSG #vela :hi")
        let texts = session.buffer(named: "#vela")!.lines.filter { $0.kind == .message }.map(\.text)
        #expect(texts == ["hi"])
    }

    @Test func soujBouncerNetworksAreReported() {
        let (session, host) = makeSession()
        let batch = IRCBatch(id: "n1", type: "soju.im/bouncer-networks", params: [], parentID: nil)
        session.handle(.batchStarted(batch))
        feed(session,
             "@batch=n1 :irc.test BOUNCER NETWORK 1 name=Libera;host=irc.libera.chat;state=connected",
             "@batch=n1 :irc.test BOUNCER NETWORK 2 name=OFTC;host=irc.oftc.net",
             batch: batch)
        #expect(host.bouncerNetworks.isEmpty)   // reported once, at batch end
        session.handle(.batchEnded(batch))
        #expect(host.bouncerNetworks.map(\.name) == ["Libera", "OFTC"])
        #expect(host.bouncerNetworks.first?.state == "connected")
    }

    @Test func serverNoticesGoToServerBuffer() {
        let (session, _) = makeSession()
        feed(session, ":NickServ!s@services NOTICE doug :This nickname is registered")
        #expect(session.buffer(named: "NickServ") == nil)
        #expect(session.serverBuffer.lines.last?.text == "This nickname is registered")
    }

    @Test func sortsChannelsBeforeQueries() {
        let (session, _) = makeSession()
        feed(session, ":zed!z@h PRIVMSG doug :hi", ":doug!d@host JOIN #beta", ":doug!d@host JOIN #alpha")
        // Channels first; each group in the order buffers were opened.
        #expect(session.buffers.map(\.name) == ["#beta", "#alpha", "zed"])
    }
}

private final class LastLine: @unchecked Sendable {
    var text: String?
}

@MainActor
@Suite("NetworkSession over a mock transport")
struct SessionTransportTests {
    @Test func registersAndAutoJoins() async throws {
        let factory = MockTransportFactory { transport, _ in
            transport.setResponder { line in
                if line.hasPrefix("CAP LS") { return [":irc.test CAP * LS :server-time message-tags"] }
                if line.hasPrefix("CAP REQ") {
                    let caps = line.components(separatedBy: ":").last ?? ""
                    return [":irc.test CAP * ACK :\(caps)"]
                }
                if line == "CAP END" {
                    return [":irc.test 001 doug :Welcome", ":irc.test 005 doug CHANTYPES=# PREFIX=(ov)@+ NETWORK=TestNet :are supported"]
                }
                if line.hasPrefix("JOIN ") {
                    let channel = String(line.dropFirst(5))
                    return [":doug!d@host JOIN \(channel)", ":irc.test 353 doug = \(channel) :doug @alice", ":irc.test 366 doug \(channel) :End"]
                }
                return []
            }
        }
        let host = FakeHost()
        host.factory = factory
        let config = NetworkConfig(name: "", host: "irc.test", nick: "doug", autoJoin: [AutoJoinChannel(name: "#vela")])
        let session = NetworkSession(config: config, database: nil, transportFactory: factory.makeTransport)
        session.host = host
        session.connect()

        try await waitUntil { session.buffer(named: "#vela")?.memberCount == 2 }
        #expect(session.connectionState == .connected)
        #expect(session.capabilities.contains("server-time"))
        #expect(session.isupport.network == "TestNet")
        #expect(session.displayName == "TestNet")
        #expect(session.buffer(named: "#vela")?.isJoined == true)

        session.submit("hello world", in: session.buffer(named: "#vela")!)
        let transport = try #require(factory.latest)
        let sent = await transport.nextSentLine(timeout: .seconds(2)) { $0.hasPrefix("PRIVMSG") }
        #expect(sent == "PRIVMSG #vela :hello world")
    }
}

/// Waits for `condition`, checked on the main actor, returning as soon as it
/// holds. The whole run shares the main actor among many suites at once,
/// so the limit counts only time this test could run (`RunningDeadline`):
/// a wall-clock limit ran out under load while other suites had the main
/// actor. No test waits for it to run out, so the limit only guards
/// against a hang: 30 seconds, since CI's iOS Simulator has stopped for
/// most of 10 at once, and every wait running then ran out together.
@MainActor
func waitUntil(timeout: Duration = .seconds(30), _ condition: @MainActor () -> Bool) async throws {
    guard await RunningDeadline.wait(timeout: timeout, every: .milliseconds(20), until: { condition() }) else {
        throw WaitTimeout()
    }
}

struct WaitTimeout: Error {}
