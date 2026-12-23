// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppKit
import SwiftUI
import Testing
@testable import VelaCore
import VelaStore
import VelaTestKit
import VelaTheme
@testable import VelaUI

/// A custom format with a nick width (`<{nick:10}> {text}`): the message's
/// line filled in as columns, measured once per style, with the whole nick
/// in what VoiceOver and the previews read.
@MainActor
@Suite("Nick width columns")
struct NickColumnTests {
    private static let time = Date(timeIntervalSince1970: 1_800_000_007)
    private let theme = ResolvedTheme.fallbackDark

    private static func at(_ pattern: String) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = pattern
        return formatter.string(from: time)
    }

    static func style(_ message: String, action: String = "", pattern: String = "HH:mm", fontSize: Double = 13, showTimestamps: Bool = true) -> ChatStyle {
        var style = ChatStyle()
        style.layout = .custom
        style.fontSize = fontSize
        style.timestampPattern = pattern
        style.timestampLocaleIdentifier = "en_US_POSIX"
        style.showTimestamps = showTimestamps
        style.customTemplates = MessageTemplateSet(format: .custom, custom: MessageTemplateSources(message: message, action: action))
        return style
    }

    private func parts(_ style: ChatStyle, kind: MessageTemplateKind = .message, nick: String? = "alice", mode: String = "", account: String? = nil, time: Date = Self.time) -> MessageTemplateParts {
        MessageTemplateRenderer.parts(
            kind: kind, nick: nick, mode: mode, account: account, time: time, nickColor: .pink,
            templates: style.customTemplates, style: style, theme: theme
        )
    }

    private func plain(_ text: AttributedString?) -> String? { text.map { String($0.characters) } }

    /// How wide SwiftUI draws `text` in `font`.
    private func drawn(_ text: String, _ font: Font) -> CGFloat {
        NSHostingView(rootView: Text(verbatim: text).font(font).fixedSize()).fittingSize.width
    }

    // MARK: Filling in

    /// The message's line in three: before the nick's word, the word up to
    /// and with the whole nick, and the rest of it to the text. The text
    /// itself has no prefix of its own.
    @Test func aNickWidthFillsInItsColumns() throws {
        let filled = parts(Self.style("[{time}] <{nick:10}> {text}"))
        let column = try #require(filled.column)
        #expect(plain(column.lead) == "[\(Self.at("HH:mm"))] ")
        #expect(plain(column.cell) == "<alice")
        #expect(plain(column.after) == "> ")
        #expect(filled.prefix == nil && filled.header == nil && filled.footer == nil)
        // A nick far longer than the width is whole: the view cuts it short.
        let long = try #require(parts(Self.style("<{nick:4}> {text}"), nick: "a_rather_long_nickname").column)
        #expect(plain(long.cell) == "<a_rather_long_nickname")
        // Read as one (the previews' VoiceOver label), the nick whole.
        #expect(plain(parts(Self.style("<{nick:4}> {text}"), nick: "a_rather_long_nickname").composed(with: AttributedString("hi"))) == "<a_rather_long_nickname> hi")
        // Without a width, as it always was.
        let classic = parts(Self.style("<{nick}> {text}"))
        #expect(classic.column == nil)
        #expect(plain(classic.prefix) == "<alice> ")
    }

    /// The lines around the message's are as they were; an action's own
    /// template can have a width of its own.
    @Test func linesAroundTheColumnStayTheirOwn() throws {
        let filled = parts(Self.style("{time}<br><{nick:8}>: {text} <small>{time}</small><br>end"))
        #expect(plain(filled.header) == Self.at("HH:mm"))
        #expect(plain(filled.column?.cell) == "<alice")
        #expect(plain(filled.column?.after) == ">: ")
        #expect(plain(filled.suffix) == " \(Self.at("HH:mm"))")
        #expect(plain(filled.footer) == "end")
        let action = parts(Self.style("<{nick:8}> {text}", action: "* {nick:8} {text}"), kind: .action)
        #expect(plain(action.column?.lead) == "* ")
        #expect(plain(action.column?.cell) == "alice")
        #expect(plain(action.column?.after) == " ")
    }

    /// `{mode}` in the nick's word moves with it; an unknown account goes
    /// with its brackets, as in any format; a line without a nick keeps the
    /// column, empty, and the room its brackets took, so its text lines up.
    @Test func emptyFieldsAndBrackets() throws {
        let style = Self.style("<{mode}{nick:8}> ({account}) {text}")
        #expect(plain(parts(style, mode: "@", account: "al").column?.cell) == "<@alice")
        #expect(plain(parts(style, mode: "@", account: "al").column?.after) == "> (al) ")
        #expect(plain(parts(style).column?.cell) == "<alice")
        #expect(plain(parts(style).column?.after) == "> ")
        let nobody = try #require(parts(style, nick: nil).column)
        #expect(nobody.cell == nil)
        #expect(plain(nobody.after) == " ")
        #expect(nobody.cellWidth == nobody.metrics.cellWidth + nobody.metrics.closingWidth)
        #expect(nobody.metrics == parts(style).column?.metrics)
        #expect(parts(style, nick: "").column?.cell == nil)
        // With timestamps off, the time goes with its brackets, and the
        // lead with it.
        let untimed = try #require(parts(Self.style("[{time}] <{nick:8}> {text}", showTimestamps: false)).column)
        #expect(untimed.lead == nil)
        #expect(untimed.metrics.leadWidth == 0)
    }

    // MARK: Measuring

    /// The cell is the nick's word up to the nick and the width's
    /// characters of the nick's font, "0"s, as SwiftUI draws them; it grows
    /// with the text size and is the same for every nick.
    @Test func theCellIsTheWidthsCharactersOfTheChatFont() throws {
        for size in [11.0, 13, 20, 34] {
            let style = Self.style("<{nick:10}> {text}", fontSize: size)
            let metrics = try #require(parts(style).column?.metrics)
            let tens = drawn("<" + String(repeating: "0", count: 10), style.nickFont)
            #expect(metrics.cellWidth >= tens, "\(size): \(metrics.cellWidth) for \(tens)")
            #expect(metrics.cellWidth <= tens + 2.5, "\(size): \(metrics.cellWidth) for \(tens)")
            // (`fittingSize` rounds a lone character up to a whole point.)
            #expect(abs(metrics.closingWidth - drawn(">", style.bodyFont)) < 1)
            #expect(parts(style, nick: "a_rather_long_nickname").column?.metrics == metrics)
            // Twelve characters of the chat font for the text, at least.
            #expect(abs(metrics.minimumTextWidth - drawn(String(repeating: "0", count: 12), style.bodyFont)) <= 1.5)
        }
        let small = try #require(parts(Self.style("<{nick:10}> {text}", fontSize: 13)).column?.metrics)
        let large = try #require(parts(Self.style("<{nick:10}> {text}", fontSize: 26)).column?.metrics)
        #expect(large.cellWidth > small.cellWidth * 1.9)
        // A width of 4 is about 4/10 of a width of 10.
        let four = try #require(parts(Self.style("{nick:4} {text}", fontSize: 13)).column?.metrics)
        let ten = try #require(parts(Self.style("{nick:10} {text}", fontSize: 13)).column?.metrics)
        #expect(abs(four.cellWidth / ten.cellWidth - 0.4) < 0.05)
        // Bold or code: measured in that font.
        let code = try #require(parts(Self.style("`{nick:10}` {text}")).column?.metrics)
        #expect(code.cellWidth >= drawn(String(repeating: "0", count: 10), Self.style("{text}").monospaceFont(size: 13).weight(.semibold)))
    }

    /// The lead is as wide as its widest time, two-digit hours and all, so
    /// 9:41 and 10:41 put the nick in the same place; times are drawn in
    /// tabular digits.
    @Test func theLeadIsAsWideAsTheWidestTime() throws {
        let style = Self.style("[{time}] <{nick:10}> {text}", pattern: "h:mm a")
        let metrics = try #require(parts(style).column?.metrics)
        #expect(metrics.leadWidth >= drawn("[10:58 PM] ", style.timestampFont) - 0.5)
        let morning = Calendar.current.date(bySettingHour: 9, minute: 41, second: 0, of: Self.time)!
        let later = Calendar.current.date(bySettingHour: 10, minute: 41, second: 0, of: Self.time)!
        #expect(parts(style, time: morning).column?.metrics == parts(style, time: later).column?.metrics)
        // Tabular digits, as the other layouts' times.
        let lead = try #require(parts(style).column?.lead)
        let time = try #require(lead.runs.first { String(lead[$0.range].characters).contains(":") })
        #expect(time.font == Font.system(size: max(9, style.fontSize - 2), weight: .regular).monospacedDigit())
        // A pattern of its own is measured in its own format.
        let dated = try #require(parts(Self.style("[{time:yyyy-MM-dd HH:mm:ss}] <{nick:10}> {text}")).column?.metrics)
        #expect(dated.leadWidth >= drawn("[2026-12-28 22:58:58] ", style.timestampFont) - 0.5)
    }

    /// Resolved once per style: a row fills the measured columns in.
    @Test func measuresOncePerStyle() {
        let style = Self.style("[{time}] <{nick:10}> {text}")
        let first = MessageTemplateRenderer.resolved(kind: .message, hasNick: true, templates: style.customTemplates, style: style, theme: theme)
        let again = MessageTemplateRenderer.resolved(kind: .message, hasNick: true, templates: style.customTemplates, style: style, theme: theme)
        #expect(first.column?.metrics == again.column?.metrics)
        #expect(first.column != nil)
    }
}

extension LinkSelectionTests {
    /// Rows of a format with a nick width, laid out in an offscreen window
    /// as the list lays them out: the text starts at the same place on
    /// every line, whatever the nick, wraps under itself, and goes under
    /// the column where there isn't room for it beside. Nested in the
    /// serialized `LinkSelectionTests` with the other suites that use
    /// offscreen windows.
    @MainActor
    @Suite("Nick width columns, laid out", .serialized)
    struct NickColumnLayoutTests {
        @MainActor
        private final class Frames {
            var values: [String: CGRect] = [:]
        }

        private static let nicks = ["bob", "alice", "a_rather_long_nickname", ""]
        private static let long = "a longer message, so you can see where it wraps onto a second line and how the format sits beside it"

        /// Each nick's row, `width` wide: where its text is, and its row.
        private func layOut(_ style: ChatStyle, width: CGFloat) async throws -> [String: CGRect] {
            let frames = Frames()
            let theme = ResolvedTheme.fallbackDark
            let rows = VStack(alignment: .leading, spacing: 4) {
                ForEach(Self.nicks, id: \.self) { nick in
                    let parts = MessageTemplateRenderer.parts(
                        kind: .message, nick: nick, time: Date(timeIntervalSince1970: 1_800_000_007), nickColor: .pink,
                        templates: style.customTemplates, style: style, theme: theme
                    )
                    if let column = parts.column {
                        NickColumnLine(column: column) {
                            Text(verbatim: nick == "alice" ? Self.long : "hello")
                                .font(style.bodyFont)
                                .fixedSize(horizontal: false, vertical: true)
                                .onGeometryChange(for: CGRect.self, of: { $0.frame(in: .named("rows")) }) { frames.values["text " + nick] = $0 }
                        }
                        .onGeometryChange(for: CGRect.self, of: { $0.frame(in: .named("rows")) }) { frames.values["row " + nick] = $0 }
                    }
                }
            }
            .frame(width: width, alignment: .topLeading)
            .coordinateSpace(.named("rows"))
            .environment(\.chatStyle, style)
            .environment(\.theme, theme)
            let host = NSHostingView(rootView: rows)
            let window = NSWindow(contentRect: CGRect(x: -9000, y: -9000, width: width, height: 900), styleMask: [.borderless], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = host
            window.orderFrontRegardless()
            defer {
                window.orderOut(nil)
                window.contentView = nil
            }
            let laidOut = await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(20)) {
                host.layoutSubtreeIfNeeded()
                return frames.values.count == Self.nicks.count * 2
            }
            #expect(laidOut, "\(frames.values)")
            return frames.values
        }

        /// The text starts at the same place on every line, a long nick
        /// cut short rather than pushing it, and a long message wraps under
        /// its own first word, never under the nick.
        @Test func theTextLinesUpWhateverTheNick() async throws {
            let style = NickColumnTests.style("[{time}] <{nick:8}> {text}")
            let frames = try await layOut(style, width: 520)
            let xs = Self.nicks.compactMap { frames["text " + $0]?.minX }
            #expect(xs.count == Self.nicks.count)
            #expect((xs.max() ?? 0) - (xs.min() ?? 0) < 0.5, "\(xs)")
            let x = try #require(xs.first)
            let metrics = try #require(MessageTemplateRenderer.parts(
                kind: .message, nick: "bob", time: .now, nickColor: .pink, templates: style.customTemplates, style: style, theme: .fallbackDark
            ).column?.metrics)
            // After the time and the cell, and the `> ` after it.
            #expect(x >= metrics.leadWidth + metrics.cellWidth)
            #expect(x <= metrics.leadWidth + metrics.cellWidth + metrics.closingWidth + 8)
            // The long nick's row is one line tall, as bob's: cut short.
            let bob = try #require(frames["row bob"])
            let longNick = try #require(frames["row a_rather_long_nickname"])
            #expect(abs(longNick.height - bob.height) < 1, "\(longNick) against \(bob)")
            // alice's message wraps, every line of it beside the column.
            let wrapped = try #require(frames["text alice"])
            #expect(wrapped.height > bob.height * 1.6, "\(wrapped)")
            #expect(wrapped.maxX <= 520 + 0.5)
        }

        /// Where the text would have less than 12 characters beside the
        /// column, as with a wide one on a small iPhone at the largest text
        /// sizes, it goes under it, the whole row wide, on every row.
        @Test func aNarrowRowPutsTheTextUnderTheColumn() async throws {
            let style = NickColumnTests.style("[{time}] <{nick:10}> {text}", fontSize: 40)
            let frames = try await layOut(style, width: 375)
            for nick in Self.nicks {
                let text = try #require(frames["text " + nick], "\(nick)")
                #expect(text.minX < 0.5, "\(nick): \(text)")
                #expect(text.minY > 20, "\(nick): \(text)")
            }
        }
    }
}
