// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Observation
import VelaIRC
import VelaStore

/// Finding channels to join: the channel lists of your networks, searched
/// on the device, and erkstats.info for networks across IRC. Only public
/// information; Vela picks and promotes no channel. Shared by Find
/// Channels, Discover and each network's channel list.
@MainActor
@Observable
public final class ChannelDiscovery {
    /// Each network's channel list, by network id.
    public private(set) var lists: [UUID: NetworkChannelList] = [:]
    /// Goes up each time a network's list arrives, for searches to run
    /// again.
    public private(set) var listRevision = 0

    /// Set by the app model that owns it.
    @ObservationIgnored weak var app: AppModel?
    @ObservationIgnored var service: any ChannelSearchService
    @ObservationIgnored private var searchCache: [String: (at: Date, channels: [DiscoveredChannel])] = [:]
    @ObservationIgnored private var largestCache: (at: Date, channels: [DiscoveredChannel])?

    /// How long a network's list is kept before it's asked for again.
    public static let listLifetime: TimeInterval = 15 * 60
    /// How long erkstats' answers are kept (it updates every few minutes).
    static let searchLifetime: TimeInterval = 5 * 60

    init(service: any ChannelSearchService = ErkstatsClient()) {
        self.service = service
    }

    private var settings: SettingsStore? { app?.settings }

    // MARK: Your networks' lists

    /// The list of `session`'s channels, asking the network for it if
    /// there's none yet or it's older than ``listLifetime`` (or `force`).
    @discardableResult
    public func loadList(for session: NetworkSession, force: Bool = false) -> NetworkChannelList {
        let list = lists[session.id] ?? NetworkChannelList(networkID: session.id)
        lists[session.id] = list
        guard !list.isLoading, force || list.isStale else { return list }
        // Demo networks have no server to ask.
        if app?.isDemo == true {
            list.channels = DemoChannelSearch.list(forNetwork: session.displayName).sorted { $0.users > $1.users }
            list.fetchedAt = Date()
            listRevision += 1
            return list
        }
        guard session.isConnected, !session.isBouncerControl else {
            list.problem = session.isBouncerControl ? nil : "\(session.displayName) isn't connected."
            return list
        }
        list.isLoading = true
        list.loaded = 0
        list.problem = nil
        let minimum = settings?[.discoverMinimumPeople] ?? 0
        Task {
            let result = await session.listChannels(minUsers: minimum) { [weak list] count in list?.loaded = count }
            list.channels = result.channels.sorted { $0.users > $1.users }
            list.problem = result.problem
            list.fetchedAt = Date()
            list.isLoading = false
            self.listRevision += 1
        }
        return list
    }

    /// Asks every connected network for its list, for a search across them.
    public func loadLists() {
        for session in searchableSessions { loadList(for: session) }
    }

    /// Networks whose lists can be searched: connected, and not a bouncer's
    /// control connection.
    public var searchableSessions: [NetworkSession] {
        let demo = app?.isDemo == true
        return (app?.sessions ?? []).filter { (demo || $0.isConnected) && !$0.isBouncerControl }
    }

    /// Your networks' channels whose names or topics contain `query`,
    /// busiest first, that the filter allows. An empty query lists each
    /// network's busiest.
    public func searchLists(_ query: String, in networkID: UUID? = nil, limit: Int = 60) -> [DiscoveredChannel] {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        var found: [DiscoveredChannel] = []
        for session in searchableSessions where networkID == nil || session.id == networkID {
            guard let list = lists[session.id] else { continue }
            let network = discoveryNetwork(for: session)
            for channel in list.channels where text.isEmpty || channel.name.lowercased().contains(text) || channel.topic.lowercased().contains(text) {
                found.append(DiscoveredChannel(name: channel.name, network: network, users: channel.users, topic: channel.topic, source: .network(session.id)))
            }
        }
        // Names that match first, then topics; busiest first in each.
        let ranked = found.sorted { a, b in
            let aName = a.name.lowercased().contains(text), bName = b.name.lowercased().contains(text)
            if aName != bName { return aName }
            return (a.users ?? 0) > (b.users ?? 0)
        }
        return Array(filtered(ranked).prefix(limit))
    }

    // MARK: Other networks (erkstats.info)

    /// Whether searching beyond your networks is on (`discover.otherNetworks`).
    public var searchesOtherNetworks: Bool { settings?[.discoverOtherNetworks] ?? false }

    /// Channels across IRC matching `query`, from erkstats.info, without
    /// the ones on networks you've added (their own lists answer for
    /// those) unless `includingYours`.
    public func searchOtherNetworks(_ query: String, includingYours: Bool = false, limit: Int = 60) async throws -> [DiscoveredChannel] {
        guard searchesOtherNetworks else { return [] }
        if let known = knownSearch(query, includingYours: includingYours), known.isFresh { return known.channels }
        let key = Self.searchKey(query)
        let channels = try await service.searchChannels(key, limit: limit)
        searchCache[key] = (Date(), channels)
        if searchCache.count > 64 { searchCache.removeAll() }
        return shown(channels, includingYours: includingYours)
    }

    /// The busiest channels across IRC's biggest networks.
    public func largestChannels(limit: Int = 30) async throws -> [DiscoveredChannel] {
        guard searchesOtherNetworks else { return [] }
        if let known = knownLargestChannels(limit: limit), known.isFresh { return known.channels }
        let channels = try await service.largestChannels(limit: 80)
        largestCache = (Date(), channels)
        return Array(filtered(channels).prefix(limit))
    }

    /// A topic's channels: each of its words searched, merged in turn so
    /// the best of each comes first.
    public func channels(about topic: DiscoveryTopic, limit: Int = 40) async throws -> [DiscoveredChannel] {
        var lists: [[DiscoveredChannel]] = []
        for term in topic.terms {
            lists.append(try await searchOtherNetworks(term, includingYours: true, limit: limit))
        }
        return Self.merged(lists, limit: limit)
    }

    /// What erkstats.info answered before, shown as its searches show it,
    /// without asking again: Discover shows it at once (the busiest
    /// channels as a search is cleared, a topic chosen again), and asks
    /// again only if it's old.
    public struct KnownChannels: Sendable {
        public let channels: [DiscoveredChannel]
        /// Recent enough (``ChannelDiscovery/searchLifetime``) that the
        /// search would answer with it rather than ask.
        public let isFresh: Bool
    }

    /// ``searchOtherNetworks(_:includingYours:limit:)``'s last answer for
    /// `query`, if it has one.
    public func knownSearch(_ query: String, includingYours: Bool = false) -> KnownChannels? {
        guard searchesOtherNetworks, let cached = searchCache[Self.searchKey(query)] else { return nil }
        return KnownChannels(channels: shown(cached.channels, includingYours: includingYours), isFresh: Self.isFresh(cached.at))
    }

    /// ``largestChannels(limit:)``'s last answer, if it has one.
    public func knownLargestChannels(limit: Int = 30) -> KnownChannels? {
        guard searchesOtherNetworks, let cached = largestCache else { return nil }
        return KnownChannels(channels: Array(filtered(cached.channels).prefix(limit)), isFresh: Self.isFresh(cached.at))
    }

    /// ``channels(about:limit:)``'s last answer, if each of the topic's
    /// words has one.
    public func knownChannels(about topic: DiscoveryTopic, limit: Int = 40) -> KnownChannels? {
        var lists: [[DiscoveredChannel]] = []
        var isFresh = true
        for term in topic.terms {
            guard let known = knownSearch(term, includingYours: true) else { return nil }
            lists.append(known.channels)
            isFresh = isFresh && known.isFresh
        }
        return KnownChannels(channels: Self.merged(lists, limit: limit), isFresh: isFresh)
    }

    private static func searchKey(_ query: String) -> String {
        query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    private static func isFresh(_ at: Date) -> Bool {
        Date().timeIntervalSince(at) < searchLifetime
    }

    /// A search's answer as it's shown: without your networks' channels
    /// (unless `includingYours`), and what the filter allows.
    private func shown(_ channels: [DiscoveredChannel], includingYours: Bool) -> [DiscoveredChannel] {
        filtered(includingYours ? channels : channels.filter { session(for: $0.network) == nil })
    }

    /// Lists merged in turn, so the best of each comes first.
    private static func merged(_ lists: [[DiscoveredChannel]], limit: Int) -> [DiscoveredChannel] {
        var merged: [DiscoveredChannel] = []
        var seen: Set<String> = []
        for index in 0..<(lists.map(\.count).max() ?? 0) {
            for list in lists where index < list.count {
                if seen.insert(list[index].id).inserted { merged.append(list[index]) }
            }
        }
        return Array(merged.prefix(limit))
    }

    // MARK: Filtering

    /// What the filter allows: not for adults (unless shown), enough
    /// people, not hidden.
    public func filtered(_ channels: [DiscoveredChannel]) -> [DiscoveredChannel] {
        let showAdult = settings?[.discoverShowAdultChannels] ?? false
        let minimum = settings?[.discoverMinimumPeople] ?? 0
        let hidden = hiddenChannels
        return channels.filter { ChannelSafety.allows($0, showAdult: showAdult, minimumPeople: minimum, hidden: hidden) }
    }

    /// How many of `channels` the filter leaves out, for "84 hidden".
    public func hiddenCount(in channels: [DiscoveredChannel]) -> Int {
        channels.count - filtered(channels).count
    }

    public var hiddenChannels: Set<String> {
        Set(settings?[.discoverHiddenChannels] ?? [])
    }

    /// Hides `channel` from Find Channels and Discover, on every device
    /// that syncs.
    public func hide(_ channel: DiscoveredChannel) {
        guard let settings else { return }
        var hidden = settings[.discoverHiddenChannels]
        guard !hidden.contains(channel.id) else { return }
        hidden.append(channel.id)
        settings[.discoverHiddenChannels] = hidden
    }

    public func unhide(_ id: String) {
        guard let settings else { return }
        settings[.discoverHiddenChannels] = settings[.discoverHiddenChannels].filter { $0 != id }
    }

    // MARK: Networks

    /// The network you've added that `network` is, if any: by the name it
    /// gives itself (NETWORK=, which a bouncer passes on), else by address.
    public func session(for network: DiscoveryNetwork) -> NetworkSession? {
        let sessions = (app?.sessions ?? []).filter { !$0.isBouncerControl }
        let name = Self.normalized(network.name)
        if let byName = sessions.first(where: { session in
            [session.isupport.network, session.config.name].compactMap { $0 }.contains { Self.normalized($0) == name }
        }) { return byName }
        let host = network.host.lowercased()
        return sessions.first { $0.config.host.lowercased() == host }
    }

    /// "Libera.Chat" and "libera chat" are the same network.
    nonisolated static func normalized(_ name: String) -> String {
        name.lowercased().filter { $0.isLetter || $0.isNumber }
    }

    /// The website erkstats.info gave for `session`'s network in an answer
    /// Vela already has (Discover or Find Channels searched it lately).
    /// Never asks: nil when no answer named it.
    public func knownWebsite(for session: NetworkSession) -> URL? {
        let names = [session.isupport.network, session.config.name].compactMap { $0 }.map(Self.normalized)
        let hosts = [session.config.host, session.serverName].compactMap { $0?.lowercased() }
        let answers = searchCache.values.map(\.channels) + [largestCache?.channels ?? []]
        for channels in answers {
            for channel in channels {
                guard let website = channel.network.website else { continue }
                if names.contains(Self.normalized(channel.network.name)) || hosts.contains(channel.network.host.lowercased()) {
                    return website
                }
            }
        }
        return nil
    }

    public func discoveryNetwork(for session: NetworkSession) -> DiscoveryNetwork {
        DiscoveryNetwork(name: session.displayName, host: session.config.host, port: session.config.port, tls: session.config.useTLS)
    }

    // MARK: Channel links

    /// The link Copy Link and Share… give for `channel`: for one from a
    /// network you've added's own list, as the sidebar makes it (never a
    /// bouncer's address, ``JoinLink/link(for:on:app:)``); otherwise from
    /// the address erkstats.info gave (``DiscoveredChannel/joinLink``).
    public func joinLink(for channel: DiscoveredChannel) -> JoinLink? {
        if case .network(let id) = channel.source, let session = app?.session(for: id) {
            return JoinLink.link(for: channel.name, on: session, app: app)
        }
        return channel.joinLink
    }

    /// The network you've added that a channel link's server is, if any:
    ///
    /// 1. One that connects to that address (through soju, the address
    ///    the bouncer connects to).
    /// 2. For a network Vela knows, one that's that network: by its
    ///    address or its server's name (Libera.Chat at
    ///    irc.eu.libera.chat), or the name it gives itself (through a
    ///    bouncer).
    /// 3. One ``session(for:)`` finds by name: a network a link added
    ///    before, named after its address.
    ///
    /// Of several, the one you're looking at, else a connected one. Never
    /// a bouncer's control connection, which has no channels.
    public func session(for link: JoinLink) -> NetworkSession? {
        session(host: link.host, network: link.network)
    }

    /// The network you've added that an `irc://` or `ircs://` link's
    /// server is, if any, found as a channel link's is (above): by the
    /// host the link gives, or the network Vela knows there.
    public func session(for link: IRCLink) -> NetworkSession? {
        session(host: link.host, network: link.network)
    }

    private func session(host: String, network: DiscoveryNetwork) -> NetworkSession? {
        guard let app else { return nil }
        let sessions = app.automationSessions.filter { !$0.isBouncerControl }
        func preferred(_ matches: [NetworkSession]) -> NetworkSession? {
            if let selected = app.selectedSession, matches.contains(where: { $0 === selected }) { return selected }
            return matches.first(where: \.isConnected) ?? matches.first
        }
        if let session = preferred(sessions.filter({ addresses(of: $0).contains(host) })) {
            return session
        }
        if let known = KnownNetworks.network(matching: DiscoveryNetwork(name: host, host: host)),
           let session = preferred(sessions.filter({ knownNetwork(of: $0)?.id == known.id })) {
            return session
        }
        return session(for: network).flatMap { found in sessions.contains { $0 === found } ? found : nil }
    }

    /// The channel a link names, for Quick Connect: on the network Vela
    /// knows at its address, or on the address itself.
    public func channel(for link: JoinLink) -> DiscoveredChannel {
        DiscoveredChannel(name: link.channel, network: link.network, topic: "", source: .link)
    }

    /// Quick Connect for an `irc://` or `ircs://` link on a network you
    /// haven't added: its channel (with its key), else the network alone
    /// (then its channels) or a private conversation, on the network Vela
    /// knows at its address or on the address itself, always with TLS.
    /// An `irc://` link also carries its plain address, which Quick
    /// Connect offers only once the secure connection failed.
    public func offer(for link: IRCLink) -> QuickConnectOffer {
        let network = link.network
        let goal: QuickConnectOffer.Goal = switch link.target {
        case .channel(let name, let key):
            .join(DiscoveredChannel(name: name, network: network, topic: "", source: .link), key: key)
        case .network:
            .channelList
        case .person(let nick):
            .conversation(nick)
        }
        return QuickConnectOffer(network: network, goal: goal, isFromLink: true, plainNetwork: link.plainNetwork)
    }

    /// The addresses `session` connects to, in lowercase: its own when it
    /// connects directly, the one its soju bouncer connects to (as the
    /// bouncer says). None through ZNC, which doesn't say.
    private func addresses(of session: NetworkSession) -> [String] {
        switch session.config.bouncerKind {
        case .none: [session.config.host.lowercased()]
        case .soju: JoinLink.bouncerNetwork(of: session, app: app)?.attributes["host"].map { [$0.lowercased()] } ?? []
        case .znc: []
        }
    }

    /// The network Vela knows `session` to be: by the address it connects
    /// to or its server's name (directly), else by the name it gives
    /// itself (NETWORK=) or you gave it.
    private func knownNetwork(of session: NetworkSession) -> KnownNetwork? {
        var hosts = addresses(of: session)
        if session.config.bouncerKind == .none, let server = session.serverName { hosts.append(server) }
        return KnownNetworks.network(forHosts: hosts)
            ?? JoinLink.known(names: [session.isupport.network, session.config.name].compactMap { $0 })
    }

    /// Whether you're in `channel` now. A view that asks sees it change
    /// as you join: the buffer's `isJoined` once it's there, and the
    /// session's buffers until then (its index by name isn't observed).
    public func isJoined(_ channel: DiscoveredChannel) -> Bool {
        guard let session = session(for: channel.network) else { return false }
        guard let buffer = session.buffer(named: channel.name) else {
            _ = session.buffers.count
            return false
        }
        return buffer.isJoined
    }

    /// One of demo mode's channels across IRC ("#python", "OFTC/#tor"),
    /// for its launch arguments.
    public static func demoChannel(_ spec: String) -> DiscoveredChannel? {
        DemoChannelSearch.channel(spec)
    }

    /// The nick to join a new network with: Your Identity's, or without
    /// one, the one your networks use most. In demo mode, the demo's own
    /// (never your account's name, in a screenshot or a video).
    public var preferredNick: String? {
        if app?.isDemo == true { return DemoContent.nick }
        if let identity = app?.identity, identity.hasNick { return identity.nick }
        let nicks = (app?.networkStore.networks ?? []).filter { $0.parentNetworkID == nil && $0.bouncerKind == .none }.map(\.nick)
        let counts = Dictionary(nicks.map { ($0, 1) }, uniquingKeysWith: +)
        return counts.max { $0.value < $1.value || ($0.value == $1.value && $0.key > $1.key) }?.key
    }

    // MARK: Joining

    /// How far joining a channel on a new network has got (Quick Connect).
    public enum JoinStep: Sendable, Equatable {
        /// Connecting to the network and registering.
        case connecting
        /// Connected; waiting for the server to let you into the channel.
        case joining
    }

    /// An account to log in to as Vela connects (SASL PLAIN), from Quick
    /// Connect's "I have an account" fold. Saved as the network editor
    /// saves one: the account in networks.json, the password in the
    /// Keychain.
    public struct Login: Sendable, Equatable, CustomStringConvertible, CustomReflectable {
        /// The account name; empty uses the nickname, as the network
        /// editor does.
        public var account: String
        public var password: String

        public init(account: String, password: String) {
            self.account = account
            self.password = password
        }

        /// No login: for ``retryJoin(_:on:nick:login:timeout:progress:)``
        /// to join without logging in from then on.
        public static let noAccount = Login(account: "", password: "")

        /// Whether there's no password, without which there's no login.
        public var isEmpty: Bool { password.isEmpty }

        /// The account name to save: nil for the nickname.
        var savedAccount: String? {
            let account = account.trimmingCharacters(in: .whitespaces)
            return account.isEmpty ? nil : account
        }

        // Never the password, in a log, a dump or a test's failure.
        public var description: String { "Login(account: \(account), password: \(isEmpty ? "none" : "redacted"))" }
        public var customMirror: Mirror { Mirror(self, children: ["account": account, "password": isEmpty ? "none" : "redacted"]) }
    }

    /// How long joining on a new network waits for the network and the
    /// channel before giving up.
    public static let joinTimeout: Duration = .seconds(20)

    /// How long joining waits when it's given no `timeout`:
    /// ``joinTimeout``. Tests on a busy machine wait longer, since a
    /// stalled runner can take that long to answer.
    var defaultTimeout: Duration = ChannelDiscovery.joinTimeout

    /// The network `channel` is on, as Vela would add it: Vela's own
    /// values for a network it knows (``KnownNetworks``), erkstats.info's
    /// otherwise.
    public func networkToAdd(for channel: DiscoveredChannel) -> DiscoveryNetwork {
        networkToAdd(for: channel.network)
    }

    /// `given` as Vela would add it: Vela's own values for a network it
    /// knows, `given` otherwise.
    public func networkToAdd(for given: DiscoveryNetwork) -> DiscoveryNetwork {
        guard let known = KnownNetworks.network(matching: given) else { return given }
        var network = known.discoveryNetwork
        network.slug = given.slug
        network.people = given.people
        return network
    }

    /// Joins `channel` and selects it.
    ///
    /// - On a network you've added, as `/join` does.
    /// - On one you haven't (Quick Connect): adds it with `nick`
    ///   (``preferredNick`` by default) and `login`, if there is one,
    ///   waits up to `timeout` for it to connect and for the server to let
    ///   you in, reporting each `step`, then selects the channel. When that
    ///   doesn't work, it throws a ``DiscoveryError`` that says why; the
    ///   network stays added (and stops trying to connect), for
    ///   ``retryJoin(_:on:nick:login:address:timeout:progress:)`` or to fix
    ///   in Settings. With a login, a connection whose login fails stops
    ///   there, never joining as someone not logged in (as every network
    ///   with a login does: `NetworkSession.stoppedAtLogin`).
    ///
    /// A `key` (an `irc://` link's `?key=`) joins with it, and is kept in
    /// the Keychain with the network's channel, as the network editor keeps
    /// one.
    ///
    /// In demo mode nothing connects: the demo's network for it is added.
    @discardableResult
    public func join(
        _ channel: DiscoveredChannel,
        key: String? = nil,
        nick: String? = nil,
        login: Login? = nil,
        timeout: Duration? = nil,
        progress: (JoinStep) -> Void = { _ in }
    ) async throws -> BufferModel {
        guard let app else { throw AppActionError.unknownNetwork }
        if let session = session(for: channel.network) {
            let buffer = try await app.join(channel.name, on: session.id, key: key)
            app.select(buffer)
            return buffer
        }
        let nick = try nickToAdd(nick)
        let network = networkToAdd(for: channel)
        if app.isDemo {
            return await DemoContent.quickConnect(channel, network: network, nick: nick, account: demoAccount(login, nick: nick), app: app, progress: progress)
        }
        let session = try add(network, nick: nick, login: login, channel: channel.name, key: key)
        guard let buffer = try await finish(joining: channel.name, on: session, timeout: timeout ?? defaultTimeout, progress: progress) else {
            throw AppActionError.unknownNetwork
        }
        return buffer
    }

    /// Connects to `network`, one you haven't added, and joins nothing (an
    /// `irc://` or `ircs://` link without a channel): adds it as
    /// ``join(_:key:nick:login:timeout:progress:)`` does, with Vela's own
    /// values for a network it knows, and waits up to `timeout` for it to
    /// connect, reporting ``JoinStep/connecting``. Throws a
    /// ``DiscoveryError`` that says why not; the network stays added, for
    /// ``retryConnect(on:nick:login:address:timeout:progress:)``. A
    /// network you've added already is returned as it is.
    ///
    /// In demo mode nothing connects: the demo's network for it is added.
    @discardableResult
    public func connect(
        to given: DiscoveryNetwork,
        nick: String? = nil,
        login: Login? = nil,
        timeout: Duration? = nil,
        progress: (JoinStep) -> Void = { _ in }
    ) async throws -> NetworkSession {
        guard let app else { throw AppActionError.unknownNetwork }
        if let session = session(for: given) { return session }
        let nick = try nickToAdd(nick)
        let network = networkToAdd(for: given)
        if app.isDemo {
            return await DemoContent.quickConnect(to: network, nick: nick, account: demoAccount(login, nick: nick), app: app, progress: progress)
        }
        let session = try add(network, nick: nick, login: login)
        _ = try await finish(joining: nil, on: session, timeout: timeout ?? defaultTimeout, progress: progress)
        return session
    }

    /// Try Again, after joining on a new network didn't work: with `nick`
    /// if it's another one, and `login` if there's a new one (saved in
    /// the network and the Keychain; ``Login/noAccount`` stops logging in,
    /// nil keeps the network's own), connects `networkID` again (or,
    /// still connected, asks for the channel again) and waits as
    /// ``join(_:key:nick:login:timeout:progress:)`` does. An `address`
    /// connects there instead, from then on: Connect Without Encryption,
    /// for an `irc://` link whose secure connection failed.
    @discardableResult
    public func retryJoin(
        _ channel: DiscoveredChannel,
        on networkID: UUID,
        nick: String,
        login: Login? = nil,
        address: DiscoveryNetwork? = nil,
        timeout: Duration? = nil,
        progress: (JoinStep) -> Void = { _ in }
    ) async throws -> BufferModel {
        guard let app else { throw AppActionError.unknownNetwork }
        let session = try prepareRetry(on: networkID, nick: nick, login: login, address: address)
        session.forgetJoinRefusal(channel.name)
        if app.isDemo {
            let buffer = try await app.join(channel.name, on: session.id, key: nil)
            app.select(buffer)
            return buffer
        }
        if session.connectionState == .disconnected {
            session.connect()
        } else if session.isConnected, session.buffer(named: channel.name)?.isJoined != true {
            _ = try await app.join(channel.name, on: session.id, key: nil)
        }
        guard let buffer = try await finish(joining: channel.name, on: session, timeout: timeout ?? defaultTimeout, progress: progress) else {
            throw AppActionError.unknownNetwork
        }
        return buffer
    }

    /// Try Again for ``connect(to:nick:login:timeout:progress:)``: as
    /// ``retryJoin(_:on:nick:login:address:timeout:progress:)`` does,
    /// joining nothing.
    @discardableResult
    public func retryConnect(
        on networkID: UUID,
        nick: String,
        login: Login? = nil,
        address: DiscoveryNetwork? = nil,
        timeout: Duration? = nil,
        progress: (JoinStep) -> Void = { _ in }
    ) async throws -> NetworkSession {
        guard let app else { throw AppActionError.unknownNetwork }
        let session = try prepareRetry(on: networkID, nick: nick, login: login, address: address)
        if app.isDemo { return session }
        if session.connectionState == .disconnected { session.connect() }
        _ = try await finish(joining: nil, on: session, timeout: timeout ?? defaultTimeout, progress: progress)
        return session
    }

    /// The nickname to add a network with: `nick`, else ``preferredNick``;
    /// or throws why there's none that will do.
    private func nickToAdd(_ nick: String?) throws -> String {
        guard let nick = (nick ?? preferredNick)?.trimmingCharacters(in: .whitespaces), !nick.isEmpty else {
            throw DiscoveryError.needsNick
        }
        if let problem = Nickname.problem(nick) { throw DiscoveryError.invalidNick(problem) }
        return nick
    }

    /// The account the demo says it logged in as. Never the password:
    /// nothing of it goes anywhere.
    private func demoAccount(_ login: Login?, nick: String) -> String? {
        login.flatMap { $0.isEmpty ? nil : ($0.savedAccount ?? nick) }
    }

    /// Adds `network` (and connects it), to join `channel` (with its `key`)
    /// as it connects, or nothing.
    private func add(_ network: DiscoveryNetwork, nick: String, login: Login?, channel: String? = nil, key: String? = nil) throws -> NetworkSession {
        guard let app else { throw AppActionError.unknownNetwork }
        // Your Identity's nickname is left for it to fill in, with its
        // backups, so the network follows it if it changes.
        let followsIdentity = app.identity.hasNick && nick.caseInsensitiveCompare(app.identity.nick) == .orderedSame
        var config = NetworkConfig(
            name: network.name,
            host: network.host,
            port: network.port,
            useTLS: network.tls,
            nick: followsIdentity ? "" : nick,
            autoJoin: channel.map { [AutoJoinChannel(name: $0, hasKey: key != nil)] } ?? []
        )
        config.allowInvalidCertificates = network.tls && (KnownNetworks.network(matching: network)?.allowsInvalidCertificates ?? false)
        if let channel, let key {
            // Where the network editor keeps a channel's key, which the
            // connection reads as it joins (and Try Again does).
            let folded = ISupport().caseMapping.fold(channel)
            try? app.keychain.setSecret(key, account: Keychain.channelKeyAccount(networkID: config.id, channel: folded))
        }
        var secrets = NetworkSecrets()
        if let login, !login.isEmpty {
            // As the network editor saves SASL PLAIN.
            config.saslKind = .plain
            config.saslAccount = login.savedAccount
            secrets.saslPassword = login.password
        }
        app.addNetwork(config, secrets: secrets, selectsConsole: false)
        guard let session = app.session(for: config.id) else { throw AppActionError.unknownNetwork }
        return session
    }

    /// `networkID`'s session, with `nick`, `login` and `address` saved in
    /// its settings where they're new (which reconnects it, if it's
    /// connected).
    private func prepareRetry(on networkID: UUID, nick: String, login: Login?, address: DiscoveryNetwork?) throws -> NetworkSession {
        guard let app, let session = app.session(for: networkID) else { throw AppActionError.unknownNetwork }
        let nick = nick.trimmingCharacters(in: .whitespaces)
        if let problem = Nickname.problem(nick) { throw DiscoveryError.invalidNick(problem) }
        guard !app.isDemo else { return session }
        var config = session.config
        if nick != config.nick {
            if config.username == config.nick { config.username = nick }
            if config.realname == config.nick { config.realname = nick }
            config.nick = nick
        }
        if let address {
            config.host = address.host
            config.port = address.port
            config.useTLS = address.tls
            if !address.tls { config.allowInvalidCertificates = false }
        }
        let secrets = login.flatMap { relogin(config: &config, with: $0, secrets: app.secrets(for: networkID)) }
        if config != session.config || secrets != nil {
            // Reconnects a connected network with a new nick, account or
            // address.
            app.updateNetwork(config, secrets: secrets)
        }
        return session
    }

    /// Puts `login` in `config` and returns the secrets to save with it
    /// (`secrets`, with its password); nil when the network has that login
    /// already.
    private func relogin(config: inout NetworkConfig, with login: Login, secrets: NetworkSecrets) -> NetworkSecrets? {
        var secrets = secrets
        if login.isEmpty {
            guard config.saslKind == .plain else { return nil }
            config.saslKind = .none
            config.saslAccount = nil
            secrets.saslPassword = nil
            return secrets
        }
        let unchanged = config.saslKind == .plain && config.saslAccount == login.savedAccount && secrets.saslPassword == login.password
        guard !unchanged else { return nil }
        config.saslKind = .plain
        config.saslAccount = login.savedAccount
        secrets.saslPassword = login.password
        return secrets
    }

    /// Waits for `session` to connect and, with a channel's `name`, for the
    /// server to let you into it (or the channel it sends you to), then
    /// selects the channel and returns it; or throws why not. Without a
    /// channel, it returns nil once the network's connected.
    private func finish(
        joining name: String?,
        on session: NetworkSession,
        timeout: Duration,
        progress: (JoinStep) -> Void
    ) async throws -> BufferModel? {
        guard let app else { throw AppActionError.unknownNetwork }
        let clock = app.actionClock
        let deadline = clock.now() + timeout
        var target = name
        var followed: Set<String> = Set([name].compactMap { $0 }.map(session.fold))
        var step: JoinStep?
        while true {
            let now: JoinStep = session.isConnected && target != nil ? .joining : .connecting
            if now != step {
                step = now
                progress(now)
            }
            if let refusal = session.loginRefusal {
                // Logging in comes first, while connecting. A server that
                // closes the connection for it is answered here too.
                session.disconnect()
                throw DiscoveryError(refusal, network: session.displayName)
            }
            if let refusal = session.registrationNickRefusal {
                session.disconnect()
                throw DiscoveryError(refusal, network: session.displayName)
            }
            if let name = target {
                if let refusal = session.joinRefusals[session.fold(name)] {
                    // The server sent you on: wait for that channel instead.
                    if case .forwarded(let other) = refusal, followed.insert(session.fold(other)).inserted {
                        target = other
                        continue
                    }
                    throw DiscoveryError(refusal, channel: name, network: session.displayName)
                }
                if let buffer = session.buffer(named: name), buffer.isJoined {
                    app.select(buffer)
                    return buffer
                }
            } else if session.isConnected {
                return nil
            }
            if session.connectionState == .disconnected, let reason = session.lastError {
                // It would keep trying on its own; Try Again connects.
                session.disconnect()
                throw DiscoveryError.connectionFailed(reason: reason, network: session.displayName)
            }
            if clock.now() >= deadline {
                if !session.isConnected { session.disconnect() }
                throw DiscoveryError.timedOut(network: session.displayName)
            }
            try await clock.sleep(.milliseconds(100))
        }
    }
}

/// Why joining from Find Channels, Discover or the welcome screen didn't
/// work, in plain words (``errorDescription``), with what to do about it
/// (``recoverySuggestion``, and ``fix`` for the buttons to offer).
nonisolated public enum DiscoveryError: Error, Equatable, LocalizedError {
    /// What would put it right.
    public enum Fix: Sendable, Equatable {
        /// Choose another nickname and try again.
        case chooseNick
        /// Check the network's address or security in its settings.
        case editNetwork
        /// Register the nickname (the network's guide says how), log in,
        /// then try again.
        case registerNick
        /// Nothing Vela can change: the channel's operators decide (the
        /// network's website or help channel reaches them).
        case askTheChannel
        /// Try again, maybe later.
        case tryAgain
        /// Correct the account and password (or leave them out), then try
        /// again: Quick Connect shows its login.
        case logIn
        /// An `irc://` link's secure connection didn't work: try again,
        /// or connect without encryption, after Quick Connect's warning.
        case connectWithoutEncryption
    }

    /// There's no nick to use for a new network yet.
    case needsNick
    /// The nickname isn't one IRC allows (``Nickname/problem(_:)``).
    case invalidNick(String)
    /// Someone on the network is using the nickname (433).
    case nickInUse(nick: String, network: String)
    /// The network doesn't allow the nickname (432).
    case nickNotAllowed(nick: String, network: String)
    /// The network turned the account and password down (904, 902), or
    /// closed the connection while logging in.
    case loginFailed(network: String)
    /// The network has no logging in as Vela connects (no SASL).
    case loginUnavailable(network: String)
    /// The keychain didn't keep the password just entered, so Vela didn't
    /// connect without it (``LoginRefusal/passwordMissing``).
    case passwordNotSaved(network: String)
    /// Couldn't reach the network: no such address, refused, dropped.
    case cannotConnect(network: String, reason: String)
    /// The secure (TLS) connection didn't work: the certificate was
    /// rejected, or the handshake failed.
    case secureConnectionFailed(network: String, reason: String)
    /// Only registered (logged-in) nicknames may join (477, +r).
    case needsRegisteredNick(channel: String, network: String)
    /// You're banned from the channel (474).
    case banned(channel: String, network: String)
    /// The channel is invite-only (473).
    case inviteOnly(channel: String, network: String)
    /// The channel needs a key (475).
    case needsKey(channel: String, network: String)
    /// The channel is full (471).
    case channelFull(channel: String, network: String)
    /// The server turned the JOIN away for another reason, in its words.
    case refused(channel: String, network: String, reason: String)
    /// No answer in time (``ChannelDiscovery/joinTimeout``).
    case timedOut(network: String)
    /// An `irc://` link's secure connection didn't work (Vela tries TLS
    /// first, though the link doesn't ask for it): it couldn't connect,
    /// the handshake failed, or no answer came before it connected.
    case noSecureConnection(network: String, reason: String)

    init(_ refusal: NickRefusal, network: String) {
        self = refusal.isInUse ? .nickInUse(nick: refusal.nick, network: network) : .nickNotAllowed(nick: refusal.nick, network: network)
    }

    init(_ refusal: LoginRefusal, network: String) {
        self = if refusal.isPasswordMissing {
            .passwordNotSaved(network: network)
        } else {
            refusal.isOffered ? .loginFailed(network: network) : .loginUnavailable(network: network)
        }
    }

    init(_ refusal: JoinRefusal, channel: String, network: String) {
        switch refusal {
        case .needsRegisteredNick: self = .needsRegisteredNick(channel: channel, network: network)
        case .banned: self = .banned(channel: channel, network: network)
        case .inviteOnly: self = .inviteOnly(channel: channel, network: network)
        case .needsKey: self = .needsKey(channel: channel, network: network)
        case .full: self = .channelFull(channel: channel, network: network)
        case .forwarded(let other): self = .refused(channel: channel, network: network, reason: "It sends visitors on to \(other).")
        case .other(_, let reason): self = .refused(channel: channel, network: network, reason: reason)
        }
    }

    /// A connection that ended before the channel was joined, from the
    /// reason it ended with: the secure connection's fault, or not.
    static func connectionFailed(reason: String, network: String) -> DiscoveryError {
        let secure = reason.localizedCaseInsensitiveContains("certificate") || reason.hasPrefix("TLS error")
        return secure ? .secureConnectionFailed(network: network, reason: reason) : .cannotConnect(network: network, reason: reason)
    }

    /// For an `irc://` link, whose secure connection is Vela's choice: a
    /// failure to connect said as ``noSecureConnection(network:reason:)``,
    /// which offers to connect without encryption. Nil for anything else
    /// (a nickname, a login, a channel's answer).
    public var withoutSecureConnection: DiscoveryError? {
        switch self {
        case .cannotConnect(let network, let reason), .secureConnectionFailed(let network, let reason):
            .noSecureConnection(network: network, reason: reason)
        case .timedOut(let network):
            .noSecureConnection(network: network, reason: "it didn't answer in time")
        default:
            nil
        }
    }

    public var errorDescription: String? {
        switch self {
        case .needsNick: "Choose a nickname to use on this network."
        case .invalidNick(let problem): problem
        case .nickInUse(let nick, let network): "Someone on \(network) is already using the nickname \(nick)."
        case .nickNotAllowed(let nick, let network): "\(network) doesn't allow the nickname \(nick)."
        case .loginFailed(let network): "\(network) didn't accept that account and password."
        case .loginUnavailable(let network): "\(network) doesn't offer logging in as you connect."
        case .passwordNotSaved(let network): "Vela couldn't keep your password for \(network) in the keychain."
        case .cannotConnect(let network, let reason): "Vela couldn't connect to \(network): \(Self.sentence(reason))"
        case .secureConnectionFailed(let network, let reason): "Vela couldn't make a secure connection to \(network): \(Self.sentence(reason))"
        case .needsRegisteredNick(let channel, let network): "\(channel) on \(network) lets in only registered nicknames."
        case .banned(let channel, let network): "You're banned from \(channel) on \(network)."
        case .inviteOnly(let channel, let network): "\(channel) on \(network) is invite-only."
        case .needsKey(let channel, let network): "\(channel) on \(network) needs a key, a password for the channel."
        case .channelFull(let channel, let network): "\(channel) on \(network) is full."
        case .refused(let channel, let network, let reason): "\(network) didn't let you into \(channel): \(Self.sentence(reason))"
        case .timedOut(let network): "\(network) didn't answer in time."
        case .noSecureConnection(let network, let reason): "Vela couldn't make a secure connection to \(network): \(Self.sentence(reason))"
        }
    }

    public var recoverySuggestion: String? {
        switch self {
        case .needsNick, .invalidNick:
            "Choose a nickname."
        case .nickInUse, .nickNotAllowed:
            "Choose another nickname and try again."
        case .loginFailed:
            "Check your account name and password, then try again."
        case .loginUnavailable(let network):
            "Clear the password to join without logging in, then log in the way \(network)'s website says."
        case .passwordNotSaved:
            "Enter it again, then try again."
        case .cannotConnect:
            "Check your internet connection and try again. If it still doesn't connect, check the network's address in Edit Network…"
        case .secureConnectionFailed:
            "The network's certificate or encryption wasn't accepted. Check its address and security in Edit Network…"
        case .needsRegisteredNick:
            "Register your nickname and log in, then try again."
        case .banned:
            "The channel's operators decide who's banned. The network's website or help channel says how to reach them."
        case .inviteOnly:
            "Someone in the channel has to invite you first."
        case .needsKey:
            "Ask its members for the key, then join it by name with Join by Name…"
        case .channelFull:
            "Try again later."
        case .refused:
            "The network's website or help channel can say more."
        case .timedOut:
            "Try again. If it still doesn't answer, check the network's address in Edit Network…"
        case .noSecureConnection(let network, _):
            "The link doesn't ask for encryption (it starts with irc://), so \(network) may not offer it."
        }
    }

    /// What would put it right, for the buttons to offer.
    public var fix: Fix {
        switch self {
        case .needsNick, .invalidNick, .nickInUse, .nickNotAllowed: .chooseNick
        case .cannotConnect, .secureConnectionFailed, .timedOut: .editNetwork
        case .needsRegisteredNick: .registerNick
        case .banned, .inviteOnly, .needsKey, .refused: .askTheChannel
        case .channelFull: .tryAgain
        case .loginFailed, .loginUnavailable, .passwordNotSaved: .logIn
        case .noSecureConnection: .connectWithoutEncryption
        }
    }

    /// `text` ending in a full stop.
    private static func sentence(_ text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let last = trimmed.last else { return "no reason given." }
        return ".!?".contains(last) ? trimmed : trimmed + "."
    }
}

/// One network's channels, as it listed them.
@MainActor
@Observable
public final class NetworkChannelList {
    public let networkID: UUID
    public internal(set) var channels: [ListedChannel] = []
    public internal(set) var isLoading = false
    /// Channels received so far while loading.
    public internal(set) var loaded = 0
    public internal(set) var fetchedAt: Date?
    public internal(set) var problem: String?

    init(networkID: UUID) {
        self.networkID = networkID
    }

    var isStale: Bool {
        guard let fetchedAt else { return true }
        return Date().timeIntervalSince(fetchedAt) > ChannelDiscovery.listLifetime || (channels.isEmpty && problem != nil)
    }
}
