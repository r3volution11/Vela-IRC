// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI
import VelaCore
import VelaStore
import VelaTheme

/// Settings → Presets: a window layout, a message style and a density,
/// chosen independently (``PresetAxis``). Each row writes only its own
/// settings, in one change; the theme and everything else stay as they are.
/// A row whose settings were changed by hand says "Customized", and picking
/// a choice again resets just that row.
///
/// The pictures are ``PresetPixelPicture``s: little 8-bit drawings of what
/// each choice changes, in the current theme's colors (the rows at the top
/// of Appearance show the same ones). The preview at the bottom is the live
/// chat style.
struct PresetsPane: View {
    @Environment(AppModel.self) private var app
    @Environment(\.theme) private var theme
    /// One card to a row at the accessibility text sizes on iPhone and
    /// iPad, room for the names and summaries.
    @LargeText private var isLargeText
    let navigate: (SettingsPane) -> Void

    var body: some View {
        let settings = app.settings
        SettingsPage(
            "Presets",
            subtitle: "Choose where things live, how messages look and how much room they get. Each row changes only its own settings, never your theme or anything else."
        ) {
            #if os(macOS)
            SetUpVelaSection()
            #endif
            ForEach(PresetAxis.allCases) { axis in
                PresetAxisSection(axis: axis, settings: settings, navigate: navigate) { current in
                    PresetChoicePicker(
                        axis: axis,
                        current: current,
                        arrangement: PresetCardGrid(minimumItemWidth: isLargeText ? 280 : axis == .windowLayout ? 112 : 140, spacing: 10)
                    ) { choice in
                        settings.choose(choice)
                    } item: { choice, state in
                        PresetChoiceCard(choice: choice, state: state) {
                            PresetPixelPicture(choice: choice)
                        }
                    }
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("Preview")
                    .font(.ui(size: 13, weight: .semibold))
                    .foregroundStyle(theme[ThemeKey.settingsForeground])
                    .accessibilityAddTraits(.isHeader)
                    .padding(.horizontal, 4)
                MessageSamplePreview()
                Text(Platform.isMac
     ? "With your theme, font and other message settings. Density never changes the font size: use ⌘+ and ⌘−, or Settings → Messages."
     : "With your theme, font and other message settings. Density never changes the font size: that's in Settings → Messages (or ⌘+ and ⌘− with a keyboard).")
                    .font(.ui(size: 11.5))
                    .foregroundStyle(theme[ThemeKey.settingsSecondaryForeground])
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 4)
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("Make It Yours")
                    .font(.ui(size: 13, weight: .semibold))
                    .foregroundStyle(theme[ThemeKey.settingsForeground])
                    .accessibilityAddTraits(.isHeader)
                Text("Everything a row sets can be changed on its own, and settings no row mentions, like media and unread messages, are never touched.")
                    .font(.ui(size: 11.5))
                    .foregroundStyle(theme[ThemeKey.settingsSecondaryForeground])
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 14) {
                    SettingsLinkButton("Layout", systemImage: SettingsPane.layout.systemImage) { navigate(.layout) }
                    SettingsLinkButton("Messages", systemImage: SettingsPane.messages.systemImage) { navigate(.messages) }
                    SettingsLinkButton("Media", systemImage: SettingsPane.media.systemImage) { navigate(.media) }
                    SettingsLinkButton("Themes", systemImage: SettingsPane.appearance.systemImage) { navigate(.appearance) }
                }
                .padding(.top, 2)
            }
            .padding(.horizontal, 4)
        }
    }
}

// MARK: - Sections

/// An axis's title, "Customized" when its settings match no choice, its
/// picker, and under it what was customized, with a link to where.
private struct PresetAxisSection<Picker: View>: View {
    @Environment(\.theme) private var theme
    @Environment(\.increasesContrast) private var increasesContrast
    let axis: PresetAxis
    let settings: SettingsStore
    let navigate: (SettingsPane) -> Void
    @ViewBuilder let picker: (PresetChoice?) -> Picker

    var body: some View {
        let current = settings.currentChoice(for: axis)
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(axis.title)
                    .font(.ui(size: 13, weight: .semibold))
                    .foregroundStyle(theme[ThemeKey.settingsForeground])
                if current == nil {
                    SettingsPill(text: "Customized", prominent: increasesContrast, tinted: !increasesContrast)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 4)
            // "Window layout, customized": no choice is selected, and why.
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(current == nil ? "\(axis.title), customized" : axis.title)
            .accessibilityAddTraits(.isHeader)

            picker(current)

            if current == nil {
                let pane = PresetCustomization.pane(for: axis)
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(PresetCustomization.note(for: axis, settings: settings))
                        .font(.ui(size: 11.5))
                        .foregroundStyle(theme[ThemeKey.settingsSecondaryForeground])
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    SettingsLinkButton("Fine-tune in \(pane.title)") { navigate(pane) }
                        .fixedSize()
                        .help("Open Settings → \(pane.title)")
                }
                .padding(.horizontal, 4)
            }
        }
    }
}

/// What "Customized" means for an axis, in words.
@MainActor
enum PresetCustomization {
    /// The pane where an axis's settings can be changed one by one.
    static func pane(for axis: PresetAxis) -> SettingsPane {
        switch axis {
        case .windowLayout: .layout
        case .messageStyle, .density: .messages
        }
    }

    /// "Customized: tabs at the bottom of the window. …"
    static func note(for axis: PresetAxis, settings: SettingsStore) -> String {
        switch axis {
        case .windowLayout:
            let what = settings[.navigationStyle] == .tabs && settings[.tabsPlacement] == .bottom
                ? "tabs at the bottom of the \(Platform.isMac ? "window" : "screen")"
                : "a layout of your own"
            return "Customized: \(what). Pick a layout to switch to it."
        case .messageStyle:
            let layout: String = switch settings[.chatLayout] {
            case .grouped: "the Modern layout"
            case .classic: "the Classic IRC layout"
            case .columns: "the Columns layout"
            case .custom: "the Custom layout"
            }
            let font = settings[.chatMonospace] ? "in a monospaced font" : "without the monospaced font"
            return "Customized: \(layout) \(font). Picking a style sets both the layout and the font."
        case .density:
            let line = SettingsFormat.points(settings[.chatLineSpacing])
            let message = SettingsFormat.points(settings[.chatMessageSpacing])
            return "Customized: \(line) between lines and \(message) between messages. Picking a density sets both."
        }
    }
}

// MARK: - Picker

/// How an item is drawn.
struct PresetItemState: Equatable {
    var isSelected: Bool
    /// The keyboard is on it (the row has the focus).
    var isHighlighted: Bool
}

/// The keys of a row of choices: ← and → (↑ and ↓ too) move to the one
/// beside, stopping at the ends, Home and End to the first and last.
enum PresetKeyboard {
    enum Move: Equatable {
        case previous, next, first, last
    }

    /// The index `move` goes to from `index` among `count` choices; from
    /// none, forward moves start at the first and backward ones at the last.
    static func target(_ move: Move, from index: Int?, count: Int) -> Int? {
        guard count > 0 else { return nil }
        switch move {
        case .previous: return index.map { max(0, $0 - 1) } ?? count - 1
        case .next: return index.map { min(count - 1, $0 + 1) } ?? 0
        case .first: return 0
        case .last: return count - 1
        }
    }

    static func move(for key: KeyEquivalent) -> Move? {
        switch key {
        case .leftArrow, .upArrow: .previous
        case .rightArrow, .downArrow: .next
        case .home: .first
        case .end: .last
        default: nil
        }
    }
}

/// One row of choices: one stop for Tab, ← and → move the keyboard between
/// them (drawn with a ring), and Space or Return picks. Clicking picks at
/// once. VoiceOver reads each choice as a button, selected or not, and says
/// what was picked.
///
/// Picking writes the settings without an animation: the main window then
/// lays itself out once, not on every frame of a transition.
///
/// Settings → Presets lays its cards out with it, and Appearance its rows of
/// little pictures.
struct PresetChoicePicker<Item: View, Arrangement: Layout>: View {
    let axis: PresetAxis
    let current: PresetChoice?
    let arrangement: Arrangement
    /// Other choices than the axis's, under `title`: Settings → Layout's
    /// When Tabs Don't Fit (`TitleBarFallbackPicker`).
    var choices: [PresetChoice]? = nil
    var title: String? = nil
    let choose: (PresetChoice) -> Void
    @ViewBuilder let item: (PresetChoice, PresetItemState) -> Item

    @FocusState private var isFocused: Bool
    @State private var highlighted: Int?

    var body: some View {
        let choices = self.choices ?? axis.choices
        arrangement {
            ForEach(Array(choices.enumerated()), id: \.element.id) { index, choice in
                let isSelected = choice == current
                Button {
                    pick(choice)
                    // A click leaves no ring behind.
                    isFocused = false
                } label: {
                    item(choice, PresetItemState(isSelected: isSelected, isHighlighted: isFocused && highlighted == index))
                }
                .buttonStyle(PresetPressStyle())
                .focusable(false)
                .help(choice.shownSummary)
                .accessibilityLabel(choice.name)
                .accessibilityHint(choice.shownSummary)
                .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
            }
        }
        .focusable()
        .focused($isFocused)
        .focusEffectDisabled()
        .onKeyPress(keys: [.leftArrow, .rightArrow, .upArrow, .downArrow, .home, .end, .space, .return]) { press in
            handle(press.key, in: choices)
        }
        .onChange(of: isFocused) { _, focused in
            if focused { highlighted = choices.firstIndex { $0 == current } ?? 0 }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title ?? axis.title)
    }

    private func handle(_ key: KeyEquivalent, in choices: [PresetChoice]) -> KeyPress.Result {
        if key == .space || key == .return {
            guard let highlighted, choices.indices.contains(highlighted) else { return .ignored }
            pick(choices[highlighted])
            return .handled
        }
        guard let move = PresetKeyboard.move(for: key),
              let target = PresetKeyboard.target(move, from: highlighted, count: choices.count)
        else { return .ignored }
        highlighted = target
        let choice = choices[target]
        KeyboardAnnouncement.post("\(choice.name)\(choice == current ? ", selected" : ""), \(target + 1) of \(choices.count)")
        return .handled
    }

    private func pick(_ choice: PresetChoice) {
        if choice != current { choose(choice) }
        KeyboardAnnouncement.post("\(title ?? axis.title): \(choice.name)")
    }
}

/// A pressed card or picture dips slightly, unless Reduce Motion is on.
private struct PresetPressStyle: ButtonStyle {
    @Environment(\.reducesMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.98 : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: configuration.isPressed)
            .contentShape(Rectangle())
    }
}

/// Equal-width columns: all the items in one row when they fit at
/// `minimumItemWidth`, else half as many per row, else a third as many
/// (five choices in rows of two, on an iPhone), else one. Every item in a
/// row gets the row's height, so cards line up.
struct PresetCardGrid: Layout {
    var minimumItemWidth: CGFloat
    var spacing: CGFloat

    /// How many columns `count` items get in `width`.
    func columns(forWidth width: CGFloat, count: Int) -> Int {
        guard count > 1 else { return max(count, 1) }
        for candidate in [count, (count + 1) / 2, (count + 2) / 3] {
            let needed = CGFloat(candidate) * minimumItemWidth + CGFloat(candidate - 1) * spacing
            if needed <= width { return candidate }
        }
        return 1
    }

    private struct Measured {
        var columns: Int
        var itemWidth: CGFloat
        var rowHeights: [CGFloat]
    }

    private func measure(width: CGFloat, subviews: Subviews) -> Measured {
        let columns = columns(forWidth: width, count: subviews.count)
        let itemWidth = max(0, (width - CGFloat(columns - 1) * spacing) / CGFloat(columns))
        var rowHeights: [CGFloat] = []
        for (index, subview) in subviews.enumerated() {
            let height = subview.sizeThatFits(ProposedViewSize(width: itemWidth, height: nil)).height
            if index % columns == 0 {
                rowHeights.append(height)
            } else {
                rowHeights[rowHeights.count - 1] = max(rowHeights[rowHeights.count - 1], height)
            }
        }
        return Measured(columns: columns, itemWidth: itemWidth, rowHeights: rowHeights)
    }

    private func width(for proposal: ProposedViewSize, count: Int) -> CGFloat {
        if let width = proposal.width, width.isFinite { return width }
        return CGFloat(count) * minimumItemWidth + CGFloat(max(0, count - 1)) * spacing
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = width(for: proposal, count: subviews.count)
        let measured = measure(width: width, subviews: subviews)
        let height = measured.rowHeights.reduce(0, +) + spacing * CGFloat(max(0, measured.rowHeights.count - 1))
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let measured = measure(width: bounds.width, subviews: subviews)
        var y = bounds.minY
        for (row, height) in measured.rowHeights.enumerated() {
            for column in 0..<measured.columns {
                let index = row * measured.columns + column
                guard subviews.indices.contains(index) else { break }
                let x = bounds.minX + CGFloat(column) * (measured.itemWidth + spacing)
                subviews[index].place(
                    at: CGPoint(x: x, y: y),
                    proposal: ProposedViewSize(width: measured.itemWidth, height: height)
                )
            }
            y += height + spacing
        }
    }
}

// MARK: - Cards

/// A picture card: the drawing, the name with a selection mark, and a line
/// about it. Selected: an accent border and tint. The keyboard's ring is
/// drawn outside it in the theme's focus color.
struct PresetChoiceCard<Picture: View>: View {
    @Environment(\.theme) private var theme
    @Environment(\.increasesContrast) private var increasesContrast
    @Environment(\.reducesMotion) private var reduceMotion
    let choice: PresetChoice
    let state: PresetItemState
    @ViewBuilder let picture: () -> Picture

    @State private var isHovered = false

    private static var radius: CGFloat { 10 }

    var body: some View {
        let highContrast = increasesContrast
        let shape = RoundedRectangle(cornerRadius: Self.radius, style: .continuous)
        VStack(alignment: .leading, spacing: 7) {
            picture()
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .strokeBorder(theme[highContrast ? ThemeKey.settingsSecondaryForeground : ThemeKey.settingsBorder].opacity(highContrast ? 0.7 : 1))
                )
                .overlay(alignment: .topTrailing) {
                    if state.isSelected {
                        SelectedBadge()
                            .offset(x: 5, y: -5)
                            .transition(reduceMotion ? .identity : .scale(scale: 0.6).combined(with: .opacity))
                    }
                }
            Text(choice.name)
                .font(.ui(size: 12.5, weight: .semibold))
                .foregroundStyle(theme[state.isSelected ? ThemeKey.accentText : ThemeKey.settingsForeground])
                .lineLimit(1, largeText: 3)
                .minimumScaleFactor(0.8)
            Text(choice.shownSummary)
                .font(.ui(size: 11))
                .foregroundStyle(theme[ThemeKey.settingsSecondaryForeground])
                .lineLimit(3, largeText: 6)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background {
            ZStack {
                shape.fill(theme[ThemeKey.settingsControlBackground])
                shape.fill(fillTint)
            }
        }
        .overlay(shape.strokeBorder(borderColor(highContrast: highContrast), lineWidth: borderWidth(highContrast: highContrast)))
        .overlay {
            if state.isHighlighted {
                RoundedRectangle(cornerRadius: Self.radius + 3, style: .continuous)
                    .strokeBorder(theme[ThemeKey.focusBorder], lineWidth: 2.5)
                    .padding(-4)
                    .accessibilityHidden(true)
            }
        }
        .contentShape(shape)
        .onHover { isHovered = $0 }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.15), value: state)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: isHovered)
        .devTag(
            "Preset card",
            tokens: [ThemeKey.settingsControlBackground, state.isSelected ? ThemeKey.accent : ThemeKey.settingsBorder, ThemeKey.settingsForeground, ThemeKey.settingsSecondaryForeground],
            font: .system(size: 12.5, weight: .semibold),
            padding: EdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8)
        )
    }

    private var fillTint: Color {
        if state.isSelected { return theme[ThemeKey.accent].opacity(0.08) }
        if isHovered { return theme[ThemeKey.settingsForeground].opacity(0.03) }
        return .clear
    }

    private func borderColor(highContrast: Bool) -> Color {
        if state.isSelected { return theme[ThemeKey.accent] }
        if isHovered { return theme[ThemeKey.settingsSecondaryForeground].opacity(highContrast ? 1 : 0.55) }
        return highContrast ? theme[ThemeKey.settingsSecondaryForeground].opacity(0.8) : theme[ThemeKey.settingsBorder]
    }

    private func borderWidth(highContrast: Bool) -> CGFloat {
        if state.isSelected { return highContrast ? 3 : 2 }
        return highContrast ? 1.5 : 1
    }
}

/// The check on a selected card's picture: an accent disc, ringed in the
/// card's color so it stands off the drawing.
private struct SelectedBadge: View {
    @Environment(\.theme) private var theme

    var body: some View {
        Image(systemName: "checkmark")
            .font(.ui(size: 9, weight: .heavy))
            .foregroundStyle(theme[ThemeKey.accentForeground])
            .frame(width: 18, height: 18)
            .background(Circle().fill(theme[ThemeKey.accent]))
            .padding(2)
            .background(Circle().fill(theme[ThemeKey.settingsControlBackground]))
            .accessibilityHidden(true)
    }
}

extension PresetChoice {
    /// What Settings → Presets says a choice is: its summary (as the
    /// website's preset tables have it), except Focus's on iPhone and iPad,
    /// where you switch conversations by touch.
    var shownSummary: String {
        #if os(macOS)
        summary
        #else
        id == PresetChoice.focus.id ? "Just the conversation. Tap its name at the top to switch." : summary
        #endif
    }
}

#if os(macOS)
/// Set Up Vela… and Customize Appearance… at the top of Presets: the setup
/// guide, in the main window. (iPhone and iPad have them at the top of
/// Settings' list.)
private struct SetUpVelaSection: View {
    @Environment(AppModel.self) private var app
    @Environment(UIState.self) private var uiState
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        SettingsSection {
            SettingsRow(
                "Set up Vela",
                detail: "Choose a nickname, then customize the appearance: the theme, the layout, the text size and the sidebar, a page at a time, in the main window."
            ) {
                Button("Set Up Vela…") { open(.setUp) }
                    .buttonStyle(ThemedButtonStyle())
            }
            SettingsRow(
                "Customize appearance",
                detail: "The theme, the layout, the text size and the sidebar, a page at a time, in the main window."
            ) {
                Button("Customize Appearance…") { open(.look) }
                    .buttonStyle(ThemedButtonStyle())
            }
        }
    }

    private func open(_ flow: SetupGuideFlow) {
        SetupGuideLaunch.open(flow, app: app, uiState: uiState)
        openWindow(id: WindowID.main)
    }
}
#endif
