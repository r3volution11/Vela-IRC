// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

#if os(macOS)
import AppKit
#else
import UIKit
#endif
import SwiftUI

// What the interface outside the messages needs to follow the text size
// (Dynamic Type) on iPhone and iPad, beside `Font.ui`: sizes for frames and
// for UIKit's fonts, room for a second line at the largest sizes, and a
// rebuild for sheets. On the Mac each is exactly what it was before:
// the Mac has no Dynamic Type, and its interface keeps its own sizes.

extension Platform {
    /// A size in the Mac's points as `Font.ui` draws it: the same on the
    /// Mac; on iPhone and iPad bigger by `textScale` (16/13 at the default
    /// text size, following Dynamic Type from there). For what has to match
    /// a `.ui` font's size: a badge's minimum width, a capped glyph.
    @MainActor
    static func uiSize(_ points: CGFloat) -> CGFloat {
        #if os(macOS)
        points
        #else
        (points * textScale).rounded()
        #endif
    }

    /// The `touchTargetInset(_:edges:)` that makes one line of `.ui(size:)`
    /// text a 44-point touch target on iPhone and iPad, at the current text
    /// size, and never less than `minimum`. `minimum` on the Mac, where the
    /// inset does nothing.
    @MainActor
    static func fullTouchInset(forTextOfSize points: CGFloat, minimum: CGFloat = 6) -> CGFloat {
        #if os(macOS)
        minimum
        #else
        let line = UIFont.systemFont(ofSize: uiSize(points), weight: .medium).lineHeight
        return max(minimum, ((44 - line) / 2).rounded(.up))
        #endif
    }
}

extension Font {
    /// `Font.ui`, growing with the text size on iPhone and iPad only up to
    /// `maximum` points: for the glyph of a button that keeps its size at
    /// every text size, as the system's bar buttons do (toolbars, the
    /// message box's buttons). Those show their name large on a touch and
    /// hold instead (`accessibilityShowsLargeContentViewer`). The Mac's is
    /// `Font.ui`'s.
    @MainActor
    static func ui(size: CGFloat, upTo maximum: CGFloat, weight: Font.Weight? = nil, design: Font.Design? = nil) -> Font {
        #if os(macOS)
        .ui(size: size, weight: weight, design: design)
        #else
        .system(size: min(Platform.uiSize(size), maximum), weight: weight, design: design)
        #endif
    }
}

extension PlatformFont {
    /// The system font at a size in the Mac's points, as `Font.ui` sizes
    /// it: for the AppKit and UIKit fields SwiftUI fonts don't reach (the
    /// palette's search field).
    @MainActor
    static func ui(size: CGFloat, weight: PlatformFont.Weight = .regular) -> PlatformFont {
        .systemFont(ofSize: Platform.uiSize(size), weight: weight)
    }
}

/// A length that grows with the text size on iPhone and iPad, from the
/// value given at the default size (`@ScaledMetric`), and stays the value
/// given on the Mac. For a frame around text that would otherwise cut it
/// off at the larger sizes: a row's height, a header's.
@propertyWrapper
struct UIScaledMetric: DynamicProperty {
    #if os(iOS)
    @ScaledMetric private var scaled: CGFloat
    #endif
    private let base: CGFloat

    init(wrappedValue: CGFloat, relativeTo textStyle: Font.TextStyle = .body) {
        base = wrappedValue
        #if os(iOS)
        _scaled = ScaledMetric(wrappedValue: wrappedValue, relativeTo: textStyle)
        #endif
    }

    var wrappedValue: CGFloat {
        #if os(iOS)
        scaled
        #else
        base
        #endif
    }
}

/// True at the accessibility text sizes on iPhone and iPad (Larger
/// Accessibility Sizes, in Settings → Accessibility → Display & Text Size),
/// where a row's one line holds only a word or two: text gets more lines,
/// and some rows stack what sat side by side. Always false on the Mac.
@propertyWrapper
struct LargeText: DynamicProperty {
    #if os(iOS)
    @Environment(\.dynamicTypeSize) private var size
    var wrappedValue: Bool { size.isAccessibilitySize }
    #else
    var wrappedValue: Bool { false }
    #endif

    init() {}
}

extension View {
    /// `lines` lines of text, and up to `largeText` at the accessibility
    /// text sizes on iPhone and iPad (`LargeText`), where one line would
    /// cut most of it off. The Mac keeps `lines`.
    func lineLimit(_ lines: Int, largeText: Int?) -> some View {
        modifier(LargeTextLineLimit(lines: lines, largeTextLines: largeText))
    }

    /// Builds the view again when the text size changes on iPhone and iPad.
    /// The interface's text reads its size as it's drawn (`Font.ui`), not
    /// from the environment, so `MobileRootView` rebuilds the window for a
    /// new size; a sheet's content isn't part of that and needs its own.
    ///
    /// Put it on the view whose body draws the text (`SettingsPaneView(…)
    /// .rebuildsForTextSize()`), not inside that body: the body has to run
    /// again, as a new view, for its sizes to be read again. A view that
    /// sizes text in its own body reads `\.dynamicTypeSize` itself and
    /// takes it as its content's `id`. Nothing on the Mac.
    func rebuildsForTextSize() -> some View {
        modifier(TextSizeRebuild())
    }

    /// Room for a finger around a small control on iPhone and iPad (a link
    /// in a row, a row's ⚙ menu, the header's topic): `inset` points above
    /// and below that take touches too. Put it on the control's label,
    /// inside its button, so the button (and VoiceOver's frame for it)
    /// grows; then `touchTargetOutset(_:edges:)` with the same `inset` on
    /// the button, so nothing around it moves. `edges` keeps the extra room
    /// off a side where another control sits close. Nothing on the Mac,
    /// where the pointer is precise.
    func touchTargetInset(_ inset: CGFloat, edges: Edge.Set = .vertical) -> some View {
        #if os(iOS)
        padding(edges, inset).contentShape(Rectangle())
        #else
        self
        #endif
    }

    /// Gives back the room `touchTargetInset(_:edges:)` took, so the bigger
    /// touch target overlaps the space around the control instead of
    /// pushing it away.
    func touchTargetOutset(_ inset: CGFloat, edges: Edge.Set = .vertical) -> some View {
        #if os(iOS)
        padding(edges, -inset)
        #else
        self
        #endif
    }
}

private struct LargeTextLineLimit: ViewModifier {
    @LargeText private var isLargeText
    let lines: Int
    let largeTextLines: Int?

    func body(content: Content) -> some View {
        content.lineLimit(isLargeText ? largeTextLines : lines)
    }
}

private struct TextSizeRebuild: ViewModifier {
    #if os(iOS)
    @Environment(\.dynamicTypeSize) private var size
    #endif

    func body(content: Content) -> some View {
        #if os(iOS)
        content.id(size)
        #else
        content
        #endif
    }
}

/// Text that wraps only between its words. At the largest text sizes on
/// iPhone and iPad, in a column as narrow as the sidebar, one word can be
/// wider than the line, and SwiftUI then breaks it inside ("netwo / rks").
/// Here the text is drawn smaller instead, a step at a time until its widest
/// word fits, down to half its size: the rule Vela's one-line labels keep
/// (smaller rather than broken mid-word, `minimumScaleFactor(0.5)`), for
/// text of more than one line. It wraps as before, and grows as tall as it
/// needs. Where its words fit, and on the Mac, it's the text as it was.
///
/// With a line limit around it (`.lineLimit(2)`, a header's name), it keeps
/// to those lines, and where even half its size leaves a word too wide, it
/// shows that size on one line cut short ("#vela-off…"), never a word
/// broken over two.
///
/// `size`, `maximum` and `weight` are `Font.ui`'s.
struct WholeWordsText: View {
    #if os(iOS)
    @Environment(\.lineLimit) private var lineLimit
    #endif
    let text: String
    let size: CGFloat
    /// `Font.ui(size:upTo:weight:)`'s cap, for a button's label.
    var maximum: CGFloat?
    var weight: Font.Weight?

    init(_ text: String, size: CGFloat, upTo maximum: CGFloat? = nil, weight: Font.Weight? = nil) {
        self.text = text
        self.size = size
        self.maximum = maximum
        self.weight = weight
    }

    /// The sizes tried, largest first. The last is used even if a word is
    /// still wider than its line, unless there's a line limit.
    static let scales: [CGFloat] = [1, 0.9, 0.8, 0.7, 0.6, 0.5]

    var body: some View {
        #if os(iOS)
        ViewThatFits(in: .horizontal) {
            ForEach(Self.scales, id: \.self) { scale in
                candidate(font(scale))
            }
            // With a line limit, where no size fits: the smallest, cut
            // short on one line rather than broken mid-word.
            if lineLimit != nil {
                Text(text)
                    .font(font(Self.scales.last!))
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
        }
        #else
        Text(text)
            .font(font(1))
            .fixedSize(horizontal: false, vertical: true)
        #endif
    }

    private func font(_ scale: CGFloat) -> Font {
        if let maximum {
            .ui(size: size * scale, upTo: maximum * scale, weight: weight)
        } else {
            .ui(size: size * scale, weight: weight)
        }
    }

    #if os(iOS)
    /// The text at one size. To the choice it's as wide as its widest word
    /// (each word on a line of its own, measured and not drawn); in place,
    /// it's the text, wrapped in the width it's given.
    private func candidate(_ font: Font) -> some View {
        ZStack {
            Text(text.split(whereSeparator: \.isWhitespace).joined(separator: "\n"))
                .font(font)
                // Every word measured, whatever the text's line limit.
                .lineLimit(nil)
                .fixedSize()
                .frame(height: 0)
                .hidden()
                .accessibilityHidden(true)
            Text(text)
                .font(font)
                .fixedSize(horizontal: false, vertical: true)
                // No width of its own to the choice; the width it's
                // given, in place.
                .frame(idealWidth: 0)
        }
    }
    #endif
}
