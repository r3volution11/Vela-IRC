// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation

/// A network Vela knows: the ones offered when adding a network, and what
/// Quick Connect and Report say about them. Every value comes from the
/// network's own website (the comments in ``KnownNetworks/all`` say
/// where); check them there again before changing one.
nonisolated public struct KnownNetwork: Sendable, Hashable, Identifiable {
    /// How to keep a nickname on the network.
    public struct NickRegistration: Sendable, Hashable {
        /// A sentence or two: who to register with, and what to do after.
        public var summary: String
        /// The command, as the network documents it.
        public var command: String?
        /// The network's own guide to it.
        public var guide: URL?

        public init(summary: String, command: String? = nil, guide: URL? = nil) {
            self.summary = summary
            self.command = command
            self.guide = guide
        }
    }

    /// Logging in to an account as Vela connects (SASL), for Quick
    /// Connect's "I have an account" fold.
    public enum AccountLogin: Sendable, Hashable {
        /// No logging in as Vela connects: no accounts (EFnet), or none
        /// through SASL (OFTC). Quick Connect offers no login.
        case unavailable
        /// Accounts can log in with SASL, if you like.
        case optional
        /// Registered users are expected to log in with SASL (Libera.Chat,
        /// Ergo): Quick Connect says so.
        case expected
        /// SASL is the only way to log in (hackint): Quick Connect's login
        /// starts open.
        case required
    }

    public var name: String
    /// The address to connect to: the network's own round-robin name.
    public var host: String
    public var port: UInt16
    public var tls: Bool
    public var website: URL
    /// The network's support channel, on the network itself.
    public var helpChannel: String?
    /// How to register a nickname; nil where the network has no
    /// registration (``noRegistration`` says so instead).
    public var registration: NickRegistration?
    /// What the network says when it has no nickname registration.
    public var noRegistration: String?
    /// Whether, and how much, it expects you to log in as you connect.
    public var accountLogin: AccountLogin
    /// The domain its servers are under: "libera.chat" covers
    /// irc.libera.chat and irc.eu.libera.chat, and the name a server
    /// gives itself (tantalum.libera.chat).
    public var domain: String
    /// The network's certificates can't be verified (self-signed), and
    /// Vela accepts them anyway: still encrypted, but not proven to be the
    /// network (Doug C. Hardester's choice for EFnet, 2026-12-09).
    public var allowsInvalidCertificates: Bool
    /// Offered when adding a network (Settings → Networks' presets).
    public var isOffered: Bool

    public var id: String { host }

    public init(
        name: String, host: String, port: UInt16 = 6697, tls: Bool = true, website: URL,
        helpChannel: String?, registration: NickRegistration?, noRegistration: String? = nil,
        accountLogin: AccountLogin = .optional,
        domain: String, isOffered: Bool = true, allowsInvalidCertificates: Bool = false
    ) {
        self.name = name
        self.host = host
        self.port = port
        self.tls = tls
        self.website = website
        self.helpChannel = helpChannel
        self.registration = registration
        self.noRegistration = noRegistration
        self.accountLogin = accountLogin
        self.domain = domain
        self.isOffered = isOffered
        self.allowsInvalidCertificates = allowsInvalidCertificates
    }

    /// The network as Find Channels and Discover know one.
    public var discoveryNetwork: DiscoveryNetwork {
        DiscoveryNetwork(name: name, host: host, port: port, tls: tls, website: website)
    }
}

/// The networks Vela knows (``KnownNetwork``), in the order they're offered.
/// Networks it doesn't know fall back to what erkstats.info says about
/// them, then to what their servers say (``NetworkContacts``).
nonisolated public enum KnownNetworks {
    /// For the literals below.
    private static func url(_ string: String) -> URL {
        URL(string: string)!
    }

    public static let all: [KnownNetwork] = [
        // https://libera.chat/guides/connect (irc.libera.chat, TLS on 6697),
        // https://libera.chat/guides/faq (#libera, "the main support
        // channel"), https://libera.chat/guides/registration,
        // https://libera.chat/guides/sasl (SASL PLAIN; some addresses must
        // log in with it).
        KnownNetwork(
            name: "Libera.Chat", host: "irc.libera.chat", website: url("https://libera.chat"),
            helpChannel: "#libera",
            registration: .init(
                summary: "Register your nickname with NickServ to keep it. Some channels let in, or hear, only registered nicknames. Confirm the email it sends within a day.",
                command: "/msg NickServ REGISTER password email",
                guide: url("https://libera.chat/guides/registration")
            ),
            accountLogin: .expected,
            domain: "libera.chat"
        ),
        // https://www.oftc.net/ ("ircs://irc.oftc.net:6697", #oftc),
        // https://www.oftc.net/Services/ (NickServ REGISTER, then a link to
        // verify it; logging in is NickServ IDENTIFY or a client
        // certificate, and its servers offer no `sasl` capability, checked
        // with CAP LS 2026-12-09).
        KnownNetwork(
            name: "OFTC", host: "irc.oftc.net", website: url("https://www.oftc.net"),
            helpChannel: "#oftc",
            registration: .init(
                summary: "Register your nickname with NickServ to keep it, then open the link it sends to verify it.",
                command: "/msg NickServ REGISTER password email",
                guide: url("https://www.oftc.net/Services/")
            ),
            accountLogin: .unavailable,
            domain: "oftc.net"
        ),
        // https://testnet.ergo.chat/ (ircs://testnet.ergo.chat:6697; its
        // help channels are #ergo on Libera.Chat and on irc.ergo.chat, not
        // on the testnet), Ergo's user guide for NickServ.
        KnownNetwork(
            name: "Ergo Testnet", host: "testnet.ergo.chat", website: url("https://testnet.ergo.chat"),
            helpChannel: nil,
            registration: .init(
                summary: "Register your nickname with NickServ, then log in with SASL (Settings → Networks). The testnet is for trying things out, and logs everything.",
                command: "/msg NickServ REGISTER password email",
                guide: url("https://github.com/ergochat/ergo/blob/stable/docs/USERGUIDE.md")
            ),
            accountLogin: .expected,
            domain: "testnet.ergo.chat"
        ),
        // https://rizon.net/info/access (irc.rizon.net, 6697 for SSL,
        // #help), https://wiki.rizon.net/index.php?title=Register_your_nickname.
        // Its servers offer `sasl` (CAP LS, 2026-12-09), so logging in as
        // Vela connects is up to you.
        KnownNetwork(
            name: "Rizon", host: "irc.rizon.net", website: url("https://rizon.net"),
            helpChannel: "#help",
            registration: .init(
                summary: "Register your nickname with NickServ to keep it, then confirm the code it emails within a day.",
                command: "/msg NickServ REGISTER password email",
                guide: url("https://wiki.rizon.net/index.php?title=Register_your_nickname")
            ),
            domain: "rizon.net"
        ),
        // https://www.efnet.org/ (irc.efnet.org, "6697 (SSL)"; its FAQ:
        // "Try joining #help for assistance", and no nickname registration).
        // Its servers' certificates are self-signed (checked with openssl,
        // verify code 18), so they're accepted: encrypted, not verified.
        KnownNetwork(
            name: "EFnet", host: "irc.efnet.org", website: url("https://www.efnet.org"),
            helpChannel: "#help",
            registration: nil,
            noRegistration: "EFnet has no nickname registration: nicknames are first come, first served.",
            accountLogin: .unavailable,
            domain: "efnet.org",
            allowsInvalidCertificates: true
        ),
        // https://hackint.org/connect (irc.hackint.org, TLS on 6697
        // required), https://hackint.org/support (#hackint),
        // https://hackint.org/services (logging in by messaging NickServ
        // was removed in 2026; SASL instead: so SASL is the only way).
        KnownNetwork(
            name: "hackint", host: "irc.hackint.org", website: url("https://hackint.org"),
            helpChannel: "#hackint",
            registration: .init(
                summary: "Register your nickname with NickServ, then log in with SASL (Settings → Networks).",
                command: "/msg NickServ REGISTER password email",
                guide: url("https://hackint.org/services")
            ),
            accountLogin: .required,
            domain: "hackint.org"
        ),
        // Not offered (the testnet is), but known to Report:
        // https://ergo.chat/about-network (irc.ergo.chat, TLS on 6697);
        // https://testnet.ergo.chat/ names #ergo there as a help channel.
        KnownNetwork(
            name: "Ergo", host: "irc.ergo.chat", website: url("https://ergo.chat"),
            helpChannel: "#ergo",
            registration: .init(
                summary: "Register your nickname with NickServ, then log in with SASL (Settings → Networks). Some channels let in only registered nicknames.",
                command: "/msg NickServ REGISTER password email",
                guide: url("https://github.com/ergochat/ergo/blob/stable/docs/USERGUIDE.md")
            ),
            accountLogin: .expected,
            domain: "ergo.chat",
            isOffered: false
        ),
    ]

    /// The networks offered when adding one.
    public static var offered: [KnownNetwork] { all.filter(\.isOffered) }

    /// The network any of `hosts` belongs to (the address Vela connects
    /// to, or a server's own name): the most specific domain that covers
    /// one ("testnet.ergo.chat" before "ergo.chat").
    public static func network(forHosts hosts: [String]) -> KnownNetwork? {
        for host in hosts.map({ $0.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: ".")) }) where !host.isEmpty {
            let covering = all.filter { host == $0.domain || host.hasSuffix("." + $0.domain) }
            if let best = covering.max(by: { $0.domain.count < $1.domain.count }) { return best }
        }
        return nil
    }

    /// How Quick Connect offers a login on `network`: as Vela knows it,
    /// else as something you may do.
    public static func accountLogin(for network: DiscoveryNetwork) -> KnownNetwork.AccountLogin {
        Self.network(matching: network)?.accountLogin ?? .optional
    }

    /// The known network `network` is (from erkstats.info, or a network
    /// you've added): by address, else by name ("Libera Chat" is
    /// Libera.Chat). Nil for one Vela doesn't know.
    public static func network(matching network: DiscoveryNetwork) -> KnownNetwork? {
        if let byHost = Self.network(forHosts: [network.host]) { return byHost }
        let name = ChannelDiscovery.normalized(network.name)
        guard !name.isEmpty else { return nil }
        return all.first { ChannelDiscovery.normalized($0.name) == name }
    }
}
