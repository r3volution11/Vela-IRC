// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI
import VelaCore
import VelaFoundation
import VelaStore
import VelaTheme

// The setup guide's pages: what each one says and offers. Every choice
// writes the real setting at once, so the app behind the guide changes as
// it's made, and Settings has each of them afterwards. The containers that
// hold the pages (Pages, Sheet, Side by Side) are in SetupGuideContainers.

// MARK: - Words

extension SetupGuideStep {
    /// The page's title.
    @MainActor
    func title(guide: SetupGuide, hasNetworks: Bool) -> String {
        switch self {
        case .start: "Welcome to Vela"
        case .theme: "Choose a Theme"
        case .layout: "Choose a Layout"
        case .text: "Text and Spacing"
        case .sidebar: "Sidebar and Panels"
        case .connect: "Find Your People"
        case .done: GuideEnding(guide: guide, hasNetworks: hasNetworks).title
        }
    }

    /// The line under the title.
    @MainActor
    func subtitle(guide: SetupGuide, hasNetworks: Bool) -> String {
        switch self {
        case .start: "Set it up your way. You can change everything later in Settings."
        case .theme: "Pick a look, and whether it changes between day and night."
        case .layout: "Choose where your channels live and how messages look."
        case .text: "Make messages easy to read, with as much room as you like."
        case .sidebar: "Choose how your networks and channels show on this \(DeviceWords.device)."
        case .connect: "Find a channel, or add your network or bouncer."
        case .done: GuideEnding(guide: guide, hasNetworks: hasNetworks).message
        }
    }

    /// Its name in the list of pages (Side by Side).
    var listTitle: String {
        switch self {
        case .start: "Welcome"
        case .theme: "Theme"
        case .layout: "Layout"
        case .text: "Text and Spacing"
        case .sidebar: "Sidebar and Panels"
        case .connect: "Find Your People"
        case .done: "Finish"
        }
    }

    var symbol: String {
        switch self {
        case .start: "sparkles"
        case .theme: "paintpalette"
        case .layout: "rectangle.split.3x1"
        case .text: "textformat.size"
        case .sidebar: "sidebar.left"
        case .connect: "person.2"
        case .done: "checkmark.circle"
        }
    }

    /// The title VoiceOver reads, with where the page is: "Choose a Theme,
    /// step 1 of 4".
    @MainActor
    func spokenTitle(guide: SetupGuide, hasNetworks: Bool) -> String {
        let title = title(guide: guide, hasNetworks: hasNetworks)
        guard let position = guide.step == self ? guide.position : nil else { return title }
        return "\(title), step \(position.index) of \(position.count)"
    }
}

extension SetupGuidePath {
    var title: String {
        switch self {
        case .look: "Make It Yours"
        case .connect: "Connect"
        }
    }

    var summary: String {
        switch self {
        case .look: "Theme, layout, text size and sidebar."
        case .connect: "Find a channel, or add your network or bouncer."
        }
    }

    var symbol: String {
        switch self {
        case .look: "paintbrush.pointed"
        case .connect: "bubble.left.and.bubble.right"
        }
    }
}

/// What the last page says and offers, by the paths taken.
@MainActor
struct GuideEnding {
    let guide: SetupGuide
    let hasNetworks: Bool

    private var looked: Bool { guide.progress.completedPaths.contains(.look) }
    private var connected: Bool { guide.progress.completedPaths.contains(.connect) || hasNetworks }

    var title: String {
        switch (looked, connected) {
        case (true, true): "You're All Set"
        case (true, false): "Looking Good"
        case (false, true): "You're Connected"
        case (false, false): "Ready When You Are"
        }
    }

    var message: String {
        switch (looked, connected) {
        case (true, true): "Everything you chose stays changeable in Settings."
        case (true, false): "Next, find a channel, or add your network or bouncer."
        case (false, true): "Want to make Vela yours? Pick a theme, a layout and a text size."
        case (false, false): "Set Up Vela is in Settings whenever you want it."
        }
    }

    /// The path to offer next, if one's left.
    var nextPath: SetupGuidePath? {
        if !looked { return .look }
        if !connected { return .connect }
        return nil
    }

    var finishTitle: String { hasNetworks ? "Start Chatting" : "Start Using Vela" }
}

// MARK: - A page's content

/// The controls of one page, without its title (the container draws that).
/// `showsPreview` puts the live preview at the top; Side by Side shows it
/// beside the controls instead.
struct GuideStepContent: View {
    let step: SetupGuideStep
    var showsPreview = true
    /// The scroll view the page is in (the channels' A3 scrolls it).
    var scroll: ScrollViewProxy?
    /// The page's side margin, which the topics' A2 row runs into.
    var margin: CGFloat = 0
    /// Connect's search, when the container shares it with a preview of
    /// its results (Side by Side).
    var channelSearch: ChannelSearchModel?

    var body: some View {
        switch step {
        case .start: GuideStartContent()
        case .theme: GuideThemeContent(showsPreview: showsPreview)
        case .layout: GuideLayoutContent(showsPreview: showsPreview)
        case .text: GuideTextContent(showsPreview: showsPreview)
        case .sidebar: GuideSidebarContent(showsPreview: showsPreview)
        case .connect: GuideConnectContent(scroll: scroll, margin: margin, shared: channelSearch, showsResults: showsPreview)
        case .done: GuideDoneContent()
        }
    }
}

/// A heading over a group of the page's controls.
struct GuideSectionTitle: View {
    @Environment(\.theme) private var theme
    let title: String
    var detail: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.ui(size: 14, weight: .semibold))
                .foregroundStyle(theme[ThemeKey.chatForeground])
                .accessibilityAddTraits(.isHeader)
            if let detail {
                Text(detail)
                    .font(.ui(size: 12))
                    .foregroundStyle(theme[ThemeKey.chatSecondaryForeground])
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 2)
    }
}

// MARK: - Welcome

/// The first page: Make It Yours or Connect, side by side (one above the
/// other on an iPhone, or at the largest text sizes).
struct GuideStartContent: View {
    @Environment(AppModel.self) private var app
    @CompactWidth private var isCompactWidth
    @LargeText private var isLargeText
    /// One above the other, whatever the width (Side by Side's column).
    var stacks = false

    var body: some View {
        let guide = app.setupGuide
        let layout = stacks || isCompactWidth || isLargeText
            ? AnyLayout(VStackLayout(spacing: 12))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 14))
        layout {
            ForEach(SetupGuidePath.allCases, id: \.self) { path in
                GuidePathCard(path: path, isDone: guide.progress.completedPaths.contains(path), isWide: !(stacks || isCompactWidth || isLargeText)) {
                    guide.begin(path)
                }
            }
        }
        .frame(maxWidth: .infinity)
    }
}

/// One of the two ways in, as a card.
struct GuidePathCard: View {
    @Environment(\.theme) private var theme
    @LargeText private var isLargeText
    let path: SetupGuidePath
    let isDone: Bool
    /// Side by side: the symbol above the words, and as tall as its
    /// neighbor.
    var isWide = false
    let action: () -> Void

    var body: some View {
        // Above the words at the largest text sizes too, where beside them
        // the words would have room for a few letters a line.
        let stacks = isWide || isLargeText
        Button(action: action) {
            let layout = stacks
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
                : AnyLayout(HStackLayout(alignment: .center, spacing: 14))
            layout {
                Image(systemName: path.symbol)
                    .font(.ui(size: 19, upTo: 30, weight: .semibold))
                    .foregroundStyle(theme[ThemeKey.accentForeground])
                    .frame(width: min(Platform.uiSize(42), 64), height: min(Platform.uiSize(42), 64))
                    .background(Circle().fill(theme[ThemeKey.accent]))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(path.title)
                            .font(.ui(size: 16, weight: .semibold))
                            .foregroundStyle(theme[ThemeKey.chatForeground])
                        if isDone {
                            Label("Done", systemImage: "checkmark.circle.fill")
                                .labelStyle(.iconOnly)
                                .font(.ui(size: 14))
                                .foregroundStyle(theme[ThemeKey.accentText])
                        }
                    }
                    Text(path.summary)
                        .font(.ui(size: 13))
                        .foregroundStyle(theme[ThemeKey.chatSecondaryForeground])
                        .fixedSize(horizontal: false, vertical: true)
                        .multilineTextAlignment(.leading)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if !stacks {
                    Image(systemName: "chevron.right")
                        .font(.ui(size: 13, weight: .semibold))
                        .foregroundStyle(theme[ThemeKey.chatSecondaryForeground])
                        .accessibilityHidden(true)
                }
            }
            .padding(isWide ? 20 : 16)
            .frame(maxWidth: .infinity, maxHeight: isWide ? .infinity : nil, alignment: .topLeading)
            .frame(minHeight: isWide ? 150 : 44)
        }
        .buttonStyle(ChannelButtonStyle(shape: .card))
        .focusEffectDisabled()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(path.title)
        .accessibilityValue(isDone ? "Done" : "")
        .accessibilityHint(path.summary)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { action() }
    }
}

// MARK: - The live preview

/// A sample conversation in the current theme and message settings, and,
/// for the pages about the window, a picture of it: rebuilt only when a
/// choice changes (a handful of rows and one drawing).
struct GuidePreview: View {
    @Environment(AppModel.self) private var app
    @Environment(\.theme) private var theme
    @CompactWidth private var isCompactWidth
    @LargeText private var isLargeText
    let step: SetupGuideStep
    /// Side by Side's preview: the picture above the conversation, large.
    var isLarge = false

    private var showsWindow: Bool { step != .text }

    var body: some View {
        let device = LayoutSchematic.Device.current
        let config = LayoutSchematicConfig(settings: app.settings)
        Group {
            if isLarge {
                VStack(spacing: 18) {
                    if showsWindow {
                        LayoutSchematic(config: config, theme: theme, device: device, border: theme[ThemeKey.settingsBorder])
                            .frame(maxWidth: device == .phone ? 200 : 560, maxHeight: device == .phone ? 340 : nil)
                    }
                    MessageSamplePreview()
                        .frame(maxWidth: 560)
                }
            } else if showsWindow && !isLargeText {
                HStack(alignment: .top, spacing: 12) {
                    LayoutSchematic(config: config, theme: theme, device: device, border: theme[ThemeKey.settingsBorder])
                        .frame(width: device == .phone ? 78 : (isCompactWidth ? 150 : 210))
                    // A few lines: the page's choices stay in view.
                    MessageSamplePreview(lineCount: 4)
                }
            } else {
                MessageSamplePreview(lineCount: step == .text ? nil : 4)
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Preview of Vela with your choices")
        .accessibilityAddTraits(.isImage)
        .devTag("Setup guide preview", tokens: [ThemeKey.chatBackground, ThemeKey.settingsBorder])
    }
}

// MARK: - Theme

/// The theme, and how it switches between day and night: a gallery of
/// Vela's own themes first, then the rest.
struct GuideThemeContent: View {
    @Environment(AppModel.self) private var app
    @Environment(ThemeStore.self) private var themeStore
    @LargeText private var isLargeText
    let showsPreview: Bool
    @State private var showsAll = false

    /// Vela's own themes, shown first, in this order.
    static let featured = ["Vela Night", "Vela Day", "Vela Midnight", "Vela Twilight", "Vela Dawn", "Vela Noon"]

    var body: some View {
        let themes = themeStore.themes
        let featured = Self.featured.compactMap { name in themes.first { $0.name == name } }
        let others = themes.filter { info in !featured.contains { $0.id == info.id } }
        VStack(alignment: .leading, spacing: 20) {
            if showsPreview { GuidePreview(step: .theme) }
            VStack(alignment: .leading, spacing: 10) {
                GuideSectionTitle(title: "When It Changes")
                GuideSwitchingPicker()
            }
            VStack(alignment: .leading, spacing: 10) {
                GuideSectionTitle(title: "Vela's Themes", detail: app.settings[.appearanceSwitching] == .fixed ? nil : "Choosing one sets the theme for now. Day and night each keep their own.")
                grid(featured)
            }
            VStack(alignment: .leading, spacing: 10) {
                Button {
                    showsAll.toggle()
                } label: {
                    HStack(spacing: 6) {
                        Text(showsAll ? "Fewer Themes" : "More Themes")
                        Image(systemName: showsAll ? "chevron.up" : "chevron.down")
                            .font(.ui(size: 11, weight: .semibold))
                    }
                    .font(.ui(size: 13, weight: .medium))
                    .touchTargetInset(10)
                }
                .buttonStyle(GuideLinkButtonStyle())
                .touchTargetOutset(10)
                .accessibilityValue(showsAll ? "Shown" : "\(others.count) more")
                if showsAll { grid(others) }
            }
        }
    }

    private func grid(_ themes: [ThemeInfo]) -> some View {
        var config = LayoutSchematicConfig(settings: app.settings)
        config.showMedia = false
        let column = isLargeText ? GridItem(.adaptive(minimum: 280), spacing: 12, alignment: .top)
            : GridItem(.adaptive(minimum: 136, maximum: 200), spacing: 12, alignment: .top)
        return LazyVGrid(columns: [column], spacing: 12) {
            ForEach(themes) { info in
                ThemeCard(
                    info: info,
                    resolved: themeStore.resolvedTheme(for: info),
                    config: config,
                    isCurrent: themeStore.currentInfo?.id == info.id,
                    roles: roles(for: info)
                ) {
                    ThemeFileActions.select(info, settings: app.settings, systemAppearance: themeStore.systemAppearance, isDaytime: themeStore.isDaytime)
                }
            }
        }
    }

    private func roles(for info: ThemeInfo) -> [String] {
        let settings = app.settings
        guard settings[.appearanceSwitching] != .fixed else { return [] }
        let names = GuideSwitchingPicker.roleNames(settings[.appearanceSwitching])
        var roles: [String] = []
        if info.matches(settings[.appearanceDayTheme]) { roles.append(names.day) }
        if info.matches(settings[.appearanceNightTheme]) { roles.append(names.night) }
        return roles
    }
}

/// How the theme switches: stays as chosen, matches the system, or follows
/// the sun, with the day and night themes when it switches.
struct GuideSwitchingPicker: View {
    @Environment(AppModel.self) private var app
    @Environment(\.theme) private var theme

    static let choices: [(value: ThemeSwitching, label: String, symbol: String)] = [
        (.fixed, "Stays as chosen", "circle.lefthalf.filled"),
        (.system, "Matches the system", Platform.isMac ? "macwindow" : "iphone"),
        (.sun, "Sunrise and sunset", "sun.horizon"),
    ]

    /// "Light Mode" and "Dark Mode" with the system; "Day" and "Night"
    /// otherwise.
    static func roleNames(_ switching: ThemeSwitching) -> (day: String, night: String) {
        switching == .system ? ("Light Mode", "Dark Mode") : ("Day", "Night")
    }

    var body: some View {
        @Bindable var settings = app.settings
        let switching = settings[.appearanceSwitching]
        VStack(alignment: .leading, spacing: 10) {
            GuideOptionChips(
                title: "When the theme changes",
                options: Self.choices.map { GuideOption(value: $0.value, label: $0.label, symbol: $0.symbol) },
                selection: Binding(
                    // Set times is Settings' alone: shown as the sun's.
                    get: { switching == .times ? .sun : switching },
                    set: { settings[.appearanceSwitching] = $0 }
                )
            )
            Text(detail(switching))
                .font(.ui(size: 12))
                .foregroundStyle(theme[ThemeKey.chatSecondaryForeground])
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 2)
            if switching != .fixed {
                let names = Self.roleNames(switching)
                SettingsCard {
                    SettingsRow("\(names.day) theme", labelsControl: true, staysBeside: true) {
                        ThemeReferencePicker(key: .appearanceDayTheme, preferredKind: .light, label: "\(names.day) theme")
                    }
                    SettingsRow("\(names.night) theme", labelsControl: true, staysBeside: true) {
                        ThemeReferencePicker(key: .appearanceNightTheme, preferredKind: .dark, label: "\(names.night) theme")
                    }
                }
            }
        }
    }

    private func detail(_ switching: ThemeSwitching) -> String {
        switch switching {
        case .fixed: "One theme, whatever the time or the system's appearance."
        case .system: DayNightSection.detail(for: .system)
        case .sun, .times: "The day theme from sunrise to sunset where you are, and the night theme after. Settings → Appearance can choose the place."
        }
    }
}

/// A choice among a few, as chips that wrap: the chosen one filled, with a
/// checkmark (never by color alone).
struct GuideOption<Value: Hashable>: Identifiable {
    let value: Value
    let label: String
    var symbol: String?
    var id: Value { value }
}

struct GuideOptionChips<Value: Hashable>: View {
    @Environment(\.theme) private var theme
    @Environment(\.increasesContrast) private var increasesContrast
    @CompactWidth private var isCompactWidth
    @LargeText private var isLargeText
    /// The group's name, for VoiceOver.
    let title: String
    let options: [GuideOption<Value>]
    @Binding var selection: Value

    var body: some View {
        // On an iPhone's width, or at the largest text sizes, the chips
        // would go one to a line anyway: a list, as Settings has.
        if isCompactWidth || isLargeText {
            list
        } else {
            chips
        }
    }

    private var list: some View {
        SettingsCard {
            ForEach(options) { option in
                let selected = option.value == selection
                Button {
                    selection = option.value
                } label: {
                    HStack(spacing: 12) {
                        if let symbol = option.symbol {
                            Image(systemName: symbol)
                                .font(.ui(size: 14, weight: .medium))
                                .foregroundStyle(theme[ThemeKey.accentText])
                                .frame(width: Platform.uiSize(22))
                                .accessibilityHidden(true)
                        }
                        Text(option.label)
                            .font(.ui(size: 14, weight: selected ? .semibold : .regular))
                            .foregroundStyle(theme[ThemeKey.settingsForeground])
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Image(systemName: "checkmark")
                            .font(.ui(size: 14, weight: .semibold))
                            .foregroundStyle(theme[ThemeKey.accentText])
                            .opacity(selected ? 1 : 0)
                            .accessibilityHidden(true)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(option.label)
                .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
    }

    private var chips: some View {
        ChipFlowLayout(spacing: 8, lineSpacing: 8, centered: false) {
            ForEach(options) { option in
                let selected = option.value == selection
                Button {
                    selection = option.value
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: selected ? "checkmark" : (option.symbol ?? "circle"))
                            .font(.ui(size: 12, weight: .semibold))
                            .accessibilityHidden(true)
                        Text(option.label)
                            .font(.ui(size: 13, weight: selected ? .semibold : .regular))
                    }
                    .foregroundStyle(selected ? theme[ThemeKey.buttonForeground] : theme[ThemeKey.chatForeground])
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .frame(minHeight: Platform.isMac ? 32 : 44)
                    .background(selected ? theme[ThemeKey.buttonBackground] : theme[ThemeKey.popoverBackground], in: Capsule())
                    .overlay(Capsule().strokeBorder(selected ? .clear : theme[ThemeKey.popoverBorder], lineWidth: ContrastStrength.lineWidth(1, increasesContrast: increasesContrast)))
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(option.label)
                .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
        .devTag("Setup guide choices", tokens: [ThemeKey.buttonBackground, ThemeKey.popoverBackground, ThemeKey.popoverBorder])
    }
}

/// A link-like button in the accent's text color.
struct GuideLinkButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        GuideLinkBody(configuration: configuration)
    }

    private struct GuideLinkBody: View {
        @Environment(\.theme) private var theme
        @Environment(\.underlinesLinks) private var underlinesLinks
        let configuration: ButtonStyleConfiguration
        @State private var isHovered = false

        var body: some View {
            configuration.label
                .foregroundStyle(theme[ThemeKey.accentText])
                .underline(underlinesLinks || isHovered)
                .opacity(configuration.isPressed ? 0.6 : 1)
                .contentShape(Rectangle())
                .onHover { isHovered = $0 }
                .linkPointer()
        }
    }
}

// MARK: - Layout

/// The window layout and the message style, as Settings → Presets' little
/// pictures.
struct GuideLayoutContent: View {
    @Environment(AppModel.self) private var app
    let showsPreview: Bool

    var body: some View {
        let settings = app.settings
        VStack(alignment: .leading, spacing: 20) {
            if showsPreview { GuidePreview(step: .layout) }
            SettingsCard {
                ForEach([PresetAxis.windowLayout, .messageStyle]) { axis in
                    QuickPresetRow(axis: axis, current: settings.currentChoice(for: axis)) { settings.choose($0) }
                }
            }
            GuideFootnote("Settings → Presets and Layout have these, and more.")
        }
    }
}

// MARK: - Text

/// The messages' size and the density.
struct GuideTextContent: View {
    @Environment(AppModel.self) private var app
    let showsPreview: Bool

    var body: some View {
        @Bindable var settings = app.settings
        VStack(alignment: .leading, spacing: 20) {
            if showsPreview { GuidePreview(step: .text) }
            SettingsCard {
                FontSizeRow(size: $settings[.chatFontSize])
                QuickPresetRow(axis: .density, current: settings.currentChoice(for: .density)) { settings.choose($0) }
            }
            GuideFootnote(Self.note)
        }
    }

    static var note: String {
        #if os(macOS)
        "⌘+ and ⌘− change the size any time. Settings → Messages has the font too."
        #else
        "The rest of Vela follows the text size in Settings → Accessibility → Display & Text Size. Settings → Messages has the font too."
        #endif
    }
}

/// A short note under a page's controls.
struct GuideFootnote: View {
    @Environment(\.theme) private var theme
    let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Text(text)
            .font(.ui(size: 12))
            .foregroundStyle(theme[ThemeKey.chatSecondaryForeground])
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 2)
    }
}

// MARK: - Sidebar

/// The sidebar and the panels, for the device: on iPhone, a drawer or a
/// rail (`sidebar.compactStyle`); on iPad, the tree or a rail and channels
/// (`sidebar.wideStyle`), edge to edge or floating (`navigation.panes`);
/// on the Mac, the sidebar or its icon rail and the member list.
struct GuideSidebarContent: View {
    @Environment(AppModel.self) private var app
    @Environment(\.theme) private var theme
    @CompactWidth private var isCompactWidth
    @LargeText private var isLargeText
    let showsPreview: Bool

    var body: some View {
        let settings = app.settings
        let usesSidebar = settings[.navigationStyle] == .sidebar
        VStack(alignment: .leading, spacing: 20) {
            if showsPreview { GuidePreview(step: .sidebar) }
            if !usesSidebar {
                GuideNotice(
                    systemImage: "info.circle",
                    message: "These are for the Sidebar layout. You chose \(settings.currentChoice(for: .windowLayout)?.name ?? "another layout")."
                ) {
                    Button("Use the Sidebar") { settings.choose(.sidebar) }
                        .buttonStyle(ThemedButtonStyle())
                }
            }
            Group {
                switch LayoutSchematic.Device.current {
                case .phone: phone
                case .pad: pad
                case .mac: mac
                }
            }
            .opacity(usesSidebar ? 1 : 0.55)
        }
    }

    // MARK: iPhone

    @ViewBuilder
    private var phone: some View {
        @Bindable var settings = app.settings
        VStack(alignment: .leading, spacing: 10) {
            GuideSectionTitle(title: "Sidebar")
            cards {
                card("Slides In", "Hidden until you swipe right or tap the sidebar button.", selected: settings[.sidebarCompactStyle] == .drawer, device: .phone, set: { settings[.sidebarCompactStyle] = .drawer }) {
                    $0.sidebarCompactStyle = .drawer
                }
                card("Rail", "Your networks' icons stay at the edge. Tap one for its channels.", selected: settings[.sidebarCompactStyle] == .rail, device: .phone, set: { settings[.sidebarCompactStyle] = .rail }) {
                    $0.sidebarCompactStyle = .rail
                }
            }
        }
        SettingsCard {
            SettingsToggle("Sidebar and member buttons", detail: "Off, swipe right for the sidebar and left for the members.", isOn: $settings[.navigationPanelButtons])
        }
    }

    // MARK: iPad

    @ViewBuilder
    private var pad: some View {
        let settings = app.settings
        VStack(alignment: .leading, spacing: 10) {
            GuideSectionTitle(title: "Sidebar")
            cards {
                card("Tree", "The Mac's sidebar: every network with its channels.", selected: settings[.sidebarWideStyle] == .tree, device: .pad, set: { settings[.sidebarWideStyle] = .tree }) {
                    $0.sidebarWideStyle = .tree
                    $0.sidebarCollapsed = false
                }
                card("Rail and Channels", "Your networks' icons in a rail, one network's channels beside it.", selected: settings[.sidebarWideStyle] == .railAndChannels, device: .pad, set: { settings[.sidebarWideStyle] = .railAndChannels }) {
                    $0.sidebarWideStyle = .railAndChannels
                }
            }
        }
        VStack(alignment: .leading, spacing: 10) {
            GuideSectionTitle(title: "Panels")
            cards {
                card("Edge to Edge", "The sidebar and members run from the top of the screen to the bottom.", selected: settings[.navigationPanes] == .edgeToEdge, device: .pad, set: { settings[.navigationPanes] = .edgeToEdge }) {
                    $0.panes = .edgeToEdge
                }
                card("Floating", "Rounded panels, a little in from the edges.", selected: settings[.navigationPanes] == .floating, device: .pad, set: { settings[.navigationPanes] = .floating }) {
                    $0.panes = .floating
                }
            }
        }
    }

    // MARK: Mac

    @ViewBuilder
    private var mac: some View {
        @Bindable var settings = app.settings
        VStack(alignment: .leading, spacing: 10) {
            GuideSectionTitle(title: "Sidebar")
            cards {
                card("Full Sidebar", "Your networks and channels in a list you can resize.", selected: !settings[.sidebarCollapsed], device: .mac, set: { settings[.sidebarCollapsed] = false }) {
                    $0.sidebarCollapsed = false
                }
                card("Icon Rail", "Just your networks' icons. Point at them to see their channels.", selected: settings[.sidebarCollapsed], device: .mac, set: { settings[.sidebarCollapsed] = true }) {
                    $0.sidebarCollapsed = true
                }
            }
        }
        VStack(alignment: .leading, spacing: 10) {
            GuideSectionTitle(title: "Member List")
            cards {
                card("Shown", "The people in a channel, at the right.", selected: settings[.memberListVisible], device: .mac, set: { settings[.memberListVisible] = true }) {
                    $0.memberList = true
                }
                card("Hidden", "More room for messages. ⇧⌘M shows it.", selected: !settings[.memberListVisible], device: .mac, set: { settings[.memberListVisible] = false }) {
                    $0.memberList = false
                }
            }
        }
        SettingsCard {
            SettingsToggle("Unread counts", detail: "The number of unread messages next to each channel.", isOn: $settings[.sidebarShowUnreadCounts])
        }
    }

    // MARK: Pieces

    private func cards<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        let layout = isLargeText
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 12))
        return layout { content() }
    }

    /// A choice with a picture of the window as it would be.
    private func card(
        _ title: String, _ subtitle: String, selected: Bool, device: LayoutSchematic.Device,
        set: @escaping () -> Void, configure: (inout LayoutSchematicConfig) -> Void
    ) -> some View {
        var config = LayoutSchematicConfig(settings: app.settings)
        config.showMedia = false
        config.navigation = .sidebar
        configure(&config)
        return SettingsChoiceCard(title, subtitle: subtitle, isSelected: selected, action: set) {
            LayoutSchematic(config: config, theme: theme, device: device, border: theme[ThemeKey.settingsBorder])
                .frame(maxHeight: device == .phone ? 170 : nil)
        }
        .frame(maxWidth: .infinity)
    }
}

/// A note in the page with a button or two: the notice capsule's colors in
/// a rounded card.
struct GuideNotice<Actions: View>: View {
    @Environment(\.theme) private var theme
    @CompactWidth private var isCompactWidth
    let systemImage: String
    let message: String
    @ViewBuilder var actions: Actions

    var body: some View {
        let layout = isCompactWidth
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 12))
        layout {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: systemImage)
                    .font(.ui(size: 13, weight: .semibold))
                    .foregroundStyle(theme[ThemeKey.accentText])
                    .accessibilityHidden(true)
                Text(message)
                    .font(.ui(size: 13))
                    .foregroundStyle(theme[ThemeKey.popoverForeground])
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            actions
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(theme[ThemeKey.popoverBackground]))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(theme[ThemeKey.popoverBorder]))
        .devTag("Setup guide notice", tokens: [ThemeKey.popoverBackground, ThemeKey.popoverForeground, ThemeKey.popoverBorder])
    }
}

// MARK: - Connect

/// Find Your People, as the welcome screen has it: channels across IRC
/// (joined through Quick Connect), your own network or bouncer, and iCloud
/// for someone who already uses Vela elsewhere. A network added here, or
/// one joined, finishes the page (`SetupGuide.networkAdded()`).
struct GuideConnectContent: View {
    @Environment(AppModel.self) private var app
    @Environment(UIState.self) private var uiState
    @Environment(\.theme) private var theme
    @Environment(\.setupGuideActions) private var actions
    @CompactWidth private var isCompactWidth
    var scroll: ScrollViewProxy?
    var margin: CGFloat = 0
    /// The container's search, when it shows the results itself.
    var shared: ChannelSearchModel?
    /// False when the container shows the results beside the page (Side
    /// by Side): the search and topics only.
    var showsResults = true
    @State private var own: ChannelSearchModel?

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            if let connected = app.sessions.first {
                GuideNotice(systemImage: "checkmark.circle.fill", message: app.sessions.count == 1 ? "You've added \(connected.displayName)." : "You've added \(app.sessions.count) networks.") {
                    EmptyView()
                }
            }
            if let model = shared ?? own {
                if showsResults {
                    WelcomeChannelFinder(model: model, isCompact: isCompactWidth, scroll: scroll, bleed: margin)
                } else {
                    VStack(spacing: 16) {
                        DiscoverSearchBox(model: model)
                        DiscoverTopicChips(model: model)
                    }
                }
            }
            VStack(alignment: .leading, spacing: 10) {
                GuideSectionTitle(title: "Have a Network or Bouncer?", detail: "Connect with its address and your login. A bouncer keeps you in your channels while Vela is closed.")
                Button("Add a Network or Bouncer…") { actions?.addNetwork() }
                    .buttonStyle(ThemedButtonStyle(prominent: (shared ?? own)?.hasRequest != true))
                    .frame(minHeight: Platform.isMac ? nil : 44)
                    .accessibilityHint("Connects to a network or bouncer you know, with its own address and login.")
            }
            if WelcomeSyncOffer.shows(app) {
                VStack(alignment: .leading, spacing: 10) {
                    GuideSectionTitle(title: "Already Use Vela?")
                    WelcomeSyncOffer()
                        .frame(maxWidth: .infinity)
                }
            }
        }
        .onAppear {
            guard shared == nil, own == nil else { return }
            own = uiState.setupGuideSearch(discovery: app.discovery)
        }
    }
}

/// What the guide's pages ask of where the guide is.
struct SetupGuideActions {
    /// Add a Network or Bouncer…: the window's network editor, or the
    /// guide's own sheet's when the guide is a sheet.
    var addNetwork: @MainActor () -> Void
}

extension EnvironmentValues {
    @Entry var setupGuideActions: SetupGuideActions? = nil
}

// MARK: - Finish

/// The last page: the other path, if there's one left, and finishing.
struct GuideDoneContent: View {
    @Environment(AppModel.self) private var app
    @CompactWidth private var isCompactWidth
    @LargeText private var isLargeText
    var stacks = false

    var body: some View {
        let guide = app.setupGuide
        let ending = GuideEnding(guide: guide, hasNetworks: !app.sessions.isEmpty)
        VStack(spacing: 18) {
            if let next = ending.nextPath {
                GuidePathCard(path: next, isDone: false, isWide: false) { guide.begin(next) }
                    .frame(maxWidth: 520)
            }
            Button(ending.finishTitle) { guide.finish() }
                .buttonStyle(GuideProminentButtonStyle(prominent: ending.nextPath == nil))
                .accessibilityHint("Closes the guide. Set Up Vela is in Settings whenever you want it.")
        }
        .frame(maxWidth: .infinity)
    }
}

/// The guide's main buttons: the themed button, at least 44 points tall on
/// iPhone and iPad.
struct GuideProminentButtonStyle: ButtonStyle {
    var prominent = true
    var fillsWidth = false

    func makeBody(configuration: Configuration) -> some View {
        GuideProminentBody(configuration: configuration, prominent: prominent, fillsWidth: fillsWidth)
    }

    private struct GuideProminentBody: View {
        @Environment(\.theme) private var theme
        @Environment(\.isEnabled) private var isEnabled
        let configuration: ButtonStyleConfiguration
        let prominent: Bool
        let fillsWidth: Bool
        @State private var isHovering = false

        var body: some View {
            configuration.label
                .font(.ui(size: 14, weight: .semibold))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 20)
                .padding(.vertical, Platform.isMac ? 7 : 11)
                .frame(minWidth: 96, maxWidth: fillsWidth ? .infinity : nil, minHeight: Platform.isMac ? 30 : 44)
                .foregroundStyle(theme[prominent ? ThemeKey.buttonForeground : ThemeKey.buttonSecondaryForeground])
                .background(
                    RoundedRectangle(cornerRadius: Platform.isMac ? 8 : 12, style: .continuous)
                        .fill(theme[ThemedButtonStyle.fillKey(prominent: prominent, isHovering: isHovering && isEnabled)])
                        .opacity(configuration.isPressed ? 0.8 : 1)
                )
                .opacity(isEnabled ? 1 : 0.45)
                .contentShape(Rectangle())
                .onHover { isHovering = $0 }
                .devTag(
                    prominent ? "Setup guide button (primary)" : "Setup guide button",
                    tokens: [ThemedButtonStyle.fillKey(prominent: prominent, isHovering: isHovering && isEnabled), prominent ? ThemeKey.buttonForeground : ThemeKey.buttonSecondaryForeground]
                )
        }
    }
}
