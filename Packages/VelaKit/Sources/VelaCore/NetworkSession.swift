// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Observation
import VelaIRC
import VelaStore

/// What a session needs from its owner (the `AppModel` in the app, a fake in tests).
@MainActor
public protocol SessionHost: AnyObject {
    func clientConfig(for session: NetworkSession) -> IRCClientConfig
    /// Why `session` can't log in as it connects, before it tries: its
    /// login needs a password this device doesn't have
    /// (``LoginRefusal/passwordMissing``). Optional: nil.
    func missingLogin(for session: NetworkSession) -> LoginRefusal?
    func isBufferVisible(_ id: BufferID) -> Bool
    func activeBuffer(in session: NetworkSession) -> BufferModel?
    func session(_ session: NetworkSession, didReceiveNotable line: ChatLine, in buffer: BufferModel)
    func session(_ session: NetworkSession, didUpdateBouncerNetworks networks: [BouncerNetwork])
    /// `session` logged straight in to one of a soju bouncer's networks
    /// (`NetworkSession.isBoundByLogin`). Optional.
    func sessionIsBoundByLogin(_ session: NetworkSession)
    func sessionDidChangeConfig(_ session: NetworkSession)
    func sessionDidChangeUnreadCounts(_ session: NetworkSession)
    /// The connection changed: its state, or whether Vela means to be
    /// connected (``NetworkSession/expectsConnection``). Optional.
    func sessionDidChangeConnection(_ session: NetworkSession)
    /// A channel or conversation was opened: joined, messaged, reopened or
    /// restored at launch. Optional.
    func session(_ session: NetworkSession, didOpen buffer: BufferModel)
    /// You sent a message from the composer (not a command). Optional.
    func session(_ session: NetworkSession, didSendComposerMessageIn buffer: BufferModel)
    /// A line was added to `buffer` (live or replayed, never one loaded
    /// from the database), for chat logs. Optional.
    func session(_ session: NetworkSession, didAdd line: ChatLine, to buffer: BufferModel)
    /// `line` was deleted (IRCv3 `REDACT`) by `nick`, for chat logs. Optional.
    func session(_ session: NetworkSession, didRedact line: ChatLine, by nick: String?, reason: String?, at time: Date, isHistory: Bool, in buffer: BufferModel)
    var behavior: SessionBehavior { get }
    /// Whether messages are saved to and loaded from the database
    /// (`history.save`). Read for every line, so keep it cheap. Optional:
    /// hosts that don't say save and load, as Vela always used to.
    var historyStorage: HistoryStorage { get }
    /// Where messages just written to the database go (Spotlight's index
    /// of messages), read once per batch written. Optional: nil.
    var savedMessagesSink: (any SavedMessagesSink)? { get }
    /// A channel is being removed or a conversation closed
    /// (``NetworkSession/close(_:)``), still in the list, where its tab's
    /// neighbors can be found. Optional.
    func session(_ session: NetworkSession, willClose buffer: BufferModel)
    /// A channel was removed or a conversation closed (``NetworkSession/close(_:)``).
    /// Optional.
    func session(_ session: NetworkSession, didClose buffer: BufferModel)
    /// Someone mentioned you in a channel (`line` is a highlight) while you
    /// weren't looking at it, or a bouncer replayed such a line from after
    /// where you'd read: for Activity. Muted channels and
    /// `notifications.highlights` don't change what's told. Never for your
    /// own lines, private messages or the server console. Optional.
    func session(_ session: NetworkSession, didReceiveActivity line: ChatLine, in buffer: BufferModel, reason: ActivityReason, matchedWord: String?)
    /// A channel was read up to `time` (``NetworkSession/markRead(_:)`` and
    /// ``NetworkSession/markRead(_:upTo:)``), even when its counts were
    /// already clear: Activity marks its mentions up to then read. Optional.
    func session(_ session: NetworkSession, didMarkRead buffer: BufferModel, upTo time: Date)
    /// What's hidden in every channel and private conversation: the word
    /// filter (`chat.hiddenWords`) and the messages hidden by hand. Read
    /// for every line, so keep it cheap. Optional: nothing.
    var lineHiding: LineHiding { get }
    /// Someone on `session` was just ignored (`hiding` holds the network's
    /// masks now): their mentions leave Activity. Optional.
    func session(_ session: NetworkSession, didIgnore hiding: LineHiding)
}

/// User preferences that influence protocol behavior.
nonisolated public struct SessionBehavior: Sendable, Equatable {
    public var autoReconnect = true
    public var sendTypingIndicators = true
    public var highlightWords: [String] = []
    /// A reply (IRCv3 `+draft/reply`) to one of your messages in a channel
    /// is a mention (`highlight.replies`).
    public var highlightReplies = true
    public var scrollbackInMemory = 1000
    public var historyFetchLimit = 100
    /// How bans and quiets mask a nick (`moderation.banMask`).
    public var banMaskStyle: BanMaskStyle = .host
    /// The reason kicks give when none is typed (`moderation.kickReason`).
    public var defaultKickReason = ""

    public init() {}
}

/// A network advertised by a soju bouncer (`soju.im/bouncer-networks`).
nonisolated public struct BouncerNetwork: Identifiable, Hashable, Sendable {
    public var id: String
    public var attributes: [String: String]
    public var name: String { attributes["name"] ?? attributes["host"] ?? id }
    public var state: String? { attributes["state"] }
}

/// One IRC connection and all of its buffers.
@Observable
public final class NetworkSession: Identifiable {
    public nonisolated let id: UUID
    public internal(set) var config: NetworkConfig
    public internal(set) var connectionState: IRCConnectionState = .disconnected
    public internal(set) var nick: String
    public internal(set) var isupport = ISupport()
    public internal(set) var capabilities: Set<String> = []
    public private(set) var account: String?
    public private(set) var isAway = false
    public private(set) var lastError: String?
    public let serverBuffer: BufferModel
    /// Channels, then queries, each in display order (see `sortOrder`).
    public internal(set) var buffers: [BufferModel] = []
    public private(set) var bouncerNetworks: [BouncerNetwork] = []

    /// Global highlight words come from the host, so the matchers are made
    /// again when it's set (a session is made before it has one).
    @ObservationIgnored public weak var host: SessionHost? {
        didSet { rebuildMatchers() }
    }
    @ObservationIgnored private let database: VelaDatabase?
    @ObservationIgnored private let transportFactory: (@Sendable (IRCClientConfig) -> any IRCTransport)?
    @ObservationIgnored private(set) var client: IRCClient?
    @ObservationIgnored private var eventTask: Task<Void, Never>?
    @ObservationIgnored private(set) var reconnectTask: Task<Void, Never>?
    @ObservationIgnored private var typingSweepTask: Task<Void, Never>?
    @ObservationIgnored private var flushTask: Task<Void, Never>?
    @ObservationIgnored private var reconnectAttempt = 0
    @ObservationIgnored private var userRequestedDisconnect = false
    /// A connection was asked for (by you or by auto-connect) and you
    /// haven't disconnected since.
    @ObservationIgnored private var wantsConnection = false
    /// The newest request to connect (`IRCClient.connect(with:request:)`),
    /// until the client takes it up. What the client reports meanwhile is
    /// from a connection that request replaces, or one that had ended
    /// already, so it's ignored: an earlier try's "Connection refused",
    /// say, isn't why this one failed (Quick Connect would report it as
    /// that), and its reconnect would try the old address again.
    @ObservationIgnored private(set) var pendingConnect: Int?
    /// The settings of the connection asked for last, until it ends or you
    /// disconnect: asking again with the same ones, before the session has
    /// heard how it went (the network coming back, waking), changes
    /// nothing, rather than starting over.
    @ObservationIgnored private var requestedConfig: IRCClientConfig?
    @ObservationIgnored private var connectedAt: Date?
    /// The name the server gave itself when you connected (the source of
    /// its welcome), such as `tantalum.libera.chat`. Kept across
    /// reconnects; see ``serverNames``.
    @ObservationIgnored public private(set) var serverName: String?
    @ObservationIgnored var bufferIndex: [String: BufferModel] = [:]
    /// The server's read marker for each channel and conversation, by
    /// folded name (`draft/read-marker`): how far it knows they're read.
    @ObservationIgnored var serverReadMarkers: [String: Date] = [:]
    /// Buffers on screen whose read marker goes to the server shortly, as
    /// lines arrive in them (`keepReadMarkerCurrent(for:)`).
    @ObservationIgnored var pendingReadMarkers: Set<String> = []
    @ObservationIgnored private var pendingNames: [String: [String: Member]] = [:]
    @ObservationIgnored private var historyBatches: [String: HistoryBatch] = [:]
    /// The message being handled came in a batch of older history, asked
    /// for by scrolling up: it never counts as unread.
    @ObservationIgnored private var handlingOlderHistory = false
    /// The message being handled came in a catch-up's page, which brings
    /// what's newer than this as missed: older lines (the last page reaches
    /// back past it) were there before, and never count as unread.
    @ObservationIgnored private var handlingCatchUpFloor: Date?
    /// The message being handled came in this history batch (its id): its
    /// lines keep the server's order among lines stamped alike.
    @ObservationIgnored private var handlingPage: String?
    /// Buffers a history page's lines are landing in, out of sight until
    /// the page ends (``BufferModel/stageLines()``).
    @ObservationIgnored private var stagedBuffers: [BufferModel] = []
    /// CHATHISTORY commands sent and not answered yet, oldest first: a
    /// server answers a connection's commands in order (see
    /// NetworkSession+CatchUp.swift).
    @ObservationIgnored var historyRequests: [PendingHistory] = []
    /// The last ``PendingHistory/serial`` given.
    @ObservationIgnored var nextHistorySerial: UInt64 = 0
    /// The latest CHATHISTORY command on its way out; each waits for the
    /// one before, so they go in the order asked.
    @ObservationIgnored var historySends: Task<Void, Never>?
    /// How long a CHATHISTORY command, once sent, waits for an answer.
    @ObservationIgnored var historyAnswerTimeout: Duration = .seconds(60)
    /// Conversations whose older history the server couldn't send this
    /// connection (folded names): scrolling up stops asking it until Vela
    /// connects again.
    @ObservationIgnored var serverHistoryUnavailable: Set<String> = []
    /// Cleared when the server says it can't list conversations (TARGETS):
    /// it isn't asked again while Vela runs.
    @ObservationIgnored var asksForMissedConversations = true
    /// Private conversations closed while Vela runs, with the newest message
    /// each had (folded names): TARGETS doesn't open one again unless
    /// there's something newer.
    @ObservationIgnored var closedConversations: [String: Date] = [:]
    /// Conversations catching up after connecting, by folded name.
    @ObservationIgnored var catchingUp: [String: CatchUp] = [:]
    /// Conversations whose next catch-up page waits its turn, by folded
    /// name (``catchUpPagesAtOnce``).
    @ObservationIgnored var catchUpQueue: [String] = []
    /// Pages from `catchUpQueue` sent and not answered yet.
    @ObservationIgnored var catchUpPagesSent = 0
    /// The last ``CatchUp/id`` given.
    @ObservationIgnored var nextCatchUpID: UInt64 = 0
    /// Who messaged you while you were away (`CHATHISTORY TARGETS`): what
    /// was asked and what the answer has named so far.
    @ObservationIgnored var missedConversations: MissedConversations?
    /// The Dock badge and other unread totals are due an update (replayed
    /// history updates them a few times a second, not once a line).
    @ObservationIgnored private var unreadCountsChangeScheduled = false
    @ObservationIgnored private var bouncerBatchIDs: Set<String> = []
    @ObservationIgnored private var lastTypingSent: [BufferID: (state: TypingState, at: Date)] = [:]
    @ObservationIgnored private var pendingRecords: [MessageRecord] = []
    /// The latest database write; each waits for the one before (see
    /// `writeBuffer`).
    @ObservationIgnored private var bufferWrites: Task<Void, Never>?
    /// The newest message received since launch, in any buffer (see
    /// ``catchUpPoint(for:received:readAt:)``).
    @ObservationIgnored private(set) var newestReceivedAt: Date?
    /// Channels Vela sent PART for (removed, or parted on a bouncer after
    /// connecting) whose PART the server hasn't confirmed yet (folded
    /// names). A bouncer's join into one meanwhile is ignored, and what was
    /// said in a removed one is dropped, so neither can open it again.
    @ObservationIgnored var partingChannels: Set<String> = []
    /// Channels you rejoined or reopened while disconnected from a bouncer
    /// (folded names), joined after connecting: Vela doesn't send JOINs to
    /// bouncers otherwise, and the bouncer may have left them.
    @ObservationIgnored var pendingJoins: Set<String> = []
    /// Channels Vela joins again by itself as this connection starts (folded
    /// names): their JOIN comes quietly (NetworkSession+Rejoins.swift).
    @ObservationIgnored var quietRejoins: Set<String> = []
    /// On ZNC, the channels in your list Vela expects it to join Vela into
    /// as this connection starts (folded names, in list order), until its
    /// joins are all in: Vela joins the ones it didn't itself
    /// (NetworkSession+Rejoins.swift).
    @ObservationIgnored var expectedBouncerJoins: [String] = []
    /// The token of the PING whose answer comes after ZNC's joins.
    @ObservationIgnored var bouncerJoinsMarker: String?
    @ObservationIgnored var bouncerJoinsMarkerCount = 0
    /// Channels joined quietly whose topic hasn't come yet (folded names):
    /// it shows only if it isn't the one Vela knew.
    @ObservationIgnored var quietJoinTopics: Set<String> = []
    /// Channels a connection that registered was in when it ended, and
    /// since when (folded names), until each is joined again: for the note
    /// a channel rejoined quietly gets when what was missed can't be
    /// fetched. Empty until a connection this run ends, so a launch has
    /// none.
    @ObservationIgnored var lostAt: [String: Date] = [:]
    /// The time ``lostAt`` and the note count with. Tests move it.
    @ObservationIgnored var gapClock: () -> Date = Date.init
    /// Channels you asked for the modes of with `/mode` (folded names),
    /// until the creation time that ends the answer. Only these answers
    /// show: a bouncer replays the same numerics on its own.
    @ObservationIgnored private var modeQueries: Set<String> = []
    /// Channel lists asked for by Find Channels and Discover, answered in
    /// order (see NetworkSession+ChannelList.swift).
    @ObservationIgnored var channelListRequests: [ChannelListRequest] = []
    /// How long a channel list may take before Vela stops waiting for it:
    /// some networks hold LIST for a minute after you connect.
    @ObservationIgnored var channelListTimeout: Duration = .seconds(75)
    /// Detaches sent to the bouncer and not yet confirmed, by folded name
    /// (see NetworkSession+Bouncer.swift).
    @ObservationIgnored var detachRequests: [String: DetachRequest] = [:]
    /// How long a detach waits for the bouncer to confirm it before Vela
    /// says it didn't work.
    @ObservationIgnored var detachTimeout: Duration = .seconds(10)
    /// Until when the bouncer's service (`*status`, `BouncerServ`) is
    /// answering a detach: its replies go to the server console instead of
    /// opening a conversation.
    @ObservationIgnored var serviceRepliesUntil: Date?
    /// The auto-join entries of channels you left on a network without a
    /// bouncer, and where they were (folded names). Joining puts each back.
    @ObservationIgnored var leftAutoJoin: [String: LeftAutoJoin] = [:]
    /// Detached channels taken out of the list (Hide Channel), in the order
    /// they were hidden. They're still on the bouncer; showing one (or
    /// opening it any other way) puts it back where it was.
    public internal(set) var hiddenChannels: [HiddenChannel] = []
    /// Where channel keys are read from. The app sets its own.
    @ObservationIgnored var keychain: Keychain = .shared
    @ObservationIgnored private(set) var highlightMatcher = HighlightMatcher(nick: "", words: [])
    /// The network's ignore masks (`NetworkConfig.ignoreMasks`), compiled
    /// once each time they change. Observed: the message list leaves out
    /// what someone just ignored said.
    public internal(set) var ignoreMatcher = IgnoreMatcher(masks: [])
    /// What the server said about who runs it (IRC `ADMIN`), asked for
    /// only when Report opens and kept for the session; lines arrive one by
    /// one (NetworkContacts.swift).
    public internal(set) var adminInfo: [String] = []
    public internal(set) var adminInfoState = AdminInfoState.notAsked
    @ObservationIgnored var adminWaiters: [CheckedContinuation<Void, Never>] = []
    /// The latest MOTD as it arrived, for Report to look through.
    @ObservationIgnored var motd: [String] = []
    /// CTCP requests you sent that haven't been answered yet.
    @ObservationIgnored var pendingCTCP: [PendingCTCPRequest] = []
    /// Lookups of someone's `user@host` (for a ban) waiting for USERHOST.
    @ObservationIgnored var userHostWaiters: [String: [CheckedContinuation<String?, Never>]] = [:]
    /// The folded nicks USERHOST was sent for, in order.
    @ObservationIgnored var userHostQueue: [String] = []
    /// How long a USERHOST lookup waits for its answer.
    @ObservationIgnored var userHostTimeout: Duration = .seconds(4)
    /// Why the server last turned away a JOIN, by folded channel name, for
    /// Quick Connect to explain (NetworkSession+JoinOutcome.swift).
    @ObservationIgnored public internal(set) var joinRefusals: [String: JoinRefusal] = [:]
    /// The nickname the server turned down while connecting (taken, or
    /// not allowed), for Quick Connect. Cleared when connecting again.
    @ObservationIgnored public internal(set) var registrationNickRefusal: NickRefusal?
    /// Why logging in to the account (SASL) didn't work while connecting,
    /// for Quick Connect. Cleared when connecting again.
    @ObservationIgnored public internal(set) var loginRefusal: LoginRefusal?
    /// Whether this connection's server enabled `sasl`: it has logins to
    /// offer. Cleared when connecting again.
    @ObservationIgnored var offersLogin = false
    /// This connection logs in with a client certificate (SASL EXTERNAL).
    @ObservationIgnored private var logsInWithCertificate = false
    /// The connection stopped because the server didn't accept the login
    /// (or had none to offer), as every network with a login does rather
    /// than register without it. Vela doesn't connect again by itself
    /// (not after a delay, a network change or waking) until the login
    /// changes (``AppModel/updateNetwork(_:secrets:)``) or you connect
    /// or reconnect. The connection bubble and the console say so.
    public private(set) var stoppedAtLogin: LoginRefusal?
    /// Every nickname this network had was turned down while connecting:
    /// what to ask, until one is chosen (``answerNickRequest(_:)``). The
    /// conversation and the sidebar say so, and the connection waits for
    /// it; one that closes meanwhile isn't tried again until it's answered.
    public internal(set) var nickRequest: IRCNickRequest?
    /// Nicknames chosen this run, tried after the network's own (and its
    /// backups) when it connects again, before asking.
    @ObservationIgnored var chosenNicks: [String] = []

    public init(
        config: NetworkConfig,
        database: VelaDatabase?,
        transportFactory: (@Sendable (IRCClientConfig) -> any IRCTransport)? = nil
    ) {
        self.id = config.id
        self.config = config
        self.nick = config.nick
        self.database = database
        self.transportFactory = transportFactory
        self.serverBuffer = BufferModel(
            id: BufferID(networkID: config.id, foldedName: BufferID.serverBufferName),
            name: config.name,
            kind: .server
        )
        serverBuffer.selfNick = { [unowned self] in self.nick }
        rebuildMatchers()
    }

    // MARK: Derived state

    public var displayName: String {
        if !config.name.isEmpty { return config.name }
        return isupport.network ?? config.host
    }

    /// The names this network and its server go by, folded as the network
    /// compares nicks: the address you connect to, the server's own name,
    /// the network's name (yours for it, and the one it announces), and a
    /// bouncer's service (`*status`, BouncerServ). A line "from" one of
    /// these is the server or network talking, never a person: Catch Me Up
    /// and Recap leave such lines out of what they send to an AI model,
    /// which is never told a server's or network's name.
    public var serverNames: Set<String> {
        let names = [config.host, serverName, config.name, isupport.network, bouncerServiceNick]
        return Set(names.compactMap { name in
            guard let name = name?.trimmingCharacters(in: .whitespaces), !name.isEmpty else { return nil }
            return fold(name)
        })
    }

    public var isConnected: Bool { connectionState == .connected }

    /// Not connected, but a connection is on its way: connecting or
    /// registering, or disconnected with one due on its own (an auto-connect
    /// network Vela was just launched with, or a retry after a drop). Not
    /// one stopped at a login the server turned down (``stoppedAtLogin``).
    public var isAwaitingConnection: Bool {
        switch connectionState {
        case .connecting, .registering: true
        case .connected: false
        case .disconnected: !userRequestedDisconnect && stoppedAtLogin == nil && (config.autoConnect || reconnectTask != nil)
        }
    }

    /// Whether Vela means to be connected to this network: it connects
    /// automatically, or it was connected (or asked to connect) since Vela
    /// started, and you haven't disconnected it since. Disconnecting for
    /// sleep or when Vela quits counts as disconnecting. Waiting to
    /// reconnect after a dropped connection doesn't.
    public var expectsConnection: Bool {
        !userRequestedDisconnect && (config.autoConnect || wantsConnection)
    }

    /// Soju "control" connection that lists bouncer networks rather than chatting.
    public var isBouncerControl: Bool {
        config.bouncerKind == .soju && config.parentNetworkID == nil && config.bouncerNetworkID == nil
    }

    public var allBuffers: [BufferModel] { [serverBuffer] + buffers }

    public var channels: [BufferModel] { buffers.filter { $0.kind == .channel } }
    public var queries: [BufferModel] { buffers.filter { $0.kind == .query } }

    public var totalUnread: Int { allBuffers.reduce(0) { $0 + ($1.isMuted ? 0 : $1.unreadCount) } }
    public var totalHighlights: Int { allBuffers.reduce(0) { $0 + $1.highlightCount } }

    public func buffer(named name: String) -> BufferModel? {
        bufferIndex[fold(name)]
    }

    /// The account Vela knows the person whose case-folded nick is `key` is
    /// logged in to, from a channel you share with them (`extended-join`,
    /// `account-notify`): for a private conversation's `{account}`. A
    /// lookup by nick in each channel, read without observing anything, so
    /// a row can ask in its body.
    public func knownAccount(forFoldedNick key: String) -> String? {
        for buffer in _buffers where buffer.kind == .channel {
            if let account = buffer.member(foldedNick: key)?.account { return account }
        }
        return nil
    }

    public func buffer(id: BufferID) -> BufferModel? {
        if id == serverBuffer.id { return serverBuffer }
        return bufferIndex[id.foldedName]
    }

    public func supports(_ capability: String) -> Bool { capabilities.contains(capability) }

    public var supportsChatHistory: Bool {
        supports("draft/chathistory") || supports("chathistory")
    }

    public var supportsClientTags: Bool {
        guard supports("message-tags") else { return false }
        return true
    }

    public func allowsClientTag(_ tag: String) -> Bool {
        guard supportsClientTags else { return false }
        guard let deny = isupport.tokens["CLIENTTAGDENY"] else { return true }
        let rules = deny.split(separator: ",").map(String.init)
        let bare = tag.hasPrefix("+") ? String(tag.dropFirst()) : tag
        var allowed = true
        for rule in rules {
            if rule == "*" { allowed = false }
            else if rule == "-\(bare)" { allowed = true }
            else if rule == bare { allowed = false }
        }
        return allowed
    }

    public var supportsReactions: Bool { allowsClientTag("+draft/react") }
    public var supportsReplies: Bool { allowsClientTag("+draft/reply") }
    public var supportsTyping: Bool { allowsClientTag("+typing") }
    /// Whether others' typing can reach us, once a connection has settled:
    /// the server (or the bouncer in between) passes message tags on, and
    /// allows typing's. The conversation keeps room for the typing line by
    /// it, so it doesn't follow each step of connecting (the tags come
    /// before the line that says which are refused), and it keeps the last
    /// connection's answer while there's none. IRC has no way for one
    /// channel to say it differs from its network.
    public internal(set) var receivesTyping = false
    @ObservationIgnored private var typingSupportTask: Task<Void, Never>?

    /// The server said what it supports: `receivesTyping` follows once it's
    /// been quiet about it for a second.
    private func typingSupportMayHaveChanged() {
        typingSupportTask?.cancel()
        typingSupportTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled, let self, self.isConnected else { return }
            if self.receivesTyping != self.supportsTyping { self.receivesTyping = self.supportsTyping }
        }
    }

    public var supportsRedaction: Bool { supports("draft/message-redaction") }

    // MARK: Lifecycle

    /// Restores buffers known from previous runs (offline, unjoined).
    /// Detached channels come back detached, and hidden ones stay out of
    /// the list (``hiddenChannels``). Once: a second call, or one that
    /// finishes after ``restoreBuffersNow()``, does nothing.
    public func restoreBuffers() async {
        guard let database, !hasRestoredBuffers else { return }
        guard let records = try? await database.buffers(networkID: id) else { return }
        applyRestoredBuffers(records)
    }

    /// ``restoreBuffers()`` at once, reading the store on the main thread:
    /// for a script that asks for conversations while Vela is launching,
    /// which Cocoa scripting can't wait for.
    public func restoreBuffersNow() {
        guard let database, !hasRestoredBuffers, let records = try? database.buffersNow(networkID: id) else { return }
        applyRestoredBuffers(records)
    }

    @ObservationIgnored private var hasRestoredBuffers = false
    /// The newest read position saved in the network's conversations, as
    /// they were restored: about when Vela was last there.
    @ObservationIgnored private(set) var savedReadPosition: Date?

    private func applyRestoredBuffers(_ records: [BufferRecord]) {
        guard !hasRestoredBuffers else { return }
        hasRestoredBuffers = true
        for record in records where record.kind != BufferKind.server.rawValue {
            let folded = fold(record.name)
            autoRejoin[folded] = record.autoRejoin
            if record.isHidden {
                hiddenChannels.append(HiddenChannel(record: record, id: BufferID(networkID: id, foldedName: folded)))
                continue
            }
            if let read = record.lastReadAt, read > .distantPast, read > (savedReadPosition ?? .distantPast) {
                savedReadPosition = read
            }
            let kind = BufferKind(rawValue: record.kind) ?? .channel
            let buffer = ensureBuffer(name: record.name, kind: kind, persist: false)
            buffer.isMuted = record.isMuted
            buffer.lastReadAt = record.lastReadAt
            buffer.sortOrder = record.sortOrder
            buffer.isDetached = kind == .channel && record.isDetached
            if let left = record.leftAutoJoin { leftAutoJoin[folded] = left }
        }
        sortBuffers()
        // An order synced while Vela wasn't running.
        applyConversationOrder()
    }

    @ObservationIgnored var autoRejoin: [String: Bool] = [:]
    /// Recent lines still loading from the store (``recentHistoryLoaded()``).
    private let historyLoads = PendingWork()

    public func connect() {
        userRequestedDisconnect = false
        wantsConnection = true
        reconnectTask?.cancel()
        reconnectTask = nil
        host?.sessionDidChangeConnection(self)
        guard connectionState == .disconnected, let host else { return }
        if let missing = host.missingLogin(for: self) {
            // Its login's password isn't on this device: it doesn't
            // connect without it, and says so once (not again for each
            // try while it's still missing).
            let alreadySaid = stoppedAtLogin == missing
            loginRefusal = missing
            stoppedAtLogin = missing
            lastError = missing.summary(network: displayName)
            if !alreadySaid { error(missing.explanation(network: displayName), in: serverBuffer) }
            host.sessionDidChangeConnection(self)
            return
        }
        var clientConfig = host.clientConfig(for: self)
        for chosen in chosenNicks where chosen.caseInsensitiveCompare(clientConfig.nick) != .orderedSame
            && !clientConfig.alternateNicks.contains(where: { $0.caseInsensitiveCompare(chosen) == .orderedSame }) {
            clientConfig.alternateNicks.append(chosen)
        }
        // This connection is on its way already: the session just hasn't
        // heard yet (the network coming back as it starts, say).
        guard clientConfig != requestedConfig else { return }
        nick = clientConfig.nick
        lastError = nil
        registrationNickRefusal = nil
        nickRequest = nil
        loginRefusal = nil
        offersLogin = false
        logsInWithCertificate = clientConfig.sasl == .external
        stoppedAtLogin = nil
        let client = self.client ?? makeClient(clientConfig)
        // Numbered, so a request still on its way (to the old address,
        // say) can't connect after this one, or keep it from connecting.
        let request = client.nextRequest()
        pendingConnect = request
        requestedConfig = clientConfig
        Task { await client.connect(with: clientConfig, request: request) }
    }

    private func makeClient(_ config: IRCClientConfig) -> IRCClient {
        let client = transportFactory.map { IRCClient(config: config, transportFactory: $0) } ?? IRCClient(config: config)
        self.client = client
        startEventLoop(client)
        return client
    }

    public func disconnect(reason: String? = nil) {
        userRequestedDisconnect = true
        wantsConnection = false
        nickRequest = nil
        reconnectTask?.cancel()
        reconnectTask = nil
        host?.sessionDidChangeConnection(self)
        guard let client else { return }
        // A connection asked for before this, still on its way, does
        // nothing when it arrives.
        let request = client.nextRequest()
        pendingConnect = nil
        requestedConfig = nil
        Task { await client.disconnect(reason: reason ?? "Vela — https://github.com/r3volution11/Vela-IRC", request: request) }
    }

    public func reconnect() {
        guard let client else {
            connect()
            return
        }
        userRequestedDisconnect = false
        wantsConnection = true
        // You asked: a login turned down is tried again.
        stoppedAtLogin = nil
        reconnectTask?.cancel()
        host?.sessionDidChangeConnection(self)
        let request = client.nextRequest()
        pendingConnect = nil
        requestedConfig = nil
        reconnectTask = Task { [weak self] in
            await client.disconnect(reason: "Reconnecting", request: request)
            try? await Task.sleep(for: .milliseconds(300))
            // Disconnecting meanwhile stops it (and cancels this, which
            // ends the wait at once).
            guard let self, self.wantsConnection else { return }
            self.connect()
        }
    }

    /// Answers ``nickRequest``: tries `nick`, on the connection that's
    /// waiting for it, or by connecting again if the server closed it
    /// meanwhile. Returns what's wrong with `nick` instead, in a sentence,
    /// when it can't be a nickname at all.
    @discardableResult
    public func answerNickRequest(_ nick: String) -> String? {
        let nick = nick.trimmingCharacters(in: .whitespaces)
        if let problem = Nickname.problem(nick) { return problem }
        nickRequest = nil
        registrationNickRefusal = nil
        if !chosenNicks.contains(where: { $0.caseInsensitiveCompare(nick) == .orderedSame }) { chosenNicks.append(nick) }
        info("Trying the nickname \(nick)…", in: serverBuffer)
        if connectionState == .registering, let client {
            Task { await client.chooseNick(nick) }
        } else {
            connect()
        }
        host?.sessionDidChangeConnection(self)
        return nil
    }

    /// Stops everything (used when a network is removed or the app quits).
    public func shutdown() {
        disconnect(reason: nil)
        flushPendingRecords()
        eventTask?.cancel()
        typingSweepTask?.cancel()
    }

    /// Network reachability changed or the Mac woke up. A network stopped
    /// at a login the server turned down waits for you.
    public func networkPathBecameAvailable() {
        guard connectionState == .disconnected, !userRequestedDisconnect, stoppedAtLogin == nil,
              config.autoConnect || reconnectTask != nil
        else { return }
        reconnectAttempt = 0
        connect()
    }

    /// How long a connection has to show it survived a network change.
    static let networkChangeCheck: Duration = .seconds(8)

    // MARK: Suspended with the connection open (iPhone and iPad)

    /// How long the server has to answer after Vela comes back from being
    /// suspended with the connection open, and after each line that comes
    /// in meanwhile. A phone's radio can take a second or two to wake, and
    /// on a weak signal a lost packet costs another second, then two, then
    /// four before TCP sends it again: 10 seconds covers that, and the
    /// answer usually comes in well under one. A dead connection is
    /// replaced after those 10 seconds, rather than when the keepalive
    /// gives up, minutes later.
    public static let resumeCheck: Duration = .seconds(10)
    /// ``resumeCheck``, shorter in tests.
    @ObservationIgnored var resumeCheckTimeout = NetworkSession.resumeCheck

    /// iOS suspended Vela with this connection open
    /// (`connection.keepOpenInBackground`), and it hasn't been checked
    /// since: what comes in until the server answers the check is what
    /// waited in the socket while Vela couldn't run. It counts as unread
    /// and goes in Activity as a live line does, but never notifies, as
    /// replayed history doesn't: you're opening Vela to read it.
    @ObservationIgnored private(set) var keptThroughSuspension = false {
        didSet { if !keptThroughSuspension { suspendedAt = nil } }
    }
    /// When iOS suspended Vela with this connection open, while
    /// ``keptThroughSuspension``: a connection found dead as Vela comes
    /// back counts as lost from then (``lostAt``).
    @ObservationIgnored private(set) var suspendedAt: Date?
    /// A connection that ends now, while it's checked after a suspension,
    /// connects again at once, without the backoff after a drop: it died
    /// while Vela couldn't run, and you're back.
    @ObservationIgnored private var reconnectsAtOnce = false

    /// iOS is about to suspend Vela with this connection open: the
    /// keepalive stops, so it can't end the connection the moment Vela
    /// runs again (``checkConnectionAfterSuspension()`` starts it again),
    /// and what's waiting is written to the history now, in case iOS
    /// closes Vela while it's suspended. If the connection turns out to
    /// have closed meanwhile, it waits for Vela to be back to connect
    /// again.
    public func stayConnectedWhileSuspended() {
        flushPendingRecords()
        guard connectionState != .disconnected else { return }
        suspendedAt = suspendedAt ?? gapClock()
        keptThroughSuspension = true
        if let client { Task { await client.pauseKeepalive() } }
    }

    /// Vela is back from being suspended with this connection open.
    /// - Connected, it checks at once with a PING (``resumeCheck``): with
    ///   an answer, it carries on as if Vela had never left, with what was
    ///   said meanwhile coming in from the socket. Without one, it
    ///   connects again.
    /// - Closed while Vela couldn't run (the server timed it out, or iOS
    ///   took the socket back), it connects again at once.
    /// - Still connecting, it goes on, and connects again at once if that
    ///   fails.
    ///
    /// Each follows **Reconnect automatically**, as waking from sleep does.
    public func checkConnectionAfterSuspension() {
        guard !userRequestedDisconnect else {
            keptThroughSuspension = false
            return
        }
        switch connectionState {
        case .connected:
            guard let client else { return }
            reconnectsAtOnce = true
            let timeout = resumeCheckTimeout
            Task { await client.verifyConnection(within: timeout) }
        case .connecting, .registering:
            keptThroughSuspension = false
            reconnectsAtOnce = true
        case .disconnected:
            keptThroughSuspension = false
            guard reconnectsAfterDrop else { return }
            reconnectAttempt = 0
            connect()
        }
    }

    /// A dropped connection is tried again: not one you disconnected, one
    /// stopped at a login or waiting for a nickname, or with **Reconnect
    /// automatically** off.
    private var reconnectsAfterDrop: Bool {
        !userRequestedDisconnect && stoppedAtLogin == nil && nickRequest == nil && (host?.behavior.autoReconnect ?? true)
    }

    /// The network changed (Wi-Fi to cellular, another Wi-Fi, a VPN): a
    /// connection made on the old one may be dead without knowing it. A
    /// connected session checks at once, and reconnects (catching up on
    /// what it missed) unless the server answers within
    /// `networkChangeCheck`. A disconnected one connects, as when the
    /// network comes back.
    public func networkPathChanged() {
        if connectionState == .connected, let client {
            Task { await client.checkConnection(within: Self.networkChangeCheck) }
        } else {
            networkPathBecameAvailable()
        }
    }

    public func updateConfig(_ newConfig: NetworkConfig) {
        let needsReconnect = newConfig.host != config.host || newConfig.port != config.port
            || newConfig.useTLS != config.useTLS || newConfig.nick != config.nick
            || newConfig.saslKind != config.saslKind || newConfig.saslAccount != config.saslAccount
        let reordered = newConfig.conversationOrder != config.conversationOrder
        config = newConfig
        serverBuffer.name = displayName
        rebuildMatchers()
        if reordered { applyConversationOrder() }
        if needsReconnect && connectionState != .disconnected { reconnect() }
    }

    // MARK: Event loop

    private func startEventLoop(_ client: IRCClient) {
        eventTask?.cancel()
        eventTask = Task { [weak self] in
            for await event in client.events {
                guard let self else { return }
                self.handle(event)
            }
        }
    }

    func handle(_ event: IRCClientEvent) {
        if case .requestTaken(let request) = event {
            if let pending = pendingConnect, request >= pending { pendingConnect = nil }
            return
        }
        // Until the client takes up the newest connection asked for, what
        // it says is about one that's over (or that this one replaces).
        // The session asked only once disconnected, so it stays as it
        // was: the new connection's own news comes next.
        guard pendingConnect == nil else { return }
        switch event {
        case .requestTaken:
            break
        case .stateChanged(let state):
            // Disconnecting comes as this and then `.disconnected`, with its
            // reason, right after. The session takes it from the second, all
            // at once: disconnected any sooner, a Try Again could connect in
            // between, and the old connection's reason (with no login
            // refusal, which connecting clears) would land on the new one.
            guard state != .disconnected else { break }
            connectionState = state
            if state == .connecting {
                info("Connecting to \(config.host):\(config.port)\(config.useTLS ? " (TLS)" : "")…", in: serverBuffer)
            }
            host?.sessionDidChangeConnection(self)
        case .disconnected(let reason):
            // Before the channels below are marked as not joined.
            connectionEnded(wasRegistered: connectedAt != nil)
            connectionState = .disconnected
            connectedAt = nil
            // Asking again with the same settings connects again.
            requestedConfig = nil
            failChannelLists("\(displayName) disconnected.")
            for buffer in buffers where buffer.kind == .channel {
                buffer.isJoined = false
                buffer.removeAllMembers()
            }
            historyBatches.values.forEach { $0.buffer?.isLoadingHistory = false }
            historyBatches = [:]
            catchUpsInterrupted()
            partingChannels = []
            modeQueries = []
            requeueUnconfirmedDetaches()
            if nickRequest != nil {
                // Still waiting for a nickname: the question stays, and
                // answering it connects again.
                lastError = reason
                info("Disconnected while waiting for a nickname. Choose one to connect again.", in: serverBuffer)
            } else if let refusal = loginRefusal {
                // It stopped at the login (the server's words are just
                // above): said plainly, with how to fix it, and it waits
                // for you rather than trying again in a loop.
                stoppedAtLogin = refusal
                lastError = refusal.summary(network: displayName)
                error(refusal.explanation(network: displayName), in: serverBuffer)
            } else if let reason {
                lastError = reason
                error("Disconnected: \(reason)", in: serverBuffer)
            } else {
                info("Disconnected", in: serverBuffer)
            }
            // Only the console says so: the channels have the connection
            // bubble, and are rejoined quietly.
            let droppedWhileSuspended = keptThroughSuspension
            keptThroughSuspension = false
            if reconnectsAtOnce {
                reconnectsAtOnce = false
                if reconnectsAfterDrop {
                    reconnectAttempt = 0
                    connect()
                }
            } else if !droppedWhileSuspended {
                scheduleReconnectIfNeeded()
            }
            // Dropped while iOS had Vela suspended, and heard as it thaws
            // (or runs in the background for a moment): it connects again
            // the moment Vela is back (`checkConnectionAfterSuspension()`),
            // not after a backoff, which could fire with no time to finish.
            host?.sessionDidChangeConnection(self)
        case .registered(let nick, let at):
            self.nick = nick
            nickRequest = nil
            // When the client read the welcome, not now: on a busy main
            // thread this runs seconds later, and the bouncer's own JOINs,
            // sent right after it, would be taken for playback.
            connectedAt = at
            reconnectAttempt = 0
            keptThroughSuspension = false
            reconnectsAtOnce = false
            rebuildMatchers()
            typingSupportMayHaveChanged()
            info("Connected as \(nick)", in: serverBuffer)
            afterRegistration()
        case .nickChanged(let newNick):
            nick = newNick
            rebuildMatchers()
        case .nickNeeded(let request):
            nickRequest = request
            // Quick Connect asks in its own sheet, naming the nickname you
            // chose when it's taken (not the last backup tried).
            let named = request.isInUse ? (request.tried.first ?? request.rejected) : request.rejected
            registrationNickRefusal = NickRefusal(nick: named, code: request.code, reason: request.serverReason)
            error(NickPrompt.explanation(request, network: displayName), in: serverBuffer)
            host?.sessionDidChangeConnection(self)
        case .isupportChanged(let support):
            let wasBoundByLogin = isBoundByLogin
            isupport = support
            if isBoundByLogin, !wasBoundByLogin { host?.sessionIsBoundByLogin(self) }
            if let network = support.network, config.name.isEmpty { serverBuffer.name = network }
            let rankFunction: (Member) -> Int = { [support] member in support.rank(ofSymbol: member.topPrefix) }
            for buffer in channels { buffer.memberRank = rankFunction }
            typingSupportMayHaveChanged()
        case .capabilitiesChanged(let caps):
            capabilities = caps
            offersLogin = caps.contains("sasl")
            typingSupportMayHaveChanged()
        case .saslFinished(let success, let account, let message):
            if success {
                self.account = account
                info("Authenticated\(account.map { " as \($0)" } ?? "") — \(message)", in: serverBuffer)
            } else {
                error("SASL authentication failed: \(message)", in: serverBuffer)
                // The capabilities came before: without `sasl`, the server
                // has no logins to offer.
                loginRefusal = LoginRefusal(reason: message, isOffered: offersLogin, usesCertificate: logsInWithCertificate)
            }
        case .stsPolicy(let port, _):
            guard !config.useTLS else { break }
            info("Server requires a secure connection (STS); upgrading to TLS on port \(port).", in: serverBuffer)
            config.useTLS = true
            config.port = port
            host?.sessionDidChangeConfig(self)
            reconnect()
        case .batchStarted(let batch):
            handleBatchStart(batch)
        case .batchEnded(let batch):
            handleBatchEnd(batch)
        case .message(let message, let batch):
            handle(message, batch: batch)
        case .sent(let message):
            handleSent(message)
        case .connectionVerified:
            // Back from a suspension, and the server answered: what comes
            // next is live.
            keptThroughSuspension = false
            reconnectsAtOnce = false
        }
    }

    private func scheduleReconnectIfNeeded() {
        // A login the server turned down would only be turned down again,
        // and nicknames all taken would be taken again: they wait for you.
        guard reconnectsAfterDrop else { return }
        reconnectAttempt += 1
        let base = min(120.0, pow(2.0, Double(min(reconnectAttempt, 7))))
        let delay = base * Double.random(in: 0.8...1.2)
        info("Reconnecting in \(Int(delay.rounded())) seconds…", in: serverBuffer)
        reconnectTask?.cancel()
        reconnectTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(delay))
            guard !Task.isCancelled, let self, self.connectionState == .disconnected else { return }
            self.connect()
        }
    }

    private func afterRegistration() {
        if isBouncerControl, supports("soju.im/bouncer-networks") {
            sendRaw("BOUNCER LISTNETWORKS")
        }
        // Channels to (re)join: configured auto-join plus restored/open
        // channels. Detached and hidden channels wait to be joined by hand.
        var toJoin: [(String, String?)] = []
        var seen = Set<String>(channels.filter(\.isDetached).map(\.id.foldedName) + hiddenChannels.map(\.id.foldedName))
        for channel in config.autoJoin {
            let folded = fold(channel.name)
            guard seen.insert(folded).inserted else { continue }
            let key = channel.hasKey ? keychain.secret(account: Keychain.channelKeyAccount(networkID: id, channel: folded)) : nil
            toJoin.append((channel.name, key))
        }
        for buffer in channels where autoRejoin[buffer.id.foldedName] ?? true {
            if seen.insert(buffer.id.foldedName).inserted { toJoin.append((buffer.name, nil)) }
        }
        // What you did on a bouncer while disconnected goes to it now: parts
        // of channels you removed and detaches of channels you left.
        sendPendingBouncerChanges()
        noteQuietRejoins(toJoin.map(\.0))
        if config.bouncerKind == .none {
            for (channel, key) in toJoin {
                send(IRCMessage(command: "JOIN", params: key.map { [channel, $0] } ?? [channel]))
            }
        } else {
            // Bouncers rejoin channels themselves. Channels you rejoined
            // while disconnected need a JOIN now (one the bouncer is still in
            // ignores it); on ZNC the others, once its own joins are in, only
            // if it didn't join them.
            for folded in pendingJoins.sorted() {
                if let buffer = bufferIndex[folded] { sendJoin(buffer) }
            }
            awaitBouncerJoins()
        }
        pendingJoins = []
        for command in config.performCommands {
            if let parsed = InputCommand.parse(command) { perform(parsed, in: serverBuffer, replyTo: nil) }
        }
        if supports("znc.in/playback") {
            let received = newestReceivedAt
            Task { [weak self] in
                guard let self, self.database != nil else { return }
                let since = await self.catchUpPoint(for: nil, received: received) ?? .distantPast
                let stamp = since == .distantPast ? "0" : String(Int(since.timeIntervalSince1970))
                self.sendRaw("PRIVMSG *playback :PLAY * \(stamp)")
            }
        }
        if supportsChatHistory {
            for query in queries { catchUp(query, readAt: query.lastReadAt) }
            requestMissedConversations()
        }
        requestReadMarkers()
    }

    // MARK: Inbound messages

    private func handle(_ message: IRCMessage, batch: IRCBatch?) {
        let historyBatch = batch.flatMap { historyBatches[$0.id] }
        if let historyBatch, historyBatch.request != nil {
            // Older history asked for from lines a catch-up has let go of.
            if historyBatch.request == .discarded { return }
            // Asked for a conversation closed since: its lines would open
            // it again. (One found with TARGETS opens with its first
            // message, and a service's notices go to the server console.)
            if historyBatch.buffer.map({ bufferIndex[historyBatch.target] !== $0 }) ?? !historyBatch.opens { return }
        }
        let isHistory = historyBatch != nil || isPlayback(message)
        if let batch, let historyBatch, let time = message.serverTime {
            historyBatches[batch.id]?.count += 1
            if time < (historyBatch.oldest ?? .distantFuture) {
                // The first of those stamped alike: the oldest, in the
                // server's order.
                historyBatches[batch.id]?.oldest = time
                historyBatches[batch.id]?.oldestMsgid = message.msgid
            }
            // News: a message from someone else after where you'd read.
            if !historyBatch.hasNews, message.command == "PRIVMSG" || message.command == "NOTICE",
               time > (historyBatch.readAt ?? .distantFuture),
               time > (historyBatch.floor ?? .distantPast),
               let nick = message.source?.nick, !isSelf(nick) {
                historyBatches[batch.id]?.hasNews = true
            }
        } else if let batch, historyBatch != nil {
            historyBatches[batch.id]?.count += 1
        }
        handlingOlderHistory = historyBatch?.isOlder ?? false
        handlingCatchUpFloor = historyBatch?.floor
        handlingPage = historyBatch == nil ? nil : batch?.id
        defer {
            handlingOlderHistory = false
            handlingCatchUpFloor = nil
            handlingPage = nil
        }

        switch message.command {
        case "PRIVMSG", "NOTICE": handleChat(message, isHistory: isHistory)
        case "TAGMSG": handleTagMessage(message, isHistory: isHistory)
        case "JOIN": handleJoin(message, isHistory: isHistory)
        case "PART": handlePart(message, isHistory: isHistory)
        case "KICK": handleKick(message, isHistory: isHistory)
        case "QUIT": handleQuit(message, isHistory: isHistory)
        case "NICK": handleNick(message, isHistory: isHistory)
        case "TOPIC": handleTopic(message, isHistory: isHistory)
        case "MODE": handleMode(message, isHistory: isHistory)
        case "INVITE":
            // Invites from someone you ignore aren't shown.
            if let source = message.source, !ignoreMatcher.isEmpty, ignoreMatcher.matches(source.raw) { break }
            let channel = message.param(1) ?? ""
            info("\(message.source?.nick ?? "Someone") invited \(message.param(0) ?? "you") to \(channel)", in: host?.activeBuffer(in: self) ?? serverBuffer, kind: .invite)
        case "AWAY":
            guard let nick = message.source?.nick else { break }
            updateMember(nick) { $0.isAway = message.param(0) != nil }
        case "ACCOUNT":
            guard let nick = message.source?.nick else { break }
            let account = message.param(0).flatMap { $0 == "*" ? nil : $0 }
            updateMember(nick) { $0.account = account }
        case "CHGHOST":
            guard let nick = message.source?.nick, let user = message.param(0), let host = message.param(1) else { break }
            updateMember(nick) { $0.userHost = "\(user)@\(host)" }
        case "SETNAME":
            guard let nick = message.source?.nick else { break }
            updateMember(nick) { $0.realname = message.param(0) }
        case "REDACT":
            handleRedact(message, isHistory: isHistory)
        case "MARKREAD":
            handleReadMarker(message)
        case "ERROR":
            error(message.param(0) ?? "Server error", in: serverBuffer)
        case "CHATHISTORY":
            // A TARGETS answer's lines: who messaged you while you were away.
            if let batch, message.param(0) == "TARGETS", let target = message.param(1) {
                missedConversationNamed(target, newest: message.param(2), in: batch)
            }
        case "FAIL", "WARN", "NOTE":
            // A catch-up's or TARGETS' failure is noted quietly, in the console.
            let quiet = message.command == "FAIL" && message.param(0) == "CHATHISTORY" && historyCommandFailed(message)
            let description = message.params.last ?? ""
            let code = message.param(1).map { " [\($0)]" } ?? ""
            let text = "\(message.param(0) ?? "")\(code): \(description)"
            if message.command == "FAIL", !quiet { error(text, in: host?.activeBuffer(in: self) ?? serverBuffer) }
            else { info(text, in: serverBuffer) }
        case "BOUNCER":
            handleBouncer(message)
        case "PONG":
            if endsBouncerJoins(message) { joinWhatTheBouncerDidNot() }
        case "CAP", "AUTHENTICATE", "BATCH", "PING":
            break
        default:
            if message.command.count == 3, message.command.allSatisfy(\.isNumber) {
                // A server that doesn't know CHATHISTORY after all: the
                // oldest request won't be answered.
                if message.command == "421", message.param(1)?.uppercased() == "CHATHISTORY" { historyCommandUnknown() }
                handleNumeric(message)
            } else {
                info(message.params.dropFirst().joined(separator: " "), in: serverBuffer)
            }
        }
    }

    /// ZNC playback and soju backlog arrive with old server-time stamps.
    private func isPlayback(_ message: IRCMessage) -> Bool {
        guard let time = message.serverTime, let connectedAt else { return false }
        return time < connectedAt.addingTimeInterval(-5)
    }

    private func handleChat(_ message: IRCMessage, isHistory: Bool) {
        guard let source = message.source, let rawTarget = message.param(0), var text = message.param(1) else { return }
        let fromSelf = isSelf(source.nick)
        if !fromSelf, !ignoreMatcher.isEmpty, ignoreMatcher.matches(source.raw) { return }

        var kind: ChatLineKind = message.command == "NOTICE" ? .notice : .message
        if let ctcp = CTCP.parse(text) {
            if ctcp.command == "ACTION" {
                kind = .action
                text = ctcp.argument ?? ""
            } else {
                // Your own requests and automatic replies, echoed back:
                // sending one already said so.
                guard !isHistory, !fromSelf else { return }
                if message.command == "PRIVMSG" {
                    info("\(source.nick) requested CTCP \(ctcp.command)", in: host?.activeBuffer(in: self) ?? serverBuffer, kind: .ctcp)
                } else {
                    showCTCPReply(ctcp.command, argument: ctcp.argument, from: source.nick)
                }
                return
            }
        }

        // STATUSMSG targets like "@#channel".
        let statusPrefixes = Set(isupport.tokens["STATUSMSG"] ?? "")
        let target = String(rawTarget.drop(while: { statusPrefixes.contains($0) }))

        let destination: BufferModel?
        if isupport.isChannel(target) {
            if isParting(target) { return }
            // A bouncer can relay what's said in a channel you hid: it's
            // kept on disk for when the channel's shown again, but it never
            // brings the channel back by itself.
            destination = isHidden(target) ? nil : ensureBuffer(name: target, kind: .channel)
        } else if fromSelf {
            // Your detach command, echoed back by the bouncer.
            if isOwnBouncerCommand(to: target, text: text) { return }
            let opens = self.buffer(named: target) == nil
            let query = ensureBuffer(name: target, kind: .query)
            // Your own message, replayed (sent from another device): a
            // conversation it opens is read up to it, so their answer counts.
            if opens, isHistory { query.lastReadAt = message.serverTime ?? Date() }
            destination = query
        } else if source.isServer || connectionState != .connected || source.nick == "*" || target == "*" {
            destination = serverBuffer
        } else if routesToConsole(source.nick) {
            // The bouncer answering a detach: no conversation for that.
            destination = serverBuffer
        } else if kind == .notice, self.buffer(named: source.nick) == nil {
            // Notices from services and the like go to the server buffer unless a query is open.
            destination = serverBuffer
        } else {
            let opens = self.buffer(named: source.nick) == nil
            let query = ensureBuffer(name: source.nick, kind: .query)
            // A private message sent while you were away, replayed by a
            // bouncer: a conversation it opens is all news to you.
            if opens, isHistory { query.lastReadAt = .distantPast }
            destination = query
        }

        if let destination { typingStopped(nick: source.nick, in: destination) }

        // Mentions are only in channels, from others.
        let mayMention = !fromSelf && (destination?.kind ?? .channel) == .channel
        let repliesToSelf = mayMention && isReplyToSelf(message.replyTo, in: destination)
        let isHighlight = mayMention && (repliesToSelf || highlightMatcher.matches(text))
        var line = ChatLine(
            msgid: message.msgid,
            time: message.serverTime ?? Date(),
            kind: kind,
            nick: source.nick,
            userHost: source.userHost,
            account: message.account,
            text: text,
            isSelf: fromSelf,
            isHighlight: isHighlight,
            replyTo: message.replyTo,
            tags: message.tags.filter { $0.key.hasPrefix("+") },
            isHistory: isHistory
        )
        line.senderStatus = senderStatus(of: line, in: destination, serverTime: message.serverTime)
        guard let destination else {
            enqueue(line.record(networkID: id, bufferName: fold(target)))
            return
        }
        add(line, to: destination, repliesToSelf: repliesToSelf)
    }

    /// The status `line`'s sender has in `buffer` as it comes, for the
    /// custom layout's `{mode}` (`ChatLine.senderStatus`): their highest
    /// prefix symbol, or "" for none, and yours for your own lines (sent,
    /// or echoed back). One lookup by case-folded nick. Nil, recording
    /// nothing, for anything but what's said live in a channel whose
    /// members are known: a `chathistory` batch or a bouncer's playback
    /// (`isHistory`), a line whose `serverTime` is from before you joined
    /// (a bouncer replaying a channel you attach again), one from before
    /// the NAMES reply, and private conversations. Those show the status
    /// the sender has now.
    private func senderStatus(of line: ChatLine, in buffer: BufferModel?, serverTime: Date?) -> String? {
        guard let buffer, buffer.kind == .channel, line.kind.isConversation, !line.isHistory, buffer.hasMemberList,
              let nick = line.nick, !nick.isEmpty else { return nil }
        if let serverTime, let joinedAt = buffer.joinedAt, serverTime < joinedAt { return nil }
        return buffer.member(foldedNick: fold(nick))?.topPrefix.map(String.init) ?? ""
    }

    /// Whether a reply to `parent` (a msgid) answers one of your own lines
    /// in `buffer`, when `highlight.replies` makes that a mention. Looks
    /// only when the line is a reply. The parent must be in memory: one
    /// that's only in the database (scrolled out long ago) isn't found, and
    /// the reply is then a mention only if it says your nick or a word.
    private func isReplyToSelf(_ parent: String?, in buffer: BufferModel?) -> Bool {
        guard let parent, let buffer, host?.behavior.highlightReplies ?? true else { return false }
        return buffer.currentLine(withMsgid: parent)?.isSelf == true
    }

    private func handleTagMessage(_ message: IRCMessage, isHistory: Bool) {
        guard let source = message.source, let target = message.param(0) else { return }
        let fromSelf = isSelf(source.nick)
        // Someone you ignore: no typing, no reactions, and no conversation
        // opened by either.
        if !fromSelf, !ignoreMatcher.isEmpty, ignoreMatcher.matches(source.raw) { return }
        let bufferName = isupport.isChannel(target) ? target : (fromSelf ? target : source.nick)
        guard let buffer = self.buffer(named: bufferName) ?? (isupport.isChannel(target) ? nil : ensureBuffer(name: bufferName, kind: .query)) else { return }

        if let typing = message.tags["+typing"], !fromSelf, !isHistory {
            buffer.updateTyping(nick: source.nick, state: TypingState(rawValue: typing) ?? .done)
            startTypingSweep()
        }
        if let msgid = message.replyTo {
            if let emoji = message.tags["+draft/react"] ?? message.tags["+react"] {
                applyReaction(emoji: emoji, msgid: msgid, nick: source.nick, active: true, in: buffer)
            }
            if let emoji = message.tags["+draft/unreact"] {
                applyReaction(emoji: emoji, msgid: msgid, nick: source.nick, active: false, in: buffer)
            }
        }
    }

    private func handleJoin(_ message: IRCMessage, isHistory: Bool) {
        guard let source = message.source, let channel = message.param(0) else { return }
        let folded = fold(channel)
        let fromSelf = isSelf(source.nick)
        // A bouncer joins you into its channels as you connect, including
        // one Vela is parting (you removed or parted it while disconnected):
        // it stays closed, or left.
        if fromSelf, !isHistory, isBouncer, partingChannels.contains(folded) { return }
        if !fromSelf, isParting(channel) { return }
        // A hidden channel comes back only when the bouncer attaches it for
        // real: not on its join as you connect, before the detach Vela sent
        // reaches it.
        if isHidden(channel), !fromSelf || isHistory || detachRequests[folded] != nil { return }
        let buffer = ensureBuffer(name: channel, kind: .channel)
        let account = message.param(1).flatMap { $0 == "*" ? nil : $0 }
        let realname = message.param(2)
        if fromSelf, !isHistory {
            buffer.isJoined = true
            buffer.removeAllMembers()
            buffer.joinedAt = message.serverTime
            buffer.memberRank = { [isupport] in isupport.rank(ofSymbol: $0.topPrefix) }
            autoRejoin[buffer.id.foldedName] = true
            // Where it catches up from, with nothing else to go by.
            let readBefore = buffer.lastReadAt
            // Never read before (a first join): start reading here. History
            // from before it stays read, and what a bouncer replays after
            // it next time counts as unread, even if you never open it.
            if buffer.lastReadAt == nil { buffer.lastReadAt = message.serverTime ?? Date() }
            // Its modes, quietly (not a `/mode` you asked for): whether
            // anyone may set the topic (`canSetTopic(in:)`).
            buffer.isTopicProtected = nil
            send(IRCMessage(command: "MODE", params: [channel]))
            // The bouncer attached a detached channel (you joined it again,
            // or the bouncer or another client did).
            let reattached = buffer.isDetached && detachRequests[folded] == nil
            if reattached { buffer.isDetached = false }
            persistBuffer(buffer)
            if supportsChatHistory {
                catchUp(buffer, readAt: readBefore)
            } else if reattached {
                requestPlayback(for: buffer)
            }
            // Joined again by itself: no line (NetworkSession+Rejoins.swift).
            if noteOwnJoin(buffer) { return }
        } else if !isHistory {
            buffer.setMember(Member(nick: source.nick, userHost: source.userHost, account: account ?? message.account, realname: realname), forKey: fold(source.nick))
        }
        let line = ChatLine(
            msgid: message.msgid, time: message.serverTime ?? Date(), kind: .join, nick: source.nick,
            userHost: source.userHost, account: account,
            text: "\(source.nick)\(source.userHost.map { " (\($0))" } ?? "") joined \(buffer.name)",
            isSelf: isSelf(source.nick), isHistory: isHistory
        )
        add(line, to: buffer)
    }

    private func handlePart(_ message: IRCMessage, isHistory: Bool) {
        guard let source = message.source, let channel = message.param(0) else { return }
        let fromSelf = isSelf(source.nick)
        let reason = message.param(1)
        // The bouncer leaving you in a channel it stays in (a detach), or
        // the server confirming a part Vela sent.
        let isDetach = fromSelf && !isHistory && confirmsDetach(of: channel, reason: reason)
        if fromSelf, !isHistory { partingChannels.remove(fold(channel)) }
        guard let buffer = buffer(named: channel) else { return }
        if fromSelf, !isHistory {
            buffer.isJoined = false
            buffer.removeAllMembers()
            buffer.typingExpiry = [:]
            buffer.refreshTyping()
            if isDetach {
                buffer.isDetached = true
                persistBuffer(buffer)
                info("You left \(buffer.name) here. \(bouncerName) stays in it and keeps its history; join it again to catch up.", in: buffer)
                return
            }
            // Parted through ZNC, from another client too: Vela doesn't
            // join it again when ZNC comes back without it. soju is left to
            // rejoin its channels itself, so a part there changes nothing.
            if bouncerKind == .znc, rejoins(buffer) {
                autoRejoin[buffer.id.foldedName] = false
                persistBuffer(buffer)
            }
        } else if !isHistory {
            buffer.removeMember(forKey: fold(source.nick))
            buffer.clearTyping(nick: source.nick)
        }
        add(ChatLine(
            msgid: message.msgid, time: message.serverTime ?? Date(), kind: .part, nick: source.nick, userHost: source.userHost,
            text: "\(source.nick) left \(buffer.name)\(reason.map { " (\($0))" } ?? "")",
            isSelf: isSelf(source.nick), isHistory: isHistory
        ), to: buffer)
    }

    private func handleKick(_ message: IRCMessage, isHistory: Bool) {
        guard let channel = message.param(0), let kicked = message.param(1), let buffer = buffer(named: channel) else { return }
        let by = message.source?.nick ?? "Server"
        let reason = message.param(2)
        if !isHistory {
            if isSelf(kicked) {
                buffer.isJoined = false
                buffer.removeAllMembers()
            } else {
                buffer.removeMember(forKey: fold(kicked))
            }
        }
        add(ChatLine(
            msgid: message.msgid, time: message.serverTime ?? Date(), kind: .kick, nick: by,
            text: "\(by) kicked \(kicked) from \(buffer.name)\(reason.map { " (\($0))" } ?? "")",
            isSelf: isSelf(kicked), isHighlight: isSelf(kicked) && !isHistory, isHistory: isHistory
        ), to: buffer)
    }

    private func handleQuit(_ message: IRCMessage, isHistory: Bool) {
        guard let source = message.source else { return }
        let key = fold(source.nick)
        let reason = message.param(0)
        let text = "\(source.nick) quit\(reason.map { " (\($0))" } ?? "")"
        for buffer in buffers {
            let affected = buffer.kind == .channel ? buffer.memberMap[key] != nil : buffer.id.foldedName == key
            guard affected else { continue }
            if !isHistory { buffer.removeMember(forKey: key) }
            buffer.clearTyping(nick: source.nick)
            add(ChatLine(
                msgid: message.msgid, time: message.serverTime ?? Date(), kind: .quit, nick: source.nick,
                userHost: source.userHost, text: text, isHistory: isHistory
            ), to: buffer)
        }
    }

    private func handleNick(_ message: IRCMessage, isHistory: Bool) {
        guard let source = message.source, let newNick = message.param(0) else { return }
        let oldKey = fold(source.nick)
        let wasSelf = isSelf(source.nick)
        if wasSelf {
            nick = newNick
            rebuildMatchers()
        }
        let text = wasSelf ? "You are now known as \(newNick)" : "\(source.nick) is now known as \(newNick)"
        for buffer in buffers {
            let affected = buffer.kind == .channel ? buffer.memberMap[oldKey] != nil : buffer.id.foldedName == oldKey
            guard affected || wasSelf else { continue }
            buffer.renameMember(from: oldKey, to: fold(newNick), nick: newNick)
            buffer.clearTyping(nick: source.nick)
            add(ChatLine(
                msgid: message.msgid, time: message.serverTime ?? Date(), kind: .nick, nick: source.nick,
                text: text, isSelf: wasSelf, isHistory: isHistory
            ), to: buffer)
        }
        if wasSelf { info(text, in: serverBuffer, kind: .nick) }
    }

    private func handleTopic(_ message: IRCMessage, isHistory: Bool) {
        guard let channel = message.param(0), let buffer = buffer(named: channel) else { return }
        let topic = message.param(1) ?? ""
        let by = message.source?.nick ?? "Someone"
        if !isHistory {
            buffer.topic = topic.isEmpty ? nil : topic
            buffer.topicSetBy = by
        }
        add(ChatLine(
            msgid: message.msgid, time: message.serverTime ?? Date(), kind: .topic, nick: by,
            text: topic.isEmpty ? "\(by) cleared the topic" : "\(by) changed the topic to: \(topic)",
            isSelf: isSelf(by), isHistory: isHistory
        ), to: buffer)
    }

    private func handleMode(_ message: IRCMessage, isHistory: Bool) {
        guard let target = message.param(0), message.params.count >= 2 else { return }
        let by = message.source?.nick ?? "Server"
        let modeText = message.params.dropFirst().joined(separator: " ")
        guard isupport.isChannel(target), let buffer = buffer(named: target) else {
            info("\(by) set mode \(modeText) on \(target)", in: serverBuffer, kind: .mode)
            return
        }
        if !isHistory { applyChannelModes(Array(message.params.dropFirst()), to: buffer) }
        add(ChatLine(
            msgid: message.msgid, time: message.serverTime ?? Date(), kind: .mode, nick: by,
            text: "\(by) sets mode \(modeText)", isSelf: isSelf(by), isHistory: isHistory
        ), to: buffer)
    }

    private func applyChannelModes(_ params: [String], to buffer: BufferModel) {
        guard let modeString = params.first else { return }
        var args = params.dropFirst().makeIterator()
        let modes = isupport.channelModes
        let prefixModes = Set(isupport.prefixModes)
        var adding = true
        for char in modeString {
            switch char {
            case "+": adding = true
            case "-": adding = false
            default:
                if prefixModes.contains(char) {
                    guard let nick = args.next(), let symbol = isupport.symbol(forMode: char) else { continue }
                    let prefixSymbols = isupport.prefixSymbols
                    buffer.updateMember(forKey: fold(nick)) { member in
                        var symbols = Set(member.prefixes)
                        if adding { symbols.insert(symbol) } else { symbols.remove(symbol) }
                        member.prefixes = String(prefixSymbols.filter { symbols.contains($0) })
                    }
                } else if modes.list.contains(char) || modes.always.contains(char) || (adding && modes.whenSet.contains(char)) {
                    _ = args.next()
                } else if char == "t" {
                    buffer.isTopicProtected = adding
                }
            }
        }
    }

    private func handleRedact(_ message: IRCMessage, isHistory: Bool) {
        guard let target = message.param(0), let msgid = message.param(1) else { return }
        let name = isupport.isChannel(target) || !(message.source.map { !isSelf($0.nick) } ?? false) ? target : (message.source?.nick ?? target)
        guard let buffer = buffer(named: name) else { return }
        buffer.publishStagedLines()
        guard let index = buffer.lines.lastIndex(where: { $0.msgid == msgid }) else { return }
        let wasRedacted = buffer.lines[index].isRedacted
        buffer.lines[index].isRedacted = true
        if !wasRedacted {
            host?.session(
                self, didRedact: buffer.lines[index], by: message.source?.nick, reason: message.param(2),
                at: message.serverTime ?? Date(), isHistory: isHistory, in: buffer
            )
        }
        // Only saved messages have a row to flag (none when nothing loads).
        let key = buffer.id.storeKey
        if historyStorage.loads { writeBuffer { try await $0.markRedacted(msgid: msgid, in: key) } }
    }

    /// Whether the bouncer's networks heard here are the bouncer's list:
    /// soju (0.11) sends its list to every connection that asks for its
    /// changes, one bound to a network too, and only the control
    /// connection's is the list. Taken from a network's own connection, it
    /// would add that network again, under itself.
    private var listsBouncerNetworks: Bool {
        config.parentNetworkID == nil && config.bouncerNetworkID == nil && !isBoundByLogin
    }

    /// Logged in to one of a soju bouncer's networks by its login
    /// (`username/network`), in an entry that isn't set up as soju's: soju
    /// names the network it bound the connection to (`BOUNCER_NETID`), and
    /// this entry is that network. One set to soju asks for the list itself
    /// (`isBouncerControl`), so its networks still go under it.
    var isBoundByLogin: Bool {
        config.parentNetworkID == nil && config.bouncerNetworkID == nil
            && config.bouncerKind != .soju && isupport.bouncerNetworkID != nil
    }

    private func handleBouncer(_ message: IRCMessage) {
        guard listsBouncerNetworks else { return }
        guard message.param(0) == "NETWORK", let netid = message.param(1), let attrs = message.param(2) else { return }
        var networks = bouncerNetworks
        if attrs == "*" {
            networks.removeAll { $0.id == netid }
        } else {
            var parsed: [String: String] = [:]
            if let synthetic = IRCMessage(line: "@\(attrs) X") { parsed = synthetic.tags }
            if let index = networks.firstIndex(where: { $0.id == netid }) {
                networks[index].attributes.merge(parsed) { _, new in new }
            } else {
                networks.append(BouncerNetwork(id: netid, attributes: parsed))
            }
        }
        bouncerNetworks = networks
        if message.batchID == nil || !bouncerBatchIDs.contains(message.batchID!) {
            host?.session(self, didUpdateBouncerNetworks: networks)
        }
    }

    private func handleNumeric(_ message: IRCMessage) {
        let params = Array(message.params.dropFirst())   // drop our nick
        let text = params.joined(separator: " ")
        let active = host?.activeBuffer(in: self) ?? serverBuffer

        // The answers to a channel list Vela asked for aren't shown, nor
        // the ADMIN replies Report asked for.
        if handleChannelListReply(message.command, params) { return }
        if handleAdminReply(message.command, params) { return }
        // Shown as before; Quick Connect also reads why.
        noteJoinOutcome(message.command, params)

        switch message.command {
        case "001", "002", "003", "004", "251", "252", "253", "254", "255", "265", "266", "250", "042", "396":
            if message.command == "001", let source = message.source?.nick, !source.isEmpty { serverName = source }
            info(text, in: serverBuffer)
        case "005":
            break
        case "375", "372", "376":
            noteMOTD(message.command, message.params.last ?? "")
            info(message.params.last ?? "", in: serverBuffer, kind: .motd)
        case "422":
            noteMOTD(message.command, "")
            info(message.params.last ?? "No MOTD", in: serverBuffer, kind: .motd)
        case "302":   // RPL_USERHOST
            let entries = UserHostReply.parse(message.params.last ?? "")
            for entry in entries { updateMember(entry.nick) { $0.userHost = entry.userHost } }
            // An answer to a lookup for a ban isn't shown.
            if !answerUserHostLookup(entries) { info(text, in: serverBuffer) }
        case "301":   // RPL_AWAY
            guard let nick = params.first else { break }
            let target = buffer(named: nick) ?? active
            info("\(nick) is away: \(params.last ?? "")", in: target)
        case "305":
            isAway = false
            info(message.params.last ?? "You are no longer marked as away", in: serverBuffer)
        case "306":
            isAway = true
            info(message.params.last ?? "You have been marked as away", in: serverBuffer)
        case "311", "312", "313", "317", "318", "319", "320", "330", "338", "378", "379", "671", "276", "314", "369":
            info(whoisText(message.command, params), in: active)
        case "324":   // RPL_CHANNELMODEIS
            guard let channel = params.first else { break }
            let modes = params.dropFirst().joined(separator: " ")
            let own = self.buffer(named: channel)
            own?.modes = modes
            // The flags come first ("+ntl 50"); `t` takes no argument.
            own?.isTopicProtected = params.dropFirst().first?.contains("t") ?? false
            if modeQueries.contains(fold(channel)) {
                info(own == nil ? "Modes of \(channel): \(modes)" : "Modes: \(modes)", in: own ?? active, kind: .mode)
            }
        case "329":   // RPL_CREATIONTIME
            guard let channel = params.first, modeQueries.remove(fold(channel)) != nil,
                  params.count >= 2, let seconds = TimeInterval(params[1]) else { break }
            let created = Date(timeIntervalSince1970: seconds).formatted(date: .abbreviated, time: .shortened)
            let own = self.buffer(named: channel)
            info(own == nil ? "\(channel) was created \(created)" : "Created \(created)", in: own ?? active, kind: .mode)
        case "331":
            if let channel = params.first, let buffer = buffer(named: channel) {
                quietJoinTopics.remove(buffer.id.foldedName)
                buffer.topic = nil
            }
        case "332":   // RPL_TOPIC
            if params.count >= 2, let buffer = buffer(named: params[0]) {
                let known = buffer.topic
                buffer.topic = params[1]
                // Rejoined quietly: only a topic that changed meanwhile, or
                // one Vela didn't know (after a launch).
                if quietJoinTopics.remove(buffer.id.foldedName) == nil || known != params[1] {
                    info("Topic: \(params[1])", in: buffer, kind: .topic)
                }
            }
        case "333":
            if params.count >= 2, let buffer = buffer(named: params[0]) {
                buffer.topicSetBy = IRCSource(raw: params[1]).nick
            }
        case "353":   // RPL_NAMREPLY: = #chan :names
            guard params.count >= 3 else { break }
            let key = fold(params[1])
            var members = pendingNames[key] ?? [:]
            for entry in params[2].split(separator: " ") {
                let (prefixes, rest) = isupport.splitPrefixes(String(entry))
                let source = IRCSource(raw: rest)
                members[fold(source.nick)] = Member(nick: source.nick, prefixes: prefixes, userHost: source.userHost)
            }
            pendingNames[key] = members
        case "366":   // RPL_ENDOFNAMES
            guard let channel = params.first else { break }
            let key = fold(channel)
            if let buffer = buffer(named: channel) {
                let fresh = pendingNames[key] ?? [:]
                // Preserve away/account info already known.
                buffer.replaceMembers(fresh.mapValues { member in
                    var member = member
                    if let old = buffer.memberMap[fold(member.nick)] {
                        member.isAway = old.isAway
                        member.account = member.account ?? old.account
                        member.realname = member.realname ?? old.realname
                    }
                    return member
                })
                // Rejoined quietly with no topic before the member list:
                // it was cleared while Vela was away.
                if quietJoinTopics.remove(buffer.id.foldedName) != nil {
                    buffer.topic = nil
                    buffer.topicSetBy = nil
                }
            }
            pendingNames.removeValue(forKey: key)
        case "433":
            if connectionState == .connected { error("Nickname \(params.first ?? "") is already in use", in: active) }
        case "442":   // ERR_NOTONCHANNEL
            // Parting a removed channel the bouncer had already left: done.
            if let channel = params.first, partingChannels.remove(fold(channel)) != nil { break }
            error(text, in: active)
        case "900":
            account = params.count >= 2 ? params[1] : account
        case "903", "904", "905", "906", "907", "908", "902":
            break
        default:
            if let code = Int(message.command), code >= 400 && code < 600 {
                error(text, in: active)
            } else {
                info(text, in: serverBuffer)
            }
        }
    }

    private func whoisText(_ numeric: String, _ params: [String]) -> String {
        let nick = params.first ?? ""
        let rest = Array(params.dropFirst())
        switch numeric {
        case "311": return "\(nick) is \(rest.prefix(2).joined(separator: "@")) (\(rest.last ?? ""))"
        case "312": return "\(nick) is connected to \(rest.first ?? "") (\(rest.last ?? ""))"
        case "317":
            if let idle = rest.first.flatMap(Int.init) {
                let formatter = DateComponentsFormatter()
                formatter.unitsStyle = .abbreviated
                return "\(nick) has been idle \(formatter.string(from: TimeInterval(idle)) ?? "\(idle)s")"
            }
            return "\(nick) \(rest.joined(separator: " "))"
        case "318": return "End of WHOIS for \(nick)"
        case "319": return "\(nick) is in \(rest.last ?? "")"
        case "330": return "\(nick) is logged in as \(rest.first ?? "")"
        default: return ([nick] + rest).joined(separator: " ")
        }
    }

    // MARK: Batches & history

    /// An open `chathistory` batch.
    struct HistoryBatch {
        /// Its target, folded.
        let target: String
        /// Its conversation. Nil for one a catch-up found with TARGETS that
        /// isn't open yet: its first message opens it.
        let buffer: BufferModel?
        /// The request it answers; nil when none was asked for.
        let request: HistoryRequest?
        /// Its conversation, found with TARGETS, opens with its first message.
        let opens: Bool
        /// Where it was asked to end, for a page before a line
        /// (CHATHISTORY BEFORE).
        let from: HistoryBound?
        /// Lines asked for, when Vela asked for it.
        let asked: Int?
        /// Lines it has brought so far.
        var count = 0
        /// Lines it has added: not copies of lines already here.
        var kept = 0
        /// The oldest line it brought: where the next page ends.
        var oldest: Date?
        /// That line's msgid (the first of those stamped alike).
        var oldestMsgid: String?
        /// Where the buffer was read up to when it started: lines after it
        /// are news.
        let readAt: Date?
        /// For a catch-up's page, the newest message Vela had before: only
        /// lines after it were missed.
        let floor: Date?
        /// It brought a message from someone else after `readAt` (and `floor`).
        var hasNews = false

        /// It answers CHATHISTORY BEFORE (scrolling up): older lines, never
        /// unread, rather than ones missed while away.
        var isOlder: Bool {
            request == .older || request == .gap || request == .discarded
        }
    }

    private func handleBatchStart(_ batch: IRCBatch) {
        switch batch.type {
        case "chathistory":
            guard let target = batch.params.first else { return }
            let folded = fold(target)
            let answered = takeHistoryAnswer(for: target)
            let request = answered?.request
            var buffer = self.buffer(named: target)
            // A catch-up's page (not one a rejoin replaced) knows what it
            // brings that's news.
            var floor: Date?
            if case .catchUp(let id) = request, let state = catchingUp[folded], state.id == id { floor = state.floor }
            let opens = catchingUp[folded]?.opensByMessage == true
            // One asked for opens its conversation only when that's how it
            // was found (see `handle`); one not asked for, as ever.
            if buffer == nil, request == nil {
                buffer = ensureBuffer(name: target, kind: isupport.isChannel(target) ? .channel : .query)
            }
            historyBatches[batch.id] = HistoryBatch(
                target: folded, buffer: buffer, request: request, opens: opens,
                from: answered?.from, asked: answered?.asked, readAt: buffer?.lastReadAt, floor: floor
            )
        case "draft/chathistory-targets", "chathistory-targets":
            missedConversationsStarted(batch)
        case "soju.im/bouncer-networks":
            if listsBouncerNetworks { bouncerBatchIDs.insert(batch.id) }
        default:
            break
        }
    }

    private func handleBatchEnd(_ batch: IRCBatch) {
        // A page's lines land, as one change, before anything follows from it.
        publishStagedLines()
        if let entry = historyBatches.removeValue(forKey: batch.id) {
            switch entry.request {
            case .catchUp(let id):
                catchUpPageEnded(entry, id: id, cutShort: batch.isCutShort)
            case .older:
                olderHistoryEnded(entry, cutShort: batch.isCutShort)
            case .gap:
                entry.buffer?.isLoadingHistory = false
                if !batch.isCutShort { gapHistoryEnded(entry) }
            case .discarded, .targets:
                entry.buffer?.isLoadingHistory = false
            case nil:
                // Not asked for: news, as a catch-up's would be.
                if entry.hasNews, !batch.isCutShort { entry.buffer?.catchUps &+= 1 }
            }
        }
        if missedConversations?.batchID == batch.id {
            missedConversationsEnded(cutShort: batch.isCutShort)
        }
        if bouncerBatchIDs.remove(batch.id) != nil {
            host?.session(self, didUpdateBouncerNetworks: bouncerNetworks)
        }
    }

    /// Older history (scrolling up) arrived.
    private func olderHistoryEnded(_ entry: HistoryBatch, cutShort: Bool) {
        guard let buffer = entry.buffer else { return }
        buffer.isLoadingHistory = false
        guard !cutShort else { return }
        if entry.count == 0, buffer.historyGapFloor == nil {
            buffer.hasMoreHistory = false
        } else if let from = entry.from, !from.wentBack(entry) {
            // Nothing older than where it was asked from: asking again
            // would bring the same page.
            if from.reference == .millisecondOn {
                // More lines stamped alike than a page holds: the next page
                // goes on past them.
                buffer.historySkipsMillisecond = from.time
            } else {
                serverHistoryUnavailable.insert(entry.target)
            }
        }
    }

    /// Asks ZNC's playback module for what was said in `channel` after the
    /// newest line Vela has from it (see ``catchUpPoint(for:received:readAt:)``).
    /// ZNC doesn't play a channel back by itself when it reattaches one for
    /// a client with `znc.in/playback`.
    private func requestPlayback(for channel: BufferModel) {
        guard supports("znc.in/playback") else { return }
        let target = channel.name
        // Read before your own JOIN line is added.
        let received = channel.newestReceivedAt
        Task { [weak self] in
            guard let self else { return }
            let newest = await self.catchUpPoint(for: channel, received: received)
            let stamp = newest.map { String(Int($0.timeIntervalSince1970)) } ?? "0"
            self.sendRaw("PRIVMSG *playback :PLAY \(target) \(stamp)")
        }
    }

    /// Where to fetch missed messages from after connecting: the newest
    /// message in `buffer` (in the whole network when nil) that Vela saved
    /// or received. Only what someone said counts, never Vela's own notes:
    /// the "Disconnected" written when a dead connection finally timed out
    /// comes after messages that never arrived. While history isn't saved,
    /// only messages received since launch count, so a relaunch doesn't ask
    /// for those after what was saved long ago. With no message to go by
    /// (after a relaunch with history off, say), where you'd read: the
    /// conversation's read position, or for the network the newest one,
    /// which is about when Vela was last there (anyone who messaged you
    /// before that has a conversation, which catches up itself). A catch-up
    /// cut short (the connection dropped again) starts again where it
    /// started. Nil, with none of those, asks for the latest.
    ///
    /// `received` is the buffer's (or network's) `newestReceivedAt`, read
    /// before adding the line that prompted the fetch, and `readAt` the
    /// buffer's read position before it (your JOIN starts one). ZNC's
    /// playback, which has only what ZNC kept, plays all of it without a
    /// message to go by, as before (no `readAt`).
    func catchUpPoint(for buffer: BufferModel?, received: Date?, readAt: Date? = nil) async -> Date? {
        if let unfinished = buffer?.unfinishedCatchUpFloor { return unfinished }
        var newest = received
        if historyStorage.saves, let database {
            let saved: Date?
            if let buffer {
                saved = try? await database.newestMessageTime(in: buffer.id.storeKey)
            } else {
                saved = try? await database.newestMessageTime(networkID: id, excludingBuffer: BufferID.serverBufferName)
            }
            newest = [saved, received].compactMap { $0 }.max()
        }
        if let newest { return newest }
        // (A conversation history opened, with everything in it unread, has
        // no real position.)
        if buffer != nil { return readAt.flatMap { $0 > .distantPast ? $0 : nil } }
        return savedReadPosition
    }

    var historyLimit: Int {
        let preferred = host?.behavior.historyFetchLimit ?? 100
        if let max = isupport.chatHistoryLimit, max > 0 { return min(preferred, max) }
        return preferred
    }

    /// Loads older scrollback: first from the local database, then from the
    /// server via CHATHISTORY BEFORE when supported. Lines a catch-up left
    /// on the server (``BufferModel/historyGapFloor``) come from the server
    /// first: what's saved doesn't have them, and would skip over them.
    public func loadOlderHistory(for buffer: BufferModel) async {
        guard !buffer.isLoadingHistory, buffer.hasMoreHistory else { return }
        let serverHasIt = supportsChatHistory && isConnected && client != nil && buffer.kind != .server
        // The server couldn't send it this connection: asking again would
        // fail again.
        let canAskServer = serverHasIt && !serverHistoryUnavailable.contains(buffer.id.foldedName)
        if buffer.historyGapFloor != nil {
            // Not connected, or the server couldn't: they wait, rather than
            // being skipped.
            guard canAskServer else { return }
            requestGapHistory(for: buffer)
            return
        }
        buffer.isLoadingHistory = true
        let oldest = buffer.currentLines.first?.time ?? Date()
        let pageSize = 150
        if let database = historyReader, let records = try? await database.messages(in: buffer.id.storeKey, before: oldest, limit: pageSize), !records.isEmpty {
            buffer.insertSorted(records.map(ChatLine.init(record:)))
            await loadReactions(for: records.compactMap(\.msgid), in: buffer)
            if records.count >= pageSize {
                buffer.isLoadingHistory = false
                return
            }
        }
        if canAskServer {
            let first = buffer.currentLines.first
            // By msgid, a message's: the server's history has those.
            requestOlderHistory(for: buffer, before: first?.time ?? oldest, msgid: first.flatMap { $0.kind.isConversation ? $0.msgid : nil })
            // `isLoadingHistory` is cleared when the batch ends.
        } else {
            buffer.isLoadingHistory = false
            // A server that couldn't this time may next time.
            if !serverHasIt { buffer.hasMoreHistory = false }
        }
    }

    /// Asks the server for the lines before the one at `time`, `msgid`
    /// its msgid (CHATHISTORY BEFORE; see ``pageBound(before:msgid:skipping:)``).
    /// The batch that answers is older history: it never counts as unread.
    func requestOlderHistory(for buffer: BufferModel, before time: Date, msgid: String? = nil) {
        let bound = pageBound(before: time, msgid: msgid, skipping: buffer.historySkipsMillisecond == time)
        sendHistory("BEFORE \(buffer.name) \(bound.argument) \(historyLimit)", target: buffer.name, as: .older, from: bound, asked: historyLimit)
    }

    private func loadReactions(for msgids: [String], in buffer: BufferModel) async {
        guard let database = historyReader, !msgids.isEmpty,
              let reactions = try? await database.reactions(in: buffer.id.storeKey, msgids: msgids) else { return }
        for reaction in reactions {
            buffer.setReaction(msgid: reaction.msgid, nick: reaction.nick, emoji: reaction.emoji, active: true)
        }
    }

    // MARK: Outbound

    private func handleSent(_ message: IRCMessage) {
        // Parts and detaches waiting for the bouncer are done once sent.
        noteSentToBouncer(message)
        guard !supports("echo-message"), let target = message.param(0) else { return }
        switch message.command {
        case "PRIVMSG", "NOTICE":
            guard var text = message.param(1) else { return }
            var kind: ChatLineKind = message.command == "NOTICE" ? .notice : .message
            if let ctcp = CTCP.parse(text) {
                guard ctcp.command == "ACTION" else { return }
                kind = .action
                text = ctcp.argument ?? ""
            }
            if target.hasPrefix("*") { return }   // bouncer control messages
            if isOwnBouncerCommand(to: target, text: text) { return }
            let buffer = isupport.isChannel(target) ? ensureBuffer(name: target, kind: .channel) : ensureBuffer(name: target, kind: .query)
            var line = ChatLine(kind: kind, nick: nick, text: text, isSelf: true, replyTo: message.replyTo, tags: message.tags.filter { $0.key.hasPrefix("+") })
            // Sent just now, by this device's clock: no server time to compare.
            line.senderStatus = senderStatus(of: line, in: buffer, serverTime: nil)
            add(line, to: buffer)
        case "TAGMSG":
            guard let msgid = message.replyTo, let buffer = buffer(named: target) else { return }
            if let emoji = message.tags["+draft/react"] { applyReaction(emoji: emoji, msgid: msgid, nick: nick, active: true, in: buffer) }
            if let emoji = message.tags["+draft/unreact"] { applyReaction(emoji: emoji, msgid: msgid, nick: nick, active: false, in: buffer) }
        default:
            break
        }
    }

    public func send(_ message: IRCMessage) {
        guard let client else {
            if echoesWithoutServer { echoAsServer(message) }
            return
        }
        if !expectedBouncerJoins.isEmpty { noteJoinSent(message) }
        Task { await client.send(message) }
    }

    /// Demo networks (`DemoContent`) have no server, so what you send would
    /// go nowhere: with this on, chat comes back as a server echoes it
    /// (echo-message), so sent messages, GIFs and replies show in the
    /// conversation. Off for real networks.
    @ObservationIgnored public var echoesWithoutServer = false

    private func echoAsServer(_ message: IRCMessage) {
        guard ["PRIVMSG", "NOTICE", "TAGMSG"].contains(message.command) else { return }
        var tags = message.tags
        tags["msgid"] = "demo-\(UUID().uuidString)"
        // The demo's time (`--demo-clock`), as its sample lines have.
        tags["time"] = ISO8601DateFormatter().string(from: DemoClock.now)
        let echoed = IRCMessage(tags: tags, source: IRCSource(nick: nick, user: nick, host: "vela.demo"), command: message.command, params: message.params)
        // On the next turn, as a reply from a server would come.
        Task { [weak self] in self?.handle(.message(echoed, batch: nil)) }
    }

    public func sendRaw(_ line: String) {
        guard let client else { return }
        if !expectedBouncerJoins.isEmpty, let message = IRCMessage(line: line) { noteJoinSent(message) }
        Task { await client.sendRaw(line) }
    }

    /// Handles a line typed into the input bar of `buffer`.
    public func submit(_ input: String, in buffer: BufferModel, replyTo: ChatLine? = nil) {
        guard let command = InputCommand.parse(input) else { return }
        perform(command, in: buffer, replyTo: replyTo)
        if case .say = command, buffer.kind != .server, isConnected {
            host?.session(self, didSendComposerMessageIn: buffer)
        }
    }

    func perform(_ command: InputCommand, in buffer: BufferModel, replyTo: ChatLine?) {
        // A bare `/join` joins the channel whose tab it's typed in again, as
        // a bare `/part` leaves it. Anywhere else it says what it takes.
        var command = command
        if case .join(let channels, _) = command, channels.isEmpty {
            command = buffer.kind == .channel ? .join(channels: [buffer.name], keys: []) : .usage(InputCommand.joinUsage)
        }
        let needsConnection: Bool = {
            switch command {
            case .connect, .reconnect, .disconnect, .close, .clear, .ignore, .unignore, .usage, .quit: return false
            default: return true
            }
        }()
        if needsConnection && !isConnected {
            error("Not connected. Use /connect to connect to \(displayName).", in: buffer)
            return
        }

        switch command {
        case .say(let text):
            guard buffer.kind != .server else {
                error("You can't chat in the server buffer. Join a channel with /join #channel, or send raw commands with /raw.", in: buffer)
                return
            }
            sendChat(text, to: buffer, replyTo: replyTo)
        case .action(let text):
            guard buffer.kind != .server else { return }
            let tags = replyTo?.msgid.flatMap { supportsReplies ? ["+draft/reply": $0] : nil } ?? [:]
            send(IRCMessage(tags: tags, command: "PRIVMSG", params: [buffer.name, CTCP.encode("ACTION", text)]))
            typingFinished(in: buffer)
        case .message(let target, let text):
            let destination = isupport.isChannel(target) ? (self.buffer(named: target) ?? buffer) : ensureBuffer(name: target, kind: .query)
            sendChat(text, to: destination, replyTo: nil, explicitTarget: target)
        case .notice(let target, let text):
            for line in IRCMessage.chatLines(command: "NOTICE", target: target, text: text) { send(line) }
        case .query(let nick, let text):
            let query = ensureBuffer(name: nick, kind: .query)
            requestSelection?(query)
            if let text { sendChat(text, to: query, replyTo: nil) }
        case .join(let channels, var keys):
            // A channel you left goes back on the auto-join list, with its
            // key, and anything still waiting for a bouncer (a part or a
            // detach) is off.
            if keys.isEmpty, channels.count == 1, let key = joinKey(forChannel: fold(channels[0])) { keys = [key] }
            for channel in channels { prepareToJoin(fold(channel)) }
            var params = [channels.joined(separator: ",")]
            if !keys.isEmpty { params.append(keys.joined(separator: ",")) }
            send(IRCMessage(command: "JOIN", params: params))
            if let first = channels.first {
                let target = ensureBuffer(name: first, kind: .channel)
                requestSelection?(target)
            }
        case .part(let channel, let reason):
            guard let name = channel ?? (buffer.kind == .channel ? buffer.name : nil) else {
                error("/part must be used in a channel or with a channel name", in: buffer)
                return
            }
            if let channel = self.buffer(named: name), channel.kind == .channel {
                if let requestLeave { requestLeave(channel, reason) } else { leave(channel, reason: reason) }
            } else {
                send(IRCMessage(command: "PART", params: reason.map { [name, $0] } ?? [name]))
                // A hidden channel, parted by name: the bouncer forgets it,
                // and so does Vela.
                forgetHiddenChannel(fold(name))
            }
        case .nick(let newNick):
            send(IRCMessage(command: "NICK", params: [newNick]))
        case .topic(let channel, let text):
            guard let name = channel ?? (buffer.kind == .channel ? buffer.name : nil) else { return }
            send(IRCMessage(command: "TOPIC", params: text.map { [name, $0] } ?? [name]))
        case .away(let message):
            send(IRCMessage(command: "AWAY", params: [message ?? "Away"]))
        case .back:
            send(IRCMessage(command: "AWAY"))
        case .whois(let nick):
            send(IRCMessage(command: "WHOIS", params: [nick]))
        case .mode(let target, let args):
            let name = target ?? (buffer.kind == .server ? nick : buffer.name)
            if args.isEmpty, isupport.isChannel(name) { modeQueries.insert(fold(name)) }
            send(IRCMessage(command: "MODE", params: [name] + args))
        case .kick(let nick, let reason):
            guard buffer.kind == .channel else { return }
            sendKick(nick, reason: reason, in: buffer)
        case .kickBan(let nicks, let reason):
            guard buffer.kind == .channel else { return }
            Task { await self.kickBan(nicks, reason: reason, in: buffer) }
        case .ban(let masks), .unban(let masks):
            guard buffer.kind == .channel else { return }
            let sign: Character = if case .ban = command { "+" } else { "-" }
            Task { await self.setBans(sign: sign, targets: masks, in: buffer) }
        case .quiet(let masks), .unquiet(let masks):
            guard buffer.kind == .channel else { return }
            guard let method = isupport.quietMethod else {
                error("\(displayName) doesn't say how to quiet someone. Ban them instead, or set the mode with /mode.", in: buffer)
                return
            }
            let sign: Character = if case .quiet = command { "+" } else { "-" }
            Task { await self.setQuiets(sign: sign, targets: masks, method: method, in: buffer) }
        case .memberMode(let sign, let mode, let nicks):
            guard buffer.kind == .channel else { return }
            sendModes(sign: sign, mode: mode, arguments: nicks, in: buffer)
        case .invite(let nick, let channel):
            guard let name = channel ?? (buffer.kind == .channel ? buffer.name : nil) else { return }
            send(IRCMessage(command: "INVITE", params: [nick, name]))
        case .ctcp(let target, let ctcpCommand, let argument):
            sendCTCP(ctcpCommand, argument: argument, to: target, from: buffer)
        case .raw(let line):
            sendRaw(line)
        case .quit(let reason):
            disconnect(reason: reason)
        case .connect:
            connect()
        case .disconnect(let reason):
            disconnect(reason: reason)
        case .reconnect:
            reconnect()
        case .close:
            if let requestClose { requestClose(buffer) } else { close(buffer) }
        case .clear:
            buffer.publishStagedLines()
            buffer.lines.removeAll()
        case .ignore(let mask):
            if !config.ignoreMasks.contains(mask) {
                config.ignoreMasks.append(mask)
                rebuildMatchers()
                host?.sessionDidChangeConfig(self)
            }
            info("Ignoring \(mask)", in: buffer)
        case .unignore(let mask):
            config.ignoreMasks.removeAll { $0.caseInsensitiveCompare(mask) == .orderedSame }
            rebuildMatchers()
            host?.sessionDidChangeConfig(self)
            info("No longer ignoring \(mask)", in: buffer)
        case .usage(let usage):
            error("Usage: \(usage)", in: buffer)
        case .unknown(let command, let args):
            sendRaw(args.isEmpty ? command.uppercased() : "\(command.uppercased()) \(args)")
        }
    }

    /// Set by the app so `/join` and `/query` can focus the new buffer.
    @ObservationIgnored public var requestSelection: ((BufferModel) -> Void)?
    /// Set by the app so `/close` removes a channel (or closes a
    /// conversation) the way the window does (see
    /// `AppModel.close(_:reopenable:)`): the selection moves on, and it can
    /// be undone and reopened. Without it, `/close` just closes.
    @ObservationIgnored public var requestClose: ((BufferModel) -> Void)?
    /// Set by the app so `/part` leaves the way Leave Channel does, and can
    /// be undone. Without it, `/part` just leaves.
    @ObservationIgnored public var requestLeave: ((BufferModel, String?) -> Void)?

    private func sendChat(_ text: String, to buffer: BufferModel, replyTo: ChatLine?, explicitTarget: String? = nil) {
        var tags: [String: String] = [:]
        if let msgid = replyTo?.msgid, supportsReplies { tags["+draft/reply"] = msgid }
        let target = explicitTarget ?? buffer.name
        for line in IRCMessage.chatLines(target: target, text: text, tags: tags) {
            send(line)
        }
        typingFinished(in: buffer)
    }

    // MARK: Reactions, replies, redaction

    public func toggleReaction(_ emoji: String, on line: ChatLine, in buffer: BufferModel) {
        guard let msgid = line.msgid, supportsReactions, buffer.kind != .server else { return }
        let alreadyReacted = buffer.reactions(for: msgid).first { $0.emoji == emoji }?.includesSelf ?? false
        let tag = alreadyReacted ? "+draft/unreact" : "+draft/react"
        send(IRCMessage(tags: [tag: emoji, "+draft/reply": msgid], command: "TAGMSG", params: [buffer.name]))
    }

    public func redact(_ line: ChatLine, in buffer: BufferModel, reason: String? = nil) {
        guard let msgid = line.msgid, supportsRedaction else { return }
        send(IRCMessage(command: "REDACT", params: [buffer.name, msgid] + (reason.map { [$0] } ?? [])))
    }

    private func applyReaction(emoji: String, msgid: String, nick: String, active: Bool, in buffer: BufferModel) {
        buffer.setReaction(msgid: msgid, nick: nick, emoji: emoji, active: active)
        // New reactions are saved only with history; a removed one also
        // leaves history saved earlier.
        let storage = historyStorage
        guard storage.saves || (!active && storage.loads) else { return }
        let key = buffer.id.storeKey
        let reaction = ReactionRecord(msgid: msgid, nick: nick, emoji: emoji)
        writeBuffer { try await $0.setReaction(reaction, in: key, active: active) }
    }

    // MARK: Typing

    /// Call on every edit of the input text for `buffer`.
    public func inputChanged(_ text: String, in buffer: BufferModel) {
        guard buffer.kind != .server, isConnected, host?.behavior.sendTypingIndicators ?? true, supportsTyping else { return }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty || trimmed.hasPrefix("/") {
            typingFinished(in: buffer)
            return
        }
        let now = Date()
        if let last = lastTypingSent[buffer.id], last.state == .active, now.timeIntervalSince(last.at) < 3 { return }
        lastTypingSent[buffer.id] = (.active, now)
        send(IRCMessage(tags: ["+typing": "active"], command: "TAGMSG", params: [buffer.name]))
    }

    private func typingFinished(in buffer: BufferModel) {
        guard let last = lastTypingSent[buffer.id], last.state == .active else { return }
        lastTypingSent[buffer.id] = (.done, Date())
        if supportsTyping, isConnected {
            send(IRCMessage(tags: ["+typing": "done"], command: "TAGMSG", params: [buffer.name]))
        }
    }

    private func typingStopped(nick: String, in buffer: BufferModel) {
        buffer.clearTyping(nick: nick)
    }

    private func startTypingSweep() {
        guard typingSweepTask == nil else { return }
        typingSweepTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard let self else { return }
                var anyTyping = false
                for buffer in self.buffers where !buffer.typingNicks.isEmpty {
                    buffer.refreshTyping()
                    anyTyping = anyTyping || !buffer.typingNicks.isEmpty
                }
                if !anyTyping {
                    self.typingSweepTask = nil
                    return
                }
            }
        }
    }

    // MARK: Buffers

    @discardableResult
    public func ensureBuffer(name: String, kind: BufferKind, persist: Bool = true) -> BufferModel {
        let key = fold(name)
        if let existing = bufferIndex[key] { return existing }
        // A hidden channel opened again (shown, joined, messaged) comes back
        // as it was, detached, in its old place.
        let hidden = kind == .channel ? takeHiddenChannel(key) : nil
        let buffer = BufferModel(id: BufferID(networkID: id, foldedName: key), name: name, kind: kind)
        // New buffers go after the others of their kind, like a new tab.
        buffer.sortOrder = (buffers.filter { $0.kind == kind }.map(\.sortOrder).max() ?? -1) + 1
        buffer.selfNick = { [unowned self] in self.nick }
        buffer.memberRank = { [isupport] in isupport.rank(ofSymbol: $0.topPrefix) }
        if let hidden {
            buffer.isMuted = hidden.isMuted
            buffer.lastReadAt = hidden.lastReadAt
            buffer.isDetached = true
        }
        bufferIndex[key] = buffer
        buffers.append(buffer)
        // Opened again on purpose (joined, reopened): no longer leaving it.
        partingChannels.remove(key)
        sortBuffers()
        if let hidden { moveBuffer(buffer, toIndex: hidden.index) }
        if persist || hidden != nil { persistBuffer(buffer) }
        loadRecentScrollback(for: buffer)
        host?.session(self, didOpen: buffer)
        return buffer
    }

    /// Removes a channel or closes a conversation: leaves a joined channel,
    /// takes the buffer out of the list and forgets its saved state. Its
    /// messages stay on disk. The app goes through
    /// `AppModel.close(_:reopenable:)`, which also moves the selection,
    /// takes the channel off the auto-join list and remembers it for
    /// reopening.
    ///
    /// On a bouncer, Vela parts the channel even when it isn't in it here
    /// (detached, or kicked), so the bouncer forgets it too. Disconnected,
    /// the PART waits in networks.json for the next connection.
    public func close(_ buffer: BufferModel) {
        guard buffer.kind != .server else { return }
        host?.session(self, willClose: buffer)
        let folded = buffer.id.foldedName
        if buffer.kind == .channel {
            let bouncerHasIt = isBouncer && (buffer.isJoined || buffer.isDetached || rejoins(buffer))
            cancelDetach(folded)
            pendingJoins.remove(folded)
            quietRejoins.remove(folded)
            lostAt.removeValue(forKey: folded)
            if isConnected, buffer.isJoined || bouncerHasIt {
                send(IRCMessage(command: "PART", params: [buffer.name]))
                partingChannels.insert(folded)
            } else if !isConnected, bouncerHasIt {
                // The bouncer is still in it, and joins Vela into it as Vela
                // connects: part it then.
                addPendingPart(buffer.name)
            }
            leftAutoJoin.removeValue(forKey: folded)
        }
        if buffer.kind == .query {
            // TARGETS won't open it again for what it already had.
            closedConversations[folded] = buffer.currentLines.last { $0.kind.isConversation }?.time ?? Date()
        }
        bufferIndex.removeValue(forKey: folded)
        buffers.removeAll { $0.id == buffer.id }
        autoRejoin.removeValue(forKey: folded)
        stopCatchingUp(folded)
        let key = buffer.id.storeKey
        writeBuffer { try await $0.deleteBuffer(key, keepMessages: true) }
        host?.sessionDidChangeUnreadCounts(self)
        host?.session(self, didClose: buffer)
    }

    /// Leaves a channel but keeps it in the list, not joined, with its
    /// history (`/part`, and Leave Channel on a network without a bouncer).
    /// It comes off the network's auto-join list, so it stays left when you
    /// reconnect; joining it again puts its entry back where it was, with
    /// its key (which stays in the Keychain meanwhile).
    ///
    /// It really parts, even through a bouncer, which then forgets the
    /// channel. Disconnected from a bouncer, the PART waits for the next
    /// connection. Leave Channel on a bouncer detaches instead (`detach`).
    func leave(_ channel: BufferModel, reason: String? = nil) {
        guard channel.kind == .channel else { return }
        let folded = channel.id.foldedName
        let bouncerHasIt = isBouncer && (isIn(channel) || channel.isDetached)
        autoRejoin[folded] = false
        pendingJoins.remove(folded)
        lostAt.removeValue(forKey: folded)
        cancelDetach(folded)
        if let removed = removeAutoJoin(folded) {
            leftAutoJoin[folded] = LeftAutoJoin(entry: removed.entry, index: removed.index)
        }
        // Parted, the bouncer forgets it.
        channel.isDetached = false
        persistBuffer(channel)
        if isConnected {
            send(IRCMessage(command: "PART", params: reason.map { [channel.name, $0] } ?? [channel.name]))
        } else if bouncerHasIt {
            addPendingPart(channel.name)
        }
    }

    /// Joins a channel you left or detached again (Join Channel, undoing
    /// Leave): now when connected, with its key if it has one, or on the
    /// next connect. A channel you left goes back on the auto-join list
    /// where it was. On a bouncer, the JOIN reattaches a detached channel
    /// and the bouncer plays back what you missed.
    public func rejoin(_ channel: BufferModel) {
        guard channel.kind == .channel else { return }
        let folded = channel.id.foldedName
        autoRejoin[folded] = true
        let droppedUnsentDetach = prepareToJoin(folded)
        if isConnected {
            sendJoin(channel)
        } else if droppedUnsentDetach {
            // The bouncer never heard of the detach: it's still in the
            // channel and joins Vela into it as Vela connects.
            channel.isDetached = false
        } else if isBouncer {
            pendingJoins.insert(folded)
        }
        persistBuffer(channel)
    }

    /// Whether you're in `channel`, or will be once connected: what Leave
    /// leaves. A channel you're not in (left, kicked, detached, or not
    /// joined yet while connected) shows dimmed.
    public func isIn(_ channel: BufferModel) -> Bool {
        guard channel.kind == .channel else { return false }
        if channel.isJoined { return true }
        guard !isConnected else { return false }
        return pendingJoins.contains(channel.id.foldedName) || (!channel.isDetached && rejoins(channel))
    }

    /// Whether `buffer` is joined again on the next connect (`/part` says no).
    func rejoins(_ buffer: BufferModel) -> Bool {
        autoRejoin[buffer.id.foldedName] ?? true
    }

    /// Whether `channel` was closed while joined and the server hasn't
    /// confirmed the PART yet.
    private func isParting(_ channel: String) -> Bool {
        !partingChannels.isEmpty && partingChannels.contains(fold(channel)) && buffer(named: channel) == nil
    }

    /// Sends JOIN for `channel`, with its auto-join key if it has one.
    func sendJoin(_ channel: BufferModel) {
        let key = joinKey(forChannel: channel.id.foldedName)
        send(IRCMessage(command: "JOIN", params: [channel.name] + (key.map { [$0] } ?? [])))
    }

    /// The key of `channel`'s auto-join entry (folded name), or of the entry
    /// it had before you left it, if it has one stored.
    func joinKey(forChannel folded: String) -> String? {
        let hasKey = config.autoJoin.contains { $0.hasKey && fold($0.name) == folded }
            || leftAutoJoin[folded]?.entry.hasKey == true
        guard hasKey else { return nil }
        return keychain.secret(account: Keychain.channelKeyAccount(networkID: id, channel: folded))
    }

    /// Takes `folded`'s auto-join entry away (removing a channel): the one
    /// on the list, or the one remembered since you left it. Returns it and
    /// where it was.
    func takeAutoJoin(_ folded: String) -> LeftAutoJoin? {
        if let removed = removeAutoJoin(folded) {
            leftAutoJoin.removeValue(forKey: folded)
            return LeftAutoJoin(entry: removed.entry, index: removed.index)
        }
        return leftAutoJoin.removeValue(forKey: folded)
    }

    /// Remembers the auto-join entry of a channel you left (reopening a
    /// removed channel you'd left), to go back on the list when it's joined.
    func rememberLeftAutoJoin(_ left: LeftAutoJoin, for folded: String) {
        leftAutoJoin[folded] = left
    }

    /// Takes `folded` off the auto-join list (removing a channel) and saves
    /// networks.json. Returns where its entry was, to put it back.
    func removeAutoJoin(_ folded: String) -> (index: Int, entry: AutoJoinChannel)? {
        guard let index = config.autoJoin.firstIndex(where: { fold($0.name) == folded }) else { return nil }
        let entry = config.autoJoin.remove(at: index)
        // A second entry for it would join it again.
        config.autoJoin.removeAll { fold($0.name) == folded }
        host?.sessionDidChangeConfig(self)
        return (index, entry)
    }

    /// Puts an auto-join entry back at `index` (reopening a removed channel)
    /// and saves networks.json.
    func restoreAutoJoin(_ entry: AutoJoinChannel, at index: Int) {
        let folded = fold(entry.name)
        guard !config.autoJoin.contains(where: { fold($0.name) == folded }) else { return }
        config.autoJoin.insert(entry, at: min(max(0, index), config.autoJoin.count))
        host?.sessionDidChangeConfig(self)
    }

    /// Puts back a channel or conversation that `close(_:)` removed, the way
    /// `closed` describes it: in its old place among its siblings, muted or
    /// not, read up to the same point and with the unread count it had. A
    /// channel you were in is joined again now when connected (with its
    /// auto-join key, if it has one), or on the next connect. Returns the
    /// buffer that's already open instead, if the channel or conversation
    /// was opened again meanwhile.
    func reopen(_ closed: ClosedBuffer) -> BufferModel {
        if let existing = buffer(named: closed.name) { return existing }
        let buffer = ensureBuffer(name: closed.name, kind: closed.kind, persist: false)
        buffer.isMuted = closed.isMuted
        buffer.lastReadAt = closed.lastReadAt
        buffer.unreadCount = closed.unreadCount
        buffer.highlightCount = closed.highlightCount
        if closed.unreadCount > 0 { buffer.unreadMarkerAfter = closed.lastReadAt ?? .distantPast }
        if closed.kind == .channel {
            let folded = buffer.id.foldedName
            autoRejoin[folded] = closed.autoRejoin
            let partWasWaiting = removePendingPart(folded)
            if closed.wasHidden {
                // Still on the bouncer, detached: back as it was.
                buffer.isDetached = true
            } else if closed.wasDetached && partWasWaiting {
                // Removed while disconnected, before the part reached the
                // bouncer: detached again, making sure the bouncer has it so.
                buffer.isDetached = true
                addPendingDetach(buffer.name)
            } else if closed.autoRejoin {
                if isConnected {
                    sendJoin(buffer)
                } else if isBouncer {
                    pendingJoins.insert(folded)
                }
            }
        }
        moveBuffer(buffer, toIndex: closed.index)
        persistBuffer(buffer)
        host?.sessionDidChangeUnreadCounts(self)
        return buffer
    }

    /// Clears the unread counts and moves the read position to the newest
    /// line, including lines that arrived while the buffer was on screen.
    public func markRead(_ buffer: BufferModel) {
        let readTo = [buffer.lastReadAt, buffer.currentLines.last?.time].compactMap { $0 }.max() ?? Date()
        // Activity hears either way: a mention can be unread there while the
        // channel's own counts are clear.
        noteRead(buffer, upTo: readTo)
        sendReadMarker(for: buffer, upTo: readTo)
        guard buffer.unreadCount > 0 || buffer.highlightCount > 0 || buffer.lastReadAt != readTo else { return }
        buffer.unreadCount = 0
        buffer.highlightCount = 0
        buffer.lastReadAt = readTo
        persistBuffer(buffer)
        host?.sessionDidChangeUnreadCounts(self)
    }

    /// Moves the read position up to `time` (never back) and recounts what's
    /// still unread after it: ``markRead(_:)`` for everything up to one
    /// message, as Siri's "mark as read" asks. Lines after it that were
    /// never counted (seen on screen, your own, history in a buffer never
    /// read before) stay uncounted.
    public func markRead(_ buffer: BufferModel, upTo time: Date) {
        let readTo = max(buffer.lastReadAt ?? .distantPast, time)
        noteRead(buffer, upTo: readTo)
        sendReadMarker(for: buffer, upTo: readTo)
        // Replayed lines after the read position counted once there was one.
        let countsHistory = buffer.lastReadAt != nil
        // Hidden and ignored lines never count.
        let hiding = lineHiding(for: buffer)
        var unread = 0
        var highlights = 0
        // Lines are in time order: count back to the read position.
        for line in buffer.lines.reversed() {
            guard line.time > readTo else { break }
            guard !line.isHistory || countsHistory, !line.isSelf, line.kind.isConversation, !hiding.excludes(line) else { continue }
            unread += 1
            if line.isHighlight || (buffer.kind == .query && line.kind != .notice) { highlights += 1 }
        }
        unread = min(unread, buffer.unreadCount)
        highlights = min(highlights, buffer.highlightCount)
        guard unread != buffer.unreadCount || highlights != buffer.highlightCount || buffer.lastReadAt != readTo else { return }
        buffer.unreadCount = unread
        buffer.highlightCount = highlights
        buffer.lastReadAt = readTo
        persistBuffer(buffer)
        host?.sessionDidChangeUnreadCounts(self)
    }

    /// Tells the host a channel was read up to `time`, for Activity (only
    /// channels have mentions there).
    private func noteRead(_ buffer: BufferModel, upTo time: Date) {
        guard buffer.kind == .channel else { return }
        host?.session(self, didMarkRead: buffer, upTo: time)
    }

    public func setMuted(_ muted: Bool, for buffer: BufferModel) {
        buffer.isMuted = muted
        persistBuffer(buffer)
        host?.sessionDidChangeUnreadCounts(self)
    }

    func sortBuffers() {
        buffers.sort { lhs, rhs in
            if lhs.kind != rhs.kind { return lhs.kind == .channel }
            if lhs.sortOrder != rhs.sortOrder { return lhs.sortOrder < rhs.sortOrder }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }
    }

    // MARK: Buffer order

    /// The buffers `buffer` can be moved among: the network's channels, or
    /// its queries, in display order.
    public func bufferSiblings(of buffer: BufferModel) -> [BufferModel] {
        buffers.filter { $0.kind == buffer.kind }
    }

    /// Moves `buffer` to `index` among its siblings (see `bufferSiblings(of:)`).
    /// Moving a channel also reorders the auto-join list to match.
    public func moveBuffer(_ buffer: BufferModel, toIndex index: Int) {
        var group = bufferSiblings(of: buffer)
        guard let from = group.firstIndex(where: { $0.id == buffer.id }) else { return }
        let to = min(max(0, index), group.count - 1)
        guard from != to else { return }
        group.remove(at: from)
        group.insert(buffer, at: to)
        applyOrder(group)
    }

    /// Moves `buffer` `offset` places among its siblings (negative is up/left).
    public func moveBuffer(_ buffer: BufferModel, by offset: Int) {
        guard let index = bufferSiblings(of: buffer).firstIndex(where: { $0.id == buffer.id }) else { return }
        moveBuffer(buffer, toIndex: index + offset)
    }

    /// Whether channels and queries are each in alphabetical order.
    public var isBufferOrderAlphabetical: Bool {
        [channels, queries].allSatisfy { group in
            zip(group, group.dropFirst()).allSatisfy { $0.name.localizedCaseInsensitiveCompare($1.name) != .orderedDescending }
        }
    }

    /// Sorts channels and queries alphabetically again.
    public func sortBuffersAlphabetically() {
        for group in [channels, queries] {
            applyOrder(group.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending })
        }
    }

    /// Numbers `group` (buffers of one kind) in its order and saves it,
    /// with the network's `conversationOrder` (which syncs).
    private func applyOrder(_ group: [BufferModel]) {
        guard number(group) else { return }
        sortBuffers()
        if group.first?.kind == .channel { syncAutoJoinOrder() }
        config.conversationOrder = buffers.filter { $0.kind != .server }.map(\.id.foldedName)
        host?.sessionDidChangeConfig(self)
    }

    /// Numbers `group` in its order, saving the buffers that moved.
    /// Returns whether any did.
    private func number(_ group: [BufferModel]) -> Bool {
        var changed = false
        for (index, buffer) in group.enumerated() where buffer.sortOrder != index {
            buffer.sortOrder = index
            persistBuffer(buffer)
            changed = true
        }
        return changed
    }

    /// Puts channels and conversations in the network's
    /// `conversationOrder`, as another device left it (iCloud sync). Ones
    /// it doesn't list go after the others, in their order.
    func applyConversationOrder() {
        let order = config.conversationOrder
        guard !order.isEmpty else { return }
        let position = Dictionary(order.enumerated().map { ($1, $0) }, uniquingKeysWith: { first, _ in first })
        var changed = false
        for group in [channels, queries] {
            let sorted = group.enumerated()
                .sorted { (position[$0.element.id.foldedName] ?? order.count + $0.offset) < (position[$1.element.id.foldedName] ?? order.count + $1.offset) }
                .map(\.element)
            if number(sorted) { changed = true }
        }
        if changed { sortBuffers() }
    }

    /// Reorders the auto-join list to follow the channels' display order.
    /// Entries for channels that aren't open keep their places. The caller
    /// saves the config.
    private func syncAutoJoinOrder() {
        let position = Dictionary(channels.enumerated().map { ($1.id.foldedName, $0) }, uniquingKeysWith: { first, _ in first })
        let slots = config.autoJoin.indices.filter { position[fold(config.autoJoin[$0].name)] != nil }
        guard slots.count > 1 else { return }
        let ordered = slots.map { config.autoJoin[$0] }
            .sorted { (position[fold($0.name)] ?? 0) < (position[fold($1.name)] ?? 0) }
        var autoJoin = config.autoJoin
        for (slot, entry) in zip(slots, ordered) { autoJoin[slot] = entry }
        config.autoJoin = autoJoin
    }

    func persistBuffer(_ buffer: BufferModel) {
        guard database != nil, buffer.kind != .server else { return }
        let record = BufferRecord(
            networkID: id,
            name: buffer.name,
            foldedName: buffer.id.foldedName,
            kind: buffer.kind.rawValue,
            lastReadAt: buffer.lastReadAt,
            isPinned: false,
            isMuted: buffer.isMuted,
            sortOrder: buffer.sortOrder,
            autoRejoin: autoRejoin[buffer.id.foldedName] ?? true,
            isDetached: buffer.isDetached,
            leftAutoJoin: leftAutoJoin[buffer.id.foldedName]
        )
        writeBuffer { try await $0.upsertBuffer(record) }
    }

    /// Writes to the database in the order the session makes its writes:
    /// each waits for the one before. Buffer state is saved whole, so a mute
    /// saved after a read position must land after it, and closing a channel
    /// and reopening it straight away (⌘Z) can't save the reopened channel
    /// before deleting the closed one. Saved messages, reactions and
    /// redactions go through it too.
    func writeBuffer(_ write: @escaping @Sendable (VelaDatabase) async throws -> Void) {
        guard let database else { return }
        let previous = bufferWrites
        bufferWrites = Task {
            await previous?.value
            try? await write(database)
        }
    }

    /// Waits for every write made so far (tests).
    func bufferWritesFinished() async {
        await bufferWrites?.value
    }

    /// Loads a new buffer's newest saved lines. Nothing is read while
    /// history isn't saved (unless history saved earlier was kept).
    private func loadRecentScrollback(for buffer: BufferModel) {
        guard let database = historyReader else { return }
        let key = buffer.id.storeKey
        historyLoads.begin()
        Task { [weak self] in
            defer { self?.historyLoads.end() }
            guard let records = try? await database.latestMessages(in: key, limit: 200) else { return }
            buffer.insertSorted(records.map(ChatLine.init(record:)))
            buffer.hasMoreHistory = true
            await self?.loadReactions(for: records.compactMap(\.msgid), in: buffer)
        }
    }

    /// Returns once the recent lines of every buffer restored or opened
    /// so far have loaded from the message store (`AppModel.ready()`
    /// waits for this, so Siri counts unread lines from them).
    public func recentHistoryLoaded() async {
        await historyLoads.wait()
    }

    func updateMember(_ nick: String, _ update: (inout Member) -> Void) {
        let key = fold(nick)
        for buffer in channels {
            buffer.updateMember(forKey: key, update)
        }
    }

    // MARK: Lines

    /// Adds `line` to `buffer`, saving it and counting it as unread when it
    /// is. `repliesToSelf`: it's a mention because it replies to one of your
    /// lines (`highlight.replies`), which Activity says.
    func add(_ line: ChatLine, to buffer: BufferModel, repliesToSelf: Bool = false) {
        // A copy of a line already shown (a bouncer replaying what we saw
        // live) is neither shown nor stored again.
        if handlingPage != nil { stageLines(of: buffer) }
        guard buffer.append(line, limit: host?.behavior.scrollbackInMemory ?? 1000, page: handlingPage) else { return }
        if let page = handlingPage { historyBatches[page]?.kept += 1 }
        host?.session(self, didAdd: line, to: buffer)
        if buffer.kind != .server || line.kind.isConversation {
            noteReceived(line, in: buffer)
            enqueue(line.record(networkID: id, bufferName: buffer.id.foldedName))
        }
        guard !line.isSelf else { return }
        // Hidden by a word or by hand: it shows collapsed, but never
        // notifies, counts as unread or goes to Activity.
        if line.kind.isConversation, buffer.kind != .server, let hiding = host?.lineHiding, !hiding.isEmpty, hiding.isHidden(line) {
            return
        }
        if line.isHistory {
            countReplayed(line, in: buffer, repliesToSelf: repliesToSelf)
            return
        }

        let visible = host?.isBufferVisible(buffer.id) ?? false
        if !visible && line.kind.isConversation {
            countUnread(line, in: buffer)
            recordActivity(line, in: buffer, repliesToSelf: repliesToSelf)
            host?.sessionDidChangeUnreadCounts(self)
        } else if visible && line.kind.isConversation {
            // Read as it arrives: the other clients hear so before you
            // switch away (`draft/read-marker`).
            keepReadMarkerCurrent(for: buffer)
        }
        // What waited in the socket while iOS had Vela suspended is old
        // news by the time you see it: no banners or sounds for it.
        guard !keptThroughSuspension else { return }
        if line.isHighlight || (buffer.kind == .query && line.kind.isConversation) {
            if !buffer.isMuted || line.isHighlight {
                host?.session(self, didReceiveNotable: line, in: buffer)
            }
        }
    }

    /// Counts `line` as unread (and as a mention when it is one). The New
    /// marker goes where the new lines start as soon as the first arrives,
    /// so a channel left open in an unfocused window shows it without
    /// waiting for focus.
    private func countUnread(_ line: ChatLine, in buffer: BufferModel) {
        if buffer.unreadCount == 0 {
            buffer.unreadMarkerAfter = buffer.lastReadAt ?? .distantPast
        }
        buffer.unreadCount += 1
        if line.isHighlight || (buffer.kind == .query && line.kind != .notice) {
            buffer.highlightCount += 1
        }
    }

    /// A line a bouncer replayed, or chathistory brought. One from after
    /// you last read the buffer is something you missed, so it counts like
    /// a live one: badges, mentions, the New line, the Dock badge and Catch
    /// me up all see it. It never notifies, though: no banners, sounds or
    /// Dock bounces for old news. Lines from before the read position, older
    /// history loaded by scrolling up, and history in a buffer never read
    /// (no read position yet) stay read.
    private func countReplayed(_ line: ChatLine, in buffer: BufferModel, repliesToSelf: Bool) {
        guard line.kind.isConversation, !handlingOlderHistory,
              line.time > (handlingCatchUpFloor ?? .distantPast),
              let lastRead = buffer.lastReadAt, line.time > lastRead else { return }
        if host?.isBufferVisible(buffer.id) ?? false {
            // On screen, so nothing to count, but the New line goes above
            // what was replayed, below what the reader has already seen. A
            // catch-up brings its newest page first, so a later page can
            // land above the line: it moves up.
            if buffer.unreadMarkerAfter.map({ line.time <= $0 }) ?? true {
                buffer.unreadMarkerAfter = max(lastRead, timeOfLine(before: line, in: buffer) ?? lastRead)
            }
            return
        }
        countUnread(line, in: buffer)
        recordActivity(line, in: buffer, repliesToSelf: repliesToSelf)
        scheduleUnreadCountsChange()
    }

    /// Tells the host about a mention in a channel that wasn't on screen,
    /// for Activity: why it's one, and the highlight word it said. Called
    /// for every line counted as unread; only mentions go further, so the
    /// matcher runs again only for them. Muted channels count too, and
    /// `notifications.highlights` doesn't matter: it's only about banners.
    private func recordActivity(_ line: ChatLine, in buffer: BufferModel, repliesToSelf: Bool) {
        guard line.isHighlight, buffer.kind == .channel, let host else { return }
        var reason = ActivityReason.nick
        var word: String?
        // A reply to you is one first, whatever else it says.
        if repliesToSelf {
            reason = .reply
        } else if case .word(let said) = highlightMatcher.match(line.text) {
            reason = .word
            word = said
        }
        host.session(self, didReceiveActivity: line, in: buffer, reason: reason, matchedWord: word)
    }

    /// A history page's lines land in `buffer` out of sight, all at once
    /// when the page ends: the list on screen takes in a page as one
    /// change, rather than laying itself out again for every line.
    private func stageLines(of buffer: BufferModel) {
        buffer.stageLines()
        if !stagedBuffers.contains(where: { $0 === buffer }) { stagedBuffers.append(buffer) }
    }

    /// The staged lines land.
    func publishStagedLines() {
        guard !stagedBuffers.isEmpty else { return }
        for buffer in stagedBuffers { buffer.publishStagedLines() }
        stagedBuffers = []
    }

    /// The time of the line just before `line` in `buffer`. Replayed lines
    /// land at or near the end, so the search from there is short.
    private func timeOfLine(before line: ChatLine, in buffer: BufferModel) -> Date? {
        let lines = buffer.currentLines
        guard let index = lines.lastIndex(where: { $0.id == line.id }), index > lines.startIndex else { return nil }
        return lines[index - 1].time
    }

    /// Tells the host the unread totals changed, a few times a second at
    /// most: a bouncer can replay thousands of lines at once, and the Dock
    /// badge needn't be worked out again for each.
    private func scheduleUnreadCountsChange() {
        guard !unreadCountsChangeScheduled else { return }
        unreadCountsChangeScheduled = true
        Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(150))
            guard let self else { return }
            self.unreadCountsChangeScheduled = false
            self.host?.sessionDidChangeUnreadCounts(self)
        }
    }

    func info(_ text: String, in buffer: BufferModel, kind: ChatLineKind = .info) {
        add(ChatLine(kind: kind, text: text), to: buffer)
    }

    func error(_ text: String, in buffer: BufferModel) {
        add(ChatLine(kind: .error, text: text), to: buffer)
    }

    // MARK: Persistence batching

    /// `history.save`, as the host has it.
    private var historyStorage: HistoryStorage { host?.historyStorage ?? .saveAndLoad }

    /// The database, while saved history may be read from it.
    private var historyReader: VelaDatabase? { historyStorage.loads ? database : nil }

    /// Remembers the newest message (see ``catchUpPoint(for:received:readAt:)``).
    /// Vela's own notes don't count: they're stamped by this device's
    /// clock, the "Disconnected" one when Vela noticed, which can be a
    /// couple of minutes after the connection died. Nor do your own
    /// messages with no msgid (not echoed by the server, so stamped as
    /// they're sent, perhaps into a connection that had died), as
    /// `VelaDatabase.newestMessageTime` counts them, nor the console's
    /// notices (servers greet with them before anything's fetched).
    private func noteReceived(_ line: ChatLine, in buffer: BufferModel) {
        guard line.kind.isConversation, buffer.kind != .server, !line.isSelf || line.msgid != nil else { return }
        if buffer.newestReceivedAt.map({ line.time > $0 }) ?? true { buffer.newestReceivedAt = line.time }
        if newestReceivedAt.map({ line.time > $0 }) ?? true { newestReceivedAt = line.time }
    }

    private func enqueue(_ record: MessageRecord) {
        guard database != nil, historyStorage.saves else { return }
        pendingRecords.append(record)
        guard flushTask == nil else { return }
        flushTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(400))
            self?.flushPendingRecords()
        }
    }

    private func flushPendingRecords() {
        flushTask = nil
        let records = pendingRecords
        pendingRecords = []
        // Saving may have been turned off while these waited.
        guard historyStorage.saves, !records.isEmpty else { return }
        // Spotlight's index of messages, when it's on, hears about the ones
        // that were new once they're written (off the main actor).
        guard let sink = host?.savedMessagesSink else {
            writeBuffer { _ = try await $0.append(records) }
            return
        }
        let context = savedMessagesContext(for: records)
        // Hidden messages are saved, but Spotlight (and Siri, which reads
        // its index) never gets them.
        let hiding = host?.lineHiding ?? .none
        let server = serverBuffer.id.foldedName
        let hidden: Set<UUID> = hiding.isEmpty ? [] : Set(records.lazy.filter { record in
            record.bufferName != server && hiding.isHidden(
                text: record.text, key: LineHiding.key(msgid: record.msgid, id: record.id),
                isSelf: record.isSelf, isConversation: ChatLineKind(rawValue: record.kind)?.isConversation ?? false
            )
        }.map(\.id))
        writeBuffer { database in
            let inserted = try await database.append(records)
            let indexed = hidden.isEmpty ? inserted : inserted.filter { !hidden.contains($0.id) }
            if !indexed.isEmpty { sink.didSave(indexed, context: context) }
        }
    }

    /// Writes lines still waiting for the next batch, and waits until every
    /// write made so far is done (tests).
    func flushPendingRecordsNow() async {
        flushTask?.cancel()
        flushPendingRecords()
        await bufferWritesFinished()
    }

    // MARK: Helpers

    func fold(_ name: String) -> String { isupport.caseMapping.fold(name) }

    /// Whether `nick` is ours, by the network's case mapping.
    public func isSelf(_ nick: String) -> Bool { fold(nick) == fold(self.nick) }

    private func rebuildMatchers() {
        let words = config.highlightWords + (host?.behavior.highlightWords ?? [])
        highlightMatcher = HighlightMatcher(nick: nick, words: words)
        // Compiled only when the masks change, and set only then: the
        // message list watches it.
        if ignoreMatcher.masks != config.ignoreMasks {
            let previous = ignoreMatcher
            ignoreMatcher = IgnoreMatcher(masks: config.ignoreMasks)
            if !Set(config.ignoreMasks).isSubset(of: previous.masks) { ignoredSomeone(previous: previous) }
        }
    }

    /// Re-reads behavior-dependent state (call when settings change).
    public func behaviorDidChange() {
        rebuildMatchers()
    }
}
