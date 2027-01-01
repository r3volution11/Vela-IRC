// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

#if os(macOS)
import AppKit
#else
import UIKit
#endif
import SwiftUI
import VelaFoundation
import VelaStore
import VelaTheme

// Building blocks shared by the Settings panes, the network editor and the
// theme editor. Everything is drawn from `settings.*` theme tokens.

// MARK: - Notes

extension View {
    /// The color of Settings' small secondary text: a page's subtitle, a
    /// section's footer, a row's detail. `settings.secondaryForeground`,
    /// but with Increase Contrast on the Mac at full strength
    /// (`settings.foreground`), as a callout's message is. At 11 to 12.5
    /// points on a 1x screen, a secondary color that passes by its value
    /// (7.2:1 in Vela Night High Contrast) draws anti-aliased strokes too
    /// thin to read as that; Apple's accessibility audit fails it there.
    /// iPhone and iPad draw it sharp enough, and keep it as it is.
    func settingsNoteForeground() -> some View {
        modifier(SettingsNoteForeground())
    }
}

struct SettingsNoteForeground: ViewModifier {
    @Environment(\.theme) private var theme
    @Environment(\.increasesContrast) private var increasesContrast

    func body(content: Content) -> some View {
        content.foregroundStyle(theme[Self.colorKey(increasesContrast: increasesContrast)])
    }

    /// The theme token for the note's text.
    static func colorKey(increasesContrast: Bool, isMac: Bool = Platform.isMac) -> String {
        isMac && increasesContrast ? ThemeKey.settingsForeground : ThemeKey.settingsSecondaryForeground
    }
}

// MARK: - Page

/// A scrolling settings page: large title, optional subtitle, then sections.
///
/// With `pane`, the title gets a "Show in settings editor" link that opens
/// Advanced filtered to that pane's settings (when it has any in
/// settings.json).
struct SettingsPage<Content: View>: View {
    @Environment(\.theme) private var theme
    @Environment(UIState.self) private var uiState: UIState?
    /// With Reduce Motion a section asked for is jumped to, not scrolled to.
    @Environment(\.reducesMotion) private var reduceMotion
    /// Narrower margins on an iPhone's width.
    @CompactWidth private var isCompactWidth
    let title: String
    var subtitle: String?
    var pane: SettingsPane?
    let content: Content
    #if os(iOS)
    /// Where the large title ends, from the page's top: scrolled past it,
    /// the navigation bar shows the title (`SettingsBarTitle`).
    @State private var titleBottom: CGFloat?
    #endif

    init(_ title: String, subtitle: String? = nil, pane: SettingsPane? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.subtitle = subtitle
        self.pane = pane
        self.content = content()
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                sections
                .padding(.horizontal, isCompactWidth ? 16 : 28)
                .padding(.top, 14)
                .padding(.bottom, 32)
                .frame(maxWidth: 720, alignment: .leading)
                .devTag("Settings page content", padding: EdgeInsets(top: 14, leading: 28, bottom: 32, trailing: 28))
                .frame(maxWidth: .infinity)
                #if os(iOS)
                .coordinateSpace(.named(SettingsBarTitle.pageSpace))
                #endif
                // Never wider than the scroll view: a row too wide for the
                // screen runs off the trailing edge by itself, rather than
                // widening the page (`SettingsColumnLayout`). Not
                // `containerRelativeFrame`, which held on to the width it was
                // first laid out at: a pane opened with Settings (the
                // palette's "AI: Manage Providers…") could be laid out at the
                // iPad's full width before the sheet had its own, and stayed
                // that wide, cut off on both sides.
            }
            .scrollIndicators(.automatic)
            #if os(iOS)
            .modifier(DemoSettingsScroll())
            .modifier(SettingsBarTitle(title: title, titleBottom: titleBottom))
            #endif
            .background(theme[ThemeKey.settingsBackground])
            .devTag("Settings page", tokens: [ThemeKey.settingsBackground, ThemeKey.settingsForeground])
            // A section asked for from elsewhere ("Use Your Own Key in
            // Settings" in the GIF picker): scrolled to once it's laid out.
            .onChange(of: uiState?.settingsSectionReveal, initial: true) { _, reveal in
                guard let reveal, let uiState, reveal.pane == pane else { return }
                let animation: Animation? = reduceMotion ? nil : .easeOut(duration: 0.2)
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(80))
                    withAnimation(animation) { proxy.scrollTo(reveal.section, anchor: .top) }
                    if uiState.settingsSectionReveal == reveal { uiState.settingsSectionReveal = nil }
                }
            }
        }
    }
}

#if os(iOS)
/// The page's name in the navigation bar, once the large title has scrolled
/// out from under it, as in Apple's apps: at the top of the page the large
/// title says it, and the bar's own copy right above it said it twice. The
/// bar keeps its title (`navigationTitle`) for UIKit and only draws this
/// one in its place. A pane without a large title, such as Advanced, has no
/// `SettingsPage`, so its bar always shows its name.
private struct SettingsBarTitle: ViewModifier {
    static let pageSpace = "Settings page"

    let title: String
    let titleBottom: CGFloat?

    @Environment(\.reducesMotion) private var reduceMotion
    @State private var isPastTitle = false

    func body(content: Content) -> some View {
        content
            .onScrollGeometryChange(for: Bool.self) { [titleBottom] geometry in
                guard let titleBottom else { return false }
                return geometry.contentOffset.y + geometry.contentInsets.top >= titleBottom
            } action: { _, isPast in
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) { isPastTitle = isPast }
            }
            .toolbar {
                ToolbarItem(placement: .principal) {
                    // Gone, not see-through, at the top: the bar gives
                    // VoiceOver a title that's only transparent, hidden
                    // from it or not. Something has to stand in for it, or
                    // the bar draws its own.
                    ZStack {
                        Color.clear.frame(width: 1, height: 1)
                        if isPastTitle {
                            Text(title)
                                .font(.headline)
                                .lineLimit(1)
                                .accessibilityAddTraits(.isHeader)
                                .transition(.opacity)
                        }
                    }
                }
            }
    }
}

/// Demo mode's `--settings-scroll <points>` on iPhone and iPad, as a Mac
/// snapshot's: the Settings pane `--settings-pane` opens is scrolled down
/// that far once it's laid out, or to its end for 9999 or more (for the
/// website's screenshots, `website/scripts/screenshots-ios.sh`). Nothing
/// without the argument.
private struct DemoSettingsScroll: ViewModifier {
    static let offset: CGFloat? = DemoArguments.settingsScroll(from: ProcessInfo.processInfo.arguments)

    @State private var position = ScrollPosition(edge: .top)

    func body(content: Content) -> some View {
        if let offset = Self.offset {
            content
                .scrollPosition($position)
                .task {
                    try? await Task.sleep(for: .milliseconds(800))
                    if offset >= 9999 { position.scrollTo(edge: .bottom) } else { position.scrollTo(y: offset) }
                }
        } else {
            content
        }
    }
}
#endif

extension SettingsPage {
    /// The title and the sections, one under the other. On iPhone and iPad
    /// as wide as the screen even when a row in them can't be: a `VStack`
    /// takes its widest row's width, and at the largest text sizes one such
    /// row made every row on the page that wide, its text running off the
    /// screen and the page's top blank (`SettingsColumnLayout`).
    @ViewBuilder
    var sections: some View {
        #if os(iOS)
        SettingsColumnLayout(spacing: 26) {
            SettingsPageHeader(title: title, subtitle: subtitle, pane: pane)
                .onPreferenceChange(SettingsTitleBottom.self) { bottom in
                    Task { @MainActor in titleBottom = bottom }
                }
            content
        }
        #else
        VStack(alignment: .leading, spacing: 26) {
            SettingsPageHeader(title: title, subtitle: subtitle, pane: pane)
            content
        }
        #endif
    }
}

#if os(iOS)
/// Where a page's large title ends, in the page (`SettingsBarTitle`).
private struct SettingsTitleBottom: PreferenceKey {
    static let defaultValue: CGFloat? = nil
    static func reduce(value: inout CGFloat?, nextValue: () -> CGFloat?) { value = value ?? nextValue() }
}
#endif

/// Rows one under the other from the leading edge, each offered the width
/// the column is given and laid out in it, as wide as that width however
/// wide a row turns out: a row that can't be as narrow runs off the
/// trailing edge by itself.
nonisolated struct SettingsColumnLayout: Layout {
    var spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let row = ProposedViewSize(width: proposal.width, height: nil)
        let sizes = subviews.map { $0.sizeThatFits(row) }
        let height = sizes.reduce(0) { $0 + $1.height } + spacing * CGFloat(max(0, sizes.count - 1))
        return CGSize(width: proposal.width ?? sizes.map(\.width).max() ?? 0, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let row = ProposedViewSize(width: bounds.width, height: nil)
        var y = bounds.minY
        for subview in subviews {
            let size = subview.sizeThatFits(row)
            subview.place(at: CGPoint(x: bounds.minX, y: y), anchor: .topLeading, proposal: row)
            y += size.height + spacing
        }
    }
}

/// A settings page's large title and subtitle, plus the "Show in Settings
/// Editor" link for panes with settings in settings.json.
///
/// Like a responsive website's header, it fits the room it has: the link
/// sits beside the title on the title's baseline, reading "Show in
/// Settings Editor" where that fits on one line and "Settings Editor"
/// where it doesn't, as on iPhone and in a narrow iPad or Mac window; it
/// never wraps beside the title, where its second line hung below it.
/// Where neither fits, and at the accessibility text sizes, it goes under
/// the title. VoiceOver always reads it as "Show in Settings Editor".
struct SettingsPageHeader: View {
    @Environment(\.theme) private var theme
    @Environment(UIState.self) private var uiState: UIState?
    @LargeText private var isLargeText
    let title: String
    var subtitle: String?
    var pane: SettingsPane?

    /// The link's labels, longest first: the first that fits is shown.
    static let linkTitles = ["Show in Settings Editor", "Settings Editor"]
    static let linkAccessibilityLabel = "Show in Settings Editor"

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            if let link = editorLink {
                if isLargeText {
                    // At the accessibility text sizes on iPhone and iPad the
                    // link goes under the title: side by side they'd be wider
                    // than the screen. The title keeps to a line there,
                    // smaller if it has to, rather than breaking a word
                    // ("Appeara / nce").
                    VStack(alignment: .leading, spacing: 8) {
                        titleText
                        fittingLink(link)
                    }
                } else {
                    ViewThatFits(in: .horizontal) {
                        besideTitle(Self.linkTitles[0], link)
                        besideTitle(Self.linkTitles[1], link)
                        // Neither fits beside the title: under it.
                        VStack(alignment: .leading, spacing: 8) {
                            titleText
                            fittingLink(link)
                        }
                    }
                }
            } else {
                titleText
            }
            if let subtitle {
                Text(subtitle)
                    .font(.ui(size: 12.5))
                    .settingsNoteForeground()
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .devTag(
            "Settings page title",
            tokens: [ThemeKey.settingsForeground, ThemeKey.settingsSecondaryForeground],
            font: .system(size: 22, weight: .bold)
        )
    }

    private var titleText: some View {
        Text(title)
            .font(.ui(size: 22, weight: .bold))
            .foregroundStyle(theme[ThemeKey.settingsForeground])
            .lineLimit(isLargeText ? 1 : nil)
            .minimumScaleFactor(isLargeText ? 0.4 : 1)
            .accessibilityAddTraits(.isHeader)
            #if os(iOS)
            .background {
                GeometryReader { proxy in
                    Color.clear.preference(key: SettingsTitleBottom.self, value: proxy.frame(in: .named(SettingsBarTitle.pageSpace)).maxY)
                }
            }
            #endif
    }

    /// What the link opens, for a pane with settings in settings.json.
    private var editorLink: (() -> Void)? {
        guard let pane, let uiState, !SettingsCategory.categories(forPane: pane.rawValue).isEmpty else { return nil }
        return { uiState.settingsEditor.showInEditor("\(SettingsQuery.panePrefix)\(pane.rawValue)") }
    }

    /// The title and, on its baseline at the far side, the link, both on
    /// one line each: what `ViewThatFits` measures, with room for the
    /// widest pane title (`titleSlot`).
    private func besideTitle(_ label: String, _ action: @escaping () -> Void) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            titleSlot.fixedSize(horizontal: true, vertical: false)
            Spacer(minLength: 8)
            linkButton(label, action).fixedSize()
        }
    }

    /// The titles of the panes with the link.
    private static let linkPaneTitles = SettingsPane.allCases
        .filter { !SettingsCategory.categories(forPane: $0.rawValue).isEmpty }
        .map(\.title)

    /// The title, as `ViewThatFits` measures it: as wide as the widest
    /// title of a pane with the link, so every pane shows the same label at
    /// a given width, and goes under the title at the same width. Hidden
    /// copies of the titles, in the title's font, under it and no taller.
    private var titleSlot: some View {
        VStack(alignment: .leading, spacing: 0) {
            titleText
            ForEach(Self.linkPaneTitles, id: \.self) { other in
                Text(other).font(.ui(size: 22, weight: .bold))
                    .frame(height: 0)
                    .hidden()
                    .accessibilityHidden(true)
            }
        }
    }

    /// The link on a line of its own: the longest label that fits, and the
    /// shortest, wrapped, where none does.
    private func fittingLink(_ action: @escaping () -> Void) -> some View {
        ViewThatFits(in: .horizontal) {
            linkButton(Self.linkTitles[0], action).fixedSize()
            linkButton(Self.linkTitles[1], action).fixedSize()
            linkButton(Self.linkTitles[1], action)
        }
    }

    private func linkButton(_ label: String, _ action: @escaping () -> Void) -> some View {
        // A whole 44-point touch target on iPhone and iPad, at the top of
        // the page where nothing else is near enough to take the touch.
        SettingsLinkButton(label, systemImage: "slider.horizontal.3", touchInset: Platform.fullTouchInset(forTextOfSize: 12), action: action)
            .help("See this pane's settings in Advanced, as they're stored in settings.json")
            .accessibilityLabel(Self.linkAccessibilityLabel)
            .accessibilityHint(pane.map { "Opens Advanced, filtered to the \($0.title) settings." } ?? "")
    }
}

// MARK: - Sections and cards

/// A titled group of rows drawn on a `settings.controlBackground` card, with
/// hairlines between rows.
struct SettingsSection<Content: View, Accessory: View>: View {
    @Environment(\.theme) private var theme
    @LargeText private var isLargeText
    let title: String?
    let footer: String?
    let content: Content
    let accessory: Accessory

    init(
        _ title: String? = nil,
        footer: String? = nil,
        @ViewBuilder content: () -> Content,
        @ViewBuilder accessory: () -> Accessory
    ) {
        self.title = title
        self.footer = footer
        self.content = content()
        self.accessory = accessory()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if title != nil || Accessory.self != EmptyView.self {
                header
                    .padding(.horizontal, 4)
            }
            SettingsCard { content }
            if let footer {
                Text(footer)
                    .font(.ui(size: 11.5))
                    .settingsNoteForeground()
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 4)
            }
        }
        .devTag(
            "Settings section",
            tokens: [ThemeKey.settingsForeground, ThemeKey.settingsSecondaryForeground],
            font: .system(size: 13, weight: .semibold)
        )
    }

    @ViewBuilder
    private var titleText: some View {
        if let title {
            Text(title)
                .font(.ui(size: 13, weight: .semibold))
                .foregroundStyle(theme[ThemeKey.settingsForeground])
                .accessibilityAddTraits(.isHeader)
        }
    }

    /// The title, and the accessory (a link, a picker) at the trailing end
    /// of its line. On iPhone and iPad the accessory goes under the title
    /// where the two don't fit side by side: at the accessibility text
    /// sizes, where the title was squeezed to a letter a line, and on a
    /// narrow iPhone, where Appearance's theme filter ran off the screen
    /// (`SettingsSectionHeaderLayout`).
    @ViewBuilder
    private var header: some View {
        #if os(iOS)
        SettingsSectionHeaderLayout(hasTitle: title != nil, stacks: isLargeText) {
            titleText
            accessory
        }
        #else
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            titleText
            Spacer(minLength: 8)
            accessory
        }
        #endif
    }
}

/// A settings section's title and its accessory. Side by side, the
/// accessory at its own width at the line's trailing end, their first lines
/// of text on one baseline, where both fit at the widths they'd like;
/// otherwise the accessory under the title, offered the whole width, as a
/// segmented picker then fills it. With no title, the accessory alone at
/// the trailing end (or, stacked, the leading one).
nonisolated struct SettingsSectionHeaderLayout: Layout {
    /// Whether the first subview is the title. A section can have an
    /// accessory and no title, so one subview alone could be either.
    var hasTitle: Bool
    /// One under the other whatever the width (the accessibility text
    /// sizes, where the title grows past the room a picker leaves it).
    var stacks = false
    /// The least room between the title and the accessory beside it: the
    /// spacing either side of a `Spacer(minLength: 8)` in an `HStack` with
    /// a spacing of 8, as the header was.
    var gap: CGFloat = 24
    /// Between the title and the accessory under it.
    var lineSpacing: CGFloat = 6

    enum Arrangement: Equatable {
        case beside
        case stacked
    }

    /// Whether the title and the accessory go side by side in `width`,
    /// from the widths they'd like: a pure function, for the tests.
    static func arrangement(titleWidth: CGFloat, accessoryWidth: CGFloat, in width: CGFloat?, gap: CGFloat, stacks: Bool) -> Arrangement {
        if stacks { return .stacked }
        guard let width, width.isFinite else { return .beside }
        return titleWidth + gap + accessoryWidth <= width ? .beside : .stacked
    }

    private struct Placement {
        var size: CGSize
        var frames: [CGRect]
        var proposals: [ProposedViewSize]
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        placement(proposal: proposal, subviews: subviews).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let placed = placement(proposal: ProposedViewSize(width: bounds.width, height: bounds.height), subviews: subviews)
        for (index, subview) in subviews.enumerated() where index < placed.frames.count {
            let frame = placed.frames[index]
            subview.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY), anchor: .topLeading, proposal: placed.proposals[index])
        }
    }

    private func placement(proposal: ProposedViewSize, subviews: Subviews) -> Placement {
        let width = proposal.width.flatMap { $0.isFinite ? $0 : nil }
        let line = ProposedViewSize(width: width, height: nil)
        switch subviews.count {
        case 0:
            return Placement(size: CGSize(width: width ?? 0, height: 0), frames: [], proposals: [])
        case 1:
            let only = subviews[0]
            let isAccessory = !hasTitle
            // An accessory alone keeps its own width, at the trailing end
            // unless stacked; a title alone has the line.
            let ask = isAccessory ? ProposedViewSize(width: min(only.sizeThatFits(.unspecified).width, width ?? .infinity), height: nil) : line
            let size = only.sizeThatFits(ask)
            let lineWidth = width ?? size.width
            let x = isAccessory && !stacks ? max(0, lineWidth - size.width) : 0
            return Placement(size: CGSize(width: lineWidth, height: size.height), frames: [CGRect(origin: CGPoint(x: x, y: 0), size: size)], proposals: [ask])
        default:
            let title = subviews[0], accessory = subviews[1]
            let titleIdeal = title.sizeThatFits(.unspecified)
            let accessoryIdeal = accessory.sizeThatFits(.unspecified)
            switch Self.arrangement(titleWidth: titleIdeal.width, accessoryWidth: accessoryIdeal.width, in: width, gap: gap, stacks: stacks) {
            case .beside:
                let titleAsk = ProposedViewSize(width: titleIdeal.width, height: nil)
                let accessoryAsk = ProposedViewSize(width: accessoryIdeal.width, height: nil)
                let titleDimensions = title.dimensions(in: titleAsk)
                let accessoryDimensions = accessory.dimensions(in: accessoryAsk)
                let lineWidth = width ?? (titleDimensions.width + gap + accessoryDimensions.width)
                // On one baseline, as `HStack(alignment: .firstTextBaseline)`.
                let titleBaseline = titleDimensions[VerticalAlignment.firstTextBaseline]
                let accessoryBaseline = accessoryDimensions[VerticalAlignment.firstTextBaseline]
                let baseline = max(titleBaseline, accessoryBaseline)
                let titleFrame = CGRect(x: 0, y: baseline - titleBaseline, width: titleDimensions.width, height: titleDimensions.height)
                let accessoryFrame = CGRect(
                    x: max(titleFrame.maxX + gap, lineWidth - accessoryDimensions.width), y: baseline - accessoryBaseline,
                    width: accessoryDimensions.width, height: accessoryDimensions.height
                )
                return Placement(
                    size: CGSize(width: lineWidth, height: max(titleFrame.maxY, accessoryFrame.maxY)),
                    frames: [titleFrame, accessoryFrame],
                    proposals: [titleAsk, accessoryAsk]
                )
            case .stacked:
                let titleSize = title.sizeThatFits(line)
                let accessorySize = accessory.sizeThatFits(line)
                let accessoryFrame = CGRect(origin: CGPoint(x: 0, y: titleSize.height + lineSpacing), size: accessorySize)
                return Placement(
                    size: CGSize(width: width ?? max(titleSize.width, accessorySize.width), height: accessoryFrame.maxY),
                    frames: [CGRect(origin: .zero, size: titleSize), accessoryFrame],
                    proposals: [line, line]
                )
            }
        }
    }
}

extension SettingsSection where Accessory == EmptyView {
    init(_ title: String? = nil, footer: String? = nil, @ViewBuilder content: () -> Content) {
        self.init(title, footer: footer, content: content, accessory: { EmptyView() })
    }
}

/// A rounded card that separates its direct children with hairlines.
struct SettingsCard<Content: View>: View {
    @Environment(\.theme) private var theme
    let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Group(subviews: content) { subviews in
                ForEach(subviews) { subview in
                    if subview.id != subviews.first?.id {
                        SettingsHairline().padding(.leading, 14)
                    }
                    subview
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(theme[ThemeKey.settingsControlBackground])
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(theme[ThemeKey.settingsBorder])
        )
        .devTag("Settings card", tokens: [ThemeKey.settingsControlBackground, ThemeKey.settingsBorder])
    }
}

/// A 1-pt `settings.border` line.
struct SettingsHairline: View {
    @Environment(\.theme) private var theme
    var vertical = false

    var body: some View {
        Rectangle()
            .fill(theme[ThemeKey.settingsBorder])
            .frame(width: vertical ? 1 : nil, height: vertical ? nil : 1)
            .accessibilityHidden(true)
    }
}

// MARK: - Rows

extension View {
    /// A row's selection or hover color inside a `SettingsCard`: a rounded
    /// shape inset 4 points on every side, so it sits inside the card's
    /// rounded corners (10 points, and 6 here) rather than squaring them
    /// off on the first and last rows. `nil` draws nothing.
    func settingsRowHighlight(_ color: Color?) -> some View {
        background {
            if let color {
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(color)
                    .padding(4)
            }
        }
    }
}

/// Choice cards side by side, or one under another on an iPhone's width,
/// where three side by side would break their titles mid-word.
struct SettingsCardRow<Content: View>: View {
    @CompactWidth private var isCompactWidth
    var spacing: CGFloat = 12
    @ViewBuilder let content: Content

    var body: some View {
        let layout = isCompactWidth
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
            : AnyLayout(HStackLayout(alignment: .top, spacing: spacing))
        layout { content }
    }
}

/// Title and optional explanation on the left, a control on the right.
///
/// On an iPhone's width the control goes under the texts, where it has the
/// row's whole width, unless `staysBeside` (a switch, which is small).
struct SettingsRow<Control: View>: View {
    @Environment(\.theme) private var theme
    @CompactWidth private var isCompactWidth
    let title: String
    var detail: String?
    /// Hide the row's texts from VoiceOver because the control carries the
    /// same label (and the detail as its hint).
    var labelsControl = false
    /// Keep the control beside the texts even on an iPhone's width.
    var staysBeside = false
    let control: Control

    init(_ title: String, detail: String? = nil, labelsControl: Bool = false, staysBeside: Bool = false, @ViewBuilder control: () -> Control) {
        self.title = title
        self.detail = detail
        self.labelsControl = labelsControl
        self.staysBeside = staysBeside
        self.control = control()
    }

    var body: some View {
        let layout = isCompactWidth && !staysBeside
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 16))
        layout {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.ui(size: 13))
                    .foregroundStyle(theme[ThemeKey.settingsForeground])
                if let detail {
                    Text(detail)
                        .font(.ui(size: 11.5))
                        .settingsNoteForeground()
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityHidden(true, isEnabled: labelsControl)
            control
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .frame(minHeight: 40)
        .devTag(
            "Settings row",
            tokens: [ThemeKey.settingsForeground, detail == nil ? nil : ThemeKey.settingsSecondaryForeground].compactMap { $0 },
            font: .system(size: 13),
            padding: EdgeInsets(top: 9, leading: 14, bottom: 9, trailing: 14)
        )
    }
}

/// A switch bound to a setting.
struct SettingsToggle: View {
    let title: String
    var detail: String?
    @Binding var isOn: Bool

    init(_ title: String, detail: String? = nil, isOn: Binding<Bool>) {
        self.title = title
        self.detail = detail
        _isOn = isOn
    }

    var body: some View {
        SettingsRow(title, detail: detail, labelsControl: true, staysBeside: true) {
            Toggle(title, isOn: $isOn)
                .toggleStyle(.switch)
                .labelsHidden()
                .controlSize(.small)
                .accessibilityHint(detail ?? "")
        }
    }
}

/// A slider with a live value readout. Values snap to `step` without the
/// tick marks a stepped `Slider` draws on macOS.
struct SettingsSliderRow: View {
    @Environment(\.theme) private var theme
    @CompactWidth private var isCompactWidth
    let title: String
    var detail: String?
    @Binding var value: Double
    let range: ClosedRange<Double>
    var step: Double = 1
    var minimumLabel: String?
    var maximumLabel: String?
    var width: CGFloat = 170
    var format: (Double) -> String = { "\(Int($0.rounded())) pt" }

    var body: some View {
        SettingsRow(title, detail: detail, labelsControl: true) {
            HStack(spacing: 8) {
                if let minimumLabel { sideLabel(minimumLabel) }
                Slider(value: snapped, in: range) { Text(title) }
                    .labelsHidden()
                    .controlSize(.small)
                    // Under the title on an iPhone: as wide as the row.
                    .frame(width: isCompactWidth ? nil : width)
                    .frame(maxWidth: isCompactWidth ? .infinity : nil)
                    .accessibilityValue(format(value))
                    .accessibilityHint(detail ?? "")
                if let maximumLabel { sideLabel(maximumLabel) }
                Text(format(value))
                    .font(.ui(size: 12).monospacedDigit())
                    .foregroundStyle(theme[ThemeKey.settingsSecondaryForeground])
                    .frame(minWidth: 50, alignment: .trailing)
                    .accessibilityHidden(true)
            }
        }
    }

    private var snapped: Binding<Double> {
        Binding(
            get: { min(range.upperBound, max(range.lowerBound, value)) },
            set: { newValue in
                let rounded = step > 0 ? (newValue / step).rounded() * step : newValue
                let clamped = min(range.upperBound, max(range.lowerBound, rounded))
                if abs(clamped - value) > 0.0001 { value = clamped }
            }
        )
    }

    private func sideLabel(_ text: String) -> some View {
        Text(text)
            .font(.ui(size: 11))
            .foregroundStyle(theme[ThemeKey.settingsSecondaryForeground])
            .fixedSize()
            .accessibilityHidden(true)
    }
}

/// A segmented picker whose segments are each as wide as their words, not
/// all as wide as the widest, on iPhone and iPad: there UIKit's own control
/// with `apportionsSegmentWidthsByContent`, which SwiftUI's segmented
/// picker doesn't offer, so it looks and reads as that picker does (each
/// segment a button to VoiceOver, saying which is selected, and in reach of
/// the keyboard). Where one short choice sits beside a long one (All, Dark,
/// Light and High Contrast), equal segments are wider than a 375-point
/// iPhone, or cut the long one short. It takes its own width beside a
/// section's title and fills the width it's offered under it. On the Mac,
/// SwiftUI's segmented picker at its own width.
struct WordWidthSegmentedPicker<Value: Hashable>: View {
    let label: String
    /// What VoiceOver says after a segment's name, as a row's detail.
    var hint: String?
    let options: [(value: Value, label: String)]
    @Binding var selection: Value

    init(_ label: String, hint: String? = nil, selection: Binding<Value>, options: [(value: Value, label: String)]) {
        self.label = label
        self.hint = hint
        self._selection = selection
        self.options = options
    }

    var body: some View {
        #if os(iOS)
        WordWidthSegmentedControl(label: label, hint: hint, options: options, selection: $selection)
        #else
        Picker(label, selection: $selection) {
            ForEach(options, id: \.value) { option in
                Text(option.label).tag(option.value)
            }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .fixedSize()
        .accessibilityLabel(label)
        #endif
    }
}

#if os(iOS)
private struct WordWidthSegmentedControl<Value: Hashable>: UIViewRepresentable {
    let label: String
    let hint: String?
    let options: [(value: Value, label: String)]
    @Binding var selection: Value

    final class Coordinator: NSObject {
        var control: WordWidthSegmentedControl

        init(_ control: WordWidthSegmentedControl) {
            self.control = control
        }

        @objc func changed(_ sender: UISegmentedControl) {
            let index = sender.selectedSegmentIndex
            guard control.options.indices.contains(index) else { return }
            control.selection = control.options[index].value
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> UISegmentedControl {
        let control = UISegmentedControl(items: options.map(\.label))
        control.apportionsSegmentWidthsByContent = true
        control.accessibilityLabel = label
        control.addTarget(context.coordinator, action: #selector(Coordinator.changed(_:)), for: .valueChanged)
        return control
    }

    func updateUIView(_ control: UISegmentedControl, context: Context) {
        context.coordinator.control = self
        control.accessibilityHint = hint
        // `.disabled` (a row's `themedDisabled`) reaches UIKit only this way.
        control.isEnabled = context.environment.isEnabled
        let index = options.firstIndex { $0.value == selection } ?? UISegmentedControl.noSegment
        if control.selectedSegmentIndex != index { control.selectedSegmentIndex = index }
    }

    /// Its own width unless it's offered a width (under a section's title),
    /// which it fills; its own height.
    func sizeThatFits(_ proposal: ProposedViewSize, uiView control: UISegmentedControl, context: Context) -> CGSize? {
        let ideal = control.intrinsicContentSize
        guard let width = proposal.width, width.isFinite else { return ideal }
        return CGSize(width: width, height: ideal.height)
    }
}
#endif

/// A segmented picker row.
struct SettingsSegmentedRow<Value: Hashable>: View {
    @CompactWidth private var isCompactWidth
    let title: String
    var detail: String?
    @Binding var selection: Value
    let options: [(value: Value, label: String)]

    var body: some View {
        SettingsRow(title, detail: detail, labelsControl: true) {
            #if os(iOS)
            // Segments all as wide as the widest where that fits, and
            // otherwise each as wide as its words: under the title on a
            // 375-point iPhone, a third of the row cut "Accent when typing"
            // to "Accent when t…", where None and Subtle had room to spare.
            ViewThatFits(in: .horizontal) {
                picker
                WordWidthSegmentedPicker(title, hint: detail, selection: $selection, options: options)
            }
            // Under the title on an iPhone: as wide as the row.
            .fixedSize(horizontal: !isCompactWidth, vertical: true)
            #else
            picker
                .fixedSize(horizontal: !isCompactWidth, vertical: true)
            #endif
        }
    }

    private var picker: some View {
        Picker(title, selection: $selection) {
            ForEach(options, id: \.value) { option in
                Text(option.label).tag(option.value)
            }
        }
        .labelsHidden()
        .pickerStyle(.segmented)
        #if os(iOS)
        // The row's title, which is hidden from VoiceOver as it labels the
        // control: hidden labels left iOS's segments without it. The Mac's
        // segmented control has the Picker's title already, and a label
        // here would take it off the control itself.
        .accessibilityLabel(title)
        #endif
        .accessibilityHint(detail ?? "")
    }
}

/// A pop-up menu picker row.
struct SettingsMenuRow<Value: Hashable>: View {
    let title: String
    var detail: String?
    @Binding var selection: Value
    let options: [(value: Value, label: String)]

    var body: some View {
        SettingsRow(title, detail: detail, labelsControl: true) {
            Picker(title, selection: $selection) {
                ForEach(options, id: \.value) { option in
                    Text(option.label).tag(option.value)
                }
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .fixedSize()
            .accessibilityHint(detail ?? "")
        }
    }
}

// MARK: - Text fields

/// A plain text field drawn with theme tokens, with an accent focus ring.
struct ThemedTextField: View {
    /// What the field holds, for the on-screen keyboard on iPhone and iPad.
    enum Keyboard {
        case text
        /// Digits only: the number pad, with Done above it to put it away.
        case number
    }

    @Environment(\.theme) private var theme
    /// With Increase Contrast the placeholder is dimmed less.
    @Environment(\.increasesContrast) private var increasesContrast
    let placeholder: String
    @Binding var text: String
    var isSecure = false
    var monospaced = false
    var keyboard = Keyboard.text
    /// Kept as typed unless it's `.prose`: most of Vela's fields hold
    /// nicks, servers, words to match or commands.
    var typing = TextTyping.verbatim
    var accessibilityName: String?
    var onSubmit: () -> Void = {}

    @FocusState private var isFocused: Bool

    init(
        _ placeholder: String,
        text: Binding<String>,
        isSecure: Bool = false,
        monospaced: Bool = false,
        keyboard: Keyboard = .text,
        typing: TextTyping = .verbatim,
        accessibilityName: String? = nil,
        onSubmit: @escaping () -> Void = {}
    ) {
        self.placeholder = placeholder
        _text = text
        self.isSecure = isSecure
        self.monospaced = monospaced
        self.keyboard = keyboard
        self.typing = typing
        self.accessibilityName = accessibilityName
        self.onSubmit = onSubmit
    }

    var body: some View {
        Group {
            if isSecure {
                SecureField(accessibilityName ?? placeholder, text: $text, prompt: prompt)
            } else {
                TextField(accessibilityName ?? placeholder, text: $text, prompt: prompt)
            }
        }
        // On the Mac a plain field with a prompt doesn't give VoiceOver its
        // title, so an empty one had no name at all.
        .accessibilityLabel(accessibilityName ?? placeholder)
        .textFieldStyle(.plain)
        .font(monospaced ? .ui(size: 12.5, design: .monospaced) : .ui(size: 13))
        .foregroundStyle(theme[ThemeKey.settingsForeground])
        .typing(typing)
        .focused($isFocused)
        .onSubmit(onSubmit)
        #if os(iOS)
        .keyboardType(keyboard == .number ? .numberPad : .default)
        .toolbar {
            // The number pad has no Return key.
            if keyboard == .number, isFocused {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { isFocused = false }
                }
            }
        }
        #endif
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(theme[ThemeKey.settingsBackground])
        )
        .overlay(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .strokeBorder(
                    isFocused ? theme[ThemeKey.focusBorder] : theme[ThemeKey.settingsBorder],
                    lineWidth: isFocused ? 1.5 : 1
                )
        )
        .devTag(
            "Text field",
            tokens: [
                ThemeKey.settingsBackground, ThemeKey.settingsForeground, ThemeKey.settingsSecondaryForeground,
                isFocused ? ThemeKey.focusBorder : ThemeKey.settingsBorder,
            ],
            font: monospaced ? .system(size: 12.5, design: .monospaced) : .system(size: 13),
            padding: EdgeInsets(top: 5, leading: 8, bottom: 5, trailing: 8)
        )
    }

    private var prompt: Text {
        Text(placeholder).foregroundStyle(theme[ThemeKey.settingsSecondaryForeground].dimmed(0.75, increasesContrast: increasesContrast))
    }
}

/// A multi-line plain text editor drawn with theme tokens.
///
/// With `checksText: false`, macOS leaves the text alone: no spelling
/// underlines, autocorrect, text replacements, smart quotes or dashes, or
/// Writing Tools. Use it for text that holds IRC commands or JSON.
struct ThemedTextEditor: View {
    @Environment(\.theme) private var theme
    /// With Increase Contrast the placeholder is dimmed less.
    @Environment(\.increasesContrast) private var increasesContrast
    @Binding var text: String
    var placeholder: String
    var accessibilityName: String
    var minHeight: CGFloat = 70
    var checksText = true

    @FocusState private var isFocused: Bool
    /// Focus of the unchecked editor, which SwiftUI's focus doesn't see.
    @State private var plainEditorFocused = false

    init(
        text: Binding<String>,
        placeholder: String,
        accessibilityName: String,
        minHeight: CGFloat = 70,
        checksText: Bool = true
    ) {
        _text = text
        self.placeholder = placeholder
        self.accessibilityName = accessibilityName
        self.minHeight = minHeight
        self.checksText = checksText
    }

    var body: some View {
        let focused = checksText ? isFocused : plainEditorFocused
        ZStack(alignment: .topLeading) {
            if text.isEmpty {
                Text(placeholder)
                    .font(.ui(size: 12.5, design: .monospaced))
                    .foregroundStyle(theme[ThemeKey.settingsSecondaryForeground].dimmed(0.75, increasesContrast: increasesContrast))
                    .padding(.horizontal, 9)
                    .padding(.vertical, 7)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            if checksText {
                TextEditor(text: $text)
                    .font(.ui(size: 12.5, design: .monospaced))
                    .foregroundStyle(theme[ThemeKey.settingsForeground])
                    .scrollContentBackground(.hidden)
                    .focused($isFocused)
                    .padding(.horizontal, 4)
                    .padding(.vertical, 6)
                    .accessibilityLabel(accessibilityName)
            } else {
                UncheckedTextView(
                    text: $text,
                    isFocused: $plainEditorFocused,
                    font: .monospacedSystemFont(ofSize: 12.5, weight: .regular),
                    textColor: theme.color(ThemeKey.settingsForeground).platformColor,
                    accessibilityName: accessibilityName
                )
                .padding(.horizontal, 4)
                .padding(.vertical, 6)
            }
        }
        .frame(minHeight: minHeight)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(theme[ThemeKey.settingsBackground])
        )
        .overlay(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .strokeBorder(
                    focused ? theme[ThemeKey.focusBorder] : theme[ThemeKey.settingsBorder],
                    lineWidth: focused ? 1.5 : 1
                )
        )
    }
}

#if os(macOS)
/// A plain `NSTextView` with every kind of macOS text checking off, for
/// ``ThemedTextEditor``'s `checksText: false`.
private struct UncheckedTextView: NSViewRepresentable {
    @Binding var text: String
    @Binding var isFocused: Bool
    let font: NSFont
    let textColor: NSColor
    let accessibilityName: String

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.scrollerStyle = .overlay

        let textView = FocusReportingTextView(usingTextLayoutManager: false)
        textView.frame = NSRect(origin: .zero, size: scrollView.contentSize)
        textView.minSize = .zero
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.textContainer?.widthTracksTextView = true
        textView.textContainerInset = NSSize(width: 0, height: 1)
        textView.drawsBackground = false
        textView.isRichText = false
        textView.importsGraphics = false
        textView.allowsUndo = true
        textView.usesFindBar = false
        textView.usesFontPanel = false
        textView.isContinuousSpellCheckingEnabled = false
        textView.isGrammarCheckingEnabled = false
        textView.isAutomaticSpellingCorrectionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticLinkDetectionEnabled = false
        textView.isAutomaticDataDetectionEnabled = false
        textView.isAutomaticTextCompletionEnabled = false
        textView.smartInsertDeleteEnabled = false
        textView.writingToolsBehavior = .none
        textView.inlinePredictionType = .no
        textView.focusRingType = .none
        textView.delegate = context.coordinator
        textView.onFocusChange = { [weak coordinator = context.coordinator] focused in
            coordinator?.focusChanged(focused)
        }
        scrollView.documentView = textView
        context.coordinator.textView = textView
        apply(to: textView)
        textView.string = text
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        context.coordinator.parent = self
        guard let textView = context.coordinator.textView else { return }
        apply(to: textView)
        if textView.string != text, !textView.hasMarkedText() {
            textView.string = text
        }
    }

    private func apply(to textView: NSTextView) {
        if textView.font != font { textView.font = font }
        if textView.textColor != textColor {
            textView.textColor = textColor
            textView.insertionPointColor = textColor
        }
        textView.typingAttributes = [.font: font, .foregroundColor: textColor]
        textView.setAccessibilityLabel(accessibilityName)
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: UncheckedTextView
        weak var textView: NSTextView?

        init(parent: UncheckedTextView) {
            self.parent = parent
        }

        func textDidChange(_ notification: Notification) {
            guard let textView else { return }
            if parent.text != textView.string { parent.text = textView.string }
        }

        func focusChanged(_ focused: Bool) {
            let binding = parent.$isFocused
            // Focus can move during a SwiftUI update.
            Task { @MainActor in
                if binding.wrappedValue != focused { binding.wrappedValue = focused }
            }
        }
    }

    final class FocusReportingTextView: NSTextView {
        var onFocusChange: ((Bool) -> Void)?

        override func becomeFirstResponder() -> Bool {
            let accepted = super.becomeFirstResponder()
            if accepted { onFocusChange?(true) }
            return accepted
        }

        override func resignFirstResponder() -> Bool {
            let accepted = super.resignFirstResponder()
            if accepted { onFocusChange?(false) }
            return accepted
        }
    }
}

#else
/// A plain editor with autocorrect, capitalization and smart punctuation
/// off, for ``ThemedTextEditor``'s `checksText: false`.
private struct UncheckedTextView: View {
    @Binding var text: String
    @Binding var isFocused: Bool
    let font: PlatformFont
    let textColor: PlatformColor
    let accessibilityName: String

    var body: some View {
        TextEditor(text: $text)
            .font(Font(font))
            .foregroundStyle(Color(platformColor: textColor))
            .typing(.verbatim)
            .scrollContentBackground(.hidden)
            .accessibilityLabel(accessibilityName)
    }
}
#endif

// MARK: - List editor

/// An editable list of short strings (domains, highlight words, ignore
/// masks): rows with remove buttons, plus an add field and +/− buttons.
struct StringListEditor: View {
    @Environment(\.theme) private var theme
    @Binding var items: [String]
    let placeholder: String
    /// What the list holds, for VoiceOver ("blocked domain").
    let itemName: String
    var emptyMessage = "Nothing here yet."
    var monospaced = true
    /// Cleans up typed text; return nil to reject it.
    var normalize: (String) -> String? = StringListEditor.trimmed

    @State private var newItem = ""
    @State private var selectedIndex: Int?
    @State private var hoveredIndex: Int?
    /// The row the keyboard is on, with keyboard navigation turned on.
    @FocusState private var focusedIndex: Int?

    init(
        items: Binding<[String]>,
        placeholder: String,
        itemName: String,
        emptyMessage: String = "Nothing here yet.",
        monospaced: Bool = true,
        normalize: @escaping (String) -> String? = StringListEditor.trimmed
    ) {
        _items = items
        self.placeholder = placeholder
        self.itemName = itemName
        self.emptyMessage = emptyMessage
        self.monospaced = monospaced
        self.normalize = normalize
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if items.isEmpty {
                Text(emptyMessage)
                    .font(.ui(size: 12))
                    .foregroundStyle(theme[ThemeKey.settingsSecondaryForeground])
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
            } else {
                ForEach(items.indices, id: \.self) { index in
                    row(index)
                }
            }
            SettingsHairline()
            HStack(spacing: 6) {
                ThemedTextField(placeholder, text: $newItem, monospaced: monospaced, accessibilityName: "New \(itemName)", onSubmit: add)
                Button(action: add) {
                    Image(systemName: "plus")
                        .frame(width: 14, height: 14)
                }
                .buttonStyle(ThemedButtonStyle())
                .themedDisabled(normalize(newItem) == nil)
                .help("Add \(itemName)")
                .accessibilityLabel("Add \(itemName)")
                Button(action: removeSelected) {
                    Image(systemName: "minus")
                        .frame(width: 14, height: 14)
                }
                .buttonStyle(ThemedButtonStyle())
                .themedDisabled(selectedIndex == nil)
                .help("Remove selected \(itemName)")
                .accessibilityLabel("Remove selected \(itemName)")
            }
            .padding(10)
        }
    }

    private func row(_ index: Int) -> some View {
        let item = items[index]
        let isSelected = selectedIndex == index
        return HStack(spacing: 8) {
            Text(item)
                .font(monospaced ? .ui(size: 12, design: .monospaced) : .ui(size: 13))
                .foregroundStyle(theme[ThemeKey.settingsForeground])
                .lineLimit(1, largeText: 3)
                .truncationMode(.middle)
            Spacer(minLength: 8)
            Button {
                remove(at: index)
            } label: {
                Image(systemName: "minus.circle.fill")
                    .font(.ui(size: 13))
                    .foregroundStyle(theme[ThemeKey.settingsSecondaryForeground])
            }
            .buttonStyle(.plain)
            .opacity(hoveredIndex == index || isSelected || focusedIndex == index ? 1 : 0)
            .help("Remove \(item)")
            .accessibilityLabel("Remove \(item)")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
        .settingsRowHighlight(isSelected ? theme[ThemeKey.accent].opacity(0.16) : nil)
        .contentShape(Rectangle())
        .onTapGesture { selectedIndex = isSelected ? nil : index }
        .onHover { hoveredIndex = $0 ? index : (hoveredIndex == index ? nil : hoveredIndex) }
        // Without a pointer: with keyboard navigation on, Tab reaches each
        // row; Space selects it (for −) and Delete removes it, the
        // keyboard staying on the row that takes its place.
        .focusable(interactions: .activate)
        .focused($focusedIndex, equals: index)
        .onKeyPress(.space) {
            selectedIndex = isSelected ? nil : index
            return .handled
        }
        .onKeyPress(keys: [.delete, .deleteForward]) { _ in
            remove(at: index)
            focusedIndex = items.isEmpty ? nil : min(index, items.count - 1)
            return .handled
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(item)
        .accessibilityAddTraits(isSelected ? [.isSelected, .isButton] : .isButton)
        .accessibilityAction(named: "Remove") { remove(at: index) }
    }

    private func add() {
        guard let value = normalize(newItem) else { return }
        let added = Self.adding(value, to: items)
        if added != items { items = added }
        newItem = ""
    }

    private func remove(at index: Int) {
        guard items.indices.contains(index) else { return }
        items.remove(at: index)
        selectedIndex = nil
    }

    private func removeSelected() {
        guard let index = selectedIndex else { return }
        remove(at: index)
    }

    /// `items` with `value` added at the end, or, where it's there already
    /// in other capitals, written as typed this time: adding "r3v" turns an
    /// "R3v" the keyboard capitalized (#106) into "r3v".
    nonisolated static func adding(_ value: String, to items: [String]) -> [String] {
        var items = items
        if let index = items.firstIndex(where: { $0.caseInsensitiveCompare(value) == .orderedSame }) {
            items[index] = value
        } else {
            items.append(value)
        }
        return items
    }

    nonisolated static func trimmed(_ text: String) -> String? {
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? nil : value
    }

    /// `https://www.Example.com/path` → `www.example.com`; `*.example.com` → `example.com`.
    nonisolated static func domain(_ text: String) -> String? {
        var value = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if let range = value.range(of: "://") { value = String(value[range.upperBound...]) }
        if let slash = value.firstIndex(where: { $0 == "/" || $0 == "?" || $0 == "#" }) { value = String(value[..<slash]) }
        if let at = value.lastIndex(of: "@") { value = String(value[value.index(after: at)...]) }
        if let colon = value.lastIndex(of: ":") { value = String(value[..<colon]) }
        while value.hasPrefix("*.") || value.hasPrefix(".") { value.removeFirst(value.hasPrefix("*.") ? 2 : 1) }
        while value.hasSuffix(".") { value.removeLast() }
        guard !value.isEmpty, value.contains("."), !value.contains(where: \.isWhitespace) else { return nil }
        return value
    }
}

// MARK: - Choice cards

/// A selectable card with an illustration, used for layout choices.
struct SettingsChoiceCard<Preview: View>: View {
    @Environment(\.theme) private var theme
    let title: String
    var subtitle: String?
    let isSelected: Bool
    let action: () -> Void
    let preview: Preview
    /// The picture's width beside the text, for a tall, narrow picture (an
    /// iPhone's); nil puts it above the text.
    var sideways: CGFloat?

    @State private var isHovered = false

    init(
        _ title: String,
        subtitle: String? = nil,
        isSelected: Bool,
        sideways: CGFloat? = nil,
        action: @escaping () -> Void,
        @ViewBuilder preview: () -> Preview
    ) {
        self.title = title
        self.subtitle = subtitle
        self.isSelected = isSelected
        self.sideways = sideways
        self.action = action
        self.preview = preview()
    }

    /// The title, the selection mark and the subtitle.
    private var text: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                // Wraps rather than cut off where four cards share a row
                // (Settings → Messages' layouts).
                Text(title)
                    .font(.ui(size: 13, weight: .semibold))
                    .foregroundStyle(theme[ThemeKey.settingsForeground])
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 4)
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.ui(size: 14))
                    .foregroundStyle(isSelected ? theme[ThemeKey.accent] : theme[ThemeKey.settingsBorder])
            }
            if let subtitle {
                Text(subtitle)
                    .font(.ui(size: 11.5))
                    .foregroundStyle(theme[ThemeKey.settingsSecondaryForeground])
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    var body: some View {
        Button(action: action) {
            Group {
                if let sideways {
                    HStack(alignment: .top, spacing: 12) {
                        preview
                            .frame(width: sideways)
                        text
                    }
                } else {
                    VStack(alignment: .leading, spacing: 8) {
                        preview
                            .frame(maxWidth: .infinity)
                        text
                    }
                }
            }
            .padding(10)
            .frame(maxHeight: .infinity, alignment: .top)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(theme[ThemeKey.settingsControlBackground])
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(
                        isSelected ? theme[ThemeKey.accent] : theme[ThemeKey.settingsBorder].opacity(isHovered ? 1 : 0.9),
                        lineWidth: isSelected ? 2 : 1
                    )
            )
            .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityHint(subtitle ?? "")
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        // `.ignore` makes a new element in place of the button's own, and on
        // the Mac that one has no press action: VoiceOver's VO-Space and
        // Voice Control couldn't choose the card. Give it back.
        .accessibilityAction { action() }
    }
}

// MARK: - Callouts

/// An inline message: info, success, warning or error.
struct SettingsCallout<Actions: View>: View {
    @Environment(\.theme) private var theme
    /// With Increase Contrast the message is as bright as the title: the
    /// tinted wash behind it brings secondary text under the high-contrast
    /// themes' 4.5:1.
    @Environment(\.increasesContrast) private var increasesContrast

    enum Kind {
        case info, success, warning, error

        var systemImage: String {
            switch self {
            case .info: "info.circle.fill"
            case .success: "checkmark.circle.fill"
            case .warning: "exclamationmark.triangle.fill"
            case .error: "xmark.octagon.fill"
            }
        }

        var colorKey: String {
            switch self {
            case .info: ThemeKey.accent
            case .success: ThemeKey.statusSuccess
            case .warning: ThemeKey.statusWarning
            case .error: ThemeKey.statusError
            }
        }
    }

    let kind: Kind
    let title: String
    var message: String?
    let actions: Actions

    init(_ kind: Kind, _ title: String, message: String? = nil, @ViewBuilder actions: () -> Actions) {
        self.kind = kind
        self.title = title
        self.message = message
        self.actions = actions()
    }

    var body: some View {
        let tint = theme[kind.colorKey]
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: kind.systemImage)
                .font(.ui(size: 14))
                .foregroundStyle(tint)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.ui(size: 12.5, weight: .semibold))
                    .foregroundStyle(theme[ThemeKey.settingsForeground])
                    .fixedSize(horizontal: false, vertical: true)
                if let message {
                    Text(message)
                        .font(.ui(size: 11.5))
                        .foregroundStyle(theme[increasesContrast ? ThemeKey.settingsForeground : ThemeKey.settingsSecondaryForeground])
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                }
                if Actions.self != EmptyView.self {
                    HStack(spacing: 8) { actions }
                        .padding(.top, 4)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(tint.opacity(0.12)))
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(tint.opacity(0.35)))
        .accessibilityElement(children: .contain)
    }
}

extension SettingsCallout where Actions == EmptyView {
    init(_ kind: Kind, _ title: String, message: String? = nil) {
        self.init(kind, title, message: message, actions: { EmptyView() })
    }
}

// MARK: - Small pieces

/// A small capsule label, e.g. "Active" or "Built-in".
struct SettingsPill: View {
    @Environment(\.theme) private var theme
    let text: String
    /// Solid accent fill.
    var prominent = false
    /// A light accent tint with accent text.
    var tinted = false

    var body: some View {
        Text(text)
            .font(.ui(size: 10.5, weight: .semibold))
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .foregroundStyle(foreground)
            .background(Capsule().fill(background))
            .fixedSize()
    }

    private var foreground: Color {
        if prominent { return theme[ThemeKey.accentForeground] }
        if tinted { return theme[ThemeKey.accentText] }
        return theme[ThemeKey.settingsSecondaryForeground]
    }

    private var background: Color {
        if prominent { return theme[ThemeKey.accent] }
        if tinted { return theme[ThemeKey.accent].opacity(0.16) }
        return theme[ThemeKey.settingsSecondaryForeground].opacity(0.14)
    }
}

extension View {
    /// Disables the view and dims it, for buttons drawn with
    /// `ThemedButtonStyle` (which doesn't show a disabled state itself).
    func themedDisabled(_ disabled: Bool) -> some View {
        self.disabled(disabled).opacity(disabled ? 0.45 : 1)
    }
}

/// Text-styled button that uses the accent color, for inline links.
struct SettingsLinkButton: View {
    @Environment(\.theme) private var theme
    let title: String
    var systemImage: String?
    /// Room above and below the label that takes touches too on iPhone and
    /// iPad (`touchTargetInset`), without moving anything around it.
    var touchInset: CGFloat = 6
    let action: () -> Void

    init(_ title: String, systemImage: String? = nil, touchInset: CGFloat = 6, action: @escaping () -> Void) {
        self.title = title
        self.systemImage = systemImage
        self.touchInset = touchInset
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                if let systemImage { Image(systemName: systemImage) }
                Text(title)
            }
            .font(.ui(size: 12, weight: .medium))
            .foregroundStyle(theme[ThemeKey.accentText])
            .contentShape(Rectangle())
            // A line of small text is too short to tap reliably.
            .touchTargetInset(touchInset)
        }
        .buttonStyle(.plain)
        .linkPointer()
        .touchTargetOutset(touchInset)
    }
}

// MARK: - Helpers

enum SettingsFormat {
    /// Compact JSON for a settings value, e.g. `"grouped"`, `13`, `true`.
    static func json(_ value: JSONValue) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        guard let data = try? encoder.encode(value) else { return "null" }
        return String(decoding: data, as: UTF8.self)
    }

    static func points(_ value: Double) -> String {
        value.rounded() == value ? "\(Int(value)) pt" : String(format: "%.1f pt", value)
    }
}

#if os(macOS)
/// Applies theme-driven chrome to the hosting window: transparent title
/// bar over full-size content, the background color and light/dark
/// appearance for system-drawn controls.
struct ThemedWindowConfigurator: NSViewRepresentable {
    let theme: ResolvedTheme
    var backgroundKey = ThemeKey.settingsBackground
    var title: String
    var resizable = true
    /// Adds an empty unified toolbar so the title bar is tall (52 pt) and
    /// the traffic lights line up with a custom header drawn under it.
    var tallTitleBar = false

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async { configure(view.window) }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        configure(nsView.window)
    }

    private func configure(_ window: NSWindow?) {
        guard let window else { return }
        WindowChrome.apply(
            to: window,
            title: title,
            backgroundColor: theme.color(backgroundKey).nsColor,
            appearanceName: theme.appearanceName,
            resizable: resizable
        )
        if tallTitleBar, window.toolbar == nil {
            let toolbar = NSToolbar(identifier: "Vela.\(title.filter(\.isLetter))")
            toolbar.displayMode = .iconOnly
            window.toolbar = toolbar
            window.toolbarStyle = .unified
        }
    }
}

#endif

extension ThemeColor {
    /// Converts a SwiftUI color (e.g. from a `ColorPicker`) to sRGB.
    #if os(macOS)
    init(swiftUIColor color: Color) {
        let ns = NSColor(color)
        let srgb = ns.usingColorSpace(.sRGB) ?? ns.usingColorSpace(.deviceRGB)
        self.init(
            red: Double(srgb?.redComponent ?? 0),
            green: Double(srgb?.greenComponent ?? 0),
            blue: Double(srgb?.blueComponent ?? 0),
            alpha: Double(srgb?.alphaComponent ?? 1)
        )
    }
    #else
    init(swiftUIColor color: Color) {
        // UIKit gives extended sRGB, which can run past 0…1.
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 1
        UIColor(color).getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        let clamp = { (value: CGFloat) in Double(min(max(value, 0), 1)) }
        self.init(red: clamp(red), green: clamp(green), blue: clamp(blue), alpha: clamp(alpha))
    }
    #endif
}
