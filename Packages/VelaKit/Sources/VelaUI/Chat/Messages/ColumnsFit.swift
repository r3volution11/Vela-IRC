// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

#if os(macOS)
import AppKit
#else
import UIKit
#endif
import SwiftUI
import VelaStore

// Columns gives way on small screens (#113, #114): its time and name
// columns make room for the messages rather than crowding them, or, at the
// largest text sizes on a phone, leaving them no room at all.
//
// Only while the message text would get less than 25 em (1 em is the chat
// text size), and each step only while it still would after the one
// before:
//
// 1. The name column gives up its empty room, from the person's
//    `chat.columnsNickWidth` (the widest it gets) down to 9 characters of
//    the nick font. Longer nicks end in "…".
// 2. The time drops its seconds, then its AM/PM (`TimestampFormat.compact`):
//    `h:mm:ss a` → `h:mm a` → `h:mm`, `[HH:mm:ss]` → `[HH:mm]`. The hour
//    is never touched, so the clock never switches between 12 and 24 hours.
//    On the left or at the right edge, wherever the time has a column.
// 3. The gaps tighten: 10 → 6 points after the time, 9 → 5 either side of
//    the rule.
// 4. The name column goes down to 6 characters, its shortest ("oskar…").
// 5. Under 15 em, a time on the left or at the right edge leaves its
//    column and goes under the name, small, inside the name column; an
//    event's under its symbol.
// 6. Under 8 em, the columns stack: the name and time go on a line above
//    the message, which gets the whole width (#114).
//
// The name column moves in whole characters, so while a window is resized
// the rows change only every few points, never at each one, and nothing
// about the change is animated. The widths are worked out once for the
// list's width (`ColumnsFitting`) and handed to the rows in
// `ChatStyle.columnsFit`: a row reads them as it reads Columns' widths
// today (`ColumnsMetrics`), and measures nothing.

/// Where Columns draws a message's time.
enum ColumnsTimeMode: Equatable, Sendable {
    /// In its column: before the name (Left) or at the right edge (Right).
    case column
    /// Small, under the name, in the name column (step 5): from the left
    /// or the right edge.
    case underName
}

/// What Columns has given up to fit a conversation's width (see the top of
/// this file). Nothing in it changes with each point of a resize: the
/// name column moves in whole characters, and the rest in steps.
struct ColumnsFit: Equatable, Sendable {
    /// The name column: the person's width, or a whole number of
    /// characters, from 9 down to 6. 0 when the columns are stacked.
    var nickWidth: CGFloat
    /// The time's pattern in its column or under the name: the person's,
    /// or without its seconds, then its AM/PM. Stacked, the person's.
    var timePattern: String
    /// The time column, on the left or at the right edge, for
    /// `timePattern`. 0 when the time has no column: under the name,
    /// stacked, on a line of its own (Top, Bottom) or with times off.
    var timeWidth: CGFloat
    var timeMode: ColumnsTimeMode = .column
    /// After a time column on the left.
    var timeGap: CGFloat = ColumnsFit.timeGap
    /// Either side of the rule between the names and the text.
    var separatorGap: CGFloat = ColumnsFit.separatorGap
    /// The last step: no columns, and the name and time on a line of their
    /// own above the message.
    var isStacked = false

    static let timeGap: CGFloat = 10
    static let separatorGap: CGFloat = 9
    static let tightTimeGap: CGFloat = 6
    static let tightSeparatorGap: CGFloat = 5
    /// Columns gives way while its text would be narrower than this many em.
    static let targetEms: CGFloat = 25
    /// A time on the left goes under the name below this many em.
    static let underNameEms: CGFloat = 15
    /// The columns stack below this many em.
    static let stackEms: CGFloat = 8
    /// The name column's shortest before the time gives way (step 1).
    static let shortNameCharacters = 9
    /// The name column's shortest of all (step 4): "oskar…".
    static let shortestNameCharacters = 6
}

/// Columns in a conversation of one width: what gave way, and what the
/// message text gets.
struct ColumnsLayout: Equatable, Sendable {
    /// Nil while Columns gives nothing up: the text gets 25 em as it is.
    var fit: ColumnsFit?
    /// The message text's width, in points.
    var textWidth: CGFloat
}

/// The name column's font, for measuring its characters.
struct ColumnsNickFont: Hashable, Sendable {
    var family: String
    var monospace: Bool
    var monospaceFamily: String
    var size: Double

    init(family: String = "", monospace: Bool = false, monospaceFamily: String = "SF Mono", size: Double) {
        self.family = family
        self.monospace = monospace
        self.monospaceFamily = monospaceFamily
        self.size = size
    }

    init(_ style: ChatStyle) {
        self.init(family: style.fontFamily, monospace: style.monospace, monospaceFamily: style.monospaceFontFamily, size: style.fontSize)
    }
}

/// Columns' time, for measuring it.
struct ColumnsTimeStyle: Hashable, Sendable {
    var pattern: String
    var localeIdentifier: String
    /// `chat.timestampPosition.columns`: only Left and Right take a column.
    var position: TimestampPosition
    /// The time column's text size (`ChatStyle.timestampFont`).
    var size: Double
    /// Under the name (`ChatStyle.gutterTimestampSize`).
    var smallSize: Double

    init(pattern: String, localeIdentifier: String, position: TimestampPosition = .left, size: Double, smallSize: Double) {
        self.pattern = pattern
        self.localeIdentifier = localeIdentifier
        self.position = position
        self.size = size
        self.smallSize = smallSize
    }

    init(_ style: ChatStyle) {
        self.init(
            pattern: style.timestampPattern,
            localeIdentifier: style.timestampLocaleIdentifier,
            position: style.columnsTimestampPosition,
            size: max(9, style.fontSize - 2),
            smallSize: style.gutterTimestampSize
        )
    }
}

extension ColumnsFit {
    /// Columns in a conversation `conversationWidth` points wide, in the
    /// order at the top of this file. Pure: the same inputs always give the
    /// same widths (fonts are measured once, and kept).
    ///
    /// - Parameters:
    ///   - textSize: The chat text size, 1 em.
    ///   - timeStyle: Nil when times are off.
    ///   - maxNickWidth: `chat.columnsNickWidth` (on iPhone and iPad, grown
    ///     with the text): the widest the name column gets.
    ///   - rowPadding: Each row's inset on either side.
    @MainActor
    static func layout(
        conversationWidth: CGFloat,
        textSize: CGFloat,
        nickFont: ColumnsNickFont,
        timeStyle: ColumnsTimeStyle?,
        maxNickWidth: CGFloat,
        rowPadding: CGFloat = 20
    ) -> ColumnsLayout {
        let content = conversationWidth - 2 * rowPadding
        let target = targetEms * textSize
        let widest = max(40, maxNickWidth)
        let leftTime = timeStyle?.position == .left
        let hasColumn = leftTime || timeStyle?.position == .right
        let advance = nameAdvance(nickFont)

        /// `count` characters of the nick font, at most the widest.
        func name(_ count: Int) -> CGFloat {
            min(widest, ceil(advance * CGFloat(count)))
        }
        func timeWidth(_ pattern: String, size: Double) -> CGFloat {
            guard let timeStyle else { return 0 }
            return TimestampMetrics.columnWidth(pattern: pattern, localeIdentifier: timeStyle.localeIdentifier, size: size, bracketed: false)
        }

        var fit = ColumnsFit(
            nickWidth: widest,
            timePattern: timeStyle?.pattern ?? "",
            timeWidth: hasColumn ? timeWidth(timeStyle?.pattern ?? "", size: timeStyle?.size ?? 0) : 0
        )
        /// What the text gets, as `ColumnsMetrics` lays the row out.
        func text() -> CGFloat {
            var used = fit.nickWidth + 2 * fit.separatorGap + 1
            if fit.timeWidth > 0 {
                used += fit.timeWidth + (leftTime ? fit.timeGap : TimestampMetrics.trailingGap)
            }
            return content - used
        }
        /// The name column, a whole number of characters at a time, down
        /// to `least`, until the text gets its 25 em.
        func shrinkName(downTo least: CGFloat) {
            guard text() < target, fit.nickWidth > least else { return }
            let room = fit.nickWidth - (target - text())
            var count = max(0, (room / advance).rounded(.down))
            if ceil(advance * count) > room { count -= 1 }
            fit.nickWidth = min(fit.nickWidth, max(least, ceil(advance * max(0, count))))
        }

        guard conversationWidth > 0, text() < target else {
            return ColumnsLayout(fit: nil, textWidth: text())
        }
        // 1. The name column's empty room, down to 9 characters.
        shrinkName(downTo: name(shortNameCharacters))
        // 2. The time's seconds, then its AM/PM, in its column.
        if hasColumn, let timeStyle {
            for field in [TimestampFormat.CompactField.seconds, .dayPeriod] where text() < target {
                let shorter = TimestampFormat.compact(fit.timePattern, dropping: field)
                guard shorter != fit.timePattern else { continue }
                fit.timePattern = shorter
                fit.timeWidth = timeWidth(shorter, size: timeStyle.size)
            }
        }
        // 3. The gaps.
        if text() < target {
            fit.timeGap = tightTimeGap
            fit.separatorGap = tightSeparatorGap
        }
        // 4. The name column, down to 6 characters.
        shrinkName(downTo: name(shortestNameCharacters))
        // 5. A time on the left or at the right edge goes under the name,
        // small; the name column holds it.
        if hasColumn, let timeStyle, text() < underNameEms * textSize {
            fit.timeMode = .underName
            fit.timeWidth = 0
            fit.nickWidth = max(fit.nickWidth, timeWidth(fit.timePattern, size: timeStyle.smallSize))
        }
        // 6. The columns stack: the name and the time (the person's whole
        // pattern: it has the line to itself) above the message.
        if text() < stackEms * textSize {
            let stacked = ColumnsFit(
                nickWidth: 0,
                timePattern: timeStyle?.pattern ?? "",
                timeWidth: 0,
                timeMode: .column,
                timeGap: 0,
                separatorGap: 0,
                isStacked: true
            )
            return ColumnsLayout(fit: stacked, textWidth: content)
        }
        return ColumnsLayout(fit: fit, textWidth: text())
    }

    /// Columns for `style` in a conversation `conversationWidth` points
    /// wide.
    @MainActor
    static func layout(conversationWidth: CGFloat, style: ChatStyle) -> ColumnsLayout {
        layout(
            conversationWidth: conversationWidth,
            textSize: CGFloat(style.fontSize),
            nickFont: ColumnsNickFont(style),
            timeStyle: style.showTimestamps ? ColumnsTimeStyle(style) : nil,
            maxNickWidth: CGFloat(style.columnsNickWidth),
            rowPadding: style.rowHorizontalPadding
        )
    }

    /// One character of the nick font: an "n" in bold, about an average
    /// letter and a little wider than the semibold names, so 6 of them
    /// show 5 letters and the "…". Measured once per font.
    @MainActor
    static func nameAdvance(_ font: ColumnsNickFont) -> CGFloat {
        if let cached = advances[font] { return cached }
        var style = ChatStyle()
        style.fontFamily = font.family
        style.monospace = font.monospace
        style.monospaceFontFamily = font.monospaceFamily
        style.fontSize = font.size
        let base = style.bodyPlatformFont
        #if os(macOS)
        let bold = NSFontManager.shared.convert(base, toHaveTrait: .boldFontMask)
        #else
        let bold = base.fontDescriptor.withSymbolicTraits(.traitBold).map { UIFont(descriptor: $0, size: base.pointSize) } ?? base
        #endif
        let advance = max(1, (String(repeating: "n", count: 10) as NSString).size(withAttributes: [.font: bold]).width / 10)
        if advances.count >= 16 { advances.removeAll() }
        advances[font] = advance
        return advance
    }

    @MainActor private static var advances: [ColumnsNickFont: CGFloat] = [:]
}

extension ChatStyle {
    /// Columns' fit (`columnsFit`) in the Columns layout; nil in the others.
    var activeColumnsFit: ColumnsFit? {
        layout == .columns ? columnsFit : nil
    }

    /// A time as Columns draws it in its column or under the name: shorter
    /// once it has given way.
    func columnsTimestamp(_ date: Date) -> String {
        guard let fit = activeColumnsFit, !fit.timePattern.isEmpty, fit.timePattern != timestampPattern else { return timestamp(date) }
        return timestamp(date, pattern: fit.timePattern)
    }

    func withColumnsFit(_ fit: ColumnsFit?) -> ChatStyle {
        var copy = self
        copy.columnsFit = fit
        return copy
    }
}

/// Reads the conversation's width, once, on the list, and hands what
/// Columns gives up at that width to the rows under it through
/// `ChatStyle.columnsFit` (see the top of this file). In the other layouts
/// it hands on the style as it is.
///
/// Outside the list's `.id(buffer.id)`, so opening another conversation in
/// the tile keeps the width it read, and its rows are built at the right
/// widths from the start.
struct ColumnsFitting: ViewModifier {
    @Environment(\.chatStyle) private var style
    /// The list's width, in whole points.
    @State private var width: CGFloat = 0

    func body(content: Content) -> some View {
        // The same views whatever the layout, so switching to Columns or
        // away never makes the list anew.
        let fit = style.layout == .columns ? ColumnsFit.layout(conversationWidth: width, style: style).fit : nil
        content
            .environment(\.chatStyle, style.withColumnsFit(fit))
            .onGeometryChange(for: CGFloat.self) { $0.size.width.rounded(.down) } action: { newWidth in
                // Never animated, even inside an animated resize (an
                // iPhone turning): the rows change at once.
                var transaction = Transaction()
                transaction.disablesAnimations = true
                withTransaction(transaction) { width = newWidth }
            }
    }
}
