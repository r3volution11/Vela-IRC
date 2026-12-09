// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import VelaStore

/// A channel on an IRC server, as a channel link gives it:
///
///     https://velairc.app/join/?server=irc.libera.chat&channel=%23vela
///     vela://join?server=irc.example.org:6697&channel=%23vela
///
/// The first is the one to share: velairc.app's page opens Vela, or says
/// how to get it, and with Vela installed the link opens Vela straight
/// away. The second is what that page's Open in Vela button opens.
///
/// A link names the server, never the network: Vela names it from the
/// networks it knows (``KnownNetworks``), or shows the address. It always
/// connects with TLS, on port 6697 unless the link says otherwise.
///
/// `VelaLink.parse(_:)` reads links; this makes them, and checks the
/// server and channel a link gives.
nonisolated public struct JoinLink: Equatable, Hashable, Sendable {
    /// "#vela", with its prefix.
    public let channel: String
    /// "irc.libera.chat": a host name or an IPv4 address, in lowercase.
    public let host: String
    /// 6697, unless the link gives another.
    public let port: UInt16

    /// The website whose links open Vela, and the page they're on.
    public static let website = "velairc.app"
    public static let path = "/join/"
    /// The port a link without one connects to: IRC's TLS port.
    public static let defaultPort: UInt16 = 6697
    /// The longest host name (DNS's limit).
    public static let maximumHostLength = 253
    /// The longest channel name a link may give.
    public static let maximumChannelLength = 200
    /// What a channel's name starts with. A link's name without one gets
    /// "#", so a hand-typed `channel=vela` works.
    public static let channelPrefixes: Set<Character> = ["#", "&", "+", "!"]

    /// Nil when the channel or host isn't one a link may give (see
    /// ``channelName(_:)`` and ``host(_:)``) or the port is 0.
    public init?(channel: String, host: String, port: UInt16 = JoinLink.defaultPort) {
        guard let channel = Self.channelName(channel), let host = Self.host(host), port > 0 else { return nil }
        self.channel = channel
        self.host = host
        self.port = port
    }

    /// What `server=` says: "irc.libera.chat", or "irc.example.org:7000"
    /// for another port.
    public var server: String {
        port == Self.defaultPort ? host : "\(host):\(port)"
    }

    /// The link to share: `https://velairc.app/join/?server=…&channel=%23vela`.
    public var url: URL {
        // Made by hand, so it's the same everywhere: every character of
        // the channel's name but letters, digits and "-._~" encoded.
        URL(string: "https://\(Self.website)\(Self.path)?\(query)")!
    }

    /// The same as a `vela://` link, as the website's Open in Vela button
    /// opens it (`scheme` is `vela-dev` for Vela Dev).
    public func appURL(scheme: String = "vela") -> URL {
        URL(string: "\(scheme)://join?\(query)")!
    }

    private var query: String {
        let channel = channel.addingPercentEncoding(withAllowedCharacters: Self.unreserved) ?? channel
        return "server=\(server)&channel=\(channel)"
    }

    /// RFC 3986's unreserved characters, in ASCII only.
    private static let unreserved = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")

    // MARK: Checking what a link gives

    /// `raw` as a channel's name: "#" added when it has no prefix, and nil
    /// when it's empty, only prefixes, longer than
    /// ``maximumChannelLength``, or has spaces, commas or control
    /// characters or direction overrides (IRC names never have them).
    public static func channelName(_ raw: String) -> String? {
        guard let first = raw.first else { return nil }
        let name = channelPrefixes.contains(first) ? raw : "#" + raw
        guard name.count <= maximumChannelLength, !name.allSatisfy(channelPrefixes.contains),
              !name.unicodeScalars.contains(where: { $0.properties.generalCategory == .control || $0.properties.isWhitespace || $0 == "," || isDirectionControl($0) })
        else { return nil }
        return name
    }

    /// Direction overrides, embeddings and isolates, which could make a
    /// name read as another.
    private static func isDirectionControl(_ scalar: Unicode.Scalar) -> Bool {
        (0x202A...0x202E).contains(scalar.value) || (0x2066...0x2069).contains(scalar.value)
    }

    /// `raw` as a link's host, in lowercase: a host name (ASCII letters,
    /// digits, "-" and ".", at most 253 characters, each part 1–63 long and
    /// not starting or ending with "-") or an IPv4 address. Nil for
    /// anything else: an IPv6 address, a port, spaces, "@" or "/".
    public static func host(_ raw: String) -> String? {
        let host = raw.lowercased()
        guard !host.isEmpty, host.count <= maximumHostLength,
              host.unicodeScalars.allSatisfy({ ("a"..."z").contains($0) || ("0"..."9").contains($0) || $0 == "-" || $0 == "." })
        else { return nil }
        let labels = host.split(separator: ".", omittingEmptySubsequences: false)
        guard labels.allSatisfy({ !$0.isEmpty && $0.count <= 63 && $0.first != "-" && $0.last != "-" }),
              let last = labels.last
        else { return nil }
        // A name never ends in digits alone: that's an IPv4 address, all
        // four parts of it, 0–255, without leading zeros ("010" could be
        // read as octal).
        if last.allSatisfy(\.isNumber) {
            guard labels.count == 4, labels.allSatisfy({ label in
                label.allSatisfy(\.isNumber) && label.count <= 3 && (label == "0" || label.first != "0") && (Int(label) ?? 256) <= 255
            }) else { return nil }
        }
        return host
    }

    /// A link's `server=`: "irc.libera.chat", or "irc.example.org:7000"
    /// with a port, 1–65535 (6697 without one). Nil when the host isn't
    /// one a link may give (``host(_:)``) or the port isn't a port.
    public static func server(_ raw: String) -> (host: String, port: UInt16)? {
        let parts = raw.split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count <= 2, let host = host(String(parts[0])) else { return nil }
        guard parts.count == 2 else { return (host, defaultPort) }
        let digits = parts[1]
        guard !digits.isEmpty, digits.count <= 5, digits.allSatisfy({ ("0"..."9").contains($0) }),
              let port = Int(digits), (1...65535).contains(port)
        else { return nil }
        return (host, UInt16(port))
    }

    // MARK: The network

    /// The network the link's server is, for Quick Connect: the one Vela
    /// knows at that address (or by that name) with Vela's own values, so
    /// Quick Connect connects where Vela knows it to be; else the address
    /// itself, named after it, with TLS.
    public var network: DiscoveryNetwork {
        let address = DiscoveryNetwork(name: host, host: host, port: port, tls: true)
        return KnownNetworks.network(matching: address)?.discoveryNetwork ?? address
    }

    /// Whether Vela knows the link's network (``KnownNetworks``). For one
    /// it doesn't, Quick Connect says so, with the address.
    public var isKnownNetwork: Bool {
        KnownNetworks.network(matching: DiscoveryNetwork(name: host, host: host)) != nil
    }
}

// MARK: - Links to your channels

nonisolated extension JoinLink {
    /// The link to share for `channel` on `session`: its network's own
    /// address, with TLS. Never a bouncer's address, and never one Vela
    /// would connect to without TLS. Nil where there's none to give:
    ///
    /// - Connected directly: the network's address, when Vela connects to
    ///   it with TLS. Otherwise the TLS address of the network Vela knows
    ///   it to be, by its address or its name; else none.
    /// - Through soju: the address the bouncer connects to, as it says
    ///   (`BOUNCER LISTNETWORKS`), when that's with TLS. Otherwise the
    ///   address of the network Vela knows by its name (`NETWORK=`); else
    ///   none.
    /// - Through ZNC, which doesn't say where it connects: the address of
    ///   the network Vela knows by its name; else none.
    ///
    /// Made when a menu asks, never for every row.
    @MainActor
    public static func link(for channel: String, on session: NetworkSession, app: AppModel?) -> JoinLink? {
        let config = session.config
        switch config.bouncerKind {
        case .soju:
            if let upstream = bouncerNetwork(of: session, app: app), let host = upstream.attributes["host"],
               upstream.attributes["tls"] != "0",
               let link = JoinLink(channel: channel, host: host, port: upstream.attributes["port"].flatMap(UInt16.init) ?? defaultPort) {
                return link
            }
        case .znc:
            break
        case .none:
            if config.useTLS, let link = JoinLink(channel: channel, host: config.host, port: config.port) {
                return link
            }
            if let known = KnownNetworks.network(forHosts: [config.host, session.serverName].compactMap { $0 }) {
                return JoinLink(channel: channel, known: known)
            }
        }
        // By its name: what the network calls itself, else what you do.
        return known(names: [session.isupport.network, config.name].compactMap { $0 })
            .flatMap { JoinLink(channel: channel, known: $0) }
    }

    /// A known network's own address, with TLS.
    init?(channel: String, known: KnownNetwork) {
        guard known.tls else { return nil }
        self.init(channel: channel, host: known.host, port: known.port)
    }

    /// The network Vela knows by one of `names` ("Libera.Chat").
    static func known(names: [String]) -> KnownNetwork? {
        names.lazy.compactMap { KnownNetworks.network(matching: DiscoveryNetwork(name: $0, host: "")) }.first
    }

    /// What a soju bouncer says about the network `session` is, from its
    /// control connection; nil for any other network, or before the
    /// bouncer has said.
    @MainActor
    static func bouncerNetwork(of session: NetworkSession, app: AppModel?) -> BouncerNetwork? {
        guard session.config.bouncerKind == .soju, let parent = session.config.parentNetworkID,
              let id = session.config.bouncerNetworkID, let control = app?.session(for: parent)
        else { return nil }
        return control.bouncerNetworks.first { $0.id == id }
    }
}

nonisolated extension DiscoveredChannel {
    /// The link to share, from what Find Channels or Discover know of the
    /// network: its address when it takes TLS, else the TLS address of the
    /// network Vela knows it to be. Nil when there's neither. For a
    /// channel on a network you've added, ``ChannelDiscovery/joinLink(for:)``
    /// makes it as the sidebar does (never with a bouncer's address).
    public var joinLink: JoinLink? {
        if network.tls, let link = JoinLink(channel: name, host: network.host, port: network.port) { return link }
        return KnownNetworks.network(matching: network).flatMap { JoinLink(channel: name, known: $0) }
    }
}
