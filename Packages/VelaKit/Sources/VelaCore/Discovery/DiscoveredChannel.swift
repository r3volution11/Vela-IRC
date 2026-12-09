// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation

/// A network as Find Channels and Discover know it: enough to recognize
/// one you've added, or to add it.
nonisolated public struct DiscoveryNetwork: Codable, Sendable, Hashable {
    public var name: String
    public var host: String
    public var port: UInt16
    public var tls: Bool
    /// The network's website, where its staff and rules are: Report sends
    /// people there.
    public var website: URL?
    /// erkstats.info's name for the network ("libera"), for its pages.
    public var slug: String?
    /// People on the whole network, when erkstats.info counted them.
    public var people: Int?

    public init(name: String, host: String, port: UInt16 = 6697, tls: Bool = true, website: URL? = nil, slug: String? = nil, people: Int? = nil) {
        self.name = name
        self.host = host
        self.port = port
        self.tls = tls
        self.website = website
        self.slug = slug
        self.people = people
    }

    /// The network's address in lowercase: how hidden channels are keyed.
    public var key: String { host.lowercased() }
}

/// A channel found by Find Channels or Discover, from public information
/// only: the channel list of a network you've added (LIST), or
/// erkstats.info, which counts the channels of networks across IRC. Vela
/// keeps no list of its own and promotes no channel.
nonisolated public struct DiscoveredChannel: Sendable, Hashable, Identifiable {
    public enum Source: Sendable, Hashable {
        /// The channel list of a network you've added.
        case network(UUID)
        /// erkstats.info, for networks you haven't added too.
        case erkstats
    }

    public var name: String
    public var network: DiscoveryNetwork
    /// People in it, when the source counts them.
    public var users: Int?
    public var topic: String
    public var source: Source

    public init(name: String, network: DiscoveryNetwork, users: Int? = nil, topic: String, source: Source) {
        self.name = name
        self.network = network
        self.users = users
        self.topic = topic
        self.source = source
    }

    /// "irc.libera.chat/#python": the same channel from any source.
    public var id: String { DiscoveredChannel.key(name, on: network.key) }

    static func key(_ name: String, on networkKey: String) -> String {
        "\(networkKey)/\(name.lowercased())"
    }

    /// `ircs://irc.libera.chat:6697/%23python`, to share: the channel's
    /// "#" written as %23, as IRC links do.
    public var link: URL? {
        let scheme = network.tls ? "ircs" : "irc"
        let channel = name.addingPercentEncoding(withAllowedCharacters: .alphanumerics.union(CharacterSet(charactersIn: "-_.~"))) ?? name
        return URL(string: "\(scheme)://\(network.host):\(network.port)/\(channel)")
    }
}
