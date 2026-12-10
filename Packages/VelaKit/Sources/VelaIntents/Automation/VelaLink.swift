// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import VelaCore

/// A `vela://` link, a channel link on velairc.app, or an `irc://` or
/// `ircs://` link, parsed. Every link goes through ``parse(_:)``: links
/// opened from outside Vela (a web page, Alfred, Raycast, a shortcut, a
/// universal link), the `vela://join/<channel>` links Vela puts on channel
/// names in messages, and channel and IRC links people post in them.
///
/// Any web page can open a `vela://` or `irc://` link, so a link only ever
/// shows things: it never sends a message, never joins a channel without
/// asking (``join(channel:network:)`` opens the Join Channel sheet, filled
/// in; ``joinServer(_:)`` and ``irc(_:)`` open it, or Quick Connect, which
/// connects only when you press Connect and Join, or Connect), never runs
/// a command, and never hands anything back. What does those things is
/// the AppleScript dictionary, which macOS lets an app use only once
/// you've allowed it.
///
/// The routes (`vela-dev://` works the same, for Vela Dev):
///
/// | Link | Does |
/// | --- | --- |
/// | `vela://` or `vela://show` | Brings Vela to the front. |
/// | `vela://open?network=Libera.Chat&channel=%23vela` | Shows a channel (`nick=` for a private conversation, `id=` for a conversation id). |
/// | `vela://join?network=Libera.Chat&channel=%23vela` | Shows the channel if you're in it; otherwise opens Join Channel, filled in. |
/// | `vela://join/%23vela` | The same, on the network you're looking at (the form Vela uses in messages). |
/// | `https://velairc.app/join/?server=irc.libera.chat&channel=%23vela` | A channel link, to share (``JoinLink``): on a network you've added, as `join` does; on one you haven't, Quick Connect. |
/// | `vela://join?server=irc.libera.chat&channel=%23vela` | The same (what velairc.app's Open in Vela button opens). |
/// | `ircs://irc.libera.chat:6697/#linux` | An IRC link (``IRCLink``): as a channel link does, with TLS. `?key=` fills in the channel's key. |
/// | `irc://irc.example.org/#chan` | The same, also with TLS; once that fails, Quick Connect offers Connect Without Encryption (to the link's port, 6667 without one). |
/// | `ircs://irc.libera.chat:6697/` | The network alone: its channel list on a network you've added; else Quick Connect, then its channel list. |
/// | `ircs://irc.libera.chat/alice,isuser` | A person: your private conversation with them (nothing is sent); on a network you haven't added, Quick Connect first. |
/// | `vela://catchup?network=…&channel=…` | Opens the conversation with its Catch Me Up card. |
/// | `vela://recap?network=…&channel=…&person=…&span=today` | Opens a Recap, filled in. Every parameter is optional. |
/// | `vela://draft?network=…&channel=…&text=…` | Puts the text in the conversation's message box. You press Return. |
/// | `vela://search?q=…` | Opens message search with the query (`network=`, `channel=` or `nick=` narrow it). |
///
/// `network=` takes a network's name as Vela shows it ("Libera.Chat",
/// case doesn't matter) or its id (a UUID). Without it, Vela looks on the
/// network you're looking at first, then on the others. A parameter given
/// twice makes the link mean nothing (it might mean either), and so does
/// a value that's too long or has control characters in it.
///
/// A channel link takes `server=` (a host name or IPv4 address, maybe
/// with a port: ``JoinLink/server(_:)``) and `channel=`, and nothing
/// else: never a network's name, which Vela works out from the server.
/// On velairc.app it's only `https://velairc.app/join/` (or `/join`), with
/// no user, password or port in the address.
///
/// An IRC link follows draft-butcher-irc-url-04 where it makes sense
/// (``ircLink(_:secure:)``): a host name or IPv4 address (never IPv6, or
/// a user or password), maybe a port, then the channel or nick after the
/// "/", percent-encoded or with its "#" as written (`/#linux`, `/%23linux`
/// and `/linux` are all #linux), then flags after a comma (`,isuser`,
/// `,isnetwork`; others are accepted and ignored) and options after a "?"
/// (`key=`; others are ignored).
nonisolated public enum VelaLink: Equatable, Sendable {
    /// Bring Vela to the front.
    case show
    /// Show a channel or private conversation.
    case open(ConversationReference)
    /// Show a channel you're in, or offer to join it.
    case join(channel: String, network: String?)
    /// A channel link: show the channel or offer to join it on a network
    /// you've added, else Quick Connect.
    case joinServer(JoinLink)
    /// An `irc://` or `ircs://` link: a channel (as ``joinServer(_:)``
    /// does), the network alone (its channel list) or a person (your
    /// private conversation with them), on a network you've added, else
    /// Quick Connect.
    case irc(IRCLink)
    /// Open Catch Me Up for a conversation (the busiest unread one if nil).
    case catchUp(ConversationReference?)
    /// Open a Recap.
    case recap(RecapLink)
    /// Fill in a conversation's message box.
    case draft(ConversationReference, text: String)
    /// Open message search.
    case search(query: String, in: SearchLinkScope?)

    /// The schemes Vela answers to: `vela` (Vela) and `vela-dev` (Vela Dev,
    /// so a link meant for one never opens the other).
    public static let schemes: Set<String> = ["vela", "vela-dev"]

    /// The longest channel name, nick or network a link may give.
    public static let maximumNameLength = 200
    /// The longest text ``draft(_:text:)`` puts in the message box.
    public static let maximumDraftLength = 4_000
    /// The longest search query.
    public static let maximumQueryLength = 500

    /// Parses `url`, or nil if it isn't a Vela link that means something.
    public static func parse(_ url: URL) -> VelaLink? {
        if let scheme = url.scheme?.lowercased(), IRCLink.schemes.contains(scheme) {
            return ircLink(url, secure: scheme == "ircs").map { .irc($0) }
        }
        guard let scheme = url.scheme?.lowercased(), schemes.contains(scheme) || scheme == "https",
              var components = URLComponents(url: url, resolvingAgainstBaseURL: false)
        else { return nil }
        if scheme == "https" {
            // velairc.app itself: no "user@" in front of it to make
            // another host look like it, and no port.
            guard components.host?.lowercased() == JoinLink.website, components.user == nil,
                  components.password == nil, components.port == nil
            else { return nil }
        }
        // A "#" left unencoded, as in vela://join/#vela or channel=#vela,
        // starts the URL's fragment: put it back where it was written.
        if let fragment = components.percentEncodedFragment {
            components.percentEncodedFragment = nil
            if let query = components.percentEncodedQuery {
                components.percentEncodedQuery = query + "%23" + fragment
            } else {
                let path = components.percentEncodedPath
                components.percentEncodedPath = (path.hasPrefix("/") ? path : "/" + path) + "%23" + fragment
            }
        }
        guard let query = LinkQuery(components.queryItems ?? []) else { return nil }
        if scheme == "https" {
            // Only the join page's links are channel links.
            guard components.path == "/join" || components.path == JoinLink.path else { return nil }
            return channelLink(query)
        }
        let action = (components.host ?? "").lowercased()
        // What follows the action: "#vela" in vela://join/%23vela.
        let path = String(components.path.drop { $0 == "/" })

        switch action {
        case "", "show":
            return path.isEmpty && query.isEmpty ? .show : nil
        case "open":
            return query.conversation().map { .open($0) }
        case "join" where query["server"] != nil:
            return path.isEmpty ? channelLink(query) : nil
        case "join":
            let named = path.isEmpty ? nil : path
            guard named == nil || query["channel"] == nil,
                  let channel = (named ?? query["channel"]).flatMap(cleanName),
                  query.only(["channel", "network"]) else { return nil }
            if let network = query["network"] {
                guard let name = cleanNetwork(network) else { return nil }
                return .join(channel: channel, network: name)
            }
            return .join(channel: channel, network: nil)
        case "catchup", "catch-up":
            guard query.only(ConversationReference.keys) else { return nil }
            if query.isEmpty { return .catchUp(nil) }
            return query.conversation().map { .catchUp($0) }
        case "recap":
            return RecapLink(query).map { .recap($0) }
        case "draft":
            guard let raw = query["text"], let text = cleanDraft(raw),
                  let target = query.conversation(also: ["text"]) else { return nil }
            return .draft(target, text: text)
        case "search":
            guard let raw = query["q"] ?? query["query"], query["q"] == nil || query["query"] == nil,
                  let text = cleanQuery(raw), query.only(["q", "query"] + ConversationReference.keys) else { return nil }
            if query.hasAny(of: ["id", "channel", "nick"]) {
                guard let target = query.conversation(also: ["q", "query"]) else { return nil }
                return .search(query: text, in: .conversation(target))
            }
            if let network = query["network"] {
                guard let name = cleanNetwork(network) else { return nil }
                return .search(query: text, in: .network(name))
            }
            return .search(query: text, in: nil)
        default:
            return nil
        }
    }

    /// A channel link's `server=` and `channel=`, both given. Anything
    /// else is left alone: sites add their own parameters to links people
    /// follow from them (Facebook's `fbclid`, `utm_source`), and a
    /// `network=` is never trusted, since Vela names the network from its
    /// server. Given twice, `server=` or `channel=` (like any parameter)
    /// still makes the link mean nothing.
    private static func channelLink(_ query: LinkQuery) -> VelaLink? {
        guard let server = query["server"], let channel = query["channel"],
              let address = JoinLink.server(server.trimmingCharacters(in: .whitespaces)),
              let name = cleanName(channel),
              let link = JoinLink(channel: name, host: address.host, port: address.port)
        else { return nil }
        return .joinServer(link)
    }

    /// An `irc://` (`secure` false) or `ircs://` link, read as
    /// draft-butcher-irc-url-04 writes them where that makes sense, or nil
    /// when it doesn't mean something Vela can follow:
    ///
    /// - **The server:** a host name or IPv4 address (``JoinLink/host(_:)``:
    ///   never IPv6) and maybe a port, 1–65535. No user or password: a
    ///   link never gives credentials.
    /// - **The target**, after the "/": a channel ("#" added to a name
    ///   without a prefix) or, with `,isuser` (or `,isnick`), a nick;
    ///   nothing for the network alone. Percent-encoded (`/%23linux`) or
    ///   with its "#" as written (`/#linux`), which a URL reads as its
    ///   fragment: put back here, never into the path.
    /// - **Flags**, after the target's first comma: `isuser`/`isnick`,
    ///   `ischannel` (both makes it mean nothing), `isnetwork` (the host is
    ///   the name of a network Vela knows: "libera.chat", "oftc"; else it
    ///   means nothing), and `needkey`, `needpass` and `isserver`, which
    ///   change nothing. Others are ignored.
    /// - **Options**, after a "?" (in the query, or in a "#" fragment):
    ///   `key=` (any case), the channel's key; others are ignored. Given
    ///   twice, it means nothing, as any parameter does.
    ///
    /// The channel, key and nick are checked as every name a link gives
    /// is (``cleanName(_:)``: length, spaces, commas, control characters,
    /// direction overrides), and a nick as IRC allows.
    static func ircLink(_ url: URL, secure: Bool) -> IRCLink? {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              components.user == nil, components.password == nil,
              let rawHost = components.percentEncodedHost?.removingPercentEncoding, !rawHost.isEmpty
        else { return nil }
        var port: UInt16?
        if let given = components.port {
            guard (1...65535).contains(given) else { return nil }
            port = UInt16(given)
        }
        // What follows the "/", still percent-encoded, with a fragment
        // ("#linux", or "#linux?key=…") put back as an encoded "#".
        var target = Substring(components.percentEncodedPath)
        if target.first == "/" { target = target.dropFirst() }
        var options = components.queryItems ?? []
        if let fragment = components.percentEncodedFragment {
            var name = Substring(fragment)
            if let mark = fragment.firstIndex(of: "?") {
                guard let items = queryItems(fragment[fragment.index(after: mark)...]) else { return nil }
                options += items
                name = fragment[..<mark]
            }
            target = Substring(String(target) + "%23" + name)
        }
        let pieces = target.split(separator: ",", omittingEmptySubsequences: false)
        guard let name = pieces.first?.removingPercentEncoding else { return nil }
        var flags: Set<String> = []
        for raw in pieces.dropFirst() {
            guard let flag = raw.removingPercentEncoding?.lowercased() else { return nil }
            flags.insert(flag)
        }
        guard let query = LinkQuery(options) else { return nil }

        var host = rawHost
        if flags.contains("isnetwork") {
            guard let known = IRCLink.knownNetwork(named: rawHost) else { return nil }
            host = known.host
        }
        let isPerson = flags.contains("isuser") || flags.contains("isnick")
        guard !(isPerson && flags.contains("ischannel")) else { return nil }

        let link: IRCLink.Target
        if name.isEmpty {
            link = .network
        } else if isPerson {
            guard let nick = cleanName(name), Nickname.problem(nick) == nil else { return nil }
            link = .person(nick)
        } else {
            var key: String?
            if let raw = query["key"], !raw.isEmpty {
                guard let clean = cleanName(raw) else { return nil }
                key = clean
            }
            guard let channel = cleanName(name) else { return nil }
            link = .channel(channel, key: key)
        }
        return IRCLink(link, host: host, port: port, isSecure: secure)
    }

    /// `name=value&…`, percent-decoded; nil when it can't be.
    private static func queryItems(_ text: Substring) -> [URLQueryItem]? {
        var items: [URLQueryItem] = []
        for pair in text.split(separator: "&") {
            let parts = pair.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
            guard let name = parts[0].removingPercentEncoding else { return nil }
            var value: String?
            if parts.count == 2 {
                guard let decoded = parts[1].removingPercentEncoding else { return nil }
                value = decoded
            }
            items.append(URLQueryItem(name: name, value: value))
        }
        return items
    }

    // MARK: Values

    /// A name as a link may give it: trimmed, at most ``maximumNameLength``
    /// characters, with no spaces, commas or control characters (IRC names
    /// never have them).
    static func cleanName(_ raw: String) -> String? {
        let name = raw.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty, name.count <= maximumNameLength,
              !name.unicodeScalars.contains(where: { $0.properties.generalCategory == .control || $0 == " " || $0 == "," || isInvisibleFormatting($0) })
        else { return nil }
        return name
    }

    /// A network's name as a link may give it: like ``cleanName(_:)``, but
    /// spaces are fine ("Ergo Testnet").
    static func cleanNetwork(_ raw: String) -> String? {
        let name = raw.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty, name.count <= maximumNameLength,
              !name.unicodeScalars.contains(where: { $0.properties.generalCategory == .control || isInvisibleFormatting($0) })
        else { return nil }
        return name
    }

    /// Text for the message box: line endings made `\n`, control
    /// characters other than newlines and tabs taken out (IRC formatting
    /// codes and direction overrides could hide what you'd be sending), and
    /// at most `maximumLength` characters. Nil if nothing's left, or it's
    /// longer than that.
    static func cleanDraft(_ raw: String, maximumLength: Int = maximumDraftLength) -> String? {
        let normalized = raw.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
        var scalars = String.UnicodeScalarView()
        for scalar in normalized.unicodeScalars {
            if scalar == "\n" || scalar == "\t" {
                scalars.append(scalar)
            } else if scalar.properties.generalCategory == .control || isInvisibleFormatting(scalar) {
                continue
            } else {
                scalars.append(scalar)
            }
        }
        let text = String(scalars)
        guard text.count <= maximumLength, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return text
    }

    /// A search query: one line, trimmed, at most `maximumLength`
    /// characters. Nil if nothing's left, or it's longer than that.
    static func cleanQuery(_ raw: String, maximumLength: Int = maximumQueryLength) -> String? {
        guard let text = cleanDraft(raw, maximumLength: .max)?.replacingOccurrences(of: "\n", with: " ").replacingOccurrences(of: "\t", with: " ") else { return nil }
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty, trimmed.count <= maximumLength else { return nil }
        return trimmed
    }

    /// Characters that change how text around them shows without showing
    /// themselves: direction overrides, embeddings and isolates.
    private static func isInvisibleFormatting(_ scalar: Unicode.Scalar) -> Bool {
        (0x202A...0x202E).contains(scalar.value) || (0x2066...0x2069).contains(scalar.value)
    }
}

/// A channel or private conversation a link names: by id, by channel name
/// or by nick, on a network or not.
nonisolated public struct ConversationReference: Equatable, Hashable, Sendable {
    public enum Target: Equatable, Hashable, Sendable {
        /// `id=`: a conversation id, `<network-uuid>/<folded-name>`.
        case id(BufferID)
        /// `channel=`: "#vela" (a name without a channel prefix gets "#").
        case channel(String)
        /// `nick=`: a private conversation.
        case nick(String)
    }

    public var target: Target
    /// `network=`: a network's name as Vela shows it, or its id.
    public var network: String?

    public init(_ target: Target, network: String? = nil) {
        self.target = target
        self.network = network
    }

    /// The query parameters that name a conversation.
    static let keys = ["id", "channel", "nick", "network"]

    /// "#vela on Libera.Chat", for notices.
    public var description: String {
        let name: String = switch target {
        case .id(let id): id.foldedName
        case .channel(let channel): channel
        case .nick(let nick): nick
        }
        return network.map { "\(name) on \($0)" } ?? name
    }
}

/// What `vela://search` looks in.
nonisolated public enum SearchLinkScope: Equatable, Sendable {
    case network(String)
    case conversation(ConversationReference)
}

/// A Recap a link asks for. Everything's optional: `vela://recap` is every
/// network since your first unread message.
nonisolated public struct RecapLink: Equatable, Sendable {
    /// One channel or conversation (`id=`, `channel=` or `nick=`).
    public var conversation: ConversationReference?
    /// One network (`network=` without a conversation).
    public var network: String?
    /// `person=`: one person's messages.
    public var person: String?
    public var span: RecapSpanOption

    public init(conversation: ConversationReference? = nil, network: String? = nil, person: String? = nil, span: RecapSpanOption = .sinceUnread) {
        self.conversation = conversation
        self.network = network
        self.person = person
        self.span = span
    }

    init?(_ query: LinkQuery) {
        guard query.only(ConversationReference.keys + ["person", "span"]) else { return nil }
        if query.hasAny(of: ["id", "channel", "nick"]) {
            guard let conversation = query.conversation(also: ["person", "span"]) else { return nil }
            self.conversation = conversation
        } else if let network = query["network"] {
            guard let name = VelaLink.cleanNetwork(network) else { return nil }
            self.network = name
        }
        if let person = query["person"] {
            guard let nick = VelaLink.cleanName(person.trimmingCharacters(in: CharacterSet(charactersIn: "@ "))) else { return nil }
            self.person = nick
        }
        if let raw = query["span"] {
            guard let span = RecapSpanOption(linkValue: raw) else { return nil }
            self.span = span
        } else {
            self.span = .sinceUnread
        }
    }
}

nonisolated extension RecapSpanOption {
    /// A link's `span=`: the action's own names ("lastHour") or short ones
    /// ("1h", "today", "week").
    init?(linkValue raw: String) {
        let value = raw.trimmingCharacters(in: .whitespaces)
        if let exact = RecapSpanOption.allCases.first(where: { $0.rawValue.caseInsensitiveCompare(value) == .orderedSame }) {
            self = exact
            return
        }
        switch value.lowercased() {
        case "unread", "new": self = .sinceUnread
        case "30m", "30min", "halfhour": self = .lastHalfHour
        case "1h", "hour": self = .lastHour
        case "4h": self = .lastFourHours
        case "1d", "day", "24h": self = .lastDay
        case "3d": self = .lastThreeDays
        case "1w", "7d", "week": self = .lastWeek
        default: return nil
        }
    }

    /// The short name a link uses.
    public var linkValue: String {
        switch self {
        case .sinceUnread: "unread"
        case .lastHalfHour: "30m"
        case .lastHour: "1h"
        case .lastFourHours: "4h"
        case .today: "today"
        case .lastDay: "1d"
        case .lastThreeDays: "3d"
        case .lastWeek: "1w"
        }
    }
}

// MARK: - Query

/// A link's query parameters, by lowercased name. A parameter given twice
/// makes the whole query invalid: the link could mean either.
nonisolated struct LinkQuery {
    private let values: [String: String]

    init?(_ items: [URLQueryItem]) {
        var values: [String: String] = [:]
        for item in items {
            let name = item.name.lowercased()
            guard values[name] == nil else { return nil }
            values[name] = item.value ?? ""
        }
        self.values = values
    }

    var isEmpty: Bool { values.isEmpty }

    subscript(name: String) -> String? { values[name] }

    func hasAny(of names: [String]) -> Bool { names.contains { values[$0] != nil } }

    /// Whether every parameter is one of `names`.
    func only(_ names: [String]) -> Bool { values.keys.allSatisfy(names.contains) }

    /// The conversation the query names: exactly one of `id=`, `channel=`
    /// and `nick=`, and maybe `network=`, with nothing else but `extra`.
    func conversation(also extra: [String] = []) -> ConversationReference? {
        guard only(ConversationReference.keys + extra) else { return nil }
        let given = ["id", "channel", "nick"].filter { values[$0] != nil }
        guard given.count == 1 else { return nil }
        var network: String?
        if let raw = values["network"] {
            guard let name = VelaLink.cleanNetwork(raw) else { return nil }
            network = name
        }
        switch given[0] {
        case "id":
            guard let raw = values["id"], let id = BufferID(string: raw.trimmingCharacters(in: .whitespaces)),
                  VelaLink.cleanName(id.foldedName) != nil else { return nil }
            return ConversationReference(.id(id), network: network)
        case "channel":
            return values["channel"].flatMap(VelaLink.cleanName).map { ConversationReference(.channel($0), network: network) }
        default:
            return values["nick"].flatMap(VelaLink.cleanName).map { ConversationReference(.nick($0), network: network) }
        }
    }
}

// MARK: - Making links

nonisolated extension VelaLink {
    /// The link for this route, in its canonical form (`scheme` is `vela`,
    /// or `vela-dev` for Vela Dev). ``parse(_:)`` reads it back as `self`.
    public func url(scheme: String = "vela") -> URL? {
        var components = URLComponents()
        components.scheme = scheme
        var items: [URLQueryItem] = []
        func add(_ reference: ConversationReference) {
            switch reference.target {
            case .id(let id): items.append(URLQueryItem(name: "id", value: id.description))
            case .channel(let channel): items.append(URLQueryItem(name: "channel", value: channel))
            case .nick(let nick): items.append(URLQueryItem(name: "nick", value: nick))
            }
            if let network = reference.network { items.append(URLQueryItem(name: "network", value: network)) }
        }
        switch self {
        case .show:
            components.host = "show"
        case .open(let reference):
            components.host = "open"
            add(reference)
        case .join(let channel, let network):
            components.host = "join"
            items.append(URLQueryItem(name: "channel", value: channel))
            if let network { items.append(URLQueryItem(name: "network", value: network)) }
        case .joinServer(let link):
            return link.appURL(scheme: scheme)
        case .irc(let link):
            return link.url
        case .catchUp(let reference):
            components.host = "catchup"
            if let reference { add(reference) }
        case .recap(let recap):
            components.host = "recap"
            if let conversation = recap.conversation { add(conversation) }
            if let network = recap.network { items.append(URLQueryItem(name: "network", value: network)) }
            if let person = recap.person { items.append(URLQueryItem(name: "person", value: person)) }
            if recap.span != .sinceUnread { items.append(URLQueryItem(name: "span", value: recap.span.linkValue)) }
        case .draft(let reference, let text):
            components.host = "draft"
            add(reference)
            items.append(URLQueryItem(name: "text", value: text))
        case .search(let query, let scope):
            components.host = "search"
            items.append(URLQueryItem(name: "q", value: query))
            switch scope {
            case .network(let network): items.append(URLQueryItem(name: "network", value: network))
            case .conversation(let reference): add(reference)
            case nil: break
            }
        }
        if !items.isEmpty { components.queryItems = items }
        // "#", "&" and "+" mean something in a URL's query: encode them.
        components.percentEncodedQuery = components.percentEncodedQuery?
            .replacingOccurrences(of: "+", with: "%2B")
            .replacingOccurrences(of: "#", with: "%23")
        return components.url
    }
}
