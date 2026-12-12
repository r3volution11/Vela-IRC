// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI
import VelaCore
import VelaFoundation
import VelaStore
import VelaTheme

/// Where the setup guide shows and when it starts.
@MainActor
enum SetupGuideLaunch {
    /// As Vela starts: the guide opens by itself on a first launch (no
    /// networks, never finished or put off on this device). Demo mode opens
    /// it only on `--setup-guide <page>`, and shows the upgrade offer on
    /// `--setup-guide-offer`; screenshot, benchmark and test runs never.
    static func prepare(app: AppModel, arguments: [String], isAutomated: Bool) {
        if app.isDemo {
            if let step = SetupGuideDesign.demoStep(from: arguments) { app.setupGuide.open(at: step) }
            if arguments.contains("--setup-guide-offer") { app.setupGuide.showUpgradeOfferForDemo() }
            return
        }
        guard !isAutomated else { return }
        app.setupGuide.startAtLaunch(hasNetworks: !app.networkStore.networks.isEmpty)
    }

    /// Set Up Vela… from Settings, the palette or the empty sidebar: on an
    /// iPhone's sidebar panel or over Settings, those close first.
    static func open(app: AppModel, uiState: UIState) {
        #if os(iOS)
        uiState.compactPanel = nil
        if uiState.showsSettings {
            uiState.showsSettings = false
            // A sheet can't come while Settings' is going.
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(450))
                app.setupGuide.open()
            }
            return
        }
        #endif
        app.setupGuide.open()
    }
}

extension View {
    /// The setup guide over the main window when it's a sheet (B2), and on
    /// iPhone in Pages or Side by Side, over the whole screen. On iPad and
    /// the Mac those take the conversation's place (`ChatColumnView`).
    func setupGuidePresentation() -> some View {
        modifier(SetupGuidePresentation())
    }
}

private struct SetupGuidePresentation: ViewModifier {
    @Environment(AppModel.self) private var app
    @Environment(UIState.self) private var uiState
    #if os(iOS)
    /// Compact (an iPhone, a narrow iPad window): the guide covers the
    /// screen. Read here rather than from `UIState.isCompactLayout`, which
    /// the window sets after its first frame.
    @Environment(\.horizontalSizeClass) private var sizeClass
    #endif

    func body(content: Content) -> some View {
        let guide = app.setupGuide
        let design = SetupGuideDesign.current
        #if os(iOS)
        let coversScreen = guide.isShowing && design.container != .sheet && sizeClass == .compact
        #else
        let coversScreen = false
        #endif
        content
            #if os(iOS)
            // Under the guide, VoiceOver reads only the guide.
            .accessibilityHidden(coversScreen)
            .overlay {
                if coversScreen {
                    SetupGuideView(placement: .fullScreen)
                        .rebuildsForTextSize()
                        .transition(.opacity)
                }
            }
            #else
            // A Mac snapshot can't draw a sheet, which is a window of its
            // own: drawn over the window as it looks.
            .overlay {
                if SnapshotSupport.isActive, guide.isShowing, design.container == .sheet {
                    GuideSheetSnapshot()
                }
            }
            #endif
            .sheet(isPresented: Binding(
                get: { guide.isShowing && design.container == .sheet && !SnapshotSupport.isActive && !isShowingOtherSheet },
                // Swiping it away, or Esc: Not Now.
                set: { if !$0 { guide.skip() } }
            )) {
                SetupGuideView(placement: .sheet)
                    .rebuildsForTextSize()
                    .sheetPresentationSize()
                    .sheetCorners()
            }
    }

    /// On iPhone and iPad, a sheet the window has up already (Settings).
    private var isShowingOtherSheet: Bool {
        #if os(iOS)
        uiState.showsSettings
        #else
        false
        #endif
    }
}

extension View {
    /// The guide's sheet: full height on iPhone, about 720 × 600 on iPad and
    /// the Mac.
    fileprivate func sheetPresentationSize() -> some View {
        #if os(iOS)
        Group {
            if UIDevice.current.userInterfaceIdiom == .pad {
                frame(idealWidth: GuideSheetContainer.size.width, idealHeight: GuideSheetContainer.size.height)
                    .presentationSizing(.fitted)
            } else {
                presentationDetents([.large])
            }
        }
        #else
        frame(width: GuideSheetContainer.size.width, height: GuideSheetContainer.size.height)
        #endif
    }
}

#if os(macOS)
/// A Mac snapshot's stand-in for the guide's sheet: the window dimmed, and
/// the sheet over it, as AppKit draws one.
private struct GuideSheetSnapshot: View {
    @Environment(\.theme) private var theme

    var body: some View {
        ZStack(alignment: .top) {
            Color.black.opacity(theme.kind == .dark ? 0.35 : 0.18)
            SetupGuideView(placement: .sheet)
                .frame(width: GuideSheetContainer.size.width, height: GuideSheetContainer.size.height)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(theme[ThemeKey.windowBorder]))
                .shadow(color: .black.opacity(0.35), radius: 24, y: 10)
                .padding(.top, 44)
        }
        .ignoresSafeArea()
    }
}
#endif

// MARK: - The offer to Vela 1 upgraders

/// Someone's first launch of Vela 2 after Vela 1: one offer of the guide,
/// in the window's notice, until it's taken or closed. A placeholder: its
/// final look comes later.
struct SetupGuideOfferNotice: View {
    @Environment(AppModel.self) private var app
    @Environment(UIState.self) private var uiState

    var body: some View {
        let guide = app.setupGuide
        NoticeCapsule(systemImage: "sparkles", message: "Make Vela 2 yours, a step at a time.", devName: "Setup guide offer") {
            NoticeActionButton(title: "Set Up Vela…", hint: "Opens the setup guide: theme, layout, text size and connecting.") {
                SetupGuideLaunch.open(app: app, uiState: uiState)
            }
            NoticeCloseButton(label: "Not Now") { guide.dismissUpgradeOffer() }
        }
        .accessibilityElement(children: .contain)
    }
}

// MARK: - The empty sidebar

/// The sidebar with no networks: ways forward, as rows like the sidebar's
/// own (C1) or a card (C2), `SetupGuideDesign.EmptySidebar`.
struct EmptySidebarStart: View {
    var design: SetupGuideDesign.EmptySidebar = SetupGuideDesign.current.emptySidebar

    var body: some View {
        switch design {
        case .list: EmptySidebarList()
        case .card: EmptySidebarCard()
        }
    }
}

/// What the empty sidebar offers.
@MainActor
private struct EmptySidebarActions {
    let app: AppModel
    let uiState: UIState
    #if os(macOS)
    let openSettings: OpenSettingsAction
    #endif

    var setUpTitle: String { app.setupGuide.canContinue ? "Continue Setup" : "Set Up Vela" }

    func setUp() { SetupGuideLaunch.open(app: app, uiState: uiState) }

    func findChannels() { DiscoverActions.show(app: app, uiState: uiState) }

    func addNetwork() {
        #if os(iOS)
        uiState.compactPanel = nil
        #endif
        uiState.networkEditor = .new
    }

    /// iCloud sync, where it's available and off.
    var offersSync: Bool {
        guard let sync = app.cloudSync else { return false }
        return !app.settings[.syncEnabled] && sync.isAvailable == true
    }

    func turnOnSync() { app.settings[.syncEnabled] = true }

    func appearance() {
        uiState.settingsEditor.requestedPane = .appearance
        #if os(macOS)
        openSettings()
        #else
        uiState.compactPanel = nil
        uiState.showsSettings = true
        #endif
    }
}

/// C1: Get Started rows, drawn like the sidebar's channel rows under a
/// header like a network's.
private struct EmptySidebarList: View {
    @Environment(AppModel.self) private var app
    @Environment(UIState.self) private var uiState
    @Environment(\.theme) private var theme
    @Environment(\.chatStyle) private var style
    #if os(macOS)
    @Environment(\.openSettings) private var openSettings
    #endif

    var body: some View {
        let actions = self.actions
        VStack(alignment: .leading, spacing: 1) {
            Text("GET STARTED")
                .font(.system(size: max(9, style.sidebarFontSize - 2.5), weight: .semibold))
                .tracking(0.6)
                .foregroundStyle(theme[ThemeKey.sidebarHeaderForeground])
                .padding(.horizontal, SidebarMetrics.rowPadding)
                .frame(height: style.sidebarRowHeight)
                .accessibilityAddTraits(.isHeader)
                .accessibilityLabel("Get Started")
            EmptySidebarRow(title: actions.setUpTitle, systemImage: "sparkles", isProminent: true, isSelected: app.setupGuide.isShowing, hint: "Theme, layout, text size and connecting, a step at a time.", action: actions.setUp)
            EmptySidebarRow(title: "Find Channels", systemImage: "safari", hint: "Channels about what you're into, across IRC.", action: actions.findChannels)
            EmptySidebarRow(title: "Add a Network or Bouncer…", systemImage: "plus.circle", hint: "Connects to a network or bouncer you know.", action: actions.addNetwork)
            if actions.offersSync {
                EmptySidebarRow(title: "Turn On iCloud Sync", systemImage: "icloud", hint: "Brings your networks, themes and settings from your other devices.", action: actions.turnOnSync)
            }
            EmptySidebarRow(title: "Appearance", systemImage: "paintpalette", hint: "Opens Settings → Appearance.", action: actions.appearance)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Get Started")
    }

    private var actions: EmptySidebarActions {
        #if os(macOS)
        EmptySidebarActions(app: app, uiState: uiState, openSettings: openSettings)
        #else
        EmptySidebarActions(app: app, uiState: uiState)
        #endif
    }
}

/// One Get Started row: a symbol in the channel's # column and a title, at
/// the sidebar's row height and font, with its hover color.
private struct EmptySidebarRow: View {
    @Environment(\.theme) private var theme
    @Environment(\.chatStyle) private var style
    @LargeText private var isLargeText
    let title: String
    let systemImage: String
    var isProminent = false
    /// What it opened is showing (the guide, in the main pane).
    var isSelected = false
    let hint: String
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: SidebarMetrics.iconGap + 2) {
                Image(systemName: systemImage)
                    .font(.system(size: style.sidebarFontSize - 1, weight: .medium))
                    .foregroundStyle(theme[isProminent ? ThemeKey.accentText : ThemeKey.sidebarSecondaryForeground])
                    .frame(minWidth: SidebarMetrics.iconColumn + 2)
                    .accessibilityHidden(true)
                Text(title)
                    .font(.system(size: style.sidebarFontSize, weight: isProminent ? .semibold : .regular))
                    .foregroundStyle(theme[isSelected ? ThemeKey.sidebarActiveForeground : ThemeKey.sidebarForeground])
                    // A second line in a narrow sidebar (more at the largest
                    // text sizes), rather than cut off.
                    .lineLimit(isLargeText ? 5 : 2)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 4)
            }
            .padding(.horizontal, SidebarMetrics.rowPadding)
            .padding(.vertical, 3)
            .frame(minHeight: style.sidebarRowHeight)
            .background { SidebarRowBackground(isSelected: isSelected, isHovering: hovering) }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .accessibilityLabel(title)
        .accessibilityHint(hint)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .devTag("Get Started row", tokens: [ThemeKey.sidebarForeground, hovering ? ThemeKey.sidebarHoverBackground : ThemeKey.sidebarBackground, isProminent ? ThemeKey.accentText : ThemeKey.sidebarSecondaryForeground])
    }
}

/// C2: a card in the middle of the sidebar: no networks yet, Set Up Vela,
/// and links to find channels or add a network.
private struct EmptySidebarCard: View {
    @Environment(AppModel.self) private var app
    @Environment(UIState.self) private var uiState
    @Environment(\.theme) private var theme
    #if os(macOS)
    @Environment(\.openSettings) private var openSettings
    #endif

    var body: some View {
        let actions = self.actions
        VStack(spacing: 12) {
            Image(systemName: "bubble.left.and.bubble.right")
                .font(.ui(size: 22, upTo: 34, weight: .medium))
                .foregroundStyle(theme[ThemeKey.accentText])
                .accessibilityHidden(true)
            VStack(spacing: 4) {
                Text("No networks yet")
                    .font(.ui(size: 14, weight: .semibold))
                    .foregroundStyle(theme[ThemeKey.sidebarForeground])
                    .accessibilityAddTraits(.isHeader)
                Text("Set up Vela, find a channel, or add your own network.")
                    .font(.ui(size: 12))
                    .foregroundStyle(theme[ThemeKey.sidebarSecondaryForeground])
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Button(actions.setUpTitle, action: actions.setUp)
                .buttonStyle(GuideProminentButtonStyle(fillsWidth: true))
                .accessibilityHint("Theme, layout, text size and connecting, a step at a time.")
            VStack(spacing: Platform.isMac ? 6 : 0) {
                link("Find Channels", action: actions.findChannels)
                link("Add a Network or Bouncer…", action: actions.addNetwork)
                if actions.offersSync {
                    link("Turn On iCloud Sync", action: actions.turnOnSync)
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(theme[ThemeKey.sidebarHoverBackground]))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(theme[ThemeKey.sidebarBorder]))
        .devTag("Empty sidebar card", tokens: [ThemeKey.sidebarHoverBackground, ThemeKey.sidebarBorder, ThemeKey.sidebarForeground])
        .accessibilityElement(children: .contain)
    }

    private func link(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.ui(size: 13, weight: .medium))
                .multilineTextAlignment(.center)
                .frame(minHeight: Platform.isMac ? nil : 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(GuideLinkButtonStyle())
    }

    private var actions: EmptySidebarActions {
        #if os(macOS)
        EmptySidebarActions(app: app, uiState: uiState, openSettings: openSettings)
        #else
        EmptySidebarActions(app: app, uiState: uiState)
        #endif
    }
}
