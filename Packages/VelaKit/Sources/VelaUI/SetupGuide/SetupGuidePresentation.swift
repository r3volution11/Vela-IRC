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
    /// As Vela starts: on a first launch (no networks, never finished or
    /// put off on this device), the guide opens by itself, on Already Use
    /// Vela? where iCloud is available and on Choose a Nickname elsewhere.
    /// Demo mode opens the guide only on `--setup-guide <page>`, and shows
    /// the upgrade offer on `--setup-guide-offer`; screenshot, benchmark and
    /// test runs never.
    static func prepare(app: AppModel, arguments: [String], isAutomated: Bool) {
        if app.isDemo {
            if let step = SetupGuideDemo.step(from: arguments) {
                if step == .sync { SetupGuideDemo.prepareSync(app: app, arguments: arguments) }
                app.setupGuide.open(at: step)
                if step == .sync { SetupGuideDemo.chooseSyncIfAsked(app: app, arguments: arguments) }
            }
            if arguments.contains("--setup-guide-offer") { app.setupGuide.showUpgradeOfferForDemo() }
            return
        }
        guard !isAutomated else { return }
        app.setupGuide.startAtLaunch(hasNetworks: !app.networkStore.networks.isEmpty, asksAboutSync: app.firstLaunchSync.isOffered)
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
    /// With the compact layout (an iPhone, a narrow iPad window, or with
    /// the window sizes on, any Narrow window, such as a full-screen iPad
    /// at an accessibility text size), the guide covers the screen: that
    /// layout has no place beside the sidebar for it. Decided as the
    /// layout decides (`MobileLayoutChoice`), rather than read from
    /// `UIState.isCompactLayout`, which the window sets after its first
    /// frame.
    @Environment(UIState.self) private var uiState
    @Environment(\.chatStyle) private var style
    @Environment(\.horizontalSizeClass) private var sizeClass
    #endif

    func body(content: Content) -> some View {
        #if os(iOS)
        let coversScreen = app.setupGuide.isShowing && MobileLayoutChoice.isCompact(
            sizeClass: sizeClass,
            pick: MobileLayoutChoice.pick(settings: app.settings, uiState: uiState, style: style)
        )
        content
            // Under the guide, VoiceOver reads only the guide, and the
            // welcome scene's snow and Santa stop. (With `isEnabled`: an
            // `.accessibilityHidden(false)` here, while the guide is away,
            // undid the hides beneath it on iOS.)
            .accessibilityHidden(true, isEnabled: coversScreen)
            .environment(\.welcomeSceneCovered, coversScreen)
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

// The offer to Vela 1 upgraders is a card in the main window
// (`WindowNotice.setupOffer`, WindowNoticeViews.swift).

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

    /// iCloud sync, where it's available and off, and Already Use Vela?
    /// isn't asking already (`FirstLaunchSync.sidebarOffersSync`).
    var offersSync: Bool { app.firstLaunchSync.sidebarOffersSync }

    func turnOnSync() { app.settings[.syncEnabled] = true }
}

/// The sidebar with no networks: a card in its middle, "No networks yet",
/// with Set Up Vela (or Customize Appearance) and links to find channels, add a
/// network or bouncer, or turn on iCloud sync where it's available. Unlike
/// a populated sidebar on purpose, so it reads as a starting point.
///
/// At the largest text sizes, in a sidebar as narrow as an iPad's, its
/// words would be wider than the card and break inside ("netwo / rks"):
/// its text wraps only between words (`WholeWordsText`), a little smaller
/// where a word needs it, and the card grows taller (the sidebar scrolls).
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
                WholeWordsText("No networks yet", size: 14, weight: .semibold)
                    .foregroundStyle(theme[ThemeKey.sidebarForeground])
                    .accessibilityAddTraits(.isHeader)
                WholeWordsText("Set up Vela, find a channel, or add your own network.", size: 12)
                    .foregroundStyle(theme[ThemeKey.sidebarSecondaryForeground])
                    .multilineTextAlignment(.center)
            }
            Button(action: actions.setUp) {
                // `GuideProminentButtonStyle`'s font, set here so the
                // words can shrink.
                WholeWordsText(actions.setUpTitle, size: 14, upTo: 28, weight: .semibold)
            }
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
            WholeWordsText(title, size: 13, weight: .medium)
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
