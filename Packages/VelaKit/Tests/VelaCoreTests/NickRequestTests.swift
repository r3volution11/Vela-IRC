// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing
@testable import VelaCore
import VelaIRC
import VelaStore
import VelaTestKit

/// When every nickname a network has is taken, the session asks
/// (`nickRequest`) and waits, rather than connecting as a made-up one.
@MainActor
@Suite("Nickname taken")
struct NickRequestTests {
    /// A session whose server turns down every nickname in `taken`, and
    /// welcomes any other.
    private func session(nick: String = "doug", alternates: [String] = [], taken: Set<String>, answerTimeout: Duration = .seconds(600))
        -> (NetworkSession, MockTransportFactory, FakeHost)
    {
        let factory = MockTransportFactory { transport, _ in
            transport.setResponder { line in
                if line.hasPrefix("CAP LS") { return [":irc.test CAP * LS :"] }
                if line.hasPrefix("NICK ") {
                    let nick = String(line.dropFirst(5))
                    if taken.contains(nick) { return [":irc.test 433 * \(nick) :Nickname is already in use"] }
                    if nick.contains("@") { return [":irc.test 432 * \(nick) :Erroneous nickname"] }
                    return [":irc.test 001 \(nick) :Welcome"]
                }
                return []
            }
        }
        let host = FakeHost()
        host.factory = factory
        host.nickAnswerTimeout = answerTimeout
        let config = NetworkConfig(name: "Libera.Chat", host: "irc.test", nick: nick, alternateNicks: alternates)
        let session = NetworkSession(config: config, database: nil, transportFactory: factory.makeTransport)
        session.host = host
        return (session, factory, host)
    }

    private func console(_ session: NetworkSession) -> [String] {
        session.serverBuffer.lines.map(\.text)
    }

    @Test func bothBackupsTakenAsksAndWaits() async throws {
        let (session, factory, host) = session(alternates: ["dougie", "dg"], taken: ["doug", "dougie", "dg"])
        defer { session.shutdown() }
        withExtendedLifetime(host) {}
        session.connect()
        try await waitUntil { session.nickRequest != nil }
        let request = try #require(session.nickRequest)
        #expect(request.tried == ["doug", "dougie", "dg"])
        #expect(request.suggestion == "doug_")
        #expect(session.connectionState == .registering, "the connection waits")
        #expect(console(session).contains { $0.contains("doug, dougie and dg are taken on Libera.Chat.") })
        #expect(session.registrationNickRefusal?.nick == "doug", "Quick Connect hears of it, naming yours")
        let transport = try #require(factory.latest)
        #expect(!transport.sentLines.contains { $0.hasPrefix("NICK doug_") }, "nothing made up")
    }

    @Test func theAnswerConnects() async throws {
        let (session, factory, host) = session(taken: ["doug"])
        defer { session.shutdown() }
        withExtendedLifetime(host) {}
        session.connect()
        try await waitUntil { session.nickRequest != nil }
        #expect(session.answerNickRequest("doug_") == nil)
        // Registered, not just connected: the client says .connected, then
        // .registered with the nick, back to back, and a slow runner can
        // look between the two. Registering writes "Connected as" (the
        // answer clears the question at once, so that tells nothing).
        try await waitUntil { session.isConnected && console(session).contains { $0.hasPrefix("Connected as") } }
        #expect(session.nick == "doug_")
        #expect(session.nickRequest == nil)
        #expect(factory.transports.count == 1, "on the same connection")
        #expect(try #require(factory.latest).sentLines.contains("NICK doug_"))
    }

    @Test func aBadAnswerSaysWhy() async throws {
        let (session, _, host) = session(taken: ["doug"])
        defer { session.shutdown() }
        withExtendedLifetime(host) {}
        session.connect()
        try await waitUntil { session.nickRequest != nil }
        #expect(session.answerNickRequest("1doug") == "Nicknames can't start with a digit or - # & : $")
        #expect(session.nickRequest != nil, "still asking")
    }

    @Test func anErroneousNickIsAsked() async throws {
        let (session, _, host) = session(nick: "d@ug", taken: [])
        defer { session.shutdown() }
        withExtendedLifetime(host) {}
        session.connect()
        try await waitUntil { session.nickRequest != nil }
        let request = try #require(session.nickRequest)
        #expect(request.code == "432")
        #expect(!request.isInUse)
        #expect(NickPrompt.headline(request, network: session.displayName) == "Libera.Chat doesn't allow the nickname d@ug.")
    }

    /// Nobody answering for a long time ends the connection; the question
    /// stays, nothing reconnects by itself, and answering connects again,
    /// with the chosen nick after the network's own.
    @Test func theQuestionOutlivesTheConnection() async throws {
        let (session, factory, host) = session(alternates: ["dougie"], taken: ["doug", "dougie"], answerTimeout: .milliseconds(300))
        defer { session.shutdown() }
        withExtendedLifetime(host) {}
        session.connect()
        try await waitUntil { session.nickRequest != nil }
        try await waitUntil { session.connectionState == .disconnected }
        #expect(session.nickRequest != nil, "still asking")
        #expect(session.lastError == "No nickname was chosen in time")
        try await Task.sleep(for: .milliseconds(300))
        #expect(factory.transports.count == 1, "no reconnecting by itself")

        #expect(session.answerNickRequest("dougcat") == nil)
        try await waitUntil { session.isConnected && console(session).contains { $0.hasPrefix("Connected as") } }
        #expect(session.nick == "dougcat")
        let lines = try #require(factory.latest).sentLines.filter { $0.hasPrefix("NICK ") }
        #expect(lines == ["NICK doug", "NICK dougie", "NICK dougcat"])
    }

    @Test func disconnectingStopsAsking() async throws {
        let (session, _, host) = session(taken: ["doug"])
        defer { session.shutdown() }
        withExtendedLifetime(host) {}
        session.connect()
        try await waitUntil { session.nickRequest != nil }
        session.disconnect()
        #expect(session.nickRequest == nil)
    }
}
