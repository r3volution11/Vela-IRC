// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Synchronization
import Testing
@testable import VelaIRC

/// The session's numbered requests to connect and disconnect
/// (`IRCClient.connect(with:request:)`, `disconnect(reason:request:)`).
/// Each goes to the client on its own, so one can arrive after a newer
/// one, or while the connection an older one asked for is still opening:
/// only the newest asked for does anything, and it's never lost to the one
/// still opening. Quick Connect's Connect Without Encryption, after a
/// secure connection failed, relies on it (#236).
@Suite(.timeLimit(.minutes(1)))
struct IRCClientRequestTests {
    /// A client whose secure connections stay opening (`holdsOpen`), as a
    /// TLS handshake with a server that doesn't answer does, and whose
    /// plain ones open at once. Every connection it makes, in order.
    private final class Connections: Sendable {
        private let made = Mutex<[MockTransport]>([])
        private let secure = Mutex<[Bool]>([])
        var all: [MockTransport] { made.withLock { $0 } }
        var tls: [Bool] { secure.withLock { $0 } }

        func make(_ config: IRCClientConfig) -> MockTransport {
            let transport = MockTransport(holdsOpen: config.useTLS)
            made.withLock { $0.append(transport) }
            secure.withLock { $0.append(config.useTLS) }
            return transport
        }
    }

    private static func config(tls: Bool) -> IRCClientConfig {
        var config = IRCClientConfig(host: "irc.example.org", port: tls ? 6697 : 6667, useTLS: tls, nick: "vela")
        config.floodPolicy = .disabled
        config.pingInterval = .zero
        return config
    }

    private func client(_ connections: Connections) -> (IRCClient, EventRecorder) {
        let client = IRCClient(config: Self.config(tls: true)) { connections.make($0) }
        return (client, EventRecorder(client.events))
    }

    /// Polls until `condition` holds; the limit guards against a hang.
    private func waitUntil(_ condition: () -> Bool) async throws {
        let deadline = ContinuousClock.now + .seconds(20)
        while !condition() {
            guard ContinuousClock.now < deadline else { throw WaitedTooLong() }
            try await Task.sleep(for: .milliseconds(2))
        }
    }

    private struct WaitedTooLong: Error {}

    @Test func aNewerRequestReplacesTheConnectionStillOpening() async throws {
        let connections = Connections()
        let (client, events) = client(connections)
        let secure = client.nextRequest()
        let opening = Task { await client.connect(with: Self.config(tls: true), request: secure) }
        try await waitUntil { connections.all.first?.isOpening == true }

        // Connect Without Encryption, while the secure one is still opening:
        // `updateConfig(_:)` and `connect()` would leave it opening, and
        // never connect without encryption.
        let plain = client.nextRequest()
        await client.connect(with: Self.config(tls: false), request: plain)
        await opening.value

        #expect(connections.tls == [true, false])
        #expect(connections.all[0].isClosed)
        #expect(connections.all[1].isOpen)
        #expect(await client.configuration.useTLS == false)
        #expect(await client.state == .registering)
        // The secure one's end comes before the plain one's request.
        func order() -> [String] {
            events.all.compactMap { event -> String? in
                switch event {
                case .requestTaken(let request): "taken \(request)"
                case .disconnected: "disconnected"
                case .stateChanged(.connecting): "connecting"
                default: nil
                }
            }
        }
        try await waitUntil { order().count >= 5 }
        #expect(order() == ["taken \(secure)", "connecting", "disconnected", "taken \(plain)", "connecting"])
        await client.disconnect()
    }

    @Test func anOlderRequestArrivingLateDoesNothing() async throws {
        let connections = Connections()
        let (client, events) = client(connections)
        let older = client.nextRequest()
        let newer = client.nextRequest()

        await client.connect(with: Self.config(tls: false), request: newer)
        // The secure one, asked for first, overtaken on the way.
        await client.connect(with: Self.config(tls: true), request: older)
        await client.disconnect(reason: nil, request: older)

        #expect(connections.tls == [false])
        #expect(connections.all[0].isOpen)
        #expect(await client.configuration.useTLS == false)
        #expect(await client.state == .registering)
        try await waitUntil { events.all.contains(.requestTaken(newer)) }
        #expect(!events.all.contains(.requestTaken(older)))
        await client.disconnect()
    }

    @Test func aDisconnectAskedForAfterAConnectWinsWhicheverArrivesFirst() async throws {
        let connections = Connections()
        let (client, _) = client(connections)
        let connect = client.nextRequest()
        let disconnect = client.nextRequest()

        await client.disconnect(reason: nil, request: disconnect)
        await client.connect(with: Self.config(tls: true), request: connect)

        #expect(connections.all.isEmpty)
        #expect(await client.state == .disconnected)
    }

    @Test func aDisconnectEndsTheConnectionStillOpening() async throws {
        let connections = Connections()
        let (client, events) = client(connections)
        let connect = client.nextRequest()
        let opening = Task { await client.connect(with: Self.config(tls: true), request: connect) }
        try await waitUntil { connections.all.first?.isOpening == true }

        let disconnect = client.nextRequest()
        await client.disconnect(reason: nil, request: disconnect)
        await opening.value

        #expect(connections.all.count == 1)
        #expect(connections.all[0].isClosed)
        #expect(await client.state == .disconnected)
        try await waitUntil { events.all.contains(.disconnected(reason: nil)) }
        #expect(events.all.contains(.requestTaken(disconnect)))
    }
}
