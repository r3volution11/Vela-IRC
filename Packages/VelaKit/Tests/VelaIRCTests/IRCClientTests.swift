// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Synchronization
import Testing
@testable import VelaIRC

// MARK: - Helpers

/// Collects client events so tests can wait for them in order.
final class EventRecorder: Sendable {
    private let storage = Mutex<(events: [IRCClientEvent], cursor: Int)>(([], 0))

    init(_ stream: AsyncStream<IRCClientEvent>) {
        Task { [self] in
            for await event in stream {
                storage.withLock { $0.events.append(event) }
            }
        }
    }

    var all: [IRCClientEvent] { storage.withLock { $0.events } }

    /// Waits for the next event (after the previously matched one) for which
    /// `match` returns non-nil. The limit guards against an event that never
    /// comes, not a slow one: it returns as soon as the event is there, and
    /// CI's 3-core iOS runner, busy with every other suite, has taken more
    /// than 5 seconds to deliver one an 80 ms timer sends.
    func next<T: Sendable>(timeout: Duration = .seconds(30), _ match: (IRCClientEvent) -> T?) async -> T? {
        let deadline = ContinuousClock.now + timeout
        while ContinuousClock.now < deadline {
            let found: T? = storage.withLock { state in
                var index = state.cursor
                while index < state.events.count {
                    if let value = match(state.events[index]) {
                        state.cursor = index + 1
                        return value
                    }
                    index += 1
                }
                return nil
            }
            if let found { return found }
            try? await Task.sleep(for: .milliseconds(2))
        }
        return nil
    }

    /// All `.message` events received so far.
    var messages: [(IRCMessage, IRCBatch?)] {
        all.compactMap { if case .message(let message, let batch) = $0 { (message, batch) } else { nil } }
    }
}

/// A server that refuses the login by hanging up while NICK is being sent:
/// that send fails first, and the server's ERROR is read after it.
private final class HangsUpMidSend: IRCTransport {
    private let stream: AsyncThrowingStream<String, Error>
    private let server: AsyncThrowingStream<String, Error>.Continuation
    private let refused: AsyncStream<Void>
    private let refuse: AsyncStream<Void>.Continuation

    init() {
        (stream, server) = AsyncThrowingStream.makeStream()
        (refused, refuse) = AsyncStream.makeStream()
    }

    func open() async throws -> AsyncThrowingStream<String, Error> { stream }

    func send(_ line: String) async throws {
        switch line {
        case "CAP LS 302": server.yield(":irc.test CAP * LS :sasl")
        case "CAP REQ sasl": server.yield(":irc.test CAP * ACK sasl")
        case "AUTHENTICATE PLAIN": server.yield("AUTHENTICATE +")
        case let line where line.hasPrefix("AUTHENTICATE "): refuse.finish()
        case let line where line.hasPrefix("NICK "):
            for await _ in refused {}
            Task { [server] in
                try? await Task.sleep(for: .milliseconds(100))
                server.yield("ERROR :Closing Link: SASL authentication failed")
                server.finish()
            }
            throw IRCTransportError.notConnected
        default: throw IRCTransportError.notConnected
        }
    }

    func close() async { server.finish() }
}

private struct Harness {
    let client: IRCClient
    let mock: MockTransport
    let events: EventRecorder

    init(_ config: IRCClientConfig) {
        let mock = MockTransport()
        self.mock = mock
        client = IRCClient(config: config) { _ in mock }
        events = EventRecorder(client.events)
    }

    /// Expects the next sent lines to be exactly `lines`.
    func expectSent(_ lines: String..., sourceLocation: SourceLocation = #_sourceLocation) async {
        for line in lines {
            let sent = await mock.nextSentLine()
            #expect(sent == line, sourceLocation: sourceLocation)
        }
    }

    /// Connects and completes registration without any capabilities.
    func connectAndRegister(nick: String = "vela", caps: String = "") async {
        await client.connect()
        await expectSent("CAP LS 302", "NICK \(nick)", "USER \(nick) 0 * \(nick)")
        mock.receive(":irc.test CAP * LS :\(caps)")
        if !caps.isEmpty, let request = await mock.nextSentLine(where: { $0.hasPrefix("CAP REQ") }) {
            let list = request.dropFirst("CAP REQ ".count).drop(while: { $0 == ":" })
            mock.receive(":irc.test CAP \(nick) ACK :\(list)")
        }
        _ = await mock.nextSentLine(where: { $0 == "CAP END" })
        mock.receive(":irc.test 001 \(nick) :Welcome to the test network")
        _ = await events.next { if case .registered = $0 { true } else { nil } }
    }
}

/// Polls `condition` until it holds or `timeout` elapses.
/// Polls until `condition` holds. Generous for the same reason as
/// `EventRecorder.next`: it returns as soon as the condition holds.
private func eventually(timeout: Duration = .seconds(20), _ condition: () -> Bool) async -> Bool {
    let deadline = ContinuousClock.now + timeout
    while ContinuousClock.now < deadline {
        if condition() { return true }
        try? await Task.sleep(for: .milliseconds(2))
    }
    return condition()
}

private func config(
    nick: String = "vela",
    useTLS: Bool = true,
    sasl: SASLMechanism? = nil,
    saslRequired: Bool = false,
    alternateNicks: [String] = [],
    bouncerNetworkID: String? = nil,
    serverPassword: String? = nil,
    pingInterval: Duration = .seconds(60),
    pingTimeout: Duration = .seconds(60),
    connectTimeout: Duration = .seconds(10),
    nickAnswerTimeout: Duration = .seconds(600),
    floodPolicy: IRCFloodPolicy = .disabled
) -> IRCClientConfig {
    IRCClientConfig(
        host: "irc.test",
        port: useTLS ? 6697 : 6667,
        useTLS: useTLS,
        nick: nick,
        alternateNicks: alternateNicks,
        serverPassword: serverPassword,
        sasl: sasl,
        saslRequired: saslRequired,
        bouncerNetworkID: bouncerNetworkID,
        versionReply: "Vela test",
        pingInterval: pingInterval,
        pingTimeout: pingTimeout,
        connectTimeout: connectTimeout,
        nickAnswerTimeout: nickAnswerTimeout,
        floodPolicy: floodPolicy
    )
}

// MARK: - Registration

@Suite(.timeLimit(.minutes(1))) struct IRCClientRegistrationTests {
    @Test func registrationWithSASLSuccess() async throws {
        let harness = Harness(config(sasl: .plain(account: "vela", password: "hunter2")))
        let (client, mock, events) = (harness.client, harness.mock, harness.events)

        await client.connect()
        #expect(await client.state == .registering)
        await harness.expectSent("CAP LS 302", "NICK vela", "USER vela 0 * vela")

        mock.receive(":irc.test CAP * LS * :multi-prefix sasl=PLAIN,EXTERNAL server-time unknown-cap")
        mock.receive(":irc.test CAP * LS :message-tags batch")
        await harness.expectSent("CAP REQ :batch message-tags multi-prefix sasl server-time")

        mock.receive(":irc.test CAP vela ACK :batch message-tags multi-prefix sasl server-time")
        await harness.expectSent("AUTHENTICATE PLAIN")
        mock.receive("AUTHENTICATE +")
        let payload = Data("vela\0vela\0hunter2".utf8).base64EncodedString()
        await harness.expectSent("AUTHENTICATE \(payload)")

        mock.receive(":irc.test 900 vela vela!vela@host vela :You are now logged in as vela")
        mock.receive(":irc.test 903 vela :SASL authentication successful")
        await harness.expectSent("CAP END")

        mock.receive(":irc.test 001 vela :Welcome")
        mock.receive(":irc.test 005 vela CASEMAPPING=ascii PREFIX=(ov)@+ NETWORK=Test :are supported by this server")

        let sasl = await events.next { event -> (Bool, String?)? in
            if case .saslFinished(let success, let account, _) = event { (success, account) } else { nil }
        }
        #expect(sasl?.0 == true)
        #expect(sasl?.1 == "vela")
        #expect(await events.next { if case .registered(let nick, _) = $0 { nick } else { nil } } == "vela")
        let isupport = await events.next { if case .isupportChanged(let isupport) = $0 { isupport } else { nil } }
        #expect(isupport?.network == "Test")
        #expect(isupport?.caseMapping == .ascii)

        #expect(await client.state == .connected)
        #expect(await client.account == "vela")
        #expect(await client.enabledCapabilities == ["batch", "message-tags", "multi-prefix", "sasl", "server-time"])
        #expect(await client.isupport.network == "Test")

        // The credential payload is redacted in `.sent` events.
        let sentAuth = events.all.compactMap { event -> IRCMessage? in
            if case .sent(let message) = event, message.command == "AUTHENTICATE" { message } else { nil }
        }
        #expect(sentAuth.map { $0.params[0] } == ["PLAIN", "********"])
        // CAP and AUTHENTICATE are consumed; numerics are emitted.
        let commands = events.messages.map(\.0.command)
        #expect(!commands.contains("CAP"))
        #expect(!commands.contains("AUTHENTICATE"))
        #expect(commands.contains("900"))
        #expect(commands.contains("001"))

        let states = events.all.compactMap { if case .stateChanged(let state) = $0 { state } else { nil } }
        #expect(states == [.connecting, .registering, .connected])
    }

    @Test func registrationWithSASLFailureContinues() async {
        let harness = Harness(config(sasl: .plain(account: "vela", password: "wrong")))
        let (client, mock, events) = (harness.client, harness.mock, harness.events)

        await client.connect()
        await harness.expectSent("CAP LS 302", "NICK vela", "USER vela 0 * vela")
        mock.receive(":irc.test CAP * LS :sasl")
        await harness.expectSent("CAP REQ sasl")
        mock.receive(":irc.test CAP * ACK sasl")
        await harness.expectSent("AUTHENTICATE PLAIN")
        mock.receive("AUTHENTICATE +")
        _ = await mock.nextSentLine()
        mock.receive(":irc.test 904 vela :SASL authentication failed")
        await harness.expectSent("CAP END")

        let result = await events.next { event -> (Bool, String?, String)? in
            if case .saslFinished(let success, let account, let message) = event { (success, account, message) } else { nil }
        }
        #expect(result?.0 == false)
        #expect(result?.1 == nil)
        #expect(result?.2 == "SASL authentication failed")

        mock.receive(":irc.test 001 vela :Welcome")
        #expect(await events.next { if case .registered(let nick, _) = $0 { nick } else { nil } } == "vela")
        #expect(await client.account == nil)
    }

    @Test func requiredSASLFailureDisconnects() async {
        let harness = Harness(config(sasl: .external, saslRequired: true))
        let (client, mock, events) = (harness.client, harness.mock, harness.events)

        await client.connect()
        await harness.expectSent("CAP LS 302", "NICK vela", "USER vela 0 * vela")
        mock.receive(":irc.test CAP * LS :sasl=PLAIN")  // EXTERNAL not offered
        await harness.expectSent("CAP REQ sasl")
        mock.receive(":irc.test CAP * ACK sasl")

        let reason = await events.next { if case .disconnected(let reason) = $0 { reason } else { nil } }
        #expect(reason?.contains("SASL") == true)
        #expect(await client.state == .disconnected)
        #expect(await eventually { mock.isClosed })
        #expect(!mock.sentLines.contains("CAP END"))
    }

    /// Some networks close the connection on a wrong password rather than
    /// answering 904: that's a failed login too, before the disconnect.
    @Test func aConnectionClosedWhileLoggingInIsAFailedLogin() async {
        let harness = Harness(config(sasl: .plain(account: "vela", password: "wrong")))
        let (client, mock, events) = (harness.client, harness.mock, harness.events)

        await client.connect()
        await harness.expectSent("CAP LS 302", "NICK vela", "USER vela 0 * vela")
        mock.receive(":irc.test CAP * LS :sasl")
        await harness.expectSent("CAP REQ sasl")
        mock.receive(":irc.test CAP * ACK sasl")
        await harness.expectSent("AUTHENTICATE PLAIN")
        mock.receive("AUTHENTICATE +")
        _ = await mock.nextSentLine()
        mock.receive("ERROR :Closing Link: SASL authentication failed")
        mock.finish()

        let result = await events.next { event -> (Bool, String)? in
            if case .saslFinished(let success, _, let message) = event { (success, message) } else { nil }
        }
        #expect(result?.0 == false)
        #expect(result?.1 == "Closing Link: SASL authentication failed")
        let reason = await events.next { if case .disconnected(let reason) = $0 { reason } else { nil } }
        #expect(reason == "Closing Link: SASL authentication failed", "after the failed login")
        let finished = events.all.filter { if case .saslFinished = $0 { true } else { false } }
        #expect(finished.count == 1)
    }

    /// The server hangs up on a wrong password while Vela is still sending
    /// (the login starts before the first lines are all out): the send fails
    /// before the server's ERROR is read, and it's a failed login all the
    /// same, not a dropped connection to try again.
    @Test func aSendThatFailsAsTheServerHangsUpIsStillAFailedLogin() async {
        let transport = HangsUpMidSend()
        let client = IRCClient(config: config(sasl: .plain(account: "vela", password: "wrong"))) { _ in transport }
        let events = EventRecorder(client.events)
        await client.connect()
        let reason = await events.next { if case .disconnected(let reason) = $0 { reason } else { nil } }
        #expect(reason == "Closing Link: SASL authentication failed")
        let failed = events.all.filter { if case .saslFinished(success: false, _, _) = $0 { true } else { false } }
        #expect(failed.count == 1)
    }

    /// A connection lost while logging in (an error, not the server
    /// ending it) says nothing about the login: no failed login, so Vela
    /// reconnects as after any drop.
    @Test func aConnectionLostWhileLoggingInIsNoFailedLogin() async {
        let harness = Harness(config(sasl: .plain(account: "vela", password: "pw"), saslRequired: true))
        let (client, mock, events) = (harness.client, harness.mock, harness.events)

        await client.connect()
        await harness.expectSent("CAP LS 302", "NICK vela", "USER vela 0 * vela")
        mock.receive(":irc.test CAP * LS :sasl")
        await harness.expectSent("CAP REQ sasl")
        mock.receive(":irc.test CAP * ACK sasl")
        await harness.expectSent("AUTHENTICATE PLAIN")
        mock.finish(throwing: IRCTransportError.connectionFailed("The network connection was lost."))

        let reason = await events.next { if case .disconnected(let reason) = $0 { reason } else { nil } }
        #expect(reason == "The network connection was lost.")
        #expect(!events.all.contains { if case .saslFinished = $0 { true } else { false } })
    }

    /// A server that registers without CAP (so without SASL) is as far as
    /// a required login goes: it stops at the welcome, before anything is
    /// joined.
    @Test func aRequiredLoginStopsAServerThatRegistersWithoutCAP() async {
        let harness = Harness(config(sasl: .plain(account: "a", password: "b"), saslRequired: true))
        let (client, mock, events) = (harness.client, harness.mock, harness.events)
        await client.connect()
        await harness.expectSent("CAP LS 302", "NICK vela", "USER vela 0 * vela")
        mock.receive(":old.server 421 * CAP :Unknown command")
        mock.receive(":old.server 001 vela :Welcome")
        let result = await events.next { event -> (Bool, String)? in
            if case .saslFinished(let success, _, let message) = event { (success, message) } else { nil }
        }
        #expect(result?.0 == false)
        #expect(result?.1 == "The server does not support SASL")
        let reason = await events.next { if case .disconnected(let reason) = $0 { reason } else { nil } }
        #expect(reason?.contains("SASL") == true)
        #expect(!events.all.contains { if case .registered = $0 { true } else { false } })
        #expect(await client.state == .disconnected)
    }

    /// Quitting while logging in isn't a failed login.
    @Test func quittingWhileLoggingInSaysNothingOfTheLogin() async {
        let harness = Harness(config(sasl: .plain(account: "vela", password: "pw")))
        let (client, mock, events) = (harness.client, harness.mock, harness.events)

        await client.connect()
        await harness.expectSent("CAP LS 302", "NICK vela", "USER vela 0 * vela")
        mock.receive(":irc.test CAP * LS :sasl")
        await harness.expectSent("CAP REQ sasl")
        mock.receive(":irc.test CAP * ACK sasl")
        await harness.expectSent("AUTHENTICATE PLAIN")
        await client.disconnect(reason: "Bye")
        _ = await events.next { if case .disconnected = $0 { true } else { nil } }
        #expect(!events.all.contains { if case .saslFinished = $0 { true } else { false } })
    }

    @Test func saslUnavailableIsReported() async {
        let harness = Harness(config(sasl: .plain(account: "a", password: "b")))
        await harness.client.connect()
        await harness.expectSent("CAP LS 302", "NICK vela", "USER vela 0 * vela")
        harness.mock.receive(":irc.test CAP * LS :batch")
        await harness.expectSent("CAP REQ batch")
        harness.mock.receive(":irc.test CAP * ACK batch")
        await harness.expectSent("CAP END")
        let success = await harness.events.next { if case .saslFinished(let success, _, _) = $0 { success } else { nil } }
        #expect(success == false)
    }

    @Test func serverPasswordIsSentAndRedacted() async {
        let harness = Harness(config(serverPassword: "letmein"))
        await harness.client.connect()
        await harness.expectSent("CAP LS 302", "PASS letmein", "NICK vela", "USER vela 0 * vela")
        let pass = await harness.events.next { event -> IRCMessage? in
            if case .sent(let message) = event, message.command == "PASS" { message } else { nil }
        }
        #expect(pass?.params == ["********"])
    }

    @Test func serverWithoutCAPStillRegisters() async {
        let harness = Harness(config(sasl: .plain(account: "a", password: "b")))
        await harness.client.connect()
        await harness.expectSent("CAP LS 302", "NICK vela", "USER vela 0 * vela")
        harness.mock.receive(":old.server 421 * CAP :Unknown command")
        harness.mock.receive(":old.server 001 vela :Welcome")
        #expect(await harness.events.next { if case .registered(let nick, _) = $0 { nick } else { nil } } == "vela")
        #expect(await harness.client.state == .connected)
        #expect(!harness.mock.sentLines.contains("CAP END"))
    }

    /// `.registered` says when the client read the welcome: the session
    /// dates playback against it, and may handle the event much later.
    @Test func registeredSaysWhenTheWelcomeWasRead() async {
        let harness = Harness(config())
        await harness.client.connect()
        await harness.expectSent("CAP LS 302", "NICK vela", "USER vela 0 * vela")
        harness.mock.receive(":irc.test CAP * LS :")
        await harness.expectSent("CAP END")
        let before = Date()
        harness.mock.receive(":irc.test 001 vela :Welcome")
        let at = await harness.events.next { if case .registered(_, let at) = $0 { at } else { nil } }
        let after = Date()
        #expect(at.map { (before...after).contains($0) } == true)
    }

    /// The nick, then the backups in order; then it asks, the connection
    /// open and registration waiting, rather than making one up.
    @Test func nickInUseTriesTheBackupsThenAsks() async {
        let harness = Harness(config(alternateNicks: ["vela2", "vela3"]))
        let (client, mock, events) = (harness.client, harness.mock, harness.events)
        await client.connect()
        await harness.expectSent("CAP LS 302", "NICK vela", "USER vela 0 * vela")

        mock.receive(":irc.test 433 * vela :Nickname is already in use")
        await harness.expectSent("NICK vela2")
        mock.receive(":irc.test 433 * vela2 :Nickname is already in use")
        await harness.expectSent("NICK vela3")
        // A stale reply about a nick we no longer use is ignored.
        mock.receive(":irc.test 433 * vela2 :Nickname is already in use")
        mock.receive(":irc.test 433 * vela3 :Nickname is already in use")
        let request = await events.next { if case .nickNeeded(let request) = $0 { request } else { nil } }
        #expect(request?.tried == ["vela", "vela2", "vela3"])
        #expect(request?.rejected == "vela3")
        #expect(request?.suggestion == "vela_", "the nick asked for, with _ added")
        #expect(request?.isInUse == true)
        #expect(await mock.nextSentLine(timeout: .milliseconds(100)) == nil, "no made-up nick")
        #expect(await client.state == .registering)
        #expect(await client.pendingNickRequest == request)
        // Another reply about it while waiting doesn't ask twice.
        mock.receive(":irc.test 433 * vela3 :Nickname is already in use")
        #expect(await events.next(timeout: .milliseconds(100)) { if case .nickNeeded = $0 { true } else { nil } } == nil)
    }

    /// The answer goes to the waiting connection, and registration ends
    /// with it. Turned down too, it asks again, offering that one with _.
    @Test func theAnswerFinishesRegistration() async {
        let harness = Harness(config())
        let (client, mock, events) = (harness.client, harness.mock, harness.events)
        await client.connect()
        await harness.expectSent("CAP LS 302", "NICK vela", "USER vela 0 * vela")
        mock.receive(":irc.test 433 * vela :Nickname is already in use")
        _ = await events.next { if case .nickNeeded = $0 { true } else { nil } }

        await client.chooseNick("vela_")
        await harness.expectSent("NICK vela_")
        mock.receive(":irc.test 433 * vela_ :Nickname is already in use")
        let again = await events.next { if case .nickNeeded(let request) = $0 { request } else { nil } }
        #expect(again?.suggestion == "vela__", "after a chosen one, that one with _")
        #expect(again?.tried == ["vela", "vela_"])

        await client.chooseNick("velacat")
        await harness.expectSent("NICK velacat")
        mock.receive(":irc.test CAP * LS :")
        await harness.expectSent("CAP END")
        mock.receive(":irc.test 001 velacat :Welcome")
        #expect(await events.next { if case .registered(let nick, _) = $0 { nick } else { nil } } == "velacat")
        #expect(await client.currentNick == "velacat")
        #expect(await client.pendingNickRequest == nil)

        // After registration a 433 is just reported, never asked about.
        mock.receive(":irc.test 433 velacat vela :Nickname is already in use")
        _ = await events.next { if case .message(let m, _) = $0, m.command == "433", m.params[0] == "velacat" { true } else { nil } }
        #expect(await mock.nextSentLine(timeout: .milliseconds(50)) == nil)
        #expect(await events.next(timeout: .milliseconds(50)) { if case .nickNeeded = $0 { true } else { nil } } == nil)
    }

    /// A nick the server doesn't allow at all (432) is asked about the
    /// same way, after the backups, saying it isn't allowed.
    @Test func anErroneousNickIsAskedAbout() async {
        let harness = Harness(config(nick: "v@la", alternateNicks: ["v!la"]))
        let (client, mock, events) = (harness.client, harness.mock, harness.events)
        await client.connect()
        await harness.expectSent("CAP LS 302", "NICK v@la", "USER vla 0 * v@la")
        mock.receive(":irc.test 432 * v@la :Erroneous nickname")
        await harness.expectSent("NICK v!la")
        mock.receive(":irc.test 432 * v!la :Erroneous nickname")
        let request = await events.next { if case .nickNeeded(let request) = $0 { request } else { nil } }
        #expect(request?.code == "432")
        #expect(request?.isInUse == false)
        #expect(request?.serverReason == "Erroneous nickname")
        #expect(await client.state == .registering)
    }

    /// The suggestion fits the network's longest nickname.
    @Test func theSuggestionFitsNicklen() {
        #expect(IRCNickRequest.suggestion(after: "doug", preferred: "doug", chosen: false, nickLength: 16) == "doug_")
        #expect(IRCNickRequest.suggestion(after: "dougie", preferred: "doug", chosen: false, nickLength: nil) == "doug_")
        #expect(IRCNickRequest.suggestion(after: "abcdefghi", preferred: "abcdefghi", chosen: false, nickLength: 9) == "abcdefgh_")
        #expect(IRCNickRequest.suggestion(after: "doug_", preferred: "doug", chosen: true, nickLength: nil) == "doug__")
    }

    /// Waiting for a nick pauses the connect timeout; nobody answering for
    /// a long time ends the connection, saying why.
    @Test func nobodyAnsweringTimesOut() async {
        // The answer's wait is 20 times the connect timeout, so a slow
        // runner that oversleeps the check below by seconds still checks
        // before it ends.
        let harness = Harness(config(connectTimeout: .milliseconds(150), nickAnswerTimeout: .seconds(3)))
        let (client, mock, events) = (harness.client, harness.mock, harness.events)
        await client.connect()
        await harness.expectSent("CAP LS 302", "NICK vela", "USER vela 0 * vela")
        mock.receive(":irc.test 433 * vela :Nickname is already in use")
        _ = await events.next { if case .nickNeeded = $0 { true } else { nil } }
        // Past the connect timeout: still waiting. (Something that must
        // still hold can't be polled for; the wide margin above keeps this
        // one check safe.)
        try? await Task.sleep(for: .milliseconds(300))
        #expect(await client.state == .registering)
        let reason = await events.next { if case .disconnected(let reason) = $0 { reason } else { nil } }
        #expect(reason == "No nickname was chosen in time")
        #expect(await client.pendingNickRequest == nil)
        // A late answer does nothing.
        await client.chooseNick("vela_")
        #expect(await mock.nextSentLine(timeout: .milliseconds(50)) == nil)
    }

    /// The backups are the configured ones only: no underscores or digits.
    @Test func noNickIsMadeUp() {
        let candidates = IRCClient.nickCandidates(for: config(alternateNicks: ["vela2", "", " vela3 ", "VELA", "vela2"]))
        #expect(candidates == ["vela2", "vela3"])
    }

    @Test func bouncerBindBeforeCapEnd() async {
        let harness = Harness(config(bouncerNetworkID: "42"))
        await harness.client.connect()
        await harness.expectSent("CAP LS 302", "NICK vela", "USER vela 0 * vela")
        harness.mock.receive(":soju CAP * LS :soju.im/bouncer-networks soju.im/bouncer-networks-notify")
        await harness.expectSent("CAP REQ :soju.im/bouncer-networks soju.im/bouncer-networks-notify")
        harness.mock.receive(":soju CAP * ACK :soju.im/bouncer-networks soju.im/bouncer-networks-notify")
        await harness.expectSent("BOUNCER BIND 42", "CAP END")
    }

    @Test func stsOnPlaintextIsReported() async {
        let harness = Harness(config(useTLS: false))
        await harness.client.connect()
        await harness.expectSent("CAP LS 302", "NICK vela", "USER vela 0 * vela")
        harness.mock.receive(":irc.test CAP * LS :sts=port=6697,duration=300 batch")
        let policy = await harness.events.next { event -> (UInt16, Int?)? in
            if case .stsPolicy(let port, let duration) = event { (port, duration) } else { nil }
        }
        #expect(policy?.0 == 6697)
        // `sts` itself is never requested.
        await harness.expectSent("CAP REQ batch")
    }

    @Test func stsOnTLSReportsDuration() async {
        let harness = Harness(config(useTLS: true))
        await harness.client.connect()
        harness.mock.receive(":irc.test CAP * LS :sts=duration=86400")
        let policy = await harness.events.next { event -> (UInt16, Int?)? in
            if case .stsPolicy(let port, let duration) = event { (port, duration) } else { nil }
        }
        #expect(policy?.0 == 6697)
        #expect(policy?.1 == 86400)
    }

    @Test func connectFailureIsReported() async {
        let mock = MockTransport(openError: IRCTransportError.connectionFailed("Connection refused"))
        let client = IRCClient(config: config()) { _ in mock }
        let events = EventRecorder(client.events)
        await client.connect()
        #expect(await events.next { if case .disconnected(let reason) = $0 { reason } else { nil } } == "Connection refused")
        #expect(await client.state == .disconnected)
    }

    @Test func connectTimeoutCoversRegistration() async {
        let harness = Harness(config(connectTimeout: .milliseconds(80)))
        await harness.client.connect()
        let reason = await harness.events.next { if case .disconnected(let reason) = $0 { reason } else { nil } }
        #expect(reason == "Connection timed out")
        #expect(await eventually { harness.mock.isClosed })
    }
}

// MARK: - Runtime behavior

@Suite(.timeLimit(.minutes(1))) struct IRCClientRuntimeTests {
    @Test func pingIsAnsweredAndNotEmitted() async {
        let harness = Harness(config())
        await harness.connectAndRegister()
        harness.mock.receive("PING :irc.test")
        await harness.expectSent("PONG irc.test")
        harness.mock.receive("PING :two words")
        await harness.expectSent("PONG :two words")
        harness.mock.receive(":irc.test NOTICE vela :marker")
        _ = await harness.events.next { if case .message(let m, _) = $0, m.command == "NOTICE" { true } else { nil } }
        #expect(!harness.events.messages.contains { $0.0.command == "PING" })
    }

    @Test func keepalivePingAndTimeout() async {
        let harness = Harness(config(pingInterval: .milliseconds(60), pingTimeout: .milliseconds(80)))
        await harness.connectAndRegister()

        // Silence → our PING; answering it keeps the connection alive and the
        // PONG is consumed.
        let ping = await harness.mock.nextSentLine(where: { $0.hasPrefix("PING ") })
        let token = ping.map { String($0.dropFirst(5)) } ?? ""
        #expect(token.hasPrefix("vela-ping-"))
        harness.mock.receive(":irc.test PONG irc.test :\(token)")

        // Silence again → second PING; no answer → timeout.
        _ = await harness.mock.nextSentLine(where: { $0.hasPrefix("PING ") })
        let reason = await harness.events.next { if case .disconnected(let reason) = $0 { reason } else { nil } }
        #expect(reason?.hasPrefix("Ping timeout") == true)
        #expect(!harness.events.messages.contains { $0.0.command == "PONG" })
    }

    /// After a network change: one PING now, and a quick timeout if the
    /// connection died with the old network, rather than minutes of silence.
    @Test func aConnectionCheckGivesUpQuicklyWithoutAnAnswer() async {
        // A keepalive that can't time out within the test: an hour before
        // its PING, an hour for the answer. Only the check can end it.
        let harness = Harness(config(pingInterval: .seconds(3600), pingTimeout: .seconds(3600)))
        await harness.connectAndRegister()

        let started = ContinuousClock.now
        await harness.client.checkConnection(within: .milliseconds(150))
        let ping = await harness.mock.nextSentLine(where: { $0.hasPrefix("PING ") })
        #expect(ping?.hasPrefix("PING vela-ping-") == true)
        let reason = await harness.events.next { if case .disconnected(let reason) = $0 { reason } else { nil } }
        #expect(reason?.hasPrefix("Ping timeout") == true)
        // The check's 150 ms, however slow the machine (CI's simulator took
        // over 5 seconds): far short of the keepalive's hours, and a guard
        // against a hang rather than a measure of speed.
        #expect(ContinuousClock.now - started < .seconds(60), "within the check's time, not the keepalive's")
    }

    @Test func aConnectionThatAnswersTheCheckStays() async {
        let harness = Harness(config(pingInterval: .seconds(90), pingTimeout: .seconds(60)))
        await harness.connectAndRegister()

        await harness.client.checkConnection(within: .milliseconds(150))
        let ping = await harness.mock.nextSentLine(where: { $0.hasPrefix("PING ") })
        let token = ping.map { String($0.dropFirst(5)) } ?? ""
        harness.mock.receive(":irc.test PONG irc.test :\(token)")
        try? await Task.sleep(for: .milliseconds(400))

        #expect(!harness.events.all.contains { if case .disconnected = $0 { true } else { false } })
        // A second check while none is waiting sends another PING.
        await harness.client.checkConnection(within: .milliseconds(150))
        #expect(await harness.mock.nextSentLine(where: { $0.hasPrefix("PING ") }) != nil)
    }

    // MARK: Back from a suspension

    private func disconnected(_ harness: Harness) -> Bool {
        harness.events.all.contains { if case .disconnected = $0 { true } else { false } }
    }

    /// Back from an iOS suspension, only the server's answer passes the
    /// check: lines that waited in the socket may be from before the
    /// connection died.
    @Test func aResumeCheckPassesOnTheAnswerAlone() async {
        let harness = Harness(config(pingInterval: .seconds(3600), pingTimeout: .seconds(3600)))
        await harness.connectAndRegister()
        await harness.client.pauseKeepalive()

        await harness.client.verifyConnection(within: .seconds(30))
        let ping = await harness.mock.nextSentLine(where: { $0.hasPrefix("PING ") })
        #expect(ping?.hasPrefix("PING vela-ping-") == true)
        harness.mock.receive(":alice!a@host PRIVMSG #vela :said while Vela was suspended")
        _ = await harness.events.next { if case .message(let m, _) = $0, m.command == "PRIVMSG" { true } else { nil } }
        #expect(!harness.events.all.contains(.connectionVerified))

        let token = ping.map { String($0.dropFirst(5)) } ?? ""
        harness.mock.receive(":irc.test PONG irc.test :\(token)")
        #expect(await harness.events.next { $0 == .connectionVerified ? true : nil } == true)
        #expect(!disconnected(harness))
        #expect(!harness.events.messages.contains { $0.0.command == "PONG" })
    }

    /// No answer: the connection ends as a ping timeout does, within the
    /// check's time, and what waited in the socket didn't count.
    @Test func aResumeCheckWithoutAnAnswerEndsTheConnection() async {
        let harness = Harness(config(pingInterval: .seconds(3600), pingTimeout: .seconds(3600)))
        await harness.connectAndRegister()
        await harness.client.pauseKeepalive()

        let started = ContinuousClock.now
        await harness.client.verifyConnection(within: .milliseconds(200))
        harness.mock.receive(":alice!a@host PRIVMSG #vela :said before the connection died")
        let reason = await harness.events.next { if case .disconnected(let reason) = $0 { reason } else { nil } }
        #expect(reason?.hasPrefix("Ping timeout") == true)
        #expect(!harness.events.all.contains(.connectionVerified))
        // A guard against a hang, not a measure of speed: far short of the
        // keepalive's hours.
        #expect(ContinuousClock.now - started < .seconds(60))
    }

    /// The check works with the keepalive off too.
    @Test func aResumeCheckWithoutAKeepalive() async {
        let harness = Harness(config(pingInterval: .zero, pingTimeout: .zero))
        await harness.connectAndRegister()

        await harness.client.verifyConnection(within: .milliseconds(200))
        let reason = await harness.events.next { if case .disconnected(let reason) = $0 { reason } else { nil } }
        #expect(reason?.hasPrefix("Ping timeout") == true)
    }

    /// A backlog still coming in (the server held it while the socket's
    /// buffer was full) gives the answer more time.
    @Test func linesStillComingInGiveTheAnswerMoreTime() async {
        let harness = Harness(config(pingInterval: .seconds(3600), pingTimeout: .seconds(3600)))
        await harness.connectAndRegister()
        await harness.client.pauseKeepalive()

        await harness.client.verifyConnection(within: .seconds(2))
        let ping = await harness.mock.nextSentLine(where: { $0.hasPrefix("PING ") })
        // 3 seconds of lines, longer than the check's 2.
        for index in 0..<10 {
            harness.mock.receive(":alice!a@host PRIVMSG #vela :backlog \(index)")
            try? await Task.sleep(for: .milliseconds(300))
        }
        #expect(!disconnected(harness))
        harness.mock.receive(":irc.test PONG irc.test :\(ping.map { String($0.dropFirst(5)) } ?? "")")
        #expect(await harness.events.next { $0 == .connectionVerified ? true : nil } == true)
        #expect(!disconnected(harness))
    }

    /// The answer to a keepalive PING sent just before iOS suspended Vela
    /// can wait in the socket and come first on return: it doesn't pass
    /// the check, which still ends the connection without its own answer.
    @Test func anOlderPingsAnswerDoesntPassTheCheck() async {
        let harness = Harness(config(pingInterval: .milliseconds(50), pingTimeout: .seconds(3600)))
        await harness.connectAndRegister()
        let keepalive = await harness.mock.nextSentLine(where: { $0.hasPrefix("PING ") })
        let older = keepalive.map { String($0.dropFirst(5)) } ?? ""
        #expect(older.hasPrefix("vela-ping-"))
        await harness.client.pauseKeepalive()

        await harness.client.verifyConnection(within: .milliseconds(300))
        let ping = await harness.mock.nextSentLine(where: { $0.hasPrefix("PING ") && $0 != keepalive })
        #expect(ping != nil && ping != keepalive)
        harness.mock.receive(":irc.test PONG irc.test :\(older)")
        let reason = await harness.events.next { if case .disconnected(let reason) = $0 { reason } else { nil } }
        #expect(reason?.hasPrefix("Ping timeout") == true)
        #expect(!harness.events.all.contains(.connectionVerified))
        // Still Vela's own: the stale answer isn't shown as a message.
        #expect(!harness.events.messages.contains { $0.0.command == "PONG" })
    }

    /// An older PING's answer first, then the check's own: the check passes
    /// on the second.
    @Test func theCheckPassesOnItsOwnAnswerAfterAnOlderOne() async {
        let harness = Harness(config(pingInterval: .milliseconds(50), pingTimeout: .seconds(3600)))
        await harness.connectAndRegister()
        let keepalive = await harness.mock.nextSentLine(where: { $0.hasPrefix("PING ") })
        let older = keepalive.map { String($0.dropFirst(5)) } ?? ""
        await harness.client.pauseKeepalive()

        await harness.client.verifyConnection(within: .seconds(30))
        let ping = await harness.mock.nextSentLine(where: { $0.hasPrefix("PING ") && $0 != keepalive })
        harness.mock.receive(":irc.test PONG irc.test :\(older)")
        harness.mock.receive(":alice!a@host PRIVMSG #vela :after the older answer")
        _ = await harness.events.next { if case .message(let m, _) = $0, m.command == "PRIVMSG" { true } else { nil } }
        #expect(!harness.events.all.contains(.connectionVerified), "not on the older answer")

        harness.mock.receive(":irc.test PONG irc.test :\(ping.map { String($0.dropFirst(5)) } ?? "")")
        #expect(await harness.events.next { $0 == .connectionVerified ? true : nil } == true)
        #expect(harness.events.all.filter { $0 == .connectionVerified }.count == 1)
        #expect(!disconnected(harness))
    }

    /// The answer to another of Vela's PINGs, such as the one a session
    /// sends as it registers with a bouncer (`vela-joins-…`), may have
    /// waited in the socket too: it doesn't pass the check, and it reaches
    /// the session, whose PING it answers.
    @Test func anotherOfVelasPingsAnswerDoesntPassTheCheck() async {
        let harness = Harness(config(pingInterval: .seconds(3600), pingTimeout: .seconds(3600)))
        await harness.connectAndRegister()
        await harness.client.pauseKeepalive()
        await harness.client.send(IRCMessage(command: "PING", params: ["vela-joins-1"]))

        await harness.client.verifyConnection(within: .seconds(30))
        let ping = await harness.mock.nextSentLine(where: { $0.hasPrefix("PING vela-ping-") })
        harness.mock.receive(":znc.test PONG znc.test :vela-joins-1")
        _ = await harness.events.next { if case .message(let m, _) = $0, m.command == "PONG" { true } else { nil } }
        #expect(!harness.events.all.contains(.connectionVerified))
        #expect(harness.events.messages.contains { $0.0.command == "PONG" && $0.0.params.last == "vela-joins-1" })

        harness.mock.receive(":znc.test PONG znc.test :\(ping.map { String($0.dropFirst(5)) } ?? "")")
        #expect(await harness.events.next { $0 == .connectionVerified ? true : nil } == true)
        #expect(!disconnected(harness))
    }

    /// A server that doesn't echo PING tokens as sent: its PONG passes the
    /// check, with no token of Vela's in it.
    @Test func aServerThatDoesntEchoTheTokenPassesTheCheck() async {
        let harness = Harness(config(pingInterval: .seconds(3600), pingTimeout: .seconds(3600)))
        await harness.connectAndRegister()
        await harness.client.pauseKeepalive()

        await harness.client.verifyConnection(within: .seconds(30))
        _ = await harness.mock.nextSentLine(where: { $0.hasPrefix("PING ") })
        harness.mock.receive(":irc.test PONG irc.test")
        #expect(await harness.events.next { $0 == .connectionVerified ? true : nil } == true)
        #expect(!disconnected(harness))
    }

    /// A keepalive PING that went out just before iOS suspended Vela
    /// doesn't end the connection the moment Vela runs again, long past
    /// its timeout: the keepalive was paused, and the check starts it
    /// again, waiting for its own PING.
    @Test func aPausedKeepaliveWaitsForTheCheck() async {
        let harness = Harness(config(pingInterval: .milliseconds(50), pingTimeout: .seconds(2)))
        await harness.connectAndRegister()
        // The keepalive's PING, and the suspension before its answer.
        _ = await harness.mock.nextSentLine(where: { $0.hasPrefix("PING ") })
        await harness.client.pauseKeepalive()
        try? await Task.sleep(for: .milliseconds(2500))
        #expect(!disconnected(harness), "the keepalive is paused")

        // Back: the check's PING, answered a moment later, once its timer
        // has started again.
        await harness.client.verifyConnection(within: .seconds(30))
        let ping = await harness.mock.nextSentLine(where: { $0.hasPrefix("PING ") })
        try? await Task.sleep(for: .milliseconds(300))
        #expect(!disconnected(harness), "the PING from before the suspension is forgotten")
        harness.mock.setResponder { line in line.hasPrefix("PING ") ? [":irc.test PONG irc.test :\(line.dropFirst(5))"] : [] }
        let pings = harness.mock.sentLines.filter { $0.hasPrefix("PING ") }.count
        harness.mock.receive(":irc.test PONG irc.test :\(ping.map { String($0.dropFirst(5)) } ?? "")")
        #expect(await harness.events.next { $0 == .connectionVerified ? true : nil } == true)
        // The keepalive runs again: another PING after 50 ms of quiet.
        #expect(await eventually { harness.mock.sentLines.filter { $0.hasPrefix("PING ") }.count > pings })
        #expect(!disconnected(harness))
    }

    @Test func batchTracking() async {
        let harness = Harness(config())
        let (mock, events) = (harness.mock, harness.events)
        await harness.connectAndRegister(caps: "batch")

        mock.receive(":irc.test BATCH +outer chathistory #vela")
        mock.receive("@batch=outer :irc.test BATCH +inner netsplit irc.a irc.b")
        mock.receive("@batch=inner :alice!a@h QUIT :irc.a irc.b")
        mock.receive("@batch=outer :bob!b@h PRIVMSG #vela :history")
        mock.receive(":irc.test BATCH -inner")
        mock.receive(":irc.test BATCH -outer")
        mock.receive(":carol!c@h PRIVMSG #vela :live")

        let outer = await events.next { if case .batchStarted(let b) = $0 { b } else { nil } }
        #expect(outer == IRCBatch(id: "outer", type: "chathistory", params: ["#vela"]))
        let inner = await events.next { if case .batchStarted(let b) = $0 { b } else { nil } }
        #expect(inner?.parentID == "outer")
        #expect(inner?.type == "netsplit")
        #expect(inner?.params == ["irc.a", "irc.b"])

        let quit = await events.next { if case .message(let m, let b) = $0, m.command == "QUIT" { b?.id ?? "none" } else { nil } }
        #expect(quit == "outer")
        let history = await events.next { if case .message(let m, let b) = $0, m.params.last == "history" { b?.id ?? "none" } else { nil } }
        #expect(history == "outer")
        #expect(await events.next { if case .batchEnded(let b) = $0 { b.id } else { nil } } == "inner")
        #expect(await events.next { if case .batchEnded(let b) = $0 { b.id } else { nil } } == "outer")
        let live = await events.next { if case .message(let m, let b) = $0, m.params.last == "live" { (m, b) } else { nil } }
        #expect(live != nil)
        #expect(live?.1 == nil)
        #expect(!events.messages.contains { $0.0.command == "BATCH" })
    }

    @Test func danglingBatchesEndOnDisconnect() async {
        let harness = Harness(config())
        await harness.connectAndRegister(caps: "batch")
        harness.mock.receive(":irc.test BATCH +b1 chathistory #vela")
        _ = await harness.events.next { if case .batchStarted = $0 { true } else { nil } }
        harness.mock.finish()
        // Said to be cut short, so what it brought isn't taken for all of it.
        let ended = await harness.events.next { if case .batchEnded(let b) = $0 { b } else { nil } }
        #expect(ended?.id == "b1")
        #expect(ended?.isCutShort == true)
        #expect(await harness.events.next { if case .disconnected(let r) = $0 { r } else { nil } } == "Connection closed by server")
    }

    @Test func batchesTheServerEndsAreWhole() async {
        let harness = Harness(config())
        await harness.connectAndRegister(caps: "batch")
        harness.mock.receive(":irc.test BATCH +b1 chathistory #vela")
        harness.mock.receive(":irc.test BATCH -b1")
        let ended = await harness.events.next { if case .batchEnded(let b) = $0 { b } else { nil } }
        #expect(ended?.id == "b1")
        #expect(ended?.isCutShort == false)
    }

    @Test func ctcpVersionReply() async {
        let harness = Harness(config())
        await harness.connectAndRegister()
        harness.mock.receive(":alice!a@host PRIVMSG vela :\u{01}VERSION\u{01}")
        await harness.expectSent("NOTICE alice :\u{01}VERSION Vela test\u{01}")
        harness.mock.receive(":alice!a@host PRIVMSG vela :\u{01}PING 1234567\u{01}")
        await harness.expectSent("NOTICE alice :\u{01}PING 1234567\u{01}")
        harness.mock.receive(":alice!a@host PRIVMSG vela :\u{01}CLIENTINFO\u{01}")
        await harness.expectSent("NOTICE alice :\u{01}CLIENTINFO ACTION CLIENTINFO PING TIME VERSION\u{01}")
        // The requests are still emitted for the UI.
        for _ in 0..<3 {
            let ctcp = await harness.events.next { event -> Bool? in
                if case .message(let m, _) = event, m.command == "PRIVMSG", CTCP.parse(m.params.last ?? "") != nil { true } else { nil }
            }
            #expect(ctcp == true)
        }
    }

    @Test func ctcpIsNotAnsweredForHistoryActionsOrSelf() async {
        let harness = Harness(config())
        await harness.connectAndRegister(caps: "batch")
        harness.mock.receive(":irc.test BATCH +h chathistory vela")
        harness.mock.receive("@batch=h :alice!a@host PRIVMSG vela :\u{01}VERSION\u{01}")
        harness.mock.receive(":irc.test BATCH -h")
        harness.mock.receive("@time=2001-01-01T00:00:00.000Z :alice!a@host PRIVMSG vela :\u{01}VERSION\u{01}")
        harness.mock.receive(":alice!a@host PRIVMSG vela :\u{01}ACTION waves\u{01}")
        harness.mock.receive(":vela!v@host PRIVMSG alice :\u{01}VERSION\u{01}")
        harness.mock.receive(":alice!a@host PRIVMSG vela :\u{01}TIME\u{01}")
        let reply = await harness.mock.nextSentLine()
        #expect(reply?.hasPrefix("NOTICE alice :\u{01}TIME ") == true)
    }

    @Test func ctcpRepliesAreRateLimited() async {
        let harness = Harness(config())
        await harness.connectAndRegister()
        for _ in 0..<10 {
            harness.mock.receive(":flooder!f@h PRIVMSG vela :\u{01}VERSION\u{01}")
        }
        harness.mock.receive(":irc.test NOTICE vela :marker")
        _ = await harness.events.next { if case .message(let m, _) = $0, m.params.last == "marker" { true } else { nil } }
        try? await Task.sleep(for: .milliseconds(50))
        #expect(harness.mock.sentLines.filter { $0.hasPrefix("NOTICE flooder") }.count == 3)
    }

    @Test func capNewAndDelAfterRegistration() async {
        let harness = Harness(config())
        let (mock, events) = (harness.mock, harness.events)
        await harness.connectAndRegister()

        mock.receive(":irc.test CAP vela NEW :away-notify some-other-cap")
        await harness.expectSent("CAP REQ away-notify")
        mock.receive(":irc.test CAP vela ACK :away-notify")
        #expect(await events.next { if case .capabilitiesChanged(let caps) = $0 { caps } else { nil } } == Set(["away-notify"]))
        #expect(await harness.client.enabledCapabilities == ["away-notify"])

        mock.receive(":irc.test CAP vela DEL :away-notify")
        #expect(await events.next { if case .capabilitiesChanged(let caps) = $0 { caps } else { nil } } == Set<String>())
        // No CAP END after registration.
        #expect(!mock.sentLines.dropFirst(4).contains("CAP END"))
    }

    @Test func tracksOwnNickAndAccount() async {
        let harness = Harness(config())
        await harness.connectAndRegister()
        harness.mock.receive(":Vela!v@h NICK newvela")  // case-insensitive match
        #expect(await harness.events.next { if case .nickChanged(let nick) = $0 { nick } else { nil } } == "newvela")
        #expect(await harness.client.currentNick == "newvela")
        harness.mock.receive(":someone!s@h NICK other")
        harness.mock.receive(":newvela!v@h ACCOUNT acct")
        harness.mock.receive(":irc.test NOTICE newvela :marker")
        _ = await harness.events.next { if case .message(let m, _) = $0, m.params.last == "marker" { true } else { nil } }
        #expect(await harness.client.currentNick == "newvela")
        #expect(await harness.client.account == "acct")
        harness.mock.receive(":newvela!v@h ACCOUNT *")
        harness.mock.receive(":irc.test NOTICE newvela :marker2")
        _ = await harness.events.next { if case .message(let m, _) = $0, m.params.last == "marker2" { true } else { nil } }
        #expect(await harness.client.account == nil)
    }

    @Test func messagesAreHeldUntilRegistered() async {
        let harness = Harness(config())
        await harness.client.connect()
        await harness.expectSent("CAP LS 302", "NICK vela", "USER vela 0 * vela")
        let sendTask = Task { await harness.client.send(IRCMessage("JOIN", "#vela")) }
        try? await Task.sleep(for: .milliseconds(30))
        harness.mock.receive(":irc.test CAP * LS :")
        await harness.expectSent("CAP END")
        harness.mock.receive(":irc.test 001 vela :Welcome")
        await harness.expectSent("JOIN #vela")
        await sendTask.value
    }

    @Test func clientTagsStrippedWithoutMessageTags() async {
        let harness = Harness(config())
        await harness.connectAndRegister()
        await harness.client.send(IRCMessage(tags: ["+draft/reply": "abc", "label": "x"], command: "PRIVMSG", params: ["#c", "hi"]))
        await harness.expectSent("PRIVMSG #c hi")
        await harness.client.send(IRCMessage(tags: ["+typing": "active"], command: "TAGMSG", params: ["#c"]))
        await harness.client.send(IRCMessage("PRIVMSG", "#c", "after"))
        await harness.expectSent("PRIVMSG #c after")
    }

    @Test func clientTagsKeptWithMessageTags() async {
        let harness = Harness(config())
        await harness.connectAndRegister(caps: "message-tags")
        await harness.client.send(IRCMessage(tags: ["+typing": "active"], command: "TAGMSG", params: ["#c"]))
        await harness.expectSent("@+typing=active TAGMSG #c")
    }

    @Test func floodControlSpacesMessages() async {
        let policy = IRCFloodPolicy(burst: 2, interval: .milliseconds(100))
        let harness = Harness(config(floodPolicy: policy))
        await harness.connectAndRegister()
        let start = ContinuousClock.now
        for index in 0..<4 {
            await harness.client.send(IRCMessage("PRIVMSG", "#c", "m\(index)"))
        }
        let elapsed = ContinuousClock.now - start
        // Two go out immediately, the next two wait ~100 ms each.
        #expect(elapsed >= .milliseconds(170))
        #expect(harness.mock.sentLines.suffix(4) == ["PRIVMSG #c m0", "PRIVMSG #c m1", "PRIVMSG #c m2", "PRIVMSG #c m3"])
    }

    @Test func sendRawSplitsLines() async {
        let harness = Harness(config())
        await harness.connectAndRegister()
        await harness.client.sendRaw("JOIN #a\r\nJOIN #b\n\nMODE #a +n")
        await harness.expectSent("JOIN #a", "JOIN #b", "MODE #a +n")
    }

    @Test func disconnectSendsQuit() async {
        let harness = Harness(config())
        await harness.connectAndRegister()
        await harness.client.disconnect(reason: "See you later")
        await harness.expectSent("QUIT :See you later")
        let clean = await harness.events.next { if case .disconnected(let reason) = $0 { reason == nil } else { nil } }
        #expect(clean == true)
        #expect(await harness.client.state == .disconnected)
        #expect(await eventually { harness.mock.isClosed })
        // Sending while disconnected is a no-op.
        await harness.client.send(IRCMessage("PRIVMSG", "#c", "nope"))
        #expect(!harness.mock.sentLines.contains("PRIVMSG #c nope"))
    }

    @Test func userDisconnectIsCleanEvenIfServerClosesFirst() async {
        let harness = Harness(config())
        await harness.connectAndRegister()
        let mock = harness.mock
        mock.setResponder { line in
            if line.hasPrefix("QUIT") { mock.finish() }
            return []
        }
        mock.receive("ERROR :Closing Link: vela (Quit: bye)")
        await harness.client.disconnect(reason: "bye")
        let clean = await harness.events.next { if case .disconnected(let reason) = $0 { reason == nil } else { nil } }
        #expect(clean == true)
    }

    @Test func serverErrorBecomesDisconnectReason() async {
        let harness = Harness(config())
        await harness.connectAndRegister()
        harness.mock.receive("ERROR :Closing Link: vela (K-Lined)")
        harness.mock.finish()
        let reason = await harness.events.next { if case .disconnected(let reason) = $0 { reason } else { nil } }
        #expect(reason == "Closing Link: vela (K-Lined)")
    }

    @Test func reconnectUsesFreshTransportAndState() async {
        let factory = MockTransportFactory()
        let client = IRCClient(config: config(), transportFactory: factory.makeTransport)
        let events = EventRecorder(client.events)

        await client.connect()
        let first = await factory.waitForTransport(count: 1)
        first?.receive(":irc.test CAP * LS :batch")
        first?.receive(":irc.test CAP * ACK :batch")
        first?.receive(":irc.test 001 vela :Welcome")
        _ = await events.next { if case .registered = $0 { true } else { nil } }
        #expect(await client.enabledCapabilities == ["batch"])
        first?.finish(throwing: IRCTransportError.connectionFailed("Connection reset by peer"))
        #expect(await events.next { if case .disconnected(let r) = $0 { r } else { nil } } == "Connection reset by peer")

        await client.connect()
        let second = await factory.waitForTransport(count: 2)
        #expect(second !== first)
        #expect(await client.enabledCapabilities.isEmpty)
        #expect(await second?.nextSentLine() == "CAP LS 302")
        second?.receive(":irc.test 001 vela :Welcome back")
        #expect(await events.next { if case .registered(let nick, _) = $0 { nick } else { nil } } == "vela")
        #expect(await client.state == .connected)
    }

    @Test func connectIsIgnoredWhileConnected() async {
        let factory = MockTransportFactory()
        let client = IRCClient(config: config(), transportFactory: factory.makeTransport)
        await client.connect()
        await client.connect()
        #expect(factory.transports.count == 1)
    }

    @Test func defaultCapabilitiesAndConfigDefaults() {
        #expect(IRCClient.defaultCapabilities.contains("draft/chathistory"))
        #expect(IRCClient.defaultCapabilities.contains("soju.im/bouncer-networks"))
        #expect(!IRCClient.defaultCapabilities.contains("draft/typing"))
        let config = IRCClientConfig(host: "h", nick: "Véla[away]")
        #expect(config.port == 6697)
        #expect(config.useTLS)
        #expect(config.username == "vlaaway")
        #expect(config.realname == "Véla[away]")
        #expect(config.requestedCapabilities == IRCClient.defaultCapabilities)
    }

    @Test func redaction() {
        #expect(IRCClient.redacted(IRCMessage("OPER", "admin", "secret")).params == ["admin", "********"])
        #expect(IRCClient.redacted(IRCMessage("AUTHENTICATE", "+")).params == ["+"])
        #expect(IRCClient.redacted(IRCMessage("PRIVMSG", "#c", "hi")).params == ["#c", "hi"])
    }
}
