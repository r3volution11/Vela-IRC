// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

#if os(iOS)
import SwiftUI
import VelaCore
import VelaStore
import VelaTheme

/// The sidebar as a rail in a compact layout (`sidebar.compactStyle` is
/// `rail`): your networks' icons always at the edge, Discord-style. Tapping
/// one opens its channels beside the rail (`CompactChannelPanel`).
struct CompactNetworkRail: View {
    @Environment(AppModel.self) private var app
    @Environment(UIState.self) private var uiState
    @Environment(\.theme) private var theme

    static let width: CGFloat = 64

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

            VStack(spacing: 2) {
                SidebarAddMenu()
                SidebarIconButton(systemImage: "gearshape", help: "Settings") {
                    uiState.showsSettings = true
                }
            }
            .padding(.bottom, 6)
        }
        .frame(width: Self.width)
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
        let isOpen = uiState.compactPanel == .sidebar && uiState.compactRailNetwork == session.id
        return CompactNetworkTile(session: session, isCurrent: isCurrent, isOpen: isOpen) {
            if isOpen {
                uiState.compactPanel = nil
            } else {
                uiState.compactRailNetwork = session.id
                uiState.compactPanel = .sidebar
            }
        }
    }
}

/// A network's icon in the rail: its initial, a bar beside the network
/// you're in, and a dot or a count for what's unread there.
private struct CompactNetworkTile: View {
    @Environment(\.theme) private var theme
    let session: NetworkSession
    /// The selected conversation is on this network.
    let isCurrent: Bool
    /// Its channels are showing beside the rail.
    let isOpen: Bool
    let action: () -> Void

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
                .opacity(isOffline ? 0.7 : 1)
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
        .animation(.snappy(duration: 0.2), value: highlighted)
        .contextMenu { ServerContextMenuItems(session: session) }
        .accessibilityLabel(accessibilityLabel(activity, isOffline: isOffline))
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
/// rail.
struct CompactChannelPanel: View {
    @Environment(AppModel.self) private var app
    @Environment(\.theme) private var theme
    let session: NetworkSession

    var body: some View {
        let buffers = session.sidebarBuffers
        let channels = buffers.filter { $0.kind == .channel }
        let queries = buffers.filter { $0.kind == .query }

        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                ConnectionIndicator(state: session.connectionState, size: 8)
                Text(session.displayName)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(theme[ThemeKey.sidebarForeground])
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)
            .frame(height: 52)
            .contentShape(Rectangle())
            .contextMenu { ServerContextMenuItems(session: session) }
            .overlay(alignment: .bottom) {
                Rectangle().fill(theme[ThemeKey.sidebarBorder]).frame(height: 1)
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 1) {
                    row(session.serverBuffer)
                    if !channels.isEmpty {
                        sectionTitle("Channels")
                        ForEach(channels) { row($0) }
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
        }
        .background(theme[ThemeKey.sidebarBackground])
    }

    private func row(_ buffer: BufferModel) -> some View {
        SidebarBufferRow(
            buffer: buffer,
            session: session,
            isSelected: app.selectedBufferID == buffer.id,
            showsKeyboardFocus: false
        )
        .contextMenu { BufferContextMenuItems(buffer: buffer, session: session) }
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title)
            .textCase(.uppercase)
            .font(.system(size: 12, weight: .semibold))
            .tracking(0.6)
            .foregroundStyle(theme[ThemeKey.sidebarHeaderForeground])
            .padding(.horizontal, SidebarMetrics.rowPadding)
            .padding(.top, 14)
            .padding(.bottom, 4)
    }
}
#endif
