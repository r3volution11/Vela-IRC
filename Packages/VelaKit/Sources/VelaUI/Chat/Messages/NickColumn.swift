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
import VelaTheme

// A custom format with a nick width (`[{time}] <{nick:10}> {text}`) draws
// the message's line in columns, as the Columns layout does: what's before
// the nick's word (the lead, `[9:41] `), the word in a cell as wide as the
// width's characters of the nick's font, the nick at the cell's trailing
// edge, against the text (`<alice>`, `   <bob>`), then what's after the
// nick (`> `), and the text, which wraps under itself. A nick longer than
// the cell ends in "…"; VoiceOver reads the message's label, with the
// whole nick, and the person's menu and Copy Nick have it whole too.
//
// What it costs: the widths are measured once per resolution of the
// format (`MessageTemplateRenderer.resolved`), with the time at its widest
// (two-digit hours, so 9:41 and 10:41 line up) and the widest status, in
// the fonts the pieces are drawn in. A row builds the runs it built
// before, cut in three, and lays out three short texts beside its message
// with `NickColumnLayout`, which measures nothing of its own.
//
// Where the text would be narrower than 12 characters, as with a wide
// column on a small iPhone at the largest text sizes, the text goes under
// the column's line instead, the whole row wide: every row of a list is as
// wide as the next, so they all do, and still line up.

/// A nick column's fixed widths, for one style and template.
struct NickColumnMetrics: Equatable {
    /// What's before the nick's word, at its widest.
    var leadWidth: CGFloat
    /// The nick's word up to the nick, and the width's characters of the
    /// nick's font: "0"s, so the width grows with the text size.
    var cellWidth: CGFloat
    /// The rest of the word after the nick (`>`): kept free on a line
    /// without a nick.
    var closingWidth: CGFloat
    /// Narrower than this, the text goes under the column's line.
    var minimumTextWidth: CGFloat

    /// The characters the text keeps beside the column, at least.
    static let minimumTextCharacters: CGFloat = 12

    init(leadWidth: CGFloat, cellWidth: CGFloat, closingWidth: CGFloat, minimumTextWidth: CGFloat) {
        self.leadWidth = leadWidth
        self.cellWidth = cellWidth
        self.closingWidth = closingWidth
        self.minimumTextWidth = minimumTextWidth
    }

    /// `column`'s widths in `style`'s fonts; `formatter` makes a
    /// `{time:…}` pattern's formatter.
    @MainActor
    init(column: MessageTemplate.NickColumn, style: ChatStyle, formatter: (String?) -> DateFormatter?) {
        func measure(_ text: String, _ font: PlatformFont) -> CGFloat {
            NSAttributedString(string: text, attributes: [.font: font]).size().width
        }
        func width(_ segment: MessageTemplate.Segment) -> CGFloat {
            typealias Renderer = MessageTemplateRenderer
            switch segment {
            case .literal(let text, let segmentStyle):
                return measure(text, Renderer.platformFont(segmentStyle, role: .literal, style: style))
            case .field(.mode, let segmentStyle):
                let font = Renderer.platformFont(segmentStyle, role: .mode, style: style)
                return Self.statusPrefixes.map { measure($0, font) }.max() ?? 0
            case .field(.time(let pattern), let segmentStyle):
                let font = Renderer.platformFont(segmentStyle, role: .time, style: style)
                let made = formatter(pattern)
                return Self.sampleTimes.map { measure(made?.string(from: $0) ?? style.timestamp($0), font) }.max() ?? 0
            case .field(.nick(let width), let segmentStyle):
                return CGFloat(width ?? 0) * measure("0", Renderer.platformFont(segmentStyle, role: .nick, style: style))
            case .field(.account, _), .field(.text, _), .lineBreak:
                // An account is as long as it is: what's after it moves.
                return 0
            }
        }
        func width(_ segments: [MessageTemplate.Segment]) -> CGFloat {
            segments.reduce(0) { $0 + width($1) }
        }
        let nick = MessageTemplate.Segment.field(.nick(width: column.width), column.nickStyle)
        // A point to spare, as `TimestampMetrics` has, for rounding.
        leadWidth = column.lead.isEmpty ? 0 : ceil(width(column.lead)) + 1
        cellWidth = ceil(width(column.opening + [nick])) + 1
        // Exact: on a line without a nick it stands in for the text drawn
        // there on the others.
        closingWidth = width(column.closing)
        minimumTextWidth = Self.minimumTextCharacters * measure("0", style.bodyPlatformFont)
    }

    /// Every status prefix `{mode}` can show, to measure the widest.
    static let statusPrefixes = ["~", "&", "@", "%", "+"]

    /// Times to measure the widest by: two-digit hours in the morning and
    /// afternoon, a two-digit day, and the longest month and weekday names.
    static let sampleTimes: [Date] = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        return [(12, 28, 10, 58, 58), (12, 28, 22, 58, 58), (12, 28, 12, 0, 0), (9, 30, 22, 58, 58)].compactMap { month, day, hour, minute, second in
            calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour, minute: minute, second: second))
        }
    }()
}

/// A row's nick column, filled in (`MessageTemplateRenderer.parts`).
struct NickColumnParts {
    /// Before the nick's word: `[9:41] `.
    var lead: AttributedString?
    /// The nick's word up to and with the whole nick (`<alice`); nil on a
    /// line without a nick, which leaves the cell empty.
    var cell: AttributedString?
    /// The rest of the word and what's between it and the text: `> `.
    var after: AttributedString?
    var metrics: NickColumnMetrics

    /// The cell's room: with no nick, the closing's too, which isn't drawn.
    var cellWidth: CGFloat { cell == nil ? metrics.cellWidth + metrics.closingWidth : metrics.cellWidth }

    /// The line before the text as one run, the nick whole.
    var composed: AttributedString {
        var result = AttributedString()
        for part in [lead, cell, after] {
            if let part { result.append(part) }
        }
        return result
    }
}

/// The message's line of a format with a nick width: the column's three
/// texts, then `message` (the text and what follows it on its line).
struct NickColumnLine<Message: View>: View {
    @Environment(\.theme) private var theme
    @Environment(\.chatStyle) private var style
    let column: NickColumnParts
    var italic = false
    /// The sender, whose menu the cell opens (in the list, not previews).
    var menuNick: String?
    var userHost: String?
    @ViewBuilder let message: () -> Message

    var body: some View {
        NickColumnLayout(
            leadWidth: column.lead == nil ? 0 : column.metrics.leadWidth,
            cellWidth: column.cellWidth,
            minimumTextWidth: column.metrics.minimumTextWidth,
            hasLead: column.lead != nil,
            hasAfter: column.after != nil
        ) {
            if let lead = column.lead {
                formatText(lead)
            }
            Group {
                if let cell = column.cell {
                    formatText(cell)
                        .truncationMode(.tail)
                } else {
                    Text(verbatim: " ")
                }
            }
            .nickContextMenu(menuNick, userHost: userHost)
            if let after = column.after {
                formatText(after)
            }
            message()
        }
    }

    /// The format's text as the lines around the message draw it.
    private func formatText(_ text: AttributedString) -> some View {
        Text(text)
            .font(style.bodyFont)
            .italic(italic)
            .foregroundStyle(theme[ThemeKey.chatForeground])
            .lineLimit(1)
    }
}

/// Lays out a nick column's line (`NickColumnLine`): the lead at least
/// `leadWidth` wide, the cell `cellWidth` wide with what's in it against
/// its trailing edge, what's after it, then the text, which wraps in what's
/// left; their first lines share a baseline. With less than
/// `minimumTextWidth` left, the text goes under them, the whole width, and
/// the cell is as wide as what's in it.
///
/// Its subviews: the lead (when `hasLead`), the cell, what's after it (when
/// `hasAfter`) and the text. It takes the whole width it's offered: offered
/// only its text's, a short message would seem to leave the text no room.
struct NickColumnLayout: Layout {
    var leadWidth: CGFloat
    var cellWidth: CGFloat
    var minimumTextWidth: CGFloat
    var hasLead: Bool
    var hasAfter: Bool
    /// Between the column's line and the text under it.
    var stackedSpacing: CGFloat = 1

    struct Arrangement {
        var width: CGFloat?
        var size: CGSize = .zero
        var stacked = false
        /// Each subview's place and what it's offered.
        var places: [(origin: CGPoint, proposal: ProposedViewSize)] = []
    }

    func makeCache(subviews: Subviews) -> Arrangement? { nil }

    func updateCache(_ cache: inout Arrangement?, subviews: Subviews) { cache = nil }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Arrangement?) -> CGSize {
        arrangement(for: proposal.width, subviews: subviews, cache: &cache).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Arrangement?) {
        let arrangement = arrangement(for: bounds.width, subviews: subviews, cache: &cache)
        for (subview, place) in zip(subviews, arrangement.places) {
            subview.place(at: CGPoint(x: bounds.minX + place.origin.x, y: bounds.minY + place.origin.y), proposal: place.proposal)
        }
    }

    private func arrangement(for width: CGFloat?, subviews: Subviews, cache: inout Arrangement?) -> Arrangement {
        if let cache, cache.width == width { return cache }
        let made = arrange(width, subviews: subviews)
        cache = made
        return made
    }

    func arrange(_ offered: CGFloat?, subviews: Subviews) -> Arrangement {
        var arrangement = Arrangement(width: offered)
        guard subviews.count == 2 + (hasLead ? 1 : 0) + (hasAfter ? 1 : 0) else { return arrangement }
        let width = offered.flatMap { $0.isFinite ? $0 : nil }
        var index = 0
        func next() -> LayoutSubview {
            defer { index += 1 }
            return subviews[index]
        }
        let lead = hasLead ? next() : nil
        let cell = next()
        let after = hasAfter ? next() : nil
        let text = next()

        let leadSize = lead?.sizeThatFits(.unspecified) ?? .zero
        let afterSize = after?.sizeThatFits(.unspecified) ?? .zero
        let leadRoom = lead == nil ? 0 : max(leadWidth, leadSize.width)
        let columnWidth = leadRoom + cellWidth + afterSize.width
        let stacked = width.map { $0 - columnWidth < minimumTextWidth } ?? false
        arrangement.stacked = stacked

        // The column's line: the cell's own width when stacked, as there's
        // no column to line up beside.
        let cellOffer = ProposedViewSize(width: stacked ? min(cellWidth, max(0, (width ?? 0) - leadSize.width - afterSize.width)) : cellWidth, height: nil)
        let textOffer = ProposedViewSize(width: stacked ? width : width.map { max(0, $0 - columnWidth) }, height: nil)
        let leadDimensions = lead?.dimensions(in: .unspecified)
        let cellDimensions = cell.dimensions(in: cellOffer)
        let afterDimensions = after?.dimensions(in: .unspecified)
        let textDimensions = text.dimensions(in: textOffer)

        var lineItems: [(dimensions: ViewDimensions, x: CGFloat, offer: ProposedViewSize)] = []
        var x: CGFloat = 0
        if let leadDimensions {
            lineItems.append((leadDimensions, 0, .unspecified))
            x = stacked ? leadDimensions.width : leadRoom
        }
        if stacked {
            lineItems.append((cellDimensions, x, cellOffer))
            x += cellDimensions.width
        } else {
            // Against the cell's trailing edge, so the nick meets the text.
            lineItems.append((cellDimensions, x + cellWidth - cellDimensions.width, cellOffer))
            x += cellWidth
        }
        if let afterDimensions {
            lineItems.append((afterDimensions, x, .unspecified))
            x += afterDimensions.width
        }
        var baseline = lineItems.map { $0.dimensions[.firstTextBaseline] }.max() ?? 0
        if !stacked { baseline = max(baseline, textDimensions[.firstTextBaseline]) }
        var places = lineItems.map { item in
            (origin: CGPoint(x: item.x, y: baseline - item.dimensions[.firstTextBaseline]), proposal: item.offer)
        }
        var height = places.indices.map { places[$0].origin.y + lineItems[$0].dimensions.height }.max() ?? 0
        if stacked {
            let top = height + stackedSpacing
            places.append((CGPoint(x: 0, y: top), textOffer))
            height = top + textDimensions.height
            arrangement.size = CGSize(width: width ?? max(x, textDimensions.width), height: height)
        } else {
            let textTop = baseline - textDimensions[.firstTextBaseline]
            places.append((CGPoint(x: x, y: textTop), textOffer))
            height = max(height, textTop + textDimensions.height)
            arrangement.size = CGSize(width: width ?? x + textDimensions.width, height: height)
        }
        arrangement.places = places
        return arrangement
    }
}

// MARK: Fonts to measure with

extension MessageTemplateRenderer {
    /// `font(_:role:style:)` as the platform's font, to measure with
    /// (`NickColumnMetrics`): the same size, weight and design.
    static func platformFont(_ segment: MessageTemplate.Style, role: Role, style: ChatStyle) -> PlatformFont {
        let size: Double = switch role {
        case .time: segment.small ? style.gutterTimestampSize : max(9, style.fontSize - 2)
        case .literal, .account, .nick, .mode: segment.small ? max(9, style.fontSize - 2) : style.fontSize
        }
        let weight: PlatformFont.Weight = segment.bold ? .bold : (role == .nick || role == .mode ? .semibold : .regular)
        let font: PlatformFont
        if segment.code || (role != .time && style.monospace) {
            font = monospaced(family: style.monospaceFontFamily, size: size, weight: weight)
        } else if role == .time {
            font = .monospacedDigitSystemFont(ofSize: size, weight: weight)
        } else if style.fontFamily.isEmpty {
            font = .systemFont(ofSize: size, weight: weight)
        } else {
            font = named(style.fontFamily, size: size, weight: weight) ?? .systemFont(ofSize: size, weight: weight)
        }
        return segment.italic ? italicized(font) : font
    }

    private static func monospaced(family: String, size: Double, weight: PlatformFont.Weight) -> PlatformFont {
        let system = PlatformFont.monospacedSystemFont(ofSize: size, weight: weight)
        guard !family.isEmpty, family != "SF Mono" else { return system }
        return named(family, size: size, weight: weight) ?? system
    }

    /// The font named `name`, at `weight` when it has it, as SwiftUI's
    /// `.custom(_:size:)` with `.weight(_:)` finds it.
    private static func named(_ name: String, size: Double, weight: PlatformFont.Weight) -> PlatformFont? {
        guard let font = PlatformFont(name: name, size: size) else { return nil }
        guard weight != .regular else { return font }
        #if os(macOS)
        let descriptor = font.fontDescriptor.addingAttributes([.traits: [NSFontDescriptor.TraitKey.weight: weight.rawValue]])
        return NSFont(descriptor: descriptor, size: size) ?? font
        #else
        let descriptor = font.fontDescriptor.addingAttributes([.traits: [UIFontDescriptor.TraitKey.weight: weight.rawValue]])
        return UIFont(descriptor: descriptor, size: size)
        #endif
    }

    private static func italicized(_ font: PlatformFont) -> PlatformFont {
        #if os(macOS)
        let descriptor = font.fontDescriptor.withSymbolicTraits(font.fontDescriptor.symbolicTraits.union(.italic))
        return NSFont(descriptor: descriptor, size: font.pointSize) ?? font
        #else
        guard let descriptor = font.fontDescriptor.withSymbolicTraits(font.fontDescriptor.symbolicTraits.union(.traitItalic)) else { return font }
        return UIFont(descriptor: descriptor, size: font.pointSize)
        #endif
    }
}
