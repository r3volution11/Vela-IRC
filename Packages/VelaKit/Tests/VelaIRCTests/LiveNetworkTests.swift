// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing
@testable import VelaIRC

/// Opt-in tests against real servers. Run with
/// `VELA_LIVE_TESTS=1 swift test --filter LiveNetworkTests`.
@Suite(
    .enabled(if: ProcessInfo.processInfo.environment["VELA_LIVE_TESTS"] != nil),
    .timeLimit(.minutes(1))
)
struct LiveNetworkTests {
    @Test func tlsConnectsToLibera() async throws {
        let transport = NetworkTransport(host: "irc.libera.chat", port: 6697, useTLS: true)
        let stream = try await transport.open()
        var iterator = stream.makeAsyncIterator()
        let first = try await iterator.next()
        #expect(first != nil)
        await transport.close()
    }

    @Test func rejectsInvalidCertificate() async throws {
        let transport = NetworkTransport(host: "self-signed.badssl.com", port: 443, useTLS: true)
        await #expect {
            _ = try await transport.open()
        } throws: { error in
            guard case IRCTransportError.certificateRejected = error else { return false }
            return true
        }
    }

    @Test func rejectsWrongHost() async throws {
        let transport = NetworkTransport(host: "wrong.host.badssl.com", port: 443, useTLS: true)
        await #expect(throws: IRCTransportError.self) { _ = try await transport.open() }
    }

    @Test func acceptsInvalidCertificateWhenAllowed() async throws {
        let transport = NetworkTransport(host: "self-signed.badssl.com", port: 443, useTLS: true, allowInvalidCertificates: true)
        _ = try await transport.open()
        await transport.close()
    }

    @Test func unknownHostFails() async throws {
        let transport = NetworkTransport(host: "no-such-host.invalid", port: 6697, useTLS: true)
        await #expect(throws: IRCTransportError.self) { _ = try await transport.open() }
    }

    /// A server given by its IPv4 address is checked against that address,
    /// also now that the address goes through `getaddrinfo` (issue #72).
    /// 1.1.1.1's certificate names its address.
    @Test func tlsVerifiesAnIPv4AddressAgainstItsCertificate() async throws {
        let transport = NetworkTransport(host: "1.1.1.1", port: 443, useTLS: true)
        _ = try await transport.open()
        await transport.close()
    }

    /// badssl.com's certificate names only host names, so reaching it by
    /// its address is rejected.
    @Test func tlsRejectsAnIPv4AddressItsCertificateDoesNotName() async throws {
        let address = try #require(Self.ipv4Address(of: "badssl.com"))
        let transport = NetworkTransport(host: address, port: 443, useTLS: true)
        await #expect {
            _ = try await transport.open()
        } throws: { error in
            guard case IRCTransportError.certificateRejected = error else { return false }
            return true
        }
    }

    private static func ipv4Address(of name: String) -> String? {
        var hints = addrinfo()
        hints.ai_family = AF_INET
        hints.ai_socktype = SOCK_STREAM
        var list: UnsafeMutablePointer<addrinfo>?
        guard getaddrinfo(name, nil, &hints, &list) == 0, let list, let address = list.pointee.ai_addr else { return nil }
        defer { freeaddrinfo(list) }
        var text = [CChar](repeating: 0, count: Int(NI_MAXHOST))
        guard getnameinfo(address, list.pointee.ai_addrlen, &text, socklen_t(text.count), nil, 0, NI_NUMERICHOST) == 0 else { return nil }
        return String(cString: text)
    }
}
