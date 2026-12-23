// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing
@testable import VelaCore
import VelaIRC
import VelaStore

/// `/join` with no channel: in a channel's tab it joins that channel again
/// (what "Not in channel — /join to rejoin" asks for), with its saved key;
/// anywhere else it shows what it takes, as before.
@MainActor
@Suite("/join with no channel")
struct JoinCommandTests {
    private static let usage = "Usage: /join <#channel>[,#other] [keys]"

    /// A session connected to `FakeIRCd` and in `autoJoin`'s channels,
    /// with `keychain` for their keys.
    private func connect(
        _ server: FakeIRCd, autoJoin: [AutoJoinChannel] = [AutoJoinChannel(name: "#vela")], keychain: Keychain = .inMemory(),
        prepare: (NetworkConfig) throws -> Void = { _ in }
    ) async throws -> NetworkSession {
        let host = FakeHost()
        host.factory = server.factory
        host.behavior.autoReconnect = false
        let config = NetworkConfig(name: "Test", host: "irc.test", nick: "doug", autoJoin: autoJoin)
        try prepare(config)
        let session = NetworkSession(config: config, database: nil, transportFactory: server.factory.makeTransport)
        session.host = host
        session.keychain = keychain
        session.connect()
        try await waitUntil(timeout: .seconds(30)) {
            session.isConnected && autoJoin.allSatisfy { session.buffer(named: $0.name)?.isJoined == true }
        }
        return session
    }

    private func joins(_ server: FakeIRCd) -> [String] {
        server.sent.filter { $0.hasPrefix("JOIN") }
    }

    /// Waits for a line sent after everything before it, so what wasn't
    /// sent by then never was.
    private func sentSoFar(_ session: NetworkSession, _ server: FakeIRCd) async throws {
        let marker = "PING sentinel-\(UUID().uuidString)"
        session.sendRaw(marker)
        try await waitUntil(timeout: .seconds(30)) { server.sent.contains(marker) }
    }

    /// Leaves `channel` as Leave Channel does, and has the server confirm
    /// it (FakeIRCd doesn't answer PART).
    private func leave(_ channel: BufferModel, in session: NetworkSession, _ server: FakeIRCd) async throws {
        session.leave(channel)
        try await waitUntil(timeout: .seconds(30)) { server.sent.contains("PART \(channel.name)") }
        server.send(":doug!d@host PART \(channel.name)")
        try await waitUntil(timeout: .seconds(30)) { !channel.isJoined }
    }

    @Test func parsesAsAJoinOfNoChannel() {
        #expect(InputCommand.parse("/join") == .join(channels: [], keys: []))
        #expect(InputCommand.parse("/j  ") == .join(channels: [], keys: []))
        #expect(InputCommand.parse("/join #vela") == .join(channels: ["#vela"], keys: []))
    }

    /// In the tab of a channel you left, `/join` joins it again, shows
    /// your join, and puts it back on the auto-join list.
    @Test func inAChannelYouLeftItJoinsItAgain() async throws {
        let server = FakeIRCd(topics: ["#vela": "Welcome"])
        let session = try await connect(server)
        defer { session.shutdown() }
        let vela = try #require(session.buffer(named: "#vela"))
        try await leave(vela, in: session, server)
        #expect(session.config.autoJoin.isEmpty)
        #expect(!session.rejoins(vela))

        let start = vela.lines.count
        session.submit("/join", in: vela)
        try await waitUntil(timeout: .seconds(30)) { vela.isJoined }
        #expect(joins(server) == ["JOIN #vela", "JOIN #vela"])
        #expect(vela.lines.dropFirst(start).contains { $0.kind == .join && $0.isSelf })
        #expect(!vela.lines.dropFirst(start).contains { $0.kind == .error })
        #expect(session.config.autoJoin.map(\.name) == ["#vela"])
        #expect(session.rejoins(vela))
    }

    /// A channel with a key saved in the Keychain is joined with it.
    @Test func itJoinsWithTheChannelsSavedKey() async throws {
        let server = FakeIRCd()
        let keychain = Keychain.inMemory()
        let session = try await connect(server, autoJoin: [AutoJoinChannel(name: "#Secret", hasKey: true)], keychain: keychain) { config in
            try keychain.setSecret("hunter2", account: Keychain.channelKeyAccount(networkID: config.id, channel: "#secret"))
        }
        defer { session.shutdown() }
        #expect(joins(server) == ["JOIN #Secret hunter2"])
        let secret = try #require(session.buffer(named: "#Secret"))
        try await leave(secret, in: session, server)

        session.submit("/join", in: secret)
        try await waitUntil(timeout: .seconds(30)) { secret.isJoined }
        #expect(joins(server) == ["JOIN #Secret hunter2", "JOIN #Secret hunter2"])
        #expect(session.config.autoJoin == [AutoJoinChannel(name: "#Secret", hasKey: true)])
    }

    /// Kicked, with no key: a plain JOIN of the tab's channel.
    @Test func afterAKickItJoinsWithoutAKey() async throws {
        let server = FakeIRCd()
        let session = try await connect(server)
        defer { session.shutdown() }
        let vela = try #require(session.buffer(named: "#vela"))
        server.send(":alice!a@host KICK #vela doug :out")
        try await waitUntil(timeout: .seconds(30)) { !vela.isJoined }

        session.submit("/j", in: vela)
        try await waitUntil(timeout: .seconds(30)) { vela.isJoined }
        #expect(joins(server) == ["JOIN #vela", "JOIN #vela"])
    }

    /// In the network's console there's no channel to join: the usage line,
    /// connected or not, and nothing sent.
    @Test func inTheServerTabItShowsTheUsage() async throws {
        let server = FakeIRCd()
        let session = try await connect(server)
        defer { session.shutdown() }
        session.submit("/join", in: session.serverBuffer)
        #expect(session.serverBuffer.lines.last?.kind == .error)
        #expect(session.serverBuffer.lines.last?.text == Self.usage)
        try await sentSoFar(session, server)
        #expect(joins(server) == ["JOIN #vela"])

        session.disconnect(reason: nil)
        try await waitUntil(timeout: .seconds(30)) { session.connectionState == .disconnected }
        session.submit("/join", in: session.serverBuffer)
        #expect(session.serverBuffer.lines.last?.text == Self.usage)
        #expect(joins(server) == ["JOIN #vela"])
    }

    /// In a private conversation, the same: the usage line, and no JOIN of
    /// the nick.
    @Test func inAPrivateConversationItShowsTheUsage() async throws {
        let server = FakeIRCd()
        let session = try await connect(server)
        defer { session.shutdown() }
        server.send(":alice!a@host PRIVMSG doug :hi")
        try await waitUntil(timeout: .seconds(30)) { session.buffer(named: "alice") != nil }
        let alice = try #require(session.buffer(named: "alice"))
        #expect(alice.kind == .query)

        session.submit("/join", in: alice)
        #expect(alice.lines.last?.kind == .error)
        #expect(alice.lines.last?.text == Self.usage)
        try await sentSoFar(session, server)
        #expect(joins(server) == ["JOIN #vela"])
    }
}
