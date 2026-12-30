// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI
import VelaCore
import VelaStore
import VelaTheme

/// A short sample conversation rendered with the live chat style (layout,
/// fonts, spacing, timestamps, join/part display, nick colors, avatars,
/// formatting and large emoji), so Messages settings preview instantly.
/// In the custom layout, with its templates (`CustomTemplatesStyle`).
struct MessageSamplePreview: View {
    /// The first lines only, for a shorter preview (the setup guide's);
    /// nil for all of them.
    var lineCount: Int?

    var body: some View {
        MessageSampleLines(lineCount: lineCount)
            .modifier(CustomTemplatesStyle())
    }
}

/// ``MessageSamplePreview``'s lines, in the style it's given.
private struct MessageSampleLines: View {
    @Environment(\.theme) private var theme
    @Environment(\.chatStyle) private var style
    @Environment(\.reducesMotion) private var reduceMotion
    /// Links underline here as in the chat: only with
    /// `\.underlinesLinks`.
    @Environment(\.underlinesLinks) private var underlinesLinks
    /// The first lines only, for a shorter preview (the setup guide's);
    /// nil for all of them.
    var lineCount: Int?

    private enum Kind {
        case message, mention, link, join, quit, formatted, emoji
    }

    private struct Line: Identifiable {
        let id: Int
        let kind: Kind
        let nick: String
        let text: String
        let minute: Int
        var isSelf = false
        var isEvent: Bool { kind == .join || kind == .quit }
    }

    private static let selfNick = "doug"

    private static let lines: [Line] = [
        Line(id: 0, kind: .mention, nick: "alice", text: "doug: have you tried the new tab stacks?", minute: 2),
        Line(id: 1, kind: .message, nick: "bob", text: "pill tabs in the title bar are lovely", minute: 3),
        Line(id: 2, kind: .link, nick: "bob", text: "theme docs: ", minute: 3),
        Line(id: 3, kind: .join, nick: "carol", text: "", minute: 4),
        Line(id: 4, kind: .quit, nick: "dave", text: "Ping timeout", minute: 4),
        Line(id: 5, kind: .formatted, nick: selfNick, text: "", minute: 5, isSelf: true),
        Line(id: 6, kind: .emoji, nick: "alice", text: "🎉", minute: 5),
    ]

    /// 2 PM today; in a demo with `--demo-clock`, minutes before its time,
    /// as a screenshot's status bar shows it.
    private static let baseDate: Date = {
        if DemoClock.isSet, let minute = Calendar.current.dateInterval(of: .minute, for: DemoClock.now) {
            return minute.start.addingTimeInterval(-6 * 60 + 9)
        }
        return Calendar.current.date(bySettingHour: 14, minute: 0, second: 9, of: Date()) ?? Date()
    }()

    var body: some View {
        content
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(theme[ThemeKey.chatBackground])
            .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .strokeBorder(theme[ThemeKey.settingsBorder])
            )
            .animation(reduceMotion ? nil : .snappy(duration: 0.18), value: style)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Preview of chat messages with the current settings")
            // A picture: without the trait the Mac gives it no role at all.
            .accessibilityAddTraits(.isImage)
    }

    @ViewBuilder
    private var content: some View {
        // As in the message list: `chat.messageSpacing` above each message,
        // in every layout, and none between the lines of one sender's run.
        switch style.layout {
        case .classic:
            let rows = rows
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                    classicRow(row).padding(.top, gapAbove(index, in: rows))
                }
            }
        case .columns:
            let rows = rows
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                    columnsRow(row).padding(.top, gapAbove(index, in: rows))
                }
            }
        case .grouped:
            VStack(alignment: .leading, spacing: style.messageSpacing) {
                ForEach(groups, id: \.first?.id) { group in groupedBlock(group) }
            }
        case .custom:
            // Every message has the whole format, so the same space above
            // each.
            VStack(alignment: .leading, spacing: style.messageSpacing) {
                ForEach(rows) { row in customRow(row) }
            }
        }
    }

    // MARK: Rows

    /// Lines after applying the join/part setting: events are shown, folded
    /// into one summary line (id -1), or dropped.
    private var rows: [Line] {
        var result: [Line] = []
        for line in Self.lines.prefix(lineCount ?? Self.lines.count) {
            guard line.isEvent else { result.append(line); continue }
            switch style.joinPart {
            case .show: result.append(line)
            case .hide: continue
            case .collapse:
                if !result.contains(where: { $0.id == -1 }) {
                    result.append(Line(id: -1, kind: .join, nick: "", text: "", minute: line.minute))
                }
            }
        }
        return result
    }

    /// Consecutive messages from one sender become a group; events stand alone.
    private var groups: [[Line]] {
        var groups: [[Line]] = []
        for line in rows {
            if let last = groups.last?.last, continues(line, after: last) {
                groups[groups.count - 1].append(line)
            } else {
                groups.append([line])
            }
        }
        return groups
    }

    /// Whether `line` continues `previous`'s run: the same sender, soon
    /// enough, and neither an event (nor the folded joins and parts).
    private func continues(_ line: Line, after previous: Line) -> Bool {
        !line.isEvent && !previous.isEvent && previous.nick == line.nick
            && Double(line.minute - previous.minute) * 60 <= style.groupingInterval
    }

    /// The space above row `index` of `rows` in the one-line layouts.
    private func gapAbove(_ index: Int, in rows: [Line]) -> CGFloat {
        guard index > 0 else { return 0 }
        return continues(rows[index], after: rows[index - 1]) ? style.groupedMessageSpacing : style.messageSpacing
    }

    private func classicRow(_ line: Line) -> some View {
        let slot = placement(for: line, layout: .classic).slot
        let time = slot == .leadingColumn
            ? Text(verbatim: timestamp(line) + " ").font(style.timestampFont).foregroundStyle(theme[ThemeKey.chatTimestamp])
            : Text(verbatim: "")
        var content: Text
        if line.isEvent || line.id == -1 {
            content = eventText(line)
        } else {
            let nick = Text(verbatim: "<\(line.nick)> ").font(style.nickFont).foregroundStyle(nickColor(line))
            content = Text("\(nick)\(messageText(line))")
        }
        if slot == .inline {
            content = Text("\(content)\(inlineTime(line))")
        }
        return arranged(
            Text("\(time)\(content)")
                .font(style.bodyFont)
                .lineSpacing(style.lineSpacing)
                .foregroundStyle(theme[ThemeKey.chatForeground])
                .fixedSize(horizontal: false, vertical: true),
            line: line,
            slot: slot
        )
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 1)
        .background(highlight(line))
    }

    private func columnsRow(_ line: Line) -> some View {
        let slot = placement(for: line, layout: .columns).slot
        let nickWidth = min(style.columnsNickWidth, 200)
        return VStack(alignment: .leading, spacing: 2) {
            if slot == .above {
                // In the text column, so the nick stays level with the text.
                smallTime(line)
                    .padding(.leading, nickWidth + 8)
            }
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                if slot == .leadingColumn {
                    Text(timestamp(line))
                        .font(style.timestampFont)
                        .foregroundStyle(theme[ThemeKey.chatTimestamp])
                        .fixedSize()
                }
                Group {
                    if line.isEvent || line.id == -1 {
                        Text(line.id == -1 ? "" : (line.kind == .join ? "→" : "←"))
                            .foregroundStyle(theme[ThemeKey.chatEvent])
                    } else {
                        Text(line.nick).font(style.nickFont).foregroundStyle(nickColor(line))
                    }
                }
                .lineLimit(1)
                .frame(width: nickWidth, alignment: .trailing)
                arranged(
                    Group {
                        if line.isEvent || line.id == -1 {
                            if slot == .inline {
                                Text("\(eventText(line, includeArrow: false))\(inlineTime(line))")
                            } else {
                                eventText(line, includeArrow: false)
                            }
                        } else {
                            messageText(line)
                        }
                    }
                    .lineSpacing(style.lineSpacing)
                    .fixedSize(horizontal: false, vertical: true),
                    line: line,
                    slot: slot == .above ? nil : slot
                )
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .font(style.bodyFont)
        .foregroundStyle(theme[ThemeKey.chatForeground])
        .padding(.vertical, 1)
        .background(highlight(line))
    }

    @ViewBuilder
    private func groupedBlock(_ group: [Line]) -> some View {
        let first = group[0]
        let avatarSize = max(26, style.fontSize * 2.3)
        // Without avatars, match the message list's slim time gutter.
        let metrics = GroupedMetrics(style: style)
        let textInset = style.showAvatars ? avatarSize + 10 : metrics.gutter + metrics.spacing
        // Only the group's first message shows its time.
        let slot = placement(for: first, layout: .grouped).slot
        if first.isEvent || first.id == -1 {
            eventText(first)
                .font(style.metaFont)
                .padding(.leading, textInset)
                .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            HStack(alignment: slot == .gutter && !style.showAvatars ? .firstTextBaseline : .top, spacing: 10) {
                if style.showAvatars {
                    VStack(spacing: 3) {
                        AvatarView(nick: first.nick, size: avatarSize, isSelf: first.isSelf)
                        if slot == .gutter {
                            // As in the list: centered when it fits, else
                            // flush right with the avatar.
                            let time = Text(verbatim: plainTimestamp(first))
                                .font(style.gutterTimestampFont)
                                .foregroundStyle(theme[ThemeKey.chatTimestamp])
                                .lineLimit(1)
                            ViewThatFits(in: .horizontal) {
                                time.fixedSize()
                                time
                                    .minimumScaleFactor(0.7)
                                    .frame(width: avatarSize + 10, alignment: .trailing)
                                    .frame(width: avatarSize, alignment: .trailing)
                            }
                        }
                    }
                    .frame(width: avatarSize)
                } else if slot == .gutter {
                    Text(verbatim: plainTimestamp(first))
                        .font(style.gutterTimestampFont)
                        .foregroundStyle(theme[ThemeKey.chatTimestamp])
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .frame(width: max(0, textInset - 10), alignment: .trailing)
                } else {
                    Color.clear.frame(width: max(0, textInset - 10), height: 1)
                }
                VStack(alignment: .leading, spacing: style.lineSpacing + 1) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(first.nick)
                            .font(style.nickFont)
                            .foregroundStyle(nickColor(first))
                        if slot == .header {
                            Text(timestamp(first))
                                .font(style.timestampFont)
                                .foregroundStyle(theme[ThemeKey.chatTimestamp])
                        } else if slot == .trailingColumn {
                            Spacer(minLength: 12)
                            Text(verbatim: plainTimestamp(first))
                                .font(style.timestampFont)
                                .foregroundStyle(theme[ThemeKey.chatTimestamp])
                                .fixedSize()
                        }
                    }
                    ForEach(group) { line in
                        messageText(line)
                            .font(style.bodyFont)
                            .lineSpacing(style.lineSpacing)
                            .foregroundStyle(theme[ThemeKey.chatForeground])
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(highlight(line))
                            // As in the list: outside the message's colors.
                            .padding(.top, line.id == first.id ? 0 : style.groupedMessageSpacing)
                        if slot == .below, line.id == first.id {
                            smallTime(first)
                        }
                    }
                }
            }
        }
    }

    /// A message in the custom layout's format, made as the list makes it
    /// (`MessageTemplateRenderer`), or an event with its time after it.
    @ViewBuilder
    private func customRow(_ line: Line) -> some View {
        let metrics = CustomMetrics(style: style)
        if line.isEvent || line.id == -1 {
            let text = style.showTimestamps ? Text("\(eventText(line))\(inlineTime(line))") : eventText(line)
            text
                .font(style.metaFont)
                .padding(.leading, metrics.textX)
                .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            let parts = MessageTemplateRenderer.parts(
                kind: .message, nick: line.nick, time: Self.baseDate.addingTimeInterval(Double(line.minute) * 60),
                nickColor: nickColor(line), templates: style.customTemplates, style: style, theme: theme
            )
            HStack(alignment: .top, spacing: metrics.spacing) {
                if style.showAvatars {
                    AvatarView(nick: line.nick, size: metrics.gutter, isSelf: line.isSelf)
                }
                Group {
                    if let column = parts.column {
                        // A nick width: header, the column's line, footer.
                        VStack(alignment: .leading, spacing: 1) {
                            if let header = parts.header { previewText(header) }
                            NickColumnLine(column: column) {
                                previewText(messageAttributed(line) + (parts.suffix ?? AttributedString()))
                            }
                            if let footer = parts.footer { previewText(footer) }
                        }
                    } else {
                        previewText(parts.composed(with: messageAttributed(line)))
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(highlight(line))
        }
    }

    /// A custom-layout message's text, or a part of it.
    private func previewText(_ text: AttributedString) -> some View {
        Text(text)
            .font(style.bodyFont)
            .lineSpacing(style.lineSpacing)
            .foregroundStyle(theme[ThemeKey.chatForeground])
            .fixedSize(horizontal: false, vertical: true)
    }

    /// `messageText(_:)` as attributed text, for the custom layout's one
    /// `Text` with the format around it.
    private func messageAttributed(_ line: Line) -> AttributedString {
        switch line.kind {
        case .mention:
            var mention = AttributedString("doug")
            mention.foregroundColor = theme[ThemeKey.chatMention]
            mention.inlinePresentationIntent = .stronglyEmphasized
            return mention + AttributedString(String(line.text.dropFirst(4)))
        case .link:
            var link = AttributedString("vela.chat/themes")
            link.foregroundColor = theme[ThemeKey.chatLink]
            if underlinesLinks { link.underlineStyle = .single }
            return AttributedString(line.text) + link
        case .formatted:
            guard style.renderFormatting else { return AttributedString("Vela 0.1 is out 🚀") }
            var bold = AttributedString("Vela 0.1")
            bold.inlinePresentationIntent = .stronglyEmphasized
            var colored = AttributedString("out")
            colored.foregroundColor = theme.ircColor(4)?.color ?? theme[ThemeKey.chatError]
            colored.inlinePresentationIntent = .emphasized
            return bold + AttributedString(" is ") + colored + AttributedString(" 🚀")
        case .emoji:
            var emoji = AttributedString(line.text)
            emoji.font = style.font(size: style.largeEmoji ? style.fontSize * 2.2 : style.fontSize)
            return emoji
        default:
            return AttributedString(line.text)
        }
    }

    // MARK: Pieces

    private func timestamp(_ line: Line) -> String {
        style.layout == .classic ? style.bracketedTimestamp(Self.date(of: line)) : plainTimestamp(line)
    }

    private func plainTimestamp(_ line: Line) -> String {
        style.timestamp(Self.date(of: line))
    }

    private static func date(of line: Line) -> Date {
        baseDate.addingTimeInterval(Double(line.minute) * 60)
    }

    /// Where the message list would draw this line's time.
    private func placement(for line: Line, layout: ChatLayout) -> TimestampPlacement {
        let position = style.timestampPosition(for: layout)
        if line.isEvent || line.id == -1 {
            return .event(layout: layout, position: position, showTimestamps: style.showTimestamps)
        }
        return .message(layout: layout, position: position, isContinuation: false, isHovered: false, showTimestamps: style.showTimestamps)
    }

    /// The time on a small line of its own (Top and Bottom).
    private func smallTime(_ line: Line) -> some View {
        Text(verbatim: plainTimestamp(line))
            .font(style.gutterTimestampFont)
            .foregroundStyle(theme[ThemeKey.chatTimestamp])
            .fixedSize()
    }

    /// An event's time after its text.
    private func inlineTime(_ line: Line) -> Text {
        Text(verbatim: "  " + plainTimestamp(line))
            .font(style.gutterTimestampFont)
            .foregroundStyle(theme[ThemeKey.chatTimestamp])
    }

    /// `content` with the time at the right edge, or on a line above or
    /// below it; as it is for the other slots.
    @ViewBuilder
    private func arranged(_ content: some View, line: Line, slot: TimestampSlot?) -> some View {
        switch slot {
        case .trailingColumn:
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                content.frame(maxWidth: .infinity, alignment: .leading)
                Text(verbatim: plainTimestamp(line))
                    .font(style.timestampFont)
                    .foregroundStyle(theme[ThemeKey.chatTimestamp])
                    .fixedSize()
            }
        case .above:
            VStack(alignment: .leading, spacing: 2) {
                smallTime(line)
                content
            }
        case .below:
            VStack(alignment: .leading, spacing: 2) {
                content
                smallTime(line)
            }
        default:
            content
        }
    }

    private func nickColor(_ line: Line) -> Color {
        if line.isSelf { return theme[ThemeKey.chatSelfNick] }
        return style.colorNicks ? theme.nickColor(for: line.nick).color : theme[ThemeKey.chatForeground]
    }

    private func messageText(_ line: Line) -> Text {
        switch line.kind {
        case .mention:
            let mention = Text(verbatim: "doug").foregroundStyle(theme[ThemeKey.chatMention]).bold()
            return Text("\(mention)\(Text(verbatim: String(line.text.dropFirst(4))))")
        case .link:
            let link = Text(verbatim: "vela.chat/themes").foregroundStyle(theme[ThemeKey.chatLink]).underline(underlinesLinks)
            return Text("\(Text(verbatim: line.text))\(link)")
        case .formatted:
            if style.renderFormatting {
                let red = theme.ircColor(4)?.color ?? theme[ThemeKey.chatError]
                let bold = Text(verbatim: "Vela 0.1").bold()
                let colored = Text(verbatim: "out").foregroundStyle(red).italic()
                return Text("\(bold) is \(colored) 🚀")
            }
            return Text(verbatim: "Vela 0.1 is out 🚀")
        case .emoji:
            return Text(verbatim: line.text).font(style.font(size: style.largeEmoji ? style.fontSize * 2.2 : style.fontSize))
        default:
            return Text(verbatim: line.text)
        }
    }

    private func eventText(_ line: Line, includeArrow: Bool = true) -> Text {
        let text: String
        let key: String
        if line.id == -1 {
            text = (includeArrow ? "⇄ " : "") + "carol joined, dave quit"
            key = ThemeKey.chatEvent
        } else if line.kind == .join {
            text = (includeArrow ? "→ " : "") + "\(line.nick) joined #vela"
            key = ThemeKey.chatEventJoin
        } else {
            text = (includeArrow ? "← " : "") + "\(line.nick) quit (\(line.text))"
            key = ThemeKey.chatEventQuit
        }
        return Text(verbatim: text).foregroundStyle(theme[key])
    }

    @ViewBuilder
    private func highlight(_ line: Line) -> some View {
        if line.kind == .mention {
            HStack(spacing: 0) {
                Rectangle().fill(theme[ThemeKey.chatHighlightBorder]).frame(width: 2)
                Rectangle().fill(theme[ThemeKey.chatHighlightBackground])
            }
            .padding(.horizontal, -6)
            .padding(.vertical, -2)
        }
    }
}
