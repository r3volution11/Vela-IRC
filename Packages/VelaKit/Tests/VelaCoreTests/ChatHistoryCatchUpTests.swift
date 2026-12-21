// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Synchronization
import Testing
@testable import VelaCore
import VelaIRC
import VelaStore

/// A soju-like bouncer over `MockTransport`. It keeps everything said in
/// its channels and to you, joins you into its channels as you connect,
/// and, as soju does once `draft/chathistory` is on, never plays anything
/// back by itself: the client asks with CHATHISTORY. It answers LATEST,
/// BEFORE, AFTER, BETWEEN and TARGETS as soju does, by timestamp only, at
/// most `limit` messages a request (its `CHATHISTORY` ISUPPORT token).
///
/// Its clock counts whole milliseconds, as server-time does, and never
/// stamps two messages alike.
final class FakeSoju: Sendable {
    struct Message: Sendable {
        let ms: Int64
        let msgid: String
        /// Who said it.
        let nick: String
        /// The conversation it's kept in: the channel, or the other person
        /// of a private conversation.
        let conversation: String
        /// The PRIVMSG's target on the wire.
        let to: String
        let text: String
    }

    private struct State {
        var messages: [Message] = []
        /// The connection that's registered, if any.
        var live: MockTransport?
        /// The connection died without either side knowing yet: nothing
        /// reaches Vela, but the bouncer goes on keeping what's said.
        var silent = false
        var lastMs: Int64 = 0
        var nextID = 0
        var nextBatch = 0
        /// Every CHATHISTORY command Vela sent, in order.
        var requests: [String] = []
        /// While set, BEFORE commands wait here unanswered (see `holdPages`).
        var holdsPages = false
        var heldPages: [(MockTransport, String)] = []
        /// While set, BEFORE commands fail (see `failPages`).
        var failsPages = false
        /// TARGETS isn't supported (see `failTargets`).
        var failsTargets = false
    }

    private final class Box: Sendable {
        let state = Mutex(State())
    }

    let factory: MockTransportFactory
    let limit: Int
    let channels: [String]
    let nick = "doug"
    private let box: Box

    init(channels: [String] = ["#vela"], limit: Int = 50) {
        let box = Box()
        self.box = box
        self.limit = limit
        self.channels = channels
        let nick = nick
        factory = MockTransportFactory { transport, _ in
            transport.setResponder { [weak transport] line in
                guard let transport else { return [] }
                return Self.reply(to: line, on: transport, box: box, channels: channels, limit: limit, nick: nick)
            }
        }
    }

    // MARK: What happens on the network

    /// `nick` says `text` in `channel`; Vela hears it if it's connected.
    @discardableResult
    func say(_ nick: String, in channel: String, _ text: String) -> Message {
        store(nick: nick, conversation: channel, to: channel, text: text)
    }

    /// `nick` messages you privately.
    @discardableResult
    func message(from nick: String, _ text: String) -> Message {
        store(nick: nick, conversation: nick, to: self.nick, text: text)
    }

    /// The connection dies without anyone knowing: from here on nothing
    /// reaches Vela until it notices (`cut()`), as when Wi-Fi drops.
    func goSilent() {
        box.state.withLock { $0.silent = true }
    }

    /// The connection closes (a restart, or Vela's ping timing out).
    func cut() {
        let live = box.state.withLock { state -> MockTransport? in
            defer { state.live = nil }
            return state.live
        }
        live?.finish()
    }

    /// Holds BEFORE commands (a catch-up's pages after its first, and
    /// scrolling up) without answering, until `releasePages()`.
    func holdPages() {
        box.state.withLock { $0.holdsPages = true }
    }

    /// Stops holding pages, forgetting the ones held (their connection
    /// is gone).
    func forgetHeldPages() {
        box.state.withLock { state in
            state.holdsPages = false
            state.heldPages = []
        }
    }

    /// Answers BEFORE commands with FAIL, as a server whose history store
    /// is having trouble does, until `failPages(false)`.
    func failPages(_ fails: Bool = true) {
        box.state.withLock { $0.failsPages = fails }
    }

    func releasePages() {
        let held = box.state.withLock { state -> [(MockTransport, String)] in
            state.holdsPages = false
            defer { state.heldPages = [] }
            return state.heldPages
        }
        for (transport, line) in held {
            let words = line.split(separator: " ").map(String.init)
            transport.receive(lines: box.state.withLock { Self.history(words, limit: limit, nick: nick, state: &$0) })
        }
    }

    /// Answers TARGETS with FAIL, as a server without it does.
    func failTargets() {
        box.state.withLock { $0.failsTargets = true }
    }

    /// Every CHATHISTORY command Vela sent.
    var requests: [String] { box.state.withLock { $0.requests } }

    /// BEFORE commands waiting for `releasePages()`.
    var heldPages: [String] { box.state.withLock { $0.heldPages.map(\.1) } }

    @discardableResult
    private func store(nick: String, conversation: String, to: String, text: String) -> Message {
        let (message, live) = box.state.withLock { state -> (Message, MockTransport?) in
            let message = Self.append(nick: nick, conversation: conversation, to: to, text: text, state: &state)
            return (message, state.silent ? nil : state.live)
        }
        live?.receive(Self.wire(message, batch: nil))
        return message
    }

    // MARK: The server's side

    private static func now(_ state: inout State) -> Int64 {
        let ms = max(Int64((Date().timeIntervalSince1970 * 1000).rounded(.down)), state.lastMs + 1)
        state.lastMs = ms
        return ms
    }

    private static func append(nick: String, conversation: String, to: String, text: String, state: inout State) -> Message {
        state.nextID += 1
        let message = Message(ms: now(&state), msgid: "soju-\(state.nextID)", nick: nick, conversation: conversation, to: to, text: text)
        state.messages.append(message)
        return message
    }

    /// server-time for whole milliseconds, written out by hand so it says
    /// exactly the millisecond kept.
    static func stamp(_ ms: Int64) -> String {
        let seconds = IRCTime.format(Date(timeIntervalSince1970: Double(ms / 1000)))
        let fraction = String(format: "%03lld", ms % 1000)
        // "2026-12-20T10:00:00.000Z" → put the milliseconds in.
        return seconds.replacingOccurrences(of: ".000Z", with: ".\(fraction)Z")
    }

    private static func milliseconds(_ bound: String) -> Int64? {
        guard bound.hasPrefix("timestamp="), let date = IRCTime.parse(String(bound.dropFirst("timestamp=".count))) else { return nil }
        return Int64((date.timeIntervalSince1970 * 1000).rounded())
    }

    private static func wire(_ message: Message, batch: String?) -> String {
        let tags = (batch.map { "batch=\($0);" } ?? "") + "time=\(stamp(message.ms));msgid=\(message.msgid)"
        return "@\(tags) :\(message.nick)!\(message.nick)@host PRIVMSG \(message.to) :\(message.text)"
    }

    private static func reply(to line: String, on transport: MockTransport, box: Box, channels: [String], limit: Int, nick: String) -> [String] {
        if line.hasPrefix("CAP LS") {
            return [":soju.test CAP * LS :server-time message-tags batch echo-message draft/chathistory soju.im/bouncer-networks"]
        }
        if line.hasPrefix("CAP REQ") {
            return [":soju.test CAP * ACK :\(line.split(separator: ":", maxSplits: 1).last.map(String.init) ?? "")"]
        }
        if line == "CAP END" {
            let ms = box.state.withLock { state -> Int64 in
                state.live = transport
                state.silent = false
                return now(&state)
            }
            var lines = [
                ":soju.test 001 \(nick) :Welcome to soju",
                ":soju.test 005 \(nick) CHANTYPES=# PREFIX=(ov)@+ CASEMAPPING=rfc1459 CHATHISTORY=\(limit) NETWORK=Libera :are supported",
            ]
            for channel in channels {
                lines += [
                    "@time=\(stamp(ms)) :\(nick)!\(nick)@host JOIN \(channel)",
                    ":soju.test 353 \(nick) = \(channel) :\(nick) ada",
                    ":soju.test 366 \(nick) \(channel) :End of /NAMES list",
                ]
            }
            return lines
        }
        if line.hasPrefix("PRIVMSG ") {
            // Your own message: kept, and echoed back (echo-message).
            let parts = line.dropFirst("PRIVMSG ".count).split(separator: " ", maxSplits: 1)
            guard parts.count == 2 else { return [] }
            let target = String(parts[0])
            let text = String(parts[1].dropFirst())
            let message = box.state.withLock { append(nick: nick, conversation: target, to: target, text: text, state: &$0) }
            return [wire(message, batch: nil)]
        }
        guard line.hasPrefix("CHATHISTORY ") else { return [] }
        let words = line.split(separator: " ").map(String.init)
        let (held, fails, failsTargets) = box.state.withLock { state -> (Bool, Bool, Bool) in
            state.requests.append(line)
            let isPage = words.count > 1 && words[1] == "BEFORE"
            if state.holdsPages, isPage {
                state.heldPages.append((transport, line))
                return (true, false, false)
            }
            return (false, isPage && state.failsPages, state.failsTargets)
        }
        if held { return [] }
        if failsTargets, words.count > 1, words[1] == "TARGETS" {
            return [":soju.test FAIL CHATHISTORY INVALID_PARAMS TARGETS :Unknown subcommand"]
        }
        if fails, words.count > 2 {
            return [":soju.test FAIL CHATHISTORY MESSAGE_ERROR BEFORE \(words[2]) :Messages could not be retrieved"]
        }
        return box.state.withLock { history(words, limit: limit, nick: nick, state: &$0) }
    }

    /// soju's answer to `CHATHISTORY <words…>`.
    private static func history(_ words: [String], limit: Int, nick: String, state: inout State) -> [String] {
        guard words.count >= 4 else { return [":soju.test FAIL CHATHISTORY INVALID_PARAMS :Missing parameters"] }
        state.nextBatch += 1
        let batch = "h\(state.nextBatch)"
        let subcommand = words[1]
        let requested = min(Int(words.last ?? "") ?? limit, limit)

        if subcommand == "TARGETS" {
            guard let a = milliseconds(words[2]), let b = milliseconds(words[3]) else {
                return [":soju.test FAIL CHATHISTORY INVALID_PARAMS TARGETS :Invalid bounds"]
            }
            let (low, high) = (min(a, b), max(a, b))
            var latest: [String: Int64] = [:]
            for message in state.messages where message.ms > low && message.ms < high {
                latest[message.conversation] = max(latest[message.conversation] ?? 0, message.ms)
            }
            let targets = latest.sorted { $0.value < $1.value }.prefix(requested)
            return [":soju.test BATCH +\(batch) draft/chathistory-targets"]
                + targets.map { "@batch=\(batch) :soju.test CHATHISTORY TARGETS \($0.key) \(stamp($0.value))" }
                + [":soju.test BATCH -\(batch)"]
        }

        let target = words[2]
        let inConversation = state.messages.filter { $0.conversation.lowercased() == target.lowercased() }
        var picked: [Message]
        switch subcommand {
        case "LATEST":
            if words[3] == "*" {
                picked = Array(inConversation.suffix(requested))
            } else if let after = milliseconds(words[3]) {
                picked = Array(inConversation.filter { $0.ms > after }.suffix(requested))
            } else {
                return [":soju.test FAIL CHATHISTORY INVALID_PARAMS LATEST :Invalid first bound"]
            }
        case "BEFORE":
            guard let before = milliseconds(words[3]) else { return [":soju.test FAIL CHATHISTORY INVALID_PARAMS BEFORE :Invalid first bound"] }
            picked = Array(inConversation.filter { $0.ms < before }.suffix(requested))
        case "AFTER":
            guard let after = milliseconds(words[3]) else { return [":soju.test FAIL CHATHISTORY INVALID_PARAMS AFTER :Invalid first bound"] }
            picked = Array(inConversation.filter { $0.ms > after }.prefix(requested))
        case "BETWEEN":
            guard words.count >= 5, let first = milliseconds(words[3]), let second = milliseconds(words[4]) else {
                return [":soju.test FAIL CHATHISTORY INVALID_PARAMS BETWEEN :Invalid bounds"]
            }
            if first < second {
                picked = Array(inConversation.filter { $0.ms > first && $0.ms < second }.prefix(requested))
            } else {
                // Backwards: the ones nearest the first bound.
                picked = Array(inConversation.filter { $0.ms < first && $0.ms > second }.suffix(requested))
            }
        default:
            return [":soju.test FAIL CHATHISTORY INVALID_PARAMS \(subcommand) :Unknown subcommand"]
        }
        return [":soju.test BATCH +\(batch) chathistory \(target)"]
            + picked.map { wire($0, batch: batch) }
            + [":soju.test BATCH -\(batch)"]
    }
}

/// Reconnecting to a bouncer or server with `draft/chathistory` fetches
/// what was said while Vela was away, in every conversation.
@MainActor
@Suite("Catching up after reconnecting (chathistory)")
struct ChatHistoryCatchUpTests {
    /// A network soju provides (bound with BOUNCER BIND).
    private static var config: NetworkConfig {
        var config = NetworkConfig(name: "Libera via soju", host: "soju.test", nick: "doug")
        config.bouncerKind = .soju
        config.parentNetworkID = UUID()
        config.bouncerNetworkID = "libera"
        return config
    }

    /// A session connected to `soju`, and its host (which the session holds
    /// weakly, so the test holds it).
    @MainActor
    private struct Wired {
        let session: NetworkSession
        let host: FakeHost
        let soju: FakeSoju

        func channel(_ name: String) throws -> BufferModel {
            try #require(session.buffer(named: name))
        }

        /// Drops the connection and waits until Vela knows.
        func drop() async throws {
            soju.cut()
            try await waitUntil { session.connectionState == .disconnected }
        }

        func reconnect() async throws {
            session.connect()
            try await waitUntil { session.isConnected && soju.channels.allSatisfy { session.buffer(named: $0)?.isJoined == true } }
        }
    }

    private func connect(_ soju: FakeSoju, database: VelaDatabase? = nil, scrollback: Int = 1000) async throws -> Wired {
        let host = FakeHost()
        host.factory = soju.factory
        // The test reconnects by hand, when it's ready.
        host.behavior.autoReconnect = false
        host.behavior.scrollbackInMemory = scrollback
        let session = NetworkSession(config: Self.config, database: database, transportFactory: soju.factory.makeTransport)
        session.host = host
        session.connect()
        try await waitUntil { soju.channels.allSatisfy { session.buffer(named: $0)?.isJoined == true } }
        return Wired(session: session, host: host, soju: soju)
    }

    private func texts(_ buffer: BufferModel, prefix: String) -> [String] {
        buffer.lines.filter { $0.kind == .message && $0.text.hasPrefix(prefix) }.map(\.text)
    }

    /// Waits for `condition`, returning whether it came to hold (rather
    /// than failing), so a test can say what it found instead.
    private func arrives(timeout: Duration = .seconds(10), _ condition: @MainActor () -> Bool) async -> Bool {
        (try? await waitUntil(timeout: timeout, condition)) != nil
    }

    // MARK: Everything missed

    /// Fewer lines than one request brings, and more: either way, every
    /// line said while Vela was away is there afterwards, once, in order,
    /// with nothing it already had fetched twice.
    @Test(arguments: [30, 120])
    func reconnectingFetchesEverythingMissed(missed: Int) async throws {
        let soju = FakeSoju(limit: 50)
        let wired = try await connect(soju)
        defer { wired.session.shutdown() }
        let vela = try wired.channel("#vela")
        soju.say("ada", in: "#vela", "seen 1")
        soju.say("ada", in: "#vela", "seen 2")
        try await waitUntil { texts(vela, prefix: "seen").count == 2 }
        wired.session.markRead(vela)

        try await wired.drop()
        for index in 1...missed { soju.say("ada", in: "#vela", "missed \(index)") }
        try await wired.reconnect()

        let all = await arrives { texts(vela, prefix: "missed").count == missed }
        #expect(all, "Only \(texts(vela, prefix: "missed").count) of \(missed) missed lines arrived")
        #expect(texts(vela, prefix: "missed") == (1...missed).map { "missed \($0)" })
        #expect(texts(vela, prefix: "seen") == ["seen 1", "seen 2"])
        #expect(vela.lines.filter { $0.text.hasPrefix("missed") }.allSatisfy { $0.isHistory })
        // Counted as unread, never notified.
        #expect(vela.unreadCount == missed)
        #expect(wired.host.notable.isEmpty)
    }

    /// A connection that died without Vela knowing (Wi-Fi gone, a router
    /// forgetting it) is noticed only when the ping times out, a minute or
    /// two later. What was said in between never arrived, so it's fetched
    /// too: catching up starts from the newest message Vela has, not from
    /// when it noticed.
    @Test func whatTheDeadConnectionMissedIsFetchedToo() async throws {
        let soju = FakeSoju(limit: 50)
        let wired = try await connect(soju)
        defer { wired.session.shutdown() }
        let vela = try wired.channel("#vela")
        soju.say("ada", in: "#vela", "seen")
        try await waitUntil { texts(vela, prefix: "seen").count == 1 }

        soju.goSilent()
        soju.say("ada", in: "#vela", "lost while the connection was dead")
        // Time passes before the ping times out (a scenario, not a wait for
        // something to happen).
        try await Task.sleep(for: .milliseconds(50))
        try await wired.drop()
        soju.say("ada", in: "#vela", "said while away")
        try await wired.reconnect()

        try await waitUntil { vela.lines.contains { $0.text == "said while away" } }
        let lost = await arrives { vela.lines.contains { $0.text == "lost while the connection was dead" } }
        #expect(lost, "The line said while the connection was dead never arrived")
    }

    /// Someone who messaged you while you were away, with no conversation
    /// open: the bouncer lists them (TARGETS), and their messages open the
    /// conversation, unread but without a notification.
    @Test func privateMessagesFromSomeoneNewAreFetched() async throws {
        let soju = FakeSoju(limit: 50)
        let wired = try await connect(soju)
        defer { wired.session.shutdown() }
        let session = wired.session
        let vela = try wired.channel("#vela")
        soju.say("ada", in: "#vela", "seen")
        try await waitUntil { texts(vela, prefix: "seen").count == 1 }

        try await wired.drop()
        soju.message(from: "erin", "hey, are you around?")
        // Listed too, and not opened: the bouncer's service, and a channel
        // (it catches up as it's joined).
        soju.message(from: "BouncerServ", "network libera reconnected")
        soju.say("ada", in: "#vela", "said while away")
        soju.message(from: "erin", "no rush")
        try await wired.reconnect()

        let opened = await arrives { session.buffer(named: "erin")?.lines.count == 2 }
        #expect(opened, "erin's messages never arrived")
        let erin = try #require(session.buffer(named: "erin"))
        #expect(erin.kind == .query)
        #expect(erin.lines.map(\.text) == ["hey, are you around?", "no rush"])
        #expect(erin.lines.allSatisfy { $0.isHistory })
        #expect(erin.unreadCount == 2)
        #expect(wired.host.notable.isEmpty)
        try await waitUntil { session.missedConversations == nil && session.catchingUp.isEmpty }
        #expect(session.buffer(named: "BouncerServ") == nil)
        #expect(texts(vela, prefix: "said while away").count == 1)
        #expect(soju.requests.filter { $0.contains(" erin ") }.count == 1)
    }

    /// A server without TARGETS: nothing is left waiting for it, and the
    /// open conversations still catch up.
    @Test func aServerWithoutTargetsStillCatchesUp() async throws {
        let soju = FakeSoju(limit: 50)
        soju.failTargets()
        let wired = try await connect(soju)
        defer { wired.session.shutdown() }
        let vela = try wired.channel("#vela")
        soju.say("ada", in: "#vela", "seen")
        try await waitUntil { texts(vela, prefix: "seen").count == 1 }

        try await wired.drop()
        soju.say("ada", in: "#vela", "missed")
        try await wired.reconnect()
        try await waitUntil { texts(vela, prefix: "missed").count == 1 }
        try await waitUntil { soju.requests.contains { $0.hasPrefix("CHATHISTORY TARGETS") } && wired.session.missedConversations == nil }
    }

    /// A conversation closed while it catches up stays closed: its catch-up
    /// stops, and the page on its way brings nothing.
    @Test func closingAConversationStopsItsCatchUp() async throws {
        let soju = FakeSoju(limit: 50)
        let wired = try await connect(soju)
        defer { wired.session.shutdown() }
        let session = wired.session
        let vela = try wired.channel("#vela")
        soju.message(from: "erin", "hi")
        try await waitUntil { session.buffer(named: "erin") != nil }

        try await wired.drop()
        for index in 1...120 { soju.message(from: "erin", "missed \(index)") }
        soju.holdPages()
        try await wired.reconnect()
        let erin = try wired.channel("erin")
        try await waitUntil { texts(erin, prefix: "missed").count == 50 && soju.heldPages.count == 1 }
        session.close(erin)
        #expect(session.catchingUp.isEmpty)
        #expect(session.catchUpPagesSent == 0)
        soju.releasePages()
        // Something said after the page: once it's here, so is the page.
        soju.say("ada", in: "#vela", "after the page")
        try await waitUntil { texts(vela, prefix: "after the page").count == 1 }
        #expect(session.buffer(named: "erin") == nil)
        #expect(session.historyRequests.isEmpty)
    }

    // MARK: Long absences

    /// More missed than one catch-up brings (here the 200 lines a
    /// conversation keeps in memory): the newest arrive, the lines before
    /// them let go of their place so nothing hides the gap, and scrolling
    /// up loads the gap from the server, back to what Vela had.
    @Test func aLongAbsenceLeavesNoSilentGap() async throws {
        let soju = FakeSoju(limit: 50)
        let wired = try await connect(soju, scrollback: 200)
        defer { wired.session.shutdown() }
        let session = wired.session
        let vela = try wired.channel("#vela")
        soju.say("ada", in: "#vela", "seen 1")
        let seen = soju.say("ada", in: "#vela", "seen 2")
        try await waitUntil { texts(vela, prefix: "seen").count == 2 }
        session.markRead(vela)

        try await wired.drop()
        for index in 1...300 { soju.say("ada", in: "#vela", "missed \(index)") }
        let asked = soju.requests.count
        try await wired.reconnect()

        try await waitUntil { session.catchingUp.isEmpty }
        // The newest, with nothing missing in between. (Each page before
        // the first starts at the oldest line so far, in case lines stamped
        // alike were cut off, so 200 lines brought hold a few copies.)
        let fetched = texts(vela, prefix: "missed")
        #expect((190...200).contains(fetched.count))
        #expect(fetched == (301 - fetched.count...300).map { "missed \($0)" })
        #expect(texts(vela, prefix: "seen").isEmpty)
        #expect(vela.hasMoreHistory)
        #expect(vela.historyGapFloor.map { Int64(($0.timeIntervalSince1970 * 1000).rounded()) } == seen.ms)
        #expect(vela.unfinishedCatchUpFloor == nil)
        // One page as it's joined and three before it: 200 lines.
        #expect(soju.requests.dropFirst(asked).filter { $0.contains(" #vela ") }.count == 4)

        // Scrolling up asks the server for the gap, page by page.
        for _ in 0..<3 {
            await session.loadOlderHistory(for: vela)
            try await waitUntil { !vela.isLoadingHistory }
        }
        #expect(vela.historyGapFloor == nil)
        #expect(texts(vela, prefix: "missed") == (1...300).map { "missed \($0)" })
        #expect(texts(vela, prefix: "seen") == ["seen 1", "seen 2"])
        #expect(wired.host.notable.isEmpty)
    }

    /// A catch-up the connection drops in the middle starts over next time
    /// from the same message, so the pages it never got aren't skipped.
    @Test func aCatchUpCutShortStartsOverFromTheSamePlace() async throws {
        let soju = FakeSoju(limit: 50)
        let wired = try await connect(soju)
        defer { wired.session.shutdown() }
        let session = wired.session
        let vela = try wired.channel("#vela")
        let seen = soju.say("ada", in: "#vela", "seen")
        try await waitUntil { texts(vela, prefix: "seen").count == 1 }

        try await wired.drop()
        for index in 1...120 { soju.say("ada", in: "#vela", "missed \(index)") }
        soju.holdPages()
        try await wired.reconnect()
        // The newest page arrived; the page before it never does.
        try await waitUntil { texts(vela, prefix: "missed").count == 50 && soju.heldPages.count == 1 }
        try await wired.drop()
        soju.forgetHeldPages()
        for index in 121...125 { soju.say("ada", in: "#vela", "missed \(index)") }
        try await wired.reconnect()

        let all = await arrives { texts(vela, prefix: "missed").count == 125 }
        #expect(all, "Only \(texts(vela, prefix: "missed").count) of 125 missed lines arrived")
        #expect(texts(vela, prefix: "missed") == (1...125).map { "missed \($0)" })
        #expect(soju.requests.contains("CHATHISTORY LATEST #vela timestamp=\(FakeSoju.stamp(seen.ms)) 50"))
        try await waitUntil { session.catchingUp.isEmpty }
        #expect(vela.unfinishedCatchUpFloor == nil)
        #expect(vela.historyGapFloor == nil)
    }

    /// A page the server can't send (FAIL): the conversation keeps what it
    /// has, and the rest waits for scrolling up, which asks again. Nothing
    /// is left loading.
    @Test func aPageThatFailsLeavesTheRestForScrollingUp() async throws {
        let soju = FakeSoju(limit: 50)
        let wired = try await connect(soju)
        defer { wired.session.shutdown() }
        let session = wired.session
        let vela = try wired.channel("#vela")
        soju.say("ada", in: "#vela", "seen")
        try await waitUntil { texts(vela, prefix: "seen").count == 1 }

        try await wired.drop()
        for index in 1...80 { soju.say("ada", in: "#vela", "missed \(index)") }
        soju.failPages()
        try await wired.reconnect()
        try await waitUntil { session.catchingUp.isEmpty && texts(vela, prefix: "missed").count == 50 }
        #expect(vela.historyGapFloor != nil)
        #expect(!vela.isLoadingHistory)

        // Scrolling up while it still fails stops loading, and tries again.
        await session.loadOlderHistory(for: vela)
        try await waitUntil { !vela.isLoadingHistory }
        #expect(vela.historyGapFloor != nil)
        soju.failPages(false)
        await session.loadOlderHistory(for: vela)
        try await waitUntil { !vela.isLoadingHistory && vela.historyGapFloor == nil }
        #expect(texts(vela, prefix: "missed") == (1...80).map { "missed \($0)" })
        #expect(texts(vela, prefix: "seen") == ["seen"])
    }

    // MARK: Many channels

    /// Busy channels catch up taking turns: each one's first page as it's
    /// joined, the pages before it two at a time, the channel on screen
    /// first, so they never fill the send queue ahead of what you type.
    @Test func manyChannelsTakeTurns() async throws {
        let channels = ["#a", "#b", "#c", "#d", "#e"]
        let soju = FakeSoju(channels: channels, limit: 50)
        let wired = try await connect(soju)
        defer { wired.session.shutdown() }
        let session = wired.session
        for channel in channels { soju.say("ada", in: channel, "seen") }
        try await waitUntil { channels.allSatisfy { (try? texts(wired.channel($0), prefix: "seen").count) == 1 } }
        wired.host.visible = try wired.channel("#e").id

        try await wired.drop()
        for index in 1...120 {
            for channel in channels { soju.say("ada", in: channel, "missed \(index)") }
        }
        soju.holdPages()
        try await wired.reconnect()
        // Every first page arrived, two pages before them are on their
        // way, and the rest wait their turn.
        try await waitUntil {
            channels.allSatisfy { (try? texts(wired.channel($0), prefix: "missed").count) == 50 }
                && soju.heldPages.count == 2 && session.catchUpQueue.count == 3
        }
        #expect(session.catchUpPagesSent == 2)
        let asked = soju.requests.count
        soju.releasePages()

        try await waitUntil { session.catchingUp.isEmpty }
        // The channel on screen took the next turn.
        let next = soju.requests.dropFirst(asked).first
        #expect(next?.hasPrefix("CHATHISTORY BEFORE #e ") == true)
        for channel in channels {
            #expect(try texts(wired.channel(channel), prefix: "missed") == (1...120).map { "missed \($0)" })
        }
        #expect(session.catchUpPagesSent == 0)
    }
}
