// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI
import VelaCore
import VelaFoundation
import VelaTheme

/// The panes of the Settings window, in sidebar order.
enum SettingsPane: String, CaseIterable, Identifiable, Hashable {
    case presets
    case appearance
    case layout
    case messages
    case media
    case accessibility
    case networks
    case notifications
    case intelligence
    case aiProviders
    case aiPrivacy
    case integrations
    case sync
    case updates
    case advanced

    var id: String { rawValue }

    var title: String {
        switch self {
        case .presets: "Presets"
        case .appearance: "Appearance"
        case .layout: "Layout"
        case .messages: "Messages"
        case .media: "Media"
        case .accessibility: "Accessibility"
        case .networks: "Networks"
        case .notifications: "Notifications"
        case .intelligence: "Intelligence"
        case .aiProviders: "AI Providers"
        case .aiPrivacy: "AI Privacy"
        // iPhone and iPad have only Siri, Shortcuts and Spotlight of the
        // Mac's integrations.
        case .integrations: Platform.isMac ? "Integrations" : "Siri & Spotlight"
        case .sync: "iCloud Sync"
        case .updates: "Updates"
        case .advanced: "Advanced"
        }
    }

    var systemImage: String {
        switch self {
        case .presets: "sparkles.rectangle.stack"
        case .appearance: "paintpalette"
        case .layout: "rectangle.split.3x1"
        case .messages: "text.bubble"
        case .media: "photo.on.rectangle.angled"
        case .accessibility: "accessibility"
        case .networks: "network"
        case .notifications: "bell.badge"
        case .intelligence: "apple.intelligence"
        case .aiProviders: "cpu"
        case .aiPrivacy: "hand.raised"
        case .integrations: Platform.isMac ? "puzzlepiece.extension" : "waveform"
        case .sync: "icloud"
        case .updates: "arrow.down.circle"
        case .advanced: "gearshape.2"
        }
    }

    /// Sidebar groups; a gap is drawn between them.
    static let groups: [[SettingsPane]] = [
        [.presets],
        [.appearance, .layout, .messages, .media, .accessibility],
        [.networks, .notifications],
        [.intelligence, .aiProviders, .aiPrivacy, .integrations],
        [.sync, .updates, .advanced],
    ]

    /// Whether this build's Settings has the pane: all of them, but Updates
    /// only where Vela offers its own updates (`AppUpdates.isOffered`), not
    /// in App Store builds, which the App Store updates.
    func isOffered(showsUpdates: Bool) -> Bool {
        self != .updates || showsUpdates
    }

    /// ``groups`` without the panes this build leaves out.
    static func groups(showsUpdates: Bool) -> [[SettingsPane]] {
        groups
            .map { $0.filter { $0.isOffered(showsUpdates: showsUpdates) } }
            .filter { !$0.isEmpty }
    }

    /// The panes of `edition`'s Settings, in sidebar order: no Updates in
    /// App Store builds (iPhone, iPad and the Mac App Store edition).
    static func groups(for edition: AppEdition) -> [[SettingsPane]] {
        groups(showsUpdates: edition.updatesItself)
    }
}

/// The Settings window: a themed pane list on the left and a scrolling,
/// themed content area on the right. Every control writes settings.json
/// immediately, so changes apply live in the main window.
struct SettingsRootView: View {
    @Environment(\.theme) private var theme
    @Environment(UIState.self) private var uiState
    @Environment(AppUpdates.self) private var updates
    @State private var selection: SettingsPane

    private static let paneDefaultsKey = "Vela.settingsPane"

    init(initialPane: SettingsPane? = nil) {
        let saved = UserDefaults.standard.string(forKey: Self.paneDefaultsKey).flatMap(SettingsPane.init(rawValue:))
        _selection = State(initialValue: initialPane ?? saved ?? .presets)
    }

    /// The pane showing: the selection, unless this build leaves it out
    /// (Updates, saved by the direct download, in the Mac App Store
    /// edition: they share their preferences).
    private var shownPane: SettingsPane {
        selection.isOffered(showsUpdates: updates.isOffered) ? selection : .presets
    }

    var body: some View {
        let pane = shownPane
        HStack(spacing: 0) {
            SettingsSidebar(selection: Binding(get: { shownPane }, set: { selection = $0 }), showsUpdates: updates.isOffered)
                .frame(width: 200)
            SettingsHairline(vertical: true)
                .ignoresSafeArea()
            content(pane)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .id(pane)
        }
        .themedWindowBorder()
        .background(theme[ThemeKey.settingsBackground])
        #if os(macOS)
        .background(ThemedWindowConfigurator(theme: theme, title: "\(pane.title) — Vela Settings"))
        #endif
        .frame(minWidth: 720, idealWidth: 820, maxWidth: .infinity, minHeight: 480, idealHeight: 600, maxHeight: .infinity)
        .onChange(of: selection) { _, pane in
            UserDefaults.standard.set(pane.rawValue, forKey: Self.paneDefaultsKey)
        }
        // The palette's "Settings: Search…", the sidebar search and "Show
        // in settings editor" links ask for a pane through shared state.
        // One this build leaves out is ignored.
        .onChange(of: uiState.settingsEditor.requestedPane, initial: true) { _, pane in
            guard let pane else { return }
            if pane.isOffered(showsUpdates: updates.isOffered) { selection = pane }
            uiState.settingsEditor.requestedPane = nil
        }
    }

    private func content(_ pane: SettingsPane) -> some View {
        SettingsPaneView(pane: pane) { pane in selection = pane }
    }
}

/// One Settings pane: in the Mac's Settings window (`SettingsRootView`) and
/// on iPhone and iPad (`MobileSettingsView`).
struct SettingsPaneView: View {
    let pane: SettingsPane
    /// Goes to another pane, for links between panes.
    let navigate: (SettingsPane) -> Void

    var body: some View {
        switch pane {
        case .presets: PresetsPane(navigate: navigate)
        case .appearance: AppearancePane(navigate: navigate)
        case .layout: LayoutPane()
        case .messages: MessagesPane()
        case .media: MediaPane()
        case .accessibility: AccessibilityPane()
        case .networks: NetworksPane()
        case .notifications: NotificationsPane()
        case .intelligence: IntelligencePane(navigate: navigate)
        case .aiProviders: AIProvidersPane(navigate: navigate)
        case .aiPrivacy: AIPrivacyPane(navigate: navigate)
        case .integrations:
            #if os(macOS)
            IntegrationsPane()
            #else
            SiriSpotlightPane()
            #endif
        case .sync: SyncPane()
        case .updates: UpdatesPane()
        case .advanced: AdvancedPane()
        }
    }
}

/// The custom pane list with a search field on top. Arrow keys move the
/// selection when the list has focus.
private struct SettingsSidebar: View {
    @Environment(\.theme) private var theme
    @Environment(UIState.self) private var uiState
    @Binding var selection: SettingsPane
    /// Whether the list has Updates (not in App Store builds).
    let showsUpdates: Bool

    var body: some View {
        let editor = uiState.settingsEditor
        VStack(alignment: .leading, spacing: 12) {
            // Typing searches every setting in Advanced; focus stays here,
            // and Return moves it to the results' search field.
            ThemedSuggestionField(
                text: Binding(get: { editor.query }, set: { editor.searchFromSidebar($0) }),
                placeholder: "Search",
                accessibilityLabel: "Search all settings",
                leadingSystemImage: "magnifyingglass",
                onSubmit: { editor.showInEditor(editor.query) },
                onCancel: {
                    guard !editor.query.isEmpty else { return false }
                    editor.query = ""
                    return true
                }
            )
            .help("Search every setting. Results show in Advanced.")
            .padding(.horizontal, 10)

            // Scrolls when the window is shorter than the list.
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(Array(SettingsPane.groups(showsUpdates: showsUpdates).enumerated()), id: \.offset) { index, group in
                            if index > 0 {
                                Spacer().frame(height: 12)
                            }
                            ForEach(group) { pane in
                                SettingsSidebarItem(pane: pane, isSelected: pane == selection) {
                                    selection = pane
                                }
                                .id(pane)
                            }
                        }
                    }
                    .padding(.horizontal, 10)
                    .accessibilityElement(children: .contain)
                    .accessibilityLabel("Settings sections")
                }
                .scrollIndicators(.never)
                .scrollBounceBehavior(.basedOnSize)
                .focusable()
                .focusEffectDisabled()
                .onKeyPress(.upArrow) { move(by: -1) }
                .onKeyPress(.downArrow) { move(by: 1) }
                .onChange(of: selection) { _, pane in proxy.scrollTo(pane) }
            }
            .frame(maxHeight: .infinity, alignment: .top)
            Text("Vela \(AppModel.displayVersion)")
                .font(.ui(size: 11))
                .foregroundStyle(theme[ThemeKey.settingsSecondaryForeground])
                .padding(.horizontal, 20)
        }
        .background { sectionShortcuts }
        .padding(.top, 14)
        .padding(.bottom, 14)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(theme[ThemeKey.settingsSidebarBackground])
        .devTag("Settings sidebar", tokens: [ThemeKey.settingsSidebarBackground, ThemeKey.settingsSecondaryForeground])
    }

    /// ⌘[ / ⌘]: the previous or next section, wherever the focus is in
    /// Settings, like the arrows in the list.
    private var sectionShortcuts: some View {
        ZStack {
            Button("Previous Section") { _ = move(by: -1) }
                .keyboardShortcut("[", modifiers: .command)
            Button("Next Section") { _ = move(by: 1) }
                .keyboardShortcut("]", modifiers: .command)
        }
        .frame(width: 0, height: 0)
        .opacity(0)
        .accessibilityHidden(true)
    }

    private func move(by offset: Int) -> KeyPress.Result {
        let panes = SettingsPane.groups(showsUpdates: showsUpdates).flatMap { $0 }
        guard let index = panes.firstIndex(of: selection) else { return .ignored }
        let next = min(panes.count - 1, max(0, index + offset))
        selection = panes[next]
        return .handled
    }
}

private struct SettingsSidebarItem: View {
    @Environment(\.theme) private var theme
    let pane: SettingsPane
    let isSelected: Bool
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 9) {
                Image(systemName: pane.systemImage)
                    .font(.ui(size: 13, weight: .medium))
                    .frame(width: 20)
                    .foregroundStyle(isSelected ? theme[ThemeKey.accentForeground] : theme[ThemeKey.accent])
                Text(pane.title)
                    .font(.ui(size: 13, weight: isSelected ? .semibold : .regular))
                    .foregroundStyle(isSelected ? theme[ThemeKey.accentForeground] : theme[ThemeKey.settingsForeground])
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8)
            .frame(height: 30)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(background)
            )
            .devTag(
                "Settings sidebar item",
                tokens: isSelected ? [ThemeKey.accent, ThemeKey.accentForeground] : [ThemeKey.settingsForeground, ThemeKey.accent],
                font: .system(size: 13, weight: isSelected ? .semibold : .regular),
                padding: EdgeInsets(top: 0, leading: 8, bottom: 0, trailing: 8)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .accessibilityLabel(pane.title)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }

    private var background: Color {
        if isSelected { return theme[ThemeKey.accent] }
        if isHovered { return theme[ThemeKey.settingsForeground].opacity(0.07) }
        return .clear
    }
}
