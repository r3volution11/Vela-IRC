// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing
@testable import VelaCore
@testable import VelaIntents

/// `irc://` and `ircs://` links, parsed (every form people and
/// erkstats.info write, as `URL(string:)` reads them, the way the Apple
/// Event and `onOpenURL` hand them over), refused, and where they connect.
@Suite("irc:// and ircs:// links")
struct IRCLinkTests {
    private func parse(_ string: String) -> IRCLink? {
        guard let url = URL(string: string), case .irc(let link) = VelaLink.parse(url) else { return nil }
        return link
    }

    private func channel(_ name: String, key: String? = nil, host: String = "irc.libera.chat", port: UInt16? = nil, secure: Bool = true) -> IRCLink {
        IRCLink(.channel(name, key: key), host: host, port: port, isSecure: secure)!
    }

    // MARK: Forms

    /// erkstats.info's links, for a channel and for a network.
    @Test func erkstatsLinks() {
        #expect(parse("ircs://irc.libera.chat:6697/#linux") == channel("#linux", port: 6697))
        #expect(parse("ircs://irc.libera.chat:6697/") == IRCLink(.network, host: "irc.libera.chat", port: 6697, isSecure: true))
        #expect(parse("irc://irc.example.org/") == IRCLink(.network, host: "irc.example.org", isSecure: false))
        #expect(parse("irc://irc.example.org") == IRCLink(.network, host: "irc.example.org", isSecure: false))
    }

    /// A channel as written, percent-encoded, or without its "#".
    @Test func channelForms() {
        let linux = channel("#linux")
        #expect(parse("ircs://irc.libera.chat/#linux") == linux)
        #expect(parse("ircs://irc.libera.chat/%23linux") == linux)
        #expect(parse("ircs://irc.libera.chat/linux") == linux)
        #expect(parse("ircs://irc.libera.chat/##linux") == channel("##linux"))
        #expect(parse("ircs://irc.libera.chat/%23%23linux") == channel("##linux"))
        #expect(parse("ircs://irc.libera.chat/#%23linux") == channel("##linux"))
        #expect(parse("ircs://irc.libera.chat/&local") == channel("&local"))
        #expect(parse("ircs://irc.libera.chat/%26local") == channel("&local"))
        #expect(parse("ircs://irc.libera.chat/#c++") == channel("#c++"))
        #expect(parse("ircs://irc.libera.chat/#%C3%BCber") == channel("#über"))
        // The host in lowercase, the channel as written.
        #expect(parse("IRCS://IRC.Libera.Chat/#Vela") == channel("#Vela"))
        #expect(parse("irc://irc.libera.chat:6667/#linux") == channel("#linux", port: 6667, secure: false))
    }

    /// Every form reaches the parser as Foundation reads it: an unencoded
    /// "#" is the URL's fragment, put back as the channel's prefix, and
    /// nothing unencoded goes into a path.
    @Test func whatFoundationHandsOver() throws {
        let url = try #require(URL(string: "ircs://irc.libera.chat:6697/#linux"))
        #expect(url.fragment == "linux")
        #expect(url.path() == "/")
        let twice = try #require(URL(string: "ircs://irc.libera.chat/##linux"))
        #expect(twice.fragment(percentEncoded: true) == "%23linux")
        #expect(parse(twice.absoluteString) == channel("##linux"))
    }

    /// Flags after a comma: the draft's, and others, which change nothing.
    @Test func flags() {
        #expect(parse("ircs://irc.libera.chat/#vela,needkey") == channel("#vela"))
        #expect(parse("ircs://irc.libera.chat/vela,ischannel") == channel("#vela"))
        #expect(parse("ircs://irc.libera.chat/#vela,needpass,isserver,somethingnew") == channel("#vela"))
        #expect(parse("ircs://irc.libera.chat/alice,isuser") == IRCLink(.person("alice"), host: "irc.libera.chat", isSecure: true))
        #expect(parse("ircs://irc.libera.chat/alice,isnick") == IRCLink(.person("alice"), host: "irc.libera.chat", isSecure: true))
        #expect(parse("ircs://irc.libera.chat/Alice,ISUSER") == IRCLink(.person("Alice"), host: "irc.libera.chat", isSecure: true))
        // Both makes it mean nothing.
        #expect(parse("ircs://irc.libera.chat/alice,isuser,ischannel") == nil)
        // No target: the network, whatever the flags.
        #expect(parse("ircs://irc.libera.chat/,needpass") == IRCLink(.network, host: "irc.libera.chat", isSecure: true))
    }

    /// `,isnetwork`: the host is a network's name, which Vela must know.
    @Test func isNetwork() {
        #expect(parse("irc://libera.chat/#linux,isnetwork") == channel("#linux", secure: false))
        #expect(parse("ircs://OFTC/,isnetwork") == IRCLink(.network, host: "irc.oftc.net", isSecure: true))
        #expect(parse("ircs://unknown.example/#x,isnetwork") == nil)
    }

    /// `?key=`, in the query or after a "#" written as is; other options are
    /// left alone.
    @Test func keys() {
        let keyed = channel("#secret", key: "hunter2")
        #expect(parse("ircs://irc.libera.chat/%23secret?key=hunter2") == keyed)
        #expect(parse("ircs://irc.libera.chat/#secret?key=hunter2") == keyed)
        #expect(parse("ircs://irc.libera.chat/#secret,needkey?key=hunter2") == keyed)
        #expect(parse("ircs://irc.libera.chat/%23secret?KEY=hunter2") == keyed)
        #expect(parse("ircs://irc.libera.chat/%23secret?utm_source=x&key=hunter2") == keyed)
        #expect(parse("ircs://irc.libera.chat/%23secret?key=hunter%32") == keyed)
        // An empty key is none.
        #expect(parse("ircs://irc.libera.chat/%23secret?key=") == channel("#secret"))
        // A key for no channel changes nothing.
        #expect(parse("ircs://irc.libera.chat/alice,isuser?key=x") == IRCLink(.person("alice"), host: "irc.libera.chat", isSecure: true))
    }

    // MARK: Refused

    @Test(arguments: [
        // A link never gives credentials.
        "ircs://user:pass@irc.libera.chat/#vela",
        "ircs://user@irc.libera.chat/#vela",
        "ircs://@irc.libera.chat/#vela",
        // IPv6, irc6://, no host, and ports that aren't ports.
        "ircs://[::1]:6697/#vela",
        "ircs://[2001:db8::1]/#vela",
        "irc6://irc.libera.chat/#vela",
        "ircs:///#vela",
        "ircs://irc.libera.chat:0/#vela",
        "ircs://irc.libera.chat:99999/#vela",
        "ircs://irc_libera.chat/#vela",
        // Names no channel or nick has: spaces, commas, control characters,
        // direction overrides, only a prefix.
        "ircs://irc.libera.chat/#a%20b",
        "ircs://irc.libera.chat/#a b",
        "ircs://irc.libera.chat/%23a%2Cb",
        "ircs://irc.libera.chat/%23a%07",
        "ircs://irc.libera.chat/%23a%E2%80%AEb",
        "ircs://irc.libera.chat/%23",
        // Nicks IRC doesn't allow.
        "ircs://irc.libera.chat/9lives,isuser",
        "ircs://irc.libera.chat/%23vela,isuser",
        "ircs://irc.libera.chat/a%20b,isuser",
        // A key given twice, or one no channel has.
        "ircs://irc.libera.chat/%23vela?key=a&key=b",
        "ircs://irc.libera.chat/%23vela?key=a&KEY=b",
        "ircs://irc.libera.chat/#vela?key=a&key=b",
        "ircs://irc.libera.chat/%23vela?key=a%20b",
        "ircs://irc.libera.chat/%23vela?key=a,b",
        // Other schemes.
        "ircx://irc.libera.chat/#vela",
        "telnet://irc.libera.chat/#vela",
    ])
    func refused(_ link: String) {
        #expect(parse(link) == nil, "\(link)")
        #expect(URL(string: link).flatMap(VelaLink.parse) == nil, "\(link)")
    }

    @Test func overlongNamesAreRefused() {
        let long = String(repeating: "a", count: VelaLink.maximumNameLength + 1)
        #expect(parse("ircs://irc.libera.chat/%23\(long)") == nil)
        #expect(parse("ircs://irc.libera.chat/\(long),isuser") == nil)
        #expect(parse("ircs://irc.libera.chat/%23vela?key=\(long)") == nil)
        #expect(parse("ircs://irc.libera.chat/%23\(String(long.dropLast(2)))") != nil)
    }

    // MARK: Written out

    @Test func linksRoundTrip() throws {
        for link in [
            channel("#vela"), channel("##linux", port: 7000), channel("#secret", key: "a&b=c?"),
            channel("#über", host: "irc.example.org", secure: false),
            IRCLink(.network, host: "irc.libera.chat", port: 6697, isSecure: true)!,
            IRCLink(.person("alice"), host: "irc.libera.chat", isSecure: false)!,
        ] {
            #expect(parse(link.url.absoluteString) == link, "\(link.url)")
            #expect(VelaLink.irc(link).url() == link.url)
        }
        #expect(channel("##linux", port: 7000).url.absoluteString == "ircs://irc.libera.chat:7000/%23%23linux")
    }

    // MARK: Where it connects

    /// Always TLS: an ircs:// link on its port (6697 without one); an
    /// irc:// link, which doesn't ask for it, on 6697; a network Vela
    /// knows at Vela's own address.
    @Test func connectsWithTLSFirst() {
        #expect(channel("#x", host: "irc.example.org", port: 7000).network == DiscoveryNetwork(name: "irc.example.org", host: "irc.example.org", port: 7000, tls: true))
        #expect(channel("#x", host: "irc.example.org").network == DiscoveryNetwork(name: "irc.example.org", host: "irc.example.org", port: 6697, tls: true))
        #expect(channel("#x", host: "irc.example.org", port: 6667, secure: false).network == DiscoveryNetwork(name: "irc.example.org", host: "irc.example.org", port: 6697, tls: true))
        let libera = KnownNetworks.all.first { $0.name == "Libera.Chat" }!.discoveryNetwork
        #expect(channel("#x", host: "irc.eu.libera.chat", port: 6667, secure: false).network == libera)
        #expect(channel("#x", host: "irc.libera.chat", port: 7000).network == libera)
        #expect(channel("#x", host: "irc.libera.chat").isKnownNetwork)
        #expect(!channel("#x", host: "irc.example.org").isKnownNetwork)
        // A lookalike isn't Libera.Chat.
        #expect(channel("#x", host: "irc.libera.chat.example.org").network.name == "irc.libera.chat.example.org")
    }

    /// Without encryption: only an irc:// link, at its own host and port
    /// (6667 without one), and never to a network Vela knows takes TLS.
    @Test func plainOnlyForIRCLinks() {
        #expect(channel("#x", host: "irc.example.org").plainNetwork == nil)
        #expect(IRCLink(.network, host: "irc.example.org", port: 6697, isSecure: true)?.plainNetwork == nil)
        #expect(channel("#x", host: "irc.example.org", secure: false).plainNetwork == DiscoveryNetwork(name: "irc.example.org", host: "irc.example.org", port: 6667, tls: false))
        #expect(channel("#x", host: "irc.example.org", port: 7000, secure: false).plainNetwork?.port == 7000)
        // Libera.Chat takes TLS: a failure there isn't for want of it.
        #expect(channel("#x", host: "irc.eu.libera.chat", secure: false).plainNetwork == nil)
        #expect(channel("#x", host: "irc.libera.chat", port: 6667, secure: false).plainNetwork == nil)
    }

    /// velairc.app's channel links are as they were: always TLS, never
    /// plain, no key.
    @Test func channelLinksAreUnchanged() {
        guard case .joinServer(let link) = URL(string: "https://velairc.app/join/?server=irc.example.org&channel=%23x").flatMap(VelaLink.parse) else {
            Issue.record("not a channel link")
            return
        }
        #expect(link.network.tls)
        #expect(link.network.port == 6697)
    }
}
