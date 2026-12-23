// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Network
import Synchronization
import Testing
@testable import VelaIRC

/// Where `NetworkTransport` connects for a server's address (issue #72:
/// on an IPv6-only network an IPv4 literal needs its NAT64 address).
struct ServerEndpointTests {
    private static let server = IPv4Address("203.0.113.10")!
    /// 203.0.113.10 behind the well-known NAT64 prefix, as `getaddrinfo`
    /// gives it on an IPv6-only network that uses it.
    private static let synthesized = IPv6Address("64:ff9b::cb00:710a")!

    /// A resolver that answers `answer` and counts the questions.
    private final class Resolver: Sendable {
        let answer: [NWEndpoint.Host]
        private let asked = Mutex<[IPv4Address]>([])
        init(_ answer: [NWEndpoint.Host]) { self.answer = answer }
        var calls: [IPv4Address] { asked.withLock { $0 } }
        var resolve: ServerEndpoint.IPv4Resolver {
            { [self] literal in
                asked.withLock { $0.append(literal) }
                return answer
            }
        }
    }

    @Test(arguments: ["irc.libera.chat", "203.0.113.10.nip.io", "localhost", "2001:db8::10", "::1", "fe80::1%lo0"])
    func namesAndIPv6LiteralsStayAsGiven(host: String) {
        let resolver = Resolver([.ipv6(Self.synthesized)])
        #expect(ServerEndpoint.connectionHost(for: host, resolve: resolver.resolve) == NWEndpoint.Host(host))
        #expect(resolver.calls.isEmpty)
        #expect(ServerEndpoint.ipv4Literal(host) == nil)
    }

    @Test func ipv4LiteralOnAnIPv6OnlyNetworkUsesItsNAT64Address() {
        let resolver = Resolver([.ipv6(Self.synthesized)])
        #expect(ServerEndpoint.connectionHost(for: "203.0.113.10", resolve: resolver.resolve) == .ipv6(Self.synthesized))
        #expect(resolver.calls == [Self.server])
    }

    @Test func theFirstOfSeveralNAT64AddressesWins() {
        let other = IPv6Address("2001:db8:64::cb00:710a")!
        let resolver = Resolver([.ipv6(other), .ipv6(Self.synthesized)])
        #expect(ServerEndpoint.connectionHost(for: "203.0.113.10", resolve: resolver.resolve) == .ipv6(other))
    }

    @Test func ipv4LiteralWhereIPv4WorksStaysAsGiven() {
        let resolver = Resolver([.ipv4(Self.server)])
        #expect(ServerEndpoint.connectionHost(for: "203.0.113.10", resolve: resolver.resolve) == .ipv4(Self.server))
        #expect(resolver.calls == [Self.server])
    }

    /// Any IPv4 answer means the system can reach IPv4, so nothing changes.
    @Test func anIPv4AnswerBesideIPv6KeepsTheLiteral() {
        let resolver = Resolver([.ipv6(Self.synthesized), .ipv4(Self.server)])
        #expect(ServerEndpoint.connectionHost(for: "203.0.113.10", resolve: resolver.resolve) == .ipv4(Self.server))
    }

    /// No answer (no NAT64, or a lookup error): connect to the literal as
    /// before, and let the connection report why it can't.
    @Test func noAnswerKeepsTheLiteral() {
        let resolver = Resolver([])
        #expect(ServerEndpoint.connectionHost(for: "203.0.113.10", resolve: resolver.resolve) == .ipv4(Self.server))
    }

    /// The resolver is asked with the address as Network framework reads
    /// it, so shorthand forms get the same answer as the full one.
    @Test func shorthandIPv4IsResolvedInFull() {
        let resolver = Resolver([.ipv6(Self.synthesized)])
        _ = ServerEndpoint.connectionHost(for: "127.1", resolve: resolver.resolve)
        #expect(resolver.calls == [IPv4Address("127.0.0.1")!])
    }

    /// On a network with IPv4, as here and on CI, `getaddrinfo` returns
    /// the address itself at once. (On an IPv6-only network with NAT64 it
    /// would return only synthesized IPv6 addresses instead.)
    @Test func systemResolverReturnsTheAddressOrItsNAT64Form() {
        let addresses = ServerEndpoint.systemAddresses(for: Self.server)
        #expect(!addresses.isEmpty)
        let ipv4 = addresses.filter { if case .ipv4 = $0 { true } else { false } }
        #expect(ipv4.allSatisfy { $0 == .ipv4(Self.server) })
        if ipv4.isEmpty {
            #expect(addresses.allSatisfy { if case .ipv6 = $0 { true } else { false } })
        }
    }

    /// getaddrinfo never synthesizes for loopback addresses, on any network.
    @Test func systemResolverNeverTranslatesLoopback() {
        let addresses = ServerEndpoint.systemAddresses(for: .loopback)
        #expect(addresses.allSatisfy { $0 == .ipv4(.loopback) })
    }
}
