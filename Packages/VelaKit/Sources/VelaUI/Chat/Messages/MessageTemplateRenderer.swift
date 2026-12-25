// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI
import VelaCore
import VelaStore
import VelaTheme

// The custom layout's messages: the format's text before and after the
// message. What's on the message's own line is drawn in one `Text` with
// it, as classic draws its `<nick> `; lines before and after it (Name
// Above's `<alice> [9:41]`) are texts of their own, as Modern's header is.
// So the message's text never holds a line break, which would restart
// `Text.Layout`'s character offsets and confuse the word and link lookups
// (`LinkPointerText`).
//
// What it costs per row: a lookup of the templates resolved for the
// current style and theme (made once when one of them changes), then for
// each field a run of text with attributes made in advance (the nick, the
// time formatted once, as classic does), and the format's text, built
// once, appended. The message's own rendering comes from
// `MessageTextCache`, untouched. No view, formatter, Markdown or HTML
// parsing per row. With `{mode}` or `{account}`, the row reads the status
// and account its line came with, and looks its sender up in the
// channel's members, once by case-folded nick, only for what the line
// didn't record (`MessageListController.sender(of:)`): never a search of
// the list.
//
// What people send never goes through a parser: the nick and the account
// go in as plain strings, the time is Vela's, and `{text}` is the message
// as `MessageTextRenderer` drew it.
//
// A format with a nick width (`<{nick:10}> {text}`) draws the message's
// line in columns instead (`NickColumnLine`): what's before the nick's
// word, the word in a cell of its own, and the text, which wraps under
// itself. The cell's width is measured once per resolution, with the time
// at its widest (`NickColumnMetrics`), never per row; a row builds the
// same runs, cut in three, and SwiftUI cuts a long nick short.

/// A template with its fonts and colors worked out for one style and theme:
/// text ready to append, and the attributes each field is drawn in.
struct ResolvedMessageTemplate {
    enum Piece {
        /// The format's own text. `nickColored`: drawn in the sender's nick
        /// color (`<span class="nick">`), given per row.
        case literal(AttributedString, nickColored: Bool)
        case nick(AttributeContainer, nickColored: Bool)
        /// The sender's status prefix (`@`), drawn like the nick.
        case mode(AttributeContainer, nickColored: Bool)
        case account(AttributeContainer, nickColored: Bool)
        /// The time, in `formatter`'s pattern (`{time:HH:mm:ss}`) or chat's.
        case time(AttributeContainer, formatter: DateFormatter?)
    }

    /// The lines before the message's, joined by line breaks.
    var header: [Piece] = []
    /// Before `{text}`, on its line.
    var prefix: [Piece] = []
    /// After it, on its line.
    var suffix: [Piece] = []
    /// The lines after the message's.
    var footer: [Piece] = []
    /// With a nick width, the message's line before the text, in columns;
    /// `prefix` is then only what's between the nick's word and the text.
    var column: Column?

    /// The message's line in a format with a nick width: `[{time}] ` (the
    /// lead), `<` and the nick (the cell), and `>` (the closing).
    struct Column {
        var lead: [Piece]
        var cell: [Piece]
        var closing: [Piece]
        var metrics: NickColumnMetrics
    }

    /// Whether the header has the nick, so it opens the user menu.
    var headerHasNick: Bool {
        header.contains { if case .nick = $0 { true } else { false } }
    }
}

/// The pieces of a custom-layout message around its text: the lines
/// before and after its own, and the text either side of it on its line.
struct MessageTemplateParts {
    var header: AttributedString?
    /// Before the text on its line; with a nick width, nil (it's in
    /// `column`).
    var prefix: AttributedString?
    var suffix: AttributedString?
    var footer: AttributedString?
    var headerHasNick = false
    /// With a nick width, the message's line before the text, in columns.
    var column: NickColumnParts?

    /// All of it around `message`, as one text, for previews (which
    /// don't look words up), and what they read to VoiceOver: a nick cut
    /// short in its column is whole here.
    func composed(with message: AttributedString) -> AttributedString {
        var result = AttributedString()
        if let header { result.append(header + AttributedString("\n")) }
        if let column { result.append(column.composed) }
        if let prefix { result.append(prefix) }
        result.append(message)
        if let suffix { result.append(suffix) }
        if let footer { result.append(AttributedString("\n") + footer) }
        return result
    }
}

/// What a custom-layout row's `{mode}` and `{account}` show of its sender,
/// looked up when the format has them (`MessageListController.sender(of:)`).
struct MessageSender: Equatable {
    /// Their highest status prefix in the channel (`@`) when the message
    /// came, or now when it didn't record one; or "".
    var mode = ""
    /// That status said as a word, for VoiceOver ("operator"), as the
    /// member list says it.
    var rank: String?
    /// The account they're logged in to, when it's known.
    var account: String?

    static let unknown = MessageSender()
}

@MainActor
enum MessageTemplateRenderer {
    /// The kind of template `line` draws with.
    static func kind(of line: ChatLine) -> MessageTemplateKind {
        switch line.kind {
        case .action: .action
        case .notice: .notice
        default: .message
        }
    }

    /// The format's text around `line`'s message, in `buffer`'s nick
    /// colors, with what's known of its `sender`.
    static func parts(for line: ChatLine, sender: MessageSender = .unknown, buffer: BufferModel?, style: ChatStyle, theme: ResolvedTheme) -> MessageTemplateParts {
        parts(
            kind: kind(of: line), nick: line.nick, mode: sender.mode, account: sender.account, time: line.time,
            nickColor: theme.nickDisplayColor(line.nick, isSelf: line.isSelf, colorNicks: style.colorNicks, in: buffer),
            templates: style.customTemplates, style: style, theme: theme
        )
    }

    /// The format's text around a message: `templates[kind]` filled with
    /// `nick`, `mode`, `account` and `time`. `nickColor` is asked for only
    /// when the format shows the nick (or the mode, drawn like it). An
    /// `account` that's nil or empty goes with the text stuck to it.
    static func parts(
        kind: MessageTemplateKind,
        nick: String?,
        mode: String = "",
        account: String? = nil,
        time: Date,
        nickColor: @autoclosure () -> Color,
        templates: MessageTemplateSet,
        style: ChatStyle,
        theme: ResolvedTheme
    ) -> MessageTemplateParts {
        let nick = nick ?? ""
        let account = account ?? ""
        let resolved = self.resolved(kind: kind, hasNick: !nick.isEmpty, hasAccount: !account.isEmpty, templates: templates, style: style, theme: theme)
        var color: Color?
        func nickColorOnce() -> Color {
            if let color { return color }
            let made = nickColor()
            color = made
            return made
        }
        func build(_ pieces: [ResolvedMessageTemplate.Piece]) -> AttributedString? {
            guard !pieces.isEmpty else { return nil }
            var result = AttributedString()
            for piece in pieces {
                switch piece {
                case .literal(let text, let nickColored):
                    if nickColored {
                        var colored = text
                        colored.foregroundColor = nickColorOnce()
                        result.append(colored)
                    } else {
                        result.append(text)
                    }
                case .nick(let attributes, let nickColored):
                    var run = AttributedString(nick, attributes: attributes)
                    if nickColored { run.foregroundColor = nickColorOnce() }
                    result.append(run)
                case .mode(let attributes, let nickColored):
                    guard !mode.isEmpty else { continue }
                    var run = AttributedString(mode, attributes: attributes)
                    if nickColored { run.foregroundColor = nickColorOnce() }
                    result.append(run)
                case .account(let attributes, let nickColored):
                    var run = AttributedString(account, attributes: attributes)
                    if nickColored { run.foregroundColor = nickColorOnce() }
                    result.append(run)
                case .time(let attributes, let formatter):
                    let text = formatter?.string(from: time) ?? style.timestamp(time)
                    result.append(AttributedString(text, attributes: attributes))
                }
            }
            return result
        }
        var column: NickColumnParts?
        if let resolvedColumn = resolved.column {
            // A line without a nick keeps the column, empty, so its text
            // still lines up; the nick's brackets and mode go with it.
            let cell = nick.isEmpty ? nil : build(resolvedColumn.cell)
            let closing = nick.isEmpty ? nil : build(resolvedColumn.closing)
            let gap = build(resolved.prefix)
            let after: AttributedString? = switch (closing, gap) {
            case (nil, nil): nil
            case (let closing?, nil): closing
            case (nil, let gap?): gap
            case (let closing?, let gap?): closing + gap
            }
            column = NickColumnParts(lead: build(resolvedColumn.lead), cell: cell, after: after, metrics: resolvedColumn.metrics)
        }
        return MessageTemplateParts(
            header: build(resolved.header), prefix: column == nil ? build(resolved.prefix) : nil, suffix: build(resolved.suffix),
            footer: build(resolved.footer), headerHasNick: resolved.headerHasNick, column: column
        )
    }

    /// Whether the custom layout's message format puts the message on a
    /// line below its name (as Name Above does), for the avatar's size.
    static func hasLineBreak(style: ChatStyle) -> Bool {
        style.customTemplates.message.segments.contains(.lineBreak)
    }

    // MARK: Resolving

    /// What a resolution depends on besides the variant: the templates,
    /// the theme and the fonts. An unchanged theme compares cheaply, as
    /// `MessageTextPalette.cached` relies on.
    private struct Inputs: Equatable {
        var templates: MessageTemplateSet
        var theme: ResolvedTheme
        var fontFamily: String
        var fontSize: Double
        var monospace: Bool
        var monospaceFontFamily: String
        var timestampPattern: String
        var timestampLocaleIdentifier: String
    }

    private struct Variant: Hashable {
        var kind: MessageTemplateKind
        var showsTime: Bool
        var hasNick: Bool
        var hasAccount: Bool
    }

    private final class Entry {
        let inputs: Inputs
        var variants: [Variant: ResolvedMessageTemplate] = [:]
        init(inputs: Inputs) { self.inputs = inputs }
    }

    /// The last few resolutions, newest first: the list's, and while the
    /// format editor is open, its draft's beside them.
    private static var entries: [Entry] = []

    static func resolved(kind: MessageTemplateKind, hasNick: Bool, hasAccount: Bool = true, templates: MessageTemplateSet, style: ChatStyle, theme: ResolvedTheme) -> ResolvedMessageTemplate {
        let inputs = Inputs(
            templates: templates, theme: theme, fontFamily: style.fontFamily, fontSize: style.fontSize,
            monospace: style.monospace, monospaceFontFamily: style.monospaceFontFamily,
            timestampPattern: style.timestampPattern, timestampLocaleIdentifier: style.timestampLocaleIdentifier
        )
        let entry: Entry
        if let first = entries.first, first.inputs == inputs {
            entry = first
        } else if let index = entries.firstIndex(where: { $0.inputs == inputs }) {
            entry = entries.remove(at: index)
            entries.insert(entry, at: 0)
        } else {
            entry = Entry(inputs: inputs)
            entries.insert(entry, at: 0)
            if entries.count > 3 { entries.removeLast() }
        }
        let variant = Variant(kind: kind, showsTime: style.showTimestamps, hasNick: hasNick, hasAccount: hasAccount)
        if let made = entry.variants[variant] { return made }
        var template = templates[kind]
        if !variant.showsTime {
            template = template.removing(.time)
        } else if TimestampFormat.isBracketed(style.timestamp(Self.sampleTime)) {
            // A timestamp format with brackets of its own (`[HH:mm:ss]`):
            // `[{time}]` doesn't draw them twice, as Classic doesn't.
            template = template.unbracketingTime()
        }
        // A format with a nick width keeps its column on a line without a
        // nick (`parts`), so the text still lines up.
        if !variant.hasNick, template.nickWidth == nil { template = template.removing(.nick) }
        if !variant.hasAccount { template = template.removing(.account) }
        let made = resolve(template, kind: kind, style: style, theme: theme)
        entry.variants[variant] = made
        return made
    }

    /// A time to see whether chat's format brackets its times: once per
    /// resolution, never per row.
    private static let sampleTime = Date(timeIntervalSinceReferenceDate: 0)

    /// `template`'s pieces with their fonts and colors.
    static func resolve(_ template: MessageTemplate, kind: MessageTemplateKind, style: ChatStyle, theme: ResolvedTheme) -> ResolvedMessageTemplate {
        var resolved = ResolvedMessageTemplate()
        enum Place { case header, prefix, suffix, footer }
        var place = Place.prefix
        /// Pattern formatters, one per pattern in the template.
        var formatters: [String: DateFormatter] = [:]
        func formatter(_ pattern: String?) -> DateFormatter? {
            guard let pattern else { return nil }
            let made = formatters[pattern] ?? TimestampFormat.formatter(pattern: pattern, locale: Locale(identifier: style.timestampLocaleIdentifier))
            formatters[pattern] = made
            return made
        }
        let (breakAttributes, _) = Self.attributes(.plain, role: .literal, kind: kind, style: style, theme: theme)
        let lineBreak = ResolvedMessageTemplate.Piece.literal(AttributedString("\n", attributes: breakAttributes), nickColored: false)
        func append(_ piece: ResolvedMessageTemplate.Piece, to pieces: inout [ResolvedMessageTemplate.Piece]) {
            // The format's text merges with the text before it.
            if case .literal(let text, let colored) = piece,
               case .literal(let last, let lastColored)? = pieces.last, lastColored == colored {
                pieces[pieces.count - 1] = .literal(last + text, nickColored: colored)
            } else {
                pieces.append(piece)
            }
        }
        func add(_ piece: ResolvedMessageTemplate.Piece) {
            switch place {
            case .header: append(piece, to: &resolved.header)
            case .prefix: append(piece, to: &resolved.prefix)
            case .suffix: append(piece, to: &resolved.suffix)
            case .footer: append(piece, to: &resolved.footer)
            }
        }
        /// A segment's piece; nil for `{text}` and line breaks.
        func piece(_ segment: MessageTemplate.Segment) -> ResolvedMessageTemplate.Piece? {
            switch segment {
            case .literal(let text, let segmentStyle):
                let (attributes, colored) = Self.attributes(segmentStyle, role: .literal, kind: kind, style: style, theme: theme)
                return .literal(AttributedString(text, attributes: attributes), nickColored: colored)
            case .lineBreak, .field(.text, _):
                return nil
            case .field(.nick, let segmentStyle):
                let (attributes, colored) = Self.attributes(segmentStyle, role: .nick, kind: kind, style: style, theme: theme)
                return .nick(attributes, nickColored: colored)
            case .field(.mode, let segmentStyle):
                let (attributes, colored) = Self.attributes(segmentStyle, role: .mode, kind: kind, style: style, theme: theme)
                return .mode(attributes, nickColored: colored)
            case .field(.account, let segmentStyle):
                let (attributes, colored) = Self.attributes(segmentStyle, role: .account, kind: kind, style: style, theme: theme)
                return .account(attributes, nickColored: colored)
            case .field(.time(let pattern), let segmentStyle):
                let (attributes, _) = Self.attributes(segmentStyle, role: .time, kind: kind, style: style, theme: theme)
                return .time(attributes, formatter: formatter(pattern))
            }
        }
        func pieces(_ segments: [MessageTemplate.Segment]) -> [ResolvedMessageTemplate.Piece] {
            var made: [ResolvedMessageTemplate.Piece] = []
            for segment in segments {
                if let piece = piece(segment) { append(piece, to: &made) }
            }
            return made
        }

        // With a nick width, the message's line up to the text is drawn in
        // columns, and the lines around it as they always are.
        var segments = template.segments
        let column = template.nickColumn
        if let column, let text = segments.firstIndex(where: { if case .field(.text, _) = $0 { true } else { false } }) {
            let lineStart = segments[..<text].lastIndex(of: .lineBreak).map { $0 + 1 } ?? 0
            segments.removeSubrange(lineStart..<text)
            let nick = MessageTemplate.Segment.field(.nick(width: column.width), column.nickStyle)
            resolved.column = ResolvedMessageTemplate.Column(
                lead: pieces(column.lead),
                cell: pieces(column.opening + [nick]),
                closing: pieces(column.closing),
                metrics: NickColumnMetrics(column: column, style: style, formatter: formatter)
            )
        }
        var footerStarted = false
        for segment in segments {
            switch segment {
            case .lineBreak:
                switch place {
                case .header, .prefix:
                    // What came before on the message's line was a line of
                    // the header.
                    if !resolved.header.isEmpty, !resolved.prefix.isEmpty { append(lineBreak, to: &resolved.header) }
                    for piece in resolved.prefix { append(piece, to: &resolved.header) }
                    resolved.prefix = []
                    place = .prefix
                case .suffix, .footer:
                    if footerStarted { append(lineBreak, to: &resolved.footer) }
                    footerStarted = true
                    place = .footer
                }
            case .field(.text, _):
                // Markup around the message is left out: it keeps its own
                // formatting, links and mentions.
                if let column { resolved.prefix = pieces(column.gap) }
                place = .suffix
            default:
                if let piece = piece(segment) { add(piece) }
            }
        }
        return resolved
    }

    enum Role {
        /// The format's own text, and `{account}`, drawn like it.
        case literal, account
        /// `{mode}` is drawn like the nick it sits beside.
        case nick, mode
        case time
    }

    /// The font, color and underline a piece is drawn with. A `nick`
    /// color, the field's own or `<span class="nick">`, is filled in per
    /// row (the second value).
    static func attributes(
        _ segment: MessageTemplate.Style,
        role: Role,
        kind: MessageTemplateKind,
        style: ChatStyle,
        theme: ResolvedTheme
    ) -> (AttributeContainer, nickColored: Bool) {
        var container = AttributeContainer()
        container.font = font(segment, role: role, style: style)
        if segment.underline { container.underlineStyle = .single }
        var nickColored = false
        if let name = segment.color {
            if name == .nick {
                nickColored = true
            } else {
                container.foregroundColor = theme[colorKey(name)]
            }
        } else {
            switch role {
            case .nick, .mode: nickColored = true
            case .time: container.foregroundColor = theme[ThemeKey.chatTimestamp]
            case .literal, .account:
                // As classic draws its punctuation: `<` and `>` dimmed,
                // an action's `*` and a notice's `-` in their colors.
                container.foregroundColor = theme[defaultTextKey(kind)]
            }
        }
        return (container, nickColored)
    }

    /// Fonts as the other layouts use them: the chat font, the nick
    /// semibold, times in `ChatStyle.timestampFont`'s size and digits.
    static func font(_ segment: MessageTemplate.Style, role: Role, style: ChatStyle) -> Font {
        let size: Double = switch role {
        case .time: segment.small ? style.gutterTimestampSize : max(9, style.fontSize - 2)
        case .literal, .account, .nick, .mode: segment.small ? max(9, style.fontSize - 2) : style.fontSize
        }
        let weight: Font.Weight = segment.bold ? .bold : (role == .nick || role == .mode ? .semibold : .regular)
        var font: Font
        if segment.code {
            font = style.monospaceFont(size: size).weight(weight)
        } else if role == .time {
            font = Font.system(size: size, weight: weight).monospacedDigit()
        } else {
            font = style.font(size: size, weight: weight)
        }
        if segment.italic { font = font.italic() }
        return font
    }

    /// The color of a format's own text when it names none.
    static func defaultTextKey(_ kind: MessageTemplateKind) -> String {
        switch kind {
        case .message: ThemeKey.chatSecondaryForeground
        case .action: ThemeKey.chatAction
        case .notice: ThemeKey.chatNotice
        }
    }

    /// The theme token behind a color name (`<span class="…">`); `nick`
    /// is the sender's color, given per row.
    static func colorKey(_ name: MessageTemplate.ColorName) -> String {
        switch name {
        case .foreground: ThemeKey.chatForeground
        case .secondary: ThemeKey.chatSecondaryForeground
        case .timestamp: ThemeKey.chatTimestamp
        case .nick: ThemeKey.chatForeground
        case .accent: ThemeKey.accentText
        case .link: ThemeKey.chatLink
        case .highlight: ThemeKey.chatMention
        case .action: ThemeKey.chatAction
        case .notice: ThemeKey.chatNotice
        case .event: ThemeKey.chatEvent
        }
    }
}

/// Horizontal geometry of the custom layout: with avatars, a gutter for
/// them before the text, which event rows and reply quotes line up with.
struct CustomMetrics: Equatable {
    /// The avatar's size (0 without avatars).
    let gutter: CGFloat
    /// Between the avatar and the text.
    let spacing: CGFloat

    /// From the row's content edge to the text.
    var textX: CGFloat { gutter + spacing }

    @MainActor
    init(style: ChatStyle) {
        guard style.showAvatars else {
            gutter = 0
            spacing = 0
            return
        }
        // Name Above's two lines are an avatar tall; a format on one line
        // gets an avatar its line's height, so every message having one
        // doesn't make each row taller.
        gutter = MessageTemplateRenderer.hasLineBreak(style: style)
            ? style.avatarSize
            : max(16, (style.fontSize * 1.35).rounded())
        spacing = 8
    }
}
