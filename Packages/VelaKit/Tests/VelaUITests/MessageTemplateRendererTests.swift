// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import SwiftUI
import Testing
@testable import VelaCore
import VelaStore
import VelaTheme
@testable import VelaUI

/// The custom layout's rows: a format filled in with a message's nick and
/// time, around the message as Vela draws messages. What people send is
/// never markup.
@MainActor
@Suite("Message templates, filled in")
struct MessageTemplateRendererTests {
    private static let time = Date(timeIntervalSince1970: 1_800_000_007)
    private let theme = ResolvedTheme.fallbackDark

    /// `time` in `pattern`, in this Mac's time zone, as the rows draw it.
    private static func at(_ pattern: String) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = pattern
        return formatter.string(from: time)
    }

    private static let hm = at("HH:mm")

    private func style(_ format: CustomMessageFormat = .nameAbove, custom: MessageTemplateSources? = nil, showTimestamps: Bool = true) -> ChatStyle {
        var style = ChatStyle()
        style.layout = .custom
        style.timestampPattern = "HH:mm"
        style.timestampLocaleIdentifier = "en_US_POSIX"
        style.showTimestamps = showTimestamps
        style.customTemplates = MessageTemplateSet(format: format, custom: custom ?? MessageTemplateSources(message: "{text}"))
        return style
    }

    /// A format filled in, as text: the lines before the message's
    /// (`header`), the text either side of it on its line, and the lines
    /// after it.
    private struct Filled {
        var header: String?
        var prefix: String?
        var suffix: String?
        var footer: String?
        var parts: MessageTemplateParts
    }

    private func fill(
        _ style: ChatStyle, kind: MessageTemplateKind = .message, nick: String? = "alice", nickColor: Color = .pink
    ) -> Filled {
        let parts = MessageTemplateRenderer.parts(
            kind: kind, nick: nick, time: Self.time, nickColor: nickColor,
            templates: style.customTemplates, style: style, theme: theme
        )
        func plain(_ text: AttributedString?) -> String? { text.map { String($0.characters) } }
        return Filled(header: plain(parts.header), prefix: plain(parts.prefix), suffix: plain(parts.suffix), footer: plain(parts.footer), parts: parts)
    }

    // MARK: The built-in formats

    @Test func eachBuiltInFormatFillsIn() {
        // Name Above: a line before the message's, which has nothing else.
        let nameAbove = fill(style(.nameAbove))
        #expect(nameAbove.header == "<alice> [\(Self.hm)]")
        #expect(nameAbove.prefix == nil && nameAbove.suffix == nil && nameAbove.footer == nil)
        #expect(nameAbove.parts.headerHasNick)
        #expect(fill(style(.nameAbove), kind: .action, nick: "bob").header == "* bob [\(Self.hm)]")
        #expect(fill(style(.nameAbove), kind: .notice, nick: "NickServ").header == "-NickServ- [\(Self.hm)]")

        #expect(fill(style(.instantMessage)).prefix == "(\(Self.hm)) alice: ")
        #expect(fill(style(.instantMessage), kind: .action, nick: "bob").prefix == "(\(Self.hm)) * bob ")

        let timeAfter = fill(style(.timeAfter))
        #expect(timeAfter.prefix == "<alice> ")
        #expect(timeAfter.suffix == " \(Self.hm)")

        #expect(fill(style(.logFile)).prefix == "[\(Self.at("yyyy-MM-dd HH:mm:ss"))] <alice> ")
    }

    /// With Show timestamps off, the time goes with its brackets; a line
    /// without a nick loses the nick's.
    @Test func leavesOutTheTimeAndAMissingNick() {
        #expect(fill(style(.nameAbove, showTimestamps: false)).header == "<alice>")
        #expect(fill(style(.instantMessage, showTimestamps: false)).prefix == "alice: ")
        #expect(fill(style(.timeAfter, showTimestamps: false)).suffix == nil)
        let noNick = fill(style(.nameAbove), kind: .notice, nick: nil)
        #expect(noNick.header == "[\(Self.hm)]")
        #expect(!noNick.parts.headerHasNick)
        #expect(fill(style(.nameAbove), nick: "").header == "[\(Self.hm)]")
        // Neither: no line above at all.
        #expect(fill(style(.nameAbove, showTimestamps: false), nick: nil).header == nil)
    }

    /// Lines before the message's are its header, lines after it its
    /// footer: the message's own text never holds a line break.
    @Test func linesAroundTheMessageAreTheirOwn() {
        let source = "A<br>B {nick}<br>{text} x<br>{time}<br>end"
        let filled = fill(style(.custom, custom: MessageTemplateSources(message: source)))
        #expect(filled.header == "A\nB alice")
        #expect(filled.prefix == nil)
        #expect(filled.suffix == " x")
        #expect(filled.footer == "\(Self.hm)\nend")
        #expect(filled.parts.headerHasNick)
        #expect(String(filled.parts.composed(with: AttributedString("hi")).characters) == "A\nB alice\nhi x\n\(Self.hm)\nend")
        // On the message's line, the nick is in its text.
        let oneLine = fill(style(.custom, custom: MessageTemplateSources(message: "[{time}]<br>{nick}: {text}")))
        #expect(oneLine.header == "[\(Self.hm)]")
        #expect(oneLine.prefix == "alice: ")
        #expect(!oneLine.parts.headerHasNick)
    }

    /// A timestamp format with brackets of its own: `[{time}]` doesn't draw
    /// them twice. Other brackets and a pattern of the template's own are
    /// as written.
    @Test func aTimeWithItsOwnBracketsIsntBracketedTwice() {
        var bracketed = style(.nameAbove)
        bracketed.timestampPattern = "[HH:mm:ss]"
        let written = Self.at("[HH:mm:ss]")
        #expect(fill(bracketed).header == "<alice> \(written)")
        #expect(fill(bracketed, kind: .action, nick: "bob").header == "* bob \(written)")
        bracketed.customTemplates = MessageTemplateSet(format: .instantMessage, custom: MessageTemplateSources(message: ""))
        #expect(fill(bracketed).prefix == "(\(written)) alice: ")
        bracketed.customTemplates = MessageTemplateSet(format: .logFile, custom: MessageTemplateSources(message: ""))
        #expect(fill(bracketed).prefix == "[\(Self.at("yyyy-MM-dd HH:mm:ss"))] <alice> ")
        // Without brackets of its own, the format's stay.
        #expect(fill(style(.nameAbove)).header == "<alice> [\(Self.hm)]")
    }

    /// `{time:…}` has a pattern of its own; `{time}` follows chat's.
    @Test func timeFieldsFollowTheirPattern() {
        let custom = style(.custom, custom: MessageTemplateSources(message: "{time} {time:HH:mm:ss} {time:h a} {text}"))
        #expect(fill(custom).prefix == "\(Self.hm) \(Self.at("HH:mm:ss")) \(Self.at("h a")) ")
    }

    // MARK: What people send

    /// A nick is text: `**`, `<br>` and `{nick}` in one show as they are,
    /// and don't change the format's own markup.
    @Test func aNickIsNeverMarkup() {
        #expect(fill(style(.nameAbove), nick: "**bold**").header == "<**bold**> [\(Self.hm)]")
        #expect(fill(style(.nameAbove), nick: "a<br>b").header == "<a<br>b> [\(Self.hm)]")
        #expect(fill(style(.nameAbove), nick: "{nick}").header == "<{nick}> [\(Self.hm)]")
        #expect(fill(style(.nameAbove), nick: "{time}").header == "<{time}> [\(Self.hm)]")
        #expect(fill(style(.nameAbove), nick: #"\<b\>"#).header == "<\\<b\\>> [\(Self.hm)]")
    }

    /// The message goes into `{text}` as Vela draws messages: its own
    /// renderer, never the template's parser.
    @Test func aMessageIsNeverMarkup() throws {
        let palette = MessageTextPalette.cached(theme: theme, style: style())
        let options = MessageTextOptions(renderFormatting: true, selfNick: "doug", underlinesLinks: false)
        for text in ["**not bold**", "a <br> b", "{nick} said {text}", "<b>x</b> <span class=\"accent\">y</span>", "`code` *x* _y_"] {
            let rendered = MessageTextRenderer.render(text, palette: palette, options: options)
            #expect(String(rendered.attributed.characters) == text, "\(text)")
            #expect(rendered.attributed.runs.allSatisfy { $0.inlinePresentationIntent == nil }, "no Markdown styling in \(text)")
        }
    }

    // MARK: Colors and fonts

    @Test func drawsInTheThemesColors() throws {
        let parts = fill(style(.nameAbove), nickColor: .pink).parts
        let prefix = try #require(parts.header)
        let runs = Array(prefix.runs)
        // `<`, the nick, `> [`, the time and `]`.
        #expect(runs.count >= 4)
        let bracket = try #require(prefix.runs.first)
        #expect(bracket.foregroundColor == theme[ThemeKey.chatSecondaryForeground])
        let nick = try #require(prefix.runs.first { String(prefix[$0.range].characters) == "alice" })
        #expect(nick.foregroundColor == .pink)
        #expect(nick.font == style().font(size: style().fontSize, weight: .semibold))
        let time = try #require(prefix.runs.first { String(prefix[$0.range].characters).contains(":") })
        #expect(time.foregroundColor == theme[ThemeKey.chatTimestamp])

        // An action's and a notice's own text in their colors.
        let action = try #require(fill(style(.nameAbove), kind: .action).parts.header)
        #expect(action.runs.first?.foregroundColor == theme[ThemeKey.chatAction])
        let notice = try #require(fill(style(.nameAbove), kind: .notice).parts.header)
        #expect(notice.runs.first?.foregroundColor == theme[ThemeKey.chatNotice])
    }

    @Test func spansAndStylesUseTokens() throws {
        let source = #"<span class="accent">[</span>**{nick}**<span class="nick">:</span> <u>x</u> `y` {text}"#
        let parts = fill(style(.custom, custom: MessageTemplateSources(message: source)), nickColor: .mint).parts
        let prefix = try #require(parts.prefix)
        func run(_ text: String) throws -> AttributedString.Runs.Run {
            try #require(prefix.runs.first { String(prefix[$0.range].characters) == text }, "\(text)")
        }
        #expect(try run("[").foregroundColor == theme[ThemeKey.accentText])
        #expect(try run("alice").font == style().font(size: style().fontSize, weight: .bold))
        #expect(try run("alice").foregroundColor == .mint)
        #expect(try run(":").foregroundColor == .mint, "<span class=\"nick\"> is the sender's color")
        #expect(try run("x").underlineStyle == .single)
        #expect(try run("y").font == style().monospaceFont(size: style().fontSize).weight(.regular))
    }

    /// The nick's color is worked out only when the format shows the nick.
    @Test func asksForTheNickColorOnlyWhenNeeded() {
        var asked = 0
        func color() -> Color {
            asked += 1
            return .pink
        }
        let noNick = style(.custom, custom: MessageTemplateSources(message: "[{time}] {text}"))
        _ = MessageTemplateRenderer.parts(kind: .message, nick: "alice", time: Self.time, nickColor: color(), templates: noNick.customTemplates, style: noNick, theme: theme)
        #expect(asked == 0)
        let twice = style(.custom, custom: MessageTemplateSources(message: "{nick} <span class=\"nick\">»</span> {text}"))
        _ = MessageTemplateRenderer.parts(kind: .message, nick: "alice", time: Self.time, nickColor: color(), templates: twice.customTemplates, style: twice, theme: theme)
        #expect(asked == 1, "once per row, however often it's used")
    }

    /// The templates resolve once per style and theme: a row only fills
    /// them in.
    @Test func resolvesOncePerStyle() {
        let style = style(.instantMessage)
        let first = MessageTemplateRenderer.resolved(kind: .message, hasNick: true, templates: style.customTemplates, style: style, theme: theme)
        let again = MessageTemplateRenderer.resolved(kind: .message, hasNick: true, templates: style.customTemplates, style: style, theme: theme)
        #expect(first.prefix.count == again.prefix.count)
        #expect(first.header.isEmpty)
        let above = self.style(.nameAbove)
        #expect(!MessageTemplateRenderer.resolved(kind: .message, hasNick: true, templates: above.customTemplates, style: above, theme: theme).header.isEmpty)
    }

    // MARK: Settings to style

    @Test func theStyleReadsTheFormatSettings() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("VelaTemplates-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let settings = SettingsStore(fileURL: directory.appendingPathComponent("settings.json"), watchForChanges: false)
        settings[.chatLayout] = .custom
        #expect(ChatStyle(settings: settings).customTemplates == MessageTemplateSet(format: .nameAbove, custom: MessageTemplateSources(message: "")))
        settings[.chatCustomFormat] = .logFile
        #expect(ChatStyle(settings: settings).customTemplates.message == MessageTemplate(CustomMessageFormat.logFile.templates!.message))
        // Your own templates count only with Write Your Own.
        settings[.chatMessageTemplate] = "{nick} » {text}"
        #expect(ChatStyle(settings: settings).customTemplates.message == MessageTemplate(CustomMessageFormat.logFile.templates!.message))
        settings[.chatCustomFormat] = .custom
        #expect(ChatStyle(settings: settings).customTemplates.message == MessageTemplate("{nick} » {text}"))
        settings[.chatMessageTemplate] = "{nick}"
        let fallen = ChatStyle(settings: settings).customTemplates
        #expect(fallen.message == MessageTemplate(CustomMessageFormat.nameAbove.templates!.message))
        #expect(fallen.problems[.message] != nil)
    }

    @Test func avatarsGetAGutterSizedToTheFormat() {
        var plain = style(.nameAbove)
        plain.showAvatars = false
        #expect(CustomMetrics(style: plain).textX == 0)
        var above = style(.nameAbove)
        above.showAvatars = true
        #expect(CustomMetrics(style: above).gutter == above.avatarSize)
        var oneLine = style(.instantMessage)
        oneLine.showAvatars = true
        // A line's height at 13 points: 13 × 1.35, rounded.
        #expect(Double(CustomMetrics(style: oneLine).gutter) == 18)
        #expect(CustomMetrics(style: oneLine).textX == CustomMetrics(style: oneLine).gutter + 8)
    }

    // MARK: The editor

    @Test func insertingWrapsTheSelectionOrTypesAtTheCursor() throws {
        let text = "<{nick}> {text}"
        let nick = try #require(text.range(of: "{nick}"))
        let bold = try #require(TemplateInsertion.markup.first { $0.id == "bold" })
        let wrapped = TemplateInsertion.apply(bold, to: text, selection: .selection(nick))
        #expect(wrapped.text == "<**{nick}**> {text}")
        #expect(wrapped.text.distance(from: wrapped.text.startIndex, to: wrapped.selection.lowerBound) == 9)
        let time = try #require(TemplateInsertion.fields.first { $0.id == "time" })
        let typed = TemplateInsertion.apply(time, to: "{text}", selection: nil)
        #expect(typed.text == "{text}{time}")
        let accent = TemplateInsertion.color(.accent)
        let empty = TemplateInsertion.apply(accent, to: "{text}", selection: .selection(text.startIndex..<text.startIndex))
        #expect(empty.text == "<span class=\"accent\"></span>{text}")
        #expect(empty.text.distance(from: empty.text.startIndex, to: empty.selection.lowerBound) == 21, "the cursor inside the span")
        // A selection that's out of date types at the end instead.
        let long = "{nick} said: {text}"
        let stale = TemplateInsertion.apply(time, to: "{text}", selection: .selection(long.index(long.startIndex, offsetBy: 12)..<long.endIndex))
        #expect(stale.text == "{text}{time}")
    }

    @Test func theProblemLineSaysWhatsWrong() {
        #expect(TemplateProblemLine.state(kind: .message, source: "<{nick}> {text}") == .fine)
        #expect(TemplateProblemLine.state(kind: .action, source: "") == .usesMessage)
        #expect(TemplateProblemLine.state(kind: .message, source: "**{text}**") == .stylesText)
        #expect(TemplateProblemLine.state(kind: .message, source: "") == .problem(MessageTemplateProblem("The format is empty. Add {text}, where the message goes.")))
        #expect(TemplateProblemLine.state(kind: .notice, source: "<b>{text}") == .problem(MessageTemplateProblem("<b> isn't closed: add </b>.", at: 0)))
    }

    @Test func theJSONEditorWarnsAboutABadTemplate() {
        let text = """
        {
          "chat.messageTemplate": "<b>{nick} {text}",
          "chat.actionTemplate": "",
          "chat.noticeTemplate": "{user} {text}"
        }
        """
        let diagnostics = SettingsValidator.diagnostics(for: text, extraChecks: JSONTemplateChecks.extraChecks)
        let messages = diagnostics.filter { $0.kind == .extraCheck }.map { "\($0.key ?? ""): \($0.message)" }.sorted()
        #expect(messages == [
            "chat.messageTemplate: <b> isn't closed: add </b>. The format draws Name Above's until it's fixed.",
            "chat.noticeTemplate: There's no field called {user}. Use {nick}, {time} or {text}. The format draws Name Above's until it's fixed.",
        ])
    }
}
