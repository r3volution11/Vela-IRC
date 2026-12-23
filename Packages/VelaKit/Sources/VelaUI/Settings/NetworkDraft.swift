// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import VelaCore
import VelaStore

/// The network editor's working copy, in UI-friendly shapes (text for the
/// port and lists, one authentication method), plus validation.
struct NetworkDraft: Equatable {
    /// What the port field keeps of what's typed or pasted: its digits,
    /// at most five (65535 is the highest port).
    static func portText(_ typed: String) -> String {
        String(typed.filter { $0.isASCII && $0.isNumber }.prefix(5))
    }

    enum Authentication: String, CaseIterable, Identifiable {
        case none
        case saslPlain
        case saslExternal
        case serverPassword

        var id: String { rawValue }

        var title: String {
            switch self {
            case .none: "None"
            case .saslPlain: "SASL PLAIN (account and password)"
            case .saslExternal: "SASL EXTERNAL (client certificate)"
            case .serverPassword: "Server password"
            }
        }

        var explanation: String {
            switch self {
            case .none:
                "Connect without logging in to an account."
            case .saslPlain:
                "Log in to your services account while connecting. Recommended for most networks."
            case .saslExternal:
                "Log in with a TLS client certificate (CertFP). Add the certificate's fingerprint to your account first."
            case .serverPassword:
                "Send a password with PASS when connecting. Used by ZNC and some private servers."
            }
        }
    }

    enum Field: Hashable {
        case host, port, nick, saslPassword, certificate, serverPassword
    }

    struct Channel: Identifiable, Equatable {
        var id = UUID()
        var name = ""
        var key = ""
    }

    var name = ""
    var host = ""
    var port = "6697"
    var useTLS = true
    var allowInvalidCertificates = false

    var nick = ""
    var alternateNicks = ""
    var username = ""
    var realname = ""

    var authentication: Authentication = .none
    var saslAccount = ""
    var saslPassword = ""
    var serverPassword = ""
    /// A SASL login that also sends a server password (only possible when
    /// the config had both, e.g. from a hand-edited networks.json).
    var alsoSendsServerPassword = false
    var certificateRef: Data?

    var bouncer: BouncerKind = .none
    var channels: [Channel] = []
    var performCommands = ""
    var highlightWords: [String] = []
    var ignoreMasks: [String] = []
    var autoConnect = true

    /// A soju child network: only its name, perform commands, lists and
    /// auto-connect are its own.
    var isBouncerChild = false
    /// Your Nickname's (Settings): with one, the nickname may be left empty,
    /// and the network uses it (and its backups, username and real name).
    var identityNick = ""

    init() {}

    init(config: NetworkConfig, secrets: NetworkSecrets, channelKey: (AutoJoinChannel) -> String?) {
        name = config.name
        host = config.host
        port = String(config.port)
        useTLS = config.useTLS
        allowInvalidCertificates = config.allowInvalidCertificates
        nick = config.nick
        alternateNicks = config.alternateNicks.joined(separator: ", ")
        username = config.username == config.nick ? "" : config.username
        realname = config.realname == config.nick ? "" : config.realname
        switch config.saslKind {
        case .plain: authentication = .saslPlain
        case .external: authentication = .saslExternal
        case .none: authentication = config.hasServerPassword ? .serverPassword : .none
        }
        saslAccount = config.saslAccount ?? ""
        saslPassword = secrets.saslPassword ?? ""
        serverPassword = secrets.serverPassword ?? ""
        alsoSendsServerPassword = config.saslKind != .none && config.hasServerPassword
        certificateRef = config.clientCertificateRef
        bouncer = config.bouncerKind
        channels = config.autoJoin.map { Channel(name: $0.name, key: channelKey($0) ?? "") }
        performCommands = config.performCommands.joined(separator: "\n")
        highlightWords = config.highlightWords
        ignoreMasks = config.ignoreMasks
        autoConnect = config.autoConnect
        isBouncerChild = config.isBouncerChild
    }

    // MARK: Presets

    /// A network offered when adding one: from Vela's known networks
    /// (`KnownNetworks`), so the editor, Quick Connect and Report agree.
    struct Preset: Identifiable {
        let name: String
        let host: String
        var port = 6697
        var useTLS = true
        /// Its certificates are self-signed and accepted (EFnet).
        var allowsInvalidCertificates = false
        var id: String { host }

        init(name: String, host: String, port: Int = 6697, useTLS: Bool = true, allowsInvalidCertificates: Bool = false) {
            self.name = name
            self.host = host
            self.port = port
            self.useTLS = useTLS
            self.allowsInvalidCertificates = allowsInvalidCertificates
        }

        init(_ network: KnownNetwork) {
            self.init(name: network.name, host: network.host, port: Int(network.port), useTLS: network.tls,
                      allowsInvalidCertificates: network.allowsInvalidCertificates)
        }
    }

    static let presets: [Preset] = KnownNetworks.offered.map { Preset($0) }

    mutating func apply(_ preset: Preset?) {
        name = preset?.name ?? ""
        host = preset?.host ?? ""
        port = String(preset?.port ?? 6697)
        useTLS = preset?.useTLS ?? true
        allowInvalidCertificates = preset?.allowsInvalidCertificates ?? false
    }

    /// Switches between the conventional TLS and plain-text ports when the
    /// port is still a default.
    mutating func tlsChanged() {
        if useTLS, port == "6667" { port = "6697" }
        if !useTLS, port == "6697" { port = "6667" }
        if !useTLS { allowInvalidCertificates = false }
    }

    // MARK: Validation

    var problems: [Field: String] {
        var problems: [Field: String] = [:]
        guard !isBouncerChild else { return problems }
        let host = host.trimmingCharacters(in: .whitespaces)
        if host.isEmpty {
            problems[.host] = "Enter the server's address, such as irc.libera.chat."
        } else if host.contains(where: { $0.isWhitespace || $0 == "/" }) {
            problems[.host] = "The address can't contain spaces or slashes."
        }
        if Int(port.trimmingCharacters(in: .whitespaces)).map({ (1...65535).contains($0) }) != true {
            problems[.port] = "Use a port from 1 to 65535."
        }
        let followsIdentity = nick.trimmingCharacters(in: .whitespaces).isEmpty && !identityNick.isEmpty
        if !followsIdentity, let problem = Self.nickProblem(nick) {
            problems[.nick] = problem
        }
        switch authentication {
        case .saslPlain where saslPassword.isEmpty:
            problems[.saslPassword] = "Enter your account password."
        case .saslExternal where certificateRef == nil:
            problems[.certificate] = "Choose or import a client certificate."
        case .serverPassword where serverPassword.isEmpty:
            problems[.serverPassword] = "Enter the server password."
        default:
            break
        }
        return problems
    }

    static func nickProblem(_ nick: String) -> String? {
        Nickname.problem(nick)
    }

    /// Perform on Connect's example: commands as you'd type them, which
    /// `CommandHintTests` runs as a network connects.
    var performPlaceholder: String {
        "/mode \(nick.isEmpty ? "nick" : nick) +x\n/msg ChanServ op #vela"
    }

    // MARK: Output

    /// Writes the draft's values into `config`.
    func apply(to config: inout NetworkConfig) {
        config.name = name.trimmingCharacters(in: .whitespaces)
        config.performCommands = performCommands
            .split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        config.highlightWords = highlightWords
        config.ignoreMasks = ignoreMasks
        config.autoConnect = autoConnect
        guard !isBouncerChild else { return }

        let host = host.trimmingCharacters(in: .whitespaces)
        let nick = nick.trimmingCharacters(in: .whitespaces)
        if config.name.isEmpty { config.name = host }
        config.host = host
        config.port = UInt16(port.trimmingCharacters(in: .whitespaces)) ?? (useTLS ? 6697 : 6667)
        config.useTLS = useTLS
        config.allowInvalidCertificates = useTLS && allowInvalidCertificates
        config.nick = nick
        config.alternateNicks = alternateNicks
            .split(whereSeparator: { $0 == "," || $0.isWhitespace })
            .map(String.init)
            .filter { !$0.isEmpty && $0 != nick }
        let username = username.trimmingCharacters(in: .whitespaces)
        let realname = realname.trimmingCharacters(in: .whitespaces)
        // Empty with no nickname of its own: Your Nickname's, when it
        // connects.
        config.username = username.isEmpty ? nick : username
        config.realname = realname.isEmpty ? nick : realname
        switch authentication {
        case .none, .serverPassword:
            config.saslKind = .none
            config.saslAccount = nil
        case .saslPlain:
            config.saslKind = .plain
            let account = saslAccount.trimmingCharacters(in: .whitespaces)
            config.saslAccount = account.isEmpty ? nil : account
        case .saslExternal:
            config.saslKind = .external
            config.saslAccount = nil
        }
        config.clientCertificateRef = authentication == .saslExternal ? certificateRef : nil
        config.bouncerKind = bouncer
        config.autoJoin = normalizedChannels.map { AutoJoinChannel(name: $0.name, hasKey: !$0.key.isEmpty) }
    }

    /// Whether a server password is sent alongside the chosen method.
    var usesServerPassword: Bool {
        authentication == .serverPassword || (authentication != .none && alsoSendsServerPassword)
    }

    /// The Keychain secrets for this draft. The NickServ password has no
    /// field here and is carried over unchanged.
    func secrets(keeping nickServPassword: String?) -> NetworkSecrets {
        NetworkSecrets(
            serverPassword: usesServerPassword && !serverPassword.isEmpty ? serverPassword : nil,
            saslPassword: authentication == .saslPlain && !saslPassword.isEmpty ? saslPassword : nil,
            nickServPassword: nickServPassword
        )
    }

    /// Channels with names trimmed, a `#` added when there's no channel
    /// prefix, blanks and duplicates removed.
    var normalizedChannels: [Channel] {
        var seen = Set<String>()
        return channels.compactMap { channel in
            guard let name = Self.channelName(channel.name), seen.insert(name.lowercased()).inserted else { return nil }
            return Channel(id: channel.id, name: name, key: channel.key.trimmingCharacters(in: .whitespaces))
        }
    }

    static func channelName(_ text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        guard let first = trimmed.first else { return nil }
        return "#&!+".contains(first) ? trimmed : "#" + trimmed
    }

    /// A sensible default nick: on the Mac, from your short user name; on
    /// iPhone and iPad, where that's "mobile" on every device, "vela" and
    /// four digits, the same until Vela quits. Only a new network without
    /// Your Nickname on the Mac starts with it; iPhone and iPad start empty,
    /// with a placeholder (`NetworkEditorView`).
    static let defaultNick: String = {
        #if os(macOS)
        let allowed = Set("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_-[]\\`^{}|")
        var nick = String(NSUserName().filter { allowed.contains($0) })
        while let first = nick.first, first.isNumber || first == "-" { nick.removeFirst() }
        if !nick.isEmpty { return String(nick.prefix(16)) }
        #endif
        return "vela\(Int.random(in: 1000...9999))"
    }()
}
