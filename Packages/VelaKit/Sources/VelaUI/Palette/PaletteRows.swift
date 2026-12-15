// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI
import VelaCore
import VelaStore
import VelaIntelligence
import VelaTheme

enum PaletteMetrics {
    static let width: CGFloat = 600
    static let cornerRadius: CGFloat = 10
    static let rowCornerRadius: CGFloat = 5
    static let listPadding: CGFloat = 5
    #if os(macOS)
    static let rowHeight: CGFloat = 30
    static let maxVisibleRows = 12
    /// Distance from the top of the window (below the title strip).
    static let topInset: CGFloat = 46
    #else
    /// Big enough to tap.
    static let rowHeight: CGFloat = 44
    static let maxVisibleRows = 10
    /// Below the conversation's header, under the status bar.
    static let topInset: CGFloat = 56
    #endif
    /// Above and below a command's name and summary.
    static let summaryRowPadding: CGFloat = 5
    /// The tallest the list grows before it scrolls.
    static let maxListHeight = CGFloat(maxVisibleRows) * rowHeight + listPadding * 2
    /// At the accessibility text sizes on iPhone and iPad, where a row can
    /// take a third of `maxListHeight`, the list may be taller.
    static let largeTextMaxListHeight: CGFloat = 560

    /// How many lines a command's summary may take: one on the Mac and
    /// iPad; as many as it needs in a narrow window (an iPhone) and at the
    /// largest text sizes, where a set number of lines cut summaries off.
    static func summaryLines(_ size: DynamicTypeSize, isCompactWidth: Bool) -> Int? {
        size.isAccessibilitySize || isCompactWidth ? nil : 1
    }
}

/// One palette row: content for its item kind, selection and hover
/// backgrounds, and the VS Code-style section separator.
struct PaletteRowView: View {
    @Environment(\.theme) private var theme
    @Environment(\.increasesContrast) private var increasesContrast
    let row: PaletteRow
    let isSelected: Bool
    let isHovered: Bool

    var body: some View {
        HStack(spacing: 8) {
            switch row.item.payload {
            case .buffer(let buffer, let session):
                PaletteBufferRowContent(row: row, buffer: buffer, session: session)
            case .command(let command):
                PaletteCommandRowContent(row: row, command: command)
            case .theme(let info):
                PaletteThemeRowContent(row: row, info: info)
            case .model(let model):
                PaletteModelRowContent(row: row, model: model)
            case .action(let action):
                PaletteActionRowContent(row: row, action: action)
            }
            if let label = row.sectionLabel {
                Text(label)
                    .font(.ui(size: 11))
                    .foregroundStyle(theme[ThemeKey.popoverForeground].dimmed(0.55, increasesContrast: increasesContrast))
                    .fixedSize()
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, hasSummary ? PaletteMetrics.summaryRowPadding : 0)
        .frame(minHeight: PaletteMetrics.rowHeight)
        .background(
            RoundedRectangle(cornerRadius: PaletteMetrics.rowCornerRadius, style: .continuous)
                .fill(background)
        )
        .overlay {
            // With Increase Contrast the selected row is outlined and its
            // fill is half as strong: on the full fill its secondary text
            // fell under 4.5:1.
            if isSelected && increasesContrast {
                RoundedRectangle(cornerRadius: PaletteMetrics.rowCornerRadius, style: .continuous)
                    .strokeBorder(theme[ThemeKey.focusBorder], lineWidth: 1.5)
            }
        }
        .devTag(
            "Palette row",
            tokens: [
                ThemeKey.popoverForeground,
                isSelected ? ThemeKey.chatSelectionBackground : isHovered ? ThemeKey.chatHoverBackground : ThemeKey.popoverBackground,
                ThemeKey.accentText,
            ],
            padding: EdgeInsets(top: 0, leading: 10, bottom: 0, trailing: 10)
        )
        .overlay(alignment: .top) {
            if row.startsSection {
                Rectangle()
                    .fill(theme[ThemeKey.popoverBorder])
                    .frame(height: 1)
                    .padding(.horizontal, 4)
                    .offset(y: -0.5)
            }
        }
        .contentShape(Rectangle())
    }

    private var hasSummary: Bool {
        if case .command(let command) = row.item.payload { command.summary != nil } else { false }
    }

    private var background: Color {
        if isSelected { return theme[ThemeKey.chatSelectionBackground].opacity(increasesContrast ? 0.5 : 1) }
        if isHovered { return theme[ThemeKey.chatHoverBackground] }
        return .clear
    }
}

// MARK: - Content

private struct PaletteBufferRowContent: View {
    @Environment(AppModel.self) private var app
    @Environment(\.theme) private var theme
    @Environment(\.increasesContrast) private var increasesContrast
    let row: PaletteRow
    let buffer: BufferModel
    let session: NetworkSession
    /// The icon's column, as wide as its glyph at larger text sizes.
    @UIScaledMetric private var iconWidth: CGFloat = 16
    @LargeText private var isLargeText

    var body: some View {
        let inactive = !session.isConnected || (buffer.kind == .channel && !buffer.isJoined)
        let primary = theme[ThemeKey.popoverForeground]
        Image(systemName: icon)
            .font(.ui(size: 12, weight: .semibold))
            .frame(width: iconWidth)
            .foregroundStyle(primary.dimmed(inactive ? 0.4 : 0.65, increasesContrast: increasesContrast))
        PaletteNameAndDetail(
            row: row,
            font: .ui(size: 13, weight: .medium),
            color: primary.dimmed(inactive ? 0.6 : 1, increasesContrast: increasesContrast),
            detailColor: primary.dimmed(0.55, increasesContrast: increasesContrast),
            note: isLargeText && row.item.isCurrent ? "current" : nil
        )
        Spacer(minLength: 8)
        if row.item.isCurrent, !isLargeText {
            Text("current")
                .font(.ui(size: 11))
                .foregroundStyle(primary.dimmed(0.55, increasesContrast: increasesContrast))
        }
        if buffer.highlightCount > 0 {
            UnreadBadge(count: buffer.highlightCount, isHighlight: true)
        } else if buffer.unreadCount > 0, !buffer.isMuted {
            UnreadBadge(count: buffer.unreadCount)
        }
        if TilingFeature.isEnabled, let mark = app.tileMarks[buffer.id] {
            TileMarkView(mark: mark, foregroundKey: ThemeKey.popoverForeground, fontSize: 11)
                .opacity(ContrastStrength.secondaryOpacity(0.6, increasesContrast: increasesContrast))
                .accessibilityRepresentation { Text(TileMarkView.spoken(mark)) }
        }
    }

    private var icon: String {
        switch buffer.kind {
        case .server: "server.rack"
        case .channel: "number"
        case .query: "bubble.left"
        }
    }
}

private struct PaletteCommandRowContent: View {
    @Environment(\.theme) private var theme
    @Environment(\.increasesContrast) private var increasesContrast
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @CompactWidth private var isCompactWidth
    @LargeText private var isLargeText
    let row: PaletteRow
    let command: VelaCommand

    var body: some View {
        let primary = theme[ThemeKey.popoverForeground]
        VStack(alignment: .leading, spacing: 1) {
            PaletteHighlightedText(
                text: row.item.label.text,
                matches: row.labelMatches,
                dimmedPrefix: command.paletteCategory.count + 2,
                font: .ui(size: 13),
                color: primary
            )
            if let summary = command.summary {
                Text(summary)
                    .font(.ui(size: 11.5))
                    .foregroundStyle(primary.dimmed(0.62, increasesContrast: increasesContrast))
                    .lineLimit(PaletteMetrics.summaryLines(dynamicTypeSize, isCompactWidth: isCompactWidth))
                    .fixedSize(horizontal: false, vertical: true)
            }
            // At the accessibility text sizes on iPhone and iPad, the
            // state and shortcut go under the summary: beside it they'd
            // leave the name a few letters a line.
            if isLargeText {
                HStack(spacing: 6) { trailing(primary) }
                    .padding(.top, 2)
            }
        }
        Spacer(minLength: 8)
        if !isLargeText {
            trailing(primary)
        }
    }

    @ViewBuilder
    private func trailing(_ primary: Color) -> some View {
        if let detail = command.detail {
            Text(detail)
                .font(.ui(size: 11))
                .foregroundStyle(primary.dimmed(0.55, increasesContrast: increasesContrast))
        }
        if command.isChecked == true {
            Image(systemName: "checkmark")
                .font(.ui(size: 11, weight: .semibold))
                .foregroundStyle(theme[ThemeKey.accentText])
                .accessibilityHidden(true)
        }
        if !command.shortcutGlyphs.isEmpty {
            PaletteKeycaps(glyphs: command.shortcutGlyphs)
        }
    }
}

private struct PaletteThemeRowContent: View {
    @Environment(\.theme) private var theme
    @Environment(\.increasesContrast) private var increasesContrast
    @Environment(ThemeStore.self) private var themeStore
    let row: PaletteRow
    let info: ThemeInfo

    var body: some View {
        let primary = theme[ThemeKey.popoverForeground]
        ThemeSwatchStrip(theme: themeStore.resolvedTheme(for: info))
        PaletteHighlightedText(
            text: row.item.label.text,
            matches: row.labelMatches,
            font: .ui(size: 13),
            color: primary
        )
        .help([info.author.map { "By \($0)" }, info.description].compactMap { $0 }.joined(separator: "\n"))
        Spacer(minLength: 8)
        if info.source == .user {
            Text("custom")
                .font(.ui(size: 11))
                .foregroundStyle(primary.dimmed(0.55, increasesContrast: increasesContrast))
        }
        if row.item.isCurrent {
            Image(systemName: "checkmark")
                .font(.ui(size: 11, weight: .semibold))
                .foregroundStyle(theme[ThemeKey.accentText])
                .accessibilityHidden(true)
        }
    }
}

private struct PaletteModelRowContent: View {
    @Environment(\.theme) private var theme
    @Environment(\.increasesContrast) private var increasesContrast
    let row: PaletteRow
    let model: AIModelMenuItem
    @UIScaledMetric private var iconWidth: CGFloat = 16

    var body: some View {
        let primary = theme[ThemeKey.popoverForeground]
        Image(systemName: model.isApple ? "apple.intelligence" : "sparkles")
            .font(.ui(size: 12, weight: .semibold))
            .frame(width: iconWidth)
            .foregroundStyle(primary.dimmed(0.65, increasesContrast: increasesContrast))
        PaletteNameAndDetail(row: row, font: .ui(size: 13), color: primary, detailColor: primary.dimmed(0.55, increasesContrast: increasesContrast))
        Spacer(minLength: 8)
        if model.isRecommended {
            Text("recommended")
                .font(.ui(size: 11))
                .foregroundStyle(primary.dimmed(0.55, increasesContrast: increasesContrast))
        }
        if row.item.isCurrent {
            Image(systemName: "checkmark")
                .font(.ui(size: 11, weight: .semibold))
                .foregroundStyle(theme[ThemeKey.accentText])
                .accessibilityHidden(true)
        }
    }
}

private struct PaletteActionRowContent: View {
    @Environment(\.theme) private var theme
    @Environment(\.increasesContrast) private var increasesContrast
    let row: PaletteRow
    let action: PaletteAction
    @UIScaledMetric private var iconWidth: CGFloat = 16

    var body: some View {
        let primary = action.isDestructive ? theme[ThemeKey.statusError] : theme[ThemeKey.popoverForeground]
        if action.isChecked == nil {
            Image(systemName: action.systemImage ?? "circle.dotted")
                .font(.ui(size: 12, weight: .semibold))
                .frame(width: iconWidth)
                .foregroundStyle(primary.dimmed(0.65, increasesContrast: increasesContrast))
        }
        PaletteNameAndDetail(row: row, font: .ui(size: 13), color: primary, detailColor: primary.dimmed(0.55, increasesContrast: increasesContrast))
        Spacer(minLength: 8)
        if action.isChecked == true {
            Image(systemName: "checkmark")
                .font(.ui(size: 11, weight: .semibold))
                .foregroundStyle(theme[ThemeKey.accentText])
                .accessibilityHidden(true)
        }
    }
}

// MARK: - Pieces

/// A row's name, with its detail beside it (a channel's network, a model's
/// provider). At the accessibility text sizes on iPhone and iPad the detail
/// goes under the name: beside it, both would be squeezed to a letter or
/// two a line. Two views in the row's stack otherwise, as they always were.
private struct PaletteNameAndDetail: View {
    @LargeText private var isLargeText
    let row: PaletteRow
    let font: Font
    let color: Color
    let detailColor: Color
    /// Under the detail at the accessibility text sizes: what the row
    /// shows at its end otherwise ("current").
    var note: String? = nil

    var body: some View {
        if isLargeText {
            VStack(alignment: .leading, spacing: 1) {
                name
                detail
                if let note {
                    Text(note)
                        .font(.ui(size: 11))
                        .foregroundStyle(detailColor)
                }
            }
        } else {
            name
            detail
        }
    }

    private var name: some View {
        PaletteHighlightedText(text: row.item.label.text, matches: row.labelMatches, font: font, color: color)
    }

    @ViewBuilder
    private var detail: some View {
        if let detail = row.item.detail {
            PaletteHighlightedText(text: detail, matches: row.detailMatches, font: .ui(size: 12), color: detailColor)
                .layoutPriority(-1)
        }
    }
}

/// A label with the query's matched characters emphasized, and optionally
/// a dimmed prefix (a command's "View: " category).
struct PaletteHighlightedText: View {
    @Environment(\.theme) private var theme
    @Environment(\.increasesContrast) private var increasesContrast
    let text: String
    let matches: [Int]
    var dimmedPrefix = 0
    let font: Font
    let color: Color

    /// An iPhone's palette is too narrow for some names on one line
    /// ("Accessibility: Color-Blind-Friendly Nick Colors"): there, and at
    /// the largest text sizes, a name takes the lines it needs.
    @CompactWidth private var isCompactWidth
    @LargeText private var isLargeText

    var body: some View {
        Text(attributed)
            .lineLimit(isCompactWidth || isLargeText ? nil : 1)
            .truncationMode(.tail)
    }

    private var attributed: AttributedString {
        let highlight = theme[ThemeKey.accentText]
        let dimmed = color.dimmed(0.62, increasesContrast: increasesContrast)
        let boldFont = font.weight(.bold)
        let matched = Set(matches)

        var result = AttributedString()
        var run = ""
        var runStyle = 0
        func flush() {
            guard !run.isEmpty else { return }
            var piece = AttributedString(run)
            switch runStyle {
            case 2:
                piece.foregroundColor = highlight
                piece.font = boldFont
            case 1:
                piece.foregroundColor = dimmed
                piece.font = font
            default:
                piece.foregroundColor = color
                piece.font = font
            }
            result += piece
            run = ""
        }
        for (offset, character) in text.enumerated() {
            let style = matched.contains(offset) ? 2 : (offset < dimmedPrefix ? 1 : 0)
            if style != runStyle {
                flush()
                runStyle = style
            }
            run.append(character)
        }
        flush()
        return result
    }
}

/// Shortcut glyphs drawn as small key caps (⇧ ⌘ P).
struct PaletteKeycaps: View {
    @Environment(\.theme) private var theme
    @Environment(\.increasesContrast) private var increasesContrast
    let glyphs: [String]

    var body: some View {
        HStack(spacing: 3) {
            ForEach(Array(glyphs.enumerated()), id: \.offset) { _, glyph in
                Text(glyph)
                    .font(.ui(size: 11, weight: .medium))
                    .foregroundStyle(theme[ThemeKey.popoverForeground].dimmed(0.8, increasesContrast: increasesContrast))
                    .padding(.horizontal, 4)
                    .frame(minWidth: 18, minHeight: 18)
                    .background(
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(theme[ThemeKey.popoverBorder])
                    )
            }
        }
        .accessibilityHidden(true)
    }
}

/// A tiny window in a theme's colors: the sidebar with its selected row and
/// a mention badge, and the conversation with nick colors, a link and a
/// message that mentions you.
struct ThemeSwatchStrip: View {
    @Environment(\.theme) private var theme
    let swatchTheme: ResolvedTheme?

    init(theme: ResolvedTheme?) {
        swatchTheme = theme
    }

    var body: some View {
        Group {
            if let swatches = swatchTheme {
                Canvas { context, size in
                    Self.draw(swatches, in: &context, size: size)
                }
            } else {
                Rectangle().fill(theme[ThemeKey.popoverBorder])
            }
        }
        .frame(width: 66, height: 16)
        .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .strokeBorder(theme[ThemeKey.popoverBorder], lineWidth: 1)
        )
        .accessibilityHidden(true)
    }

    static func draw(_ theme: ResolvedTheme, in context: inout GraphicsContext, size: CGSize) {
        func fill(_ rect: CGRect, _ color: Color, radius: Double = 0) {
            context.fill(Path(roundedRect: rect, cornerRadius: radius, style: .continuous), with: .color(color))
        }
        let sidebarWidth = (size.width * 0.3).rounded()
        let sidebar = CGRect(x: 0, y: 0, width: sidebarWidth, height: size.height)
        let chat = CGRect(x: sidebarWidth, y: 0, width: size.width - sidebarWidth, height: size.height)
        fill(sidebar, theme[ThemeKey.sidebarBackground])
        fill(chat, theme[ThemeKey.chatBackground])
        fill(CGRect(x: sidebarWidth - 0.5, y: 0, width: 0.5, height: size.height), theme[ThemeKey.sidebarBorder])

        // Sidebar: a selected row, then a row with a mention badge.
        fill(CGRect(x: 2, y: 3, width: sidebarWidth - 4, height: 4), theme[ThemeKey.sidebarActiveBackground], radius: 1.5)
        fill(CGRect(x: 3.5, y: 4.5, width: sidebarWidth - 9, height: 1.2), theme[ThemeKey.sidebarActiveForeground], radius: 0.6)
        fill(CGRect(x: 3.5, y: 9.5, width: sidebarWidth - 11, height: 1.2), theme[ThemeKey.sidebarHighlightForeground], radius: 0.6)
        fill(CGRect(x: sidebarWidth - 6, y: 8.6, width: 4, height: 3), theme[ThemeKey.sidebarHighlightBadgeBackground], radius: 1.5)

        // Conversation: nick, text and a link; a mention; nick and text.
        let x = chat.minX + 3
        let body = theme[ThemeKey.chatForeground].opacity(0.6)
        let nicks = theme.nickPalette
        fill(CGRect(x: x, y: 3, width: 6, height: 1.5), nicks[2 % nicks.count].color, radius: 0.75)
        fill(CGRect(x: x + 8, y: 3, width: 10, height: 1.5), body, radius: 0.75)
        fill(CGRect(x: x + 20, y: 3, width: 14, height: 1.5), theme[ThemeKey.chatLink], radius: 0.75)
        fill(CGRect(x: chat.minX, y: 6, width: chat.width, height: 4.5), theme[ThemeKey.chatHighlightBackground])
        fill(CGRect(x: chat.minX, y: 6, width: 1, height: 4.5), theme[ThemeKey.chatHighlightBorder])
        fill(CGRect(x: x, y: 7.5, width: 6, height: 1.5), nicks[7 % nicks.count].color, radius: 0.75)
        fill(CGRect(x: x + 8, y: 7.5, width: 6, height: 1.5), theme[ThemeKey.chatMention], radius: 0.75)
        fill(CGRect(x: x + 16, y: 7.5, width: 18, height: 1.5), body, radius: 0.75)
        fill(CGRect(x: x, y: 12, width: 6, height: 1.5), nicks[4 % nicks.count].color, radius: 0.75)
        fill(CGRect(x: x + 8, y: 12, width: 22, height: 1.5), body, radius: 0.75)
    }
}
