// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing
import VelaFoundation
@testable import VelaStore

/// The custom layout's templates: what the parser understands, what it
/// leaves as text, what it refuses and says, leaving a field out, and the
/// built-in formats and their fallback.
@Suite("Message templates")
struct MessageTemplateTests {
    typealias Segment = MessageTemplate.Segment
    typealias Style = MessageTemplate.Style

    private func segments(_ source: String) throws -> [Segment] {
        try MessageTemplate.parse(source).get().segments
    }

    private func problem(_ source: String) -> String? {
        if case .failure(let problem) = MessageTemplate.parse(source) { return problem.message }
        return nil
    }

    /// The template written back as plain text, fields in braces and
    /// breaks as `|`, to compare what's left after `removing`.
    private func plain(_ template: MessageTemplate) -> String {
        template.segments.map { segment in
            switch segment {
            case .literal(let text, _): text
            case .field(.nick(let width), _): width.map { "{nick:\($0)}" } ?? "{nick}"
            case .field(.mode, _): "{mode}"
            case .field(.account, _): "{account}"
            case .field(.text, _): "{text}"
            case .field(.time(let pattern), _): pattern.map { "{time:\($0)}" } ?? "{time}"
            case .lineBreak: "|"
            }
        }.joined()
    }

    private static let bold = Style(bold: true)
    private static let italic = Style(italic: true)

    // MARK: Fields

    @Test func readsEveryField() throws {
        #expect(try segments("<{nick}> [{time}]<br>{text}") == [
            .literal("<", .plain), .field(.nick(width: nil), .plain), .literal("> [", .plain), .field(.time(pattern: nil), .plain),
            .literal("]", .plain), .lineBreak, .field(.text, .plain),
        ])
        #expect(try segments("{time:yyyy-MM-dd HH:mm} {text}") == [
            .field(.time(pattern: "yyyy-MM-dd HH:mm"), .plain), .literal(" ", .plain), .field(.text, .plain),
        ])
        let template = try MessageTemplate.parse("{nick}: {text}").get()
        #expect(template.contains(.nick) && template.contains(.text) && !template.contains(.time))
        #expect(!template.contains(.mode) && !template.contains(.account))
    }

    /// `{mode}` and `{account}`: the sender's status in the channel and
    /// their account, styled like any field.
    @Test func readsTheModeAndAccountFields() throws {
        #expect(try segments("<{mode}{nick}> ({account}) {text}") == [
            .literal("<", .plain), .field(.mode, .plain), .field(.nick(width: nil), .plain), .literal("> (", .plain),
            .field(.account, .plain), .literal(") ", .plain), .field(.text, .plain),
        ])
        #expect(try segments("**{mode}**<small>{account}</small>{text}") == [
            .field(.mode, Self.bold), .field(.account, Style(small: true)), .field(.text, .plain),
        ])
        let template = try MessageTemplate.parse("{mode}{nick} {text}").get()
        #expect(template.contains(.mode) && !template.contains(.account))
        #expect(MessageTemplateSet(sources: MessageTemplateSources(message: "{nick} {text}", notice: "{account} {text}")).contains(.account))
        #expect(!MessageTemplateSet(sources: MessageTemplateSources(message: "{nick} {text}")).contains(.mode))
        // Escaped, they're text.
        #expect(try segments(#"\{mode\} {text}"#) == [.literal("{mode} ", .plain), .field(.text, .plain)])
    }

    @Test func refusesFieldsItDoesntKnow() {
        #expect(problem("{user} {text}") == "There's no field called {user}. Use {nick}, {mode}, {account}, {time} or {text}.")
        #expect(problem("{prefix} {text}") == "There's no field called {prefix}. Use {nick}, {mode}, {account}, {time} or {text}.")
        #expect(problem("{Nick} {text}") == "Fields are lowercase: write {nick}.")
        #expect(problem("{MODE} {text}") == "Fields are lowercase: write {mode}.")
        #expect(problem("{Account} {text}") == "Fields are lowercase: write {account}.")
        #expect(problem("{TIME:HH} {text}") == "Fields are lowercase: write {time:HH}.")
        #expect(problem("{time:} {text}") == "{time:} needs a pattern after the colon, like {time:HH:mm}.")
        #expect(problem("{nick {text}") == "A { isn't closed. Write \\{ for a brace.")
        #expect(problem("{text") == "A { isn't closed. Write \\{ for a brace.")
    }

    @Test func needsTheTextOnce() {
        #expect(problem("") == "The format is empty. Add {text}, where the message goes.")
        #expect(problem("   ") == "The format is empty. Add {text}, where the message goes.")
        #expect(problem("<{nick}>") == "Add {text}, where the message goes.")
        #expect(problem("{text} {text}") == "{text} can be in the format only once.")
        #expect(problem(String(repeating: "x", count: 501) + "{text}") == "The format is too long: keep it under 500 characters.")
    }

    // MARK: A nick width

    /// `{nick:10}`: a width in characters, in the time's field-argument
    /// form. `{nick}` without one is as it always was.
    @Test func readsANickWidth() throws {
        #expect(try segments("<{nick:10}> {text}") == [
            .literal("<", .plain), .field(.nick(width: 10), .plain), .literal("> ", .plain), .field(.text, .plain),
        ])
        #expect(try segments("<{nick}> {text}") == [
            .literal("<", .plain), .field(.nick(width: nil), .plain), .literal("> ", .plain), .field(.text, .plain),
        ])
        // The edges of the range, a leading zero, spaces around it, and
        // styled like any field.
        #expect(try segments("{nick:1} {text}").first == .field(.nick(width: 1), .plain))
        #expect(try segments("{nick:40} {text}").first == .field(.nick(width: 40), .plain))
        #expect(try segments("{nick:08} {text}").first == .field(.nick(width: 8), .plain))
        #expect(try segments("{nick: 12 } {text}").first == .field(.nick(width: 12), .plain))
        #expect(try segments("**{nick:10}** {text}").first == .field(.nick(width: 10), Self.bold))
        #expect(try segments("`{nick:10}` {text}").first == .field(.nick(width: 10), Style(code: true)))
        let template = try MessageTemplate.parse("[{time}] <{mode}{nick:10}> {text}").get()
        #expect(template.nickWidth == 10)
        #expect(template.contains(.nick))
        #expect(try MessageTemplate.parse("<{nick}> {text}").get().nickWidth == nil)
        #expect(MessageTemplate.nickWidths == 1...40)
        // Escaped, it's text.
        #expect(try segments(#"\{nick:10\} {text}"#) == [.literal("{nick:10} ", .plain), .field(.text, .plain)])
    }

    /// A bad width is said in words, as the other problems are.
    @Test func saysWhatsWrongWithANickWidth() {
        #expect(problem("<{nick:}> {text}") == "Give {nick:} a width from 1 to 40, such as {nick:10}.")
        #expect(problem("<{nick: }> {text}") == "Give {nick:} a width from 1 to 40, such as {nick:10}.")
        #expect(problem("<{nick:ten}> {text}") == "{nick:ten} needs a whole number of characters from 1 to 40, such as {nick:10}.")
        #expect(problem("<{nick:-3}> {text}") == "{nick:-3} needs a whole number of characters from 1 to 40, such as {nick:10}.")
        #expect(problem("<{nick:7.5}> {text}") == "{nick:7.5} needs a whole number of characters from 1 to 40, such as {nick:10}.")
        #expect(problem("<{nick:0}> {text}") == "A nick width goes from 1 to 40 characters: {nick:0} is too narrow.")
        #expect(problem("<{nick:41}> {text}") == "A nick width goes from 1 to 40 characters: {nick:41} is too wide.")
        #expect(problem("<{nick:99999999999999999999}> {text}") == "A nick width goes from 1 to 40 characters: {nick:99999999999999999999} is too wide.")
        #expect(problem("<{Nick:10}> {text}") == "Fields are lowercase: write {nick:10}.")
        // Only one nick has a width, and on the text's line, before it.
        #expect(problem("<{nick:10}> {text} ({nick:4})") == "Only one {nick} can have a width: write {nick} for the others.")
        #expect(problem("<{nick:10}> [{time}]<br>{text}") == "A nick width lines up the text after it: put {nick:10} before {text}, on its line.")
        #expect(problem("{text} <{nick:10}>") == "A nick width lines up the text after it: put {nick:10} before {text}, on its line.")
        #expect(problem("{text}<br>{nick:10}") == "A nick width lines up the text after it: put {nick:10} before {text}, on its line.")
        // A nick without a width may be anywhere, beside one with.
        #expect(problem("{nick}<br><{nick:10}> {text}") == nil)
        #expect(problem("<{nick:10}> {text} — {nick}") == nil)
        // Where in the template: the field that's wrong.
        if case .failure(let wrong) = MessageTemplate.parse("[{time}] <{nick:0}> {text}") { #expect(wrong.offset == 10) }
        if case .failure(let second) = MessageTemplate.parse("{nick:10} {text} {nick:4}") { #expect(second.offset == 17) }
    }

    /// The columns of a format with a nick width: what's before the nick's
    /// word, the word (the nick with what's stuck to it), and the gap to
    /// the text.
    @Test func cutsTheMessagesLineIntoColumns() throws {
        func columns(_ source: String) throws -> (lead: String, opening: String, closing: String, gap: String, width: Int)? {
            guard let column = try MessageTemplate.parse(source).get().nickColumn else { return nil }
            func text(_ segments: [Segment]) -> String { plain(MessageTemplate(segments: segments)) }
            return (text(column.lead), text(column.opening), text(column.closing), text(column.gap), column.width)
        }
        let classic = try #require(try columns("<{nick:10}> {text}"))
        #expect(classic == ("", "<", ">", " ", 10))
        let timed = try #require(try columns("[{time}] <{mode}{nick:8}> {text}"))
        #expect(timed == ("[{time}] ", "<{mode}", ">", " ", 8))
        #expect(try #require(try columns("{nick:12}: {text}")) == ("", "", ":", " ", 12))
        #expect(try #require(try columns("* {nick:10} {text}")) == ("* ", "", "", " ", 10))
        #expect(try #require(try columns("-{nick:9}- {text}")) == ("", "-", "-", " ", 9))
        // Stuck to the text, the nick's word ends at the field.
        #expect(try #require(try columns("<{nick:10}>{text}")) == ("", "<", ">", "", 10))
        // Another field ends the word; what's after the word is the gap.
        #expect(try #require(try columns("{time}<{nick:10}> ({account}) {text}")) == ("{time}", "<", ">", " ({account}) ", 10))
        // Lines before the message's aren't in it.
        #expect(try #require(try columns("{nick}<br>[{time}] {nick:6} {text}")) == ("[{time}] ", "", "", " ", 6))
        // The nick's own style is kept, and the word's.
        let bold = try #require(try MessageTemplate.parse("**<{nick:10}>** {text}").get().nickColumn)
        #expect(bold.nickStyle == Self.bold)
        #expect(bold.opening == [.literal("<", Self.bold)] && bold.closing == [.literal(">", Self.bold)])
        #expect(try MessageTemplate.parse("<{nick}> {text}").get().nickColumn == nil)
    }

    /// Written out again, a template with a nick width reads as it was
    /// written, and parses to the same; the setting keeps it as typed.
    @Test func aNickWidthRoundTrips() throws {
        for source in ["<{nick:10}> {text}", "[{time}] <{mode}{nick:8}> {text}", "{nick:40}: {text} {time}"] {
            let template = try MessageTemplate.parse(source).get()
            #expect(plain(template) == source)
            #expect(try MessageTemplate.parse(plain(template)).get() == template)
        }
        let set = MessageTemplateSet(sources: MessageTemplateSources(message: "<{nick:10}> {text}"))
        #expect(set.problems.isEmpty)
        #expect(set.message.nickWidth == 10 && set.action.nickWidth == 10 && set.notice.nickWidth == 10)
        #expect(SettingKey.chatMessageTemplate.value(from: .string("<{nick:10}> {text}")) == "<{nick:10}> {text}")
        // A bad width draws the fallback's template, saying why.
        let bad = MessageTemplateSet(sources: MessageTemplateSources(message: "<{nick:0}> {text}"))
        #expect(bad.problems[.message]?.message == "A nick width goes from 1 to 40 characters: {nick:0} is too narrow.")
        #expect(bad.message == MessageTemplate(CustomMessageFormat.fallback.templates!.message))
    }

    /// With timestamps off, a format with a nick width loses its time as
    /// any does; its nick and columns stay.
    @Test func aNickWidthLeavesOutItsTimeAsAnyFormatDoes() throws {
        let template = try MessageTemplate.parse("[{time}] <{nick:10}> {text}").get()
        let untimed = template.removing(.time)
        #expect(plain(untimed) == "<{nick:10}> {text}")
        #expect(untimed.nickColumn?.lead == [])
        #expect(plain(template.unbracketingTime()) == "{time} <{nick:10}> {text}")
    }

    // MARK: Setting a nick width

    /// The format editor's Nick width steps: Off, then 10 to start, one at
    /// a time to 40, and down from 1 to Off.
    @Test func theNickWidthStepsFromOffToTenAndBack() {
        #expect(MessageTemplate.nickWidth(steppingUpFrom: nil) == 10)
        #expect(MessageTemplate.nickWidth(steppingUpFrom: 10) == 11)
        #expect(MessageTemplate.nickWidth(steppingUpFrom: 1) == 2)
        #expect(MessageTemplate.nickWidth(steppingUpFrom: 39) == 40)
        // The widest stays the widest.
        #expect(MessageTemplate.nickWidth(steppingUpFrom: 40) == 40)
        #expect(MessageTemplate.nickWidth(steppingDownFrom: 10) == 9)
        #expect(MessageTemplate.nickWidth(steppingDownFrom: 40) == 39)
        #expect(MessageTemplate.nickWidth(steppingDownFrom: 2) == 1)
        #expect(MessageTemplate.nickWidth(steppingDownFrom: 1) == nil, "down from 1 is Off")
        #expect(MessageTemplate.nickWidth(steppingDownFrom: nil) == nil)
        #expect(MessageTemplate.startingNickWidth == 10)
        #expect(MessageTemplate.nickWidths.contains(MessageTemplate.startingNickWidth))
    }

    /// Setting a width writes `{nick:N}` in place of the nick field, and
    /// none writes `{nick}`, the rest as it was.
    @Test func setsANickWidthOnTheNickField() throws {
        func set(_ width: Int?, _ source: String) -> String? {
            MessageTemplate.settingNickWidth(width, in: source)
        }
        // Off ↔ 10, through a step.
        let on = try #require(set(MessageTemplate.nickWidth(steppingUpFrom: nil), "[{time}] <{nick}> {text}"))
        #expect(on == "[{time}] <{nick:10}> {text}")
        #expect(MessageTemplate(on)?.nickWidth == 10, "and it parses with its width")
        #expect(set(nil, on) == "[{time}] <{nick}> {text}")
        // 1 → Off.
        #expect(set(MessageTemplate.nickWidth(steppingDownFrom: 1), "<{nick:1}> {text}") == "<{nick}> {text}")
        // A width changes in place.
        #expect(set(8, "<{nick:10}> {text}") == "<{nick:8}> {text}")
        // A width out of range is the nearest end of it.
        #expect(set(99, "<{nick}> {text}") == "<{nick:40}> {text}")
        #expect(set(0, "<{nick}> {text}") == "<{nick:1}> {text}")
        #expect(set(40, "<{nick:40}> {text}") == "<{nick:40}> {text}")
        // Spaces written in a width go with it; nothing else changes.
        #expect(set(12, "<{nick: 10 }> {text}") == "<{nick:12}> {text}")
    }

    /// The first nick field, unless a later one already has a width.
    @Test func setsTheFirstNickOrTheOneWithAWidth() {
        let twice = "{nick}: <{nick}> {text}"
        #expect(MessageTemplate.settingNickWidth(10, in: twice) == "{nick:10}: <{nick}> {text}")
        #expect(MessageTemplate.nickField(in: twice) == MessageTemplate.NickField(range: 0..<6, writtenWidth: nil))
        let later = "{nick}: <{nick:8}> {text}"
        #expect(MessageTemplate.nickField(in: later)?.width == 8)
        #expect(MessageTemplate.settingNickWidth(9, in: later) == "{nick}: <{nick:9}> {text}")
        #expect(MessageTemplate.settingNickWidth(nil, in: later) == "{nick}: <{nick}> {text}")
        // Two widths (a problem): the first one with a width.
        #expect(MessageTemplate.settingNickWidth(5, in: "{nick} {nick:8} {nick:9} {text}") == "{nick} {nick:5} {nick:9} {text}")
    }

    /// Only a nick field is changed: an escaped brace, a nick in a tag,
    /// other fields and the text around it are as they were.
    @Test func leavesWhatIsntTheNickFieldAlone() {
        // Escaped: text, not a field.
        #expect(MessageTemplate.settingNickWidth(10, in: #"\{nick} <{nick}> {text}"#) == #"\{nick} <{nick:10}> {text}"#)
        #expect(MessageTemplate.settingNickWidth(10, in: #"\{nick\} {text}"#) == nil)
        #expect(MessageTemplate.settingNickWidth(10, in: #"`\{nick}` <{nick}> {text}"#) == #"`\{nick}` <{nick:10}> {text}"#)
        // A field in a code span is one; one in a tag's attributes isn't.
        #expect(MessageTemplate.settingNickWidth(10, in: "`{nick}` {text}") == "`{nick:10}` {text}")
        #expect(MessageTemplate.settingNickWidth(10, in: "<span class=\"{nick}\">x</span> {text}") == nil)
        #expect(MessageTemplate.settingNickWidth(10, in: "<span class=\"{nick}\">{nick}</span> {text}")
            == "<span class=\"{nick}\">{nick:10}</span> {text}")
        // Other fields, markup, tags, emoji and line breaks stay as written.
        let busy = "**[{time:HH:mm}]** <span class=\"nick\">{mode}{nick}</span> 🐈‍⬛ ({account})\n{text} <br>"
        #expect(MessageTemplate.settingNickWidth(7, in: busy)
            == "**[{time:HH:mm}]** <span class=\"nick\">{mode}{nick:7}</span> 🐈‍⬛ ({account})\n{text} <br>")
        // A name that's like the nick's isn't it.
        #expect(MessageTemplate.settingNickWidth(10, in: "{nickname} {text}") == nil)
        #expect(MessageTemplate.settingNickWidth(10, in: "{Nick} {text}") == nil)
    }

    /// No nick field: nothing to set, and no width to read.
    @Test func aTemplateWithoutANickHasNoWidthToSet() {
        for source in ["{text}", "", "   ", "[{time}] {text}", "nick: {text}", "{nick", "{ nick } {text}"] {
            #expect(MessageTemplate.nickField(in: source) == nil, "\(source)")
            #expect(MessageTemplate.settingNickWidth(10, in: source) == nil, "\(source)")
        }
    }

    /// A template with a problem elsewhere still has its nick found and
    /// set: the parser reads on past what's wrong.
    @Test func setsTheNickWidthInATemplateWithAProblem() {
        let broken: [(String, String)] = [
            // An unknown field, a field in the wrong case, a brace left open, before the nick.
            ("{Time} <{nick}> {text}", "{Time} <{nick:10}> {text}"),
            ("{when} <{nick}> {text}", "{when} <{nick:10}> {text}"),
            ("{ <{nick}> {text}", "{ <{nick:10}> {text}"),
            // No {text}, or two.
            ("<{nick}>", "<{nick:10}>"),
            ("<{nick}> {text} {text}", "<{nick:10}> {text} {text}"),
            // Tags that don't pair, and a color that isn't one.
            ("</b><{nick}> {text}", "</b><{nick:10}> {text}"),
            ("<b><{nick}> {text}", "<b><{nick:10}> {text}"),
            ("<b>x</i><{nick}> {text}", "<b>x</i><{nick:10}> {text}"),
            ("<span class=\"sparkly\">{nick}</span> {text}", "<span class=\"sparkly\">{nick:10}</span> {text}"),
            // The width on the wrong line, or after the text.
            ("<{nick}> [{time}]<br>{text}", "<{nick:10}> [{time}]<br>{text}"),
            ("{text} <{nick}>", "{text} <{nick:10}>"),
        ]
        for (source, expected) in broken {
            #expect(MessageTemplate.settingNickWidth(MessageTemplate.nickWidth(steppingUpFrom: nil), in: source) == expected, "\(source)")
        }
        // A wrong width reads as near as it can, so a step makes it right.
        #expect(MessageTemplate.nickField(in: "<{nick:99}> {text}")?.width == 40)
        #expect(MessageTemplate.nickField(in: "<{nick:0}> {text}")?.width == 1)
        #expect(MessageTemplate.nickField(in: "<{nick:99999999999999999999}> {text}")?.width == 40)
        #expect(MessageTemplate.nickField(in: "<{nick:}> {text}")?.width == nil)
        #expect(MessageTemplate.nickField(in: "<{nick:wide}> {text}")?.width == nil)
        #expect(MessageTemplate.nickField(in: "<{nick:wide}> {text}")?.hasWidth == true)
        #expect(MessageTemplate.settingNickWidth(39, in: "<{nick:99}> {text}") == "<{nick:39}> {text}")
        #expect(MessageTemplate.settingNickWidth(10, in: "<{nick:wide}> {text}") == "<{nick:10}> {text}")
        // The width a step writes parses: the problem was the width.
        #expect(MessageTemplate("<{nick:39}> {text}") != nil)
        // Over the length a field can hold for a format, nothing is read.
        #expect(MessageTemplate.nickField(in: "{nick} {text}" + String(repeating: "x", count: 5_000)) == nil)
    }

    /// Reading the nicks doesn't change what the parser says: the
    /// problems are as they were.
    @Test func findingTheNickLeavesTheParserAsItWas() {
        #expect(problem("{Time} <{nick}> {text}") == "Fields are lowercase: write {time}.")
        #expect(problem("</b>{nick} {text}") == "</b> has no <b> before it.")
        #expect(problem("<b>x</i>{nick} {text}") == "<b> isn't closed before </i>.")
        #expect(problem("<b>{nick} {text}") == "<b> isn't closed: add </b>.")
        #expect(problem("{nick:8} {nick:9} {text}") == "Only one {nick} can have a width: write {nick} for the others.")
        if case .failure(let twice) = MessageTemplate.parse("{nick:8} {nick:9} {text}") {
            #expect(twice.offset == 9, "the second width's offset")
        }
    }

    // MARK: Markdown

    @Test func readsMarkdownEmphasisAndCode() throws {
        #expect(try segments("**{nick}** {text}") == [.field(.nick(width: nil), Self.bold), .literal(" ", .plain), .field(.text, .plain)])
        #expect(try segments("__{nick}__ {text}") == [.field(.nick(width: nil), Self.bold), .literal(" ", .plain), .field(.text, .plain)])
        #expect(try segments("*{nick}* {text}") == [.field(.nick(width: nil), Self.italic), .literal(" ", .plain), .field(.text, .plain)])
        #expect(try segments("_on_ {text}") == [.literal("on", Self.italic), .literal(" ", .plain), .field(.text, .plain)])
        #expect(try segments("**bold *both***{text}") == [
            .literal("bold ", Self.bold), .literal("both", Style(bold: true, italic: true)), .field(.text, .plain),
        ])
        // Fields work inside code.
        #expect(try segments("`[{time}]` {text}") == [
            .literal("[", Style(code: true)), .field(.time(pattern: nil), Style(code: true)), .literal("]", Style(code: true)),
            .literal(" ", .plain), .field(.text, .plain),
        ])
    }

    /// As in Markdown, a delimiter with nothing to emphasize is a
    /// character: an action's `* nick`, a lone backtick, snake_case.
    @Test func unmatchedDelimitersAreText() throws {
        #expect(plain(try MessageTemplate.parse("* {nick} {text}").get()) == "* {nick} {text}")
        #expect(try segments("* {nick} {text}").first == .literal("* ", .plain))
        #expect(try segments("** {text}") == [.literal("** ", .plain), .field(.text, .plain)])
        #expect(try segments("a ` b {text}") == [.literal("a ` b ", .plain), .field(.text, .plain)])
        #expect(try segments("snake_case_name {text}") == [.literal("snake_case_name ", .plain), .field(.text, .plain)])
        #expect(try segments("2*3*4 {text}").contains(.literal("3", Self.italic)), "* inside a word is emphasis, as in Markdown")
        #expect(try segments("***{nick}*** {text}") == [.field(.nick(width: nil), Style(bold: true, italic: true)), .literal(" ", .plain), .field(.text, .plain)])
        #expect(try segments("*a **b** c*{text}") == [
            .literal("a ", Self.italic), .literal("b", Style(bold: true, italic: true)), .literal(" c", Self.italic), .field(.text, .plain),
        ])
        #expect(try segments("*open {text}") == [.literal("*open ", .plain), .field(.text, .plain)])
    }

    @Test func backslashMakesMarkupText() throws {
        #expect(try segments(#"\*\*{nick}\*\* {text}"#) == [
            .literal("**", .plain), .field(.nick(width: nil), .plain), .literal("** ", .plain), .field(.text, .plain),
        ])
        #expect(try segments(#"\{nick\} {text}"#) == [.literal("{nick} ", .plain), .field(.text, .plain)])
        #expect(try segments(#"\<br> {text}"#) == [.literal("<br> ", .plain), .field(.text, .plain)])
        #expect(try segments(#"\` \_ \\ {text}"#) == [.literal(#"` _ \ "#, .plain), .field(.text, .plain)])
        // A backslash before anything else is itself.
        #expect(try segments(#"a\b {text}"#) == [.literal(#"a\b "#, .plain), .field(.text, .plain)])
    }

    // MARK: HTML

    @Test func readsEveryTag() throws {
        for br in ["<br>", "<br/>", "<br />", "<BR>"] {
            #expect(try segments("{nick}\(br){text}") == [.field(.nick(width: nil), .plain), .lineBreak, .field(.text, .plain)], "\(br)")
        }
        #expect(try segments("<b>{nick}</b>{text}") == [.field(.nick(width: nil), Self.bold), .field(.text, .plain)])
        #expect(try segments("<i>{nick}</i>{text}") == [.field(.nick(width: nil), Self.italic), .field(.text, .plain)])
        #expect(try segments("<u>{nick}</u>{text}") == [.field(.nick(width: nil), Style(underline: true)), .field(.text, .plain)])
        #expect(try segments("<small>{time}</small> {text}") == [
            .field(.time(pattern: nil), Style(small: true)), .literal(" ", .plain), .field(.text, .plain),
        ])
        #expect(try segments("<B><I>x</I></B>{text}") == [.literal("x", Style(bold: true, italic: true)), .field(.text, .plain)])
        // A line break in the template is a break, as <br> is.
        #expect(try segments("{nick}\n{text}") == [.field(.nick(width: nil), .plain), .lineBreak, .field(.text, .plain)])
        #expect(try segments("{nick}\r\n{text}") == [.field(.nick(width: nil), .plain), .lineBreak, .field(.text, .plain)])
    }

    @Test func spansNameThemeColors() throws {
        for name in MessageTemplate.ColorName.allCases {
            #expect(try segments("<span class=\"\(name.rawValue)\">x</span>{text}").first == .literal("x", Style(color: name)))
        }
        for spelled in ["class='accent'", "class=accent", "class = \"accent\"", "class=“accent”", "CLASS=\"Accent\""] {
            #expect(try segments("<span \(spelled)>x</span>{text}").first == .literal("x", Style(color: .accent)), "\(spelled)")
        }
        let colors = MessageTemplate.ColorName.allCases.map(\.rawValue).joined(separator: ", ")
        #expect(problem("<span>x</span>{text}") == "<span> needs a theme color, like <span class=\"secondary\">. The colors: \(colors).")
        #expect(problem("<span style=\"color: red\">x</span>{text}") == "<span> needs a theme color, like <span class=\"secondary\">. The colors: \(colors).")
        #expect(problem("<span class=\"red\">x</span>{text}") == "There's no theme color called “red”. The colors: \(colors).")
        #expect(problem("<span class=\"#ff0000\">x</span>{text}") == "<span> needs a theme color, like <span class=\"secondary\">. The colors: \(colors).")
    }

    @Test func refusesTagsThatDontPair() {
        #expect(problem("<b>{nick} {text}") == "<b> isn't closed: add </b>.")
        #expect(problem("{nick}</i> {text}") == "</i> has no <i> before it.")
        #expect(problem("<b><i>{nick}</b></i> {text}") == "<i> isn't closed before </b>.")
        #expect(problem("<b class=\"x\">{nick}</b> {text}") == "<b> takes nothing else: write <b>.")
    }

    /// Only the tags it knows: anything else in angle brackets is text, so
    /// `<{nick}>` is a `<`, the nick and a `>`.
    @Test func otherAngleBracketsAreText() throws {
        #expect(try segments("<{nick}> {text}") == [
            .literal("<", .plain), .field(.nick(width: nil), .plain), .literal("> ", .plain), .field(.text, .plain),
        ])
        #expect(try segments("<div>{text}</div>") == [.literal("<div>", .plain), .field(.text, .plain), .literal("</div>", .plain)])
        #expect(try segments("<script>alert(1)</script>{text}") == [.literal("<script>alert(1)</script>", .plain), .field(.text, .plain)])
        #expect(try segments("<img src=x> a < b > c {text}") == [.literal("<img src=x> a < b > c ", .plain), .field(.text, .plain)])
        #expect(try segments("<bx>{text}") == [.literal("<bx>", .plain), .field(.text, .plain)])
        #expect(try segments("<<b>x</b>{text}") == [.literal("<", .plain), .literal("x", Self.bold), .field(.text, .plain)])
    }

    @Test func notesMarkupAroundTheText() throws {
        #expect(try MessageTemplate.parse("**{text}**").get().stylesText)
        #expect(try MessageTemplate.parse("<span class=\"accent\">{text}</span>").get().stylesText)
        #expect(try !MessageTemplate.parse("**{nick}** {text}").get().stylesText)
    }

    // MARK: Leaving out a field

    /// With timestamps off, `{time}` goes with what's stuck to it; a line
    /// without a nick loses `<{nick}>`. One space of two stays.
    @Test func leavesOutAFieldWithItsPunctuation() throws {
        func without(_ kind: MessageTemplate.FieldKind, _ source: String) throws -> String {
            plain(try MessageTemplate.parse(source).get().removing(kind))
        }
        #expect(try without(.time, "<{nick}> [{time}]<br>{text}") == "<{nick}>|{text}")
        #expect(try without(.time, "({time}) **{nick}:** {text}") == "{nick}: {text}")
        #expect(try without(.time, "<{nick}> {text} <small>{time}</small>") == "<{nick}> {text}")
        #expect(try without(.time, "[{time:yyyy-MM-dd HH:mm:ss}] <{nick}> {text}") == "<{nick}> {text}")
        #expect(try without(.time, "{nick} {time} {text}") == "{nick} {text}")
        #expect(try without(.time, "{nick}{time}{text}") == "{nick}{text}")
        #expect(try without(.nick, "<{nick}> [{time}]<br>{text}") == "[{time}]|{text}")
        #expect(try without(.nick, "-{nick}- {text}") == "{text}")
        #expect(try without(.nick, "{time} {nick} {text}") == "{time} {text}")
        // An account that isn't known goes with its brackets, and only
        // them: what follows them stays.
        #expect(try without(.account, "<{mode}{nick}> ({account}) {text}") == "<{mode}{nick}> {text}")
        #expect(try without(.account, "{nick} [{account}]<br>{text}") == "{nick}|{text}")
        #expect(try without(.account, "{nick} ({account}): {text}") == "{nick}: {text}")
        #expect(try without(.account, "{nick}({account}){text}") == "{nick}{text}")
        #expect(try without(.account, "x({account}) {text}") == "x {text}")
        #expect(try without(.account, "({account}) {nick}: {text}") == "{nick}: {text}")
        // Without brackets, the word stuck to it.
        #expect(try without(.account, "{nick}@{account}: {text}") == "{nick} {text}")
        #expect(try without(.time, "{nick} ({time}): {text}") == "{nick}: {text}")
        // The text never goes.
        #expect(try without(.text, "<{nick}> {text}") == "<{nick}> {text}")
        // Nothing to leave out.
        #expect(try without(.time, "<{nick}> {text}") == "<{nick}> {text}")
    }

    // MARK: A time with brackets of its own

    /// For a timestamp format that writes its own brackets: the pair right
    /// around `{time}` goes, so Name Above doesn't draw `[[12:34:56]]`.
    @Test func leavesOutTheBracketsAroundTheTime() throws {
        func unbracketed(_ source: String) throws -> String {
            plain(try MessageTemplate.parse(source).get().unbracketingTime())
        }
        #expect(try unbracketed("<{nick}> [{time}]<br>{text}") == "<{nick}> {time}|{text}")
        #expect(try unbracketed("<small>[{time}]</small> {text}") == "{time} {text}")
        #expect(try unbracketed("[{time}][{time}] {text}") == "{time}{time} {text}")
        // Only a pair, only around chat's time, and only right around it.
        #expect(try unbracketed("[{time} {text}") == "[{time} {text}")
        #expect(try unbracketed("({time}) {text}") == "({time}) {text}")
        #expect(try unbracketed("[{time:HH:mm}] {text}") == "[{time:HH:mm}] {text}")
        #expect(try unbracketed("[ {time} ] {text}") == "[ {time} ] {text}")
        // Name Above's templates themselves are as they were.
        #expect(CustomMessageFormat.nameAbove.templates?.message == "<{nick}> [{time}]<br>{text}")
    }

    // MARK: Built-in formats

    @Test func builtInFormatsParseAndDiffer() throws {
        #expect(CustomMessageFormat.builtIn == [.nameAbove, .instantMessage, .timeAfter, .logFile])
        #expect(CustomMessageFormat.custom.templates == nil)
        for format in CustomMessageFormat.builtIn {
            let sources = try #require(format.templates)
            for kind in MessageTemplateKind.allCases {
                #expect(MessageTemplate(sources[kind]) != nil, "\(format) \(kind)")
                #expect(!sources[kind].isEmpty, "\(format) has its own \(kind) template")
            }
            let set = MessageTemplateSet(format: format, custom: MessageTemplateSources(message: "ignored"))
            #expect(set.problems.isEmpty, "\(format)")
        }
        #expect(CustomMessageFormat.nameAbove.templates?.message == "<{nick}> [{time}]<br>{text}")
        #expect(SettingKey.chatMessageTemplate.defaultValue == "<{nick}> [{time}]<br>{text}")
        #expect(SettingKey.chatCustomFormat.defaultValue == .nameAbove)
        #expect(CustomMessageFormat.fallback == .nameAbove)
    }

    /// An empty action or notice template draws like a message; one with a
    /// problem draws the fallback's and says why, the others keep theirs.
    @Test func setsFallBackKindByKind() throws {
        let own = MessageTemplateSet(sources: MessageTemplateSources(message: "{nick}: {text}"))
        #expect(own.problems.isEmpty)
        #expect(own.action == own.message)
        #expect(own.notice == own.message)

        let fallback = try #require(CustomMessageFormat.fallback.templates)
        let badAction = MessageTemplateSet(sources: MessageTemplateSources(message: "{nick}: {text}", action: "<b>{nick} {text}"))
        #expect(badAction.problems.keys.sorted { $0.rawValue < $1.rawValue } == [.action])
        #expect(badAction.action == MessageTemplate(fallback.action))
        #expect(badAction.message == MessageTemplate("{nick}: {text}"))
        #expect(badAction.notice == badAction.message)

        // A bad message template: every kind left empty draws the
        // fallback's own template of its kind, so actions still read "* bob".
        let badMessage = MessageTemplateSet(sources: MessageTemplateSources(message: "{nick}"))
        #expect(badMessage.problems[.message]?.message == "Add {text}, where the message goes.")
        #expect(badMessage.message == MessageTemplate(fallback.message))
        #expect(badMessage.action == MessageTemplate(fallback.action))
        #expect(badMessage.notice == MessageTemplate(fallback.notice))
        #expect(MessageTemplateSet.fallback.problems.isEmpty)
    }

    // MARK: Settings

    @Test func settingsAreDocumentedAndDecode() throws {
        #expect(SettingKey.chatLayout.value(from: .string("custom")) == .custom)
        // An unknown format (from a newer Vela, say) is Name Above.
        #expect(SettingKey.chatCustomFormat.value(from: .string("sparkles")) == .nameAbove)
        #expect(SettingKey.chatCustomFormat.value(from: .string("logFile")) == .logFile)
        for key in ["chat.customFormat", "chat.messageTemplate", "chat.actionTemplate", "chat.noticeTemplate"] {
            let descriptor = try #require(SettingsCatalog.descriptor(forKey: key), "\(key)")
            #expect(!descriptor.summary.isEmpty)
            #expect(descriptor.settingsCategory == .chat, "\(key)")
        }
        #expect(SettingsCatalog.descriptor(forKey: "chat.customFormat")?.enumValues == ["nameAbove", "instantMessage", "timeAfter", "logFile", "custom"])
        #expect(SettingsCatalog.descriptor(forKey: "chat.layout")?.enumValues?.contains("custom") == true)
        #expect(MessageTemplateKind.allCases.map(\.settingKey.key) == ["chat.messageTemplate", "chat.actionTemplate", "chat.noticeTemplate"])
        // Written out in SettingKeys for the website's reference: Name Above's.
        #expect(SettingKey.chatMessageTemplate.defaultValue == CustomMessageFormat.nameAbove.templates?.message)
    }

    /// The JSON editor's warnings for a template with a problem.
    @Test func theValidatorFlagsABadTemplateOnlyWhenAsked() {
        let text = #"{ "chat.messageTemplate": "{nick}" }"#
        #expect(SettingsValidator.diagnostics(for: text).isEmpty, "no type problem: it's a string")
    }
}
