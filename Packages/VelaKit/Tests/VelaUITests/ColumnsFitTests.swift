// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing
import VelaStore
@testable import VelaUI

/// Columns gives way in a narrow conversation (#113, #114), in its order:
/// the name column's empty room, the time's seconds and AM/PM, the gaps,
/// the name column down to 6 characters, then the time under the name and,
/// at the narrowest, the columns stacked (`ColumnsFit.layout`).
@MainActor
@Suite("Columns giving way")
struct ColumnsFitTests {
    /// iPhone and iPad draw text at 16/13 of the settings' sizes, the name
    /// column's width with it.
    private static let touchScale = 16.0 / 13.0

    private func layout(
        _ width: CGFloat,
        size: CGFloat = 16,
        pattern: String = "h:mm a",
        position: TimestampPosition = .left,
        times: Bool = true,
        nickWidth: CGFloat? = nil
    ) -> ColumnsLayout {
        ColumnsFit.layout(
            conversationWidth: width,
            textSize: size,
            nickFont: ColumnsNickFont(size: Double(size)),
            timeStyle: times ? ColumnsTimeStyle(pattern: pattern, localeIdentifier: "en_US", position: position, size: max(9, Double(size) - 2), smallSize: max(9, Double(size) - 3)) : nil,
            maxNickWidth: nickWidth ?? 120 * size / 13
        )
    }

    /// One character of the nick font, as the name column counts them.
    private func advance(_ size: CGFloat) -> CGFloat {
        ColumnsFit.nameAdvance(ColumnsNickFont(size: Double(size)))
    }

    /// `count` characters, as the name column measures them.
    private func name(_ count: Int, size: CGFloat = 16) -> CGFloat {
        (advance(size) * CGFloat(count)).rounded(.up)
    }

    // MARK: Nothing gives way with room

    @Test func nothingGivesWayWithRoom() {
        let wide = layout(1200)
        #expect(wide.fit == nil)
        #expect(wide.textWidth >= 25 * 16)
        #expect(layout(1200, size: 13).fit == nil)
        // Not before the width is known.
        #expect(layout(0).fit == nil)
    }

    /// The text width it reports is the one the rows lay out
    /// (`ColumnsMetrics`), with or without a fit.
    @Test func reportsTheTextWidthTheRowsLayOut() {
        var style = ChatStyle()
        style.layout = .columns
        style.fontSize = 16
        style.timestampPattern = "h:mm a"
        style.timestampLocaleIdentifier = "en_US"
        for width: CGFloat in [300, 375, 402, 440, 500, 560, 640, 900] {
            let result = ColumnsFit.layout(conversationWidth: width, style: style)
            let metrics = ColumnsMetrics(style: style.withColumnsFit(result.fit))
            let laidOut = width - 2 * style.rowHorizontalPadding - metrics.textX
            #expect(abs(laidOut - result.textWidth) < 0.5, "\(width): \(laidOut) laid out, \(result.textWidth) reported")
            if result.fit?.isStacked == true { #expect(metrics.textX == 0) }
        }
    }

    // MARK: The steps

    /// Step 1 alone: the name column gives up its empty room, and nothing
    /// else changes.
    @Test func theNameColumnGivesWayFirst() throws {
        let widest = 120 * Self.touchScale
        let fit = try #require(layout(640).fit)
        #expect(fit.nickWidth < widest)
        #expect(fit.nickWidth > name(9))
        #expect(fit.timePattern == "h:mm a")
        #expect(fit.timeGap == ColumnsFit.timeGap && fit.separatorGap == ColumnsFit.separatorGap)
        #expect(fit.timeMode == .column && !fit.isStacked)
        #expect(layout(640).textWidth >= 25 * 16)
    }

    /// Each step runs only while the text is still short of 25 em after
    /// the one before, and in order, as the conversation narrows: never a
    /// later step without the earlier ones.
    @Test(arguments: [CGFloat(13), 16, 22, 28])
    func eachStepRunsOnlyWhenTheOneBeforeWasntEnough(size: CGFloat) {
        let em = size
        let widest = 120 * size / 13
        let six = min(widest, name(6, size: size))
        let nine = min(widest, name(9, size: size))
        var stage = 0
        for width in stride(from: CGFloat(1600), through: 200, by: -1) {
            let result = layout(width, size: size, pattern: "h:mm:ss a")
            guard let fit = result.fit else {
                #expect(stage == 0, "\(width): gave way, then didn't")
                #expect(result.textWidth >= 25 * em)
                continue
            }
            let now: Int
            if fit.isStacked {
                now = 6
                #expect(result.textWidth == width - 40)
            } else if fit.timeMode == .underName {
                now = 5
                #expect(result.textWidth >= 8 * em, "\(width)")
                #expect(fit.nickWidth >= six)
            } else if fit.nickWidth < nine {
                // Under 9 characters: the time is as short as it gets and
                // the gaps are tight.
                now = 4
                #expect(fit.timePattern == "h:mm", "\(width)")
                #expect(fit.timeGap == ColumnsFit.tightTimeGap && fit.separatorGap == ColumnsFit.tightSeparatorGap)
                #expect(fit.nickWidth >= six)
                #expect(result.textWidth >= 15 * em, "\(width)")
            } else if fit.separatorGap == ColumnsFit.tightSeparatorGap {
                now = 3
                #expect(fit.timePattern == "h:mm", "\(width)")
                #expect(fit.nickWidth == nine)
            } else if fit.timePattern != "h:mm:ss a" {
                now = 2
                // The name column went as far as step 1 takes it.
                #expect(fit.nickWidth == nine, "\(width): \(fit.nickWidth)")
            } else {
                now = 1
                #expect(result.textWidth >= 25 * em, "\(width)")
            }
            // Up to the gaps, a step that ran was enough for 25 em: the
            // next one didn't run.
            if now <= 3 { #expect(result.textWidth >= 25 * em, "\(width)") }
            #expect(now >= stage, "\(width): step \(now) after step \(stage)")
            stage = now
        }
        #expect(stage == 6, "the narrowest stacks")
    }

    /// The seconds go first, then the AM/PM, and never the hour: a 12-hour
    /// clock stays 12-hour, a 24-hour one 24-hour, at every width.
    @Test(arguments: ["h:mm:ss a", "h:mm a", "HH:mm:ss", "HH:mm", "a h:mm", "[HH:mm:ss]", "K:mm a", "H.mm.ss"])
    func theClockNeverSwitches(pattern: String) throws {
        let hours = Set(pattern.filter { "hHkK".contains($0) })
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        let evening = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 28, hour: 22, minute: 58, second: 7)))
        let twelve = pattern.contains("h") || pattern.contains("K")
        var seen: Set<String> = []
        for width in stride(from: CGFloat(1000), through: 300, by: -3) {
            guard let fit = layout(width, pattern: pattern).fit, !fit.isStacked else { continue }
            seen.insert(fit.timePattern)
            #expect(Set(fit.timePattern.filter { "hHkK".contains($0) }) == hours, "\(width): \(fit.timePattern)")
            let written = TimestampFormat.formatter(pattern: fit.timePattern, locale: Locale(identifier: "en_US")).string(from: evening)
            #expect(written.contains(twelve ? "10" : "22"), "\(fit.timePattern) wrote \(written)")
        }
        #expect(!seen.isEmpty)
    }

    /// The seconds go before the AM/PM, and each only while it's needed.
    @Test func theSecondsGoBeforeTheAMPM() {
        var patterns: [String] = []
        for width in stride(from: CGFloat(900), through: 400, by: -1) {
            guard let pattern = layout(width, pattern: "h:mm:ss a").fit?.timePattern, patterns.last != pattern else { continue }
            patterns.append(pattern)
        }
        #expect(patterns == ["h:mm:ss a", "h:mm a", "h:mm"])
    }

    /// The name column never goes under 6 characters, and moves in whole
    /// characters, so a resize changes the rows every few points rather
    /// than at every one.
    @Test(arguments: [CGFloat(13), 16, 28])
    func theNameColumnMovesInWholeCharactersDownToSix(size: CGFloat) {
        let advance = advance(size)
        let widest = 120 * size / 13
        var widths: Set<CGFloat> = []
        for width in stride(from: CGFloat(1400), through: 150, by: -1) {
            guard let fit = layout(width, size: size).fit, !fit.isStacked, fit.timeMode == .column else { continue }
            widths.insert(fit.nickWidth)
            #expect(fit.nickWidth >= min(widest, name(6, size: size)), "\(width): \(fit.nickWidth)")
            let whole = (1...40).contains { fit.nickWidth == name($0, size: size) }
            #expect(fit.nickWidth == widest || whole, "\(width): \(fit.nickWidth) isn't a whole number of characters")
        }
        // A width for each character from the widest to 6, no more.
        #expect(widths.count <= Int(widest / advance) - 6 + 2)
    }

    /// The person's "Name column width" is the widest the column gets: a
    /// narrower one only gives way from there.
    @Test func theNameColumnWidthIsTheWidest() throws {
        let narrow = try #require(layout(420, nickWidth: 70).fit)
        #expect(narrow.nickWidth <= 70)
        #expect(layout(1200, nickWidth: 70).fit == nil)
        for width in stride(from: CGFloat(1200), through: 300, by: -7) {
            if let fit = layout(width, nickWidth: 100).fit, !fit.isStacked, fit.timeMode == .column {
                #expect(fit.nickWidth <= 100)
            }
        }
    }

    /// Under 15 em the time goes under the name, in the name column, small.
    @Test func theTimeGoesUnderTheNameUnder15Em() throws {
        let under = try #require(layout(375).fit)
        #expect(under.timeMode == .underName && under.timeWidth == 0 && !under.isStacked)
        #expect(under.timePattern == "h:mm")
        // Just wide enough for 15 em with the time in its column.
        let column = try #require(layout(402).fit)
        #expect(column.timeMode == .column && column.timeWidth > 0)
        #expect(layout(402).textWidth >= 15 * 16)
    }

    /// A time at the right edge goes under the name too, under 15 em, as
    /// one on the left does: the same widths, the text the same.
    @Test func aTimeOnTheRightGoesUnderTheNameUnder15Em() throws {
        let right = layout(375, position: .right)
        let fit = try #require(right.fit)
        #expect(fit.timeMode == .underName && fit.timeWidth == 0 && !fit.isStacked)
        #expect(fit.timePattern == "h:mm")
        let left = layout(375)
        #expect(right == left)
        // Stacked, as from the left: the whole time, above the message.
        let stacked = try #require(layout(375, size: 45, position: .right).fit)
        #expect(stacked.isStacked && stacked.timePattern == "h:mm a")
    }

    /// At 15 em or more, a time at the right edge keeps its column there,
    /// shorter ('h:mm').
    @Test func aTimeOnTheRightKeepsItsColumnFrom15Em() throws {
        let wide = layout(420, position: .right)
        let fit = try #require(wide.fit)
        #expect(fit.timeMode == .column && fit.timeWidth > 0 && fit.timePattern == "h:mm")
        #expect(wide.textWidth >= 15 * 16)
        // Narrowing, it keeps its column while the text gets 15 em, then
        // goes under the name for good (until the columns stack).
        var underName = false
        for width in stride(from: CGFloat(600), through: 300, by: -1) {
            let result = layout(width, position: .right)
            guard let fit = result.fit, !fit.isStacked else { continue }
            if fit.timeMode == .column {
                #expect(!underName, "back in its column at \(width)")
                #expect(result.textWidth >= 15 * 16, "\(width)")
            } else {
                underName = true
            }
        }
        #expect(underName)
    }

    /// Times on their own lines (Top, Bottom) and no times: only the names
    /// and gaps give way, and the time never goes under the name.
    @Test(arguments: [TimestampPosition.top, .bottom])
    func timesOnTheirOwnLinesKeepTheirPattern(position: TimestampPosition) throws {
        let fit = try #require(layout(375, position: position).fit)
        #expect(fit.timePattern == "h:mm a" && fit.timeWidth == 0 && fit.timeMode == .column)
        let none = try #require(layout(375, times: false).fit)
        #expect(none.timeWidth == 0 && none.timeMode == .column)
        for width in stride(from: CGFloat(600), through: 200, by: -5) {
            #expect(layout(width, position: position).fit?.timeMode != .underName, "\(width)")
            #expect(layout(width, times: false).fit?.timeMode != .underName, "\(width)")
        }
    }

    /// Under 8 em the columns stack: the name and time above the message,
    /// which gets the whole row (#114).
    @Test func theLargestTextStacks() throws {
        // A 375-point iPhone at the largest accessibility size (45-point
        // chat text): the columns alone were wider than the screen.
        let largest = layout(375, size: 45)
        let fit = try #require(largest.fit)
        #expect(fit.isStacked && fit.nickWidth == 0 && fit.timeWidth == 0)
        #expect(largest.textWidth == 335)
        // The whole time: it has the line to itself.
        #expect(fit.timePattern == "h:mm a")
        var style = ChatStyle()
        style.layout = .columns
        #expect(ColumnsMetrics(style: style.withColumnsFit(fit)).textX == 0)
        // Wider, at the same size, the time goes under the name first.
        #expect(try #require(layout(800, size: 45).fit).isStacked == false)
    }

    // MARK: The approved renders (#113's C1)

    /// The widths the approved renders were made with, within a point or
    /// two (they're iOS's fonts; these are the Mac's).
    @Test func matchesTheApprovedWidths() throws {
        // iPhone 12 mini, SE: 375 points, 16-point text.
        let mini = layout(375)
        let miniFit = try #require(mini.fit)
        #expect(abs(mini.textWidth - 267) <= 2, "\(mini.textWidth)")
        #expect(abs(miniFit.nickWidth - 57) <= 2, "\(miniFit.nickWidth)")
        #expect(miniFit.timeMode == .underName && miniFit.timePattern == "h:mm")
        #expect(miniFit.timeGap == 6 && miniFit.separatorGap == 5)

        // iPhone 17 Pro: 402 points. The time keeps its column, 'h:mm'.
        let pro = layout(402)
        let proFit = try #require(pro.fit)
        #expect(proFit.timeMode == .column && proFit.timePattern == "h:mm" && abs(proFit.timeWidth - 40) <= 1)
        #expect(abs(proFit.nickWidth - 57) <= 2)
        #expect(abs(pro.textWidth - 248) <= 2, "\(pro.textWidth)")

        // A narrow iPad window, about 500 points.
        let pad = layout(500)
        let padFit = try #require(pad.fit)
        #expect(abs(pad.textWidth - 346) <= 2, "\(pad.textWidth)")
        #expect(abs(padFit.nickWidth - 57) <= 2 && padFit.timeMode == .column && abs(padFit.timeWidth - 40) <= 1)

        // A 680-point Mac window with the sidebar and member list: a
        // 360-point conversation, at 13 and 16 points (the Mac's name
        // column is 120 points, not grown).
        let mac16 = layout(360, nickWidth: 120)
        let mac16Fit = try #require(mac16.fit)
        #expect(abs(mac16.textWidth - 250) <= 2, "\(mac16.textWidth)")
        #expect(abs(mac16Fit.nickWidth - 59) <= 2 && mac16Fit.timeMode == .underName)
        let mac13 = layout(360, size: 13, nickWidth: 120)
        let mac13Fit = try #require(mac13.fit)
        #expect(abs(mac13.textWidth - 221) <= 2, "\(mac13.textWidth)")
        #expect(abs(mac13Fit.nickWidth - 49) <= 2 && mac13Fit.timeMode == .column && abs(mac13Fit.timeWidth - 33) <= 1)
    }

    // MARK: Drawing

    /// The rows draw the shorter time, and only in Columns.
    @Test func rowsDrawTheShorterTimeOnlyInColumns() throws {
        var style = ChatStyle()
        style.layout = .columns
        style.fontSize = 16
        style.timestampPattern = "h:mm:ss a"
        style.timestampLocaleIdentifier = "en_US"
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        let date = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 28, hour: 21, minute: 37, second: 9)))
        let fitted = style.withColumnsFit(ColumnsFit.layout(conversationWidth: 375, style: style).fit)
        #expect(fitted.columnsTimestamp(date) == "9:37")
        #expect(fitted.timestamp(date) == "9:37:09 PM")
        var grouped = fitted
        grouped.layout = .grouped
        #expect(grouped.columnsTimestamp(date) == "9:37:09 PM")
        #expect(grouped.activeColumnsFit == nil)
        #expect(style.columnsTimestamp(date) == "9:37:09 PM")
    }

    /// Times at the right edge take the shorter time's column, and the
    /// hover toolbar moves in by that much less.
    @Test func rightEdgeTimesUseTheShorterColumn() throws {
        let style = rightEdgeStyle()
        let full = TimestampMetrics.trailingColumnWidth(style: style)
        let fit = try #require(ColumnsFit.layout(conversationWidth: 420, style: style).fit)
        #expect(fit.timeMode == .column)
        let fitted = style.withColumnsFit(fit)
        #expect(TimestampMetrics.trailingColumnWidth(style: fitted) < full)
        #expect(TimestampMetrics.toolbarInset(style: fitted) < TimestampMetrics.toolbarInset(style: style))
        #expect(!ColumnsMetrics(style: fitted).timeUnderName)
    }

    /// Under the name, a right-edge time is drawn there, a message's and
    /// an event's, and the right edge keeps no column for it.
    @Test func rightEdgeTimesDrawUnderTheName() throws {
        let style = rightEdgeStyle()
        let fit = try #require(ColumnsFit.layout(conversationWidth: 375, style: style).fit)
        #expect(fit.timeMode == .underName)
        let metrics = ColumnsMetrics(style: style.withColumnsFit(fit))
        #expect(metrics.timeUnderName && metrics.timeWidth == 0)
        let message = TimestampPlacement.message(layout: .columns, position: .right, isContinuation: false, isHovered: false, showTimestamps: true)
        #expect(metrics.showsTimeUnderName(message))
        #expect(metrics.showsTimeUnderName(TimestampPlacement.event(layout: .columns, position: .right, showTimestamps: true)))
        // Top and Bottom keep their own lines.
        var top = style
        top.columnsTimestampPosition = .top
        let topMetrics = ColumnsMetrics(style: top.withColumnsFit(ColumnsFit.layout(conversationWidth: 375, style: top).fit))
        #expect(!topMetrics.timeUnderName)
        #expect(!topMetrics.showsTimeUnderName(TimestampPlacement.message(layout: .columns, position: .top, isContinuation: false, isHovered: false, showTimestamps: true)))
    }

    private func rightEdgeStyle() -> ChatStyle {
        var style = ChatStyle()
        style.layout = .columns
        style.fontSize = 16
        style.columnsTimestampPosition = .right
        style.timestampPattern = "h:mm a"
        style.timestampLocaleIdentifier = "en_US"
        return style
    }
}
