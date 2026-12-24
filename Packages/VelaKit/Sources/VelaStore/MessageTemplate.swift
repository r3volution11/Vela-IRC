// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation

// The Custom layout (`chat.layout` custom) draws each message from a
// template: `<{nick}> [{time}]<br>{text}`. A template is parsed once, when
// it changes, into segments: literal text with its style, the fields, and
// line breaks. Rows then only fill the fields in (`MessageTemplateRenderer`
// in VelaUI).
//
// What a template understands, and nothing more:
//
// - Fields in braces: `{nick}`, `{mode}` (the sender's status in the
//   channel, as its prefix: `@`, `+`…), `{account}` (the services account
//   they're logged in to), `{time}` (in chat's timestamp format),
//   `{time:HH:mm:ss}` (a Unicode date pattern of its own) and `{text}`,
//   which a template has exactly once.
// - A nick width, `{nick:10}`: the nick takes the room of that many
//   characters, cut short with "…" when it's longer, so the text after it
//   starts at the same place on every line, in columns. One nick in a
//   template can have one, on the line with `{text}`, before it
//   (``MessageTemplate/nickColumn``).
// - Markdown: `**bold**` (or `__bold__`), `*italic*` (or `_italic_`) and
//   `` `code` ``. A delimiter that isn't closed is a character like any
//   other, as in Markdown, so `* {nick} {text}` is a `*` and a space.
// - HTML: `<br>`, `<b>`, `<i>`, `<u>`, `<small>` and `<span class="…">`,
//   whose class is one of the theme's colors (`MessageTemplate.ColorName`).
//   Only those tags: anything else in angle brackets is text, so
//   `<{nick}>` is a `<`, the nick and a `>`.
// - A backslash before one of `\ * _ ` { } < >` makes it text.
//
// There are no raw colors, sizes or CSS, so every theme, Increase Contrast
// and the contrast checks keep working. Only the template is ever parsed:
// what people send goes into `{nick}`, `{account}` and `{text}` as text,
// whatever it holds.

/// A Custom layout template, parsed (``parse(_:)``).
public struct MessageTemplate: Hashable, Sendable {
    /// What a field in braces stands for.
    public enum Field: Hashable, Sendable {
        /// `{nick}`: who sent it. With a `width` (`{nick:10}`), it takes the
        /// room of that many characters of the chat font, so the text after
        /// it lines up in a column (``MessageTemplate/nickColumn``).
        case nick(width: Int?)
        /// `{mode}`: the sender's status in the channel, as its prefix
        /// (`~`, `&`, `@`, `%`, `+`), the highest one they have. Empty in
        /// private conversations and for people with none.
        case mode
        /// `{account}`: the services account the sender is logged in to,
        /// from the message's `account` tag or what Vela knows of them.
        /// Empty, with what's stuck to it, when that's not known.
        case account
        /// `{time}`: when, in chat's timestamp format (`chat.clock`,
        /// `chat.timestampSeconds`, `chat.timestampFormat`), or with
        /// `{time:HH:mm:ss}`, in a Unicode date pattern of its own.
        case time(pattern: String?)
        /// `{text}`: the message, as Vela draws messages (IRC formatting,
        /// links, mentions).
        case text
    }

    /// The theme colors `<span class="…">` can name. Each is a theme
    /// token, so it follows the theme, Increase Contrast and the contrast
    /// checks; `nick` is the sender's own nick color.
    public enum ColorName: String, CaseIterable, Hashable, Sendable {
        /// The message text's color.
        case foreground
        /// Dimmer text: the color of classic's `<` and `>`.
        case secondary
        /// The timestamps' color.
        case timestamp
        /// The sender's nick color.
        case nick
        /// The theme's accent, as text.
        case accent
        /// Links.
        case link
        /// A mention of you.
        case highlight
        /// `/me` actions.
        case action
        /// Notices.
        case notice
        /// Joins, parts and other events.
        case event
    }

    /// How a piece of the template is drawn.
    public struct Style: Hashable, Sendable {
        public var bold = false
        public var italic = false
        public var underline = false
        /// `<small>`: a little smaller, as timestamps are.
        public var small = false
        /// `` `code` ``: in the monospace font.
        public var code = false
        public var color: ColorName?

        public init(bold: Bool = false, italic: Bool = false, underline: Bool = false, small: Bool = false, code: Bool = false, color: ColorName? = nil) {
            self.bold = bold
            self.italic = italic
            self.underline = underline
            self.small = small
            self.code = code
            self.color = color
        }

        public static let plain = Style()
    }

    public enum Segment: Hashable, Sendable {
        case literal(String, Style)
        case field(Field, Style)
        case lineBreak
    }

    public let segments: [Segment]

    public init(segments: [Segment]) {
        self.segments = segments
    }

    /// Longer templates are refused: every message draws its template.
    public static let maximumLength = 500

    /// What a nick width (`{nick:10}`) can be, in characters.
    public static let nickWidths = 1...40
}

/// What's wrong with a template, said plainly for the template editor
/// and the settings file.
public struct MessageTemplateProblem: Error, Hashable, Sendable {
    public let message: String
    /// Where in the template, in characters, when it's at one place.
    public let offset: Int?

    public init(_ message: String, at offset: Int? = nil) {
        self.message = message
        self.offset = offset
    }
}

// MARK: - Parsing

extension MessageTemplate {
    /// The template in `source`, or the first thing wrong with it.
    public static func parse(_ source: String) -> Result<MessageTemplate, MessageTemplateProblem> {
        if source.allSatisfy(\.isWhitespace) {
            return .failure(MessageTemplateProblem("The format is empty. Add {text}, where the message goes."))
        }
        if source.count > maximumLength {
            return .failure(MessageTemplateProblem("The format is too long: keep it under \(maximumLength) characters."))
        }
        var parser = TemplateParser(Array(source))
        do {
            try parser.parseAll()
        } catch {
            return .failure(error)
        }
        let texts = parser.segments.count { segment in
            if case .field(.text, _) = segment { return true }
            return false
        }
        if texts == 0 {
            return .failure(MessageTemplateProblem("Add {text}, where the message goes."))
        }
        if texts > 1 {
            return .failure(MessageTemplateProblem("{text} can be in the format only once."))
        }
        let template = MessageTemplate(segments: parser.segments)
        if let problem = template.nickWidthProblem(offsets: parser.nickWidthOffsets) {
            return .failure(problem)
        }
        return .success(template)
    }

    /// The template, or nil when it has a problem.
    public init?(_ source: String) {
        guard case .success(let template) = Self.parse(source) else { return nil }
        self = template
    }

    /// Whether it has `field` (any `{time}` for `.time`).
    public func contains(_ kind: FieldKind) -> Bool {
        segments.contains { segment in
            if case .field(let field, _) = segment { return field.kind == kind }
            return false
        }
    }

    /// Markup around `{text}` (bold, a color…) is left out: messages keep
    /// their own formatting, links and mentions. Said in the editor.
    public var stylesText: Bool {
        segments.contains { segment in
            if case .field(.text, let style) = segment { return style != .plain }
            return false
        }
    }
}

extension MessageTemplate.Field {
    public var kind: MessageTemplate.FieldKind {
        switch self {
        case .nick: .nick
        case .mode: .mode
        case .account: .account
        case .time: .time
        case .text: .text
        }
    }
}

extension MessageTemplate {
    /// A field, whatever its options.
    public enum FieldKind: Hashable, Sendable {
        case nick, mode, account, time, text
    }

    /// The fields' names, for saying what a template can have.
    static let fieldList = "{nick}, {mode}, {account}, {time} or {text}"

}

/// Reads a template character by character. Markdown runs are found by
/// looking ahead for their closing delimiter, and parsed as a range of
/// their own; HTML tags open a level that their closing tag ends.
private struct TemplateParser {
    typealias Style = MessageTemplate.Style
    typealias Segment = MessageTemplate.Segment

    let chars: [Character]
    var index = 0
    var segments: [Segment] = []
    /// Every `{nick}` and `{nick:…}` as it's written, in order: a width
    /// that's wrong too, read before the parser says so.
    var nicks: [MessageTemplate.NickField] = []
    /// Reads on past what's wrong, as text, instead of stopping at it: to
    /// find the nicks in a template with a problem (`MessageTemplate
    /// .nickField(in:)`), never to draw one.
    let recovering: Bool

    init(_ chars: [Character], recovering: Bool = false) {
        self.chars = chars
        self.recovering = recovering
    }

    /// Where each `{nick:N}` starts, in characters, in order.
    var nickWidthOffsets: [Int] {
        nicks.filter(\.hasWidth).map(\.range.lowerBound)
    }

    /// The characters a backslash makes text.
    static let escapable: Set<Character> = ["\\", "`", "*", "_", "{", "}", "<", ">"]

    /// The paired tags, by name.
    enum Tag: String {
        case b, i, u, small, span
    }

    mutating func parseAll() throws(MessageTemplateProblem) {
        try parse(until: chars.count, style: .plain, openTag: nil)
    }

    /// Parses up to `end`, or to the closing tag of `openTag` (returning
    /// past it).
    mutating func parse(until end: Int, style: Style, openTag: (tag: Tag, at: Int)?) throws(MessageTemplateProblem) {
        while index < end {
            let character = chars[index]
            switch character {
            case "\\":
                if index + 1 < end, Self.escapable.contains(chars[index + 1]) {
                    append(chars[index + 1], style)
                    index += 2
                } else {
                    append("\\", style)
                    index += 1
                }
            case "{":
                try appendField(end: end, style: style)
            case "\n", "\r", "\r\n":
                // (\r\n is one Character.)
                segments.append(.lineBreak)
                index += 1
            case "<":
                guard let tag = readTag(end: end) else {
                    append("<", style)
                    index += 1
                    continue
                }
                switch tag.kind {
                case .lineBreak:
                    segments.append(.lineBreak)
                    index = tag.end
                case .open(let name, let attributes):
                    // Recovering, a tag with a problem (a color that isn't
                    // one) opens with the style it's in.
                    let inner = recovering
                        ? (try? style.adding(name, attributes: attributes, at: index)) ?? style
                        : try style.adding(name, attributes: attributes, at: index)
                    let opened = index
                    index = tag.end
                    try parse(until: end, style: inner, openTag: (name, opened))
                case .close(let name):
                    guard let openTag, openTag.tag == name else {
                        // Recovering, a closing tag that closes nothing is
                        // passed over.
                        if recovering {
                            index = tag.end
                            continue
                        }
                        guard let openTag else {
                            throw MessageTemplateProblem("</\(name.rawValue)> has no <\(name.rawValue)> before it.", at: index)
                        }
                        throw MessageTemplateProblem("<\(openTag.tag.rawValue)> isn't closed before </\(name.rawValue)>.", at: openTag.at)
                    }
                    index = tag.end
                    return
                }
            case "`":
                if let close = codeCloser(from: index + 1, end: end) {
                    index += 1
                    try parseCode(until: close, style: style.with(\.code))
                    index = close + 1
                } else {
                    append("`", style)
                    index += 1
                }
            case "*", "_":
                if let run = emphasis(at: index, end: end) {
                    index += run.width
                    let inner = run.width == 2 ? style.with(\.bold) : style.with(\.italic)
                    try parse(until: run.close, style: inner, openTag: nil)
                    index = run.close + run.width
                } else {
                    // Not an opener: the run is text (`**` stays two).
                    let width = min(2, run(at: index, end: end))
                    for _ in 0..<width { append(character, style) }
                    index += width
                }
            default:
                append(character, style)
                index += 1
            }
        }
        if let openTag, !recovering {
            throw MessageTemplateProblem("<\(openTag.tag.rawValue)> isn't closed: add </\(openTag.tag.rawValue)>.", at: openTag.at)
        }
    }

    /// Inside backticks: text in the code font, and fields.
    mutating func parseCode(until end: Int, style: Style) throws(MessageTemplateProblem) {
        while index < end {
            let character = chars[index]
            if character == "{" {
                try appendField(end: end, style: style)
            } else if character == "\\", index + 1 < end, chars[index + 1] == "{" || chars[index + 1] == "}" {
                append(chars[index + 1], style)
                index += 2
            } else {
                append(character, style)
                index += 1
            }
        }
    }

    mutating func append(_ character: Character, _ style: Style) {
        if case .literal(let text, let last)? = segments.last, last == style {
            segments[segments.count - 1] = .literal(text + String(character), style)
        } else {
            segments.append(.literal(String(character), style))
        }
    }

    // MARK: Fields

    /// The field at `index` (a `{`), in `style`, moving past its `}`.
    /// Recovering, a `{` that doesn't start a field is text.
    mutating func appendField(end: Int, style: Style) throws(MessageTemplateProblem) {
        let start = index
        do throws(MessageTemplateProblem) {
            segments.append(.field(try readField(end: end), style))
        } catch {
            guard recovering else { throw error }
            index = start
            append("{", style)
            index += 1
        }
    }

    /// The field at `index` (a `{`), moving past its `}`.
    mutating func readField(end: Int) throws(MessageTemplateProblem) -> MessageTemplate.Field {
        let start = index
        var close = index + 1
        while close < end, chars[close] != "}", chars[close] != "{", !chars[close].isNewline { close += 1 }
        guard close < end, chars[close] == "}" else {
            throw MessageTemplateProblem("A { isn't closed. Write \\{ for a brace.", at: start)
        }
        let name = String(chars[(start + 1)..<close])
        index = close + 1
        switch name {
        case "nick":
            nicks.append(MessageTemplate.NickField(range: start..<index, writtenWidth: nil))
            return .nick(width: nil)
        case "mode": return .mode
        case "account": return .account
        case "text": return .text
        case "time": return .time(pattern: nil)
        default:
            if name.hasPrefix("time:") {
                let pattern = String(name.dropFirst(5))
                guard !pattern.allSatisfy(\.isWhitespace) else {
                    throw MessageTemplateProblem("{time:} needs a pattern after the colon, like {time:HH:mm}.", at: start)
                }
                return .time(pattern: pattern)
            }
            if name.hasPrefix("nick:") {
                let written = String(name.dropFirst(5))
                nicks.append(MessageTemplate.NickField(range: start..<index, writtenWidth: written))
                return .nick(width: try Self.nickWidth(written, at: start))
            }
            let lowered = name.lowercased()
            if ["nick", "mode", "account", "text", "time"].contains(lowered) {
                throw MessageTemplateProblem("Fields are lowercase: write {\(lowered)}.", at: start)
            }
            if lowered.hasPrefix("nick:") {
                throw MessageTemplateProblem("Fields are lowercase: write {nick:\(name.dropFirst(5))}.", at: start)
            }
            if lowered.hasPrefix("time:") {
                // The pattern keeps its case: HH and hh differ.
                throw MessageTemplateProblem("Fields are lowercase: write {time:\(name.dropFirst(5))}.", at: start)
            }
            throw MessageTemplateProblem("There's no field called {\(name)}. Use \(MessageTemplate.fieldList).", at: start)
        }
    }

    /// The width in `{nick:…}`: a whole number of characters, in
    /// ``MessageTemplate/nickWidths``. Spaces around it are let be.
    static func nickWidth(_ written: String, at start: Int) throws(MessageTemplateProblem) -> Int {
        let range = MessageTemplate.nickWidths
        let example = "such as {nick:10}"
        let digits = written.trimmingCharacters(in: .whitespaces)
        guard !digits.isEmpty else {
            throw MessageTemplateProblem("Give {nick:} a width from \(range.lowerBound) to \(range.upperBound), \(example).", at: start)
        }
        guard digits.allSatisfy({ $0.isASCII && $0.isNumber }) else {
            throw MessageTemplateProblem("{nick:\(written)} needs a whole number of characters from \(range.lowerBound) to \(range.upperBound), \(example).", at: start)
        }
        // Too many digits for an Int is too wide too.
        let width = Int(digits) ?? Int.max
        guard width >= range.lowerBound else {
            throw MessageTemplateProblem("A nick width goes from \(range.lowerBound) to \(range.upperBound) characters: {nick:\(written)} is too narrow.", at: start)
        }
        guard width <= range.upperBound else {
            throw MessageTemplateProblem("A nick width goes from \(range.lowerBound) to \(range.upperBound) characters: {nick:\(written)} is too wide.", at: start)
        }
        return width
    }

    // MARK: Tags

    enum TagKind {
        case lineBreak
        case open(Tag, attributes: String)
        case close(Tag)
    }

    /// A known tag at `index` (a `<`), or nil when what's there is text.
    func readTag(end: Int) -> (kind: TagKind, end: Int)? {
        var close = index + 1
        // A tag is short and on one line.
        while close < end, close - index < 64, chars[close] != ">", chars[close] != "<", !chars[close].isNewline { close += 1 }
        guard close < end, chars[close] == ">" else { return nil }
        let inside = String(chars[(index + 1)..<close])
        let tagEnd = close + 1
        if inside.hasPrefix("/") {
            let name = inside.dropFirst().trimmingCharacters(in: .whitespaces).lowercased()
            guard let tag = Tag(rawValue: name) else { return nil }
            return (.close(tag), tagEnd)
        }
        var trimmed = Substring(inside)
        if trimmed.hasSuffix("/") { trimmed = trimmed.dropLast() }
        let name = String(trimmed.prefix(while: \.isLetter)).lowercased()
        let attributes = trimmed.dropFirst(name.count)
        // `<b>`, `<br />`, `<span class="x">`: the name, then nothing or a space.
        guard attributes.isEmpty || attributes.first?.isWhitespace == true else { return nil }
        if name == "br" {
            guard attributes.allSatisfy(\.isWhitespace) else { return nil }
            return (.lineBreak, tagEnd)
        }
        guard let tag = Tag(rawValue: name) else { return nil }
        return (.open(tag, attributes: attributes.trimmingCharacters(in: .whitespaces)), tagEnd)
    }

    // MARK: Markdown

    /// The backtick closing a code span opened just before `start`.
    func codeCloser(from start: Int, end: Int) -> Int? {
        var position = start
        while position < end {
            if chars[position].isNewline { return nil }
            if chars[position] == "`" { return position > start ? position : nil }
            position += 1
        }
        return nil
    }

    /// How many of the character at `position` there are in a row, up
    /// to `end`.
    func run(at position: Int, end: Int) -> Int {
        var count = 0
        while position + count < end, chars[position + count] == chars[position] { count += 1 }
        return count
    }

    /// A `*`, `**`, `_` or `__` run at `start` that opens emphasis, and
    /// where it closes. As in Markdown, an opener has text right after it
    /// and a closer text right before it; an `_` inside a word (snake_case)
    /// is neither. A run of three (`***`) closes both: the inner one first.
    func emphasis(at start: Int, end: Int) -> (width: Int, close: Int)? {
        let delimiter = chars[start]
        let width = min(2, run(at: start, end: end))
        let contentStart = start + width
        // Only a run of three or more has the delimiter again here: `***x`
        // is bold around an italic.
        guard contentStart < end, !chars[contentStart].isWhitespace else { return nil }
        if delimiter == "_", let before = chars[safe: start - 1], before.isLetter || before.isNumber { return nil }
        var position = contentStart
        while position < end {
            let character = chars[position]
            if character.isNewline { return nil }
            if character == "\\" {
                position += 2
                continue
            }
            if character == "`", delimiter != "`", let close = codeCloser(from: position + 1, end: end) {
                position = close + 1
                continue
            }
            if character == delimiter {
                let count = run(at: position, end: end)
                // A run of the other width belongs to nested emphasis; one
                // of three closes it and this, this with its last.
                if position > contentStart, count == width || count >= 3, !chars[position - 1].isWhitespace {
                    let close = position + count - width
                    let after = close + width < end ? chars[close + width] : nil
                    let intraword = delimiter == "_" && (after?.isLetter == true || after?.isNumber == true)
                    if !intraword { return (width, close) }
                }
                position += count
                continue
            }
            position += 1
        }
        return nil
    }
}

private extension MessageTemplate.Style {
    func with(_ flag: WritableKeyPath<Self, Bool>) -> Self {
        var style = self
        style[keyPath: flag] = true
        return style
    }

    /// The style inside `<tag attributes>`.
    func adding(_ tag: TemplateParser.Tag, attributes: String, at offset: Int) throws(MessageTemplateProblem) -> Self {
        var style = self
        switch tag {
        case .b, .i, .u, .small:
            guard attributes.isEmpty else {
                throw MessageTemplateProblem("<\(tag.rawValue)> takes nothing else: write <\(tag.rawValue)>.", at: offset)
            }
            switch tag {
            case .b: style.bold = true
            case .i: style.italic = true
            case .u: style.underline = true
            default: style.small = true
            }
        case .span:
            let names = MessageTemplate.ColorName.allCases.map(\.rawValue).joined(separator: ", ")
            guard let name = Self.className(in: attributes) else {
                throw MessageTemplateProblem("<span> needs a theme color, like <span class=\"secondary\">. The colors: \(names).", at: offset)
            }
            guard let color = MessageTemplate.ColorName(rawValue: name.lowercased()) else {
                throw MessageTemplateProblem("There's no theme color called “\(name)”. The colors: \(names).", at: offset)
            }
            style.color = color
        }
        return style
    }

    /// `x` in `class="x"`, `class='x'` or `class=x`, curly quotes too
    /// (the Mac and iPhone make them as you type); nil for anything else.
    static func className(in attributes: String) -> String? {
        let trimmed = attributes.trimmingCharacters(in: .whitespaces)
        guard trimmed.lowercased().hasPrefix("class") else { return nil }
        var rest = trimmed.dropFirst(5).drop(while: \.isWhitespace)
        guard rest.first == "=" else { return nil }
        rest = rest.dropFirst().drop(while: \.isWhitespace)
        let quotes: Set<Character> = ["\"", "'", "“", "”", "‘", "’"]
        if let first = rest.first, quotes.contains(first) {
            rest = rest.dropFirst()
            guard let last = rest.last, quotes.contains(last) else { return nil }
            rest = rest.dropLast()
        }
        let name = String(rest)
        guard !name.isEmpty, name.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "-" }) else { return nil }
        return name
    }
}

private extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}

// MARK: - Leaving out a field

extension MessageTemplate {
    /// The template without `kind`'s fields, nor the text stuck to them:
    /// `[{time}]` goes whole with chat.showTimestamps off, `<{nick}>` for a
    /// line without a nick, `({account})` when the account isn't known. Of
    /// the spaces either side, one stays. (An empty `{mode}` is just empty:
    /// it's stuck to the nick, as in `<{mode}{nick}>`.)
    ///
    /// A field right inside brackets goes with just them: `<{nick}>
    /// [{time}]<br>{text}` without its time is `<{nick}><br>{text}`, and
    /// `{nick} ({account}): {text}` without an account `{nick}: {text}`.
    /// Otherwise a field's word goes: the text touching it up to the
    /// nearest space, line break or other field (`-{nick}-`).
    public func removing(_ kind: FieldKind) -> MessageTemplate {
        guard kind != .text else { return self }
        var segments = self.segments
        while let index = segments.firstIndex(where: { segment in
            if case .field(let field, _) = segment { return field.kind == kind }
            return false
        }) {
            if !Self.removeBracketed(index, in: &segments) {
                Self.removeWord(around: index, in: &segments)
            }
        }
        return MessageTemplate(segments: segments.filter { segment in
            if case .literal(let text, _) = segment { return !text.isEmpty }
            return true
        })
    }

    /// Brackets that a field can sit right inside.
    private static let closers: [Character: Character] = ["(": ")", "[": "]", "<": ">", "{": "}"]

    /// The field at `index` and the brackets right around it, if it has
    /// some; false, changing nothing, if it hasn't. Of the spaces either
    /// side, one stays; none against an edge (the start, the end, a line
    /// break) or before punctuation that followed the brackets.
    private static func removeBracketed(_ index: Int, in segments: inout [Segment]) -> Bool {
        guard index > 0, index + 1 < segments.count,
              case .literal(let before, let beforeStyle) = segments[index - 1],
              let opener = before.last, let closer = closers[opener],
              case .literal(let after, let afterStyle) = segments[index + 1], after.first == closer
        else { return false }
        var left = String(before.dropLast())
        var right = String(after.dropFirst())
        func isEdge(_ position: Int) -> Bool {
            guard segments.indices.contains(position) else { return true }
            return segments[position] == .lineBreak
        }
        let spaceLeft = left.last?.isWhitespace == true
        let spaceRight = right.first?.isWhitespace == true
        let edgeLeft = left.isEmpty && isEdge(index - 2)
        let edgeRight = right.isEmpty && isEdge(index + 2)
        let punctuationRight = right.first.map { !$0.isWhitespace } ?? false
        if spaceLeft, spaceRight || punctuationRight || edgeRight {
            left.removeLast()
        } else if spaceRight, edgeLeft {
            right.removeFirst()
        }
        segments[index - 1] = .literal(left, beforeStyle)
        segments[index + 1] = .literal(right, afterStyle)
        segments[index] = .literal("", .plain)
        return true
    }

    private static func removeWord(around index: Int, in segments: inout [Segment]) {
        // Left: the literals' text back to a space, which stays.
        var spaceLeft = false
        var left = index - 1
        while left >= 0, case .literal(let text, let style) = segments[left] {
            if let space = text.lastIndex(where: \.isWhitespace) {
                segments[left] = .literal(String(text[...space]), style)
                spaceLeft = true
                break
            }
            segments[left] = .literal("", style)
            left -= 1
        }
        // Right: on to a space.
        var spaceRight = false
        var right = index + 1
        while right < segments.count, case .literal(let text, let style) = segments[right] {
            if let space = text.firstIndex(where: \.isWhitespace) {
                segments[right] = .literal(String(text[space...]), style)
                spaceRight = true
                break
            }
            segments[right] = .literal("", style)
            right += 1
        }
        segments[index] = .literal("", .plain)
        // One space of two stays. A space against an edge (the start, the
        // end, a line break) goes; one against another field stays.
        switch (spaceLeft, spaceRight) {
        case (true, true):
            trimLast(at: left, in: &segments)
        case (true, false):
            if !startsWithContent(right, segments) { trimLast(at: left, in: &segments) }
        case (false, true):
            if !endsWithContent(left, segments) { trimFirst(at: right, in: &segments) }
        case (false, false):
            break
        }
    }

    /// Whether the segment at `index` (just before the removed word) is
    /// a field, so a space after it still separates something.
    private static func endsWithContent(_ index: Int, _ segments: [Segment]) -> Bool {
        guard segments.indices.contains(index), case .field = segments[index] else { return false }
        return true
    }

    /// Whether the segment at `index` (just after the removed word) is a
    /// field.
    private static func startsWithContent(_ index: Int, _ segments: [Segment]) -> Bool {
        guard segments.indices.contains(index), case .field = segments[index] else { return false }
        return true
    }

    private static func trimLast(at index: Int, in segments: inout [Segment]) {
        guard index >= 0, case .literal(let text, let style) = segments[index], text.last?.isWhitespace == true else { return }
        segments[index] = .literal(String(text.dropLast()), style)
    }

    private static func trimFirst(at index: Int, in segments: inout [Segment]) {
        guard index < segments.count, case .literal(let text, let style) = segments[index], text.first?.isWhitespace == true else { return }
        segments[index] = .literal(String(text.dropFirst()), style)
    }
}

// MARK: - A time with brackets of its own

extension MessageTemplate {
    /// The template without the `[` and `]` right around each `{time}`
    /// (chat's format; a `{time:…}` has its own): for when chat's timestamp
    /// format already writes the time in brackets (`[HH:mm:ss]`), so Name
    /// Above's `[{time}]` draws `[12:34:56]`, not `[[12:34:56]]`, as
    /// Classic leaves out its own (`TimestampFormat.bracketed(_:)`). Only a
    /// pair goes: a bracket on one side stays.
    public func unbracketingTime() -> MessageTemplate {
        var segments = self.segments
        for index in segments.indices {
            guard case .field(.time(pattern: nil), _) = segments[index],
                  index > 0, index + 1 < segments.count,
                  case .literal(let before, let beforeStyle) = segments[index - 1], before.hasSuffix("["),
                  case .literal(let after, let afterStyle) = segments[index + 1], after.hasPrefix("]")
            else { continue }
            segments[index - 1] = .literal(String(before.dropLast()), beforeStyle)
            segments[index + 1] = .literal(String(after.dropFirst()), afterStyle)
        }
        return MessageTemplate(segments: segments.filter { segment in
            if case .literal(let text, _) = segment { return !text.isEmpty }
            return true
        })
    }
}

// MARK: - A nick width's column

extension MessageTemplate {
    /// The width of the template's nick (`{nick:10}`), when it has one.
    public var nickWidth: Int? {
        for segment in segments {
            if case .field(.nick(let width?), _) = segment { return width }
        }
        return nil
    }

    /// A template's message line with a nick width, cut where its columns
    /// go: `[{time}] <{nick:10}> {text}` is the lead `[{time}] `, the nick's
    /// word `<`, nick and `>`, and the gap ` ` before the text.
    public struct NickColumn: Hashable, Sendable {
        /// In characters (``MessageTemplate/nickWidths``).
        public var width: Int
        /// On the message's line before the nick's word: `[{time}] `.
        public var lead: [Segment]
        /// The nick's word up to the nick: `<`, `{mode}`.
        public var opening: [Segment]
        /// The nick field's own style.
        public var nickStyle: Style
        /// The rest of the nick's word, after it: `>`, `:`.
        public var closing: [Segment]
        /// From the nick's word to `{text}`: ` `.
        public var gap: [Segment]
    }

    /// Where the columns go, for a template whose nick has a width on the
    /// line with `{text}`, before it; nil otherwise. The nick's word is the
    /// nick and what's stuck to it, as ``removing(_:)`` takes it with the
    /// nick: `<{mode}{nick:10}>`. A space ends it, or a field other than
    /// `{mode}`.
    public var nickColumn: NickColumn? {
        guard let textIndex = segments.firstIndex(where: { if case .field(.text, _) = $0 { true } else { false } }) else { return nil }
        let lineStart = segments[..<textIndex].lastIndex(of: .lineBreak).map { $0 + 1 } ?? 0
        guard let nickIndex = segments[lineStart..<textIndex].firstIndex(where: { segment in
            if case .field(.nick(_?), _) = segment { return true }
            return false
        }), case .field(.nick(let width?), let nickStyle) = segments[nickIndex] else { return nil }

        // Back from the nick to a space.
        var lead = Array(segments[lineStart..<nickIndex])
        var opening: [Segment] = []
        back: while let last = lead.last {
            switch last {
            case .field(.mode, _):
                opening.insert(lead.removeLast(), at: 0)
            case .literal(let text, let style):
                guard let space = text.lastIndex(where: \.isWhitespace) else {
                    opening.insert(lead.removeLast(), at: 0)
                    continue
                }
                let word = String(text[text.index(after: space)...])
                lead[lead.count - 1] = .literal(String(text[...space]), style)
                if !word.isEmpty { opening.insert(.literal(word, style), at: 0) }
                break back
            default:
                break back
            }
        }
        // On from it to a space.
        var gap = Array(segments[(nickIndex + 1)..<textIndex])
        var closing: [Segment] = []
        on: while let first = gap.first {
            switch first {
            case .field(.mode, _):
                closing.append(gap.removeFirst())
            case .literal(let text, let style):
                guard let space = text.firstIndex(where: \.isWhitespace) else {
                    closing.append(gap.removeFirst())
                    continue
                }
                let word = String(text[..<space])
                gap[0] = .literal(String(text[space...]), style)
                if !word.isEmpty { closing.append(.literal(word, style)) }
                break on
            default:
                break on
            }
        }
        func hasText(_ segment: Segment) -> Bool {
            if case .literal(let text, _) = segment { return !text.isEmpty }
            return true
        }
        return NickColumn(width: width, lead: lead.filter(hasText), opening: opening, nickStyle: nickStyle, closing: closing, gap: gap.filter(hasText))
    }

    /// What's wrong with where the template's nick width is: only one nick
    /// can have one, on the line with `{text}`, before it. `offsets` are
    /// where each `{nick:N}` was written.
    func nickWidthProblem(offsets: [Int]) -> MessageTemplateProblem? {
        let widths = segments.compactMap { segment -> Int? in
            if case .field(.nick(let width?), _) = segment { return width }
            return nil
        }
        guard let width = widths.first else { return nil }
        if widths.count > 1 {
            return MessageTemplateProblem("Only one {nick} can have a width: write {nick} for the others.", at: offsets.dropFirst().first)
        }
        guard nickColumn == nil else { return nil }
        return MessageTemplateProblem(
            "A nick width lines up the text after it: put {nick:\(width)} before {text}, on its line.", at: offsets.first
        )
    }
}

// MARK: - Setting a nick width

extension MessageTemplate {
    /// A `{nick}` or `{nick:N}` as it's written in a template's text: the
    /// one the format editor's Nick width changes (``nickField(in:)``).
    public struct NickField: Hashable, Sendable {
        /// From its `{` to its `}`, in characters.
        public var range: Range<Int>
        /// What's after `nick:` as written (`"10"`, `" 10"`, `"wide"`),
        /// or nil for `{nick}`.
        public var writtenWidth: String?

        public init(range: Range<Int>, writtenWidth: String?) {
            self.range = range
            self.writtenWidth = writtenWidth
        }

        /// Whether it's written with a width, `{nick:…}`, right or wrong.
        public var hasWidth: Bool { writtenWidth != nil }

        /// Its width, nil for none. A width that's wrong reads as near as
        /// it can, so a step from it makes one that's right: a number out
        /// of range as the nearest end of ``MessageTemplate/nickWidths``
        /// (`{nick:99}` is 40), anything else as none (`{nick:wide}`).
        public var width: Int? {
            guard let written = writtenWidth?.trimmingCharacters(in: .whitespaces), !written.isEmpty,
                  written.allSatisfy({ $0.isASCII && $0.isNumber })
            else { return nil }
            // Too many digits for an Int is too wide too.
            let width = Int(written) ?? Int.max
            return min(max(width, nickWidths.lowerBound), nickWidths.upperBound)
        }
    }

    /// Longer than this, the format editor's field holds a paste, not a
    /// format, and isn't read for its nick (a template has to be under
    /// ``maximumLength`` anyway).
    private static let longestReadForNick = 4 * maximumLength

    /// The nick field in `source` that a nick width goes on: the first
    /// one with a width, or else the first one. nil when there's none.
    ///
    /// Found as the parser reads the template, so an escaped `\{nick}`, or
    /// one inside a tag, is text and never this; and read on past anything
    /// else that's wrong with the template (an unknown field, a tag that
    /// isn't closed), as text.
    public static func nickField(in source: String) -> NickField? {
        guard source.count <= longestReadForNick else { return nil }
        var parser = TemplateParser(Array(source), recovering: true)
        // Recovering, it reads to the end without a problem.
        try? parser.parseAll()
        return parser.nicks.first(where: \.hasWidth) ?? parser.nicks.first
    }

    /// `source` with the nick width set to `width` (nil for none, `{nick}`)
    /// on its ``nickField(in:)``; everything else stays as it was written.
    /// A width out of ``nickWidths`` is the nearest end of it. nil when
    /// `source` has no nick field.
    public static func settingNickWidth(_ width: Int?, in source: String) -> String? {
        guard let edit = nickWidthEdit(width, in: source) else { return nil }
        var result = source
        result.replaceSubrange(edit.range, with: edit.replacement)
        return result
    }

    /// The edit ``settingNickWidth(_:in:)`` makes: the nick field's place
    /// in `source`, and what's written there instead (`{nick:10}`), for a
    /// text field to make it as its own edit, which Undo takes back.
    public static func nickWidthEdit(_ width: Int?, in source: String) -> (range: Range<String.Index>, replacement: String)? {
        guard let field = nickField(in: source) else { return nil }
        let written = width.map { "{nick:\(min(max($0, nickWidths.lowerBound), nickWidths.upperBound))}" } ?? "{nick}"
        let start = source.index(source.startIndex, offsetBy: field.range.lowerBound)
        let end = source.index(start, offsetBy: field.range.count)
        return (start..<end, written)
    }

    /// Where the format editor's Nick width starts from none: the room of
    /// ten characters, which holds most nicks.
    public static let startingNickWidth = 10

    /// The nick width a step up from `width` makes, nil being none: from
    /// none, ``startingNickWidth``; then one more, up to the widest.
    public static func nickWidth(steppingUpFrom width: Int?) -> Int {
        guard let width else { return startingNickWidth }
        return min(max(width + 1, nickWidths.lowerBound), nickWidths.upperBound)
    }

    /// The nick width a step down from `width` makes: one less, and from
    /// the narrowest, none (nil).
    public static func nickWidth(steppingDownFrom width: Int?) -> Int? {
        guard let width, width > nickWidths.lowerBound else { return nil }
        return min(width - 1, nickWidths.upperBound)
    }
}
