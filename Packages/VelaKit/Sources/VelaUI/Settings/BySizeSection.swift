// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

#if os(iOS)
import UIKit
#endif
import SwiftUI
import VelaCore
import VelaStore
import VelaTheme

/// Settings → Layout and Settings → Messages: By Window Size, under the
/// Window Layout cards and the Message Style cards. Its first row, open or
/// closed, is the one switch for all of it, Fit layouts to the window
/// (`navigation.fitToWindowSize`), the same in both panes. Closed until
/// it's opened (or revealed, by the window size's card's Layout
/// Settings…): a menu for each size, Automatic first, which is Vela's pick
/// ("Automatic (Modern)"), then the choices. Messages also has the density
/// in Short windows. With the switch off the menus are dimmed and can't be
/// changed, but still show their choices, which are kept for when it's on
/// again (the maintainer's pick of Dec 26). Only while the window sizes
/// are on for the run (`WindowSizeFeature`).
///
/// The words for each size come from `BySizeWords`, the sizes in points
/// from `WindowSizeRules` at the chat text's size, so they grow with it.
struct BySizeSection: View {
    enum Axis {
        /// `navigation.layoutBySize.*`, in Layout.
        case windowLayout
        /// `chat.layoutBySize.*` and `chat.densityBySize.short`, in Messages.
        case messageStyle

        var pane: SettingsPane {
            switch self {
            case .windowLayout: .layout
            case .messageStyle: .messages
            }
        }
    }

    /// Its id in either pane, for `SettingsReveal` and
    /// `--settings-section bySize`.
    static let revealID = "bySize"

    @Environment(AppModel.self) private var app
    @Environment(UIState.self) private var uiState
    @Environment(\.theme) private var theme
    @Environment(\.chatStyle) private var style
    @Environment(\.reducesMotion) private var reducesMotion
    @Environment(\.increasesContrast) private var increasesContrast
    let axis: Axis
    @State private var isOpen = false

    var body: some View {
        @Bindable var settings = app.settings
        let words = BySizeWords(settings: app.settings, fontSize: style.fontSize)
        let fits = settings[.navigationFitToWindowSize]
        SettingsCard {
            Button {
                withAnimation(reducesMotion ? nil : .snappy(duration: 0.2)) { isOpen.toggle() }
            } label: {
                HStack(spacing: 6) {
                    Text("By Window Size")
                    Image(systemName: "chevron.right")
                        .font(.ui(size: 10, weight: .semibold))
                        .rotationEffect(.degrees(isOpen ? 90 : 0))
                        .accessibilityHidden(true)
                    Spacer(minLength: 0)
                }
                .font(.ui(size: 12.5, weight: .medium))
                .foregroundStyle(theme[ThemeKey.settingsSecondaryForeground])
                .padding(.horizontal, 14)
                .frame(minHeight: Platform.isMac ? 32 : 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("By Window Size")
            .accessibilityValue(isOpen ? "Expanded" : "Collapsed")
            .accessibilityHint(isOpen ? "Hides the choices for each size" : "Shows a choice for each size of window")
            // The one switch, open or closed.
            SettingsToggle(BySizeWords.fitTitle, detail: BySizeWords.fitDetail, isOn: $settings[.navigationFitToWindowSize])
            if isOpen {
                switch axis {
                case .windowLayout:
                    ForEach(BySizeWords.sizes, id: \.self) { size in
                        row(size, words: words) { windowLayoutMenu(size, words: words) }
                            .pausedBySwitch(!fits, increasesContrast: increasesContrast)
                    }
                case .messageStyle:
                    ForEach(BySizeWords.sizes, id: \.self) { size in
                        row(size, words: words) { messageStyleMenu(size, words: words) }
                            .pausedBySwitch(!fits, increasesContrast: increasesContrast)
                    }
                    let density = BySizeWords.densityRow
                    SettingsRow(density, detail: words.densityDetail, labelsControl: true) {
                        densityMenu(words: words)
                    }
                    .pausedBySwitch(!fits, increasesContrast: increasesContrast)
                }
            }
        }
        .id(Self.revealID)
        // The card's Layout Settings… opens it, and Settings scrolls to it.
        .onChange(of: uiState.settingsSectionReveal, initial: true) { _, reveal in
            guard let reveal, reveal.pane == axis.pane, reveal.section == Self.revealID else { return }
            isOpen = true
        }
    }

    private func row(_ size: BySizeWords.Size, words: BySizeWords, @ViewBuilder menu: () -> some View) -> some View {
        SettingsRow(size.title, detail: words.detail(size, axis: axis), labelsControl: true) {
            menu()
        }
    }

    // MARK: The menus

    private func windowLayoutMenu(_ size: BySizeWords.Size, words: BySizeWords) -> some View {
        let key = size.windowLayoutKey
        let settings = app.settings
        return menu(
            BySizeWords.spokenTitle(axis: "Window Layout", size: size),
            hint: words.detail(size, axis: .windowLayout),
            selection: Binding(get: { settings[key] }, set: { settings[key] = $0 }),
            automatic: words.automaticWindowLayout(size),
            choices: PresetAxis.windowLayout.choices.compactMap { choice in
                WindowLayoutBySize(rawValue: choice.id).map { ($0, choice.name) }
            }
        )
    }

    private func messageStyleMenu(_ size: BySizeWords.Size, words: BySizeWords) -> some View {
        let key = size.messageStyleKey
        let settings = app.settings
        return menu(
            BySizeWords.spokenTitle(axis: "Message Style", size: size),
            hint: words.detail(size, axis: .messageStyle),
            selection: Binding(get: { settings[key] }, set: { settings[key] = $0 }),
            automatic: words.automaticMessageStyle(size),
            choices: ChatLayout.allCases.compactMap { layout in
                MessageStyleBySize(rawValue: layout.rawValue).map { ($0, TimestampPositionRows.name(of: layout)) }
            }
        )
    }

    private func densityMenu(words: BySizeWords) -> some View {
        let settings = app.settings
        return menu(
            BySizeWords.densityRow,
            hint: words.densityDetail,
            selection: Binding(get: { settings[.chatDensityBySizeShort] }, set: { settings[.chatDensityBySizeShort] = $0 }),
            automatic: words.automaticDensity,
            choices: PresetAxis.density.choices.compactMap { choice in
                DensityBySize(rawValue: choice.id).map { ($0, choice.name) }
            }
        )
    }

    /// "Automatic (Modern)", a line, then the choices.
    private func menu<Value: Hashable>(
        _ title: String, hint: String, selection: Binding<Value>, automatic: (value: Value, title: String), choices: [(Value, String)]
    ) -> some View {
        Picker(title, selection: selection) {
            Text(automatic.title).tag(automatic.value)
            Divider()
            ForEach(choices, id: \.0) { value, name in
                Text(name).tag(value)
            }
        }
        // VoiceOver says its title ("Message Style in Narrow Windows"),
        // what it's set to, and the row's words as its hint.
        .labelsHidden()
        .pickerStyle(.menu)
        .fixedSize()
        .accessibilityHint(hint)
    }
}

/// What By Window Size says for each size: where it starts and ends, what
/// Vela does there, and what its Automatic picks for the person's own
/// choice. Pure but for the device, for `BySizeSectionTests`.
@MainActor
struct BySizeWords {
    enum Size: Hashable {
        case narrow, medium, wide, short

        var title: String {
            switch self {
            case .narrow: "Narrow"
            case .medium: "Medium"
            case .wide: "Wide"
            case .short: "Short"
            }
        }

        var width: WidthClass? {
            switch self {
            case .narrow: .narrow
            case .medium: .medium
            case .wide: .wide
            case .short: nil
            }
        }

        var messageStyleKey: SettingKey<MessageStyleBySize> {
            width.map { .chatLayoutBySize($0) } ?? .chatLayoutBySizeShort
        }

        var windowLayoutKey: SettingKey<WindowLayoutBySize> {
            width.map { .navigationLayoutBySize($0) } ?? .navigationLayoutBySizeShort
        }
    }

    static let sizes: [Size] = [.narrow, .medium, .wide, .short]
    /// The fifth row in Messages.
    static let densityRow = "Density in Short Windows"
    /// The switch, By Window Size's first row in both panes
    /// (`navigation.fitToWindowSize`): a toggle's label, in sentence case.
    static let fitTitle = "Fit layouts to the window"
    static let fitDetail = "In smaller windows, Columns becomes Modern and the sidebar steps back. Off, your layout stays as you set it at every size."

    /// The person's own: `chat.layout`, the window layout and the density
    /// they chose in Presets (nil for one set by hand: "Customized").
    var ownStyle: ChatLayout
    var ownWindowLayout: PresetChoice?
    var ownDensity: PresetChoice?
    /// The chat text's size: the sizes are so many ems of it.
    var fontSize: Double
    /// iPhone and iPad have panels; the Mac has the rail for Narrow too.
    var hasPanels = PaneDefaults.hasPanels
    /// "this iPhone" on an iPhone, "an iPhone" elsewhere.
    var isPhone = NoticeDevice.isPhone

    init(ownStyle: ChatLayout, ownWindowLayout: PresetChoice?, ownDensity: PresetChoice?, fontSize: Double) {
        self.ownStyle = ownStyle
        self.ownWindowLayout = ownWindowLayout
        self.ownDensity = ownDensity
        self.fontSize = fontSize
    }

    init(settings: SettingsStore, fontSize: Double) {
        self.init(
            ownStyle: settings[.chatLayout],
            ownWindowLayout: settings.currentChoice(for: .windowLayout),
            ownDensity: settings.currentChoice(for: .density),
            fontSize: fontSize
        )
    }

    /// "Message Style in Narrow Windows", as the settings reference names
    /// it: what VoiceOver calls a size's menu.
    static func spokenTitle(axis: String, size: Size) -> String {
        "\(axis) in \(size.title) Windows"
    }

    private func points(_ ems: Double) -> Int { Int((ems * fontSize).rounded()) }

    /// "Under 520 pt wide, like an iPhone upright."
    func range(_ size: Size) -> String {
        let iPhone = isPhone ? "this iPhone" : "an iPhone"
        switch size {
        case .narrow: return "Under \(points(WindowSizeRules.narrowBelow)) pt wide, like \(iPhone) upright."
        case .medium: return "\(points(WindowSizeRules.narrowBelow)) to \(points(WindowSizeRules.wideFrom)) pt wide, like an iPad upright or half a Mac's screen."
        case .wide: return "\(points(WindowSizeRules.wideFrom)) pt wide and more, like an iPad sideways or a whole Mac screen."
        case .short: return "Under \(points(WindowSizeRules.shortBelow)) pt tall, like \(iPhone) sideways."
        }
    }

    /// What Automatic does at `size`, in a sentence.
    func explanation(_ size: Size, axis: BySizeSection.Axis) -> String {
        switch (axis, size) {
        case (.windowLayout, .narrow):
            hasPanels
                ? "The sidebar and the member list become panels, so the conversation has the width."
                : "The sidebar steps back to its rail while the member list shows."
        case (.windowLayout, .medium): "The sidebar steps back to its rail while the member list shows."
        case (.messageStyle, .narrow): "Columns becomes Modern."
        case (.messageStyle, .medium): "Columns stays while its text has 25 em; otherwise Modern."
        case (_, .short): "The window's width decides."
        case (_, .wide): "As you chose."
        }
    }

    /// A size's row: its range, then what Automatic does there.
    func detail(_ size: Size, axis: BySizeSection.Axis) -> String {
        "\(range(size)) \(explanation(size, axis: axis))"
    }

    var densityDetail: String {
        "\(range(.short)) Comfortable becomes Standard."
    }

    // MARK: What Automatic picks

    func automaticMessageStyle(_ size: Size) -> (value: MessageStyleBySize, title: String) {
        let own = TimestampPositionRows.name(of: ownStyle)
        let pick: String = switch size {
        case .narrow: ownStyle == .columns ? "Modern" : own
        case .medium: ownStyle == .columns ? "Columns If It Fits" : own
        case .wide: own
        case .short: "By Width"
        }
        return (.automatic, "Automatic (\(pick))")
    }

    func automaticWindowLayout(_ size: Size) -> (value: WindowLayoutBySize, title: String) {
        let own = ownWindowLayout?.name ?? "Customized"
        let sidebar = ownWindowLayout?.id == PresetChoice.sidebar.id
        let pick: String = switch size {
        case .narrow: sidebar ? (hasPanels ? "Sidebar as a Panel" : "Sidebar, Rail with Members") : own
        case .medium: sidebar ? "Sidebar, Rail with Members" : own
        case .wide: own
        case .short: "By Width"
        }
        return (.automatic, "Automatic (\(pick))")
    }

    var automaticDensity: (value: DensityBySize, title: String) {
        let pick = ownDensity == .comfortable ? PresetChoice.standard.name : ownDensity?.name ?? "Customized"
        return (.automatic, "Automatic (\(pick))")
    }
}

extension View {
    /// A size's row while Fit layouts to the window is off: dimmed, as
    /// Increase Contrast allows (`ContrastStrength`), and disabled, so
    /// VoiceOver says "dimmed"; its choice still shows, kept for when the
    /// switch is on again.
    fileprivate func pausedBySwitch(_ paused: Bool, increasesContrast: Bool) -> some View {
        disabled(paused)
            .opacity(paused ? ContrastStrength.secondaryOpacity(0.5, increasesContrast: increasesContrast) : 1)
    }
}
