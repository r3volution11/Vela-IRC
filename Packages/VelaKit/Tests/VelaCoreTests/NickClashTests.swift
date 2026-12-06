// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing
@testable import VelaCore
import VelaFoundation
import VelaIRC
import VelaStore

/// Who in a channel lands on the same nick color, for shades
/// (`BufferModel.nickClashRank(for:palette:)`): it follows the members,
/// never who spoke or in what order, so every device agrees.
@MainActor
@Suite("Nick color clashes")
struct NickClashTests {
    private let palette = NickPaletteGeometry(distances: (0..<6).map { i in
        (0..<6).map { j in Double(min(abs(i - j), 6 - abs(i - j))) }
    })

    /// Nicks whose names land on palette color `index`, in no order.
    private func nicks(landingOn index: Int, count: Int) -> [String] {
        Array((0...).lazy.map { "user\($0)" }.filter { NickColors.index(for: $0, palette: palette) == index }.prefix(count))
    }

    private func makeChannel(names: [String]) -> (NetworkSession, BufferModel) {
        let session = NetworkSession(config: NetworkConfig(name: "Test", host: "irc.test", nick: "doug"), database: nil)
        session.host = FakeHost()
        session.nick = "doug"
        session.connectionState = .connected
        var support = ISupport()
        support.apply(["PREFIX=(ov)@+", "CHANTYPES=#", "CASEMAPPING=rfc1459"])
        session.isupport = support
        feed(session, ":doug!d@host JOIN #vela", ":irc.test 353 doug = #vela :@doug \(names.joined(separator: " "))", ":irc.test 366 doug #vela :End")
        return (session, session.buffer(named: "#vela")!)
    }

    private func feed(_ session: NetworkSession, _ lines: String...) {
        for line in lines { session.handle(.message(IRCMessage(line: line)!, batch: nil)) }
    }

    @Test func membersSharingAColorAreRankedByName() {
        let same = nicks(landingOn: 2, count: 3)
        let (session, channel) = makeChannel(names: same.reversed())
        let sorted = same.sorted()
        for (rank, nick) in sorted.enumerated() {
            #expect(channel.nickClashRank(for: nick, palette: palette) == rank, "\(nick)")
            #expect(channel.nickClashRank(for: nick.uppercased(), palette: palette) == rank)
        }
        withExtendedLifetime(session) {}
    }

    /// Speaking changes nothing: two devices with different histories agree.
    @Test func whoSpokeDoesNotCount() {
        let same = nicks(landingOn: 1, count: 2).sorted()
        let (session, channel) = makeChannel(names: same)
        let before = channel.nickClashRanks(palette: palette)
        feed(session, ":\(same[1])!u@host PRIVMSG #vela :first", ":\(same[0])!u@host PRIVMSG #vela :second")
        #expect(channel.nickClashRanks(palette: palette) == before)
        #expect(channel.nickClashRank(for: same[0], palette: palette) == 0)
    }

    @Test func aJoinOrPartMovesOnlyThoseAfterIt() {
        let same = nicks(landingOn: 3, count: 3).sorted()
        let (session, channel) = makeChannel(names: [same[1], same[2]])
        #expect(channel.nickClashRank(for: same[1], palette: palette) == 0)
        feed(session, ":\(same[0])!u@host JOIN #vela")
        #expect(channel.nickClashRank(for: same[0], palette: palette) == 0)
        #expect(channel.nickClashRank(for: same[1], palette: palette) == 1)
        #expect(channel.nickClashRank(for: same[2], palette: palette) == 2)
        feed(session, ":\(same[0])!u@host PART #vela")
        #expect(channel.nickClashRank(for: same[1], palette: palette) == 0)
    }

    /// Someone who left (their lines are still there) counts as if here.
    @Test func someoneNotHereCountsAsIfTheyWere() {
        let same = nicks(landingOn: 4, count: 2).sorted()
        let (session, channel) = makeChannel(names: [same[0]])
        #expect(channel.nickClashRank(for: same[1], palette: palette) == 1)
        withExtendedLifetime(session) {}
    }

    /// Your nick has its own color, so it pushes nobody onto a shade.
    @Test func yourNickTakesNobodysColor() {
        let index = NickColors.index(for: "doug", palette: palette)
        let other = nicks(landingOn: index, count: 1)[0]
        let (session, channel) = makeChannel(names: [other])
        #expect(channel.nickClashRank(for: other, palette: palette) == 0)
        withExtendedLifetime(session) {}
    }

    @Test func onlyChannelsHaveClashes() {
        let (session, _) = makeChannel(names: [])
        let query = session.ensureBuffer(name: "alice", kind: .query, persist: false)
        #expect(query.nickClashRank(for: "alice", palette: palette) == 0)
        #expect(session.serverBuffer.nickClashRank(for: "alice", palette: palette) == 0)
    }
}
