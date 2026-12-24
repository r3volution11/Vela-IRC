// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

#if os(macOS)
import AppKit
#else
import UIKit
#endif
import SwiftUI
import VelaCore
import VelaFoundation
import VelaStore
import VelaTheme

// Pieces of the window's layout that the shared views use too.

/// A themed 1-pt divider (2 pt with Increase Contrast) with a wider
/// invisible grab area for resizing: the pointer's 8 points on the Mac,
/// and on iPhone and iPad a finger's 20, as the tiles' dividers take. It
/// looks the same on both, a line.
///
/// While dragging, the pane follows `liveWidth`; the width is saved
/// (`onCommit`) once, when the drag ends. Saving on every step re-ran
/// everything that reads settings, the whole chat included.
///
/// Without a drag: VoiceOver hears it as an adjustable "Sidebar width" or
/// "Member list width" in points, a swipe up or down (or VO-↑/↓) a
/// `step` wider or narrower; and with keyboard navigation on, Tab
/// reaches it and ← → move it. Each step is saved at once.
struct PaneDivider: View {
    @Environment(\.theme) private var theme
    /// With Increase Contrast the line and its focus mark are a point wider.
    @Environment(\.increasesContrast) private var increasesContrast
    let width: Double
    let range: ClosedRange<Double>
    /// The side of the divider the resized pane is on.
    let edge: HorizontalEdge
    var colorKey: String = ThemeKey.paneDivider
    /// The pane's width during a drag; nil otherwise.
    @Binding var liveWidth: Double?
    let onCommit: (Double) -> Void

    @State private var dragStartWidth: Double?
    @FocusState private var isFocused: Bool

    /// Points per VoiceOver adjustment or arrow key.
    nonisolated static let step: Double = 10

    /// How wide its target is across the line: a pointer's on the Mac, a
    /// finger's on iPhone and iPad. VoiceOver's outline, and the hit area
    /// Apple's audit measures, are this wide too.
    #if os(macOS)
    nonisolated static let target: CGFloat = 8
    #else
    nonisolated static let target: CGFloat = 20
    #endif

    /// `width` a `step` wider (or narrower), kept within `range`.
    nonisolated static func steppedWidth(_ width: Double, wider: Bool, range: ClosedRange<Double>) -> Double {
        min(range.upperBound, max(range.lowerBound, width + (wider ? step : -step)))
    }

    /// Whether → (or ←) widens the pane: the divider moves the way the
    /// arrow points, so → widens a pane on its left and narrows one on
    /// its right.
    nonisolated static func widens(rightArrow: Bool, edge: HorizontalEdge) -> Bool {
        rightArrow == (edge == .leading)
    }

    /// The panes it resizes: the sidebar (or a network's channels beside
    /// the rail) on its left, the member list on its right.
    private var accessibilityName: String {
        edge == .leading ? "Sidebar width" : "Member list width"
    }

    private func step(wider: Bool) {
        let new = Self.steppedWidth(width, wider: wider, range: range)
        if new != width { onCommit(new) }
    }

    var body: some View {
        Rectangle()
            .fill(theme[colorKey])
            .frame(width: ContrastStrength.lineWidth(1, increasesContrast: increasesContrast))
            .overlay {
                if isFocused {
                    Capsule()
                        .fill(theme[ThemeKey.focusBorder])
                        .frame(width: ContrastStrength.lineWidth(3, increasesContrast: increasesContrast))
                        .padding(.vertical, 4)
                        .allowsHitTesting(false)
                }
            }
            .overlay {
                Color.clear
                    .frame(width: Self.target)
                    .contentShape(Rectangle())
                    #if os(macOS)
                    .pointerStyle(.frameResize(position: edge == .leading ? .trailing : .leading))
                    #endif
                    .gesture(
                        DragGesture(minimumDistance: 1, coordinateSpace: .global)
                            .onChanged { value in
                                let start = dragStartWidth ?? width
                                if dragStartWidth == nil { dragStartWidth = width }
                                let delta = edge == .leading ? value.translation.width : -value.translation.width
                                liveWidth = min(range.upperBound, max(range.lowerBound, start + delta))
                            }
                            .onEnded { _ in
                                if let liveWidth { onCommit(liveWidth) }
                                liveWidth = nil
                                dragStartWidth = nil
                            }
                    )
            }
            .zIndex(1)
            .focusable(interactions: .activate)
            .focusEffectDisabled()
            .focused($isFocused)
            .onKeyPress(keys: [.leftArrow, .rightArrow]) { press in
                step(wider: Self.widens(rightArrow: press.key == .rightArrow, edge: edge))
                return .handled
            }
            // A slider to VoiceOver: a value it moves a step at a time. (An
            // adjustable action alone gives the Mac's element no role at
            // all, so VoiceOver couldn't say what it is.)
            .accessibilityRepresentation {
                Slider(
                    value: Binding(
                        get: { liveWidth ?? width },
                        set: { new in if new != width { step(wider: new > width) } }
                    ),
                    in: range,
                    step: Self.step
                ) {
                    Text(accessibilityName)
                }
            }
            .accessibilityValue("\(Int((liveWidth ?? width).rounded())) points")
            // The conversation beside it changes size as it's dragged: it's
            // restyled for its new size once it's let go (`WindowSizes`).
            .windowSizeLive(.paneDivider, isOn: liveWidth != nil)
    }
}

/// Shown when no buffer is selected: the welcome screen (Find Your People)
/// before any network is added, and "Pick a Conversation" once one is.
struct EmptyStateView: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        Group {
            if app.sessions.isEmpty {
                WelcomeView()
            } else {
                PickAConversationView()
            }
        }
        // Quick Connect for the welcome screen's channels. Here rather than
        // on the welcome screen: joining adds a network, which ends the
        // welcome screen, and Quick Connect stays open through it. On
        // iPhone and iPad the window has them (`MobileRootView`), outside
        // what a new text size builds again, which would close it.
        #if os(macOS)
        .channelBrowserDialogs()
        #endif
    }
}

/// "Pick a Conversation": the scene, scaled to the pane, with the title
/// rising over its faded bottom edge.
private struct PickAConversationView: View {
    @Environment(\.theme) private var theme
    @Environment(\.chatStyle) private var style
    /// On an iPhone the scene runs edge to edge, and past the edges.
    @CompactWidth private var isCompactWidth

    var body: some View {
        let scene = WelcomeScene(theme: theme)
        GeometryReader { proxy in
            let textHeight: CGFloat = 36
            let sceneSize = isCompactWidth
                ? WelcomeLayout.compactSceneSize(in: proxy.size, textHeight: textHeight)
                : WelcomeLayout.sceneSize(in: proxy.size, textHeight: textHeight)
            // A scene wider than the screen mustn't make the title wider.
            let titleSize = WelcomeLayout.titleSize(sceneWidth: sceneSize?.width, maximum: isCompactWidth ? (proxy.size.width / 12).rounded() : .infinity)
            let lift = WelcomeLayout.titleLift(sceneHeight: sceneSize?.height)
            VStack(spacing: 0) {
                if let sceneSize {
                    WelcomeSceneArt(scene: scene)
                        .frame(width: sceneSize.width, height: sceneSize.height)
                        // Cropped evenly at the sides when it's wider than the screen.
                        .frame(width: min(sceneSize.width, proxy.size.width))
                        .clipped()
                        .padding(.horizontal, isCompactWidth ? -WelcomeLayout.horizontalMargin : 0)
                }
                GlassTitle(
                    title: "Pick a Conversation",
                    scene: scene,
                    font: style.font(size: titleSize, weight: .bold),
                    size: titleSize
                )
                .offset(y: -lift)
                .padding(.bottom, 6 - lift)
                Text("Choose a channel or conversation from the sidebar.")
                    .font(style.bodyFont)
                    .foregroundStyle(theme[ThemeKey.chatSecondaryForeground])
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal, WelcomeLayout.horizontalMargin)
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .windowTitleBarArea()
    }
}

/// The welcome screen, before any network is added: Find Your People.
/// The scene and the title, Discover's search and topics, then Add a
/// Network or Bouncer… and iCloud; searching makes room for the channels
/// (`FindYourPeopleView`). Nothing reaches erkstats.info until you search,
/// choose a topic or ask for popular channels: opening Vela contacts no
/// one.
private struct WelcomeView: View {
    @Environment(\.theme) private var theme
    @Environment(\.chatStyle) private var style
    @Environment(AppModel.self) private var app
    @Environment(UIState.self) private var uiState
    @CompactWidth private var isCompactWidth
    /// Made as the screen shows, asking nothing.
    @State private var model: ChannelSearchModel?
    @AccessibilityFocusState private var titleFocused: Bool

    var body: some View {
        Group {
            if let model {
                FindYourPeopleView(
                    model: model,
                    title: "Welcome to Vela",
                    subtitle: "Find a channel to start, or bring your own network.",
                    titleFocus: $titleFocused
                ) {
                    EmptyView()
                } below: {
                    // Your nickname and the look pages, from here: the
                    // welcome screen is the other way in, finding your
                    // people.
                    WelcomeSetupButtons()
                        .padding(.top, 8)
                        .padding(.bottom, isCompactWidth ? 0 : 4)
                    // On iPhone the topics push the button below the
                    // screen: a way to your own network stays in view.
                    if isCompactWidth {
                        Button {
                            uiState.networkEditor = .new
                        } label: {
                            Text("Have a network or bouncer? Add it…")
                                .font(style.bodyFont.weight(.medium))
                                .foregroundStyle(theme[ThemeKey.accentText])
                                .multilineTextAlignment(.center)
                                .touchTargetInset(10)
                        }
                        .buttonStyle(.plain)
                        .touchTargetOutset(10)
                        .accessibilityLabel("Add a Network or Bouncer")
                        .accessibilityHint("Connects to a network or bouncer you know, with its own address and login.")
                    }
                } footer: {
                    VStack(spacing: 14) {
                        Button("Add a Network or Bouncer…") { uiState.networkEditor = .new }
                            .buttonStyle(ThemedButtonStyle(prominent: !model.hasRequest))
                            .accessibilityHint("Connects to a network or bouncer you know, with its own address and login.")
                        WelcomeSyncOffer()
                    }
                    .frame(maxWidth: .infinity)
                }
            } else {
                Color.clear
            }
        }
        .onAppear {
            guard model == nil else { return }
            let model = ChannelSearchModel(discovery: app.discovery, waitsToBeAsked: true)
            // The demo's topic or search is the guide's Connect page's, when
            // the guide is open in place of this screen.
            if !app.setupGuide.isShowing { uiState.takeDemoSearch(into: model) }
            self.model = model
        }
    }
}

/// The welcome screen's channels, once you've asked for some: a few rows
/// of cards (more on request), or Show Popular Channels until then.
struct WelcomeChannels: View {
    @Environment(AppModel.self) private var app
    @Environment(\.theme) private var theme
    @Bindable var model: ChannelSearchModel
    let isCompact: Bool
    @State private var showsAll = false

    /// "A few rows' worth".
    private var firstCount: Int { isCompact ? 4 : 6 }

    private var title: String {
        if !model.trimmedQuery.isEmpty { return "Channels About “\(model.trimmedQuery)”" }
        if let topic = model.topic { return topic.title }
        return "Popular on IRC"
    }

    private var channels: [DiscoveredChannel] {
        guard !model.trimmedQuery.isEmpty else { return model.others }
        let yours = Set(model.yours.map(\.id))
        return model.yours + model.others.filter { !yours.contains($0.id) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if !model.hasRequest {
                Button("Show Popular Channels") { model.showsPopular = true }
                    .buttonStyle(ThemedButtonStyle())
                    .disabled(!app.discovery.searchesOtherNetworks)
                    .accessibilityHint("Asks erkstats.info for the busiest channels across IRC.")
                    .frame(maxWidth: .infinity)
            } else {
                results
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onChange(of: model.hasRequest) { showsAll = false }
        // Each answer, one known already (shown at once, without
        // searching) too.
        .onChange(of: model.answers) {
            StatusAnnouncement.post(channels.isEmpty ? "No channels found" : StatusAnnouncement.count(channels.count, "channel", "channels") + " found")
        }
    }

    @ViewBuilder
    private var results: some View {
        let channels = channels
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(title)
                .font(.ui(size: 16, weight: .semibold))
                .foregroundStyle(theme[ThemeKey.chatForeground])
                .accessibilityAddTraits(.isHeader)
            if model.isSearchingOthers {
                ProgressView()
                    .controlSize(.small)
                    .accessibilityLabel("Searching")
            }
        }
        if !channels.isEmpty {
            ChannelCardGrid(channels: showsAll ? channels : Array(channels.prefix(firstCount)), isCompact: isCompact)
            if channels.count > firstCount {
                Button(showsAll ? "Show Fewer" : "Show More") { showsAll.toggle() }
                    .buttonStyle(ThemedButtonStyle())
                    .frame(maxWidth: .infinity)
            }
        } else if let problem = model.othersProblem {
            Text(problem)
                .font(.ui(size: 12.5))
                .foregroundStyle(theme[ThemeKey.chatSecondaryForeground])
                .fixedSize(horizontal: false, vertical: true)
        } else if !model.isSearchingOthers {
            Text(model.trimmedQuery.count == 1 ? "Keep typing…" : "No channels found. Try another word or topic.")
                .font(.ui(size: 12.5))
                .foregroundStyle(theme[ThemeKey.chatSecondaryForeground])
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}


/// On the welcome screen, under Add Network: iCloud sync, for someone who
/// already uses Vela on another device. Turned on, it brings their
/// networks over, and the welcome screen gives way to them. Says so when
/// another device has already shared networks. Shown only where sync is
/// available (this build has Vela's iCloud container, iCloud Drive is on).
struct WelcomeSyncOffer: View {
    @Environment(\.theme) private var theme
    @Environment(\.chatStyle) private var style
    @Environment(AppModel.self) private var app

    /// Whether it has something to show, for the welcome screen's layout.
    static func shows(_ app: AppModel) -> Bool {
        guard let sync = app.cloudSync else { return false }
        return app.settings[.syncEnabled] ? sync.state != .notInThisBuild : sync.isAvailable == true
    }

    var body: some View {
        if let sync = app.cloudSync {
            VStack(spacing: 8) {
                if app.settings[.syncEnabled] {
                    status(sync)
                } else if sync.isAvailable == true {
                    note(sync.sharedNetworksFound == true
                         ? "Your networks are in iCloud from another device."
                         : "Use Vela on another Mac, iPhone or iPad?")
                    Button("Sync with iCloud") { app.settings[.syncEnabled] = true }
                        .buttonStyle(ThemedButtonStyle())
                        .accessibilityHint("Turns on iCloud sync on this \(DeviceWords.device), and brings your networks, passwords, themes and settings from your other devices.")
                }
            }
            .multilineTextAlignment(.center)
            .task { sync.lookForSharedNetworks() }
        }
    }

    @ViewBuilder
    private func status(_ sync: CloudSyncController) -> some View {
        switch sync.state {
        case .syncing, .downloading:
            // The spinner is hidden from VoiceOver, as on Already Use Vela?
            // and in Recap: the line says it.
            HStack(spacing: 8) {
                ProgressView()
                    .controlSize(.small)
                    .accessibilityHidden(true)
                note("Bringing your networks from iCloud…")
            }
        case .iCloudUnavailable:
            note("Sign in to iCloud and turn on iCloud Drive, and your networks come over.")
        case .upToDate:
            note("Nothing in iCloud yet. Networks you add here go to your other devices.")
        case .off, .notInThisBuild:
            EmptyView()
        }
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(style.bodyFont)
            .foregroundStyle(theme[ThemeKey.chatSecondaryForeground])
    }
}

/// The welcome screen's Choose a Nickname and Customize Appearance, side by
/// side (one above the other on an iPhone and at the largest text sizes),
/// each with a line saying what it's for. Each opens its page of the setup
/// guide, back here when it's done or put off. Once you have a nickname,
/// its button shows it: "doug", and under it "Your nickname · Change".
struct WelcomeSetupButtons: View {
    @Environment(AppModel.self) private var app
    @Environment(UIState.self) private var uiState
    @LargeText private var isLargeText
    @CompactWidth private var isCompactWidth

    var body: some View {
        let nick = app.identity.nick
        let layout = isLargeText || isCompactWidth
            ? AnyLayout(VStackLayout(spacing: 8))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 12))
        layout {
            WelcomeSetupButton(
                systemImage: "person.crop.circle",
                title: Self.nickTitle(nick: nick),
                isNick: !nick.isEmpty,
                line: Self.nickLine(nick: nick),
                spokenLabel: nick.isEmpty ? "Choose a Nickname" : "Your nickname, \(nick)",
                hint: nick.isEmpty ? "What people see you as on IRC, with backups for when it's taken." : "Changes your nickname and its backups."
            ) {
                SetupGuideLaunch.open(.nick, app: app, uiState: uiState)
            }
            WelcomeSetupButton(
                systemImage: "circle.lefthalf.filled",
                title: "Customize Appearance",
                line: "Theme, layout and text size",
                hint: "The theme, the layout, the text size and the sidebar, a page at a time."
            ) {
                SetupGuideLaunch.open(.look, app: app, uiState: uiState)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: 560)
        .devTag("Welcome setup buttons", tokens: [ThemeKey.popoverBackground, ThemeKey.popoverBorder, ThemeKey.accentText])
    }

    /// Choose a Nickname, or once there's one, the nickname itself.
    static func nickTitle(nick: String) -> String {
        nick.isEmpty ? "Choose a Nickname" : nick
    }

    /// What it's for, or with a nickname, that it can change.
    static func nickLine(nick: String) -> String {
        nick.isEmpty ? "What people see you as on IRC" : "Your nickname · Change"
    }
}

/// One of the welcome screen's setup buttons: an icon, a title and a line
/// under it, on a card that fills its half.
private struct WelcomeSetupButton: View {
    @Environment(\.theme) private var theme
    let systemImage: String
    let title: String
    /// The title is your nickname: in your own color, as in a conversation.
    var isNick = false
    let line: String
    var spokenLabel: String?
    let hint: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(alignment: .center, spacing: 12) {
                Image(systemName: systemImage)
                    .font(.ui(size: 17, upTo: 30, weight: .medium))
                    .foregroundStyle(theme[ThemeKey.accentText])
                    .frame(width: 36, height: 36)
                    .background(Circle().fill(theme[ThemeKey.accent].opacity(0.14)))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.ui(size: 14, upTo: 28, weight: .semibold))
                        .foregroundStyle(isNick ? theme[ThemeKey.chatSelfNick] : theme[ThemeKey.chatForeground])
                        .lineLimit(isNick ? 1 : 2)
                        .truncationMode(.tail)
                    Text(line)
                        .font(.ui(size: 12, upTo: 24))
                        .foregroundStyle(theme[ThemeKey.chatSecondaryForeground])
                        .fixedSize(horizontal: false, vertical: true)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: Platform.isMac ? nil : 44, alignment: .leading)
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(WelcomeSetupButtonStyle())
        .accessibilityLabel(spokenLabel ?? title)
        .accessibilityHint(hint)
    }
}

/// The card under a welcome setup button: lighter on hover, dimmer as it's
/// pressed.
private struct WelcomeSetupButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        CardBody(configuration: configuration)
    }

    private struct CardBody: View {
        @Environment(\.theme) private var theme
        @Environment(\.increasesContrast) private var increasesContrast
        let configuration: ButtonStyleConfiguration
        @State private var isHovering = false

        var body: some View {
            configuration.label
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(theme[isHovering ? ThemeKey.sidebarHoverBackground : ThemeKey.popoverBackground])
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(theme[increasesContrast ? ThemeKey.chatSecondaryForeground : ThemeKey.popoverBorder], lineWidth: increasesContrast ? 1.5 : 1)
                )
                .opacity(configuration.isPressed ? 0.75 : 1)
                .onHover { isHovering = $0 }
                .linkPointer()
        }
    }
}
