// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing
@testable import VelaCore
import VelaIRC
import VelaStore

/// Channel links (`https://velairc.app/join/?server=…&channel=…`): what a
/// link may give, the links Copy Link makes (never a bouncer's address,
/// never without TLS), and which of your networks a link means.
@MainActor
@Suite("Channel links")
struct JoinLinkTests {
    // MARK: Making links

    @Test func linksToShare() throws {
        let link = try #require(JoinLink(channel: "#vela", host: "irc.libera.chat"))
        #expect(link.url.absoluteString == "https://velairc.app/join/?server=irc.libera.chat&channel=%23vela")
        #expect(link.appURL().absoluteString == "vela://join?server=irc.libera.chat&channel=%23vela")
        #expect(link.appURL(scheme: "vela-dev").absoluteString == "vela-dev://join?server=irc.libera.chat&channel=%23vela")
        // Another port is in server=; 6697 never is.
        let other = try #require(JoinLink(channel: "##programming", host: "IRC.Example.ORG", port: 7000))
        #expect(other.host == "irc.example.org")
        #expect(other.url.absoluteString == "https://velairc.app/join/?server=irc.example.org:7000&channel=%23%23programming")
        // Everything but letters, digits and -._~ is encoded, in ASCII.
        let odd = try #require(JoinLink(channel: "#c++&co", host: "192.0.2.1"))
        #expect(odd.url.absoluteString == "https://velairc.app/join/?server=192.0.2.1&channel=%23c%2B%2B%26co")
        let accented = try #require(JoinLink(channel: "#café", host: "irc.example.org"))
        #expect(accented.url.absoluteString == "https://velairc.app/join/?server=irc.example.org&channel=%23caf%C3%A9")
    }

    // MARK: What a link may give

    @Test(arguments: [
        ("irc.libera.chat", "irc.libera.chat"),
        ("IRC.Libera.Chat", "irc.libera.chat"),
        ("localhost", "localhost"),
        ("irc-1.example.org", "irc-1.example.org"),
        ("192.0.2.1", "192.0.2.1"),
        ("0.0.0.0", "0.0.0.0"),
        ("1x.example", "1x.example"),
    ])
    func goodHosts(_ raw: String, _ host: String) {
        #expect(JoinLink.host(raw) == host)
    }

    @Test(arguments: [
        "",
        "irc.exam ple.org",  // a space
        "velairc.app@evil.example",  // a user, to pass one host off as another
        "evil.example/irc.libera.chat",
        "irc.libera.chat:6697",  // a port isn't part of the host
        "irc.libera.chat.",  // an empty part
        ".irc.libera.chat",
        "irc..libera.chat",
        "-irc.example.org",
        "irc-.example.org",
        "irc_1.example.org",
        "ïrc.example.org",  // not ASCII
        "[::1]", "::1", "2001:db8::1",  // IPv6
        "256.1.1.1", "1.2.3", "1.2.3.4.5", "01.2.3.4", "irc.123",
        "irc.example.org%00",
    ])
    func badHosts(_ raw: String) {
        #expect(JoinLink.host(raw) == nil, "\(raw)")
    }

    @Test func longHosts() {
        let label = String(repeating: "a", count: 63)
        #expect(JoinLink.host("\(label).example") != nil)
        #expect(JoinLink.host("a\(label).example") == nil, "a part over 63")
        let long = Array(repeating: String(repeating: "a", count: 49), count: 5).joined(separator: ".")  // 249
        #expect(JoinLink.host(long + ".org") != nil, "253 is the most")
        #expect(JoinLink.host(long + ".orgs") == nil)
    }

    @Test func servers() {
        func server(_ raw: String) -> String? {
            JoinLink.server(raw).map { "\($0.host) \($0.port)" }
        }
        #expect(server("irc.libera.chat") == "irc.libera.chat 6697")
        #expect(server("irc.example.org:7000") == "irc.example.org 7000")
        #expect(server("irc.example.org:1") == "irc.example.org 1")
        #expect(server("irc.example.org:65535") == "irc.example.org 65535")
        for bad in ["irc.example.org:0", "irc.example.org:65536", "irc.example.org:", "irc.example.org:+7000",
                    "irc.example.org:70a0", "irc.example.org:123456", "a:1:2", ":6697", "bad host:6697"] {
            #expect(JoinLink.server(bad) == nil, "\(bad)")
        }
    }

    @Test func channelNames() {
        #expect(JoinLink.channelName("vela") == "#vela", "a hand-typed name gets #")
        #expect(JoinLink.channelName("#vela") == "#vela")
        #expect(JoinLink.channelName("##programming") == "##programming")
        #expect(JoinLink.channelName("&local") == "&local")
        #expect(JoinLink.channelName("+modeless") == "+modeless")
        #expect(JoinLink.channelName("!12345safe") == "!12345safe")
        for bad in ["", "#", "##", "#a b", "#a,#b", "#a\u{07}", "#a\u{0}", "#evil\u{202E}txt", "#a\tb"] {
            #expect(JoinLink.channelName(bad) == nil, "\(bad.debugDescription)")
        }
        #expect(JoinLink.channelName("#" + String(repeating: "a", count: JoinLink.maximumChannelLength)) == nil)
        #expect(JoinLink.channelName("#" + String(repeating: "a", count: JoinLink.maximumChannelLength - 1)) != nil)
        #expect(JoinLink(channel: "#vela", host: "irc.libera.chat", port: 0) == nil)
    }

    // MARK: The network

    @Test func theNetworkALinkMeans() throws {
        // One Vela knows: its own values, whatever address of it the link gave.
        let libera = try #require(JoinLink(channel: "#vela", host: "irc.eu.libera.chat", port: 7000))
        #expect(libera.isKnownNetwork)
        #expect(libera.network.name == "Libera.Chat")
        #expect(libera.network.host == "irc.libera.chat")
        #expect(libera.network.port == 6697)
        #expect(libera.network.tls)
        // One it doesn't: the address, as its name, with TLS.
        let other = try #require(JoinLink(channel: "#x", host: "irc.example.org", port: 7000))
        #expect(!other.isKnownNetwork)
        #expect(other.network == DiscoveryNetwork(name: "irc.example.org", host: "irc.example.org", port: 7000, tls: true))
        // Never "Libera.Chat" for an address that isn't Libera.Chat's.
        for host in ["libera.chat.evil.example", "evil-libera.chat", "irc.libera.chat.example"] {
            let lookalike = try #require(JoinLink(channel: "#x", host: host))
            #expect(lookalike.network.name == host, "\(host)")
            #expect(lookalike.network.host == host)
        }
    }

    // MARK: Copy Link

    private func app(_ networks: [NetworkConfig]) async throws -> AppModel {
        let folder = FileManager.default.temporaryDirectory.appending(path: "VelaJoinLink-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let store = NetworkConfigStore(fileURL: folder.appending(path: "networks.json"))
        for network in networks { store.upsert(network) }
        let app = AppModel(
            settings: SettingsStore(fileURL: folder.appending(path: "settings.json"), watchForChanges: false),
            networkStore: store,
            database: try VelaDatabase.inMemory(),
            keychain: .inMemory(),
            notifier: SilentNotifier()
        )
        app.start()
        await app.ready()
        return app
    }

    private func session(_ app: AppModel, _ id: UUID) throws -> NetworkSession {
        try #require(app.session(for: id))
    }

    private func setNetworkName(_ name: String, on session: NetworkSession) {
        var support = ISupport()
        support.apply(["NETWORK=\(name)"])
        session.isupport = support
    }

    /// What soju says about its networks, as its control connection hears
    /// it: every network, in one batch (a network left out would go).
    private func bouncerSays(_ lines: String..., to control: NetworkSession) {
        let batch = IRCBatch(id: "n1", type: "soju.im/bouncer-networks", params: [], parentID: nil)
        control.handle(.batchStarted(batch))
        for line in lines { control.handle(.message(IRCMessage(line: "@batch=n1 " + line)!, batch: batch)) }
        control.handle(.batchEnded(batch))
    }

    private func link(_ channel: String, _ session: NetworkSession, _ app: AppModel) -> String? {
        JoinLink.link(for: channel, on: session, app: app)?.url.absoluteString
    }

    @Test func copyLinkForADirectNetwork() async throws {
        let tls = NetworkConfig(name: "Example", host: "irc.example.org", port: 7000, nick: "doug", autoConnect: false)
        let liberaPlain = NetworkConfig(name: "Libera", host: "irc.eu.libera.chat", port: 6667, useTLS: false, nick: "doug", autoConnect: false)
        let plain = NetworkConfig(name: "Plain", host: "irc.plain.example", port: 6667, useTLS: false, nick: "doug", autoConnect: false)
        let ipv6 = NetworkConfig(name: "Six", host: "2001:db8::1", nick: "doug", autoConnect: false)
        let app = try await app([tls, liberaPlain, plain, ipv6])
        #expect(link("#vela", try session(app, tls.id), app) == "https://velairc.app/join/?server=irc.example.org:7000&channel=%23vela")
        // Without TLS: the known network's TLS address, never the plain one.
        #expect(link("#vela", try session(app, liberaPlain.id), app) == "https://velairc.app/join/?server=irc.libera.chat&channel=%23vela")
        // Without TLS, on a network Vela doesn't know: none.
        #expect(link("#vela", try session(app, plain.id), app) == nil)
        // An address a link can't give, unknown: none.
        #expect(link("#vela", try session(app, ipv6.id), app) == nil)
        // …but by the name it gives itself, a network Vela knows.
        setNetworkName("OFTC", on: try session(app, ipv6.id))
        #expect(link("#debian", try session(app, ipv6.id), app) == "https://velairc.app/join/?server=irc.oftc.net&channel=%23debian")
    }

    @Test func copyLinkThroughSojuNeverGivesTheBouncer() async throws {
        let control = NetworkConfig(name: "Bouncer", host: "bouncer.example", nick: "doug", autoConnect: false, bouncerKind: .soju)
        let child = NetworkConfig(name: "Libera.Chat", host: "bouncer.example", nick: "doug", autoConnect: false, bouncerKind: .soju, parentNetworkID: control.id, bouncerNetworkID: "1")
        let plainChild = NetworkConfig(name: "PlainNet", host: "bouncer.example", nick: "doug", autoConnect: false, bouncerKind: .soju, parentNetworkID: control.id, bouncerNetworkID: "2")
        let portChild = NetworkConfig(name: "Small", host: "bouncer.example", nick: "doug", autoConnect: false, bouncerKind: .soju, parentNetworkID: control.id, bouncerNetworkID: "3")
        let app = try await app([control, child, plainChild, portChild])
        let libera = try session(app, child.id)
        let plain = try session(app, plainChild.id)
        let small = try session(app, portChild.id)

        // Before the bouncer says where they connect: by name, or none.
        #expect(link("#vela", libera, app) == "https://velairc.app/join/?server=irc.libera.chat&channel=%23vela", "Libera, by the name you gave it")
        #expect(link("#x", plain, app) == nil)
        #expect(link("#x", small, app) == nil)

        bouncerSays(
            ":bouncer.example BOUNCER NETWORK 1 name=Libera;host=irc.eu.libera.chat;port=6697;tls=1",
            ":bouncer.example BOUNCER NETWORK 2 name=PlainNet;host=irc.plain.example;port=6667;tls=0",
            ":bouncer.example BOUNCER NETWORK 3 name=Small;host=irc.small.example;port=7000",
            to: try session(app, control.id)
        )
        // The address the bouncer connects to.
        #expect(link("#vela", libera, app) == "https://velairc.app/join/?server=irc.eu.libera.chat&channel=%23vela")
        #expect(link("#x", small, app) == "https://velairc.app/join/?server=irc.small.example:7000&channel=%23x")
        // Without TLS there, and not a network Vela knows: none.
        #expect(link("#x", plain, app) == nil)
        // …unless it's a network Vela knows, by the name it gives itself.
        setNetworkName("hackint", on: plain)
        #expect(link("#x", plain, app) == "https://velairc.app/join/?server=irc.hackint.org&channel=%23x")
        for session in [libera, plain, small] {
            #expect(link("#x", session, app)?.contains("bouncer.example") != true)
        }
    }

    @Test func copyLinkThroughZNCOnlyByName() async throws {
        let znc = NetworkConfig(name: "My ZNC", host: "znc.example", port: 6697, nick: "doug", autoConnect: false, bouncerKind: .znc)
        let app = try await app([znc])
        let session = try session(app, znc.id)
        #expect(link("#vela", session, app) == nil, "ZNC doesn't say where it connects")
        setNetworkName("Libera.Chat", on: session)
        #expect(link("#vela", session, app) == "https://velairc.app/join/?server=irc.libera.chat&channel=%23vela")
        setNetworkName("SomeNet", on: session)
        #expect(link("#vela", session, app) == nil)
    }

    @Test func copyLinkInDiscover() async throws {
        let control = NetworkConfig(name: "Bouncer", host: "bouncer.example", nick: "doug", autoConnect: false, bouncerKind: .soju)
        let child = NetworkConfig(name: "SmallNet", host: "bouncer.example", nick: "doug", autoConnect: false, bouncerKind: .soju, parentNetworkID: control.id, bouncerNetworkID: "1")
        let app = try await app([control, child])
        // From a network's own list: as the sidebar makes it, never the
        // bouncer's address (which is the network's as Discover knows it).
        let session = try session(app, child.id)
        let listed = DiscoveredChannel(name: "#small", network: app.discovery.discoveryNetwork(for: session), topic: "", source: .network(child.id))
        #expect(listed.network.host == "bouncer.example")
        #expect(app.discovery.joinLink(for: listed) == nil)
        bouncerSays(":bouncer.example BOUNCER NETWORK 1 name=SmallNet;host=irc.small.example;tls=1", to: try self.session(app, control.id))
        #expect(app.discovery.joinLink(for: listed)?.url.absoluteString == "https://velairc.app/join/?server=irc.small.example&channel=%23small")
        // From erkstats.info: its address with TLS, else the known network's.
        let erkstats = DiscoveredChannel(name: "#python", network: DiscoveryNetwork(name: "Libera.Chat", host: "irc.libera.chat", port: 6667, tls: false), topic: "", source: .erkstats)
        #expect(app.discovery.joinLink(for: erkstats)?.url.absoluteString == "https://velairc.app/join/?server=irc.libera.chat&channel=%23python")
        let plain = DiscoveredChannel(name: "#a", network: DiscoveryNetwork(name: "PlainNet", host: "irc.plain.example", port: 6667, tls: false), topic: "", source: .erkstats)
        #expect(app.discovery.joinLink(for: plain) == nil)
    }

    // MARK: Which of your networks a link means

    @Test func aLinkFindsYourNetwork() async throws {
        let liberaEU = NetworkConfig(name: "Libera", host: "irc.eu.libera.chat", nick: "doug", autoConnect: false)
        let example = NetworkConfig(name: "Example", host: "irc.example.org", nick: "doug", autoConnect: false)
        let control = NetworkConfig(name: "Bouncer", host: "bouncer.example", nick: "doug", autoConnect: false, bouncerKind: .soju)
        let child = NetworkConfig(name: "Small", host: "bouncer.example", nick: "doug", autoConnect: false, bouncerKind: .soju, parentNetworkID: control.id, bouncerNetworkID: "1")
        let znc = NetworkConfig(name: "My ZNC", host: "znc.example", nick: "doug", autoConnect: false, bouncerKind: .znc)
        let app = try await app([liberaEU, example, control, child, znc])
        func found(_ host: String) throws -> UUID? {
            app.discovery.session(for: try #require(JoinLink(channel: "#a", host: host)))?.id
        }
        // The same address.
        #expect(try found("irc.example.org") == example.id)
        #expect(try found("IRC.EXAMPLE.ORG") == example.id)
        // The same network Vela knows, at another of its addresses.
        #expect(try found("irc.libera.chat") == liberaEU.id)
        // Not one Vela doesn't know at another address.
        #expect(try found("irc2.example.org") == nil)
        // A bouncer's own address: a network through it, as Quick
        // Connect's join would find it, never the control connection
        // (which has no channels).
        #expect(try found("bouncer.example") == child.id)
        #expect(try found("znc.example") == znc.id)
        // Through soju, the address the bouncer connects to.
        #expect(try found("irc.small.example") == nil)
        bouncerSays(":bouncer.example BOUNCER NETWORK 1 name=Small;host=irc.small.example;tls=1", to: try session(app, control.id))
        #expect(try found("irc.small.example") == child.id)
        // Through ZNC, by the name the network gives itself.
        #expect(try found("irc.oftc.net") == nil)
        setNetworkName("OFTC", on: try session(app, znc.id))
        #expect(try found("irc.oftc.net") == znc.id)
    }

    @Test func theChannelForQuickConnect() throws {
        let app = AppModel.demo(networks: false)
        let link = try #require(JoinLink(channel: "#x", host: "irc.example.org", port: 7000))
        let channel = app.discovery.channel(for: link)
        #expect(channel.name == "#x")
        #expect(channel.source == .link)
        #expect(channel.topic.isEmpty)
        #expect(channel.network == DiscoveryNetwork(name: "irc.example.org", host: "irc.example.org", port: 7000, tls: true))
        #expect(app.discovery.networkToAdd(for: channel) == channel.network, "Quick Connect adds the address as it is, with TLS")
    }
}
