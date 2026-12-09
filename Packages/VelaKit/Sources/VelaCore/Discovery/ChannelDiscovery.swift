// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Observation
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
        let key = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let channels: [DiscoveredChannel]
        if let cached = searchCache[key], Date().timeIntervalSince(cached.at) < Self.searchLifetime {
            channels = cached.channels
        } else {
            channels = try await service.searchChannels(key, limit: limit)
            searchCache[key] = (Date(), channels)
            if searchCache.count > 64 { searchCache.removeAll() }
        }
        let shown = includingYours ? channels : channels.filter { session(for: $0.network) == nil }
        return filtered(shown)
    }

    /// The busiest channels across IRC's biggest networks.
    public func largestChannels(limit: Int = 30) async throws -> [DiscoveredChannel] {
        guard searchesOtherNetworks else { return [] }
        if let cached = largestCache, Date().timeIntervalSince(cached.at) < Self.searchLifetime {
            return Array(filtered(cached.channels).prefix(limit))
        }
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

    /// Whether you're in `channel` now.
    public func isJoined(_ channel: DiscoveredChannel) -> Bool {
        guard let session = session(for: channel.network) else { return false }
        return session.buffer(named: channel.name)?.isJoined ?? false
    }

    /// The nick to join a new network with: the one your networks use most.
    public var preferredNick: String? {
        let nicks = (app?.networkStore.networks ?? []).filter { $0.parentNetworkID == nil && $0.bouncerKind == .none }.map(\.nick)
        let counts = Dictionary(nicks.map { ($0, 1) }, uniquingKeysWith: +)
        return counts.max { $0.value < $1.value || ($0.value == $1.value && $0.key > $1.key) }?.key
    }

    /// Joins `channel`: on the network you've added, or by adding its
    /// network with `nick` (``preferredNick`` by default) and joining once
    /// connected. Returns the network's id.
    @discardableResult
    public func join(_ channel: DiscoveredChannel, nick: String? = nil) async throws -> UUID {
        guard let app else { throw AppActionError.unknownNetwork }
        if let session = session(for: channel.network) {
            let buffer = try await app.join(channel.name, on: session.id, key: nil)
            app.select(buffer)
            return session.id
        }
        guard let nick = (nick ?? preferredNick)?.trimmingCharacters(in: .whitespaces), !nick.isEmpty else {
            throw DiscoveryError.needsNick
        }
        let config = NetworkConfig(
            name: channel.network.name,
            host: channel.network.host,
            port: channel.network.port,
            useTLS: channel.network.tls,
            nick: nick,
            autoJoin: [AutoJoinChannel(name: channel.name)]
        )
        app.addNetwork(config, secrets: NetworkSecrets())
        return config.id
    }
}

/// Why joining from Find Channels or Discover needs you first.
nonisolated public enum DiscoveryError: Error, Equatable, LocalizedError {
    /// There's no nick to use for a new network yet.
    case needsNick

    public var errorDescription: String? {
        switch self {
        case .needsNick: "Choose a nickname to use on this network."
        }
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
