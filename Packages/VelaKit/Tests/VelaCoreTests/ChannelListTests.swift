// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing
@testable import VelaCore
import VelaIRC
import VelaStore

/// Find Channels and Discover ask networks for their channels (LIST): the
/// replies are gathered, not shown, and answered in order.
@MainActor
@Suite("Channel lists")
struct ChannelListTests {
    private func session(elist: String? = "CMNTU") -> NetworkSession {
        let config = NetworkConfig(name: "Test", host: "irc.test", nick: "doug")
        let session = NetworkSession(config: config, database: nil)
        session.nick = "doug"
        session.connectionState = .connected
        var support = ISupport()
        support.apply(["CHANTYPES=#", "CASEMAPPING=rfc1459"] + (elist.map { ["ELIST=\($0)"] } ?? []))
        session.isupport = support
        return session
    }

    private func feed(_ session: NetworkSession, _ lines: String...) {
        for line in lines { session.handle(.message(IRCMessage(line: line)!, batch: nil)) }
    }

    /// Waits for the request to be sent, so replies have something to fill.
    private func started(_ session: NetworkSession, count: Int = 1) async {
        for _ in 0..<100 where session.channelListRequests.count < count { await Task.yield() }
    }

    @Test func gathersTheListWithoutShowingIt() async {
        let session = session()
        let before = session.serverBuffer.lines.count
        let task = Task { await session.listChannels(matching: "*swift*", minUsers: 3) }
        await started(session)
        feed(session,
             ":irc.test 321 doug Channel :Users  Name",
             ":irc.test 322 doug #swift 412 :[+nt] The Swift language",
             ":irc.test 322 doug #swiftui 96 :SwiftUI talk",
             ":irc.test 323 doug :End of /LIST")
        let result = await task.value
        #expect(result.problem == nil)
        #expect(result.channels == [
            ListedChannel(name: "#swift", users: 412, topic: "The Swift language"),
            ListedChannel(name: "#swiftui", users: 96, topic: "SwiftUI talk"),
        ])
        #expect(session.serverBuffer.lines.count == before, "nothing in the console")
        #expect(session.channelListRequests.isEmpty)
    }

    @Test func requestsAreAnsweredInOrder() async {
        let session = session()
        let first = Task { await session.listChannels(matching: "*a*") }
        await started(session)
        let second = Task { await session.listChannels(matching: "*b*") }
        await started(session, count: 2)
        feed(session,
             ":irc.test 322 doug #alpha 5 :A",
             ":irc.test 323 doug :End",
             ":irc.test 322 doug #beta 7 :B",
             ":irc.test 323 doug :End")
        #expect(await first.value.channels.map(\.name) == ["#alpha"])
        #expect(await second.value.channels.map(\.name) == ["#beta"])
    }

    @Test func aRefusalComesBackAsAProblem() async {
        let session = session()
        let task = Task { await session.listChannels() }
        await started(session)
        feed(session, ":irc.test 263 doug LIST :This command could not be completed because it has been used recently")
        let result = await task.value
        #expect(result.channels.isEmpty)
        #expect(result.problem?.contains("used recently") == true)
    }

    @Test func aSlowListStopsWaiting() async {
        let session = session()
        session.channelListTimeout = .milliseconds(30)
        let task = Task { await session.listChannels() }
        await started(session)
        feed(session, ":irc.test 322 doug #slow 3 :Still coming")
        let result = await task.value
        #expect(result.channels.map(\.name) == ["#slow"], "what had arrived")
        #expect(result.problem?.contains("too long") == true)
    }

    @Test func aDisconnectEndsTheWait() async {
        let session = session()
        let task = Task { await session.listChannels() }
        await started(session)
        session.handle(.disconnected(reason: nil))
        #expect(await task.value.problem?.contains("disconnected") == true)
    }

    @Test func aListTypedByHandStillShows() {
        let session = session()
        let before = session.serverBuffer.lines.count
        feed(session, ":irc.test 322 doug #manual 3 :Typed /list")
        #expect(session.serverBuffer.lines.count == before + 1)
    }

    @Test func whatTheServerCanFilter() {
        #expect(session(elist: "CMNTU").listsByMask)
        #expect(session(elist: "U").listsByMask == false)
        #expect(session(elist: nil).listsByUserCount == false)
        #expect(ChannelTopic.withoutModes("[+nt] Hello") == "Hello")
        #expect(ChannelTopic.withoutModes("[not modes] Hello") == "[not modes] Hello")
        #expect(ChannelTopic.withoutModes("Plain") == "Plain")
    }
}
