// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Synchronization

/// Outbound rate limiting: a token bucket holding `burst` messages that
/// refills one token every `interval`.
public struct IRCFloodPolicy: Sendable, Hashable {
    public var burst: Int
    public var interval: Duration

    public init(burst: Int = 5, interval: Duration = .milliseconds(500)) {
        self.burst = max(1, burst)
        self.interval = interval
    }

    public static let `default` = IRCFloodPolicy()
    /// No throttling (tests, trusted bouncers).
    public static let disabled = IRCFloodPolicy(burst: 1, interval: .zero)

    var isDisabled: Bool { interval <= .zero }
}

/// Everything needed to connect and register with one server.
public struct IRCClientConfig: Sendable, Hashable {
    public var host: String
    public var port: UInt16
    public var useTLS: Bool
    public var allowInvalidCertificates: Bool
    public var nick: String
    /// Tried in order when `nick` is taken (or refused) during
    /// registration. When they're all taken too, the client asks
    /// (`IRCClientEvent.nickNeeded`) rather than making one up.
    public var alternateNicks: [String]
    public var username: String
    public var realname: String
    public var serverPassword: String?
    public var sasl: SASLMechanism?
    /// Disconnect when SASL is configured but fails or is unavailable,
    /// rather than registering without logging in. Vela sets it for every
    /// network with a login (`AppModel.clientConfig(for:)`).
    public var saslRequired: Bool
    public var clientIdentity: ClientIdentity?
    public var requestedCapabilities: Set<String>
    /// soju: `BOUNCER BIND <id>` is sent before `CAP END` when set and
    /// `soju.im/bouncer-networks` is enabled.
    public var bouncerNetworkID: String?
    /// CTCP VERSION reply text.
    public var versionReply: String
    /// Automatically answer CTCP VERSION/PING/TIME/CLIENTINFO.
    public var respondsToCTCP: Bool
    /// Silence after which the client sends its own PING. Zero disables
    /// keepalive.
    public var pingInterval: Duration
    /// How long to wait for any traffic after our PING before giving up.
    public var pingTimeout: Duration
    /// Covers TCP/TLS setup *and* registration (until 001). Zero disables it.
    /// It pauses while the client waits for a nickname to be chosen.
    public var connectTimeout: Duration
    /// How long registration waits for a nickname to be chosen
    /// (`IRCClient.chooseNick(_:)`) when every one it had was taken, before
    /// it gives up. The server may close the connection sooner.
    public var nickAnswerTimeout: Duration
    public var floodPolicy: IRCFloodPolicy

    public init(
        host: String,
        port: UInt16 = 6697,
        useTLS: Bool = true,
        nick: String,
        alternateNicks: [String] = [],
        username: String? = nil,
        realname: String? = nil,
        serverPassword: String? = nil,
        sasl: SASLMechanism? = nil,
        saslRequired: Bool = false,
        allowInvalidCertificates: Bool = false,
        clientIdentity: ClientIdentity? = nil,
        requestedCapabilities: Set<String> = IRCClient.defaultCapabilities,
        bouncerNetworkID: String? = nil,
        versionReply: String = "Vela IRC (macOS)",
        respondsToCTCP: Bool = true,
        pingInterval: Duration = .seconds(90),
        pingTimeout: Duration = .seconds(60),
        connectTimeout: Duration = .seconds(30),
        nickAnswerTimeout: Duration = .seconds(600),
        floodPolicy: IRCFloodPolicy = .default
    ) {
        self.host = host
        self.port = port
        self.useTLS = useTLS
        self.allowInvalidCertificates = allowInvalidCertificates
        self.nick = nick
        self.alternateNicks = alternateNicks
        self.username = username.flatMap { $0.isEmpty ? nil : $0 } ?? Self.defaultUsername(for: nick)
        self.realname = realname.flatMap { $0.isEmpty ? nil : $0 } ?? nick
        self.serverPassword = serverPassword
        self.sasl = sasl
        self.saslRequired = saslRequired
        self.clientIdentity = clientIdentity
        self.requestedCapabilities = requestedCapabilities
        self.bouncerNetworkID = bouncerNetworkID
        self.versionReply = versionReply
        self.respondsToCTCP = respondsToCTCP
        self.pingInterval = pingInterval
        self.pingTimeout = pingTimeout
        self.connectTimeout = connectTimeout
        self.nickAnswerTimeout = nickAnswerTimeout
        self.floodPolicy = floodPolicy
    }

    /// A username derived from the nick: ASCII alphanumerics only, at most
    /// 10 characters, never empty.
    static func defaultUsername(for nick: String) -> String {
        let filtered = nick.unicodeScalars.filter { scalar in
            scalar.isASCII && (CharacterSet.alphanumerics.contains(scalar))
        }
        let name = String(String.UnicodeScalarView(filtered.prefix(10))).lowercased()
        return name.isEmpty ? "vela" : name
    }
}

/// Every nickname the client had was turned down while registering: it
/// waits for one to be chosen (`IRCClient.chooseNick(_:)`), the connection
/// held open meanwhile.
public struct IRCNickRequest: Sendable, Hashable {
    /// The last nickname the server turned down.
    public var rejected: String
    /// 433 (in use), 432 (not allowed), 436 (a collision) or 437
    /// (unavailable for now).
    public var code: String
    /// The server's words.
    public var serverReason: String
    /// Every nickname tried, in order.
    public var tried: [String]
    /// What to offer: the nickname with "_" added.
    public var suggestion: String

    public init(rejected: String, code: String, serverReason: String, tried: [String], suggestion: String) {
        self.rejected = rejected
        self.code = code
        self.serverReason = serverReason
        self.tried = tried
        self.suggestion = suggestion
    }

    /// Taken by someone else, rather than not allowed at all.
    public var isInUse: Bool { code != IRCNumeric.erroneousNickname }

    /// The nickname to offer after `rejected`: the one first asked for
    /// with "_" added, or after a nickname someone chose themselves, that
    /// one with "_"; shortened to fit `nickLength`.
    public static func suggestion(after rejected: String, preferred: String, chosen: Bool, nickLength: Int?) -> String {
        let base = chosen ? rejected : preferred
        var suggestion = base + "_"
        if let nickLength, nickLength > 1, suggestion.count > nickLength {
            suggestion = String(base.prefix(nickLength - 1)) + "_"
        }
        return suggestion
    }
}

public enum IRCConnectionState: Sendable, Hashable {
    case disconnected
    /// Opening the TCP/TLS connection.
    case connecting
    /// Connected; CAP negotiation / SASL / NICK+USER in progress.
    case registering
    /// Registered (001 received).
    case connected
}

/// An open IRCv3 `BATCH`.
public struct IRCBatch: Sendable, Hashable {
    public var id: String
    public var type: String
    public var params: [String]
    /// The enclosing batch, for nested batches.
    public var parentID: String?
    /// Tags of the `BATCH +id` line (e.g. `label` for labeled-response).
    public var tags: [String: String]
    /// It ended because the connection did, before the server closed it:
    /// what it brought may be only part of it.
    public var isCutShort: Bool

    public init(id: String, type: String, params: [String] = [], parentID: String? = nil, tags: [String: String] = [:], isCutShort: Bool = false) {
        self.id = id
        self.type = type
        self.params = params
        self.parentID = parentID
        self.tags = tags
        self.isCutShort = isCutShort
    }
}

public enum IRCClientEvent: Sendable, Equatable {
    case stateChanged(IRCConnectionState)
    /// The connection ended: an error/server reason, or nil after a
    /// `disconnect(reason:)` initiated by the client.
    case disconnected(reason: String?)
    /// Registration completed (001), `at` when the client read the
    /// welcome. Lines a bouncer stamps well before that are replayed
    /// history. It's taken here, since the event can be handled seconds
    /// later when the main thread is busy, and the bouncer's own JOINs,
    /// sent right after the welcome, would then look old.
    case registered(nick: String, at: Date)
    /// Our own nick changed.
    case nickChanged(String)
    /// Every nickname was turned down while registering: registration
    /// waits, the connection open, for `IRCClient.chooseNick(_:)`.
    case nickNeeded(IRCNickRequest)
    case isupportChanged(ISupport)
    /// The set of currently enabled capabilities.
    case capabilitiesChanged(Set<String>)
    case saslFinished(success: Bool, account: String?, message: String)
    /// The server advertised an STS policy. On a plaintext connection
    /// `port` is the secure port to reconnect to; on a TLS connection `port`
    /// is the current port and `duration` (seconds) is how long to remember
    /// that the host requires TLS.
    case stsPolicy(port: UInt16, duration: Int?)
    case batchStarted(IRCBatch)
    case batchEnded(IRCBatch)
    /// Every inbound message not consumed internally (PING, our PONGs, CAP,
    /// AUTHENTICATE and BATCH are consumed). `batch` is the outermost open
    /// batch the message belongs to.
    case message(IRCMessage, batch: IRCBatch?)
    /// Every outbound message, after it was written. Secrets (PASS,
    /// AUTHENTICATE payloads, OPER passwords) are redacted.
    case sent(IRCMessage)
    /// The server answered ``IRCClient/verifyConnection(within:)``'s own
    /// PING (an older PING's answer doesn't count): the connection works. It comes after every line that arrived before
    /// the answer. Without an answer, the connection ends instead
    /// (`.disconnected`, "Ping timeout").
    case connectionVerified
    /// The client took up a numbered request
    /// (``IRCClient/connect(with:request:)``,
    /// ``IRCClient/disconnect(reason:request:)``). What follows comes from
    /// it; what came before was from a connection it replaced, or one that
    /// had ended already.
    case requestTaken(Int)
}

/// One IRC connection: transport, registration, capability negotiation,
/// SASL, keepalive, flood control and batch tracking. Higher layers observe
/// `events` and drive it with `send(_:)`.
public actor IRCClient {
    public static let defaultCapabilities: Set<String> = [
        "server-time",
        "message-tags",
        "echo-message",
        "batch",
        "labeled-response",
        "draft/chathistory",
        "chathistory",
        "away-notify",
        "account-notify",
        "account-tag",
        "extended-join",
        "multi-prefix",
        "userhost-in-names",
        "setname",
        "chghost",
        "invite-notify",
        "cap-notify",
        "sasl",
        "sts",  // understood but never requested (informational)
        "draft/message-redaction",
        "draft/read-marker",
        "soju.im/bouncer-networks",
        "soju.im/bouncer-networks-notify",
        "znc.in/playback",
        "znc.in/self-message",
        "znc.in/server-time-iso",
        "znc.in/batch",
        "standard-replies",
    ]

    /// Prefix of the tokens used for our keepalive PINGs; matching PONGs are
    /// consumed and not emitted.
    static let pingTokenPrefix = "vela-ping-"
    /// Prefix of every PING token Vela sends: the keepalive's, and others'
    /// such as `NetworkSession`'s after registering with a bouncer, whose
    /// PONGs are emitted.
    static let ownTokenPrefix = "vela-"

    /// Events for the lifetime of the client (across reconnects). Single
    /// consumer.
    public nonisolated let events: AsyncStream<IRCClientEvent>
    private nonisolated let eventSink: AsyncStream<IRCClientEvent>.Continuation

    private var config: IRCClientConfig
    private let transportFactory: @Sendable (IRCClientConfig) -> any IRCTransport

    public private(set) var state: IRCConnectionState = .disconnected
    public private(set) var currentNick: String
    public private(set) var isupport = ISupport()
    public private(set) var account: String?
    private var caps: CapNegotiator

    public var enabledCapabilities: Set<String> { caps.enabled }
    /// Capabilities advertised by the server, with their values.
    public var availableCapabilities: [String: String] { caps.available }
    public var configuration: IRCClientConfig { config }
    /// Batches currently open, by reference tag.
    public var openBatches: [String: IRCBatch] { batches }

    // Connection
    /// The newest request number ``nextRequest()`` has handed out.
    private nonisolated let requests = Mutex(0)
    private var generation = 0
    private var transport: (any IRCTransport)?
    private var readTask: Task<Void, Never>?
    private var pingTask: Task<Void, Never>?
    private var connectTimeoutTask: Task<Void, Never>?
    private var pumpTask: Task<Void, Never>?

    // Registration
    private var registered = false
    private var capEndSent = false
    private var sasl: SASLAuthenticator?
    private var saslDone = false
    private var nickCandidates: [String] = []
    private var nickCandidateIndex = 0
    /// Every nickname tried in this registration, in order.
    private var nicksTried: [String] = []
    /// Waiting for a nickname to be chosen (`chooseNick(_:)`).
    private var awaitingNick: IRCNickRequest?
    /// The nickname being tried was chosen by the person, not configured.
    private var triesChosenNick = false
    private var nickAnswerTask: Task<Void, Never>?
    private var serverError: String?
    /// Set by `disconnect(reason:)` so the teardown reports a clean quit even
    /// if the server closes first.
    private var quitting = false
    private var batches: [String: IRCBatch] = [:]

    // Keepalive
    private var lastReceived = ContinuousClock.now
    private var pingSentAt: ContinuousClock.Instant?
    private var pingCounter = 0
    /// A check only the server's answer passes (``verifyConnection(within:)``).
    private var verification: Verification?

    private struct Verification {
        /// The check's own PING token: only its answer passes.
        var token: String
        /// How long it waits after the PING, or after the latest line.
        var timeout: Duration
        var deadline: ContinuousClock.Instant

        /// Whether this PONG answers the check's PING. One with another of
        /// Vela's tokens answers an older PING, such as a keepalive's sent
        /// just before iOS suspended Vela, or the one a session sends as it
        /// registers with a bouncer, and may have waited in the socket
        /// since: it says nothing about the connection now. A PONG with no
        /// token of Vela's comes from a server that doesn't echo tokens as
        /// sent, and passes.
        func isAnswered(by pong: IRCMessage) -> Bool {
            guard let echoed = pong.params.last, echoed.hasPrefix(IRCClient.ownTokenPrefix) else { return true }
            return echoed == token
        }
    }

    // Flood control
    private struct Outbound {
        var message: IRCMessage
        var completion: CheckedContinuation<Void, Never>?
    }
    private var outbox: [Outbound] = []
    private var floodTokens: Double = 0
    private var floodLastRefill = ContinuousClock.now
    private var ctcpReplyTimes: [ContinuousClock.Instant] = []

    public init(
        config: IRCClientConfig,
        transportFactory: @escaping @Sendable (IRCClientConfig) -> any IRCTransport = { NetworkTransport(config: $0) }
    ) {
        self.config = config
        self.transportFactory = transportFactory
        currentNick = config.nick
        caps = CapNegotiator(desired: config.requestedCapabilities)
        (events, eventSink) = AsyncStream<IRCClientEvent>.makeStream()
    }

    deinit {
        eventSink.finish()
        readTask?.cancel()
        pingTask?.cancel()
        connectTimeoutTask?.cancel()
        pumpTask?.cancel()
        nickAnswerTask?.cancel()
    }

    // MARK: Public API

    /// Connects and registers. Never throws; progress and failures are
    /// reported through `events`. Does nothing unless disconnected.
    public func connect() async {
        guard state == .disconnected else { return }
        generation &+= 1
        let gen = generation
        resetConnectionState()
        setState(.connecting)

        let transport = transportFactory(config)
        self.transport = transport
        startConnectTimeout(gen)

        let stream: AsyncThrowingStream<String, Error>
        do {
            stream = try await transport.open()
        } catch {
            if gen == generation {
                await teardown(gen, reason: Self.describe(error))
            } else {
                await transport.close()
            }
            return
        }
        guard gen == generation, state == .connecting else {
            await transport.close()
            return
        }

        setState(.registering)
        lastReceived = .now
        startReader(stream, gen)
        await beginRegistration(gen)
    }

    /// Sends QUIT (when registered) and closes the connection. Emits
    /// `.disconnected(reason: nil)`.
    public func disconnect(reason: String? = nil) async {
        guard state != .disconnected else { return }
        let gen = generation
        quitting = true
        if registered {
            let quit = IRCMessage(command: "QUIT", params: reason.map { [$0] } ?? [])
            await write(quit, gen)
        }
        await teardown(gen, reason: nil)
    }

    // MARK: Numbered requests

    /// Numbers a request to connect or disconnect (``connect(with:request:)``,
    /// ``disconnect(reason:request:)``), in the order they're asked for.
    /// Each goes to the client on its own, so an older one can arrive
    /// after a newer one, or while a connection it asked for is still
    /// opening: only the newest asked for does anything.
    public nonisolated func nextRequest() -> Int {
        requests.withLock { newest in
            newest += 1
            return newest
        }
    }

    /// Whether `request` is the newest asked for: an older one was
    /// overtaken, and does nothing.
    private func isNewest(_ request: Int) -> Bool {
        requests.withLock { $0 } == request
    }

    /// Connects with `config`, for request `request` (``nextRequest()``),
    /// ending a connection that's still opening or open first, whatever
    /// it was for: it's always a new one. Reports
    /// ``IRCClientEvent/requestTaken(_:)`` before the new connection's
    /// events (the session ignores what comes before). Does nothing once
    /// a newer request was asked for.
    public func connect(with config: IRCClientConfig, request: Int) async {
        guard isNewest(request) else { return }
        if state != .disconnected {
            await disconnect(reason: "Reconnecting")
            // A newer request may have come while it closed.
            guard isNewest(request) else { return }
        }
        updateConfig(config)
        emit(.requestTaken(request))
        await connect()
    }

    /// Disconnects, for request `request` (``nextRequest()``), as
    /// ``disconnect(reason:)`` does. Reports
    /// ``IRCClientEvent/requestTaken(_:)`` first. Does nothing once a newer
    /// request was asked for.
    public func disconnect(reason: String?, request: Int) async {
        guard isNewest(request) else { return }
        emit(.requestTaken(request))
        await disconnect(reason: reason)
    }

    /// Queues `message` behind flood control and returns once it has been
    /// written (or dropped because the connection ended). Messages sent
    /// before registration completes are held until 001. Messages sent while
    /// disconnected are dropped.
    public func send(_ message: IRCMessage) async {
        guard state != .disconnected else { return }
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            outbox.append(Outbound(message: message, completion: continuation))
            startPumpIfNeeded()
        }
    }

    /// Parses and sends a raw line. Embedded newlines split it into several
    /// lines; unparsable lines are ignored.
    public func sendRaw(_ line: String) async {
        for part in line.split(whereSeparator: { $0 == "\r" || $0 == "\n" || $0 == "\r\n" }) {
            guard let message = IRCMessage(line: String(part)) else { continue }
            await send(message)
        }
    }

    /// Answers `IRCClientEvent.nickNeeded`: tries `nick`, and registration
    /// goes on. Turned down too, the client asks again. Does nothing unless
    /// it's waiting for one.
    public func chooseNick(_ nick: String) async {
        let nick = nick.trimmingCharacters(in: .whitespaces)
        guard awaitingNick != nil, state == .registering, !registered, !nick.isEmpty else { return }
        let gen = generation
        awaitingNick = nil
        nickAnswerTask?.cancel()
        nickAnswerTask = nil
        startConnectTimeout(gen)
        currentNick = nick
        triesChosenNick = true
        nicksTried.append(nick)
        await write(IRCMessage(command: "NICK", params: [nick]), gen)
    }

    /// The nickname registration is waiting for, if it is.
    public var pendingNickRequest: IRCNickRequest? { awaitingNick }

    /// Replaces the configuration used by the next `connect()` (e.g. an STS
    /// upgrade). Flood policy changes apply immediately.
    public func updateConfig(_ config: IRCClientConfig) {
        self.config = config
        if !registered {
            caps.desired = config.requestedCapabilities
        }
    }

    // MARK: Connection lifecycle

    private func resetConnectionState() {
        caps = CapNegotiator(desired: config.requestedCapabilities)
        isupport = ISupport()
        account = nil
        sasl = nil
        saslDone = false
        capEndSent = false
        registered = false
        currentNick = config.nick
        nickCandidates = Self.nickCandidates(for: config)
        nickCandidateIndex = 0
        nicksTried = [config.nick]
        awaitingNick = nil
        triesChosenNick = false
        nickAnswerTask?.cancel()
        nickAnswerTask = nil
        serverError = nil
        quitting = false
        batches = [:]
        pingSentAt = nil
        verification = nil
        floodTokens = Double(config.floodPolicy.burst)
        floodLastRefill = .now
        ctcpReplyTimes = []
    }

    private func setState(_ newState: IRCConnectionState) {
        guard state != newState else { return }
        state = newState
        emit(.stateChanged(newState))
    }

    private func emit(_ event: IRCClientEvent) {
        eventSink.yield(event)
    }

    /// Ends connection `gen` (idempotent): cancels timers, drops queued
    /// messages, closes open batches and the transport, and reports.
    /// `serverClosed`: the server closed the connection, rather than it
    /// being lost to an error or a timeout.
    private func teardown(_ gen: Int, reason: String?, serverClosed: Bool = false) async {
        guard gen == generation, state != .disconnected else { return }
        generation &+= 1

        readTask?.cancel()
        pingTask?.cancel()
        connectTimeoutTask?.cancel()
        pumpTask?.cancel()
        nickAnswerTask?.cancel()
        readTask = nil
        pingTask = nil
        verification = nil
        connectTimeoutTask = nil
        pumpTask = nil
        nickAnswerTask = nil
        awaitingNick = nil

        let pending = outbox
        outbox = []
        for item in pending { item.completion?.resume() }

        // Close dangling batches innermost-first so consumers can flush.
        let dangling = batches.values.sorted { depth(of: $0) > depth(of: $1) }
        batches = [:]
        for var batch in dangling {
            batch.isCutShort = true
            emit(.batchEnded(batch))
        }

        // A login cut short: the server ended the connection during the
        // SASL exchange (some do on a wrong password, rather than 904),
        // with an ERROR or by closing it. A connection lost to an error or
        // a timeout says nothing about the login: no failed login, and
        // Vela connects again as after any drop.
        if sasl != nil, !saslDone, !quitting, serverClosed || serverError != nil {
            saslDone = true
            emit(.saslFinished(success: false, account: nil, message: reason ?? "The connection closed while logging in"))
        }

        registered = false
        let closing = transport
        transport = nil
        setState(.disconnected)
        emit(.disconnected(reason: quitting ? nil : reason))
        await closing?.close()
    }

    private func startReader(_ stream: AsyncThrowingStream<String, Error>, _ gen: Int) {
        readTask = Task { [weak self] in
            do {
                for try await line in stream {
                    guard let self else { return }
                    await self.handleLine(line, gen)
                }
                await self?.connectionEnded(gen, error: nil)
            } catch {
                await self?.connectionEnded(gen, error: error)
            }
        }
    }

    private func connectionEnded(_ gen: Int, error: (any Error)?) async {
        let reason = serverError ?? error.map(Self.describe) ?? "Connection closed by server"
        await teardown(gen, reason: reason, serverClosed: error == nil)
    }

    private func startConnectTimeout(_ gen: Int) {
        let timeout = config.connectTimeout
        guard timeout > .zero else { return }
        connectTimeoutTask = Task { [weak self] in
            do { try await Task.sleep(for: timeout) } catch { return }
            await self?.connectTimedOut(gen)
        }
    }

    private func connectTimedOut(_ gen: Int) async {
        guard gen == generation, !registered else { return }
        await teardown(gen, reason: "Connection timed out")
    }

    // MARK: Registration

    private func beginRegistration(_ gen: Int) async {
        await write(IRCMessage(command: "CAP", params: ["LS", "302"]), gen)
        if let password = config.serverPassword, !password.isEmpty {
            await write(IRCMessage(command: "PASS", params: [password]), gen)
        }
        await write(IRCMessage(command: "NICK", params: [currentNick]), gen)
        await write(IRCMessage(command: "USER", params: [config.username, "0", "*", config.realname]), gen)
    }

    /// The backups, in order, after the nick asked for: nothing made up.
    static func nickCandidates(for config: IRCClientConfig) -> [String] {
        var seen: Set<String> = [config.nick.lowercased()]
        var candidates: [String] = []
        for nick in config.alternateNicks {
            let nick = nick.trimmingCharacters(in: .whitespaces)
            guard !nick.isEmpty, seen.insert(nick.lowercased()).inserted else { continue }
            candidates.append(nick)
        }
        return candidates
    }

    private func tryNextNick(_ message: IRCMessage, _ gen: Int) async {
        // `<client> <nick> :reason` — ignore replies about a nick we're no
        // longer trying (437 can also be about a channel), and any more
        // about it while we wait for another.
        if message.params.count >= 3, !isupport.caseMapping.equal(message.params[1], currentNick) { return }
        guard awaitingNick == nil else { return }
        if !triesChosenNick, nickCandidateIndex < nickCandidates.count {
            currentNick = nickCandidates[nickCandidateIndex]
            nickCandidateIndex += 1
            nicksTried.append(currentNick)
            await write(IRCMessage(command: "NICK", params: [currentNick]), gen)
            return
        }
        // Every one taken: ask, the connection held open meanwhile. The
        // connect timeout pauses; a longer one waits for the answer.
        let request = IRCNickRequest(
            rejected: currentNick,
            code: message.command,
            serverReason: message.params.last ?? message.command,
            tried: nicksTried,
            suggestion: IRCNickRequest.suggestion(after: currentNick, preferred: config.nick, chosen: triesChosenNick, nickLength: isupport.nickLength)
        )
        awaitingNick = request
        connectTimeoutTask?.cancel()
        connectTimeoutTask = nil
        startNickAnswerTimeout(gen)
        emit(.nickNeeded(request))
    }

    private func startNickAnswerTimeout(_ gen: Int) {
        let timeout = config.nickAnswerTimeout
        guard timeout > .zero else { return }
        nickAnswerTask = Task { [weak self] in
            do { try await Task.sleep(for: timeout) } catch { return }
            await self?.nickAnswerTimedOut(gen)
        }
    }

    private func nickAnswerTimedOut(_ gen: Int) async {
        guard gen == generation, awaitingNick != nil, !registered else { return }
        await teardown(gen, reason: "No nickname was chosen in time")
    }

    private func handleWelcome(_ message: IRCMessage, _ gen: Int) {
        registered = true
        capEndSent = true
        if let nick = message.params.first, !nick.isEmpty, nick != "*" { currentNick = nick }
        connectTimeoutTask?.cancel()
        connectTimeoutTask = nil
        setState(.connected)
        emit(.registered(nick: currentNick, at: Date()))
        startPingTimer(gen)
        startPumpIfNeeded()
    }

    // MARK: Capability negotiation

    private func handleCap(_ message: IRCMessage, _ gen: Int) async {
        let event = caps.handle(message)
        switch event {
        case .lsPartial, .listPartial, .ignored:
            return
        case .lsComplete:
            reportSTS()
            await requestCapabilities(gen)
        case .acknowledged:
            emit(.capabilitiesChanged(caps.enabled))
        case .rejected:
            await requestCapabilities(gen)
        case .added(let added):
            if added["sts"] != nil { reportSTS() }
            await requestCapabilities(gen)
        case .removed, .list:
            emit(.capabilitiesChanged(caps.enabled))
        }
        await finishNegotiationIfReady(gen)
    }

    private func requestCapabilities(_ gen: Int) async {
        for line in caps.nextRequests() {
            await write(line, gen)
        }
    }

    private func reportSTS() {
        guard let policy = caps.stsPolicy else { return }
        if config.useTLS {
            if let duration = policy.duration {
                emit(.stsPolicy(port: config.port, duration: duration))
            }
        } else if let port = policy.port {
            emit(.stsPolicy(port: port, duration: policy.duration))
        }
    }

    /// Runs SASL and `BOUNCER BIND` as needed, then sends `CAP END` once.
    private func finishNegotiationIfReady(_ gen: Int) async {
        guard gen == generation, !registered, !capEndSent, caps.canEnd else { return }

        if let mechanism = config.sasl, !saslDone {
            if sasl != nil { return }  // exchange in progress
            if caps.isEnabled("sasl") {
                if let offered = caps.saslMechanisms, !offered.contains(mechanism.name) {
                    let text = "The server does not support SASL \(mechanism.name) (offers \(offered.joined(separator: ", ")))"
                    guard await saslCompleted(success: false, message: text, gen) else { return }
                } else {
                    var authenticator = SASLAuthenticator(mechanism: mechanism)
                    let start = authenticator.start()
                    sasl = authenticator
                    await write(start, gen)
                    return
                }
            } else {
                guard await saslCompleted(success: false, message: "The server does not support SASL", gen) else { return }
            }
        }

        guard gen == generation, !capEndSent else { return }
        capEndSent = true
        if let networkID = config.bouncerNetworkID, caps.isEnabled("soju.im/bouncer-networks") {
            await write(IRCMessage(command: "BOUNCER", params: ["BIND", networkID]), gen)
        }
        await write(IRCMessage(command: "CAP", params: ["END"]), gen)
    }

    /// Records the SASL result. Returns false when the connection was torn
    /// down because SASL is required.
    private func saslCompleted(success: Bool, message: String, _ gen: Int) async -> Bool {
        saslDone = true
        emit(.saslFinished(success: success, account: success ? account : nil, message: message))
        if !success && config.saslRequired {
            await teardown(gen, reason: "SASL authentication failed: \(message)")
            return false
        }
        return true
    }

    private func handleSASL(_ message: IRCMessage, _ gen: Int) async {
        guard var authenticator = sasl, !saslDone else {
            // Outside an exchange we still track the account.
            if message.command == IRCNumeric.loggedIn, message.params.count >= 3 {
                account = message.params[2]
            } else if message.command == IRCNumeric.loggedOut {
                account = nil
            }
            return
        }
        let outcome = authenticator.handle(message)
        sasl = authenticator
        switch outcome {
        case .send(let lines):
            // If this was an abort (`AUTHENTICATE *`), the server answers 906.
            for line in lines { await write(line, gen) }
        case .loggedIn(let name):
            account = name
        case .loggedOut:
            account = nil
        case .mechanisms, .none:
            break
        case .succeeded(let text):
            guard await saslCompleted(success: true, message: text, gen) else { return }
            await finishNegotiationIfReady(gen)
        case .failed(let text):
            guard await saslCompleted(success: false, message: text, gen) else { return }
            await finishNegotiationIfReady(gen)
        }
    }

    // MARK: Inbound

    private func handleLine(_ line: String, _ gen: Int) async {
        guard gen == generation else { return }
        lastReceived = .now
        pingSentAt = nil
        // Lines still coming in, such as a backlog the server held while
        // the socket's buffer was full, give the answer more time.
        if let timeout = verification?.timeout { verification?.deadline = lastReceived + timeout }
        guard let message = IRCMessage(line: line) else { return }
        await process(message, gen)
    }

    private func process(_ message: IRCMessage, _ gen: Int) async {
        switch message.command {
        case "PING":
            await write(IRCMessage(command: "PONG", params: message.params), gen)
            return
        case "PONG":
            // Only the answer to the check's own PING passes it.
            if let verification, verification.isAnswered(by: message) {
                self.verification = nil
                emit(.connectionVerified)
            }
            if message.params.last?.hasPrefix(Self.pingTokenPrefix) == true { return }
        case "CAP":
            await handleCap(message, gen)
            return
        case "AUTHENTICATE":
            await handleSASL(message, gen)
            return
        case "BATCH":
            handleBatch(message)
            return
        case "ERROR":
            serverError = message.params.last ?? "Closing link"
        case IRCNumeric.welcome:
            // Registered without logging in (a server that doesn't do CAP,
            // so has no SASL): with a login that's required, it stops here,
            // before anything is joined.
            if config.sasl != nil, config.saslRequired, !saslDone {
                guard await saslCompleted(success: false, message: "The server does not support SASL", gen) else { return }
            }
            handleWelcome(message, gen)
        case IRCNumeric.isupport:
            if message.params.count >= 2 {
                let tokens = message.params.dropFirst().dropLast(message.params.count > 2 ? 1 : 0)
                isupport.apply(tokens)
                emit(.isupportChanged(isupport))
            }
        case IRCNumeric.nicknameInUse, IRCNumeric.erroneousNickname,
             IRCNumeric.nickCollision, IRCNumeric.unavailableResource:
            if !registered {
                await tryNextNick(message, gen)
            }
        case IRCNumeric.loggedIn, IRCNumeric.loggedOut, IRCNumeric.nickLocked,
             IRCNumeric.saslSuccess, IRCNumeric.saslFail, IRCNumeric.saslTooLong,
             IRCNumeric.saslAborted, IRCNumeric.saslAlready, IRCNumeric.saslMechanisms:
            await handleSASL(message, gen)
        case "NICK":
            if let source = message.source, let newNick = message.params.first,
               isupport.caseMapping.equal(source.nick, currentNick)
            {
                currentNick = newNick
                emit(.nickChanged(newNick))
            }
        case "ACCOUNT":
            if let source = message.source, isupport.caseMapping.equal(source.nick, currentNick),
               let name = message.params.first
            {
                account = name == "*" ? nil : name
            }
        default:
            break
        }
        guard gen == generation else { return }

        let batch = outermostBatch(for: message)
        if message.command == "PRIVMSG" {
            replyToCTCP(message, batch: batch)
        }
        emit(.message(message, batch: batch))
    }

    // MARK: Batches

    private func handleBatch(_ message: IRCMessage) {
        guard let reference = message.params.first, reference.count > 1 else { return }
        let id = String(reference.dropFirst())
        if reference.hasPrefix("+") {
            let batch = IRCBatch(
                id: id,
                type: message.param(1) ?? "",
                params: Array(message.params.dropFirst(2)),
                parentID: message.batchID,
                tags: message.tags
            )
            batches[id] = batch
            emit(.batchStarted(batch))
        } else if reference.hasPrefix("-"), let batch = batches.removeValue(forKey: id) {
            emit(.batchEnded(batch))
        }
    }

    private func outermostBatch(for message: IRCMessage) -> IRCBatch? {
        guard let id = message.batchID, var batch = batches[id] else { return nil }
        var hops = 0
        while let parentID = batch.parentID, let parent = batches[parentID], hops < 32 {
            batch = parent
            hops += 1
        }
        return batch
    }

    private func depth(of batch: IRCBatch) -> Int {
        var depth = 0
        var current = batch
        while let parentID = current.parentID, let parent = batches[parentID], depth < 32 {
            current = parent
            depth += 1
        }
        return depth
    }

    // MARK: CTCP

    private func replyToCTCP(_ message: IRCMessage, batch: IRCBatch?) {
        guard config.respondsToCTCP,
              batch == nil,
              message.params.count >= 2,
              let ctcp = CTCP.parse(message.params[1]),
              ctcp.command != "ACTION",
              let source = message.source,
              !source.nick.isEmpty,
              !isupport.caseMapping.equal(source.nick, currentNick)
        else { return }
        // Don't answer replayed history (bouncer playback without batches).
        if let time = message.serverTime, Date().timeIntervalSince(time) > 60 { return }

        let reply: String?
        switch ctcp.command {
        case "VERSION": reply = config.versionReply
        case "PING": reply = ctcp.argument
        case "TIME": reply = Self.ctcpTime()
        case "CLIENTINFO": reply = "ACTION CLIENTINFO PING TIME VERSION"
        default: return
        }

        // At most 3 automatic replies per 10 seconds.
        let now = ContinuousClock.now
        ctcpReplyTimes.removeAll { now - $0 > .seconds(10) }
        guard ctcpReplyTimes.count < 3 else { return }
        ctcpReplyTimes.append(now)

        enqueue(IRCMessage(command: "NOTICE", params: [source.nick, CTCP.encode(ctcp.command, reply)]))
    }

    private static func ctcpTime() -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "EEE, dd MMM yyyy HH:mm:ss Z"
        return formatter.string(from: Date())
    }

    // MARK: Keepalive

    private var keepsAlive: Bool { config.pingInterval > .zero && config.pingTimeout > .zero }

    private func startPingTimer(_ gen: Int) {
        pingTask?.cancel()
        pingTask = nil
        guard keepsAlive || verification != nil else { return }
        pingTask = Task { [weak self] in
            while true {
                guard let deadline = await self?.pingDeadline(gen) else { return }
                do { try await Task.sleep(until: deadline, clock: .continuous) } catch { return }
                await self?.pingTick(gen)
            }
        }
    }

    private func pingDeadline(_ gen: Int) -> ContinuousClock.Instant? {
        guard gen == generation, registered else { return nil }
        var deadlines: [ContinuousClock.Instant] = []
        if let verification { deadlines.append(verification.deadline) }
        if keepsAlive { deadlines.append(pingSentAt.map { $0 + config.pingTimeout } ?? lastReceived + config.pingInterval) }
        return deadlines.min()
    }

    /// Stops the keepalive until ``verifyConnection(within:)`` starts it
    /// again: for when iOS suspends Vela with the connection open. Its
    /// timer would otherwise fire the moment Vela runs again, minutes
    /// late, and could end the connection for a PING that went out just
    /// before the suspension, with no time to answer. Lines are still read
    /// and the server's PINGs answered whenever Vela runs.
    public func pauseKeepalive() {
        pingTask?.cancel()
        pingTask = nil
    }

    /// Checks that the connection still works, as after iOS suspended Vela
    /// with it open: sends a PING and starts the keepalive again. Only the
    /// answer to that PING passes, reported as `.connectionVerified`, since
    /// the lines that come first, an older PING's answer among them, may
    /// have waited in the socket since before the connection died. (A
    /// server that doesn't echo PING tokens passes with any PONG that
    /// carries none of Vela's.) Each line that arrives gives the answer
    /// `timeout` more, so a backlog still coming in isn't taken for a dead
    /// connection. With no answer in time, the connection ends as a ping
    /// timeout does. Does nothing until registered.
    public func verifyConnection(within timeout: Duration) async {
        guard registered, timeout > .zero else { return }
        let gen = generation
        let now = ContinuousClock.now
        pingCounter += 1
        let token = "\(Self.pingTokenPrefix)\(pingCounter)"
        verification = Verification(token: token, timeout: timeout, deadline: now + timeout)
        // The keepalive's PING too: one sent before the suspension is
        // forgotten, and the keepalive waits for this one.
        pingSentAt = now
        await write(IRCMessage(command: "PING", params: [token]), gen)
        guard gen == generation else { return }
        startPingTimer(gen)
    }

    /// Checks now that the connection still works, rather than at the next
    /// keepalive: sends a PING, and unless something (anything) arrives
    /// within `timeout`, tears the connection down as a ping timeout does.
    /// For when the network changes under it (Wi-Fi to cellular, a VPN): a
    /// connection on an interface that's gone otherwise goes quiet until
    /// the keepalive gives up, minutes later. A PING already waiting is
    /// given `timeout` from now if that's sooner.
    public func checkConnection(within timeout: Duration) async {
        guard registered, timeout > .zero, config.pingTimeout > .zero else { return }
        let gen = generation
        let now = ContinuousClock.now
        // The deadline is `pingSentAt + pingTimeout`: back-dated, a PING
        // sent now times out after `timeout`.
        let sent = now - max(.zero, config.pingTimeout - timeout)
        if let pending = pingSentAt {
            if pending <= sent { return }
            pingSentAt = sent
        } else {
            pingSentAt = sent
            pingCounter += 1
            await write(IRCMessage(command: "PING", params: ["\(Self.pingTokenPrefix)\(pingCounter)"]), gen)
        }
        guard gen == generation else { return }
        startPingTimer(gen)
    }

    private func pingTick(_ gen: Int) async {
        guard gen == generation else { return }
        let now = ContinuousClock.now
        if let verification, now >= verification.deadline {
            let seconds = Int((now - lastReceived).components.seconds)
            await teardown(gen, reason: "Ping timeout (\(seconds) seconds)")
            return
        }
        guard keepsAlive else { return }
        if let sent = pingSentAt {
            if now - sent >= config.pingTimeout {
                let seconds = Int((now - lastReceived).components.seconds)
                await teardown(gen, reason: "Ping timeout (\(seconds) seconds)")
            }
        } else if now - lastReceived >= config.pingInterval {
            pingSentAt = now
            pingCounter += 1
            await write(IRCMessage(command: "PING", params: ["\(Self.pingTokenPrefix)\(pingCounter)"]), gen)
        }
    }

    // MARK: Outbound

    /// Queues without waiting for the write (used from the read loop).
    private func enqueue(_ message: IRCMessage) {
        outbox.append(Outbound(message: message, completion: nil))
        startPumpIfNeeded()
    }

    private func startPumpIfNeeded() {
        guard pumpTask == nil, registered, !outbox.isEmpty else { return }
        let gen = generation
        pumpTask = Task { [weak self] in
            await self?.runPump(gen)
        }
    }

    private func runPump(_ gen: Int) async {
        while gen == generation, registered, !outbox.isEmpty {
            if let wait = takeFloodToken() {
                do { try await Task.sleep(for: wait) } catch { break }
                continue
            }
            guard gen == generation, !outbox.isEmpty else { break }
            let item = outbox.removeFirst()
            await write(item.message, gen, queued: true)
            item.completion?.resume()
        }
        if gen == generation {
            pumpTask = nil
        }
    }

    /// Takes a token, or returns how long to wait for one.
    private func takeFloodToken() -> Duration? {
        let policy = config.floodPolicy
        guard !policy.isDisabled else { return nil }
        let now = ContinuousClock.now
        let elapsed = now - floodLastRefill
        floodTokens = min(Double(policy.burst), floodTokens + elapsed / policy.interval)
        floodLastRefill = now
        if floodTokens >= 1 {
            floodTokens -= 1
            return nil
        }
        return policy.interval * (1 - floodTokens)
    }

    /// Writes immediately (protocol traffic bypasses flood control). On
    /// failure the connection is torn down.
    private func write(_ message: IRCMessage, _ gen: Int, queued: Bool = false) async {
        guard gen == generation, let transport else { return }
        guard let prepared = queued ? prepareForWire(message) : message else { return }
        do {
            try await transport.send(prepared.serialized)
            emit(.sent(Self.redacted(prepared)))
        } catch {
            guard gen == generation else { return }
            // While logging in, a server that turns the login down by
            // hanging up fails what's being sent too, and what it said is
            // still to be read: how the reading ends says which it was
            // (`connectionEnded`). The wait is for a reader that never ends.
            if sasl != nil, !saslDone, !quitting {
                let reason = Self.describe(error)
                Task { [weak self] in
                    try? await Task.sleep(for: .seconds(2))
                    await self?.teardown(gen, reason: reason)
                }
                return
            }
            await teardown(gen, reason: Self.describe(error))
        }
    }

    /// Drops tags the server can't accept given the enabled capabilities.
    private func prepareForWire(_ message: IRCMessage) -> IRCMessage? {
        var message = message
        if !caps.isEnabled("message-tags") {
            if message.command == "TAGMSG" { return nil }
            message.tags = message.tags.filter { !$0.key.hasPrefix("+") }
        }
        if !caps.isEnabled("labeled-response") {
            message.tags.removeValue(forKey: "label")
        }
        return message
    }

    static func redacted(_ message: IRCMessage) -> IRCMessage {
        var copy = message
        switch message.command {
        case "PASS":
            copy.params = message.params.map { _ in "********" }
        case "AUTHENTICATE":
            if let first = message.params.first,
               !["+", "*", "PLAIN", "EXTERNAL"].contains(first.uppercased())
            {
                copy.params = ["********"]
            }
        case "OPER":
            if message.params.count >= 2 {
                copy.params[1] = "********"
            }
        default:
            break
        }
        return copy
    }

    static func describe(_ error: any Error) -> String {
        if let localized = error as? LocalizedError, let description = localized.errorDescription {
            return description
        }
        return error.localizedDescription
    }
}
