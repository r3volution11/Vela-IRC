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
        /// Which commands wait here unanswered (see `holdPages`), after
        /// letting this many through.
        var holds: (@Sendable ([String]) -> Bool)?
        var holdsAfter = 0
        var heldPages: [(MockTransport, String)] = []
        /// While set, BEFORE commands fail, in this form, for this target
        /// or every one (see `failPages`).
        var failsPages: FailForm?
        var failsPagesFor: String?
        /// While set, BEFORE commands get no answer at all.
        var ignoresPages = false
        /// TARGETS isn't supported (see `failTargets`).
        var failsTargets = false
        /// A page for this target (by this subcommand, or any) stops after
        /// this many lines, without its end, as when the connection drops
        /// in the middle.
        var cutsPage: (target: String, subcommand: String?, after: Int)?
        /// Greets with a console NOTICE before 001, as most servers do.
        var greetsWithNotice = false
        /// Sends ISUPPORT only with its first CHATHISTORY answer, so pages
        /// are sized before it.
        var sendsISupportLate = false
        var sentISupport = false
    }

    /// How a BEFORE command fails (see `failPages`).
    enum FailForm: Sendable {
        /// `FAIL CHATHISTORY MESSAGE_ERROR BEFORE <target> :…`
        case naming
        /// `FAIL CHATHISTORY MESSAGE_ERROR BEFORE :…` (Ergo)
        case withoutTarget
        /// `FAIL CHATHISTORY INVALID_PARAMS BEFORE timestamp=… :…` (the
        /// spec's, for a bad timestamp)
        case withTimestamp
        /// `FAIL CHATHISTORY INVALID_PARAMS :…`
        case bare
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

    /// You message `nick` from another device.
    @discardableResult
    func message(to nick: String, _ text: String) -> Message {
        store(nick: self.nick, conversation: nick, to: nick, text: text)
    }

    /// `nick` says each of `texts` in `channel` within one millisecond, as
    /// a server that keeps whole seconds stamps a burst.
    func burst(_ nick: String, in channel: String, _ texts: [String]) {
        box.state.withLock { state in
            let ms = Self.now(&state)
            for text in texts {
                state.nextID += 1
                state.messages.append(Message(ms: ms, msgid: "soju-\(state.nextID)", nick: nick, conversation: channel, to: channel, text: text))
            }
        }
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
    /// scrolling up) without answering, until `releasePages()`, after
    /// letting `skipping` through.
    func holdPages(skipping: Int = 0) {
        holdPages(skipping: skipping) { $0[1] == "BEFORE" }
    }

    /// Holds the CHATHISTORY commands `rule` picks (by their words).
    func holdPages(skipping: Int = 0, _ rule: @escaping @Sendable ([String]) -> Bool) {
        box.state.withLock { state in
            state.holds = rule
            state.holdsAfter = skipping
        }
    }

    /// Stops holding pages, forgetting the ones held (their connection
    /// is gone).
    func forgetHeldPages() {
        box.state.withLock { state in
            state.holds = nil
            state.heldPages = []
        }
    }

    /// Answers BEFORE commands with FAIL, as a server whose history store
    /// is having trouble does, until `failPages(nil)`.
    func failPages(_ form: FailForm? = .naming, for target: String? = nil) {
        box.state.withLock { state in
            state.failsPages = form
            state.failsPagesFor = target
        }
    }

    /// Leaves BEFORE commands unanswered, as a server that never answers.
    func ignorePages() {
        box.state.withLock { $0.ignoresPages = true }
    }

    /// The next page for `target` stops after `lines` lines, its end never
    /// sent: the test then drops the connection.
    func cutPage(for target: String, subcommand: String? = nil, after lines: Int) {
        box.state.withLock { $0.cutsPage = (target, subcommand, lines) }
    }

    /// Greets with `NOTICE * :*** Looking up your hostname...` before 001.
    func greetWithNotice() {
        box.state.withLock { $0.greetsWithNotice = true }
    }

    /// Sends ISUPPORT (with its CHATHISTORY limit) only with its first
    /// CHATHISTORY answer.
    func sendISupportLate() {
        box.state.withLock { $0.sendsISupportLate = true }
    }

    func releasePages() {
        let held = box.state.withLock { state -> [(MockTransport, String)] in
            state.holds = nil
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
            let (ms, notice, late) = box.state.withLock { state -> (Int64, Bool, Bool) in
                state.live = transport
                state.silent = false
                state.sentISupport = !state.sendsISupportLate
                return (now(&state), state.greetsWithNotice, state.sendsISupportLate)
            }
            var lines = notice ? ["@time=\(stamp(ms)) :soju.test NOTICE * :*** Looking up your hostname..."] : []
            lines.append(":soju.test 001 \(nick) :Welcome to soju")
            if !late { lines.append(isupport(nick: nick, limit: limit)) }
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
        guard words.count > 2 else { return [] }
        enum Answer { case held, ignored, fails(FailForm), failsTargets, cut(Int), answers }
        let (answer, isupportFirst) = box.state.withLock { state -> (Answer, [String]) in
            state.requests.append(line)
            let late = state.sentISupport ? [] : [isupport(nick: nick, limit: limit)]
            state.sentISupport = true
            if let holds = state.holds, holds(words) {
                if state.holdsAfter > 0 {
                    state.holdsAfter -= 1
                } else {
                    state.heldPages.append((transport, line))
                    return (.held, late)
                }
            }
            let isPage = words[1] == "BEFORE"
            if isPage, state.ignoresPages { return (.ignored, late) }
            if isPage, let form = state.failsPages, state.failsPagesFor.map({ $0 == words[2] }) ?? true { return (.fails(form), late) }
            if words[1] == "TARGETS", state.failsTargets { return (.failsTargets, late) }
            if let cut = state.cutsPage, words[2].lowercased() == cut.target.lowercased(), cut.subcommand.map({ $0 == words[1] }) ?? true {
                state.cutsPage = nil
                return (.cut(cut.after), late)
            }
            return (.answers, late)
        }
        switch answer {
        case .held, .ignored:
            return isupportFirst
        case .failsTargets:
            return isupportFirst + [":soju.test FAIL CHATHISTORY INVALID_PARAMS TARGETS :Unknown subcommand"]
        case .fails(let form):
            let fail = switch form {
            case .naming: ":soju.test FAIL CHATHISTORY MESSAGE_ERROR BEFORE \(words[2]) :Messages could not be retrieved"
            case .withoutTarget: ":soju.test FAIL CHATHISTORY MESSAGE_ERROR BEFORE :Messages could not be retrieved"
            case .withTimestamp: ":soju.test FAIL CHATHISTORY INVALID_PARAMS BEFORE \(words[3]) :Invalid timestamp"
            case .bare: ":soju.test FAIL CHATHISTORY INVALID_PARAMS :Insufficient parameters"
            }
            return isupportFirst + [fail]
        case .cut(let after):
            let lines = box.state.withLock { history(words, limit: limit, nick: nick, state: &$0) }
            // The start and the first lines, never the end.
            return isupportFirst + Array(lines.dropLast().prefix(after + 1))
        case .answers:
            return isupportFirst + box.state.withLock { history(words, limit: limit, nick: nick, state: &$0) }
        }
    }

    private static func isupport(nick: String, limit: Int) -> String {
        ":soju.test 005 \(nick) CHANTYPES=# PREFIX=(ov)@+ CASEMAPPING=rfc1459 CHATHISTORY=\(limit) NETWORK=Libera :are supported"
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
        // Quietly: a note in the console, no error.
        #expect(!wired.session.serverBuffer.lines.contains { $0.kind == .error && $0.text.hasPrefix("CHATHISTORY") })
        #expect(wired.session.serverBuffer.lines.contains { $0.text.hasPrefix("CHATHISTORY [INVALID_PARAMS]") })

        // And it isn't asked again.
        try await wired.drop()
        soju.say("ada", in: "#vela", "missed again")
        try await wired.reconnect()
        try await waitUntil { texts(vela, prefix: "missed again").count == 1 }
        #expect(soju.requests.filter { $0.hasPrefix("CHATHISTORY TARGETS") }.count == 1)
    }

    /// The server's greeting in its console (`NOTICE * :*** Looking up your
    /// hostname...`, before 001) isn't where to look for who messaged you:
    /// it's newer than everything missed.
    @Test func theConsolesGreetingDoesntHideWhoMessagedYou() async throws {
        let soju = FakeSoju(limit: 50)
        soju.greetWithNotice()
        let wired = try await connect(soju)
        defer { wired.session.shutdown() }
        let session = wired.session
        let vela = try wired.channel("#vela")
        soju.say("ada", in: "#vela", "seen")
        try await waitUntil { texts(vela, prefix: "seen").count == 1 }

        try await wired.drop()
        soju.message(from: "erin", "hey, are you around?")
        try await wired.reconnect()
        let opened = await arrives { session.buffer(named: "erin")?.lines.count == 1 }
        #expect(opened, "erin's message never arrived")
    }

    /// A conversation TARGETS opens with your own message (sent from
    /// another device while this one was away) is read up to it: their
    /// answer counts as unread.
    @Test func theirAnswerToYourMessageFromElsewhereIsUnread() async throws {
        let soju = FakeSoju(limit: 50)
        let wired = try await connect(soju)
        defer { wired.session.shutdown() }
        let session = wired.session
        let vela = try wired.channel("#vela")
        soju.say("ada", in: "#vela", "seen")
        try await waitUntil { texts(vela, prefix: "seen").count == 1 }

        try await wired.drop()
        soju.message(to: "alice", "are you coming tonight?")
        soju.message(from: "alice", "yes!")
        try await wired.reconnect()
        try await waitUntil { session.buffer(named: "alice")?.lines.count == 2 }
        let alice = try #require(session.buffer(named: "alice"))
        #expect(alice.lines.map(\.text) == ["are you coming tonight?", "yes!"])
        #expect(alice.unreadCount == 1)
        #expect(wired.host.notable.isEmpty)
    }

    /// A conversation TARGETS opened, read and closed stays closed when the
    /// connection drops again before the others TARGETS found arrive, and
    /// TARGETS lists it again: it had nothing newer.
    @Test func aConversationYouClosedStaysClosed() async throws {
        let soju = FakeSoju(limit: 50)
        let wired = try await connect(soju)
        defer { wired.session.shutdown() }
        let session = wired.session
        let vela = try wired.channel("#vela")
        soju.say("ada", in: "#vela", "seen")
        try await waitUntil { texts(vela, prefix: "seen").count == 1 }

        try await wired.drop()
        soju.message(from: "alice", "hi from alice")
        soju.message(from: "bob", "hi from bob")
        soju.message(from: "carol", "hi from carol")
        // carol's page never comes this time.
        soju.holdPages { $0[1] == "LATEST" && $0[2] == "carol" }
        try await wired.reconnect()
        try await waitUntil { session.buffer(named: "alice") != nil && session.buffer(named: "bob") != nil && soju.heldPages.count == 1 }
        let alice = try wired.channel("alice")
        session.markRead(alice)
        session.close(alice)

        try await wired.drop()
        soju.forgetHeldPages()
        try await wired.reconnect()
        try await waitUntil { session.buffer(named: "carol")?.lines.count == 1 && session.missedConversations == nil }
        #expect(session.buffer(named: "alice") == nil)

        // Something new from her opens it again.
        try await wired.drop()
        soju.message(from: "alice", "still there?")
        try await wired.reconnect()
        try await waitUntil { session.buffer(named: "alice") != nil }
        #expect(try texts(wired.channel("alice"), prefix: "still there?").count == 1)
    }

    /// The connection drops in the middle of the first page of a
    /// conversation TARGETS found: next time it catches up from where it
    /// started, not from the few lines that arrived.
    @Test func aFirstPageCutShortKeepsWhereItStarted() async throws {
        let soju = FakeSoju(limit: 50)
        let wired = try await connect(soju)
        defer { wired.session.shutdown() }
        let session = wired.session
        let vela = try wired.channel("#vela")
        soju.say("ada", in: "#vela", "seen")
        try await waitUntil { texts(vela, prefix: "seen").count == 1 }

        try await wired.drop()
        for index in 1...80 { soju.message(from: "erin", "missed \(index)") }
        soju.cutPage(for: "erin", after: 10)
        try await wired.reconnect()
        try await waitUntil { session.buffer(named: "erin")?.lines.count == 10 }
        try await wired.drop()
        try await wired.reconnect()
        let erin = try wired.channel("erin")
        let all = await arrives { texts(erin, prefix: "missed").count == 80 }
        #expect(all, "Only \(texts(erin, prefix: "missed").count) of 80 arrived")
        #expect(texts(erin, prefix: "missed") == (1...80).map { "missed \($0)" })
    }

    /// Pages sized before the server says its limit (a private conversation
    /// asks as soon as Vela's welcomed) come back at that limit: they count
    /// as full, so the catch-up goes on rather than stopping with a hole.
    @Test func pagesSizedBeforeTheServersLimitStillPage() async throws {
        let soju = FakeSoju(limit: 50)
        soju.sendISupportLate()
        let database = try VelaDatabase.inMemory()
        let config = Self.config
        let session = NetworkSession(config: config, database: database, transportFactory: soju.factory.makeTransport)
        let host = FakeHost()
        host.factory = soju.factory
        host.behavior.autoReconnect = false
        session.host = host
        defer { session.shutdown() }
        // erin's conversation is open, as a relaunch with history saved
        // restores it, and her last message is saved.
        let seen = soju.message(from: "erin", "seen")
        try await database.append([MessageRecord(
            networkID: config.id, bufferName: "erin", msgid: seen.msgid,
            time: Date(timeIntervalSince1970: Double(seen.ms) / 1000), kind: "message", nick: "erin", text: "seen"
        )])
        let erin = session.ensureBuffer(name: "erin", kind: .query)
        for index in 1...80 { soju.message(from: "erin", "missed \(index)") }
        session.connect()
        let all = await arrives { texts(erin, prefix: "missed").count == 80 }
        #expect(all, "Only \(texts(erin, prefix: "missed").count) of 80 arrived")
        try await waitUntil { session.catchingUp.isEmpty }
        #expect(erin.historyGapFloor == nil)
    }

    /// A burst stamped within one millisecond (servers that keep whole
    /// seconds), split across two pages, shows in the order it was said.
    @Test func aBurstSplitAcrossPagesKeepsItsOrder() async throws {
        let soju = FakeSoju(limit: 50)
        let wired = try await connect(soju)
        defer { wired.session.shutdown() }
        let vela = try wired.channel("#vela")
        soju.say("ada", in: "#vela", "seen")
        try await waitUntil { texts(vela, prefix: "seen").count == 1 }

        try await wired.drop()
        soju.burst("ada", in: "#vela", (1...5).map { "burst \($0)" })
        for index in 1...47 { soju.say("ada", in: "#vela", "after \(index)") }
        try await wired.reconnect()
        let all = await arrives { texts(vela, prefix: "burst").count == 5 && wired.session.catchingUp.isEmpty }
        #expect(all)
        #expect(texts(vela, prefix: "burst") == (1...5).map { "burst \($0)" })
        #expect(texts(vela, prefix: "after") == (1...47).map { "after \($0)" })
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
        #expect(session.catchingUp["erin"] == nil)
        // (#vela's own catch-up may still be on its way.)
        try await waitUntil { session.catchingUp.isEmpty }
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

        try await waitUntil { session.catchingUp.isEmpty && vela.historyGapFloor != nil }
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

    /// Scrolling up while a catch-up is still bringing pages: once the
    /// catch-up stops at its limit and leaves a gap, what that scroll asked
    /// for would land above the gap, so it's dropped, and the gap still
    /// fills from the oldest line the catch-up brought. Nothing between is
    /// skipped.
    @Test func scrollingUpDuringACatchUpDoesntSkipItsGap() async throws {
        let soju = FakeSoju(limit: 50)
        // Older than Vela has: the first connection brings the newest 50.
        for index in 1...60 { soju.say("ada", in: "#vela", "ancient \(index)") }
        let wired = try await connect(soju, scrollback: 200)
        defer { wired.session.shutdown() }
        let session = wired.session
        let vela = try wired.channel("#vela")
        try await waitUntil { texts(vela, prefix: "ancient").count == 50 }
        soju.say("ada", in: "#vela", "seen")
        try await waitUntil { texts(vela, prefix: "seen").count == 1 }

        try await wired.drop()
        for index in 1...300 { soju.say("ada", in: "#vela", "missed \(index)") }
        // The catch-up's last page waits, and the scroll's after it.
        soju.holdPages(skipping: 2)
        try await wired.reconnect()
        try await waitUntil { soju.heldPages.count == 1 }
        await session.loadOlderHistory(for: vela)
        try await waitUntil { soju.heldPages.count == 2 }
        soju.releasePages()
        try await waitUntil { session.catchingUp.isEmpty && !vela.isLoadingHistory && session.historyRequests.isEmpty }
        #expect(vela.historyGapFloor != nil)
        #expect(texts(vela, prefix: "ancient").isEmpty)

        for _ in 0..<10 where vela.hasMoreHistory {
            await session.loadOlderHistory(for: vela)
            try await waitUntil { !vela.isLoadingHistory }
        }
        #expect(texts(vela, prefix: "missed") == (1...300).map { "missed \($0)" })
        #expect(texts(vela, prefix: "seen") == ["seen"])
        #expect(texts(vela, prefix: "ancient") == (1...60).map { "ancient \($0)" })
    }

    /// A catch-up the connection drops in the middle (a page that never
    /// comes, or one cut off partway) picks up next time: what came since
    /// the newest line it had, then on from the oldest whole page it
    /// brought, down to where it started. Nothing's skipped, and the newest
    /// pages aren't fetched again.
    @Test(arguments: [false, true])
    func aCatchUpCutShortPicksUpWhereItStopped(pageCutPartway: Bool) async throws {
        let soju = FakeSoju(limit: 50)
        let wired = try await connect(soju)
        defer { wired.session.shutdown() }
        let session = wired.session
        let vela = try wired.channel("#vela")
        let seen = soju.say("ada", in: "#vela", "seen")
        try await waitUntil { texts(vela, prefix: "seen").count == 1 }

        try await wired.drop()
        var newest = seen
        for index in 1...120 { newest = soju.say("ada", in: "#vela", "missed \(index)") }
        if pageCutPartway {
            // The page before the newest brings its oldest 10 lines, then
            // the connection drops.
            soju.cutPage(for: "#vela", subcommand: "BEFORE", after: 10)
            try await wired.reconnect()
            try await waitUntil { texts(vela, prefix: "missed").count == 60 }
        } else {
            soju.holdPages()
            try await wired.reconnect()
            // The newest page arrived; the page before it never does.
            try await waitUntil { texts(vela, prefix: "missed").count == 50 && soju.heldPages.count == 1 }
        }
        try await wired.drop()
        soju.forgetHeldPages()
        for index in 121...125 { soju.say("ada", in: "#vela", "missed \(index)") }
        let asked = soju.requests.count
        try await wired.reconnect()

        let all = await arrives { texts(vela, prefix: "missed").count == 125 }
        #expect(all, "Only \(texts(vela, prefix: "missed").count) of 125 missed lines arrived")
        #expect(texts(vela, prefix: "missed") == (1...125).map { "missed \($0)" })
        let again = Array(soju.requests.dropFirst(asked)).filter { $0.contains(" #vela ") }
        #expect(again.first == "CHATHISTORY LATEST #vela timestamp=\(FakeSoju.stamp(newest.ms)) 50")
        #expect(!again.contains("CHATHISTORY LATEST #vela timestamp=\(FakeSoju.stamp(seen.ms)) 50"))
        try await waitUntil { session.catchingUp.isEmpty }
        #expect(vela.unfinishedCatchUpFloor == nil)
        #expect(vela.historyGapFloor == nil)
    }

    /// A page the server can't send (FAIL), in each form servers use, with
    /// or without the target: the conversation keeps what it has, quietly
    /// (a note in the console, not an error in the conversation), and the
    /// rest waits for scrolling up. A gap the server can't send either
    /// waits for the next connection rather than failing at every scroll.
    @Test(arguments: [FakeSoju.FailForm.naming, .withoutTarget, .withTimestamp, .bare])
    func aPageThatFailsLeavesTheRestForScrollingUp(form: FakeSoju.FailForm) async throws {
        let soju = FakeSoju(limit: 50)
        let wired = try await connect(soju)
        defer { wired.session.shutdown() }
        let session = wired.session
        let vela = try wired.channel("#vela")
        soju.say("ada", in: "#vela", "seen")
        try await waitUntil { texts(vela, prefix: "seen").count == 1 }

        try await wired.drop()
        for index in 1...80 { soju.say("ada", in: "#vela", "missed \(index)") }
        soju.failPages(form)
        try await wired.reconnect()
        try await waitUntil { session.catchingUp.isEmpty && texts(vela, prefix: "missed").count == 50 && session.historyRequests.isEmpty }
        #expect(vela.historyGapFloor != nil)
        #expect(!vela.isLoadingHistory)
        #expect(session.catchUpPagesSent == 0)
        let errors = { (session.serverBuffer.lines + vela.lines).filter { $0.kind == .error && $0.text.hasPrefix("CHATHISTORY") }.count }
        #expect(session.serverBuffer.lines.contains { $0.kind != .error && $0.text.hasPrefix("CHATHISTORY") })
        #expect(errors() == 0)

        // Scrolling up while it still fails stops loading, says so once,
        // and doesn't ask again on this connection.
        await session.loadOlderHistory(for: vela)
        try await waitUntil { !vela.isLoadingHistory && session.historyRequests.isEmpty }
        #expect(vela.historyGapFloor != nil)
        #expect(errors() == 1)
        let asked = soju.requests.count
        soju.failPages(nil)
        await session.loadOlderHistory(for: vela)
        #expect(soju.requests.count == asked)
        #expect(!vela.isLoadingHistory)

        // Next connection, it asks again.
        try await wired.drop()
        let rejoined = soju.requests.count
        try await wired.reconnect()
        // (Its catch-up finds nothing new.)
        try await waitUntil { session.catchingUp.isEmpty && soju.requests.dropFirst(rejoined).contains { $0.contains(" #vela ") } }
        for _ in 0..<3 where vela.historyGapFloor != nil {
            await session.loadOlderHistory(for: vela)
            try await waitUntil { !vela.isLoadingHistory }
        }
        #expect(vela.historyGapFloor == nil)
        #expect(texts(vela, prefix: "missed") == (1...80).map { "missed \($0)" })
        #expect(texts(vela, prefix: "seen") == ["seen"])
    }

    /// A page that gets no answer at all gives up after a while, so
    /// nothing waits for it forever: the catch-up keeps what it has, and
    /// the next request is matched to its own answer.
    @Test func aPageWithNoAnswerGivesUp() async throws {
        let soju = FakeSoju(limit: 50)
        let wired = try await connect(soju)
        defer { wired.session.shutdown() }
        let session = wired.session
        session.historyAnswerTimeout = .milliseconds(300)
        let vela = try wired.channel("#vela")
        soju.say("ada", in: "#vela", "seen")
        try await waitUntil { texts(vela, prefix: "seen").count == 1 }

        try await wired.drop()
        for index in 1...80 { soju.say("ada", in: "#vela", "missed \(index)") }
        soju.ignorePages()
        try await wired.reconnect()
        try await waitUntil { session.catchingUp.isEmpty && session.historyRequests.isEmpty && vela.historyGapFloor != nil }
        #expect(texts(vela, prefix: "missed").count == 50)
        #expect(session.catchUpPagesSent == 0)
    }

    /// Answers are matched to what was asked even when one gets a FAIL
    /// that doesn't say which: scrolling up after it isn't taken for the
    /// failed page (its spinner never sticks), and channels' catch-ups go
    /// on taking turns.
    @Test func aFailWithoutATargetKeepsAnswersMatched() async throws {
        let channels = ["#a", "#b", "#c"]
        let soju = FakeSoju(channels: channels, limit: 50)
        let wired = try await connect(soju)
        defer { wired.session.shutdown() }
        let session = wired.session
        for channel in channels { soju.say("ada", in: channel, "seen") }
        try await waitUntil { channels.allSatisfy { (try? texts(wired.channel($0), prefix: "seen").count) == 1 } }

        try await wired.drop()
        for index in 1...120 {
            for channel in channels { soju.say("ada", in: channel, "missed \(index)") }
        }
        // #a's second page fails without naming it; the rest answer.
        soju.failPages(.withoutTarget, for: "#a")
        try await wired.reconnect()
        try await waitUntil { session.catchingUp.isEmpty && (try? wired.channel("#a").historyGapFloor) != nil }
        soju.failPages(nil)
        for channel in ["#b", "#c"] {
            #expect(try texts(wired.channel(channel), prefix: "missed") == (1...120).map { "missed \($0)" })
        }
        let a = try wired.channel("#a")
        #expect(a.historyGapFloor != nil)
        for _ in 0..<3 where a.historyGapFloor != nil {
            await session.loadOlderHistory(for: a)
            try await waitUntil { !a.isLoadingHistory }
        }
        #expect(texts(a, prefix: "missed") == (1...120).map { "missed \($0)" })
        #expect(session.catchUpPagesSent == 0)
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
