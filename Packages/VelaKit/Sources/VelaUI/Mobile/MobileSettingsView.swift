// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

#if os(iOS)
import SwiftUI
import VelaCore
import VelaFoundation
import VelaTheme

/// Settings on iPhone and iPad: a list of the panes, each opening the
/// same pane the Mac's Settings window shows (`SettingsPaneView`).
struct MobileSettingsView: View {
    @Environment(AppModel.self) private var app
    @Environment(UIState.self) private var uiState
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss
    @State private var path: [SettingsPane] = []

    /// The Mac's groups, less Updates (the App Store updates Vela), as in
    /// the Mac App Store edition. Integrations is Siri & Spotlight here.
    static let groups: [[SettingsPane]] = SettingsPane.groups(for: .appStore)

    var body: some View {
        NavigationStack(path: $path) {
            List {
                // The setup guide, over the app's window (Settings closes).
                Section {
                    Button {
                        SetupGuideLaunch.open(.setUp, app: app, uiState: uiState)
                    } label: {
                        Label("Set Up Vela…", systemImage: "sparkles")
                            .foregroundStyle(theme[ThemeKey.settingsForeground])
                    }
                    .listRowBackground(theme[ThemeKey.settingsSidebarBackground])
                    .accessibilityHint("Choose a nickname, then customize the appearance: the theme, the layout, the text size and the sidebar, a page at a time.")
                    Button {
                        SetupGuideLaunch.open(.look, app: app, uiState: uiState)
                    } label: {
                        Label("Customize Appearance…", systemImage: "circle.lefthalf.filled")
                            .foregroundStyle(theme[ThemeKey.settingsForeground])
                    }
                    .listRowBackground(theme[ThemeKey.settingsSidebarBackground])
                    .accessibilityHint("The theme, the layout, the text size and the sidebar, a page at a time.")
                }
                ForEach(Array(Self.groups.enumerated()), id: \.offset) { _, group in
                    Section {
                        ForEach(group) { pane in
                            NavigationLink(value: pane) {
                                Label(pane.title, systemImage: pane.systemImage)
                                    .foregroundStyle(theme[ThemeKey.settingsForeground])
                            }
                            .listRowBackground(theme[ThemeKey.settingsSidebarBackground])
                        }
                    }
                }
                Section {
                    NavigationLink {
                        ScrollView { AboutView().rebuildsForTextSize() }
                            .background(theme[ThemeKey.settingsBackground])
                            .navigationTitle("About Vela")
                            .navigationBarTitleDisplayMode(.inline)
                    } label: {
                        Label("About Vela", systemImage: "info.circle")
                            .foregroundStyle(theme[ThemeKey.settingsForeground])
                    }
                    .listRowBackground(theme[ThemeKey.settingsSidebarBackground])
                } footer: {
                    Text("Vela \(AppModel.displayVersion)")
                        .font(.footnote)
                        .foregroundStyle(theme[ThemeKey.settingsSecondaryForeground])
                }
            }
            .scrollContentBackground(.hidden)
            .background(theme[ThemeKey.settingsBackground])
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: SettingsPane.self) { pane in
                // A sheet, outside the window `MobileRootView` lays out
                // again for a new text size: the pane follows it here, and
                // stays open.
                SettingsPaneView(pane: pane) { path.append($0) }
                    .rebuildsForTextSize()
                    .background(theme[ThemeKey.settingsBackground])
                    .navigationTitle(pane.title)
                    .navigationBarTitleDisplayMode(.inline)
            }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        // The keys are Settings' while it's open: its shortcuts, such as
        // Advanced's ⌘F, work, and nothing typed goes in behind it.
        .takesKeysFromBehind()
        // What's New, from About, over Settings.
        .sheet(isPresented: Binding(
            get: { uiState.showsWhatsNew },
            set: { uiState.showsWhatsNew = $0 }
        )) {
            WhatsNewView()
                .sheetCorners()
                .takesKeysFromBehind()
        }
        // The palette's "Settings: Search…" and links into Settings ask for
        // a pane through shared state, as on the Mac.
        .onChange(of: uiState.settingsEditor.requestedPane, initial: true) { _, pane in
            guard let pane else { return }
            // Never Updates, which isn't here.
            if pane.isOffered(showsUpdates: false) { path = [pane] }
            uiState.settingsEditor.requestedPane = nil
        }
    }
}
#endif
