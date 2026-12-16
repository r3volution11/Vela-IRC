// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing
@testable import VelaCore
import VelaIRC
import VelaStore

/// The networks Vela knows: one table for the network editor's presets,
/// Quick Connect and Report.
@Suite("Known networks")
struct KnownNetworksTests {
    @Test func theOfferedNetworksInOrder() {
        #expect(KnownNetworks.offered.map(\.name) == ["Libera.Chat", "OFTC", "Ergo Testnet", "Rizon", "EFnet", "hackint"])
        #expect(KnownNetworks.offered.map(\.host) == ["irc.libera.chat", "irc.oftc.net", "testnet.ergo.chat", "irc.rizon.net", "irc.efnet.org", "irc.hackint.org"])
        #expect(!KnownNetworks.offered.contains { $0.name == "Ergo" }, "the main Ergo network is known to Report, not offered")
    }

    @Test func everyEntryIsWellFormed() {
        for network in KnownNetworks.all {
            #expect(network.port == 6697 && network.tls, "\(network.name): TLS on 6697, as each site says")
            #expect(network.website.scheme == "https", "\(network.name)")
            #expect(network.host == network.host.lowercased())
            #expect(network.host == network.domain || network.host.hasSuffix("." + network.domain), "\(network.name)'s host is under its domain")
            if let help = network.helpChannel { #expect(help.hasPrefix("#"), "\(network.name)") }
            // Either how to register, or that it can't be done.
            #expect((network.registration == nil) != (network.noRegistration == nil), "\(network.name)")
            if let registration = network.registration {
                #expect(registration.guide?.scheme == "https", "\(network.name)")
                #expect(registration.command?.hasPrefix("/msg NickServ REGISTER") == true, "\(network.name)")
            }
        }
        #expect(Set(KnownNetworks.all.map(\.host)).count == KnownNetworks.all.count)
    }

    @Test func networksAreFoundByAddress() {
        #expect(KnownNetworks.network(forHosts: ["irc.libera.chat"])?.name == "Libera.Chat")
        #expect(KnownNetworks.network(forHosts: ["IRC.EU.Libera.Chat"])?.name == "Libera.Chat", "a regional address")
        #expect(KnownNetworks.network(forHosts: ["bouncer.example", "tantalum.libera.chat"])?.name == "Libera.Chat", "the server's own name")
        #expect(KnownNetworks.network(forHosts: ["libera.chat."])?.name == "Libera.Chat")
        // The most specific domain wins.
        #expect(KnownNetworks.network(forHosts: ["testnet.ergo.chat"])?.name == "Ergo Testnet")
        #expect(KnownNetworks.network(forHosts: ["irc.ergo.chat"])?.name == "Ergo")
        // Not a lookalike.
        #expect(KnownNetworks.network(forHosts: ["notlibera.chat"]) == nil)
        #expect(KnownNetworks.network(forHosts: ["libera.chat.example"]) == nil)
        #expect(KnownNetworks.network(forHosts: ["irc.small.example", ""]) == nil)
    }

    @Test func networksAreFoundByNameToo() {
        #expect(KnownNetworks.network(matching: DiscoveryNetwork(name: "Libera Chat", host: "bouncer.example"))?.host == "irc.libera.chat")
        #expect(KnownNetworks.network(matching: DiscoveryNetwork(name: "Whatever", host: "irc.oftc.net"))?.name == "OFTC")
        #expect(KnownNetworks.network(matching: DiscoveryNetwork(name: "EFNet", host: "irc.choopa.net"))?.name == "EFnet", "as its server names it")
        #expect(KnownNetworks.network(matching: DiscoveryNetwork(name: "SmallNet", host: "irc.small.example")) == nil)
    }

    @MainActor
    @Test func reportUsesTheTableForANetworkVelaKnows() throws {
        let app = AppModel.demo(networks: false)
        let session = NetworkSession(config: NetworkConfig(name: "Rizon", host: "irc.rizon.net", nick: "doug"), database: nil)
        let contacts = app.reportContacts(for: session, in: session.serverBuffer)
        #expect(contacts.website?.absoluteString == "https://rizon.net")
        #expect(contacts.helpChannel == "#help")
    }

    /// EFnet's certificates are self-signed: accepted for it (Doug C. Hardester's
    /// choice), and for no other network.
    @Test func onlyEFnetsCertificatesAreAcceptedUnverified() {
        #expect(KnownNetworks.all.filter(\.allowsInvalidCertificates).map(\.name) == ["EFnet"])
        let efnet = KnownNetworks.network(forHosts: ["irc.efnet.org"])
        #expect(efnet?.allowsInvalidCertificates == true)
        #expect(efnet?.tls == true)
    }
}

/// What every network refuses as a nickname.
@Suite("Nicknames")
struct NicknameTests {
    @Test(arguments: ["doug", "dougH", "r3volution11", "vela-user", "[away]", "a_b|c^d`e{f}g\\h"])
    func fine(_ nick: String) {
        #expect(Nickname.problem(nick) == nil, "\(nick)")
        #expect(Nickname.problem(" \(nick) ") == nil, "trimmed")
    }

    @Test func refused() {
        #expect(Nickname.problem("") == "Choose a nickname.")
        #expect(Nickname.problem("   ") == "Choose a nickname.")
        for nick in ["two words", "a,b", "star*", "what?", "hey!", "me@home"] {
            #expect(Nickname.problem(nick) == "Nicknames can't contain spaces or , * ? ! @", "\(nick)")
        }
        for nick in ["9lives", "-dash", "#chan", "&amp", ":colon", "$money"] {
            #expect(Nickname.problem(nick) == "Nicknames can't start with a digit or - # & : $", "\(nick)")
        }
    }
}

/// The numerics Quick Connect reads: why a JOIN was turned away, and the
/// nickname turned down while connecting.
@MainActor
@Suite("Join outcomes")
struct JoinOutcomeTests {
    private func session(connected: Bool = true) -> NetworkSession {
        let session = NetworkSession(config: NetworkConfig(name: "Test", host: "irc.test", nick: "doug"), database: nil)
        session.nick = "doug"
        session.connectionState = connected ? .connected : .registering
        return session
    }

    private func feed(_ session: NetworkSession, _ line: String) {
        session.handle(.message(IRCMessage(line: line)!, batch: nil))
    }

    @Test func refusalsAreNotedByChannel() {
        let session = session()
        feed(session, ":irc.test 477 doug #Secret :Cannot join channel (+r) - you need to be logged into your NickServ account")
        feed(session, ":irc.test 474 doug #banned :Cannot join channel (+b)")
        feed(session, ":irc.test 473 doug #invite :Cannot join channel (+i)")
        feed(session, ":irc.test 475 doug #keyed :Cannot join channel (+k)")
        feed(session, ":irc.test 471 doug #full :Cannot join channel (+l)")
        feed(session, ":irc.test 403 doug #nope :No such channel")
        feed(session, ":irc.test 470 doug #linux ##linux-overflow :Forwarding to another channel")
        #expect(session.joinRefusals["#secret"] == .needsRegisteredNick(reason: "Cannot join channel (+r) - you need to be logged into your NickServ account"))
        #expect(session.joinRefusals["#banned"] == .banned(reason: "Cannot join channel (+b)"))
        #expect(session.joinRefusals["#invite"] == .inviteOnly(reason: "Cannot join channel (+i)"))
        #expect(session.joinRefusals["#keyed"] == .needsKey(reason: "Cannot join channel (+k)"))
        #expect(session.joinRefusals["#full"] == .full(reason: "Cannot join channel (+l)"))
        #expect(session.joinRefusals["#nope"] == .other(code: "403", reason: "No such channel"))
        #expect(session.joinRefusals["#linux"] == .forwarded(to: "##linux-overflow"))
        // Still shown in the conversation, as before.
        #expect(session.serverBuffer.lines.contains { $0.text.contains("Cannot join channel (+b)") }
                || session.allBuffers.contains { $0.lines.contains { $0.text.contains("Cannot join channel (+b)") } })
        session.forgetJoinRefusal("#SECRET")
        #expect(session.joinRefusals["#secret"] == nil)
        // A 477 about something else (ERR_NOCHANMODES on old servers) names
        // no channel of ours: ignored if it isn't a channel.
        feed(session, ":irc.test 477 doug someone :Whatever")
        #expect(session.joinRefusals["someone"] == nil)
    }

    @Test func aNickTurnedDownWhileConnecting() {
        let session = session(connected: false)
        // A 433 alone isn't a refusal yet: the client tries the backups.
        feed(session, ":irc.test 433 * doug :Nickname is already in use")
        #expect(session.registrationNickRefusal == nil)
        // With every one taken, the client asks; Quick Connect names yours.
        session.handle(.nickNeeded(IRCNickRequest(rejected: "dougie", code: "433", serverReason: "Nickname is already in use",
                                                  tried: ["doug", "dougie"], suggestion: "doug_")))
        #expect(session.registrationNickRefusal == NickRefusal(nick: "doug", code: "433", reason: "Nickname is already in use"))
        #expect(session.registrationNickRefusal?.isInUse == true)
    }

    @Test func aNickNotAllowed() {
        let session = session(connected: false)
        session.handle(.nickNeeded(IRCNickRequest(rejected: "d*ug", code: "432", serverReason: "Erroneous Nickname",
                                                  tried: ["doug", "d*ug"], suggestion: "doug_")))
        #expect(session.registrationNickRefusal?.isInUse == false)
        #expect(session.registrationNickRefusal?.nick == "d*ug")
    }

    @Test func aNickInUseOnceConnectedIsntRegistrations() {
        let session = session()
        feed(session, ":irc.test 433 doug doug :Nickname is already in use")
        #expect(session.registrationNickRefusal == nil)
        let other = self.session(connected: false)
        feed(other, ":irc.test 433 * someone :Nickname is already in use")
        #expect(other.registrationNickRefusal == nil, "not the nick Vela asked for")
    }
}
