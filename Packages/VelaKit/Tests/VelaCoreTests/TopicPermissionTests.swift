// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing
@testable import VelaCore
import VelaIRC
import VelaStore

/// Who may set a channel's topic (`NetworkSession.canSetTopic(in:)`), which
/// decides whether the topic opens as a field to edit.
@MainActor
@Suite("Setting the topic")
struct TopicPermissionTests {
    private func makeChannel(own prefix: String = "") -> (NetworkSession, BufferModel) {
        let session = NetworkSession(config: NetworkConfig(name: "Test", host: "irc.test", nick: "doug"), database: nil)
        session.host = FakeHost()
        session.nick = "doug"
        session.connectionState = .connected
        var support = ISupport()
        support.apply(["PREFIX=(qaohv)~&@%+", "CHANTYPES=#", "CHANMODES=beI,k,l,imnpst", "CASEMAPPING=rfc1459"])
        session.isupport = support
        feed(session, ":doug!d@host JOIN #vela", ":irc.test 353 doug = #vela :\(prefix)doug wren", ":irc.test 366 doug #vela :End")
        return (session, session.buffer(named: "#vela")!)
    }

    private func feed(_ session: NetworkSession, _ lines: String...) {
        for line in lines { session.handle(.message(IRCMessage(line: line)!, batch: nil)) }
    }

    @Test func opsAndHalfopsMayAlways() {
        for prefix in ["~", "&", "@", "%"] {
            let (session, channel) = makeChannel(own: prefix)
            feed(session, ":irc.test 324 doug #vela +nt")
            #expect(session.canSetTopic(in: channel), "\(prefix)")
        }
    }

    @Test func othersOnlyWithoutPlusT() {
        let (session, channel) = makeChannel(own: "+")
        // Not known yet: as if +t, the usual default.
        #expect(!session.canSetTopic(in: channel))
        feed(session, ":irc.test 324 doug #vela +nt")
        #expect(!session.canSetTopic(in: channel))
        feed(session, ":irc.test 324 doug #vela +n")
        #expect(session.canSetTopic(in: channel))
    }

    @Test func followsModeChanges() {
        let (session, channel) = makeChannel()
        feed(session, ":irc.test 324 doug #vela +ntl 50")
        #expect(channel.isTopicProtected == true)
        feed(session, ":wren!w@host MODE #vela -t+k secret")
        #expect(channel.isTopicProtected == false)
        #expect(session.canSetTopic(in: channel))
        feed(session, ":wren!w@host MODE #vela +mt")
        #expect(!session.canSetTopic(in: channel))
    }

    @Test func yourOwnRankCounts() {
        let (session, channel) = makeChannel()
        feed(session, ":irc.test 324 doug #vela +nt")
        #expect(!session.canSetTopic(in: channel))
        feed(session, ":wren!w@host MODE #vela +h doug")
        #expect(session.canSetTopic(in: channel))
        feed(session, ":wren!w@host MODE #vela -h doug")
        #expect(!session.canSetTopic(in: channel))
    }

    @Test func notOutsideTheChannelOrOffline() {
        let (session, channel) = makeChannel(own: "@")
        session.connectionState = .disconnected
        #expect(!session.canSetTopic(in: channel))
        session.connectionState = .connected
        feed(session, ":doug!d@host PART #vela")
        #expect(!session.canSetTopic(in: channel))
        #expect(!session.canSetTopic(in: session.serverBuffer))
    }

    @Test func joiningAsksForTheModesQuietly() async throws {
        let factory = MockTransportFactory { transport, _ in
            transport.setResponder { line in
                if line.hasPrefix("CAP LS") { return [":irc.test CAP * LS :server-time"] }
                if line.hasPrefix("CAP REQ") { return [":irc.test CAP * ACK :server-time"] }
                if line == "CAP END" {
                    return [":irc.test 001 doug :Welcome", ":irc.test 005 doug CHANTYPES=# PREFIX=(ov)@+ :are supported"]
                }
                if line == "JOIN #vela" {
                    return [":doug!d@host JOIN #vela", ":irc.test 353 doug = #vela :doug wren", ":irc.test 366 doug #vela :End"]
                }
                if line == "MODE #vela" {
                    return [":irc.test 324 doug #vela +n", ":irc.test 329 doug #vela 1700000000"]
                }
                return []
            }
        }
        let host = FakeHost()
        host.factory = factory
        let config = NetworkConfig(name: "Test", host: "irc.test", nick: "doug", autoJoin: [AutoJoinChannel(name: "#vela")])
        let session = NetworkSession(config: config, database: nil, transportFactory: factory.makeTransport)
        session.host = host
        session.connect()
        try await waitUntil { session.buffer(named: "#vela")?.isTopicProtected != nil }
        let channel = try #require(session.buffer(named: "#vela"))
        #expect(channel.isTopicProtected == false)
        #expect(session.canSetTopic(in: channel))
        // Nothing shown for it: you didn't ask.
        #expect(!channel.lines.contains { $0.text.contains("Modes") || $0.text.contains("+n") })
        #expect(!session.serverBuffer.lines.contains { $0.text.contains("Modes") })
        withExtendedLifetime(session) {}
    }

    @Test func settingSendsOneLine() async throws {
        let factory = MockTransportFactory { transport, _ in
            transport.setResponder { line in
                if line.hasPrefix("CAP LS") { return [":irc.test CAP * LS :server-time"] }
                if line.hasPrefix("CAP REQ") { return [":irc.test CAP * ACK :server-time"] }
                if line == "CAP END" { return [":irc.test 001 doug :Welcome"] }
                if line == "JOIN #vela" { return [":doug!d@host JOIN #vela"] }
                return []
            }
        }
        let host = FakeHost()
        host.factory = factory
        let config = NetworkConfig(name: "Test", host: "irc.test", nick: "doug", autoJoin: [AutoJoinChannel(name: "#vela")])
        let session = NetworkSession(config: config, database: nil, transportFactory: factory.makeTransport)
        session.host = host
        session.connect()
        try await waitUntil { session.buffer(named: "#vela")?.isJoined == true }
        let channel = try #require(session.buffer(named: "#vela"))
        let transport = try #require(factory.latest)
        session.setTopic("release day\nall hands", in: channel)
        session.setTopic("", in: channel)
        try await waitUntil { transport.sentLines.filter { $0.hasPrefix("TOPIC") }.count == 2 }
        #expect(transport.sentLines.filter { $0.hasPrefix("TOPIC") } == ["TOPIC #vela :release day all hands", "TOPIC #vela :"])
        withExtendedLifetime(session) {}
    }
}
