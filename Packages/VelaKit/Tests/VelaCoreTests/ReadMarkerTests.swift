// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing
@testable import VelaCore
import VelaIRC
import VelaStore
import VelaTestKit

/// IRCv3 read markers (`draft/read-marker`): what's read on one client
/// (the Mac) is read on the others (the iPhone), through the server.
@MainActor
@Suite("Read markers")
struct ReadMarkerTests {
    private let base = Date(timeIntervalSince1970: 1_800_000_000)

    private func makeSession(capabilities: Set<String> = ["draft/read-marker", "server-time"]) -> (NetworkSession, FakeHost) {
        let host = FakeHost()
        let session = NetworkSession(config: NetworkConfig(name: "Test", host: "irc.test", nick: "doug"), database: nil)
        session.host = host
        session.nick = "doug"
        session.connectionState = .connected
        session.capabilities = capabilities
        var support = ISupport()
        support.apply(["PREFIX=(ov)@+", "CHANTYPES=#", "CASEMAPPING=rfc1459"])
        session.isupport = support
        return (session, host)
    }

    private func feed(_ session: NetworkSession, _ lines: String...) {
        for line in lines { session.handle(.message(IRCMessage(line: line)!, batch: nil)) }
    }

    private func at(_ seconds: Double) -> String { IRCTime.format(base.addingTimeInterval(seconds)) }

    /// #vela with three messages from others, at 10, 20 and 30 seconds, the
    /// second mentioning you.
    private func channelWithUnread(_ session: NetworkSession) throws -> BufferModel {
        feed(
            session,
            ":doug!d@host JOIN #vela",
            "@time=\(at(10)) :ada!a@host PRIVMSG #vela :one",
            "@time=\(at(20)) :ada!a@host PRIVMSG #vela :doug: two",
            "@time=\(at(30)) :ada!a@host PRIVMSG #vela :three"
        )
        let vela = try #require(session.buffer(named: "#vela"))
        #expect(vela.unreadCount == 3)
        #expect(vela.highlightCount == 1)
        return vela
    }

    // MARK: From the server

    @Test func aMarkerFromAnotherClientClearsWhatItRead() throws {
        let (session, host) = makeSession()
        withExtendedLifetime(host) {}
        let vela = try channelWithUnread(session)

        feed(session, ":irc.test MARKREAD #vela timestamp=\(at(20))")

        #expect(vela.unreadCount == 1, "only the message after the marker")
        #expect(vela.highlightCount == 0, "the mention was read elsewhere")
        #expect(vela.lastReadAt == base.addingTimeInterval(20))
    }

    @Test func anOlderMarkerOrNoneChangesNothing() throws {
        let (session, host) = makeSession()
        withExtendedLifetime(host) {}
        let vela = try channelWithUnread(session)
        session.markRead(vela, upTo: base.addingTimeInterval(20))

        feed(session, ":irc.test MARKREAD #vela timestamp=\(at(5))", ":irc.test MARKREAD #vela timestamp=*")

        #expect(vela.lastReadAt == base.addingTimeInterval(20), "a marker never moves back")
        #expect(vela.unreadCount == 1)
    }

    @Test func aMarkerForAPrivateConversation() throws {
        let (session, host) = makeSession()
        withExtendedLifetime(host) {}
        feed(session, "@time=\(at(10)) :ada!a@host PRIVMSG doug :hi", "@time=\(at(20)) :ada!a@host PRIVMSG doug :there?")
        let ada = try #require(session.buffer(named: "ada"))
        #expect(ada.unreadCount == 2)

        // Case-insensitive, as names are on IRC.
        feed(session, ":irc.test MARKREAD ADA timestamp=\(at(20))")

        #expect(ada.unreadCount == 0)
        #expect(ada.highlightCount == 0)
    }

    @Test func aMarkerForAConversationNotOpenHereIsKeptForLater() throws {
        let (session, host) = makeSession()
        withExtendedLifetime(host) {}
        feed(session, ":irc.test MARKREAD #elsewhere timestamp=\(at(20))")
        #expect(session.buffer(named: "#elsewhere") == nil, "a marker opens nothing")
        #expect(session.serverReadMarkers[session.fold("#elsewhere")] == base.addingTimeInterval(20))
    }

    // MARK: To the server

    /// A scripted server with read markers, joining #vela, where ada says
    /// one line, and a private conversation with bob already open.
    private func connected(withReadMarkers: Bool = true) async throws -> (NetworkSession, MockTransport, FakeHost) {
        let caps = "server-time message-tags" + (withReadMarkers ? " draft/read-marker" : "")
        let stamp = at(10)
        let factory = MockTransportFactory { transport, _ in
            transport.setResponder { line in
                if line.hasPrefix("CAP LS") { return [":irc.test CAP * LS :\(caps)"] }
                if line.hasPrefix("CAP REQ :") { return [":irc.test CAP * ACK :\(line.dropFirst("CAP REQ :".count))"] }
                if line == "CAP END" { return [":irc.test 001 doug :Welcome", ":irc.test 005 doug CHANTYPES=# :are supported"] }
                if line.hasPrefix("JOIN ") {
                    var reply = [":doug!d@host JOIN #vela"]
                    if withReadMarkers { reply.append(":irc.test MARKREAD #vela timestamp=*") }
                    return reply + [
                        ":irc.test 353 doug = #vela :doug ada", ":irc.test 366 doug #vela :End",
                        "@time=\(stamp) :ada!a@host PRIVMSG #vela :hello",
                    ]
                }
                return []
            }
        }
        let host = FakeHost()
        host.factory = factory
        var config = NetworkConfig(name: "Test", host: "irc.test", nick: "doug")
        config.autoJoin = [AutoJoinChannel(name: "#vela")]
        let session = NetworkSession(config: config, database: nil, transportFactory: factory.makeTransport)
        session.host = host
        _ = session.ensureBuffer(name: "bob", kind: .query)
        session.connect()
        try await waitUntil { factory.latest != nil }
        let transport = try #require(factory.latest)
        try await waitUntil { session.buffer(named: "#vela")?.lines.contains { $0.text == "hello" } == true }
        return (session, transport, host)
    }

    @Test func readingTellsTheServerOnce() async throws {
        let (session, transport, host) = try await connected()
        defer { session.shutdown() }
        withExtendedLifetime(host) {}
        let vela = try #require(session.buffer(named: "#vela"))

        session.markRead(vela)
        session.markRead(vela)

        // Sending goes through the client, on its own time.
        try await waitUntil { transport.sentLines.contains { $0.hasPrefix("MARKREAD #vela") } }
        try await Task.sleep(for: .milliseconds(100))
        let markers = transport.sentLines.filter { $0.hasPrefix("MARKREAD #vela") }
        #expect(markers == ["MARKREAD #vela timestamp=\(at(10))"], "sent once, with the newest line's time")
    }

    @Test func privateConversationsAskForTheirMarkers() async throws {
        let (session, transport, host) = try await connected()
        defer { session.shutdown() }
        withExtendedLifetime(host) {}
        try await waitUntil { transport.sentLines.contains("MARKREAD bob") }
        #expect(!transport.sentLines.contains("MARKREAD #vela"), "a channel's comes with joining it")
    }

    @Test func aMarkerFromTheServerIsNotSentBack() async throws {
        let (session, transport, host) = try await connected()
        defer { session.shutdown() }
        withExtendedLifetime(host) {}
        let vela = try #require(session.buffer(named: "#vela"))

        session.handle(.message(IRCMessage(line: ":irc.test MARKREAD #vela timestamp=\(at(10))")!, batch: nil))
        session.markRead(vela)
        try await Task.sleep(for: .milliseconds(200))

        #expect(vela.unreadCount == 0)
        #expect(!transport.sentLines.contains { $0.hasPrefix("MARKREAD #vela ") })
    }

    @Test func readingAlongOnScreenKeepsTheServerCurrent() async throws {
        let interval = NetworkSession.readMarkerInterval
        NetworkSession.readMarkerInterval = .milliseconds(50)
        defer { NetworkSession.readMarkerInterval = interval }
        let (session, transport, host) = try await connected()
        defer { session.shutdown() }
        let vela = try #require(session.buffer(named: "#vela"))
        host.visible = vela.id

        // Two lines while #vela is on screen: one update, with the newer.
        transport.receive(lines: [
            "@time=\(at(20)) :ada!a@host PRIVMSG #vela :still here",
            "@time=\(at(30)) :ada!a@host PRIVMSG #vela :and here",
        ])

        try await waitUntil { transport.sentLines.contains { $0.hasPrefix("MARKREAD #vela") } }
        try await Task.sleep(for: .milliseconds(150))
        #expect(transport.sentLines.filter { $0.hasPrefix("MARKREAD #vela") } == ["MARKREAD #vela timestamp=\(at(30))"])
        #expect(vela.lastReadAt == base.addingTimeInterval(30))
    }

    @Test func aConversationOffScreenWaitsToBeRead() async throws {
        let interval = NetworkSession.readMarkerInterval
        NetworkSession.readMarkerInterval = .milliseconds(50)
        defer { NetworkSession.readMarkerInterval = interval }
        let (session, transport, host) = try await connected()
        defer { session.shutdown() }
        withExtendedLifetime(host) {}
        let vela = try #require(session.buffer(named: "#vela"))

        transport.receive(lines: ["@time=\(at(20)) :ada!a@host PRIVMSG #vela :still here"])
        try await waitUntil { vela.lines.contains { $0.text == "still here" } }
        try await Task.sleep(for: .milliseconds(200))

        #expect(!transport.sentLines.contains { $0.hasPrefix("MARKREAD #vela ") })
        #expect(vela.unreadCount == 2)
    }

    @Test func withoutTheCapabilityNothingIsSent() async throws {
        let (session, transport, host) = try await connected(withReadMarkers: false)
        defer { session.shutdown() }
        withExtendedLifetime(host) {}
        let vela = try #require(session.buffer(named: "#vela"))

        session.markRead(vela)
        try await Task.sleep(for: .milliseconds(200))

        #expect(!transport.sentLines.contains { $0.hasPrefix("MARKREAD") })
    }
}
