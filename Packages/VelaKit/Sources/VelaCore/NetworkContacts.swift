// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import VelaIRC
import VelaMedia

// Who to report to on a network, found when Report opens and never before:
// the channel's operators from its member list, and the network's staff
// from what its server says about itself (the ADMIN command's replies,
// asked for then, and the MOTD Vela already has), what Vela knows about
// the networks it offers, and what Discover heard from erkstats.info.
// Nothing is made up: what isn't found isn't shown.

/// Emails, links and help channels found in a server's ADMIN replies and
/// MOTD, best first.
nonisolated public struct NetworkContacts: Sendable, Equatable {
    /// An address found, with how likely it reaches the staff.
    public struct Email: Sendable, Equatable, Hashable {
        public var address: String
        /// Higher is likelier: an ADMIN reply, or a line about abuse,
        /// staff or support.
        public var score: Int

        public init(address: String, score: Int) {
            self.address = address
            self.score = score
        }
    }

    public var emails: [Email] = []
    public var websites: [URL] = []
    public var helpChannels: [String] = []

    public init(emails: [Email] = [], websites: [URL] = [], helpChannels: [String] = []) {
        self.emails = emails
        self.websites = websites
        self.helpChannels = helpChannels
    }

    public var isEmpty: Bool { emails.isEmpty && websites.isEmpty && helpChannels.isEmpty }

    // MARK: Reading what a server says

    /// Words that make a line likelier to say how to reach the staff, and
    /// how much likelier.
    static let keywords: [(word: String, weight: Int)] = [
        ("abuse", 6),
        ("staff", 4), ("support", 4), ("contact", 4), ("report", 4), ("oper", 4), ("opers", 4), ("operator", 4), ("operators", 4),
        ("help", 3), ("admin", 3), ("administrator", 3), ("email", 2), ("e-mail", 2), ("mail", 2),
    ]

    /// The contacts in `admin` (the ADMIN replies, in order) and `motd`
    /// (its lines, in order). `channelTypes`: the network's channel prefixes.
    public static func parse(admin: [String], motd: [String], channelTypes: Set<Character> = ["#"]) -> NetworkContacts {
        var emails: [String: (score: Int, order: Int)] = [:]
        var websites: [(url: URL, score: Int, order: Int)] = []
        var channels: [String] = []
        var order = 0
        let lines = admin.map { ($0, true) } + motd.map { ($0, false) }
        for (raw, isAdmin) in lines {
            let line = IRCFormatting.strip(raw)
            guard !line.isEmpty else { continue }
            let weight = keywordWeight(line)
            for address in self.emails(in: line) {
                order += 1
                let score = (isAdmin ? 10 : 1) + weight
                let key = address.lowercased()
                if let known = emails[key] {
                    emails[key] = (max(known.score, score), known.order)
                } else {
                    emails[key] = (score, order)
                }
            }
            for url in links(in: line) where !websites.contains(where: { $0.url == url }) {
                order += 1
                // A site's front page is likelier its home than a deep link.
                let front = url.path.isEmpty || url.path == "/" ? 1 : 0
                websites.append((url, (isAdmin ? 5 : 0) + weight + front, order))
            }
            if mentionsHelp(line) {
                for channel in self.channels(in: line, types: channelTypes) where !channels.contains(where: { $0.caseInsensitiveCompare(channel) == .orderedSame }) {
                    channels.append(channel)
                }
            }
        }
        let sortedEmails = emails
            .sorted { $0.value.score != $1.value.score ? $0.value.score > $1.value.score : $0.value.order < $1.value.order }
            .map { Email(address: $0.key, score: $0.value.score) }
        let sortedSites = websites
            .sorted { $0.score != $1.score ? $0.score > $1.score : $0.order < $1.order }
            .map(\.url)
        return NetworkContacts(emails: sortedEmails, websites: sortedSites, helpChannels: channels)
    }

    /// How much `line`'s words say it's about reaching the staff.
    static func keywordWeight(_ line: String) -> Int {
        let words = Set(line.lowercased().split { !$0.isLetter && $0 != "-" }.map(String.init))
        return keywords.reduce(0) { total, keyword in words.contains(keyword.word) ? max(total, keyword.weight) : total }
    }

    /// Whether `line` names a help or support channel.
    static func mentionsHelp(_ line: String) -> Bool {
        let words = Set(line.lowercased().split { !$0.isLetter }.map(String.init))
        return !words.isDisjoint(with: ["help", "support", "assistance", "questions"])
    }

    private static let emailPattern = try? NSRegularExpression(
        pattern: "[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+(?:\\.[A-Za-z0-9-]+)*\\.[A-Za-z]{2,24}",
        options: []
    )
    /// "staff [at] example [dot] org", as MOTDs sometimes write them.
    private static let atPattern = try? NSRegularExpression(pattern: "\\s*[\\[\\(\\{<]\\s*at\\s*[\\]\\)\\}>]\\s*", options: [.caseInsensitive])
    private static let dotPattern = try? NSRegularExpression(pattern: "\\s*[\\[\\(\\{<]\\s*dot\\s*[\\]\\)\\}>]\\s*", options: [.caseInsensitive])

    /// The email addresses in `line`, written plainly or as `x [at] y [dot] z`.
    static func emails(in line: String) -> [String] {
        guard let emailPattern else { return [] }
        var text = line
        for (pattern, replacement) in [(atPattern, "@"), (dotPattern, ".")] {
            guard let pattern else { continue }
            text = pattern.stringByReplacingMatches(in: text, range: NSRange(text.startIndex..., in: text), withTemplate: replacement)
        }
        guard text.contains("@") else { return [] }
        let notMail: Set<String> = ["png", "jpg", "jpeg", "gif", "webp", "svg"]
        return emailPattern.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { match in
            guard let range = Range(match.range, in: text) else { return nil }
            let address = String(text[range]).trimmingCharacters(in: CharacterSet(charactersIn: "."))
            let local = address.prefix { $0 != "@" }.lowercased()
            let tld = address.split(separator: ".").last.map { $0.lowercased() } ?? ""
            // No one reads these, and a mask isn't an address.
            guard !notMail.contains(tld), !["noreply", "no-reply", "donotreply", "do-not-reply"].contains(local) else { return nil }
            return address
        }
    }

    /// The web links in `line`.
    static func links(in line: String) -> [URL] {
        LinkDetector.links(in: line).map(\.url).filter { $0.scheme == "http" || $0.scheme == "https" }
    }

    /// The channel names in `line` ("#help", "#libera"), without the
    /// punctuation around them.
    static func channels(in line: String, types: Set<Character>) -> [String] {
        var found: [String] = []
        for word in line.split(whereSeparator: \.isWhitespace) {
            var token = Substring(word)
            while let first = token.first, "([{<\"'".contains(first) { token = token.dropFirst() }
            guard let first = token.first, types.contains(first) else { continue }
            while let last = token.last, ".,:;!?)]}>\"'".contains(last) { token = token.dropLast() }
            let name = String(token)
            guard name.count > 1, name.count <= 50, !name.contains("@"),
                  name.dropFirst().contains(where: { $0.isLetter || $0.isNumber })
            else { continue }
            found.append(name)
        }
        return found
    }
}

// MARK: Networks Vela offers

/// What the networks Vela offers when adding one publish about reaching
/// their staff, on their own websites.
nonisolated enum KnownNetworks {
    static let all: [(hostSuffix: String, website: String, helpChannel: String?)] = [
        ("libera.chat", "https://libera.chat", "#libera"),
        ("oftc.net", "https://www.oftc.net", "#oftc"),
        ("hackint.org", "https://hackint.org", "#hackint"),
        ("rizon.net", "https://rizon.net", nil),
        ("efnet.org", "https://www.efnet.org", nil),
        ("ergo.chat", "https://ergo.chat", nil),
    ]

    /// The entry for any of `hosts` (the address Vela connects to, or the
    /// server's own name).
    static func entry(for hosts: [String]) -> (website: URL?, helpChannel: String?)? {
        for host in hosts.map({ $0.lowercased() }) {
            if let entry = all.first(where: { host == $0.hostSuffix || host.hasSuffix(".\($0.hostSuffix)") }) {
                return (URL(string: entry.website), entry.helpChannel)
            }
        }
        return nil
    }
}

// MARK: What Report shows

/// Who Report offers to reach, in the order it shows them.
nonisolated public struct ReportContacts: Sendable, Equatable {
    public var networkName: String
    /// The channel's operators who are there, highest rank first (none for
    /// a private conversation).
    public var operators: [String] = []
    /// The network staff's addresses, best first.
    public var emails: [String] = []
    public var website: URL?
    public var helpChannel: String?

    public init(networkName: String, operators: [String] = [], emails: [String] = [], website: URL? = nil, helpChannel: String? = nil) {
        self.networkName = networkName
        self.operators = operators
        self.emails = emails
        self.website = website
        self.helpChannel = helpChannel
    }

    public var isEmpty: Bool { operators.isEmpty && emails.isEmpty && website == nil && helpChannel == nil }
}

extension NetworkSession {
    /// The latest MOTD: as it arrived, or from the server buffer.
    public var motdLines: [String] {
        if !motd.isEmpty { return motd }
        return serverBuffer.lines.filter { $0.kind == .motd }.suffix(NetworkSession.motdLimit).map(\.text)
    }

    /// How many MOTD lines are kept.
    static let motdLimit = 400

    /// The channel's operators who are in it now, but not you: ops and
    /// higher ranks (`~`, `&`, `@`), highest first, then by nick.
    public func channelOperators(in buffer: BufferModel) -> [String] {
        guard buffer.kind == .channel else { return [] }
        let ranks = isupport.prefixModes
        guard let op = ranks.firstIndex(of: "o") else { return [] }
        let privileges = ChannelPrivileges(ranks: ranks, ownModes: [])
        return buffer.members
            .compactMap { member -> (nick: String, rank: Int)? in
                guard !isSelf(member.nick) else { return nil }
                let rank = privileges.topRank(of: ChannelPrivileges.modes(forSymbols: member.prefixes, isupport: isupport))
                return rank <= op ? (member.nick, rank) : nil
            }
            .sorted { $0.rank != $1.rank ? $0.rank < $1.rank : $0.nick.localizedCaseInsensitiveCompare($1.nick) == .orderedAscending }
            .map(\.nick)
    }

    // MARK: ADMIN

    /// Asks the server who runs it (IRC `ADMIN`), once per session, only
    /// when Report opens. The replies land in ``adminInfo`` as they come;
    /// this returns when the last one does, or after `timeout`.
    public func askForAdminInfo(timeout: Duration = .seconds(4)) async {
        switch adminInfoState {
        case .answered: return
        case .asking:
            await withCheckedContinuation { adminWaiters.append($0) }
            return
        case .notAsked:
            break
        }
        guard isConnected else { return }
        adminInfoState = .asking
        adminInfo = []
        send(IRCMessage(command: "ADMIN"))
        let timer = Task { [weak self] in
            try? await Task.sleep(for: timeout)
            guard !Task.isCancelled else { return }
            self?.finishAdminInfo()
        }
        await withCheckedContinuation { adminWaiters.append($0) }
        timer.cancel()
    }

    /// Takes an ADMIN reply while one is awaited: true when it was one,
    /// so it isn't shown in the server console.
    func handleAdminReply(_ command: String, _ params: [String]) -> Bool {
        guard adminInfoState == .asking else { return false }
        switch command {
        case "256", "257", "258":   // RPL_ADMINME, RPL_ADMINLOC1, RPL_ADMINLOC2
            if let text = params.last, !text.isEmpty { adminInfo.append(text) }
            return true
        case "259":                 // RPL_ADMINEMAIL, the last
            if let text = params.last, !text.isEmpty { adminInfo.append(text) }
            finishAdminInfo()
            return true
        case "402":                 // ERR_NOSUCHSERVER
            finishAdminInfo()
            return true
        case "421" where params.first?.uppercased() == "ADMIN":   // ERR_UNKNOWNCOMMAND
            finishAdminInfo()
            return true
        default:
            return false
        }
    }

    private func finishAdminInfo() {
        guard adminInfoState == .asking else { return }
        adminInfoState = .answered
        let waiters = adminWaiters
        adminWaiters.removeAll()
        for waiter in waiters { waiter.resume() }
    }

    /// Notes a MOTD line as it arrives (375 starts one, 422 says there's none).
    func noteMOTD(_ command: String, _ text: String) {
        switch command {
        case "375", "422": motd = command == "375" ? [text] : []
        case "372": if motd.count < Self.motdLimit { motd.append(text) }
        default: break
        }
    }
}

/// Where asking the server who runs it stands (``NetworkSession/adminInfo``).
nonisolated public enum AdminInfoState: Sendable, Equatable {
    case notAsked
    case asking
    /// Answered, or gave up waiting: kept for the session.
    case answered
}

extension AppModel {
    /// Who Report offers to reach for `buffer` on `session`, from what's
    /// known now: the channel's operators; the staff's addresses and the
    /// links and help channels in the ADMIN replies and MOTD; the website
    /// and help channel of a network Vela offers; a website erkstats.info
    /// gave Discover. Asks nothing itself (``NetworkSession/askForAdminInfo(timeout:)``).
    public func reportContacts(for session: NetworkSession, in buffer: BufferModel) -> ReportContacts {
        let found = NetworkContacts.parse(admin: session.adminInfo, motd: session.motdLines, channelTypes: session.isupport.channelTypes)
        let known = KnownNetworks.entry(for: [session.config.host, session.serverName].compactMap { $0 })
        return ReportContacts(
            networkName: session.displayName,
            operators: session.channelOperators(in: buffer),
            emails: found.emails.map(\.address),
            website: known?.website ?? discovery.knownWebsite(for: session) ?? found.websites.first,
            helpChannel: known?.helpChannel ?? found.helpChannels.first
        )
    }
}
