// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing
@testable import VelaCore
import VelaIRC
import VelaStore
import VelaTestKit

/// The custom layout's `{mode}` shows the status a sender had when their
/// line came (`ChatLine.senderStatus`), as irssi, WeeChat and HexChat do.
/// It's recorded for what's said live in a channel whose members are
/// known, and kept through mode changes, leaving and saved history. The
/// rest (history a bouncer brings, private conversations, lines from
/// before NAMES) records nothing, and shows the status now.
@MainActor
@Suite("A sender's status as their line came")
struct SenderStatusTests {
    /// When you join #vela, as the server stamps it: an hour after the
    /// test starts, so no line around it is taken for playback (stamped
    /// more than 5 seconds before Vela connected). A minute wasn't enough:
    /// on CI's iOS Simulator the whole run once stopped for longer than
    /// that before Vela connected (#238).
    private let joinedAt = Date().addingTimeInterval(3600)

    private func at(_ seconds: Double) -> String { IRCTime.format(joinedAt.addingTimeInterval(seconds)) }

    /// Connects to a scripted server and joins #vela, where you're the
    /// owner, kenji an operator, ada voiced and theo nobody. With `echoes`
    /// it echoes what you say (`echo-message`); with `history` it has
    /// `chathistory`, and answers with a line kenji said after you joined.
    private func connected(
        echoes: Bool = true, history: Bool = false, database: VelaDatabase? = nil
    ) async throws -> (NetworkSession, MockTransport, FakeHost) {
        let caps = "server-time message-tags batch" + (echoes ? " echo-message" : "") + (history ? " draft/chathistory" : "")
        let joined = at(0), fetched = at(5), echoed = at(100)
        let factory = MockTransportFactory { transport, _ in
            transport.setResponder { line in
                if line.hasPrefix("CAP LS") { return [":irc.test CAP * LS :\(caps)"] }
                if line.hasPrefix("CAP REQ :") { return [":irc.test CAP * ACK :\(line.dropFirst("CAP REQ :".count))"] }
                if line == "CAP END" {
                    return [
                        ":irc.test 001 doug :Welcome",
                        ":irc.test 005 doug PREFIX=(qov)~@+ CHANTYPES=# CASEMAPPING=rfc1459 CHATHISTORY=50 :are supported",
                    ]
                }
                if line.hasPrefix("JOIN ") {
                    return [
                        "@time=\(joined) :doug!d@host JOIN #vela",
                        ":irc.test 353 doug = #vela :~doug @kenji +ada theo",
                        ":irc.test 366 doug #vela :End",
                    ]
                }
                if line.hasPrefix("CHATHISTORY ") {
                    return [
                        ":irc.test BATCH +h1 chathistory #vela",
                        "@batch=h1;time=\(fetched);msgid=h1 :kenji!k@host PRIVMSG #vela :from the bouncer",
                        ":irc.test BATCH -h1",
                    ]
                }
                if echoes, line.hasPrefix("PRIVMSG ") {
                    return ["@time=\(echoed);msgid=\(UUID().uuidString) :doug!d@host \(line)"]
                }
                return []
            }
        }
        let host = FakeHost()
        host.factory = factory
        var config = NetworkConfig(name: "Test", host: "irc.test", nick: "doug")
        config.autoJoin = [AutoJoinChannel(name: "#vela")]
        let session = NetworkSession(config: config, database: database, transportFactory: factory.makeTransport)
        session.host = host
        session.connect()
        try await waitUntil { factory.latest != nil }
        let transport = try #require(factory.latest)
        try await waitUntil { session.buffer(named: "#vela")?.hasMemberList == true }
        return (session, transport, host)
    }

    private func line(_ text: String, in buffer: BufferModel) -> ChatLine? {
        buffer.lines.last { $0.text == text }
    }

    /// `text`'s line in `buffer`, once it's there.
    private func arrived(_ text: String, in buffer: BufferModel) async throws -> ChatLine {
        try await waitUntil { line(text, in: buffer) != nil }
        return try #require(line(text, in: buffer))
    }

    // MARK: Recorded

    @Test func eachLineKeepsTheStatusItCameWith() async throws {
        let (session, transport, host) = try await connected()
        defer { withExtendedLifetime(host) { session.shutdown() } }
        let vela = try #require(session.buffer(named: "#vela"))

        transport.receive(lines: [
            "@time=\(at(10)) :kenji!k@host PRIVMSG #vela :from an operator",
            "@time=\(at(11)) :ada!a@host PRIVMSG #vela :\u{1}ACTION waves\u{1}",
            "@time=\(at(12)) :theo!t@host NOTICE #vela :from nobody",
            // Looked up by case-folded nick.
            "@time=\(at(13)) :KENJI!k@host PRIVMSG #vela :in capitals",
            // Someone who isn't in the channel has no status in it.
            "@time=\(at(14)) :stranger!s@host PRIVMSG #vela :from outside",
        ])
        _ = try await arrived("from outside", in: vela)
        func statuses() -> [String?] {
            ["from an operator", "waves", "from nobody", "in capitals", "from outside"].map { line($0, in: vela)?.senderStatus }
        }
        #expect(statuses() == ["@", "+", "", "@", ""])

        // Their statuses change, and they leave: each line keeps its own.
        transport.receive(lines: [
            "@time=\(at(20)) :doug!d@host MODE #vela -o+v kenji theo",
            "@time=\(at(21)) :ada!a@host PART #vela :bye",
            "@time=\(at(22)) :kenji!k@host QUIT :gone",
            "@time=\(at(23)) :theo!t@host PRIVMSG #vela :voiced now",
        ])
        let voiced = try await arrived("voiced now", in: vela)
        #expect(vela.member(named: "kenji") == nil && vela.member(named: "ada") == nil)
        #expect(statuses() == ["@", "+", "", "@", ""])
        #expect(voiced.senderStatus == "+")
        // Only what people say records one.
        #expect(vela.lines.filter { !$0.kind.isConversation }.allSatisfy { $0.senderStatus == nil })
        #expect(vela.lines.contains { $0.kind == .mode } && vela.lines.contains { $0.kind == .quit })
    }

    /// Sent, or echoed back by the server (`echo-message`).
    @Test(arguments: [true, false])
    func yourOwnLinesRecordYourStatus(echoed: Bool) async throws {
        let (session, transport, host) = try await connected(echoes: echoed)
        defer { withExtendedLifetime(host) { session.shutdown() } }
        let vela = try #require(session.buffer(named: "#vela"))

        session.submit("hello all", in: vela)
        session.submit("/me waves", in: vela)
        let said = try await arrived("hello all", in: vela)
        let action = try await arrived("waves", in: vela)
        #expect(said.isSelf && action.isSelf)
        #expect(said.senderStatus == "~")
        #expect(action.senderStatus == "~")
        #expect((said.msgid != nil) == echoed, "echoed lines come with the server's msgid")

        // Without a status, there's none to record.
        transport.receive(":irc.test MODE #vela -q doug")
        try await waitUntil { vela.member(named: "doug")?.prefixes == "" }
        session.submit("not the owner now", in: vela)
        #expect(try await arrived("not the owner now", in: vela).senderStatus == "")
        #expect(line("hello all", in: vela)?.senderStatus == "~")
    }

    @Test func privateConversationsRecordNothing() async throws {
        let (session, transport, host) = try await connected()
        defer { withExtendedLifetime(host) { session.shutdown() } }

        transport.receive("@time=\(at(10)) :kenji!k@host PRIVMSG doug :psst")
        try await waitUntil { session.buffer(named: "kenji")?.lines.isEmpty == false }
        let query = try #require(session.buffer(named: "kenji"))
        #expect(try await arrived("psst", in: query).senderStatus == nil, "an operator in #vela, but not here")
        session.submit("hi kenji", in: query)
        #expect(try await arrived("hi kenji", in: query).senderStatus == nil)
    }

    // MARK: Not recorded

    /// What a bouncer brings: a `chathistory` batch, ZNC's playback
    /// stamped before Vela connected, and a channel it replays as you
    /// attach it again, stamped before you joined. They show the status
    /// now.
    @Test func historyAndPlaybackRecordNothing() async throws {
        let (session, transport, host) = try await connected(history: true)
        defer { withExtendedLifetime(host) { session.shutdown() } }
        let vela = try #require(session.buffer(named: "#vela"))

        // Stamped after you joined: only the batch makes it history.
        let fetched = try await arrived("from the bouncer", in: vela)
        #expect(fetched.isHistory)
        #expect(fetched.senderStatus == nil)

        transport.receive(lines: [
            "@time=\(IRCTime.format(Date().addingTimeInterval(-3600))) :kenji!k@host PRIVMSG #vela :played back",
            "@time=\(at(-30)) :kenji!k@host PRIVMSG #vela :said before you joined",
            "@time=\(at(30)) :kenji!k@host PRIVMSG #vela :said live",
        ])
        let live = try await arrived("said live", in: vela)
        let playedBack = try #require(line("played back", in: vela))
        #expect(playedBack.isHistory && playedBack.senderStatus == nil)
        #expect(line("said before you joined", in: vela)?.senderStatus == nil)
        #expect(live.senderStatus == "@")
    }

    /// Joining, a channel's members come in the NAMES reply: what's said
    /// before it, or after you've left and joined again, records nothing.
    @Test func linesBeforeTheMembersAreKnownRecordNothing() async throws {
        let (session, transport, host) = try await connected()
        defer { withExtendedLifetime(host) { session.shutdown() } }

        transport.receive(lines: [
            "@time=\(at(40)) :doug!d@host JOIN #swift",
            "@time=\(at(41)) :jorge!j@host PRIVMSG #swift :before names",
            ":irc.test 353 doug = #swift :doug @jorge",
            ":irc.test 366 doug #swift :End",
            "@time=\(at(42)) :jorge!j@host PRIVMSG #swift :after names",
        ])
        try await waitUntil { session.buffer(named: "#swift")?.lines.contains { $0.text == "after names" } == true }
        let swift = try #require(session.buffer(named: "#swift"))
        #expect(line("before names", in: swift)?.senderStatus == nil)
        #expect(line("after names", in: swift)?.senderStatus == "@")

        transport.receive(lines: [
            "@time=\(at(50)) :doug!d@host PART #swift",
            "@time=\(at(51)) :doug!d@host JOIN #swift",
            "@time=\(at(52)) :jorge!j@host PRIVMSG #swift :back, before names",
        ])
        #expect(try await arrived("back, before names", in: swift).senderStatus == nil)
        #expect(line("after names", in: swift)?.senderStatus == "@")
    }

    // MARK: Saved history

    /// Saved in the line's tags under Vela's own key, so the database needs
    /// no new column (and so no migration, which would lock 2.5 out of
    /// it), and loaded back with the line.
    @Test func theStatusIsSavedAndLoadsBack() async throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: "VelaSenderStatus-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appending(path: "vela.sqlite")
        let database = try VelaDatabase(url: url)

        let config: NetworkConfig
        do {
            let (session, transport, host) = try await connected(database: database)
            defer { withExtendedLifetime(host) { session.shutdown() } }
            config = session.config
            transport.receive(lines: [
                "@time=\(at(10));msgid=m1;+draft/reply=m0 :kenji!k@host PRIVMSG #vela :from an operator",
                "@time=\(at(11));msgid=m2 :theo!t@host PRIVMSG #vela :from nobody",
            ])
            let vela = try #require(session.buffer(named: "#vela"))
            #expect(try await arrived("from nobody", in: vela).senderStatus == "")
            #expect(line("from an operator", in: vela)?.tags == ["+draft/reply": "m0"], "the key isn't among a line's tags in memory")
            await session.flushPendingRecordsNow()
        }
        let key = BufferKey(networkID: config.id, foldedName: "#vela")
        // A line saved by Vela before 2.6, without one.
        try await database.append([MessageRecord(
            networkID: config.id, bufferName: "#vela", time: joinedAt.addingTimeInterval(12), kind: "message", nick: "kenji", text: "saved by 2.5"
        )])
        let saved = try await database.latestMessages(in: key, limit: 10)
        #expect(saved.first { $0.text == "from an operator" }?.tags == ["+draft/reply": "m0", "vela/status": "@"])
        #expect(saved.first { $0.text == "from nobody" }?.tags == ["vela/status": ""])
        #expect(saved.first { $0.kind == "join" }?.tags == [:])

        let relaunched = NetworkSession(config: config, database: try VelaDatabase(url: url))
        let host = FakeHost()
        relaunched.host = host
        defer { withExtendedLifetime(host) { relaunched.shutdown() } }
        await relaunched.restoreBuffers()
        let vela = try #require(relaunched.buffer(named: "#vela"))
        let operatorLine = try await arrived("from an operator", in: vela)
        #expect(operatorLine.isHistory)
        #expect(operatorLine.senderStatus == "@")
        #expect(operatorLine.tags == ["+draft/reply": "m0"])
        #expect(try await arrived("from nobody", in: vela).senderStatus == "")
        #expect(try await arrived("saved by 2.5", in: vela).senderStatus == nil)
        #expect(vela.lines.first { $0.kind == .join }?.senderStatus == nil)
    }
}
