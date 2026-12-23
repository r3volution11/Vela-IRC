// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI
import VelaCore
import VelaFoundation
import VelaStore
import VelaTheme

/// Already Use Vela?: the first launch's question about iCloud sync, where
/// iCloud is available, before Choose a Nickname (``FirstLaunchSync``).
/// The welcome scene as its band, with the title; a line under it saying
/// what Sync with iCloud brings (or that another device's networks are in
/// iCloud), then while they come, "Bringing your networks from iCloud…";
/// and Set Up This Mac (or iPhone, or iPad) and Sync with iCloud in the bar
/// (`AlreadyUseVelaBar`).
struct AlreadyUseVelaPage: View {
    @Environment(AppModel.self) private var app
    @Environment(\.theme) private var theme
    @CompactWidth private var isCompactWidth
    let titleFocus: AccessibilityFocusState<Bool>.Binding
    /// More of the page below what shows: its foot fades into the bar.
    @State private var hasMoreBelow = false

    var body: some View {
        let sync = app.firstLaunchSync
        let phase = sync.phase
        let margin: CGFloat = isCompactWidth ? 16 : 32
        VStack(spacing: 0) {
            GuideSceneBand(
                title: SetupGuideStep.sync.title,
                spokenTitle: SetupGuideStep.sync.title,
                height: isCompactWidth ? 118 : 150,
                titleSize: isCompactWidth ? 28 : 32,
                sceneOffset: 0.24,
                focus: titleFocus
            ) {
                EmptyView()
            }
            ScrollView {
                VStack(spacing: 12) {
                    if phase == .bringing {
                        // The welcome screen's sync status, at the page's size.
                        // The spinner is hidden from VoiceOver, as Recap's
                        // is: the line says it. (On a Mac, its AppKit view
                        // still names the scroll view as its parent, hidden
                        // or combined with the line: the Mac audit's
                        // parent/child check excuses it.)
                        HStack(spacing: 8) {
                            ProgressView()
                                .controlSize(.small)
                                .accessibilityHidden(true)
                            line(Self.bringingLine)
                        }
                        if sync.isTakingLong { line(Self.takingLongLine) }
                    } else {
                        line(Self.line(phase: phase, networksFound: sync.networksFound))
                    }
                }
                .frame(maxWidth: 520)
                .padding(.horizontal, margin)
                .padding(.top, 4)
                .padding(.bottom, 32)
                .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
            // As Choose a Nickname: clear of the bar at the very end,
            // fading into it until then (the largest text sizes).
            .onScrollGeometryChange(for: Bool.self) { geometry in
                geometry.contentOffset.y + geometry.containerSize.height < geometry.contentSize.height - 2
            } action: { _, more in
                hasMoreBelow = more
            }
            .mask { GuideBottomFade(isOn: hasMoreBelow) }
        }
        .task { sync.pageAppeared() }
        // Said as it changes, out of sight of VoiceOver's cursor (on the
        // title or a button).
        .onChange(of: phase) { _, new in
            StatusAnnouncement.post(Self.announcement(phase: new, networksFound: sync.networksFound))
        }
        .onChange(of: sync.isTakingLong) { _, long in
            if long { StatusAnnouncement.post(Self.takingLongLine) }
        }
        .devTag("Already Use Vela", tokens: [ThemeKey.chatBackground, ThemeKey.chatSecondaryForeground])
    }

    private func line(_ text: String) -> some View {
        Text(text)
            .font(.ui(size: 15))
            .foregroundStyle(theme[ThemeKey.chatSecondaryForeground])
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            // On the page's own color, not on the title's glow (as Customize
            // Appearance's lines, for Apple's audit).
            .background(theme[ThemeKey.chatBackground])
    }

    // MARK: What it says

    /// What Sync with iCloud brings.
    static let askingLine = "Sync with iCloud brings your networks, nickname, themes and settings from your other Macs, iPhones and iPads."
    /// Another device's networks are in iCloud.
    static let foundLine = "Your networks are in iCloud from another device."
    /// Sync with iCloud chosen, the networks on their way.
    static let bringingLine = "Bringing your networks from iCloud…"
    /// Under it, once it has taken a while (``FirstLaunchSync/patience``).
    static var takingLongLine: String {
        "iCloud can take a few minutes on a new \(DeviceWords.device). Your networks come over as soon as they're here, even if you set up this \(DeviceWords.device) meanwhile."
    }
    /// iCloud answered, with no networks in it.
    static var nothingYetLine: String {
        "Nothing in iCloud yet. Set up this \(DeviceWords.device), and the networks you add here go to your other devices too."
    }
    /// Sync chosen, but iCloud isn't there.
    static let unavailableLine = "Sign in to iCloud and turn on iCloud Drive, and your networks come over."

    /// The line under the title, for each phase but bringing (which has the
    /// spinner, and later a second line).
    static func line(phase: FirstLaunchSync.Phase, networksFound: Bool) -> String {
        switch phase {
        case .asking: networksFound ? foundLine : askingLine
        case .bringing: bringingLine
        case .nothingYet: nothingYetLine
        case .unavailable: unavailableLine
        }
    }

    /// Once they're here, over the conversation (a capsule tells).
    static let arrivedLine = "Your networks are here from iCloud."

    /// The capsule, which VoiceOver says as it comes (`AutomationNoticeCapsule`).
    @MainActor
    static func announceArrival(uiState: UIState) {
        uiState.automationNotice = AutomationNotice(message: arrivedLine, systemImage: "checkmark.icloud")
    }

    /// What VoiceOver says as the page changes.
    static func announcement(phase: FirstLaunchSync.Phase, networksFound: Bool) -> String {
        phase == .asking ? "" : line(phase: phase, networksFound: networksFound)
    }
}

/// Already Use Vela?'s bar: Set Up This Mac (or iPhone, or iPad) where
/// Choose a Nickname's ways past it are, and Sync with iCloud, the default,
/// where its Continue is (one above the other on an iPhone and at the
/// largest text sizes, the default at the foot). Esc (and ⌘.) is Set Up
/// This Mac: it changes nothing. Once Sync with iCloud is on, its button
/// waits, and Return is Set Up This Mac.
struct AlreadyUseVelaBar: View {
    @Environment(AppModel.self) private var app
    @Environment(\.theme) private var theme
    @Environment(UIState.self) private var uiState
    @LargeText private var isLargeText
    @CompactWidth private var isCompactWidth

    var body: some View {
        let isAsking = app.firstLaunchSync.phase == .asking
        Group {
            if isCompactWidth || isLargeText {
                VStack(spacing: 8) {
                    setUpHere(isDefault: !isAsking, fillsWidth: true)
                    sync(isAsking: isAsking, fillsWidth: true)
                }
            } else {
                HStack(spacing: 12) {
                    setUpHere(isDefault: !isAsking)
                    Spacer(minLength: 12)
                    sync(isAsking: isAsking)
                }
            }
        }
        .padding(.horizontal, isCompactWidth ? 16 : 20)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity)
        .background(theme[ThemeKey.inputContainerBackground].ignoresSafeArea(edges: .bottom))
        .overlay(alignment: .top) {
            Rectangle().fill(theme[ThemeKey.titleBarBorder]).frame(height: 1)
        }
        .devTag("Already Use Vela bar", tokens: [ThemeKey.inputContainerBackground, ThemeKey.titleBarBorder])
    }

    static var setUpHereTitle: String { "Set Up This \(DeviceWords.device)" }

    private func setUpHere(isDefault: Bool, fillsWidth: Bool = false) -> some View {
        Button(Self.setUpHereTitle) {
            // Choose a Nickname starts from Your Nickname as it is now:
            // iCloud may have brought one meanwhile.
            uiState.forgetNickPage()
            app.firstLaunchSync.setUpHere()
        }
        .buttonStyle(GuideProminentButtonStyle(prominent: false, fillsWidth: fillsWidth))
        .keyboardShortcut(shortcut(isDefault: isDefault))
        .accessibilityIdentifier("alreadyUseVela.setUpHere")
        .accessibilityHint(isDefault
            ? "Goes on to choose a nickname. Your networks still come over from iCloud when they're there."
            : "Goes on to choose a nickname. iCloud sync stays in Settings whenever you want it.")
    }

    /// Esc while it's asking, the safe choice; Return once Sync with iCloud
    /// is on and can't be pressed again. Neither while the palette or a
    /// search is open over the guide.
    private func shortcut(isDefault: Bool) -> KeyboardShortcut? {
        guard uiState.commandPalette == nil, uiState.commandField == nil else { return nil }
        return isDefault ? .defaultAction : .cancelAction
    }

    private func sync(isAsking: Bool, fillsWidth: Bool = false) -> some View {
        Button("Sync with iCloud") { app.firstLaunchSync.chooseSync() }
            .buttonStyle(GuideProminentButtonStyle(fillsWidth: fillsWidth))
            .keyboardShortcut(isAsking ? .defaultAction : nil)
            .disabled(!isAsking)
            .accessibilityIdentifier("alreadyUseVela.sync")
            .accessibilityHint(isAsking ? "Turns on iCloud sync on this \(DeviceWords.device), and brings your networks, passwords, themes and settings from your other devices." : "")
            .accessibilityValue(isAsking ? "" : "On")
    }
}
