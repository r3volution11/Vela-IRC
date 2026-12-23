// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Network

/// The host `NetworkTransport` connects to for a server's address.
///
/// An IPv6-only network, as many cellular networks are, reaches IPv4
/// servers through NAT64: the device connects to an IPv6 address made of
/// the network's NAT64 prefix and the server's IPv4 address. A host name
/// gets that address from DNS64. An IPv4 literal goes through no DNS:
/// Network framework makes an address endpoint of it (given as a `.name`
/// too), so on such a network the connection has no route and waits with
/// "Network is down".
///
/// Apple's answer for IPv4 literals is `getaddrinfo` with `PF_UNSPEC` and
/// `AI_DEFAULT` ("Supporting IPv6 DNS64/NAT64 Networks", and
/// getaddrinfo(3)). On an interface with IPv6, NAT64 and DNS64 and no IPv4,
/// it synthesizes the IPv6 address and, with `AI_ADDRCONFIG`, leaves the
/// IPv4 one out. Anywhere else it returns the IPv4 address at once,
/// without a lookup.
enum ServerEndpoint {
    /// Returns the addresses to connect to for an IPv4 literal, in the
    /// system's order. Empty when it can't say.
    typealias IPv4Resolver = @Sendable (IPv4Address) -> [NWEndpoint.Host]

    /// `host` as an IPv4 address, when it is one the way Network framework
    /// reads it (an address endpoint), else nil. An address scoped to an
    /// interface is left alone.
    static func ipv4Literal(_ host: String) -> IPv4Address? {
        guard case .ipv4(let address) = NWEndpoint.Host(host), address.interface == nil else { return nil }
        return address
    }

    /// The host to connect to for `host`:
    /// - a name or an IPv6 literal, exactly as given (`resolve` isn't asked);
    /// - an IPv4 literal, the IPv6 address `resolve` returns for it when it
    ///   returns no IPv4 address (an IPv6-only network with NAT64), else
    ///   the literal as given. An IPv4 or dual-stack network connects to
    ///   the address as before, and a network that can't reach it at all
    ///   fails as before, with its own error.
    static func connectionHost(for host: String, resolve: IPv4Resolver) -> NWEndpoint.Host {
        guard let literal = ipv4Literal(host) else { return NWEndpoint.Host(host) }
        let given = NWEndpoint.Host.ipv4(literal)
        let resolved = resolve(literal)
        if resolved.contains(where: { if case .ipv4 = $0 { true } else { false } }) { return given }
        return resolved.first { if case .ipv6 = $0 { true } else { false } } ?? given
    }

    /// The system's addresses for `literal`, from `getaddrinfo` with
    /// `PF_UNSPEC` and `AI_DEFAULT`, as Apple recommends for IP address
    /// literals. Call it off the main thread: there `getaddrinfo` doesn't
    /// synthesize at all (on an IPv6-only macOS 27.0 with NAT64, the same
    /// call returned the IPv4 address on the main thread and the NAT64
    /// one on any other). It can also block while the system learns a
    /// network's NAT64 prefix, so keep it off the cooperative pool too.
    static func systemAddresses(for literal: IPv4Address) -> [NWEndpoint.Host] {
        let text = literal.rawValue.map(String.init).joined(separator: ".")
        var hints = addrinfo()
        hints.ai_family = PF_UNSPEC
        hints.ai_socktype = SOCK_STREAM
        hints.ai_protocol = IPPROTO_TCP
        hints.ai_flags = AI_DEFAULT
        var list: UnsafeMutablePointer<addrinfo>?
        guard getaddrinfo(text, nil, &hints, &list) == 0, let list else { return [] }
        defer { freeaddrinfo(list) }

        var hosts: [NWEndpoint.Host] = []
        for entry in sequence(first: list, next: { $0.pointee.ai_next }) {
            guard let address = entry.pointee.ai_addr else { continue }
            switch Int32(address.pointee.sa_family) {
            case AF_INET:
                let bytes = address.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { pointer in
                    withUnsafeBytes(of: pointer.pointee.sin_addr) { Data($0) }
                }
                if let ipv4 = IPv4Address(bytes) { hosts.append(.ipv4(ipv4)) }
            case AF_INET6:
                let bytes = address.withMemoryRebound(to: sockaddr_in6.self, capacity: 1) { pointer in
                    withUnsafeBytes(of: pointer.pointee.sin6_addr) { Data($0) }
                }
                if let ipv6 = IPv6Address(bytes) { hosts.append(.ipv6(ipv6)) }
            default:
                continue
            }
        }
        return hosts
    }
}
