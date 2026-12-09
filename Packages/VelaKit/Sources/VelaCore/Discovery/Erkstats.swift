// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation

/// Where Find Channels and Discover look beyond your own networks.
nonisolated public protocol ChannelSearchService: Sendable {
    /// Channels whose names or topics match `query`, across networks.
    func searchChannels(_ query: String, limit: Int) async throws -> [DiscoveredChannel]
    /// The busiest channels across the biggest networks.
    func largestChannels(limit: Int) async throws -> [DiscoveredChannel]
}

/// Why a search beyond your networks didn't work.
nonisolated public enum ChannelSearchError: Error, Equatable, LocalizedError {
    /// Too many searches: try again after this many seconds.
    case busy(retryAfter: Int)
    case unavailable(String)

    public var errorDescription: String? {
        switch self {
        case .busy: "erkstats.info is busy. Try again in a minute."
        case .unavailable(let reason): "Couldn't search other networks: \(reason)"
        }
    }
}

/// erkstats.info's public API: it counts the channels of networks across
/// IRC. Vela sends only what you type, with no cookies; erkstats keeps
/// searches without your IP address (its privacy page).
nonisolated public struct ErkstatsClient: ChannelSearchService {
    public static let base = URL(string: "https://erkstats.info/api/v1/public/")!
    public static let website = URL(string: "https://erkstats.info")!

    private let session: URLSession

    public init(session: URLSession? = nil) {
        self.session = session ?? {
            let configuration = URLSessionConfiguration.ephemeral
            configuration.httpCookieAcceptPolicy = .never
            configuration.httpShouldSetCookies = false
            configuration.urlCache = nil
            configuration.timeoutIntervalForRequest = 15
            configuration.httpAdditionalHeaders = ["User-Agent": "Vela/2.0 (+https://velairc.app)", "X-Client": "Vela"]
            return URLSession(configuration: configuration)
        }()
    }

    public func searchChannels(_ query: String, limit: Int) async throws -> [DiscoveredChannel] {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.count >= 2 else { return [] }
        let page: Page<SearchResult> = try await get("search/channel", [
            "q": text, "sort": "relevance", "limit": String(min(100, max(1, limit))),
        ])
        return page.results.compactMap { $0.channel }
    }

    public func largestChannels(limit: Int) async throws -> [DiscoveredChannel] {
        let networks: Page<Network> = try await get("networks", ["sort": "users", "limit": "8"])
        var channels: [DiscoveredChannel] = []
        try await withThrowingTaskGroup(of: [DiscoveredChannel].self) { group in
            for network in networks.results {
                group.addTask {
                    let page: Page<NetworkChannel> = try await get("networks/\(network.slug)/channels", ["limit": "12"])
                    return page.results.map { $0.channel(on: network.discoveryNetwork) }
                }
            }
            for try await found in group { channels += found }
        }
        return Array(channels.sorted { ($0.users ?? 0) > ($1.users ?? 0) }.prefix(limit))
    }

    // MARK: Requests

    private func get<T: Decodable>(_ path: String, _ query: [String: String]) async throws -> T {
        var components = URLComponents(url: Self.base.appending(path: path), resolvingAgainstBaseURL: false)!
        components.queryItems = query.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) }
        guard let url = components.url else { throw ChannelSearchError.unavailable("a bad address") }
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(from: url)
        } catch {
            throw ChannelSearchError.unavailable(error.localizedDescription)
        }
        guard let http = response as? HTTPURLResponse else { throw ChannelSearchError.unavailable("no answer") }
        switch http.statusCode {
        case 200: break
        case 429:
            let wait = http.value(forHTTPHeaderField: "Retry-After").flatMap(Int.init) ?? 60
            throw ChannelSearchError.busy(retryAfter: wait)
        default:
            throw ChannelSearchError.unavailable("erkstats.info answered \(http.statusCode)")
        }
        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            throw ChannelSearchError.unavailable("an answer Vela couldn't read")
        }
    }

    // MARK: The API's JSON

    struct Page<Item: Decodable>: Decodable {
        var results: [Item]
    }

    struct Network: Decodable {
        var slug: String
        var name: String
        var server: String
        var port: Int?
        var tls: Bool?
        var website: String?
        /// People on the network now.
        var users: Int?

        var discoveryNetwork: DiscoveryNetwork {
            DiscoveryNetwork(
                name: name, host: server, port: UInt16(clamping: port ?? 6697), tls: tls ?? true,
                website: website.flatMap(URL.init(string:)), slug: slug, people: users
            )
        }
    }

    struct SearchResult: Decodable {
        var name: String
        var topic: String?
        var users: Int?
        var network: Network?

        var channel: DiscoveredChannel? {
            guard let network else { return nil }
            return DiscoveredChannel(
                name: name, network: network.discoveryNetwork, users: users,
                topic: ChannelTopic.withoutModes(topic ?? ""), source: .erkstats
            )
        }
    }

    struct NetworkChannel: Decodable {
        var name: String
        var topic: String?
        var users: Int?

        func channel(on network: DiscoveryNetwork) -> DiscoveredChannel {
            DiscoveredChannel(name: name, network: network, users: users, topic: ChannelTopic.withoutModes(topic ?? ""), source: .erkstats)
        }
    }
}

/// Channel topics as networks list them.
nonisolated public enum ChannelTopic {
    /// "[+nt] Topic" → "Topic": many servers put the channel's modes first.
    public static func withoutModes(_ topic: String) -> String {
        guard topic.hasPrefix("["), let end = topic.firstIndex(of: "]") else { return topic }
        let inside = topic[topic.index(after: topic.startIndex)..<end]
        guard inside.first == "+" || inside.isEmpty else { return topic }
        return topic[topic.index(after: end)...].trimmingCharacters(in: .whitespaces)
    }
}
