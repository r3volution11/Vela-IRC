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
        _ style: ChatStyle, kind: MessageTemplateKind = .message, nick: String? = "alice", mode: String = "", account: String? = nil,
        nickColor: Color = .pink
    ) -> Filled {
        let parts = MessageTemplateRenderer.parts(
            kind: kind, nick: nick, mode: mode, account: account, time: Self.time, nickColor: nickColor,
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

    /// `{mode}` is the sender's status prefix, `{account}` their account:
    /// an empty mode is nothing, an unknown account goes with what's stuck
    /// to it.
    @Test func modeAndAccountFillIn() {
        let custom = style(.custom, custom: MessageTemplateSources(message: "<{mode}{nick}> ({account}) {text}"))
        #expect(fill(custom, mode: "@", account: "alice_dev").prefix == "<@alice> (alice_dev) ")
        #expect(fill(custom, mode: "+", account: nil).prefix == "<+alice> ")
        #expect(fill(custom, mode: "", account: "").prefix == "<alice> ")
        #expect(fill(custom, mode: "~", account: "doug").prefix == "<~alice> (doug) ")
        // On a line of its own, before the message.
        let above = style(.custom, custom: MessageTemplateSources(message: "{mode}{nick} [{account}]<br>{text}"))
        #expect(fill(above, mode: "%", account: "a").header == "%alice [a]")
        #expect(fill(above).header == "alice")
        // In an action's and a notice's own template too.
        let kinds = style(.custom, custom: MessageTemplateSources(message: "{text}", action: "* {mode}{nick} {text}", notice: "-{nick}@{account}- {text}"))
        #expect(fill(kinds, kind: .action, mode: "@").prefix == "* @alice ")
        #expect(fill(kinds, kind: .notice, nick: "NickServ", account: "NickServ").prefix == "-NickServ@NickServ- ")
        #expect(fill(kinds, kind: .notice, nick: "NickServ").prefix == "-NickServ ")
    }

    /// A row's `{mode}` is the status its line came with
    /// (`ChatLine.senderStatus`), before its sender's now: "" when they had
    /// none. A line that recorded nothing shows theirs now.
    @Test func aRowDrawsTheStatusItsLineCameWith() {
        let session = NetworkSession(config: NetworkConfig(name: "Test", host: "irc.test", nick: "doug"), database: nil)
        let buffer = BufferModel(id: BufferID(networkID: UUID(), foldedName: "#vela"), name: "#vela", kind: .channel)
        buffer.setMember(Member(nick: "alice", prefixes: "+"), forKey: "alice")
        let controller = MessageListController(buffer: buffer, session: session)
        controller.prepareSenders(
            MessageListController.SenderLookup(showsMode: true, showsAccount: false, caseMapping: .rfc1459, modes: ["@": "o", "+": "v"], selfAccount: nil),
            statusCount: buffer.memberStatusCount
        )
        let custom = style(.custom, custom: MessageTemplateSources(message: "<{mode}{nick}> {text}", action: "* {mode}{nick} {text}"))
        func prefix(_ status: String?, kind: ChatLineKind = .message) -> String? {
            let line = ChatLine(time: Self.time, kind: kind, nick: "alice", text: "hello", senderStatus: status)
            let parts = MessageTemplateRenderer.parts(for: line, sender: controller.sender(of: line), buffer: buffer, style: custom, theme: theme)
            return parts.prefix.map { String($0.characters) }
        }
        #expect(prefix("@") == "<@alice> ")
        #expect(prefix("@", kind: .action) == "* @alice ")
        #expect(prefix("") == "<alice> ")
        #expect(prefix(nil) == "<+alice> ")
    }

    /// The mode is drawn like the nick beside it, in its color; the account
    /// like the format's own text. Both follow the template's markup.
    @Test func modeAndAccountDrawInTheThemesColors() throws {
        // (A space between the mode and the nick, so they're runs of their
        // own: drawn alike, they'd merge.)
        let custom = style(.custom, custom: MessageTemplateSources(message: "{mode} {nick} <small>{account}</small> **{account}** {text}"))
        let prefix = try #require(fill(custom, mode: "@", account: "acct", nickColor: .mint).parts.prefix)
        let mode = try #require(prefix.runs.first { String(prefix[$0.range].characters) == "@" })
        #expect(mode.foregroundColor == .mint)
        #expect(mode.font == style().font(size: style().fontSize, weight: .semibold))
        let accounts = prefix.runs.filter { String(prefix[$0.range].characters) == "acct" }
        #expect(accounts.count == 2)
        #expect(accounts.allSatisfy { $0.foregroundColor == theme[ThemeKey.chatSecondaryForeground] })
        #expect(accounts.first?.font == style().font(size: max(9, style().fontSize - 2), weight: .regular))
        #expect(accounts.last?.font == style().font(size: style().fontSize, weight: .bold))
        // In a span, the span's color.
        let spanned = style(.custom, custom: MessageTemplateSources(message: #"<span class="accent">{mode}</span>{nick} {text}"#))
        let accent = try #require(fill(spanned, mode: "+").parts.prefix)
        #expect(accent.runs.first?.foregroundColor == theme[ThemeKey.accentText])
    }

    /// An account is text, whatever it holds.
    @Test func anAccountIsNeverMarkup() {
        let custom = style(.custom, custom: MessageTemplateSources(message: "{nick} ({account}) {text}"))
        #expect(fill(custom, account: "**x**").prefix == "alice (**x**) ")
        #expect(fill(custom, account: "<br>{text}").prefix == "alice (<br>{text}) ")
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
        // A mode is drawn in it, but an empty one asks for nothing.
        let mode = style(.custom, custom: MessageTemplateSources(message: "[{mode}] {text}"))
        _ = MessageTemplateRenderer.parts(kind: .message, nick: "alice", time: Self.time, nickColor: color(), templates: mode.customTemplates, style: mode, theme: theme)
        #expect(asked == 1)
        _ = MessageTemplateRenderer.parts(kind: .message, nick: "alice", mode: "@", time: Self.time, nickColor: color(), templates: mode.customTemplates, style: mode, theme: theme)
        #expect(asked == 2)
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
        // As the message list's rows get them (`CustomTemplatesStyle`).
        func templates() -> MessageTemplateSet {
            ChatStyle(settings: settings).withCustomTemplates(from: settings).customTemplates
        }
        #expect(templates() == MessageTemplateSet(format: .nameAbove, custom: MessageTemplateSources(message: "")))
        settings[.chatCustomFormat] = .logFile
        #expect(templates().message == MessageTemplate(CustomMessageFormat.logFile.templates!.message))
        // Your own templates count only with Write Your Own.
        settings[.chatMessageTemplate] = "{nick} » {text}"
        #expect(templates().message == MessageTemplate(CustomMessageFormat.logFile.templates!.message))
        settings[.chatCustomFormat] = .custom
        #expect(templates().message == MessageTemplate("{nick} » {text}"))
        #expect(ChatStyle.customTemplates(in: settings) == templates())
        settings[.chatMessageTemplate] = "{nick}"
        let fallen = templates()
        #expect(fallen.message == MessageTemplate(CustomMessageFormat.nameAbove.templates!.message))
        #expect(fallen.problems[.message] != nil)
        // The window's own style, which every view reads, leaves them out.
        #expect(ChatStyle(settings: settings).customTemplates == .fallback)
        // So do the other layouts' rows.
        settings[.chatLayout] = .classic
        #expect(templates() == .fallback)
    }

    // MARK: What a template change runs (#217)

    /// Whether something read in `read` changed, once.
    private nonisolated final class Told: @unchecked Sendable {
        var isTold = false
    }

    private func told(after change: () -> Void, reading read: () -> Void) -> Bool {
        let told = Told()
        withObservationTracking(read) { told.isTold = true }
        change()
        return told.isTold
    }

    /// The style the windows hand every view (about a hundred read it)
    /// never reads the format or its templates, so typing in the format
    /// editor, or a Nick width step, doesn't run them; its other settings
    /// still do.
    @Test func theWindowsStyleNeverWatchesTheTemplates() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("VelaTemplates-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let settings = SettingsStore(fileURL: directory.appendingPathComponent("settings.json"), watchForChanges: false)
        settings[.chatLayout] = .custom
        settings[.chatCustomFormat] = .custom
        let style = { _ = ChatStyle(settings: settings) }
        #expect(!told(after: { settings[.chatMessageTemplate] = "[{time}] <{nick:12}> {text}" }, reading: style))
        #expect(!told(after: { settings[.chatActionTemplate] = "* {nick} {text}" }, reading: style))
        #expect(!told(after: { settings[.chatNoticeTemplate] = "-{nick}- {text}" }, reading: style))
        #expect(!told(after: { settings[.chatCustomFormat] = .logFile }, reading: style))
        #expect(told(after: { settings[.chatFontSize] = 15 }, reading: style))
        #expect(told(after: { settings[.chatLayout] = .classic }, reading: style))
    }

    /// The rows' templates are watched only in the custom layout, and your
    /// own only while the format is Write Your Own.
    @Test func theRowsWatchTheTemplatesOnlyWhenTheyShowThem() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("VelaTemplates-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let settings = SettingsStore(fileURL: directory.appendingPathComponent("settings.json"), watchForChanges: false)
        let rows = { _ = ChatStyle(settings: settings).withCustomTemplates(from: settings) }
        settings[.chatLayout] = .grouped
        #expect(!told(after: { settings[.chatCustomFormat] = .custom }, reading: rows))
        #expect(!told(after: { settings[.chatMessageTemplate] = "<{nick:10}> {text}" }, reading: rows))
        settings[.chatLayout] = .custom
        settings[.chatCustomFormat] = .logFile
        #expect(!told(after: { settings[.chatMessageTemplate] = "<{nick:11}> {text}" }, reading: rows))
        #expect(told(after: { settings[.chatCustomFormat] = .custom }, reading: rows))
        #expect(told(after: { settings[.chatMessageTemplate] = "<{nick:12}> {text}" }, reading: rows))
        #expect(told(after: { settings[.chatNoticeTemplate] = "-{nick}- {text}" }, reading: rows))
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
        #expect(TemplateInsertion.fields.map(\.before) == ["{nick}", "{mode}", "{account}", "{time}", "{time:HH:mm:ss}", "{text}"])
        #expect(TemplateInsertion.fields.allSatisfy { MessageTemplate.parse($0.before + ($0.id == "text" ? "" : "{text}")).isSuccess })
        let mode = try #require(TemplateInsertion.fields.first { $0.id == "mode" })
        #expect(TemplateInsertion.apply(mode, to: "<{nick}> {text}", selection: .selection(text.index(after: text.startIndex)..<text.index(after: text.startIndex))).text
            == "<{mode}{nick}> {text}")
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
            "chat.noticeTemplate: There's no field called {user}. Use {nick}, {mode}, {account}, {time} or {text}. The format draws Name Above's until it's fixed.",
        ])
    }
}

private extension Result {
    var isSuccess: Bool {
        if case .success = self { return true }
        return false
    }
}
