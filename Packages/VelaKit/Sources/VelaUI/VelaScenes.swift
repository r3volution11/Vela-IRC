// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppIntents
#if os(macOS)
import AppKit
#else
import UIKit
#endif
import SwiftUI
import VelaCore
import VelaFoundation
import VelaIntelligence
import VelaIntents
import VelaStore
import VelaTheme

#if os(macOS)
/// All of Vela's scenes. The app target only instantiates this.
public struct VelaScenes: Scene {
    @State private var app: AppModel
    @State private var themeStore: ThemeStore
    @State private var uiState: UIState
    @State private var services: SceneServices
    @State private var siri: SiriSceneSupport
    @State private var recaps: RecapWindowRouter

    /// Makes the app's models and services and registers them with App
    /// Intents (`AppDependencyManager`). Call it from the app's `init()`,
    /// as Apple's App Intents pattern does: Siri and Shortcuts can launch
    /// Vela to run an action, and its dependencies must be registered
    /// before the action runs, not whenever SwiftUI first builds the
    /// scenes. ``init(appShortcuts:updater:)`` reuses what this made.
    ///
    /// - Parameters:
    ///   - appShortcuts: As for ``init(appShortcuts:updater:)``.
    ///   - updater: As for ``init(appShortcuts:updater:)``.
    public static func prepare(appShortcuts: (any AppShortcutsProvider.Type)? = nil, updater: (any AppUpdater)? = nil) {
        _ = AppInstances.shared(appShortcuts: appShortcuts, updater: updater)
    }

    /// - Parameters:
    ///   - appShortcuts: The app's App Shortcuts, refreshed when channels
    ///     change so phrases like "Open #vela in Vela" stay current.
    ///   - updater: The app's updater (Sparkle, in the app target). Without
    ///     one, the About window and Settings say updates aren't set up.
    ///     Only the first call's counts (see ``prepare(appShortcuts:updater:)``).
    public init(appShortcuts: (any AppShortcutsProvider.Type)? = nil, updater: (any AppUpdater)? = nil) {
        // SwiftUI can run this more than once; every run gets the same
        // instances (see `AppInstances`).
        let shared = AppInstances.shared(appShortcuts: appShortcuts, updater: updater)
        _app = State(initialValue: shared.app)
        _themeStore = State(initialValue: shared.themeStore)
        _uiState = State(initialValue: shared.uiState)
        _services = State(initialValue: shared.services)
        _siri = State(initialValue: shared.siri)
        _recaps = State(initialValue: shared.recaps)
    }

    public var body: some Scene {
        Window("Vela", id: WindowID.main) {
            MainWindowView()
                .communityTermsGate()
                // Universal links (channel links on velairc.app), outside
                // the Community Terms.
                .receivesLinks()
                .velaEnvironment(app: app, themeStore: themeStore, uiState: uiState, services: services, isPrimary: true)
                .onAppear { MainWindowLaunch.windowAppeared() }
        }
        .windowStyle(.hiddenTitleBar)
        .windowToolbarStyle(.unified(showsTitle: false))
        .defaultSize(width: 1180, height: 760)
        // The scroll benchmark opens a window of its own.
        .defaultLaunchBehavior(ScrollBenchmark.isActive ? .suppressed : .presented)
        // Always open the main window at launch. Restoring saved window
        // state could otherwise restore "no windows" after a crash or a
        // force quit, leaving Vela running with nothing on screen. When
        // macOS restores saved state at a launch in the background (at
        // login, say), SwiftUI presents nothing, so MainWindowLaunch asks
        // for the window then.
        .restorationBehavior(.disabled)
        .commands {
            VelaCommands(app: app, themeStore: themeStore, uiState: uiState)
            AboutCommands(updates: services.updates)
            ShowRequestCommands(router: siri.showRequests, recaps: recaps)
        }

        Settings {
            SettingsRootView()
                .communityTermsGate()
                .velaEnvironment(app: app, themeStore: themeStore, uiState: uiState, services: services, isPrimary: false)
        }
        .defaultSize(width: 820, height: 600)
        .windowResizability(.contentMinSize)

        Window("Theme Editor", id: WindowID.themeEditor) {
            ThemeEditorView()
                .communityTermsGate()
                .velaEnvironment(app: app, themeStore: themeStore, uiState: uiState, services: services, isPrimary: false)
        }
        .windowStyle(.hiddenTitleBar)
        .windowToolbarStyle(.unified(showsTitle: false))
        .defaultSize(width: 760, height: 680)
        .defaultLaunchBehavior(.suppressed)
        .restorationBehavior(.disabled)

        // Opened after an update (WhatsNewLaunch) and from the Help menu.
        Window("What's New in Vela", id: WindowID.whatsNew) {
            WhatsNewView()
                .velaEnvironment(app: app, themeStore: themeStore, uiState: uiState, services: services, isPrimary: false)
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentMinSize)
        .defaultSize(width: 560, height: 640)
        .defaultLaunchBehavior(.suppressed)
        .restorationBehavior(.disabled)

        // Recaps: one window per Recap, several at once, none restored.
        // Opened from Go → Recap…, the palette, context menus, the Catch me
        // up card and Siri (`RecapActions`, `RecapWindowRouter`).
        WindowGroup("Recap", id: WindowID.recap, for: RecapWindowValue.self) { $value in
            RecapWindowView(value: $value)
                .communityTermsGate()
                .velaEnvironment(app: app, themeStore: themeStore, uiState: uiState, services: services, isPrimary: false)
        }
        .windowStyle(.hiddenTitleBar)
        .windowToolbarStyle(.unified(showsTitle: false))
        .defaultSize(width: 780, height: 820)
        .defaultLaunchBehavior(.suppressed)
        .restorationBehavior(.disabled)
        .commandsRemoved()
        // A vela:// link never opens a Recap window by itself (an empty
        // one, with no Recap); links go to LinkEventHandler.
        .handlesExternalEvents(matching: [])

        // A network's channels (All Channels on …): one window per network.
        WindowGroup("Channels", id: WindowID.channelList, for: UUID.self) { $networkID in
            if let networkID {
                NetworkChannelsView(networkID: networkID)
                    .communityTermsGate()
                    .velaEnvironment(app: app, themeStore: themeStore, uiState: uiState, services: services, isPrimary: false)
            }
        }
        .windowStyle(.hiddenTitleBar)
        .windowToolbarStyle(.unified(showsTitle: false))
        .defaultSize(width: 1000, height: 700)
        .defaultLaunchBehavior(.suppressed)
        .restorationBehavior(.disabled)
        .commandsRemoved()
        .handlesExternalEvents(matching: [])

        // Vela → About Vela, in place of the standard About panel.
        Window("About Vela", id: WindowID.about) {
            AboutView()
                .velaEnvironment(app: app, themeStore: themeStore, uiState: uiState, services: services, isPrimary: false)
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentSize)
        .defaultPosition(.center)
        .defaultLaunchBehavior(.suppressed)
        .restorationBehavior(.disabled)
    }
}
#endif

public enum WindowID {
    public static let main = "main"
    public static let themeEditor = "theme-editor"
    public static let whatsNew = "whats-new"
    public static let about = "about"
    public static let recap = "recap"
    public static let channelList = "channel-list"
}

extension View {
    /// Injects the shared models, the resolved theme and the chat style.
    func velaEnvironment(app: AppModel, themeStore: ThemeStore, uiState: UIState, services: SceneServices, isPrimary: Bool) -> some View {
        modifier(VelaEnvironmentModifier(app: app, themeStore: themeStore, uiState: uiState, services: services, isPrimary: isPrimary))
    }
}

/// The app's models and services: one set per process, made by the first
/// `VelaScenes.init`. SwiftUI may initialize the scene more than once (it
/// keeps the first `@State` values); later inits reuse these instead of
/// making a second `AppModel` that Siri, Shortcuts and Spotlight would be
/// handed through their dependencies while the window shows the first.
@MainActor
final class AppInstances {
    let app: AppModel
    let themeStore: ThemeStore
    let uiState: UIState
    let services: SceneServices
    let siri: SiriSceneSupport
    /// Opens Recap windows asked for by Siri, Shortcuts and AppKit menus.
    let recaps: RecapWindowRouter
    #if os(macOS)
    /// Shows the chosen Dock icon (`appearance.appIcon`) and the offline
    /// mark. Snapshot runs leave the Dock alone.
    let dockIcon: DockIconController?
    #endif
    /// vela:// links, AppleScript and Spotlight search (kept alive here).
    let automation: VelaAutomation
    let automationPresenter: AutomationPresenterBridge
    let links: LinkEventHandler

    private static var current: AppInstances?

    static func shared(appShortcuts: (any AppShortcutsProvider.Type)?, updater: (any AppUpdater)?) -> AppInstances {
        if let current { return current }
        let instances = AppInstances(appShortcuts: appShortcuts, updater: updater)
        current = instances
        return instances
    }

    private init(appShortcuts: (any AppShortcutsProvider.Type)?, updater: (any AppUpdater)?) {
        // Vela opens no documents. Without this, AppKit treats launch
        // arguments such as the "Lighter" in `--theme Lighter` as files to
        // open, and a launch that opens files skips the main window.
        UserDefaults.standard.register(defaults: ["NSTreatUnknownArgumentsAsOpen": "NO"])
        #if os(macOS)
        // One main window, never in window tabs. This also keeps AppKit's
        // View → Show Tab Bar items out of the menus, so they can't clash
        // with Reopen Closed Channel (⇧⌘T).
        NSWindow.allowsAutomaticWindowTabbing = false
        #endif
        let arguments = ProcessInfo.processInfo.arguments
        let demo = UserDefaults.standard.bool(forKey: "VelaDemoMode") || arguments.contains("--demo")
        // The scroll benchmark's media comes from local stand-ins, and the
        // demo's from the files bundled with it (`DemoMedia`), set up before
        // anything can fetch. --demo-moon-today: its moon GIF holds the real
        // Moon's phase, for stills, and --demo-moon-date 2026-12-31 that
        // day's (`DemoMoon`).
        if ScrollBenchmark.isActive {
            ScrollBenchmark.prepareMedia()
        } else if demo {
            DemoMedia.install(holdingTheMoon: arguments.contains(DemoMoon.argument), moonDay: DemoMoon.day(from: arguments))
        }
        // --demo-clock 9:41: the demo reads as if it's 9:41 today. Set
        // before its content is made, which counts back from it.
        if demo, let time = DemoArguments.clock(from: arguments) { DemoClock.start(at: time) }
        // --no-networks: the welcome screen of a first launch; --no-selection:
        // the demo's networks with nothing open ("Pick a conversation");
        // --demo-busy: more networks and channels than fit.
        let app = demo
            ? AppModel.demo(
                networks: !arguments.contains("--no-networks"),
                selectsChannel: !arguments.contains("--no-selection"),
                busy: DemoArguments.isBusy(arguments)
            )
            : AppModel.live()
        if demo {
            DemoArguments.apply(arguments, to: app.settings)
            DemoArguments.joinChannels(from: arguments, in: app)
            DemoArguments.selectBuffer(from: arguments, in: app)
            // --format-samples: a notice and a long nick in it, for the
            // custom layout's pictures.
            if arguments.contains("--format-samples") { app.addFormatSamplesForDemo() }
            // --columns-samples: a long nick and a join near the end, for
            // Columns' pictures on small screens.
            if arguments.contains("--columns-samples") { app.addColumnsSamplesForDemo() }
            DemoArguments.applyTiles(from: arguments, to: app)
            // --icloud: iCloud sync available, with a temporary folder
            // standing in for iCloud Drive (the welcome screen's offer,
            // Settings → iCloud Sync).
            if arguments.contains("--icloud") { app.enableDemoCloudSync() }
            #if DEBUG
            // --demo-notification 12 (Vela Dev only): a mention in #media
            // after 12 seconds, notified through the system, which demo
            // mode otherwise never does (`NotificationTapTests`).
            if let index = arguments.firstIndex(of: "--demo-notification"), arguments.indices.contains(index + 1),
               let seconds = Double(arguments[index + 1]) {
                app.deliverDemoMention(in: "#media", after: seconds)
            }
            // --demo-history 1000 (Vela Dev only): #vela with that many
            // older lines, for clips and measures of what a restyle costs
            // in a channel with history (the window sizes').
            if let index = arguments.firstIndex(of: "--demo-history"), arguments.indices.contains(index + 1),
               let count = Int(arguments[index + 1]), count > 0,
               let session = app.sessions.first(where: { $0.displayName == "Libera.Chat" }),
               let vela = session.buffer(named: "#vela") {
                ScrollBenchmarkContent.addHistory(count, to: vela, selfNick: session.nick)
            }
            #endif
        }
        if ScrollBenchmark.isActive { ScrollBenchmark.prepare(app) }
        // Demo runs (screenshots, UI work) get their own temporary Themes
        // folder, so they never show or change the real one.
        let themeStore = ThemeStore(userThemesDirectory: demo ? DemoArguments.themesDirectory(for: arguments) : AppPaths.themesDirectory)
        let uiState = UIState()
        // Fit layouts to the window, as the settings say, before anything
        // is measured (`VelaEnvironmentModifier` follows it from here).
        uiState.windowSizes.setFits(app.settings[.navigationFitToWindowSize])
        // A request for "the message box" is for the active tile's.
        uiState.followActiveTile(of: app)
        // Already Use Vela?'s Sync with iCloud: once the networks are here,
        // a capsule says where they came from.
        app.firstLaunchSync.onArrival = { [uiState] in AlreadyUseVelaPage.announceArrival(uiState: uiState) }
        if demo {
            // --discover: Discover in place of the conversation;
            // --find-channels: the Find Channels sheet (an iPhone or iPad
            // window; the Mac's snapshot draws the sheet on its own).
            if arguments.contains("--discover") { DiscoverActions.show(app: app, uiState: uiState) }
            if arguments.contains("--find-channels"), let first = app.discovery.searchableSessions.first {
                uiState.joinChannelNetwork = first.id
            }
            // --topic <id>: the welcome screen or Discover starts on that
            // topic; --quick-connect <channel>: Quick Connect over them.
            uiState.demoTopic = DemoArguments.topic(from: arguments)
            // --welcome-search rust: the welcome screen's search, typed.
            uiState.demoSearch = DemoArguments.welcomeSearch(from: arguments)
            // --nick-taken: Libera.Chat asking for another nickname.
            if arguments.contains("--nick-taken") { app.showNickRequestForDemo(selectsConsole: !arguments.contains("--select")) }
            // --history-kept: Vela kept this device's chat history as it
            // updated, so the main window's card about it comes once the
            // launch settles. (--setup-guide-offer brings Set Up Vela's.)
            if arguments.contains("--history-kept") {
                app.launchRecord.recordEvent(HistorySaveMigration.keptHistoryEvent, version: AppModel.appVersion)
                app.settings[.historySave] = true
            }
            uiState.demoQuickConnect = DemoArguments.quickConnectChannel(from: arguments)
            uiState.demoQuickConnectShowsLogin = DemoArguments.quickConnectShowsLogin(from: arguments)
            // --format-editor: the custom layout's format editor, opened by
            // Settings → Messages (with --settings-pane messages).
            uiState.demoFormatEditor = DemoArguments.opensFormatEditor(from: arguments)
            // --palette buffers: Go to Conversation open over the window;
            // --palette commands: Search or Commands on its commands (⇧⌘P);
            // --command-field <text>: Search or Commands with <text> typed.
            switch DemoArguments.commandPalette(from: arguments) {
            case .commands: CommandField.open(.commands, uiState: uiState)
            case let mode: uiState.commandPalette = mode
            }
            if let text = DemoArguments.commandFieldText(from: arguments) {
                CommandField.open(text: text, uiState: uiState)
            }
            // --tile-drag "#macdev" --tile-drag-point 900,300: that
            // conversation dragged onto the tiles, the pointer there.
            if let (buffer, point) = DemoArguments.tileDrag(from: arguments, in: app) {
                uiState.tileDrag.begin(buffer.id, at: point)
            }
            // --find <text> [--find-current <n>]: Find in Conversation open
            // with <text> typed, on its nth match.
            if let find = DemoArguments.conversationFind(from: arguments), let bufferID = app.selectedBufferID {
                uiState.startConversationFind(bufferID: bufferID, text: find.text, match: find.current - 1)
            }
        }
        #if os(iOS)
        if demo {
            if let network = DemoArguments.channelListNetwork(from: arguments, in: app) {
                uiState.channelList = ChannelListPresentation(networkID: network)
            }
            uiState.compactPanel = DemoArguments.compactPanel(from: arguments)
            uiState.showsTabOverview = arguments.contains("--tab-overview")
            if arguments.contains("--add-network") { uiState.networkEditor = .new }
            // --recap: the open conversation's Recap, as its log (no Apple
            // Intelligence needed), in its sheet; --recap-place,
            // --recap-span, --recap-person and --recap-output summary as on
            // the Mac (the demo's summaries are canned).
            if arguments.contains("--recap"), app.selectedBufferID != nil {
                uiState.recap = RecapPresentation(value: RecapWindowValue(scope: SnapshotSupport.recapScope(app: app, defaultOutput: .log)))
            }
            if arguments.contains("--add-bouncer") { uiState.networkEditor = .newBouncer }
            // --whats-new: What's New's sheet (--whats-new-frame: stills of
            // its clips).
            if arguments.contains("--whats-new") { uiState.showsWhatsNew = true }
            if let pane = DemoArguments.settingsPane(from: arguments) {
                uiState.settingsEditor.requestedPane = pane
                uiState.showsSettings = true
                if let section = DemoArguments.settingsSection(from: arguments) {
                    uiState.settingsSectionReveal = SettingsReveal(pane: pane, section: section)
                }
            }
        }
        #endif
        // Demo runs, the scroll benchmark and snapshots never go online
        // for updates: they get a stand-in that says Vela is up to date.
        // App Store builds (iPhone, iPad and the Mac App Store edition)
        // have no updater at all, whatever the app target passed: the App
        // Store updates them.
        let edition = AppEdition.current
        let automated = demo || SnapshotSupport.isActive || ScrollBenchmark.isActive
        // Set Up Vela opens by itself at a first launch (in demo mode, on
        // --setup-guide <page>); never in screenshot, benchmark or test runs.
        SetupGuideLaunch.prepare(app: app, arguments: arguments, isAutomated: WhatsNewLaunch.isSuppressed(isDemo: automated, arguments: arguments))
        let appUpdater: any AppUpdater = if !edition.updatesItself {
            DisabledUpdater(reason: .appStore)
        } else if automated {
            DemoUpdater()
        } else {
            updater ?? DisabledUpdater(reason: .notConfigured)
        }
        let updates = AppUpdates(updater: appUpdater)
        // App Store builds show the Community Terms first, once per device;
        // demo, screenshot and test runs only with --community-terms.
        let communityTerms = CommunityTermsGate.launch(
            edition: edition,
            arguments: arguments,
            isAutomated: WhatsNewLaunch.isSuppressed(isDemo: automated, arguments: arguments)
        )
        let services = SceneServices(
            intelligence: demo ? DemoArguments.intelligence(for: arguments, settings: app.settings) : .live(settings: app.settings),
            updates: updates,
            communityTerms: communityTerms
        )
        // Siri, Shortcuts and Spotlight run App Intents in this process;
        // they reach the same model and services through dependencies,
        // registered here once, from the app's init (`VelaScenes.prepare`).
        AppDependencyManager.shared.add(dependency: app)
        AppDependencyManager.shared.add(dependency: services.intelligence)
        #if os(macOS)
        if SnapshotSupport.isActive {
            SnapshotSupport.scheduleOffscreenCapture(app: app, themeStore: themeStore, uiState: uiState, services: services)
        } else if ScrollBenchmark.isActive {
            ScrollBenchmark.schedule(app: app, themeStore: themeStore, uiState: uiState, services: services)
        }
        #else
        if ScrollBenchmark.isActive {
            ScrollBenchmark.schedule(app: app, themeStore: themeStore, uiState: uiState, services: services)
        }
        #endif
        self.app = app
        self.themeStore = themeStore
        self.uiState = uiState
        self.services = services
        self.siri = SiriSceneSupport(app: app, uiState: uiState, appShortcuts: appShortcuts)
        #if os(macOS)
        // The main window opens at every launch, even when macOS starts Vela
        // in the background with saved window state (at login, say).
        MainWindowLaunch.install(isSuppressed: ScrollBenchmark.isActive || SnapshotSupport.isActive)
        #endif
        let recaps = RecapWindowRouter(intelligence: services.intelligence)
        RecapWindowRouter.shared = recaps
        self.recaps = recaps
        // vela:// links, AppleScript and Spotlight's search: one automation
        // layer over the model, and the window's half of it. Demo runs for
        // automation tests (--no-activate) never take the focus, or ask for
        // attention.
        if demo && arguments.contains("--no-activate") { AppActivation.suppress() }
        let automation = VelaAutomation(app: app, services: services.intelligence)
        let presenter = AutomationPresenterBridge(uiState: uiState)
        automation.presenter = presenter
        self.automationPresenter = presenter
        #if os(macOS)
        ScriptingSupport.register(automation)
        #endif
        AppDependencyManager.shared.add(dependency: automation)
        let links = LinkEventHandler(router: VelaLinkRouter(automation: automation))
        links.install()
        LinkEventHandler.shared = links
        self.links = links
        // --open-url <url>: a link followed as Vela starts, the way every
        // link goes (UI tests and screenshots of what a link opens).
        if let url = LinkEventHandler.launchURL(from: arguments) { links.open(url) }
        self.automation = automation
        #if DEBUG && os(macOS)
        // Vela Dev, demo mode: --automation-self-test and --link-self-test (DevTools).
        AutomationSelfTest.scheduleIfAsked(app: app, uiState: uiState)
        WindowLiveCheck.scheduleIfAsked(app: app)
        #endif
        #if DEBUG
        // Vela Dev: --show-touches draws touches, clicks and the keys
        // pressed over the windows, for recordings (DevTools).
        ShowTouches.installIfAsked(arguments: arguments)
        #endif
        // Applies updates.checkAutomatically and updates.installAutomatically,
        // then starts the updater (nothing for Vela Dev or a stand-in).
        if !automated {
            updates.start(settings: app.settings)
        }
        #if os(macOS)
        if SnapshotSupport.isActive {
            dockIcon = nil
        } else {
            let dockIcon = DockIconController(settings: app.settings, isOffline: { [weak app] in app?.showsOfflineMark ?? false })
            dockIcon.start()
            self.dockIcon = dockIcon
        }
        #endif
    }
}

/// App-wide services shared by every scene, beyond the core models.
@MainActor
final class SceneServices {
    let intelligence: IntelligenceServices
    let translations = TranslationStore()
    /// The updater, for the About window, Settings → Updates, the Vela
    /// menu and the palette.
    let updates: AppUpdates
    /// The Community Terms at first launch (App Store builds): the windows
    /// show them in place of their content, and Vela starts once they're
    /// agreed to. Never showing, unless given.
    let communityTerms: CommunityTermsGate

    init(
        intelligence: IntelligenceServices,
        updates: AppUpdates = AppUpdates(updater: DemoUpdater()),
        communityTerms: CommunityTermsGate = CommunityTermsGate(isShowing: false, savesAgreement: false)
    ) {
        self.intelligence = intelligence
        self.updates = updates
        self.communityTerms = communityTerms
    }
}

private struct VelaEnvironmentModifier: ViewModifier {
    let app: AppModel
    let themeStore: ThemeStore
    let uiState: UIState
    let services: SceneServices
    let isPrimary: Bool

    /// Bumped when macOS's locale changes (such as the 24-hour time switch
    /// in System Settings), so the chat style re-resolves a System clock.
    @State private var localeRevision = 0
    @Environment(\.openWindow) private var openWindow
    /// iOS's text size (Dynamic Type), which sizes chat there.
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    /// The system's accessibility settings, which Settings → Accessibility
    /// can override (`AccessibilityPreferences`). The only reads of these:
    /// views read `\.reducesMotion` and `\.differentiatesWithoutColor`.
    @Environment(\.accessibilityReduceMotion) private var systemReducesMotion
    @Environment(\.accessibilityDifferentiateWithoutColor) private var systemDifferentiatesWithoutColor

    /// Increase Contrast comes from the theme store (the theme in use, and
    /// the system's setting as `SystemContrast` reports it), not the
    /// environment, where Vela's forced window appearance hides it.
    private var accessibility: AccessibilityPreferences {
        AccessibilityPreferences(
            settings: app.settings,
            systemReducesMotion: systemReducesMotion,
            systemDifferentiatesWithoutColor: systemDifferentiatesWithoutColor,
            increasesContrast: AccessibilityPreferences.increasesContrast(themeStore: themeStore)
        )
    }

    private var chatStyle: ChatStyle {
        #if os(macOS)
        let style = ChatStyle(settings: app.settings, windowSizes: uiState.windowSizes.isActive)
        #else
        let style = ChatStyle(settings: app.settings, textScale: ChatStyle.touchTextScale(for: dynamicTypeSize), windowSizes: uiState.windowSizes.isActive)
        #endif
        // The main window's layout for its size, where one is chosen for
        // it (`ShownWindowLayout`); Settings and the other windows show the
        // person's own. Then, where tabs in the title bar don't fit, the
        // layout they give way to (`TitleBarFallback`), for every view in
        // the window.
        let sizes = uiState.windowSizes
        let sized = isPrimary && sizes.isActive ? style.applyingWindowLayout(sizes.window) : style
        return sized.applyingTitleBarFallback(app.settings[.tabsTitleBarFallback], isActive: uiState.titleBarFit.isActive)
    }

    /// The current theme, with shades for people sharing a nick color in a
    /// channel when they're chosen (`chat.nickColorSource`).
    private var theme: ResolvedTheme {
        var theme = themeStore.current
        theme.usesNickShades = app.settings[.chatNickColorSource] == .themeAndShades
        return theme
    }

    func body(content: Content) -> some View {
        let theme = self.theme
        let _ = localeRevision  // Re-run body (and rebuild ChatStyle) when it changes.
        content
            #if DEBUG && os(macOS)
            // Vela Dev's developer tools (Developer menu); not in release builds.
            .devToolsHost(isPrimary: isPrimary)
            #endif
            .environment(app)
            .environment(themeStore)
            .environment(uiState)
            .environment(services.intelligence)
            .environment(services.translations)
            .environment(services.updates)
            .environment(services.communityTerms)
            .environment(\.theme, theme)
            .environment(\.chatStyle, chatStyle)
            // Snow in December, and the like (`appearance.celebrateHolidays`).
            .environment(\.holidayTouches, HolidayTouch.shown(
                today: app.holidays.touches, celebrates: app.settings[.appearanceCelebrateHolidays], santaNow: SantaOptions.fliesNow
            ))
            .environment(\.santaFlights, app.santaFlights)
            .accessibilityPreferences(accessibility)
            .onReceive(
                NotificationCenter.default.publisher(for: NSLocale.currentLocaleDidChangeNotification)
                    .receive(on: DispatchQueue.main)
            ) { _ in
                localeRevision &+= 1
            }
            .tint(theme[ThemeKey.accent])
            #if os(macOS)
            .preferredColorScheme(theme.kind == .dark ? .dark : .light)
            #else
            // On the window, not the scene, so the scene still tells
            // `SystemAppearance` what the system's setting is
            // (`reportsSystemEvents()`).
            .windowInterfaceStyle(theme.kind == .dark ? .dark : .light)
            #endif
            .onChange(of: ThemeSettings(settings: app.settings), initial: true) { _, newValue in
                themeStore.settings = newValue
            }
            // Fit layouts to the window, live: the window's sizes, and with
            // them its chat style (`chatStyle` reads them), change in one
            // transaction.
            .onChange(of: app.settings[.navigationFitToWindowSize], initial: true) { _, fits in
                uiState.windowSizes.setFits(fits)
            }
            // Day or night, for themes that switch at sunrise and sunset or
            // at set times.
            .onChange(of: app.daylight.isDaytime, initial: true) { _, isDaytime in
                themeStore.updateDaytime(isDaytime)
            }
            .onReceive(SystemContrast.changes) { _ in
                themeStore.updateSystemIncreasesContrast(SystemContrast.isIncreased)
            }
            .task {
                // For code outside a view (`Platform.accessibility`).
                Platform.accessibilitySettings = app.settings
                Platform.accessibilityThemeStore = themeStore
                // Day and night start with whichever window opens first
                // (Settings can open alone); starting again does nothing.
                themeStore.updateSystemIncreasesContrast(SystemContrast.isIncreased)
                // Switches nobody made in the moment fade in.
                themeStore.automaticChange = { apply in ThemeTransition.fade(apply) }
                app.daylight.start()
                app.holidays.start()
                guard isPrimary else { return }
                themeStore.start()
                // App Store builds start (restore networks and connect) only
                // once the Community Terms are agreed to; at once otherwise.
                guard await services.communityTerms.waitUntilAgreed() else { return }
                app.start()
                ShowRequestRouter.shared?.installIfNeeded(openWindow)
                await WhatsNewLaunch.openIfNeeded(app: app) { [openWindow, uiState] in
                    WhatsNewPresenter.open(openWindow: openWindow, uiState: uiState)
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: Platform.willTerminateNotification)) { _ in
                guard isPrimary else { return }
                app.prepareForTermination()
            }
    }
}

// MARK: - Siri, Shortcuts and Spotlight

/// Siri, Shortcuts and Spotlight support for the app's lifetime.
@MainActor
final class SiriSceneSupport {
    let showRequests: ShowRequestRouter
    let integration: SiriIntegration

    /// Refreshes the parameters (channel names) of `provider`'s phrases.
    private static func refresher<Provider: AppShortcutsProvider>(for provider: Provider.Type) -> @MainActor () -> Void {
        { Provider.updateAppShortcutParameters() }
    }

    /// Made once per process (by `AppInstances`), so it starts right away.
    init(app: AppModel, uiState: UIState, appShortcuts: (any AppShortcutsProvider.Type)?) {
        showRequests = ShowRequestRouter(app: app, uiState: uiState)
        integration = SiriIntegration(app: app, refreshAppShortcuts: appShortcuts.map { Self.refresher(for: $0) })
        ShowRequestRouter.shared = showRequests
        showRequests.start()
        integration.start()
    }
}

/// Brings a buffer on screen when Siri, Shortcuts or Spotlight ask
/// (`AppModel.showRequest`): selects it, puts any draft in its composer,
/// activates Vela and opens the main window if it was closed. Lives as long
/// as the app, so it works with no window open.
@MainActor
final class ShowRequestRouter {
    private let app: AppModel
    private let uiState: UIState
    private var openWindow: OpenWindowAction?
    private var handled: UUID?

    /// The router of the running app.
    static weak var shared: ShowRequestRouter?

    init(app: AppModel, uiState: UIState) {
        self.app = app
        self.uiState = uiState
    }

    func start() {
        observe()
    }

    /// Captured from an environment that outlives the main window (the
    /// menu bar's commands).
    func install(_ action: OpenWindowAction) {
        openWindow = action
    }

    /// A fallback from the main window, if the menu bar's hasn't arrived.
    func installIfNeeded(_ action: OpenWindowAction) {
        if openWindow == nil { openWindow = action }
    }

    private func observe() {
        withObservationTracking {
            _ = app.showRequest
        } onChange: { [weak self] in
            // Runs before the change lands; act on it right after.
            Task { @MainActor in
                self?.handle()
                self?.observe()
            }
        }
    }

    private func handle() {
        guard let request = app.showRequest, request.id != handled else { return }
        handled = request.id
        if let draft = request.draft {
            // A link's or a script's text goes after what you were typing;
            // never into a command you're typing.
            if let text = ShowRequest.composerText(existing: uiState.drafts[request.bufferID], draft: draft, appending: request.appendsDraft) {
                uiState.drafts[request.bufferID] = text
            } else {
                uiState.automationNotice = AutomationNotice(message: "The text wasn't added: you're typing a command in that message box.")
            }
        }
        // Select first: the window shows the selection when it opens.
        app.select(bufferID: request.bufferID)
        bringForward()
        if let line = request.line, let target = app.lookup(request.bufferID) {
            MessageJump.jump(to: line, in: target.buffer, session: target.session, uiState: uiState)
        } else {
            uiState.focusInput()
        }
    }

    /// Activates Vela and opens the main window, or brings it forward if
    /// it's open.
    func bringForward() {
        AppActivation.activate()
        // iPhone and iPad have the one window, already in front.
        #if os(macOS)
        openWindow?(id: WindowID.main)
        #endif
    }
}

/// Hands the menu bar's `openWindow` to the show-request router. The menu
/// bar exists even when every window is closed.
private struct ShowRequestCommands: Commands {
    let router: ShowRequestRouter
    let recaps: RecapWindowRouter

    var body: some Commands {
        CommandGroup(after: .windowArrangement) {
            OpenWindowBridge(router: router, recaps: recaps)
        }
    }
}

private struct OpenWindowBridge: View {
    @Environment(\.openWindow) private var openWindow
    let router: ShowRequestRouter
    let recaps: RecapWindowRouter

    var body: some View {
        let _ = router.install(openWindow)
        let _ = recaps.install(openWindow)
        EmptyView()
    }
}
