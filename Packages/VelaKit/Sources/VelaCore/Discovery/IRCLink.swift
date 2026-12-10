// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation

/// An `irc://` or `ircs://` link: a server, and maybe a channel on it (with
/// its key) or a person, as erkstats.info and web pages give them:
///
///     ircs://irc.libera.chat:6697/#linux
///     ircs://irc.libera.chat:6697/
///     irc://irc.example.org/%23chan?key=secret
///     ircs://irc.libera.chat/alice,isuser
///
/// `VelaLink.parse(_:)` reads them, following draft-butcher-irc-url-04
/// where it makes sense; this says where they connect.
///
/// Like a channel link (``JoinLink``), it names a server, never a network:
/// Vela names it from the networks it knows, or shows the address. And it
/// connects with TLS first, always (``network``):
///
/// - `ircs://`: on the link's port, 6697 without one.
/// - `irc://`, which doesn't ask for TLS: at the TLS address of the network
///   Vela knows at that host, else on port 6697 of the host.
///
/// Only an `irc://` link can connect without encryption, and only when you
/// choose Connect Without Encryption once the secure connection failed
/// (``plainNetwork``): to the host and port as the link writes them, 6667
/// without a port.
nonisolated public struct IRCLink: Equatable, Hashable, Sendable {
    /// What the link points at on its server.
    public enum Target: Equatable, Hashable, Sendable {
        /// No channel or person: the network itself (its channels).
        case network
        /// A channel ("#linux", with its prefix), with its key when the
        /// link gives one (`?key=`).
        case channel(String, key: String?)
        /// A person (`,isuser`): a private conversation with them.
        case person(String)
    }

    public let target: Target
    /// "irc.libera.chat": a host name or an IPv4 address, in lowercase
    /// (``JoinLink/host(_:)``).
    public let host: String
    /// The port the link gives, if any.
    public let port: UInt16?
    /// `ircs://`. An `irc://` link is TLS first too, but may fall back.
    public let isSecure: Bool

    /// The schemes: `irc` and `ircs`. (`irc6` isn't one: Vela finds IPv6
    /// addresses by a host's name, and a link may not give one.)
    public static let schemes: Set<String> = ["irc", "ircs"]
    /// The port an `irc://` link without one connects to without
    /// encryption.
    public static let plainPort: UInt16 = 6667

    /// Nil when the host isn't one a link may give (``JoinLink/host(_:)``),
    /// the port is 0, or a channel's name isn't one
    /// (``JoinLink/channelName(_:)``, which adds "#" to a name without a
    /// prefix).
    public init?(_ target: Target, host: String, port: UInt16? = nil, isSecure: Bool) {
        guard let host = JoinLink.host(host), port != 0 else { return nil }
        switch target {
        case .channel(let raw, let key):
            guard let name = JoinLink.channelName(raw) else { return nil }
            self.target = .channel(name, key: key)
        case .network, .person:
            self.target = target
        }
        self.host = host
        self.port = port
        self.isSecure = isSecure
    }

    /// The channel's name, for a channel link.
    public var channel: String? {
        if case .channel(let name, _) = target { name } else { nil }
    }

    /// The channel's key, when the link gives one.
    public var key: String? {
        if case .channel(_, let key) = target { key } else { nil }
    }

    /// The person, for an `,isuser` link.
    public var person: String? {
        if case .person(let nick) = target { nick } else { nil }
    }

    // MARK: Where it connects

    /// The network Vela knows at the link's host (or by that name), if any.
    public var knownNetwork: KnownNetwork? {
        KnownNetworks.network(matching: DiscoveryNetwork(name: host, host: host))
    }

    /// Whether Vela knows the link's network (``KnownNetworks``). For one
    /// it doesn't, Quick Connect says so, with the address.
    public var isKnownNetwork: Bool { knownNetwork != nil }

    /// Where Vela connects, always with TLS: the network Vela knows at the
    /// host, with Vela's own values; else the host, named after itself, on
    /// the `ircs://` link's port (6697 without one, and always for an
    /// `irc://` link, whose port is a plain one).
    public var network: DiscoveryNetwork {
        if let known = knownNetwork, known.tls { return known.discoveryNetwork }
        let port = isSecure ? (port ?? JoinLink.defaultPort) : JoinLink.defaultPort
        return DiscoveryNetwork(name: host, host: host, port: port, tls: true)
    }

    /// For an `irc://` link, what Connect Without Encryption connects to:
    /// the host and port as the link writes them (6667 without a port),
    /// without TLS, named as ``network`` is. Nil for an `ircs://` link,
    /// which never connects without encryption, and for a network Vela
    /// knows takes TLS (Libera.Chat): when connecting to one of those
    /// fails, the network or your connection is why, not encryption, so
    /// going without it isn't the fix.
    public var plainNetwork: DiscoveryNetwork? {
        guard !isSecure else { return nil }
        let known = knownNetwork
        if known?.tls == true { return nil }
        return DiscoveryNetwork(name: known?.name ?? host, host: host, port: port ?? Self.plainPort, tls: false, website: known?.website)
    }

    /// The network a `,isnetwork` link names by its host ("libera.chat",
    /// "OFTC"): one Vela knows by that name. Nil for any other: Vela
    /// doesn't guess a server for a name.
    public static func knownNetwork(named name: String) -> KnownNetwork? {
        JoinLink.known(names: [name])
    }

    /// The link, written out: `ircs://irc.libera.chat:6697/%23linux`, with
    /// the channel's name percent-encoded (so its "#" isn't a fragment),
    /// `?key=` for a key and `,isuser` for a person.
    public var url: URL {
        let scheme = isSecure ? "ircs" : "irc"
        let address = port.map { "\(host):\($0)" } ?? host
        let encode = { (text: String) in text.addingPercentEncoding(withAllowedCharacters: Self.unreserved) ?? text }
        let rest: String = switch target {
        case .network: ""
        case .channel(let name, let key): encode(name) + (key.map { "?key=" + encode($0) } ?? "")
        case .person(let nick): encode(nick) + ",isuser"
        }
        return URL(string: "\(scheme)://\(address)/\(rest)")!
    }

    /// RFC 3986's unreserved characters, in ASCII only.
    private static let unreserved = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
}

/// What Quick Connect is for, on a network you haven't added: a channel to
/// join (from Discover, Find Channels, the welcome screen, a channel link
/// or an `irc://` link), or, from an `irc://` or `ircs://` link, the
/// network alone (its channels show once you're connected) or a person to
/// talk to. Nothing connects until you press Connect (and Join).
nonisolated public struct QuickConnectOffer: Equatable, Hashable, Sendable {
    public enum Goal: Equatable, Hashable, Sendable {
        /// Join a channel, with its key when there is one: Connect and
        /// Join.
        case join(DiscoveredChannel, key: String?)
        /// Connect, then show the network's channels: Connect.
        case channelList
        /// Connect, then open a private conversation with this person
        /// (nothing is sent): Connect.
        case conversation(String)
    }

    /// The network to connect to, as given (Quick Connect adds the one
    /// Vela knows there, with its own values). For a channel, its network.
    public var network: DiscoveryNetwork
    public var goal: Goal
    /// From a link: for a server Vela doesn't know, Quick Connect shows
    /// the address, to check.
    public var isFromLink: Bool
    /// An `irc://` link's plain address (``IRCLink/plainNetwork``), offered
    /// only once the secure connection failed. Nil for every other offer.
    public var plainNetwork: DiscoveryNetwork?

    /// Joining `channel`, as Discover, Find Channels and the welcome screen
    /// offer it.
    public init(channel: DiscoveredChannel, key: String? = nil, plainNetwork: DiscoveryNetwork? = nil) {
        self.network = channel.network
        self.goal = .join(channel, key: key)
        self.isFromLink = channel.source == .link
        self.plainNetwork = plainNetwork
    }

    public init(network: DiscoveryNetwork, goal: Goal, isFromLink: Bool, plainNetwork: DiscoveryNetwork? = nil) {
        if case .join(let channel, _) = goal {
            self.network = channel.network
        } else {
            self.network = network
        }
        self.goal = goal
        self.isFromLink = isFromLink
        self.plainNetwork = plainNetwork
    }

    /// The channel to join, if that's what it's for.
    public var channel: DiscoveredChannel? {
        if case .join(let channel, _) = goal { channel } else { nil }
    }

    /// The channel's key, if it has one.
    public var key: String? {
        if case .join(_, let key) = goal { key } else { nil }
    }

    /// The person to talk to, if that's what it's for.
    public var person: String? {
        if case .conversation(let nick) = goal { nick } else { nil }
    }
}
