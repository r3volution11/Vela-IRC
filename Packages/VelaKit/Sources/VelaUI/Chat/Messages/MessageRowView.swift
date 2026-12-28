// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

#if os(macOS)
import AppKit
#else
import UIKit
#endif
import SwiftUI
import VelaCore
import VelaIRC
import VelaStore
import VelaTheme

/// One display item. Equatable so unchanged rows skip body evaluation when
/// the list updates; a new text generation (our nick changed, so mentions
/// are highlighted elsewhere) runs them again, and a new text stamp runs
/// this one again (someone it mentions came or went). So does selecting
/// it with the keyboard, or moving the selection off it: only the
/// selected row gets a `selection`.
struct DisplayItemRow: View, Equatable {
    let item: DisplayItem
    /// `MessageListController.textGeneration`.
    var textGeneration = 0
    /// `MessageListController.textStamp(for:)`.
    var textStamp = 0
    /// `MessageListController.selection`, for the selected row only.
    var selection: RowSelection?
    /// The style it keeps while it's far from the rows in view, after a
    /// new one (`StyleHold`).
    var heldStyle: StyleHold.Held?

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.item == rhs.item && lhs.textGeneration == rhs.textGeneration && lhs.textStamp == rhs.textStamp
            && lhs.selection == rhs.selection && lhs.heldStyle === rhs.heldStyle
    }

    var body: some View {
        #if DEBUG && os(macOS)
        // Vela Dev's Performance HUD counts the rows built.
        let _ = DevCounters.messageRowBodies += 1
        #endif
        row
            .transformEnvironment(\.chatStyle) { [heldStyle] style in
                if let heldStyle { style = heldStyle.style }
            }
    }

    @ViewBuilder private var row: some View {
        switch item {
        case .dayDivider(let date, _):
            DayDividerRow(date: date)
        case .unreadMarker:
            UnreadMarkerRow()
        case .catchUpCard:
            CatchUpCardRow()
        case .line(let lineItem):
            if lineItem.isHidden {
                // Collapsed until it's opened (`HiddenMessageRow`).
                HiddenLineRow(item: lineItem, textGeneration: textGeneration, textStamp: textStamp, selection: selection)
            } else if lineItem.line.kind.isConversation {
                MessageRow(item: lineItem, textGeneration: textGeneration, textStamp: textStamp, selection: selection)
            } else {
                EventRow(line: lineItem.line, textGeneration: textGeneration)
            }
        case .membershipRun(let run):
            MembershipRunRow(run: run, isSelected: selection != nil)
        }
    }
}

// MARK: Message row

/// A message, action or notice in any layout, with hover, highlight,
/// context menu and the hover toolbar.
struct MessageRow: View {
    @Environment(\.theme) private var theme
    @Environment(\.effectiveVibrancy) private var vibrancy
    @Environment(\.chatStyle) private var style
    @Environment(MessageListController.self) private var controller
    @Environment(\.reducesMotion) private var reduceMotion
    let item: LineItem
    /// Not read: a new one makes the row run again and fetch its text anew.
    var textGeneration = 0
    /// Not read either, for the same reason (`DisplayItemRow.textStamp`).
    var textStamp = 0
    /// Selected with the keyboard (`DisplayItemRow.selection`).
    var selection: RowSelection?

    @State private var isHovered = false
    @State private var isPickerOpen = false

    var body: some View {
        #if DEBUG && os(macOS)
        let _ = DevCounters.messageBodyRan?(item.line.id)
        #endif
        let line = item.line
        let rendered = line.isRedacted ? nil : controller.textCache.rendered(line)
        let links = rendered?.links ?? []

        content(rendered)
            .padding(.leading, leadingPadding)
            .padding(.trailing, style.rowHorizontalPadding)
            .padding(.top, topPadding)
            .padding(.bottom, bottomPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background { background(for: line) }
            .devTag(
                "Message row",
                tokens: [
                    ThemeKey.chatForeground,
                    line.isHighlight ? ThemeKey.chatHighlightBackground : line.isSelf ? ThemeKey.chatSelfMessageBackground : ThemeKey.chatBackground,
                    line.isHighlight ? ThemeKey.chatHighlightBorder : nil,
                    isHovered ? ThemeKey.chatHoverBackground : nil,
                    line.isSelf ? ThemeKey.chatSelfNick : nil,
                    style.showTimestamps ? ThemeKey.chatTimestamp : nil,
                ].compactMap { $0 },
                font: style.bodyFont,
                padding: EdgeInsets(top: topPadding, leading: leadingPadding, bottom: bottomPadding, trailing: style.rowHorizontalPadding)
            )
            .overlay(alignment: .leading) {
                if line.isHighlight {
                    Rectangle()
                        .fill(theme[ThemeKey.chatHighlightBorder])
                        .frame(width: 3)
                }
            }
            #if os(iOS)
            // Inside the space between messages, so a long press lifts the
            // message itself.
            .modifier(TouchMessageMenu(line: line, links: links, isPickerOpen: $isPickerOpen))
            #endif
            // The space between messages, outside the row's colors (a
            // mention, the hover, a selection), so they sit evenly around the
            // message. The hover toolbar and the hover area keep it.
            .padding(.top, gapAbove)
            .overlay(alignment: .topTrailing) {
                if showsToolbar {
                    MessageHoverToolbar(line: line, links: links, isPickerOpen: $isPickerOpen)
                        .padding(.trailing, 14 + toolbarTimeInset)
                        .offset(y: -14)
                        .transition(.opacity)
                }
            }
            .contentShape(Rectangle())
            .onHover { hovering in
                // Not while scrolling: the controller holds the change until
                // the scroll ends.
                controller.hoverChanged(hovering, row: line.id) { hovering in
                    guard isHovered != hovering else { return }
                    withAnimation(reduceMotion || controller.isUserScrolling ? nil : .easeOut(duration: 0.08)) {
                        isHovered = hovering
                    }
                }
            }
            #if os(macOS)
            // Right-clicking the message's text opens it too.
            .selectableTextContextMenu {
                MessageMenuItems(line: line, links: links)
            }
            #endif
            .autoTranslation(for: line, isHidden: item.isHidden)
            // VoiceOver's Add Reaction, on the text inside.
            .environment(\.openReactionPicker, ReactionPickerOpener { isPickerOpen = true })
            // No group of its own: the message's text is its one element
            // (`messageAccessibility`), so VoiceOver goes from message to
            // message, link previews after the message they're for.
    }

    @ViewBuilder
    private func content(_ rendered: RenderedText?) -> some View {
        switch style.layout {
        case .classic:
            ClassicMessageContent(item: item, rendered: rendered, isHovered: isHovered)
        case .grouped:
            GroupedMessageContent(item: item, rendered: rendered, isHovered: isHovered)
        case .columns:
            ColumnsMessageContent(item: item, rendered: rendered, isHovered: isHovered)
        case .custom:
            // Looked up here, so a new stamp for a change in the sender's
            // status runs the content again with it.
            CustomMessageContent(item: item, rendered: rendered, isHovered: isHovered, sender: controller.sender(of: item.line))
        }
    }

    /// The toolbar over the hovered message, and on the Mac, the one whose
    /// reaction picker is open (it comes from the toolbar's button). On
    /// iPhone and iPad the picker comes from the message (`TouchMessageMenu`).
    private var showsToolbar: Bool {
        #if os(macOS)
        isHovered || isPickerOpen
        #else
        isHovered
        #endif
    }

    private var leadingPadding: CGFloat {
        style.layout == .grouped ? GroupedMetrics(style: style).leading : style.rowHorizontalPadding
    }

    /// Inside the row's colors, the same above and below its content, so a
    /// mention, the hover or a selection sits evenly around the message,
    /// one line or several, with its nick and time on a line of their own or
    /// beside it. The Modern layout's header line gets a little more room.
    private var rowInset: CGFloat { style.layout == .grouped ? 2 : 1 }

    /// Over the text: the inset less the font's optical shift
    /// (`ChatStyle.rowOpticalShift`), so the text sits in the middle of the
    /// row's colors to the eye, not just by the numbers.
    private var topInset: CGFloat { max(0, rowInset - style.rowOpticalShift) }

    private var topPadding: CGFloat { topInset + (timePlacement.slot == .above ? TimestampLine.rowInset : 0) }

    private var bottomPadding: CGFloat {
        topInset + 2 * style.rowOpticalShift + (timePlacement.slot == .below ? TimestampLine.rowInset : 0)
    }

    /// The space between messages (`chat.messageSpacing`), above the row and
    /// outside its colors: the same in every layout, and
    /// `chat.groupedMessageSpacing` (none, by default) between the lines of
    /// one sender's run. (It was `spacing + 5` above a Modern row and
    /// `spacing / 2 + 1` above a Classic one, with 1 point under each, so
    /// one setting spaced the layouts differently and the colors sat low.)
    private var gapAbove: CGFloat { item.isContinuation ? style.groupedMessageSpacing : style.messageSpacing }

    /// Where the row's time goes, hovered or not (for the row's padding
    /// and the toolbar, which only care about the place).
    private var timePlacement: TimestampPlacement {
        TimestampPlacement.message(
            layout: style.layout,
            position: style.timestampPosition,
            isContinuation: item.isContinuation,
            isHovered: true,
            showTimestamps: style.showTimestamps
        )
    }

    /// With times at the right edge, the hover toolbar sits just left of
    /// them, so hovering a message shows its time rather than covering it.
    private var toolbarTimeInset: CGFloat {
        // Columns stacked (`ColumnsFit`): the time is above the message.
        // Under the name (step 5): nothing at the right edge.
        guard timePlacement.slot == .trailingColumn, style.activeColumnsFit?.isStacked != true,
              style.activeColumnsFit?.timeMode != .underName else { return 0 }
        return TimestampMetrics.toolbarInset(style: style)
    }

    @ViewBuilder
    private func background(for line: ChatLine) -> some View {
        ZStack {
            #if os(iOS)
            // The conversation's own color under the row's: a long press
            // lifts the message on it, not on the system's white or black.
            // (Not on a material, where it would tint the row twice.)
            if vibrancy.material(for: .content) == nil {
                theme[ThemeKey.chatBackground]
            }
            #endif
            // Full-width row colors are part of the conversation's
            // surface: on a material they tint it too, rather than
            // standing out as opaque bands.
            if line.isHighlight {
                theme.surfaceColor(ThemeKey.chatHighlightBackground, on: .content, vibrancy: vibrancy).color
            } else if line.isSelf, theme.color(ThemeKey.chatSelfMessageBackground) != theme.color(ThemeKey.chatBackground) {
                // (The default, chat.background, would tint it twice.)
                theme.surfaceColor(ThemeKey.chatSelfMessageBackground, on: .content, vibrancy: vibrancy).color
            }
            if isHovered {
                theme[ThemeKey.chatHoverBackground]
            }
            if controller.flashedLineID == line.id {
                theme[ThemeKey.chatSelectionBackground]
            }
            if style.layout == .columns {
                ColumnsSeparator()
            }
            // Only on the selected row, so the others carry none of it.
            if let selection {
                MessageSelectionHighlight()
                    // E, as the toolbar's smiley button does.
                    .onChange(of: selection.pickerRequest) { _, request in
                        if request != 0 { isPickerOpen = true }
                    }
                SelectedRowAnchor(id: selection.id)
            }
        }
    }
}

// MARK: Layouts

/// `[12:01] <nick> text`, wrapped lines hanging after the timestamp column
/// (a timestamp format with brackets of its own, `[HH:mm:ss]`, gets no
/// more: `ChatStyle.bracketedTimestamp(_:)`).
/// `chat.timestampPosition.classic` can move the time to the right edge or
/// onto its own line above or below (without brackets there).
struct ClassicMessageContent: View {
    @Environment(\.theme) private var theme
    @Environment(\.chatStyle) private var style
    @Environment(MessageListController.self) private var controller
    let item: LineItem
    let rendered: RenderedText?
    let isHovered: Bool

    var body: some View {
        let line = item.line
        let timeWidth = TimestampMetrics.columnWidth(style: style, bracketed: true)
        let placement = TimestampPlacement.message(
            layout: .classic,
            position: style.classicTimestampPosition,
            isContinuation: item.isContinuation,
            isHovered: isHovered,
            showTimestamps: style.showTimestamps
        )
        VStack(alignment: .leading, spacing: 2) {
            if let reply = item.reply {
                ReplyQuoteView(reply: reply)
                    .padding(.leading, placement.slot == .leadingColumn ? timeWidth + 8 : 0)
            }
            if placement.slot == .above {
                TimestampLine(time: line.time, edge: .top)
            }
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                if placement.slot == .leadingColumn {
                    Text(style.bracketedTimestamp(line.time))
                        .font(style.timestampFont)
                        .foregroundStyle(theme[ThemeKey.chatTimestamp])
                        .frame(width: timeWidth, alignment: .leading)
                        .accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: 2) {
                    MessageBodyText(line: line, rendered: rendered, prefix: prefix(for: line))
                        .messageAccessibility(item: item, rendered: rendered)
                    MessageTranslationView(line: line)
                    if placement.slot == .below {
                        TimestampLine(time: line.time, edge: .bottom)
                    }
                    MessageExtras(line: line, bufferID: controller.buffer.id, isHovered: isHovered, showsMedia: !item.isHidden)
                }
                .trailingTimestamp(line.time, placement)
            }
        }
    }

    private func prefix(for line: ChatLine) -> AttributedString {
        let nick = line.nick ?? ""
        var nickRun = AttributedString(nick)
        nickRun.font = style.nickFont
        nickRun.foregroundColor = theme.nickDisplayColor(line.nick, isSelf: line.isSelf, colorNicks: style.colorNicks, in: controller.buffer)

        func punctuation(_ text: String, _ key: String) -> AttributedString {
            var run = AttributedString(text)
            run.font = style.bodyFont
            run.foregroundColor = theme[key]
            return run
        }

        switch line.kind {
        case .action:
            return punctuation("* ", ThemeKey.chatAction) + nickRun + punctuation(" ", ThemeKey.chatAction)
        case .notice:
            return punctuation("-", ThemeKey.chatNotice) + nickRun + punctuation("- ", ThemeKey.chatNotice)
        default:
            return punctuation("<", ThemeKey.chatSecondaryForeground) + nickRun + punctuation("> ", ThemeKey.chatSecondaryForeground)
        }
    }
}

/// Slack/Discord style: a header (name and time, plus the avatar when
/// enabled) for the first message of a group, bare text for continuations
/// with their time in the gutter on hover.
///
/// `chat.timestampPosition.grouped` moves the first message's time into the
/// gutter (Left), to the right edge (Right) or below the message (Bottom).
/// Continuations show theirs on hover: in the gutter when it has room for a
/// time (avatars, or Left), otherwise at the right edge.
struct GroupedMessageContent: View {
    @Environment(\.theme) private var theme
    @Environment(\.chatStyle) private var style
    @Environment(MessageListController.self) private var controller
    /// With Increase Contrast a notice's "notice" tag has a full-strength outline.
    @Environment(\.increasesContrast) private var increasesContrast
    let item: LineItem
    let rendered: RenderedText?
    let isHovered: Bool

    var body: some View {
        let line = item.line
        let metrics = GroupedMetrics(style: style)
        let placement = TimestampPlacement.message(
            layout: .grouped,
            position: style.groupedTimestampPosition,
            isContinuation: item.isContinuation,
            isHovered: isHovered,
            showTimestamps: style.showTimestamps,
            hoverTimesInGutter: metrics.fitsTimes,
            canHover: Platform.canHover
        )
        VStack(alignment: .leading, spacing: 4) {
            if let reply = item.reply {
                if style.showAvatars {
                    // A connector curls from the avatar up to the quote.
                    ReplyQuoteView(reply: reply, showsArrow: false)
                        .padding(.leading, metrics.gutter + metrics.spacing)
                        .background(alignment: .leading) {
                            ReplyConnector(overshoot: 7)
                                .stroke(theme[ThemeKey.replyQuoteBar], style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
                                .frame(width: metrics.gutter)
                                .accessibilityHidden(true)
                        }
                } else {
                    ReplyQuoteView(reply: reply)
                        .padding(.leading, metrics.textX - metrics.leading)
                }
            }
            HStack(alignment: rowAlignment(placement), spacing: metrics.spacing) {
                gutterView(for: line, width: metrics.gutter, fitsTimes: metrics.fitsTimes, placement: placement)
                VStack(alignment: .leading, spacing: 2) {
                    VStack(alignment: .leading, spacing: 1) {
                        if !item.isContinuation {
                            header(for: line, showsTime: placement.slot == .header)
                        }
                        MessageBodyText(line: line, rendered: rendered)
                    }
                    .messageAccessibility(item: item, rendered: rendered)
                    MessageTranslationView(line: line)
                    if placement.slot == .below {
                        TimestampLine(time: line.time, edge: .bottom)
                    }
                    MessageExtras(line: line, bufferID: controller.buffer.id, isHovered: isHovered, showsMedia: !item.isHidden)
                }
                .trailingTimestamp(line.time, placement)
            }
        }
    }

    /// Continuations line their hover time up with the text. A first
    /// message's time in the margin (Left, without avatars) lines up with
    /// the name; otherwise the avatar hangs from the top.
    private func rowAlignment(_ placement: TimestampPlacement) -> VerticalAlignment {
        if item.isContinuation { return .firstTextBaseline }
        return placement.slot == .gutter && !style.showAvatars ? .firstTextBaseline : .top
    }

    @ViewBuilder
    private func gutterView(for line: ChatLine, width: CGFloat, fitsTimes: Bool, placement: TimestampPlacement) -> some View {
        if item.isContinuation {
            // The time on hover, right-aligned against the text column.
            // Always laid out (invisible otherwise): it gives the gutter the
            // text's baseline. Hidden, a space does that without formatting
            // a time nobody sees. (Only when the gutter has room for a time;
            // otherwise the hover time is at the right edge.)
            let shown = fitsTimes && placement.slot == .gutter && placement.isVisible
            Text(shown ? style.timestamp(line.time) : " ")
                .font(style.gutterTimestampFont)
                .foregroundStyle(theme[ThemeKey.chatTimestamp])
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(width: width, alignment: .trailing)
                .opacity(shown ? 1 : 0)
                .accessibilityHidden(true)
        } else if style.showAvatars, placement.slot == .gutter {
            // Left with avatars: the time under the avatar, which then
            // sets the row's height so the time never runs into the next.
            VStack(spacing: 3) {
                AvatarView(nick: line.nick ?? "?", size: width, buffer: controller.buffer, isSelf: line.isSelf)
                    .nickContextMenu(line.nick, userHost: line.userHost)
                    .padding(.top, 1)
                avatarTime(line.time, width: width)
            }
            .frame(width: width)
        } else if placement.slot == .gutter {
            // Left: the time in the margin, where hover times go.
            Text(style.timestamp(line.time))
                .font(style.gutterTimestampFont)
                .foregroundStyle(theme[ThemeKey.chatTimestamp])
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(width: width, alignment: .trailing)
                .accessibilityHidden(true)
        } else if style.showAvatars {
            // The avatar hangs from the top without setting the row height,
            // so one-line groups are as tall as their text.
            Color.clear
                .frame(width: width, height: 1)
                .overlay(alignment: .top) {
                    AvatarView(nick: line.nick ?? "?", size: width, buffer: controller.buffer, isSelf: line.isSelf)
                        .nickContextMenu(line.nick, userHost: line.userHost)
                        .padding(.top, 1)
                }
        } else {
            Color.clear.frame(width: width, height: 1)
        }
    }

    /// A first message's time under its avatar (Left): centered when it
    /// fits, otherwise flush with the avatar's right edge, running into the
    /// row's leading inset rather than toward the text, and shrinking only
    /// if even that's too narrow (long 12-hour times with seconds).
    private func avatarTime(_ time: Date, width: CGFloat) -> some View {
        let text = Text(style.timestamp(time))
            .font(style.gutterTimestampFont)
            .foregroundStyle(theme[ThemeKey.chatTimestamp])
            .lineLimit(1)
        return ViewThatFits(in: .horizontal) {
            text.fixedSize()
            text
                .minimumScaleFactor(0.7)
                .frame(width: width + style.rowHorizontalPadding - 4, alignment: .trailing)
                .frame(width: width, alignment: .trailing)
        }
        .accessibilityHidden(true)
    }

    private func header(for line: ChatLine, showsTime: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(line.nick ?? "")
                .font(style.nickFont)
                .foregroundStyle(theme.nickDisplayColor(line.nick, isSelf: line.isSelf, colorNicks: style.colorNicks, in: controller.buffer))
                .lineLimit(1)
                .nickContextMenu(line.nick, userHost: line.userHost)
            if line.kind == .notice {
                Text("notice")
                    .font(style.font(size: max(9, style.fontSize - 4), weight: .semibold))
                    .foregroundStyle(theme[ThemeKey.chatNotice])
                    .padding(.horizontal, 4)
                    .padding(.vertical, 1)
                    .overlay(
                        RoundedRectangle(cornerRadius: 3, style: .continuous)
                            .strokeBorder(theme[ThemeKey.chatNotice].opacity(ContrastStrength.borderOpacity(0.5, increasesContrast: increasesContrast)), lineWidth: 1)
                    )
            }
            if showsTime {
                Text(style.timestamp(line.time))
                    .font(style.timestampFont)
                    .foregroundStyle(theme[ThemeKey.chatTimestamp])
            }
        }
        .accessibilityHidden(true)
    }
}

/// irssi/weechat style: time, right-aligned nick, then text, in columns.
/// `chat.timestampPosition.columns` can move the time column to the right
/// edge, or put the time on a small line above or below the text.
///
/// In a narrow conversation the columns give way (`ColumnsFit`): the names
/// and the time get shorter, a time on the left goes under the name, and at
/// the narrowest the name and time go on a line above the message. Only
/// the drawing changes: VoiceOver, the person's menu and Copy always have
/// the whole nick and time.
struct ColumnsMessageContent: View {
    @Environment(\.theme) private var theme
    @Environment(\.chatStyle) private var style
    @Environment(MessageListController.self) private var controller
    let item: LineItem
    let rendered: RenderedText?
    let isHovered: Bool

    var body: some View {
        let line = item.line
        let metrics = ColumnsMetrics(style: style)
        let placement = TimestampPlacement.message(
            layout: .columns,
            position: style.columnsTimestampPosition,
            isContinuation: item.isContinuation,
            isHovered: isHovered,
            showTimestamps: style.showTimestamps
        )
        VStack(alignment: .leading, spacing: 2) {
            if let reply = item.reply {
                ReplyQuoteView(reply: reply)
                    .padding(.leading, metrics.textX)
            }
            if placement.slot == .above {
                // In the text column, so the nick stays level with the text.
                TimestampLine(time: line.time, edge: .top)
                    .padding(.leading, metrics.textX)
            }
            if metrics.isStacked {
                stacked(line, placement: placement)
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 0) {
                    if metrics.timeWidth > 0 {
                        Text(style.columnsTimestamp(line.time))
                            .font(style.timestampFont)
                            .foregroundStyle(theme[ThemeKey.chatTimestamp])
                            .frame(width: metrics.timeWidth, alignment: .leading)
                            .padding(.trailing, metrics.timeGap)
                            .accessibilityHidden(true)
                    }
                    nameColumn(for: line, showsTime: metrics.showsTimeUnderName(placement))
                        .frame(width: metrics.nickWidth, alignment: .trailing)
                        .padding(.trailing, metrics.textX - metrics.nickX - metrics.nickWidth)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        MessageBodyText(line: line, rendered: rendered, prefix: actionPrefix(for: line))
                            .messageAccessibility(item: item, rendered: rendered)
                        MessageTranslationView(line: line)
                        if placement.slot == .below {
                            TimestampLine(time: line.time, edge: .bottom)
                        }
                        MessageExtras(line: line, bufferID: controller.buffer.id, isHovered: isHovered, showsMedia: !item.isHidden)
                    }
                    .trailingTimestamp(line.time, placement)
                }
            }
        }
    }

    /// The nick, and once the time has left its column (`ColumnsFit`,
    /// step 5), the time under it, small.
    @ViewBuilder
    private func nameColumn(for line: ChatLine, showsTime: Bool) -> some View {
        if showsTime {
            VStack(alignment: .trailing, spacing: 0) {
                nickCell(for: line)
                    .nickContextMenu(line.nick, userHost: line.userHost)
                Text(style.columnsTimestamp(line.time))
                    .font(style.gutterTimestampFont)
                    .foregroundStyle(theme[ThemeKey.chatTimestamp])
                    .lineLimit(1)
                    .fixedSize()
            }
        } else {
            nickCell(for: line)
                .nickContextMenu(line.nick, userHost: line.userHost)
        }
    }

    /// The columns stacked (`ColumnsFit`, the last step): the name and the
    /// time on a line of their own, the message under them across the
    /// whole row.
    private func stacked(_ line: ChatLine, placement: TimestampPlacement) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            VStack(alignment: .leading, spacing: 1) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    nickCell(for: line)
                        .nickContextMenu(line.nick, userHost: line.userHost)
                    // A time on the left or at the right edge; Top and
                    // Bottom keep their own lines.
                    if placement.slot == .leadingColumn || placement.slot == .trailingColumn {
                        Text(style.timestamp(line.time))
                            .font(style.timestampFont)
                            .foregroundStyle(theme[ThemeKey.chatTimestamp])
                            .lineLimit(1)
                            .fixedSize()
                    }
                }
                .accessibilityHidden(true)
                MessageBodyText(line: line, rendered: rendered, prefix: actionPrefix(for: line))
            }
            .messageAccessibility(item: item, rendered: rendered)
            MessageTranslationView(line: line)
            if placement.slot == .below {
                TimestampLine(time: line.time, edge: .bottom)
            }
            MessageExtras(line: line, bufferID: controller.buffer.id, isHovered: isHovered, showsMedia: !item.isHidden)
        }
    }

    @ViewBuilder
    private func nickCell(for line: ChatLine) -> some View {
        let nick = line.nick ?? ""
        switch line.kind {
        case .action:
            Text("*")
                .font(style.nickFont)
                .foregroundStyle(theme[ThemeKey.chatAction])
        case .notice:
            Text("-\(nick)-")
                .font(style.nickFont)
                .foregroundStyle(theme[ThemeKey.chatNotice])
                .lineLimit(1)
                .truncationMode(.tail)
        default:
            Text(nick)
                .font(style.nickFont)
                .foregroundStyle(theme.nickDisplayColor(line.nick, isSelf: line.isSelf, colorNicks: style.colorNicks, in: controller.buffer))
                .lineLimit(1)
                .truncationMode(.tail)
        }
    }

    /// Actions read "nick waves" in the text column.
    private func actionPrefix(for line: ChatLine) -> AttributedString? {
        guard line.kind == .action, let nick = line.nick else { return nil }
        var run = AttributedString(nick + " ")
        run.font = style.nickFont
        run.foregroundColor = theme.nickDisplayColor(nick, isSelf: line.isSelf, colorNicks: style.colorNicks, in: controller.buffer)
        return run
    }
}

/// Each message drawn from a format (`chat.customFormat`): Name Above's
/// `<nick> [time]` with the message on the line below, or your own. The
/// format's text and the message are one `Text`, as classic's `<nick> `
/// and its message are, so they select, wrap and copy as one. Every message
/// gets the whole format: there are no groups.
struct CustomMessageContent: View {
    @Environment(\.theme) private var theme
    @Environment(\.chatStyle) private var style
    @Environment(MessageListController.self) private var controller
    let item: LineItem
    let rendered: RenderedText?
    let isHovered: Bool
    /// What `{mode}` and `{account}` show, when the format has them.
    var sender: MessageSender = .unknown

    var body: some View {
        let line = item.line
        let parts = MessageTemplateRenderer.parts(for: line, sender: sender, buffer: controller.buffer, style: style, theme: theme)
        VStack(alignment: .leading, spacing: 2) {
            if let reply = item.reply {
                ReplyQuoteView(reply: reply)
                    .padding(.leading, style.showAvatars ? CustomMetrics(style: style).textX : 0)
            }
            if style.showAvatars {
                let metrics = CustomMetrics(style: style)
                HStack(alignment: .top, spacing: metrics.spacing) {
                    AvatarView(nick: line.nick ?? "?", size: metrics.gutter, buffer: controller.buffer, isSelf: line.isSelf)
                        .nickContextMenu(line.nick, userHost: line.userHost)
                        .padding(.top, 1)
                    message(line, parts)
                }
            } else {
                message(line, parts)
            }
        }
    }

    private func message(_ line: ChatLine, _ parts: MessageTemplateParts) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            // One element for VoiceOver, read as every layout reads it,
            // never the format's punctuation.
            VStack(alignment: .leading, spacing: 1) {
                if let header = parts.header {
                    formatLines(header, of: line, opensUserMenu: parts.headerHasNick)
                }
                if let column = parts.column {
                    // A nick width: the nick in a column, the text beside it.
                    NickColumnLine(column: column, italic: line.kind == .action, menuNick: line.nick, userHost: line.userHost) {
                        MessageBodyText(line: line, rendered: rendered, suffix: parts.suffix)
                    }
                } else {
                    MessageBodyText(line: line, rendered: rendered, prefix: parts.prefix, suffix: parts.suffix)
                }
                if let footer = parts.footer {
                    formatLines(footer, of: line, opensUserMenu: false)
                }
            }
            .messageAccessibility(item: item, rendered: rendered, sender: sender)
            MessageTranslationView(line: line)
            MessageExtras(line: line, bufferID: controller.buffer.id, isHovered: isHovered, showsMedia: !item.isHidden)
        }
    }

    /// The format's lines before or after the message's (Name Above's
    /// `<alice> [9:41]`). With the nick, they open the user menu, as
    /// Modern's name does.
    @ViewBuilder
    private func formatLines(_ text: AttributedString, of line: ChatLine, opensUserMenu: Bool) -> some View {
        let lines = Text(text)
            .font(style.bodyFont)
            .italic(line.kind == .action)
            .foregroundStyle(theme[ThemeKey.chatForeground])
            .lineSpacing(style.lineSpacing)
            .fixedSize(horizontal: false, vertical: true)
        if opensUserMenu {
            lines.nickContextMenu(line.nick, userHost: line.userHost)
        } else {
            lines
        }
    }
}

/// Column positions for the columns layout, measured from the row's content
/// edge. In a narrow conversation, what Columns gave way to fit it
/// (`ChatStyle.columnsFit`, worked out once for the list).
struct ColumnsMetrics {
    /// The time column before the nicks; 0 unless times are on the left,
    /// in their column.
    let timeWidth: CGFloat
    let timeGap: CGFloat
    let nickWidth: CGFloat
    let separatorGap: CGFloat
    /// A time on the left or at the right edge is small, under the name
    /// (`ColumnsFit`, step 5).
    let timeUnderName: Bool
    /// No columns: the name and time above the message, which gets the
    /// whole row (`ColumnsFit`, the last step).
    let isStacked: Bool

    @MainActor
    init(style: ChatStyle) {
        let leftTimes = style.showTimestamps && style.columnsTimestampPosition == .left
        let rightTimes = style.showTimestamps && style.columnsTimestampPosition == .right
        if let fit = style.activeColumnsFit {
            timeWidth = leftTimes && fit.timeMode == .column ? fit.timeWidth : 0
            timeGap = fit.timeGap
            nickWidth = fit.nickWidth
            separatorGap = fit.separatorGap
            timeUnderName = (leftTimes || rightTimes) && fit.timeMode == .underName
            isStacked = fit.isStacked
        } else {
            timeWidth = leftTimes ? TimestampMetrics.columnWidth(style: style, bracketed: false) : 0
            timeGap = ColumnsFit.timeGap
            nickWidth = max(40, style.columnsNickWidth)
            separatorGap = ColumnsFit.separatorGap
            timeUnderName = false
            isStacked = false
        }
    }

    /// Whether a row with its time at `placement` draws it under the name
    /// or symbol: a time from the left, or a visible one from the right
    /// edge.
    func showsTimeUnderName(_ placement: TimestampPlacement) -> Bool {
        timeUnderName && (placement.slot == .leadingColumn || (placement.slot == .trailingColumn && placement.isVisible))
    }

    var nickX: CGFloat { timeWidth > 0 ? timeWidth + timeGap : 0 }
    var separatorX: CGFloat { nickX + nickWidth + separatorGap }
    var textX: CGFloat { isStacked ? 0 : separatorX + 1 + separatorGap }
}

/// The hairline between the nick and text columns. Drawn full-height in
/// each row's background so consecutive rows form one continuous rule.
/// None once the columns are stacked.
struct ColumnsSeparator: View {
    @Environment(\.theme) private var theme
    @Environment(\.chatStyle) private var style

    var body: some View {
        let metrics = ColumnsMetrics(style: style)
        if !metrics.isStacked {
            HStack(spacing: 0) {
                Rectangle()
                    .fill(theme[ThemeKey.chatDayDivider])
                    .frame(width: 1)
                    .padding(.leading, style.rowHorizontalPadding + metrics.separatorX)
                Spacer(minLength: 0)
            }
            .accessibilityHidden(true)
        }
    }
}

// MARK: Shared pieces

/// The message text itself (or "Message deleted"), with an optional prefix
/// such as `<nick> ` in the classic layout, and in the custom layout the
/// format's text before and after it.
struct MessageBodyText: View {
    @Environment(\.theme) private var theme
    @Environment(\.chatStyle) private var style
    @Environment(AppModel.self) private var app
    @Environment(UIState.self) private var uiState
    @Environment(MessageListController.self) private var controller
    let line: ChatLine
    let rendered: RenderedText?
    var prefix: AttributedString?
    /// After the text: the custom layout's format, such as Time After the
    /// Text's time.
    var suffix: AttributedString?

    var body: some View {
        if let rendered {
            // Find in Conversation's current match: an anchor where its
            // text is, so the list can tell whether it's all in view. Only
            // on that row, and no extra view on any other.
            if controller.findCurrentLineID == line.id {
                text(rendered)
                    .background { FindMatchAnchor(line: line.id) }
            } else {
                text(rendered)
            }
        } else {
            Text(compose(deletedText))
                .font(style.bodyFont)
                .foregroundStyle(theme[ThemeKey.chatSecondaryForeground])
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func text(_ rendered: RenderedText) -> some View {
        let large = style.largeEmoji && rendered.isEmojiOnly
        // The pointing hand over links, the I-beam elsewhere.
        return LinkPointerText(compose(rendered.attributed)) { text in
            text
                .font(large ? style.font(size: (style.fontSize * 2.2).rounded()) : style.bodyFont)
                .italic(line.kind == .action)
                .foregroundStyle(theme[baseColorKey])
        }
        #if os(macOS)
        .environment(\.wordContextMenu, nickMenu)
        #endif
        .lineSpacing(style.lineSpacing)
        .tint(theme[ThemeKey.chatLink])
        #if os(macOS)
        // On iOS a long press opens the message's menu, and Select Text
        // there selects part of it (`MessageTextSheet`): text here would
        // only select whole.
        .textSelection(.enabled)
        #endif
        .fixedSize(horizontal: false, vertical: true)
        .padding(.vertical, large ? 2 : 0)
    }

    #if os(macOS)
    /// Right-clicking a nick in the text: the author's `<nick>` in the
    /// prefix (or a custom format's text after the message), or anyone in
    /// the channel, opens their user menu.
    private var nickMenu: WordContextMenu {
        let actions = UserMenuActions(app: app, uiState: uiState, session: controller.session, buffer: controller.buffer)
        let line = line
        let prefixLength = prefix.map { String($0.characters).utf16.count } ?? 0
        guard suffix != nil else {
            return WordContextMenu { word, range in
                actions.menu(forWord: word, range: range, in: line, prefixLength: prefixLength).map(actions.nsMenu)
            }
        }
        // Where the format's text after the message starts: counted when
        // a word is right-clicked, not on every draw.
        let rendered = rendered
        let deletedLength = String(deletedText.characters).utf16.count
        return WordContextMenu { word, range in
            let textLength = rendered.map { String($0.attributed.characters).utf16.count } ?? deletedLength
            return actions.menu(
                forWord: word, range: range, in: line, prefixLength: prefixLength, suffixStart: prefixLength + textLength
            ).map(actions.nsMenu)
        }
    }
    #endif

    private var deletedText: AttributedString {
        var deleted = AttributedString(String(localized: "Message deleted"))
        deleted.inlinePresentationIntent = .emphasized
        deleted.foregroundColor = theme[ThemeKey.chatSecondaryForeground]
        return deleted
    }

    private func compose(_ text: AttributedString) -> AttributedString {
        switch (prefix, suffix) {
        case (nil, nil): text
        case (let prefix?, nil): prefix + text
        case (nil, let suffix?): text + suffix
        case (let prefix?, let suffix?): prefix + text + suffix
        }
    }

    private var baseColorKey: String {
        switch line.kind {
        case .action: ThemeKey.chatAction
        case .notice: ThemeKey.chatNotice
        default: ThemeKey.chatForeground
        }
    }
}

/// Inline media and reactions under a message.
struct MessageExtras: View {
    let line: ChatLine
    let bufferID: BufferID
    let isHovered: Bool
    /// False for a hidden message opened with Show: its links load no
    /// previews.
    var showsMedia = true

    var body: some View {
        if showsMedia, !line.isRedacted, line.kind.isConversation {
            MessageEmbedsView(line: line, bufferID: bufferID)
        }
        if line.msgid != nil, !line.isRedacted {
            ReactionBar(line: line, isRowHovered: isHovered)
        }
    }
}

#if os(iOS)
/// A message on iPhone and iPad: a long press lifts it with its menu
/// (`MessageMenuItems`), and the reaction picker opens as a popover beside
/// it, the conversation still showing around it.
private struct TouchMessageMenu: ViewModifier {
    @Environment(MessageListController.self) private var controller
    let line: ChatLine
    let links: [URL]
    @Binding var isPickerOpen: Bool

    func body(content: Content) -> some View {
        content
            .contentShape(.contextMenuPreview, RoundedRectangle(cornerRadius: 10, style: .continuous))
            .contextMenu {
                MessageMenuItems(line: line, links: links)
            }
            // Only while open, so the other rows carry no popover. Above
            // the message where there's room (its arrow on the popover's
            // bottom edge), as messages you react to are mostly the newest,
            // at the bottom.
            .background {
                if isPickerOpen {
                    Color.clear
                        .popover(isPresented: $isPickerOpen, arrowEdge: .bottom) {
                            EmojiPickerView { controller.addReaction($0, to: line) }
                                .presentationCompactAdaptation(.popover)
                        }
                }
            }
    }
}
#endif

/// Opens a message row's reaction picker (VoiceOver's Add Reaction on the
/// row's text).
struct ReactionPickerOpener {
    let open: () -> Void
}

extension EnvironmentValues {
    /// Set by each message row for the views inside it.
    @Entry var openReactionPicker: ReactionPickerOpener?
}
