// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Synchronization
import Testing
@testable import VelaCore
import VelaIRC
import VelaStore

/// An IRC server over `MockTransport`, without a bouncer: it answers JOIN
/// with the channel's topic and members, MODE with its modes and creation
/// time, and PING with PONG, as servers do. With `chathistory` it offers
/// `draft/chathistory` and answers every request with an empty page.
/// With `joinsYouIn`, it's a bouncer like ZNC: it joins you into those
/// channels as you connect.
final class FakeIRCd: Sendable {
    private struct State {
        var topics: [String: String] = [:]
        var banned: Set<String> = []
        var answersPings = true
        var live: MockTransport?
        var nextBatch = 0
        /// Every line Vela sent, across connections.
        var log: [String] = []
    }

    private final class Box: Sendable {
        let state: Mutex<State>
        init(_ state: State) { self.state = Mutex(state) }
    }

    let factory: MockTransportFactory
    let nick = "doug"
    private let box: Box

    init(topics: [String: String] = [:], chathistory: Bool = false, joinsYouIn: [String] = []) {
        let box = Box(State(topics: topics))
        self.box = box
        let nick = nick
        factory = MockTransportFactory { transport, _ in
            transport.setResponder { [weak transport] line in
                guard let transport else { return [] }
                return Self.reply(to: line, on: transport, box: box, nick: nick, chathistory: chathistory, joinsYouIn: joinsYouIn)
            }
        }
    }

    /// Sets (or clears) `channel`'s topic while Vela isn't there.
    func setTopic(_ topic: String?, for channel: String) {
        box.state.withLock { $0.topics[channel.lowercased()] = topic }
    }

    /// `channel` turns you away (474) from now on.
    func ban(from channel: String) {
        box.state.withLock { _ = $0.banned.insert(channel.lowercased()) }
    }

    func unban(from channel: String) {
        box.state.withLock { _ = $0.banned.remove(channel.lowercased()) }
    }

    /// The connection dies without a word: PING goes unanswered.
    func stopAnsweringPings() {
        box.state.withLock { $0.answersPings = false }
    }

    /// A line from the server on the live connection.
    func send(_ line: String) {
        box.state.withLock { $0.live }?.receive(line)
    }

    /// The connection closes.
    func cut() {
        let live = box.state.withLock { state -> MockTransport? in
            defer { state.live = nil }
            return state.live
        }
        live?.finish()
    }

    var sent: [String] { box.state.withLock { $0.log } }

    private static func burst(joining channel: String, nick: String, state: inout State) -> [String] {
        if state.banned.contains(channel.lowercased()) {
            return [":irc.test 474 \(nick) \(channel) :Cannot join channel (+b) - you are banned"]
        }
        var lines = [":\(nick)!d@host JOIN \(channel)"]
        if let topic = state.topics[channel.lowercased()] {
            lines += [":irc.test 332 \(nick) \(channel) :\(topic)", ":irc.test 333 \(nick) \(channel) alice!a@host 1700000000"]
        }
        return lines + [":irc.test 353 \(nick) = \(channel) :\(nick) @alice", ":irc.test 366 \(nick) \(channel) :End of /NAMES list."]
    }

    private static func reply(
        to line: String, on transport: MockTransport, box: Box, nick: String, chathistory: Bool, joinsYouIn: [String]
    ) -> [String] {
        box.state.withLock { $0.log.append(line) }
        if line.hasPrefix("CAP LS") {
            return [":irc.test CAP * LS :server-time batch" + (chathistory ? " draft/chathistory" : "")]
        }
        if line.hasPrefix("CAP REQ") {
            return [":irc.test CAP * ACK :\(line.split(separator: ":", maxSplits: 1).last.map(String.init) ?? "")"]
        }
        if line == "CAP END" {
            return box.state.withLock { state in
                state.live = transport
                var lines = [":irc.test 001 \(nick) :Welcome", ":irc.test 005 \(nick) CHANTYPES=# PREFIX=(ov)@+ :are supported"]
                for channel in joinsYouIn { lines += burst(joining: channel, nick: nick, state: &state) }
                return lines
            }
        }
        let words = line.split(separator: " ").map(String.init)
        if words.first == "JOIN", words.count >= 2 {
            return box.state.withLock { state in
                words[1].split(separator: ",").flatMap { burst(joining: String($0), nick: nick, state: &state) }
            }
        }
        if words.first == "PING", words.count >= 2 {
            return box.state.withLock { $0.answersPings } ? [":irc.test PONG irc.test :\(words[1])"] : []
        }
        if words.first == "MODE", words.count == 2, words[1].hasPrefix("#") {
            return [":irc.test 324 \(nick) \(words[1]) +nt", ":irc.test 329 \(nick) \(words[1]) 1600000000"]
        }
        if words.first == "CHATHISTORY", words.count >= 3 {
            let batch = box.state.withLock { state -> String in
                state.nextBatch += 1
                return "h\(state.nextBatch)"
            }
            let start = words[1] == "TARGETS" ? "BATCH +\(batch) draft/chathistory-targets" : "BATCH +\(batch) chathistory \(words[2])"
            return [":irc.test \(start)", ":irc.test BATCH -\(batch)"]
        }
        return []
    }
}

/// When Vela joins a channel again by itself (a reconnect, a bouncer
/// joining you in as you connect, or launching with the channel in your
/// list), the channel stays quiet: no line for your own join, the topic
/// only when it changed, and no "Disconnected". Where what was missed
/// can't be fetched, each channel says how long Vela was away, once.
@MainActor
@Suite("Rejoining channels quietly")
struct QuietRejoinTests {
    private static let gapNote = "Reconnected after 2 minutes; messages from then may be missing"

    @MainActor
    private struct Wired {
        let session: NetworkSession
        let host: FakeHost
        let server: FakeIRCd

        func channel(_ name: String) throws -> BufferModel {
            try #require(session.buffer(named: name))
        }

        /// Drops the connection and waits until Vela knows. `away` is how
        /// long it was gone, as the note will say.
        func drop(away: TimeInterval = 125) async throws {
            server.cut()
            try await waitUntil { session.connectionState == .disconnected }
            let lost = Date().addingTimeInterval(-away)
            for channel in session.lostAt.keys { session.lostAt[channel] = lost }
        }

        /// Connects again and waits for `channels` to be joined, with their
        /// modes in (the answer to the quiet MODE that follows each JOIN).
        func reconnect(_ channels: [String] = ["#vela"]) async throws {
            for channel in channels { session.buffer(named: channel)?.isTopicProtected = nil }
            session.connect()
            try await settle(channels)
        }

        func settle(_ channels: [String] = ["#vela"]) async throws {
            try await waitUntil {
                session.isConnected && channels.allSatisfy { session.buffer(named: $0).map { $0.isJoined && $0.isTopicProtected != nil } ?? false }
            }
        }

        /// The lines `buffer` got after its first `start`, up to `marker`:
        /// a line the server sends once everything before it has landed.
        func lines(in buffer: BufferModel, after start: Int, through marker: String) async throws -> [ChatLine] {
            server.send(":alice!a@host PRIVMSG \(buffer.name) :\(marker)")
            try await waitUntil { buffer.lines.contains { $0.text == marker } }
            return Array(buffer.lines.dropFirst(start)).filter { $0.text != marker }
        }
    }

    private func connect(
        _ server: FakeIRCd, autoJoin: [String] = ["#vela"], bouncer: BouncerKind = .none, database: VelaDatabase? = nil,
        id: UUID = UUID(), restores: Bool = false
    ) async throws -> Wired {
        let host = FakeHost()
        host.factory = server.factory
        // The test reconnects by hand, when it's ready.
        host.behavior.autoReconnect = false
        var config = NetworkConfig(id: id, name: "Test", host: "irc.test", nick: "doug", autoJoin: autoJoin.map { AutoJoinChannel(name: $0) })
        config.bouncerKind = bouncer
        let session = NetworkSession(config: config, database: database, transportFactory: server.factory.makeTransport)
        session.host = host
        if restores {
            await session.restoreBuffers()
            await session.recentHistoryLoaded()
        }
        let wired = Wired(session: session, host: host, server: server)
        session.connect()
        try await wired.settle(autoJoin)
        return wired
    }

    private func isOwnJoin(_ line: ChatLine) -> Bool { line.kind == .join && line.isSelf }

    // MARK: Reconnecting

    /// The first join shows in full; the rejoin after a dropped connection
    /// adds only the note that what was said meanwhile may be missing,
    /// with how long Vela was away. The console still says what happened.
    @Test func aReconnectWithoutHistoryMarksTheGapOnly() async throws {
        let server = FakeIRCd(topics: ["#vela": "Welcome to Vela"])
        let wired = try await connect(server)
        defer { wired.session.shutdown() }
        let vela = try wired.channel("#vela")
        #expect(vela.lines.contains(where: isOwnJoin))
        #expect(vela.lines.contains { $0.kind == .topic && $0.text == "Topic: Welcome to Vela" })

        try await wired.drop()
        let start = vela.lines.count
        try await wired.reconnect()
        let added = try await wired.lines(in: vela, after: start, through: "back")

        #expect(added.map(\.text) == [Self.gapNote])
        #expect(added.first?.kind == .info)
        #expect(!added.contains { $0.text.hasPrefix("Created") || $0.text.hasPrefix("Modes") || $0.text == "Disconnected" })
        #expect(vela.topic == "Welcome to Vela")
        #expect(wired.session.serverBuffer.lines.contains { $0.text.hasPrefix("Disconnected") })
        #expect(wired.session.serverBuffer.lines.contains { $0.text == "Connected as doug" })
    }

    /// Every channel Vela was in gets its own note, once; another
    /// reconnect gets another.
    @Test func eachChannelGetsOneNoteAReconnect() async throws {
        let server = FakeIRCd()
        let wired = try await connect(server, autoJoin: ["#vela", "#swift"])
        defer { wired.session.shutdown() }
        let vela = try wired.channel("#vela"), swift = try wired.channel("#swift")

        for away: TimeInterval in [125, 30] {
            try await wired.drop(away: away)
            let starts = (vela.lines.count, swift.lines.count)
            try await wired.reconnect(["#vela", "#swift"])
            let note = NetworkSession.reconnectedNote(after: away)
            #expect(try await wired.lines(in: vela, after: starts.0, through: "v\(away)").map(\.text) == [note])
            #expect(try await wired.lines(in: swift, after: starts.1, through: "s\(away)").map(\.text) == [note])
        }
    }

    /// A connection that drops again before every channel is back: a
    /// channel that wasn't rejoined in between counts from the first drop,
    /// since it has missed everything since, and one that was counts from
    /// the second.
    @Test func eachChannelCountsFromWhenItWasLost() async throws {
        let server = FakeIRCd()
        let wired = try await connect(server, autoJoin: ["#a", "#b"])
        let session = wired.session
        defer { session.shutdown() }
        let a = try wired.channel("#a"), b = try wired.channel("#b")
        let first = Date()
        session.gapClock = { first }
        server.cut()
        try await waitUntil { session.connectionState == .disconnected }

        // The next connection gets #a back, but not #b, and drops too.
        server.ban(from: "#b")
        session.gapClock = { first.addingTimeInterval(60) }
        try await wired.reconnect(["#a"])
        try await waitUntil { session.serverBuffer.lines.contains { $0.kind == .error && $0.text.contains("banned") } }
        #expect(!b.isJoined)
        session.gapClock = { first.addingTimeInterval(120) }
        server.cut()
        try await waitUntil { session.connectionState == .disconnected }

        server.unban(from: "#b")
        session.gapClock = { first.addingTimeInterval(600) }
        let starts = (a.lines.count, b.lines.count)
        try await wired.reconnect(["#a", "#b"])
        #expect(try await wired.lines(in: a, after: starts.0, through: "a").map(\.text) == [NetworkSession.reconnectedNote(after: 480)])
        #expect(try await wired.lines(in: b, after: starts.1, through: "b").map(\.text) == [NetworkSession.reconnectedNote(after: 600)])
        #expect(session.lostAt.isEmpty)
    }

    /// Leaving or removing a channel forgets when it was lost: joined
    /// again later, by hand, it shows its join and no note.
    @Test func aChannelYouLeaveForgetsWhenItWasLost() async throws {
        let server = FakeIRCd()
        let wired = try await connect(server, autoJoin: ["#a", "#b"])
        let session = wired.session
        defer { session.shutdown() }
        try await wired.drop()
        #expect(Set(session.lostAt.keys) == ["#a", "#b"])
        session.leave(try wired.channel("#a"))
        session.close(try wired.channel("#b"))
        #expect(session.lostAt.isEmpty)
    }

    /// A topic changed while Vela was away shows, once, as on a first join;
    /// the next rejoin, with the same topic, adds nothing.
    @Test func aChangedTopicShowsOnce() async throws {
        let server = FakeIRCd(topics: ["#vela": "Old topic"])
        let wired = try await connect(server)
        defer { wired.session.shutdown() }
        let vela = try wired.channel("#vela")

        try await wired.drop()
        server.setTopic("New topic", for: "#vela")
        var start = vela.lines.count
        try await wired.reconnect()
        var added = try await wired.lines(in: vela, after: start, through: "first")
        #expect(added.map(\.text) == [Self.gapNote, "Topic: New topic"])
        #expect(added.last?.kind == .topic)
        #expect(vela.topic == "New topic")

        try await wired.drop()
        start = vela.lines.count
        try await wired.reconnect()
        added = try await wired.lines(in: vela, after: start, through: "second")
        #expect(added.map(\.text) == [Self.gapNote])
    }

    /// A topic cleared while Vela was away isn't kept: the next one set
    /// shows, even if it's the old one again.
    @Test func aTopicClearedWhileAwayIsForgotten() async throws {
        let server = FakeIRCd(topics: ["#vela": "Old topic"])
        let wired = try await connect(server)
        defer { wired.session.shutdown() }
        let vela = try wired.channel("#vela")

        try await wired.drop()
        server.setTopic(nil, for: "#vela")
        try await wired.reconnect()
        #expect(vela.topic == nil)

        try await wired.drop()
        server.setTopic("Old topic", for: "#vela")
        let start = vela.lines.count
        try await wired.reconnect()
        let added = try await wired.lines(in: vela, after: start, through: "back")
        #expect(added.map(\.text) == [Self.gapNote, "Topic: Old topic"])
    }

    /// `/topic` asks for the topic, and shows it, changed or not.
    @Test func askingForTheTopicStillShowsIt() async throws {
        let server = FakeIRCd(topics: ["#vela": "Welcome"])
        let wired = try await connect(server)
        defer { wired.session.shutdown() }
        let vela = try wired.channel("#vela")
        try await wired.drop()
        try await wired.reconnect()

        let start = vela.lines.count
        server.send(":irc.test 332 doug #vela :Welcome")
        let added = try await wired.lines(in: vela, after: start, through: "after")
        #expect(added.map(\.text) == ["Topic: Welcome"])
    }

    /// With chat history, a reconnect fetches what was missed: nothing is
    /// added for the rejoin, not even the note.
    @Test func aReconnectWithChatHistoryAddsNothing() async throws {
        let server = FakeIRCd(topics: ["#vela": "Welcome"], chathistory: true)
        let wired = try await connect(server)
        defer { wired.session.shutdown() }
        let vela = try wired.channel("#vela")

        try await wired.drop()
        let start = vela.lines.count
        let asked = server.sent.filter { $0.hasPrefix("CHATHISTORY") && $0.contains("#vela") }.count
        try await wired.reconnect()
        // It caught up, so there's no gap to mark.
        try await waitUntil { server.sent.filter { $0.hasPrefix("CHATHISTORY") && $0.contains("#vela") }.count > asked }
        #expect(try await wired.lines(in: vela, after: start, through: "back").isEmpty)
    }

    /// A bouncer joins you into its channels as you connect, and plays
    /// back what you missed: nothing is added either. A channel it has
    /// that Vela never saw shows its join, as a first join does.
    @Test func aBouncerThatJoinsYouInAddsNothing() async throws {
        let server = FakeIRCd(topics: ["#vela": "Welcome"], joinsYouIn: ["#vela"])
        let wired = try await connect(server, autoJoin: [], bouncer: .znc)
        defer { wired.session.shutdown() }
        try await wired.settle(["#vela"])
        let vela = try wired.channel("#vela")
        // Vela had never seen it.
        #expect(vela.lines.contains(where: isOwnJoin))

        try await wired.drop()
        let start = vela.lines.count
        try await wired.reconnect()
        #expect(try await wired.lines(in: vela, after: start, through: "back").isEmpty)
        // Vela left the joining to the bouncer.
        #expect(!server.sent.contains { $0.hasPrefix("JOIN") })
    }

    /// soju, with chat history, as it joins you in: nothing added.
    @Test func sojuAddsNothing() async throws {
        let soju = FakeSoju(limit: 50)
        let host = FakeHost()
        host.factory = soju.factory
        host.behavior.autoReconnect = false
        var config = NetworkConfig(name: "Libera via soju", host: "soju.test", nick: "doug")
        config.bouncerKind = .soju
        config.parentNetworkID = UUID()
        config.bouncerNetworkID = "libera"
        let session = NetworkSession(config: config, database: nil, transportFactory: soju.factory.makeTransport)
        session.host = host
        defer { session.shutdown() }
        session.connect()
        try await waitUntil { session.buffer(named: "#vela")?.isJoined == true }
        let vela = try #require(session.buffer(named: "#vela"))
        #expect(vela.lines.contains(where: isOwnJoin))

        soju.cut()
        try await waitUntil { session.connectionState == .disconnected }
        for channel in session.lostAt.keys { session.lostAt[channel] = Date().addingTimeInterval(-125) }
        let start = vela.lines.count
        soju.say("ada", in: "#vela", "missed")
        session.connect()
        try await waitUntil { vela.lines.contains { $0.text == "missed" } }
        soju.say("ada", in: "#vela", "back")
        try await waitUntil { vela.lines.contains { $0.text == "back" } }
        #expect(Array(vela.lines.dropFirst(start)).map(\.text) == ["missed", "back"])
    }

    // MARK: Joins that still show

    /// A channel you join yourself shows its join and topic, as before,
    /// and so does joining again by hand a channel you were kicked from.
    @Test func aChannelYouJoinShowsItsJoin() async throws {
        let server = FakeIRCd(topics: ["#new": "Brand new"])
        let wired = try await connect(server)
        defer { wired.session.shutdown() }

        wired.session.submit("/join #new", in: wired.session.serverBuffer)
        try await wired.settle(["#new"])
        let new = try wired.channel("#new")
        #expect(new.lines.contains(where: isOwnJoin))
        #expect(new.lines.contains { $0.text == "Topic: Brand new" })

        server.send(":alice!a@host KICK #new doug :out")
        try await waitUntil { !new.isJoined }
        #expect(new.lines.last?.text == "alice kicked doug from #new (out)")
        let start = new.lines.count
        new.isTopicProtected = nil
        wired.session.submit("/join #new", in: new)
        try await wired.settle(["#new"])
        let added = try await wired.lines(in: new, after: start, through: "back")
        #expect(added.contains(where: isOwnJoin))
        #expect(added.contains { $0.text == "Topic: Brand new" })
        #expect(!added.contains { $0.text.hasPrefix("Reconnected") })
    }

    /// Joining by hand, while Vela is rejoining the channel by itself,
    /// shows the join.
    @Test func joiningByHandWhileItRejoinsShowsTheJoin() async throws {
        let server = FakeIRCd()
        let wired = try await connect(server)
        defer { wired.session.shutdown() }
        let vela = try wired.channel("#vela")
        try await wired.drop()
        server.ban(from: "#vela")
        wired.session.connect()
        try await waitUntil { wired.session.serverBuffer.lines.contains { $0.kind == .error && $0.text.contains("banned") } }
        #expect(wired.session.quietRejoins.contains("#vela"))

        let start = vela.lines.count
        server.unban(from: "#vela")
        wired.session.submit("/join #vela", in: vela)
        try await wired.settle()
        #expect(Array(vela.lines.dropFirst(start)).contains(where: isOwnJoin))
    }

    /// Someone else joining is shown as always, after a quiet rejoin too.
    @Test func someoneElsesJoinIsUnchanged() async throws {
        let server = FakeIRCd()
        let wired = try await connect(server)
        defer { wired.session.shutdown() }
        let vela = try wired.channel("#vela")
        try await wired.drop()
        try await wired.reconnect()

        server.send(":wren!w@host JOIN #vela")
        try await waitUntil { vela.lines.contains { $0.kind == .join && $0.nick == "wren" } }
        #expect(vela.lines.last?.text == "wren (w@host) joined #vela")
        #expect(vela.member(named: "wren", caseMapping: .rfc1459) != nil)
    }

    /// A channel that turns Vela away as it rejoins says why where it
    /// always has, and gets no note.
    @Test func aRefusedRejoinStillSaysWhy() async throws {
        let server = FakeIRCd()
        let wired = try await connect(server)
        defer { wired.session.shutdown() }
        let vela = try wired.channel("#vela")
        try await wired.drop()
        server.ban(from: "#vela")
        let start = vela.lines.count
        wired.session.connect()
        try await waitUntil { wired.session.serverBuffer.lines.contains { $0.kind == .error && $0.text.contains("banned") } }
        #expect(!vela.isJoined)
        #expect(vela.lines.count == start)
    }

    // MARK: Read state

    /// Where you'd read, the unread counts and the New line come through a
    /// quiet rejoin as they would any reconnect: the note isn't unread,
    /// and what's said after it is.
    @Test func readStateCarriesAcrossAQuietRejoin() async throws {
        let server = FakeIRCd(topics: ["#vela": "Welcome"])
        let wired = try await connect(server)
        defer { wired.session.shutdown() }
        let vela = try wired.channel("#vela")
        server.send(":alice!a@host PRIVMSG #vela :seen")
        try await waitUntil { vela.lines.contains { $0.text == "seen" } }
        wired.session.markRead(vela)
        let readAt = try #require(vela.lastReadAt)
        #expect(vela.unreadCount == 0)

        try await wired.drop()
        try await wired.reconnect()
        #expect(vela.lastReadAt == readAt)
        #expect(vela.unreadCount == 0)
        #expect(vela.highlightCount == 0)

        server.send(":alice!a@host PRIVMSG #vela :new")
        server.send(":alice!a@host PRIVMSG #vela :doug: you there?")
        try await waitUntil { vela.unreadCount == 2 }
        #expect(vela.highlightCount == 1)
        #expect(vela.unreadMarkerAfter == readAt)
        #expect(wired.host.notable.map(\.text) == ["doug: you there?"])
        // The note came after where you'd read, so the New line is above
        // it, as it was above "Disconnected" before.
        let note = try #require(vela.lines.first { $0.text == Self.gapNote })
        #expect(note.time > readAt)
    }

    // MARK: Kept open in the background

    /// iOS suspended Vela with the connection open, and the server answers
    /// the check when Vela is back: that's no reconnect, so no note, and
    /// what was said meanwhile comes in as it was said.
    @Test func aConnectionThatAnswersAfterASuspensionAddsNothing() async throws {
        let server = FakeIRCd(topics: ["#vela": "Welcome"])
        let wired = try await connect(server)
        defer { wired.session.shutdown() }
        let vela = try wired.channel("#vela")
        let start = vela.lines.count

        wired.session.stayConnectedWhileSuspended()
        server.send(":alice!a@host PRIVMSG #vela :said while you were away")
        wired.session.checkConnectionAfterSuspension()
        try await waitUntil { !wired.session.keptThroughSuspension }

        let added = try await wired.lines(in: vela, after: start, through: "back")
        #expect(added.map(\.text) == ["said while you were away"])
        #expect(!server.sent.contains { $0.hasPrefix("QUIT") })
        #expect(server.sent.filter { $0.hasPrefix("JOIN ") }.count == 1, "no rejoin")
    }

    /// The connection died while Vela was suspended: it closed meanwhile
    /// (heard as Vela thaws), or it doesn't answer the check. It's
    /// replaced as Vela comes back, rejoined with only the note, which
    /// counts from when Vela was suspended (when the server let it go
    /// isn't known), not from when Vela found out.
    @Test(arguments: [true, false])
    func aConnectionThatDiedWhileSuspendedCountsFromTheSuspension(closedMeanwhile: Bool) async throws {
        let server = FakeIRCd(topics: ["#vela": "Welcome"])
        let wired = try await connect(server)
        let session = wired.session
        defer { session.shutdown() }
        let vela = try wired.channel("#vela")
        session.resumeCheckTimeout = .milliseconds(300)
        wired.host.behavior.autoReconnect = true
        let suspended = Date()
        session.gapClock = { suspended }
        session.stayConnectedWhileSuspended()

        // Ten minutes later.
        session.gapClock = { suspended.addingTimeInterval(600) }
        let start = vela.lines.count
        vela.isTopicProtected = nil
        if closedMeanwhile {
            server.cut()
            try await waitUntil { session.connectionState == .disconnected }
        } else {
            server.stopAnsweringPings()
        }
        session.checkConnectionAfterSuspension()
        try await waitUntil { server.sent.filter { $0.hasPrefix("JOIN ") }.count == 2 }
        try await wired.settle()

        let added = try await wired.lines(in: vela, after: start, through: "back")
        #expect(added.map(\.text) == ["Reconnected after 10 minutes; messages from then may be missing"])
        #expect(session.suspendedAt == nil)
    }

    // MARK: Launching

    /// Launching with a channel in your list joins it quietly: no line for
    /// the join, and no note (a launch isn't a reconnect), but the topic,
    /// which Vela doesn't keep from one run to the next.
    @Test func launchingJoinsQuietlyWithoutANote() async throws {
        let database = try VelaDatabase.inMemory()
        let id = UUID()
        let server = FakeIRCd(topics: ["#vela": "Welcome"])
        let first = try await connect(server, database: database, id: id)
        #expect(try first.channel("#vela").lines.contains(where: isOwnJoin))
        first.session.shutdown()
        await first.session.flushPendingRecordsNow()

        let second = try await connect(server, database: database, id: id, restores: true)
        defer { second.session.shutdown() }
        let vela = try second.channel("#vela")
        let added = try await second.lines(in: vela, after: 0, through: "hello").filter { !$0.isHistory }
        #expect(added.map(\.text) == ["Topic: Welcome"])
    }

    // MARK: The note's words

    @Test(arguments: [
        (5, "less than a minute"), (59, "less than a minute"), (60, "1 minute"), (89, "1 minute"), (125, "2 minutes"),
        (59 * 60, "59 minutes"), (3599, "1 hour"), (3600, "1 hour"), (3600 + 5 * 60, "1 hour and 5 minutes"),
        (2 * 3600 + 60, "2 hours and 1 minute"), (8 * 3600, "8 hours"), (86400, "1 day"),
        (2 * 86400 + 3 * 3600 + 120, "2 days and 3 hours"),
    ] as [(Double, String)])
    func theSpanIsSaidPlainly(seconds: Double, words: String) {
        #expect(NetworkSession.spokenSpan(seconds) == words)
    }

    @Test func theNoteReadsAsOneSentence() {
        #expect(NetworkSession.reconnectedNote(after: 125) == Self.gapNote)
        #expect(NetworkSession.reconnectedNote(after: 10) == "Reconnected after less than a minute; messages from then may be missing")
    }
}
