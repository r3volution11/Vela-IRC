// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing
@testable import VelaCore
import VelaIRC
import VelaStore
import VelaTestKit

/// Wi-Fi to cellular, another Wi-Fi, a VPN: a connection made on the old
/// network may be dead without knowing it, so a network change checks it
/// at once instead of waiting minutes for the keepalive.
@MainActor
@Suite("Network changes")
struct NetworkChangeTests {
    private func connected() async throws -> (NetworkSession, MockTransport, FakeHost) {
        let factory = MockTransportFactory { transport, _ in
            transport.setResponder { line in
                if line.hasPrefix("CAP LS") { return [":irc.test CAP * LS :server-time"] }
                if line.hasPrefix("CAP REQ ") {
                    return [":irc.test CAP * ACK :\(line.dropFirst("CAP REQ ".count).drop { $0 == ":" })"]
                }
                if line == "CAP END" { return [":irc.test 001 doug :Welcome"] }
                return []
            }
        }
        let host = FakeHost()
        host.factory = factory
        // The keepalive on, as in the app: the check works through it.
        host.pingInterval = .seconds(90)
        host.pingTimeout = .seconds(60)
        let session = NetworkSession(config: NetworkConfig(name: "Test", host: "irc.test", nick: "doug"), database: nil, transportFactory: factory.makeTransport)
        session.host = host
        session.connect()
        try await waitUntil { session.isConnected }
        return (session, try #require(factory.latest), host)
    }

    @Test func aConnectedSessionChecksItsConnection() async throws {
        let (session, transport, host) = try await connected()
        defer { session.shutdown() }
        withExtendedLifetime(host) {}

        session.networkPathChanged()

        try await waitUntil { transport.sentLines.contains { $0.hasPrefix("PING vela-ping-") } }
    }

    @Test func aDroppedSessionConnectsAtOnce() async throws {
        let (session, transport, host) = try await connected()
        defer { session.shutdown() }
        let factory = try #require(host.factory)
        transport.finish()
        try await waitUntil { session.connectionState == .disconnected }
        let before = factory.transports.count

        // Without waiting for the reconnect's backoff (2 seconds or so).
        session.networkPathChanged()

        try await waitUntil(timeout: .milliseconds(800)) { factory.transports.count > before }
    }
}
