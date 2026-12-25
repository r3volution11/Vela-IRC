// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

#if os(iOS)
import AppIntents
import SwiftUI
import VelaCore
import VelaTheme

/// Vela's scene on iPhone and iPad. The app target only instantiates this,
/// as the Mac's does its own `VelaScenes` (VelaScenes.swift).
///
/// One window: the selected conversation is the app's, so a second iPad
/// window would show the same one (Info.plist turns multiple scenes off).
/// Settings, the Theme Editor and the rest, windows of their own on the
/// Mac, are sheets in it.
public struct VelaScenes: Scene {
    @State private var app: AppModel
    @State private var themeStore: ThemeStore
    @State private var uiState: UIState
    @State private var services: SceneServices

    /// Makes the app's models and services and registers them with App
    /// Intents, as on the Mac: call it from the app's `init()`.
    public static func prepare(appShortcuts: (any AppShortcutsProvider.Type)? = nil) {
        let shared = AppInstances.shared(appShortcuts: appShortcuts, updater: nil)
        // The app delegate's orientations follow Settings → Layout → Rotate
        // from the first window on.
        RotationLock.settings = shared.app.settings
    }

    /// - Parameter appShortcuts: The app's App Shortcuts, refreshed when
    ///   channels change.
    public init(appShortcuts: (any AppShortcutsProvider.Type)? = nil) {
        let shared = AppInstances.shared(appShortcuts: appShortcuts, updater: nil)
        RotationLock.settings = shared.app.settings
        _app = State(initialValue: shared.app)
        _themeStore = State(initialValue: shared.themeStore)
        _uiState = State(initialValue: shared.uiState)
        _services = State(initialValue: shared.services)
    }

    public var body: some Scene {
        WindowGroup {
            // The Community Terms first, on a fresh install (App Store
            // builds). The scene's phase and appearance are reported either
            // way.
            MobileRootView()
                .communityTermsGate()
                .reportsSystemEvents()
                // Upright or sideways on iPhone, as Settings → Layout → Rotate says.
                .followsRotationLock()
                // vela:// links and universal links (channel links on
                // velairc.app), outside the Community Terms.
                .receivesLinks()
                .velaEnvironment(app: app, themeStore: themeStore, uiState: uiState, services: services, isPrimary: true)
        }
        // The Mac's menus: iPadOS's menu bar, and the same keyboard
        // shortcuts with a keyboard (hold ⌘ for the list).
        .commands {
            VelaCommands(app: app, themeStore: themeStore, uiState: uiState)
            MobileSettingsCommands(uiState: uiState)
        }
    }
}

/// Vela → Settings… (⌘,), which the Mac's Settings scene adds by itself.
private struct MobileSettingsCommands: Commands {
    let uiState: UIState

    var body: some Commands {
        CommandGroup(replacing: .appSettings) {
            Button("Settings…") { uiState.showsSettings = true }
                .keyboardShortcut(",", modifiers: .command)
        }
    }
}
#endif
