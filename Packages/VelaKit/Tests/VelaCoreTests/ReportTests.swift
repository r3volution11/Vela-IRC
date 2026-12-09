// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing
@testable import VelaCore
import VelaIRC
import VelaStore

// Report: what the email says, who Report finds to send it to (the
// channel's operators, the network's staff from its ADMIN replies and
// MOTD, its website and help channel), and asking ADMIN only when Report
// opens.

private let base = Date(timeIntervalSince1970: 1_800_000_000)

@MainActor
private func makeSession(isupport: [String] = ["PREFIX=(qaohv)~&@%+", "CHANTYPES=#&", "CASEMAPPING=rfc1459"]) -> NetworkSession {
    let session = NetworkSession(config: NetworkConfig(name: "Libera.Chat", host: "irc.libera.chat", nick: "doug"), database: nil)
    session.nick = "doug"
    session.connectionState = .connected
    var support = ISupport()
    support.apply(isupport)
    session.isupport = support
    return session
}

@MainActor
private func feed(_ session: NetworkSession, _ lines: String...) {
    for line in lines { session.handle(.message(IRCMessage(line: line)!, batch: nil)) }
}

@MainActor
@Suite("Report: the email")
struct ReportEmailTests {
    @Test func aMessagesReportSaysWhoWhatWhereAndWhen() throws {
        let session = makeSession()
        feed(session, ":doug!d@host JOIN #vela")
        feed(session, "@time=2027-01-15T08:00:00.000Z;account=wren :wren!~wren@user/wren PRIVMSG #vela :\u{02}buy\u{02} my scam")
        let vela = try #require(session.buffer(named: "#vela"))
        let line = try #require(vela.lines.last)
        let report = session.report(line, in: vela, now: base)
        #expect(report.subject == "Report: message from wren in #vela on Libera.Chat")
        let body = report.body
        #expect(body.hasPrefix(MessageReport.reasonPrompt + "\n"))
        #expect(body.contains("Nick: wren\n"))
        #expect(body.contains("User@host: ~wren@user/wren\n"))
        #expect(body.contains("Account: wren\n"))
        #expect(body.contains("Channel: #vela\n"))
        #expect(body.contains("Network: Libera.Chat\n"))
        #expect(body.contains("Server: irc.libera.chat\n"))
        #expect(body.contains("Time (UTC): 2027-01-15 08:00:00 UTC\n"))
        #expect(body.contains("Reported (UTC): \(MessageReport.utc(base))\n"))
        // Formatting stripped.
        #expect(body.contains("[2027-01-15 08:00:00 UTC] <wren> buy my scam\n"))
        #expect(report.line?.id == line.id)
    }

    @Test func aPersonsReportQuotesTheirLatestFewLinesHere() throws {
        let session = makeSession()
        feed(session, ":doug!d@host JOIN #vela")
        for index in 1...8 {
            feed(session, ":wren!w@host PRIVMSG #vela :line \(index)")
            feed(session, ":ada!a@host PRIVMSG #vela :not wren \(index)")
        }
        feed(session, ":WREN!w@host PRIVMSG #vela :\u{01}ACTION waves\u{01}")
        let vela = try #require(session.buffer(named: "#vela"))
        let report = session.report(nick: "wren", in: vela, now: base)
        #expect(report.kind == .person)
        #expect(report.subject == "Report: wren on Libera.Chat")
        #expect(report.lines.map(\.text) == ["line 5", "line 6", "line 7", "line 8", "waves"])
        #expect(report.lines.last?.isAction == true)
        #expect(report.body.contains("Their latest messages in this conversation:"))
        #expect(report.body.contains("* wren waves"))
        #expect(report.userHost == "w@host")
        #expect(report.line == nil)
    }

    @Test func aPrivateConversationIsSaidToBeOne() throws {
        let session = makeSession()
        feed(session, ":wren!w@host PRIVMSG doug :hey")
        let query = try #require(session.buffer(named: "wren"))
        let report = session.report(try #require(query.lines.last), in: query, now: base)
        #expect(report.subject == "Report: message from wren on Libera.Chat")
        #expect(report.body.contains("Conversation: private, with wren\n"))
    }

    @Test func theMailtoLinkCarriesTheAddressSubjectAndBody() throws {
        let report = MessageReport(
            kind: .message, nick: "wren", conversation: "#vela", isChannel: true,
            networkName: "Libera.Chat", serverHost: "irc.libera.chat",
            lines: [MessageReport.Line(time: base, text: "a & b = c?")], reportedAt: base
        )
        let url = try #require(report.mailtoURL(to: "staff+abuse@libera.chat"))
        #expect(url.scheme == "mailto")
        let text = url.absoluteString
        #expect(text.hasPrefix("mailto:staff+abuse@libera.chat?subject=Report%3A%20message%20from%20wren"))
        #expect(text.contains("&body="))
        #expect(text.contains("%0D%0A"), "line breaks are CRLF")
        #expect(text.contains("a%20%26%20b%20%3D%20c%3F"))
        #expect(!text.contains("\n"))
        #expect(report.copyText(to: "staff@libera.chat").hasPrefix("To: staff@libera.chat\nSubject: Report: message from wren in #vela on Libera.Chat\n\n"))
        #expect(MessageReport.velaSupportAddress == "support@velairc.app")
    }
}

@Suite("Report: finding the staff")
struct NetworkContactsTests {
    @Test func adminRepliesComeFirst() {
        let contacts = NetworkContacts.parse(
            admin: ["Administrative info about irc.example.net", "Example IRC Network", "Run by volunteers", "admin@example.net"],
            motd: ["Welcome! Questions? help@example.net", "Report abuse to abuse@example.net"]
        )
        #expect(contacts.emails.map(\.address) == ["admin@example.net", "abuse@example.net", "help@example.net"])
    }

    @Test func linesAboutAbuseOrStaffRankHigher() {
        let motd = [
            "- Welcome to SomeNet, the friendly network",
            "- Sponsored by hosting@sponsor.example",
            "- Website: https://www.somenet.org/",
            "- Rules: https://www.somenet.org/rules",
            "- Need help? Join #help or #SomeNet-Support.",
            "- To report abuse, email abuse [at] somenet [dot] org",
            "- Staff contact: staff@somenet.org (no-reply@somenet.org won't answer)",
            "- logo: banner@2x.png",
        ]
        let contacts = NetworkContacts.parse(admin: [], motd: motd)
        #expect(contacts.emails.map(\.address) == ["abuse@somenet.org", "staff@somenet.org", "hosting@sponsor.example"])
        #expect(contacts.websites.first?.absoluteString == "https://www.somenet.org/")
        #expect(contacts.websites.count == 2)
        #expect(contacts.helpChannels == ["#help", "#SomeNet-Support"])
    }

    @Test func helpChannelsOnlyNextToHelpOrSupport() {
        let contacts = NetworkContacts.parse(admin: [], motd: [
            "Popular channels: #linux #python",
            "For support, try \"#ops\", or (#help).",
            "Join #help!",
        ])
        #expect(contacts.helpChannels == ["#ops", "#help"])
    }

    @Test func formattingAndDuplicatesDontMatter() {
        let contacts = NetworkContacts.parse(
            admin: ["\u{02}Staff@Example.org\u{02}"],
            motd: ["contact staff@example.org", "\u{03}04https://example.org\u{03}"]
        )
        #expect(contacts.emails.map(\.address) == ["staff@example.org"])
        #expect(contacts.websites.map(\.absoluteString) == ["https://example.org"])
    }

    @Test func aQuietServerGivesNothing() {
        let contacts = NetworkContacts.parse(admin: ["Administrative info about irc.test", "irc.test", "Unknown"], motd: ["Welcome", "Have fun"])
        #expect(contacts.isEmpty)
    }

    @Test func aBigRealLookingMOTD() {
        let motd = [
            "- irc.libera.chat Message of the Day -",
            "- Welcome to Libera Chat, the IRC network for",
            "- free & open-source software and peer directed projects.",
            "- ",
            "- Use of Libera Chat is governed by our network policies.",
            "- ",
            "- To reduce network abuses we perform open proxy checks",
            "- on hosts at connection time.",
            "- ",
            "- Please visit us in #libera for questions and support.",
            "- ",
            "- Website and documentation:  https://libera.chat",
            "- Webchat:                    https://web.libera.chat",
            "- Network policies:           https://libera.chat/policies",
            "- Email:                      support@libera.chat",
        ]
        let contacts = NetworkContacts.parse(admin: [], motd: motd)
        #expect(contacts.emails.map(\.address) == ["support@libera.chat"])
        #expect(contacts.helpChannels == ["#libera"])
        #expect(contacts.websites.first?.absoluteString == "https://libera.chat")
    }
}

@MainActor
@Suite("Report: who to reach")
struct ReportContactsTests {
    @Test func theChannelsOperatorsHighestFirstAndNotYou() throws {
        let session = makeSession()
        feed(
            session,
            ":doug!d@host JOIN #vela",
            ":irc.test 353 doug = #vela :@doug ~founder +voiced %half @zed &admin @amy plain",
            ":irc.test 366 doug #vela :End"
        )
        let vela = try #require(session.buffer(named: "#vela"))
        #expect(session.channelOperators(in: vela) == ["founder", "admin", "amy", "zed"])
        feed(session, ":wren!w@host PRIVMSG doug :hi")
        #expect(session.channelOperators(in: try #require(session.buffer(named: "wren"))).isEmpty)
    }

    @Test func aNetworkVelaOffersHasItsWebsiteAndHelpChannel() throws {
        let app = AppModel.demo(networks: false)
        let session = makeSession()
        feed(session, ":doug!d@host JOIN #vela")
        let contacts = app.reportContacts(for: session, in: try #require(session.buffer(named: "#vela")))
        #expect(contacts.website?.absoluteString == "https://libera.chat")
        #expect(contacts.helpChannel == "#libera")
        #expect(contacts.emails.isEmpty)
    }

    @Test func otherwiseWhatTheServerSays() throws {
        let app = AppModel.demo(networks: false)
        let session = NetworkSession(config: NetworkConfig(name: "SmallNet", host: "irc.small.example", nick: "doug"), database: nil)
        session.nick = "doug"
        session.connectionState = .connected
        feed(
            session,
            ":irc.small.example 375 doug :- irc.small.example Message of the day -",
            ":irc.small.example 372 doug :- Questions? #help. Abuse: opers@small.example",
            ":irc.small.example 372 doug :- https://small.org",
            ":irc.small.example 376 doug :End of /MOTD command."
        )
        #expect(session.motdLines.count == 3)
        let contacts = app.reportContacts(for: session, in: session.serverBuffer)
        #expect(contacts.emails == ["opers@small.example"])
        #expect(contacts.helpChannel == "#help")
        #expect(contacts.website?.absoluteString == "https://small.org")
        #expect(contacts.operators.isEmpty)
    }

    @Test func nothingFoundIsEmpty() {
        let app = AppModel.demo(networks: false)
        let session = NetworkSession(config: NetworkConfig(name: "Quiet", host: "irc.quiet.example", nick: "doug"), database: nil)
        #expect(app.reportContacts(for: session, in: session.serverBuffer).isEmpty)
    }

    @Test func theUserMenuOffersReportForOthersOnly() {
        let other = UserMenu.build(UserMenuContext(
            targets: [UserMenuTarget(nick: "wren")],
            privileges: ChannelPrivileges(ranks: ["o", "v"], ownModes: []),
            isConnected: false,
            isChannel: true
        ))
        #expect(other.item(.report)?.title == "Report wren…")
        #expect(other.item(.report)?.isEnabled == true, "even offline: it sends nothing")
        #expect(other.item(.ignore) != nil)
        let me = UserMenu.build(UserMenuContext(
            targets: [UserMenuTarget(nick: "doug", isSelf: true)],
            privileges: ChannelPrivileges(ranks: ["o", "v"], ownModes: []),
            isConnected: true,
            isChannel: true
        ))
        #expect(me.item(.report) == nil)
        #expect(UserAction.report.isHandledByApp)
    }
}

@MainActor
@Suite("Report: asking the server", .serialized)
struct AdminInfoTests {
    /// Connects to a scripted server that answers ADMIN with `admin`.
    private func connect(admin: [String]) async throws -> (NetworkSession, MockTransport) {
        let factory = MockTransportFactory { transport, _ in
            transport.setResponder { line in
                if line.hasPrefix("CAP LS") { return [":irc.test CAP * LS :server-time"] }
                if line.hasPrefix("CAP REQ") { return [":irc.test CAP * ACK :server-time"] }
                if line == "CAP END" {
                    return [
                        ":irc.test 001 doug :Welcome",
                        ":irc.test 005 doug CHANTYPES=# :are supported",
                        ":irc.test 375 doug :- irc.test Message of the Day -",
                        ":irc.test 372 doug :- For help, join #help",
                        ":irc.test 376 doug :End of /MOTD command.",
                    ]
                }
                if line == "ADMIN" { return admin }
                return []
            }
        }
        let host = FakeHost()
        host.factory = factory
        let session = NetworkSession(config: NetworkConfig(name: "Test", host: "irc.test", nick: "doug"), database: nil, transportFactory: factory.makeTransport)
        session.host = host
        session.connect()
        try await waitUntil { session.isConnected && !session.motdLines.isEmpty }
        return (session, try #require(factory.latest))
    }

    @Test func adminIsAskedOnlyWhenReportOpensAndOnce() async throws {
        let (session, transport) = try await connect(admin: [
            ":irc.test 256 doug irc.test :Administrative info",
            ":irc.test 257 doug :Test Network",
            ":irc.test 258 doug :Somewhere",
            ":irc.test 259 doug :staff@test.example",
        ])
        // Never on connect.
        #expect(!transport.sentLines.contains("ADMIN"))
        #expect(session.adminInfoState == .notAsked)
        await session.askForAdminInfo()
        #expect(session.adminInfoState == .answered)
        #expect(session.adminInfo == ["Administrative info", "Test Network", "Somewhere", "staff@test.example"])
        // Not shown in the server console.
        #expect(!session.serverBuffer.lines.contains { $0.text.contains("staff@test.example") })
        // Asked once a session.
        await session.askForAdminInfo()
        #expect(transport.sentLines.filter { $0 == "ADMIN" }.count == 1)
        let contacts = NetworkContacts.parse(admin: session.adminInfo, motd: session.motdLines)
        #expect(contacts.emails.first?.address == "staff@test.example")
        #expect(contacts.helpChannels == ["#help"])
        session.disconnect(reason: nil)
    }

    @Test func noAnswerGivesUpAfterAWhile() async throws {
        let (session, transport) = try await connect(admin: [])
        let start = ContinuousClock.now
        await session.askForAdminInfo(timeout: .milliseconds(300))
        #expect(ContinuousClock.now - start < .seconds(5))
        #expect(session.adminInfoState == .answered)
        #expect(session.adminInfo.isEmpty)
        #expect(transport.sentLines.contains("ADMIN"))
        session.disconnect(reason: nil)
    }

    @Test func anUnknownCommandEndsTheWait() async throws {
        let (session, _) = try await connect(admin: [":irc.test 421 doug ADMIN :Unknown command"])
        await session.askForAdminInfo(timeout: .seconds(30))
        #expect(session.adminInfoState == .answered)
        #expect(!session.serverBuffer.lines.contains { $0.text.contains("Unknown command") })
        session.disconnect(reason: nil)
    }

    @Test func offlineNothingIsAsked() async {
        let session = NetworkSession(config: NetworkConfig(name: "Test", host: "irc.test", nick: "doug"), database: nil)
        await session.askForAdminInfo()
        #expect(session.adminInfoState == .notAsked)
    }
}
