// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Synchronization
import Testing
@testable import VelaCore
import VelaIRC
import VelaStore

/// A session's requests to its client: the client's news arrives on the
/// main actor later than it happened, so what the session asks for can
/// cross what an older connection reports. Each request is numbered and
/// only the newest counts (#236: after a secure connection failed,
/// Connect Without Encryption could report the secure one's "Connection
/// refused", without trying).
@MainActor
@Suite("Connection requests")
struct ConnectionRequestTests {
    /// Every connection made, in order: secure ones stay opening
    /// (`holdsOpen`), as a TLS handshake with a server that doesn't answer
    /// does; plain ones reach a server that lets you in.
    private final class Connections: Sendable {
        private let made = Mutex<[(tls: Bool, transport: MockTransport, overlapped: Bool)]>([])
        var transports: [MockTransport] { made.withLock { $0.map(\.transport) } }
        var tls: [Bool] { made.withLock { $0.map(\.tls) } }
        /// Whether a connection was made while another was still opening or
        /// open.
        var overlapped: Bool { made.withLock { $0.contains(where: \.overlapped) } }

        func make(_ config: IRCClientConfig) -> MockTransport {
            let transport = MockTransport(holdsOpen: config.useTLS) { line in
                if line.hasPrefix("CAP LS") { return [":irc.test CAP * LS :server-time"] }
                if line.hasPrefix("CAP REQ ") { return [":irc.test CAP * ACK :\(line.dropFirst("CAP REQ ".count).drop { $0 == ":" })"] }
                if line == "CAP END" { return [":irc.test 001 doug :Welcome"] }
                return []
            }
            made.withLock { made in
                let overlapped = made.contains { !$0.transport.isClosed && ($0.transport.isOpen || $0.transport.isOpening) }
                made.append((config.useTLS, transport, overlapped))
            }
            return transport
        }
    }

    private func session(_ connections: Connections, tls: Bool = false) -> (NetworkSession, FakeHost) {
        let host = FakeHost()
        host.usesNetworkAddress = true
        let config = NetworkConfig(name: "Example", host: "irc.example.org", port: tls ? 6697 : 6667, useTLS: tls, nick: "doug")
        let session = NetworkSession(config: config, database: nil, transportFactory: { connections.make($0) })
        session.host = host
        return (session, host)
    }

    @Test func whatAnEarlierConnectionReportsLateIsntTheNewOnesFailure() async throws {
        let connections = Connections()
        let (session, host) = session(connections)
        defer { session.shutdown() }
        withExtendedLifetime(host) {}

        session.connect()
        // An earlier try's end, heard after this connection was asked for.
        session.handle(.disconnected(reason: "Connection refused"))

        #expect(session.lastError == nil, "Quick Connect would report it as this connection's")
        #expect(session.reconnectTask == nil, "it would try the old one again")
        try await waitUntil { session.isConnected }
        #expect(connections.tls == [false])
    }

    @Test func askingAgainWithTheSameSettingsBeforeHearingBackChangesNothing() async throws {
        let connections = Connections()
        let (session, host) = session(connections)
        defer { session.shutdown() }
        withExtendedLifetime(host) {}

        session.connect()
        // The network comes back before the session hears it's connecting.
        session.networkPathBecameAvailable()

        try await waitUntil { session.isConnected }
        #expect(connections.transports.count == 1)
    }

    @Test func disconnectingWhileItReconnectsStaysDisconnected() async throws {
        let connections = Connections()
        let (session, host) = session(connections)
        defer { session.shutdown() }
        withExtendedLifetime(host) {}
        session.connect()
        try await waitUntil { session.isConnected }

        session.reconnect()
        let reconnecting = try #require(session.reconnectTask)
        session.disconnect()
        await reconnecting.value

        #expect(!session.expectsConnection, "it connected again after you disconnected")
        try await waitUntil { session.connectionState == .disconnected }
        #expect(connections.transports.count == 1)
    }

    @Test func aNewAddressWhileTheOldIsStillOpeningNeverGoesBack() async throws {
        let connections = Connections()
        let (session, host) = session(connections, tls: true)
        defer { session.shutdown() }
        withExtendedLifetime(host) {}
        session.connect()
        try await waitUntil { connections.transports.first?.isOpening == true && session.connectionState == .connecting }

        // Without encryption now, as Quick Connect's Connect Without
        // Encryption (or the network editor) changes it.
        var config = session.config
        config.useTLS = false
        config.port = 6667
        session.updateConfig(config)

        try await waitUntil { session.isConnected }
        #expect(connections.tls == [true, false])
        #expect(connections.transports[0].isClosed)
        #expect(!connections.overlapped)
    }
}
