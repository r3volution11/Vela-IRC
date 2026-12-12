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
    /// As Vela starts: Choose a Nickname opens by itself on a first launch (no
    /// networks, never finished or put off on this device). Demo mode opens
    /// the guide only on `--setup-guide <page>`, and shows the upgrade offer
    /// on `--setup-guide-offer`; screenshot, benchmark and test runs never.
    static func prepare(app: AppModel, arguments: [String], isAutomated: Bool) {
        if app.isDemo {
            if let step = SetupGuideDemo.step(from: arguments) { app.setupGuide.open(at: step) }
            if arguments.contains("--setup-guide-offer") { app.setupGuide.showUpgradeOfferForDemo() }
            return
        }
        guard !isAutomated else { return }
        app.setupGuide.startAtLaunch(hasNetworks: !app.networkStore.networks.isEmpty)
    }

    /// Set Up Vela… (Settings, the palette, the empty sidebar), Customize
    /// Appearance or Choose a Nickname (the welcome screen, the palette, the
    /// empty sidebar): on an iPhone's sidebar panel or over Settings, those
    /// close first. Choose a Nickname starts from Your Nickname as it is
    /// now.
    static func open(_ flow: SetupGuideFlow, app: AppModel, uiState: UIState) {
        #if os(iOS)
        uiState.compactPanel = nil
        uiState.showsSettings = false
        #endif
        if !app.setupGuide.isShowing, flow.steps.contains(.nick) { uiState.forgetNickPage() }
        app.setupGuide.open(flow)
    }

    /// The empty sidebar's main way in: Set Up Vela, or for someone who has
    /// a nickname already (which Set Up Vela would only ask again),
    /// Customize Appearance.
    static func preferredFlow(app: AppModel) -> SetupGuideFlow {
        app.identity.hasNick ? .look : .setUp
    }
}

extension View {
    /// On iPhone (and in a narrow iPad window), the setup guide over the
    /// whole screen. On iPad with room and on the Mac it takes the
    /// conversation's place instead (`ChatColumnView`).
    func setupGuidePresentation() -> some View {
        modifier(SetupGuidePresentation())
    }
}

private struct SetupGuidePresentation: ViewModifier {
    @Environment(AppModel.self) private var app
    #if os(iOS)
    /// Compact (an iPhone, a narrow iPad window): the guide covers the
    /// screen. Read here rather than from `UIState.isCompactLayout`, which
    /// the window sets after its first frame.
    @Environment(\.horizontalSizeClass) private var sizeClass
    #endif

    func body(content: Content) -> some View {
        #if os(iOS)
        let coversScreen = app.setupGuide.isShowing && sizeClass == .compact
        content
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
        content
        #endif
    }
}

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
            NoticeActionButton(title: "Customize Appearance", hint: "Opens the theme, layout, text size and sidebar, a page at a time.") {
                SetupGuideLaunch.open(.look, app: app, uiState: uiState)
            }
            NoticeCloseButton(label: "Not Now") { guide.dismissUpgradeOffer() }
        }
        .accessibilityElement(children: .contain)
    }
}

// MARK: - The empty sidebar

/// What the empty sidebar offers.
@MainActor
private struct EmptySidebarActions {
    let app: AppModel
    let uiState: UIState

    /// Set Up Vela (Choose a Nickname, then the look pages), or Customize
    /// Appearance for someone who has a nickname already.
    var setUpTitle: String { SetupGuideLaunch.preferredFlow(app: app) == .look ? "Customize Appearance" : "Set Up Vela" }

    func setUp() { SetupGuideLaunch.open(SetupGuideLaunch.preferredFlow(app: app), app: app, uiState: uiState) }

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
}

/// The sidebar with no networks: a card in its middle, "No networks yet",
/// with Set Up Vela (or Customize Appearance) and links to find channels, add a
/// network or bouncer, or turn on iCloud sync where it's available. Unlike
/// a populated sidebar on purpose, so it reads as a starting point.
struct EmptySidebarCard: View {
    @Environment(AppModel.self) private var app
    @Environment(UIState.self) private var uiState
    @Environment(\.theme) private var theme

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
                .accessibilityIdentifier("emptySidebarCard.setUp")
                .buttonStyle(GuideProminentButtonStyle(fillsWidth: true))
                .accessibilityHint(SetupGuideLaunch.preferredFlow(app: app) == .look
                    ? "Theme, layout, text size and sidebar, a page at a time."
                    : "Your nickname, then theme, layout, text size and sidebar, a page at a time.")
            VStack(spacing: Platform.isMac ? 6 : 0) {
                link("Find Channels", id: "findChannels", action: actions.findChannels)
                link("Add a Network or Bouncer…", id: "addNetwork", action: actions.addNetwork)
                if actions.offersSync {
                    link("Turn On iCloud Sync", id: "sync", action: actions.turnOnSync)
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

    private func link(_ title: String, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.ui(size: 13, weight: .medium))
                .multilineTextAlignment(.center)
                .frame(minHeight: Platform.isMac ? nil : 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(GuideLinkButtonStyle())
        .accessibilityIdentifier("emptySidebarCard.\(id)")
    }

    private var actions: EmptySidebarActions {
        EmptySidebarActions(app: app, uiState: uiState)
    }
}
