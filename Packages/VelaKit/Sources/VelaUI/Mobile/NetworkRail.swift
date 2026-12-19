// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

#if os(iOS)
import SwiftUI
import VelaCore
import VelaStore
import VelaTheme

/// Your networks' icons in a rail, Discord-style, with one network's
/// channels and private conversations beside it (`RailChannelPanel`).
///
/// - `.overlay`, in a compact layout (`sidebar.compactStyle` is `rail`):
///   tapping a network slides its channels out over the conversation, and
///   tapping it again puts them away.
/// - `.beside`, with room (`sidebar.wideStyle` is `railAndChannels`): the
///   channels are always beside the rail, and tapping a network shows its
///   own. They follow the conversation you're in until you do. Where they
///   step back under the conversation for the member list's room
///   (`sidebarStepsBack`), tapping a network brings them forward, which
///   hides the member list.
struct NetworkRail: View {
    enum Placement {
        case overlay
        case beside
    }

    @Environment(AppModel.self) private var app
    @Environment(UIState.self) private var uiState
    @Environment(\.theme) private var theme
    /// Beside the channels, stepped back under the conversation.
    @Environment(\.sidebarStepsBack) private var stepsBack
    var placement = Placement.overlay

    static func width(for placement: Placement) -> CGFloat {
        placement == .beside ? 72 : 64
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: 10) {
                    ForEach(app.sidebarGroups) { group in
                        tile(group.network)
                        ForEach(group.children) { child in
                            tile(child)
                        }
                    }
                }
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity)
            }
            .scrollIndicators(.never)
            // In an iPad window, the first network below iPadOS's window
            // controls.
            .leavesRoomForWindowControls(.top)

            VStack(spacing: 2) {
                SidebarIconButton(systemImage: "safari", help: "Discover") {
                    DiscoverActions.show(app: app, uiState: uiState)
                }
                SidebarAddMenu()
                SidebarIconButton(systemImage: "gearshape", help: "Settings") {
                    uiState.showsSettings = true
                }
            }
            .padding(.bottom, 6)
        }
        .frame(width: Self.width(for: placement))
        .frame(maxHeight: .infinity)
        .background(theme[ThemeKey.railBackground])
        .overlay(alignment: .trailing) {
            Rectangle().fill(theme[ThemeKey.railBorder]).frame(width: 1)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Networks")
    }

    private func tile(_ session: NetworkSession) -> some View {
        let isCurrent = app.selectedBufferID?.networkID == session.id
        let isOpen: Bool
        switch placement {
        case .overlay:
            isOpen = uiState.compactPanel == .sidebar && uiState.railNetwork == session.id
        case .beside:
            isOpen = RailChannelPanel.shownNetwork(app: app, uiState: uiState) == session.id
        }
        return CompactNetworkTile(session: session, isCurrent: isCurrent, isOpen: isOpen, stepsBack: stepsBack) {
            switch placement {
            case .overlay:
                if isOpen {
                    uiState.compactPanel = nil
                } else {
                    uiState.railNetwork = session.id
                    uiState.compactPanel = .sidebar
                }
            case .beside:
                // Back to following the conversation when it's this one's.
                uiState.railNetwork = isCurrent ? nil : session.id
                if stepsBack { SidebarStepBack.bringForward(app.settings) }
            }
        }
    }
}

/// A network's icon in the rail: its initial, a bar beside the network
/// you're in, and a dot or a count for what's unread there.
private struct CompactNetworkTile: View {
    @Environment(AppModel.self) private var app
    @Environment(\.theme) private var theme
    let session: NetworkSession
    /// The selected conversation is on this network.
    let isCurrent: Bool
    /// Its channels are showing beside the rail.
    let isOpen: Bool
    /// The channels beside the rail have stepped back under the
    /// conversation: a tap brings them forward.
    var stepsBack = false
    let action: () -> Void
    /// With Reduce Motion the tile changes shape in place, without morphing.
    @Environment(\.reducesMotion) private var reduceMotion
    /// With Increase Contrast an offline network's tile is dimmed less.
    @Environment(\.increasesContrast) private var increasesContrast

    var body: some View {
        let activity = BufferActivity(aggregating: session.sidebarBuffers)
        let isOffline = session.connectionState == .disconnected
        let highlighted = isCurrent || isOpen

        Button(action: action) {
            Text(String(session.displayName.prefix(1)).uppercased())
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(theme[highlighted ? ThemeKey.sidebarActiveForeground : ThemeKey.sidebarForeground])
                .frame(width: 46, height: 46)
                .background {
                    RoundedRectangle(cornerRadius: highlighted ? 15 : 23, style: .continuous)
                        .fill(theme[highlighted ? ThemeKey.sidebarActiveBackground : ThemeKey.sidebarHoverBackground])
                }
                .overlay {
                    if isOffline {
                        RoundedRectangle(cornerRadius: highlighted ? 15 : 23, style: .continuous)
                            .strokeBorder(theme[ThemeKey.sidebarDisconnectedForeground], style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                    }
                }
                .opacity(isOffline ? ContrastStrength.secondaryOpacity(0.7, increasesContrast: increasesContrast) : 1)
                .overlay(alignment: .topTrailing) { badge(activity) }
                .frame(maxWidth: .infinity)
                .overlay(alignment: .leading) {
                    if isCurrent || activity.unread > 0 {
                        Capsule()
                            .fill(theme[ThemeKey.sidebarForeground])
                            .frame(width: 4, height: isCurrent ? 34 : 8)
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .animation(reduceMotion ? nil : .snappy(duration: 0.2), value: highlighted)
        .contextMenu {
            StepBackMenuItems(settings: app.settings, isShown: stepsBack)
            ServerContextMenuItems(session: session)
        }
        // The tile keeps its size in a rail of fixed width, whatever the
        // text size: at the accessibility sizes, a touch and hold shows the
        // network's name large, as tab bar items do.
        .accessibilityShowsLargeContentViewer {
            Label(session.displayName, systemImage: "network")
        }
        .accessibilityLabel(accessibilityLabel(activity, isOffline: isOffline))
        .accessibilityHint(SidebarStepBack.networkHint, isEnabled: stepsBack)
        // At the largest text sizes a touch and hold shows the name large,
        // not the menu: VoiceOver has it as an action.
        .accessibilityActions {
            if stepsBack {
                Button(SidebarStepBack.keepBothTitle) { SidebarStepBack.keepBoth(app.settings) }
            }
        }
        .accessibilityAddTraits(isCurrent ? .isSelected : [])
    }

    @ViewBuilder
    private func badge(_ activity: BufferActivity) -> some View {
        if activity.highlights > 0 {
            Text("\(activity.highlights)")
                .font(.system(size: 11, weight: .bold).monospacedDigit())
                .foregroundStyle(theme[ThemeKey.sidebarHighlightBadgeForeground])
                .padding(.horizontal, 5)
                .frame(minWidth: 18, minHeight: 18)
                .background(Capsule().fill(theme[ThemeKey.sidebarHighlightBadgeBackground]))
                .overlay(Capsule().stroke(theme[ThemeKey.railBackground], lineWidth: 2))
                .offset(x: 4, y: -4)
        }
    }

    private func accessibilityLabel(_ activity: BufferActivity, isOffline: Bool) -> String {
        var parts = [session.displayName]
        if isOffline { parts.append("offline") }
        if activity.highlights > 0 { parts.append("\(activity.highlights) mentions") } else if activity.unread > 0 { parts.append("unread") }
        return parts.joined(separator: ", ")
    }
}

/// One network's console, channels and private conversations, beside the
/// rail (`NetworkRail`).
struct RailChannelPanel: View {
    @Environment(AppModel.self) private var app
    @Environment(\.theme) private var theme
    @Environment(\.chatStyle) private var style
    let session: NetworkSession
    /// The keyboard is on the selected row (⌥⌘1, F6): it gets the ring,
    /// and the list keeps it in view as the arrows move it.
    var hasKeyboardFocus = false

    var body: some View {
        let buffers = session.sidebarBuffers
        let channels = buffers.filter { $0.kind == .channel }
        let queries = buffers.filter { $0.kind == .query }
        let twins = style.hidesPrefixWhenCut ? session.prefixTwins(among: channels) : []

        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                ConnectionIndicator(state: session.connectionState, size: 8)
                Text(session.displayName)
                    // 17 points at the default text size; at the largest
                    // sizes, smaller rather than a name broken mid-word.
                    .font(.ui(size: 14, weight: .semibold))
                    .foregroundStyle(theme[ThemeKey.sidebarForeground])
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 6)
            .frame(minHeight: 52)
            .contentShape(Rectangle())
            .contextMenu { ServerContextMenuItems(session: session) }
            .overlay(alignment: .bottom) {
                Rectangle().fill(theme[ThemeKey.sidebarBorder]).frame(height: 1)
            }

            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 1) {
                        row(session.serverBuffer)
                        if !channels.isEmpty {
                            sectionTitle("Channels")
                            ForEach(channels) { row($0, twins: twins) }
                        }
                        if !queries.isEmpty {
                            sectionTitle("Private Conversations")
                            ForEach(queries) { row($0) }
                        }
                    }
                    .padding(.horizontal, SidebarMetrics.outerInset)
                    .padding(.vertical, 8)
                }
                .scrollIndicators(.automatic)
                .onChange(of: app.selectedBufferID) { _, id in
                    if hasKeyboardFocus, let id { proxy.scrollTo(id) }
                }
            }
        }
        .background(theme[ThemeKey.sidebarBackground])
    }

    /// The network whose channels show beside the rail: the one last
    /// tapped, else the selected conversation's, else the first.
    static func shownNetwork(app: AppModel, uiState: UIState) -> UUID? {
        let id = uiState.railNetwork ?? app.selectedBufferID?.networkID
        return id.flatMap { app.session(for: $0)?.id } ?? app.sessions.first?.id
    }

    private func row(_ buffer: BufferModel, twins: Set<BufferID> = []) -> some View {
        SidebarBufferRow(
            buffer: buffer,
            session: session,
            isSelected: app.selectedBufferID == buffer.id,
            showsKeyboardFocus: hasKeyboardFocus && app.selectedBufferID == buffer.id,
            keepsGlyph: twins.contains(buffer.id)
        )
        .contextMenu { BufferContextMenuItems(buffer: buffer, session: session) }
        .id(buffer.id)
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title)
            .textCase(.uppercase)
            // 12 points at the default text size. Two lines at most at the
            // largest sizes, smaller if a word won't fit ("CONVERSATIONS").
            .font(.ui(size: 10, weight: .semibold))
            .lineLimit(2)
            .minimumScaleFactor(0.5)
            .tracking(0.6)
            .foregroundStyle(theme[ThemeKey.sidebarHeaderForeground])
            .padding(.horizontal, SidebarMetrics.rowPadding)
            .padding(.top, 14)
            .padding(.bottom, 4)
    }
}
#endif
