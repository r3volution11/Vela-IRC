// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation

/// The message format the Custom layout uses (`chat.customFormat`): one of
/// Vela's, or your own templates (`custom`: `chat.messageTemplate`,
/// `chat.actionTemplate` and `chat.noticeTemplate`).
public enum CustomMessageFormat: String, Codable, Sendable, CaseIterable, SettingValueConvertible {
    /// `<nick> [time]`, then the message on the line below.
    case nameAbove
    /// `(time) nick: message`, as instant messengers write it.
    case instantMessage
    /// `<nick> message`, the time small after the last word.
    case timeAfter
    /// `[2026-12-20 14:02:09] <nick> message`: a date on every message,
    /// as a log file has, for reading back through days of history.
    case logFile
    /// Your own templates.
    case custom

    /// Vela's formats, in the order they're offered.
    public static let builtIn: [CustomMessageFormat] = [.nameAbove, .instantMessage, .timeAfter, .logFile]

    /// "Name Above".
    public var title: String {
        switch self {
        case .nameAbove: "Name Above"
        case .instantMessage: "Instant Message"
        case .timeAfter: "Time After the Text"
        case .logFile: "Log File"
        case .custom: "Your Own"
        }
    }

    /// How it reads, for the format menu.
    public var example: String {
        switch self {
        case .nameAbove: "<alice> [9:41], the message below"
        case .instantMessage: "(9:41) alice: message"
        case .timeAfter: "<alice> message 9:41"
        case .logFile: "[2026-12-20 09:41:07] <alice> message"
        case .custom: "Templates you write"
        }
    }

    /// The templates for a message, an action and a notice; nil for
    /// `custom`, whose are in settings.
    public var templates: MessageTemplateSources? {
        switch self {
        case .nameAbove:
            MessageTemplateSources(
                message: "<{nick}> [{time}]<br>{text}",
                action: "* {nick} [{time}]<br>{text}",
                notice: "-{nick}- [{time}]<br>{text}"
            )
        case .instantMessage:
            MessageTemplateSources(
                message: "({time}) **{nick}<span class=\"nick\">:</span>** {text}",
                action: "({time}) * {nick} {text}",
                notice: "({time}) -{nick}- {text}"
            )
        case .timeAfter:
            MessageTemplateSources(
                message: "<{nick}> {text} <small>{time}</small>",
                action: "* {nick} {text} <small>{time}</small>",
                notice: "-{nick}- {text} <small>{time}</small>"
            )
        case .logFile:
            MessageTemplateSources(
                message: "[{time:yyyy-MM-dd HH:mm:ss}] <{nick}> {text}",
                action: "[{time:yyyy-MM-dd HH:mm:ss}] * {nick} {text}",
                notice: "[{time:yyyy-MM-dd HH:mm:ss}] -{nick}- {text}"
            )
        case .custom:
            nil
        }
    }

    /// The format a template falls back to when it has a problem.
    public static let fallback = CustomMessageFormat.nameAbove
}

/// The three kinds of message a format has a template for.
public enum MessageTemplateKind: String, CaseIterable, Hashable, Sendable {
    case message, action, notice

    /// "Message", "Action", "Notice".
    public var title: String {
        switch self {
        case .message: "Message"
        case .action: "Action"
        case .notice: "Notice"
        }
    }

    /// The setting that holds this kind's own template, for
    /// `chat.customFormat` custom.
    public var settingKey: SettingKey<String> {
        switch self {
        case .message: .chatMessageTemplate
        case .action: .chatActionTemplate
        case .notice: .chatNoticeTemplate
        }
    }
}

/// A format's templates as written.
public struct MessageTemplateSources: Hashable, Sendable {
    public var message: String
    /// Empty: actions use the message template.
    public var action: String
    /// Empty: notices use the message template.
    public var notice: String

    public init(message: String, action: String = "", notice: String = "") {
        self.message = message
        self.action = action
        self.notice = notice
    }

    public subscript(kind: MessageTemplateKind) -> String {
        get {
            switch kind {
            case .message: message
            case .action: action
            case .notice: notice
            }
        }
        set {
            switch kind {
            case .message: message = newValue
            case .action: action = newValue
            case .notice: notice = newValue
            }
        }
    }
}

/// The three templates the Custom layout draws with, parsed, and what was
/// wrong with any that fell back.
public struct MessageTemplateSet: Hashable, Sendable {
    public var message: MessageTemplate
    public var action: MessageTemplate
    public var notice: MessageTemplate
    /// The templates that had a problem, and drew the fallback format's
    /// instead (`CustomMessageFormat.fallback`).
    public var problems: [MessageTemplateKind: MessageTemplateProblem] = [:]

    public subscript(kind: MessageTemplateKind) -> MessageTemplate {
        switch kind {
        case .message: message
        case .action: action
        case .notice: notice
        }
    }

    /// Whether any of the three has `kind`: `{mode}` and `{account}` are
    /// looked up for a row only when one does.
    public func contains(_ kind: MessageTemplate.FieldKind) -> Bool {
        message.contains(kind) || action.contains(kind) || notice.contains(kind)
    }

    /// The fallback format's templates, which always parse.
    public static let fallback = MessageTemplateSet(sources: CustomMessageFormat.fallback.templates!)

    /// `sources` parsed. An empty action or notice template uses the
    /// message template; one with a problem uses the fallback format's
    /// template of its kind, and says why in ``problems``.
    public init(sources: MessageTemplateSources) {
        let fallbackSources = CustomMessageFormat.fallback.templates!
        var problems: [MessageTemplateKind: MessageTemplateProblem] = [:]
        func parsed(_ kind: MessageTemplateKind, _ source: String) -> MessageTemplate {
            switch MessageTemplate.parse(source) {
            case .success(let template):
                return template
            case .failure(let problem):
                problems[kind] = problem
                // The fallback's own templates parse (tested), so this ends.
                return MessageTemplate(fallbackSources[kind]) ?? MessageTemplate(segments: [.field(.text, .plain)])
            }
        }
        let message = parsed(.message, sources.message)
        // An empty action or notice template draws like a message: the
        // message template, or when that fell back, the fallback's own
        // template of the kind (so an action still reads "* bob").
        func following(_ kind: MessageTemplateKind) -> MessageTemplate {
            let source = sources[kind]
            guard source.allSatisfy(\.isWhitespace) else { return parsed(kind, source) }
            return problems[.message] == nil ? message : MessageTemplate(fallbackSources[kind]) ?? message
        }
        self.message = message
        action = following(.action)
        notice = following(.notice)
        self.problems = problems
    }

    /// The templates `format` draws with: its own, or for `custom`,
    /// `custom`'s.
    public init(format: CustomMessageFormat, custom: MessageTemplateSources) {
        self.init(sources: format.templates ?? custom)
    }
}
