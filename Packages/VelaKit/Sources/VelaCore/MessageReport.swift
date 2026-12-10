// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import VelaIRC

// Report: Vela works like a web browser here. It doesn't run IRC networks
// and can't remove anyone from one; each network's staff and each
// channel's operators decide who takes part. So Report helps you reach
// them: the channel's operators, the network's staff by email (from the
// server's ADMIN replies and its MOTD, asked for only when Report opens),
// its website and its help channel (NetworkContacts.swift). The email is a
// draft in your own email app, to the address you choose, with what's
// reported filled in; Vela sends nothing and collects no reports.

/// What a report says: who, what they wrote, where and when, as an email
/// (``subject`` and ``body``) to the address you choose.
nonisolated public struct MessageReport: Sendable, Equatable, Identifiable {
    /// Vela's own support, for problems with Vela itself, never reports.
    public static let velaSupportAddress = "support@velairc.app"
    /// How many of someone's lines a report about them quotes.
    public static let personLineLimit = 5

    public enum Kind: Sendable, Equatable {
        /// One message.
        case message
        /// A person, with their latest lines in the conversation.
        case person
    }

    /// One reported line.
    public struct Line: Sendable, Equatable {
        public var time: Date
        public var text: String
        public var isAction: Bool

        public init(time: Date, text: String, isAction: Bool = false) {
            self.time = time
            self.text = text
            self.isAction = isAction
        }
    }

    public let id: UUID
    public var kind: Kind
    public var nick: String
    /// `user@host`, when known.
    public var userHost: String?
    /// Their services account, when the server said.
    public var account: String?
    /// The channel, or the person a private conversation is with.
    public var conversation: String
    public var isChannel: Bool
    public var networkName: String
    /// The address Vela connects to for the network.
    public var serverHost: String
    /// The reported message, or the person's latest lines here, oldest
    /// first. Formatting codes removed.
    public var lines: [Line]
    public var reportedAt: Date
    /// The reported message, for Hide This Message afterwards.
    public var line: ChatLine?

    public init(
        id: UUID = UUID(),
        kind: Kind,
        nick: String,
        userHost: String? = nil,
        account: String? = nil,
        conversation: String,
        isChannel: Bool,
        networkName: String,
        serverHost: String,
        lines: [Line],
        reportedAt: Date = Date(),
        line: ChatLine? = nil
    ) {
        self.id = id
        self.kind = kind
        self.nick = nick
        self.userHost = userHost
        self.account = account
        self.conversation = conversation
        self.isChannel = isChannel
        self.networkName = networkName
        self.serverHost = serverHost
        self.lines = lines
        self.reportedAt = reportedAt
        self.line = line
    }

    // MARK: The email

    /// "Report: message from wren in #vela on Libera.Chat", "Report: wren on
    /// Libera.Chat".
    public var subject: String {
        switch kind {
        case .message:
            let place = isChannel ? " in \(conversation)" : ""
            return "Report: message from \(nick)\(place) on \(networkName)"
        case .person:
            return "Report: \(nick) on \(networkName)"
        }
    }

    /// The line the reporter fills in, at the top of the body.
    public static let reasonPrompt = "What's wrong? (Please say in a sentence or two.)"

    /// The email's text: a line for the reporter to say what's wrong, then
    /// what Vela filled in.
    public var body: String {
        var text = "\(Self.reasonPrompt)\n\n\n"
        text += "— Details —\n"
        text += "Reported: \(kind == .message ? "a message from \(nick)" : nick)\n"
        text += "Nick: \(nick)\n"
        text += "User@host: \(userHost ?? "unknown")\n"
        if let account { text += "Account: \(account)\n" }
        text += isChannel ? "Channel: \(conversation)\n" : "Conversation: private, with \(conversation)\n"
        text += "Network: \(networkName)\n"
        text += "Server: \(serverHost)\n"
        if kind == .message, let line = lines.first {
            text += "Time (UTC): \(Self.utc(line.time))\n"
        }
        text += "Reported (UTC): \(Self.utc(reportedAt))\n"
        text += "\n"
        switch kind {
        case .message:
            text += "Message:\n"
        case .person:
            text += lines.isEmpty
                ? "Their messages: none in this conversation.\n"
                : "Their latest messages in this conversation:\n"
        }
        for line in lines {
            let said = line.isAction ? "* \(nick) \(line.text)" : "<\(nick)> \(line.text)"
            text += "[\(Self.utc(line.time))] \(said)\n"
        }
        return text
    }

    /// The report as copied: who it's for, its subject and its body.
    public func copyText(to address: String?) -> String {
        var text = address.map { "To: \($0)\n" } ?? ""
        text += "Subject: \(subject)\n\n"
        return text + body
    }

    /// A `mailto:` link to `address` with the subject and body, for when no
    /// mail composer can be shown in Vela.
    public func mailtoURL(to address: String) -> URL? {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        func encode(_ text: String) -> String {
            // RFC 6068: line breaks are CRLF.
            text.replacingOccurrences(of: "\n", with: "\r\n").addingPercentEncoding(withAllowedCharacters: allowed) ?? ""
        }
        var recipient = CharacterSet.alphanumerics
        recipient.insert(charactersIn: "-._~+@")
        let to = address.addingPercentEncoding(withAllowedCharacters: recipient) ?? address
        return URL(string: "mailto:\(to)?subject=\(encode(subject))&body=\(encode(body))")
    }

    /// "2026-12-08 14:03:11 UTC".
    public static func utc(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return formatter.string(from: date) + " UTC"
    }
}

// MARK: Making reports

extension NetworkSession {
    /// A report about `line` in `buffer`. A demo's reports are made at its
    /// time (`DemoClock`), after its sample lines.
    public func report(_ line: ChatLine, in buffer: BufferModel, now: Date = DemoClock.now) -> MessageReport {
        let nick = line.nick ?? ""
        return MessageReport(
            kind: .message,
            nick: nick,
            userHost: line.userHost ?? knownUserHost(of: nick),
            account: line.account,
            conversation: buffer.name,
            isChannel: buffer.kind == .channel,
            networkName: displayName,
            serverHost: config.host,
            lines: [Self.reportedLine(line)],
            reportedAt: now,
            line: line
        )
    }

    /// A report about `nick`, with their latest lines in `buffer` (at most
    /// ``MessageReport/personLineLimit``).
    public func report(nick: String, userHost: String? = nil, in buffer: BufferModel, now: Date = DemoClock.now) -> MessageReport {
        let mapping = isupport.caseMapping
        let theirs = buffer.lines.lazy.reversed()
            .filter { $0.kind.isConversation && !$0.isRedacted && !$0.isSelf && $0.nick.map { mapping.equal($0, nick) } == true }
            .prefix(MessageReport.personLineLimit)
        let latest = Array(theirs.reversed())
        return MessageReport(
            kind: .person,
            nick: nick,
            userHost: userHost ?? latest.last?.userHost ?? knownUserHost(of: nick),
            account: latest.last?.account,
            conversation: buffer.name,
            isChannel: buffer.kind == .channel,
            networkName: displayName,
            serverHost: config.host,
            lines: latest.map(Self.reportedLine),
            reportedAt: now
        )
    }

    private static func reportedLine(_ line: ChatLine) -> MessageReport.Line {
        MessageReport.Line(time: line.time, text: IRCFormatting.strip(line.text), isAction: line.kind == .action)
    }
}
