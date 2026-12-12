// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation

/// erkstats.info's stand-in in demo mode (screenshots, UI work): the same
/// shape of answers, offline, from a fixed sample.
nonisolated struct DemoChannelSearch: ChannelSearchService {
    // People on each network, as erkstats.info counts them (sample figures).
    static let libera = DiscoveryNetwork(name: "Libera.Chat", host: "irc.libera.chat", website: URL(string: "https://libera.chat"), people: 30_388)
    static let oftc = DiscoveryNetwork(name: "OFTC", host: "irc.oftc.net", website: URL(string: "https://www.oftc.net"), people: 14_052)
    static let hackint = DiscoveryNetwork(name: "hackint", host: "irc.hackint.org", website: URL(string: "https://hackint.org"), people: 3_871)

    static let sample: [DiscoveredChannel] = [
        DiscoveredChannel(name: "#linux", network: libera, users: 2374, topic: "Welcome to #linux! Any distribution", source: .erkstats),
        DiscoveredChannel(name: "#libera", network: libera, users: 1663, topic: "Libera.Chat support", source: .erkstats),
        DiscoveredChannel(name: "#archlinux", network: libera, users: 1561, topic: "Arch Linux support", source: .erkstats),
        DiscoveredChannel(name: "#python", network: libera, users: 1317, topic: "Anything Python is on-topic", source: .erkstats),
        DiscoveredChannel(name: "#kde", network: libera, users: 1244, topic: "KDE, Plasma and its apps", source: .erkstats),
        DiscoveredChannel(name: "#security", network: libera, users: 1097, topic: "Computer, network and physical security", source: .erkstats),
        DiscoveredChannel(name: "#emacs", network: libera, users: 909, topic: "Emacs questions take priority over chit-chat", source: .erkstats),
        DiscoveredChannel(name: "##programming", network: libera, users: 827, topic: "Programming and computer science discussion", source: .erkstats),
        DiscoveredChannel(name: "##rust", network: libera, users: 712, topic: "The Rust programming language. Be kind; paste code to a pastebin", source: .erkstats),
        DiscoveredChannel(name: "##math", network: libera, users: 550, topic: "Just ask your question, and show your work", source: .erkstats),
        DiscoveredChannel(name: "#oftc", network: oftc, users: 477, topic: "OFTC's public support channel", source: .erkstats),
        DiscoveredChannel(name: "#tor", network: oftc, users: 385, topic: "Questions about using Tor", source: .erkstats),
        DiscoveredChannel(name: "#rust-beginners", network: libera, users: 214, topic: "New to Rust? Ask anything, no question too small", source: .erkstats),
        DiscoveredChannel(name: "##science", network: libera, users: 158, topic: "Welcome to the science channel!", source: .erkstats),
        DiscoveredChannel(name: "##music", network: libera, users: 128, topic: "Everything music, from your favorite tunes to production", source: .erkstats),
        DiscoveredChannel(name: "#rust-embedded", network: oftc, users: 96, topic: "Rust on microcontrollers and embedded devices", source: .erkstats),
        DiscoveredChannel(name: "#swift-lang", network: libera, users: 50, topic: "The Apple Swift programming language", source: .erkstats),
        DiscoveredChannel(name: "#swift", network: hackint, users: 41, topic: "Server-side Swift, Vapor and friends", source: .erkstats),
    ]

    func searchChannels(_ query: String, limit: Int) async throws -> [DiscoveredChannel] {
        let words = query.lowercased().split(separator: " ").map(String.init)
        return Array(Self.sample.filter { channel in
            let text = (channel.name + " " + channel.topic).lowercased()
            return words.allSatisfy { text.contains($0) }
        }.prefix(limit))
    }

    func largestChannels(limit: Int) async throws -> [DiscoveredChannel] {
        Array(Self.sample.prefix(limit))
    }

    /// The sample's channel called `spec`: "#python", or "OFTC/#tor".
    static func channel(_ spec: String) -> DiscoveredChannel? {
        let parts = spec.split(separator: "/", maxSplits: 1).map(String.init)
        let (network, name) = parts.count == 2 ? (parts[0], parts[1]) : (nil, parts[0])
        return sample.first { channel in
            channel.name.caseInsensitiveCompare(name) == .orderedSame
                && network.map { ChannelDiscovery.normalized($0) == ChannelDiscovery.normalized(channel.network.name) } ?? true
        }
    }

    /// A demo network's channel list: the sample's channels on a network of
    /// that name (none for one the sample doesn't have).
    static func list(forNetwork name: String) -> [ListedChannel] {
        sample.filter { ChannelDiscovery.normalized($0.network.name) == ChannelDiscovery.normalized(name) }
            .map { ListedChannel(name: $0.name, users: $0.users ?? 0, topic: $0.topic) }
    }
}
