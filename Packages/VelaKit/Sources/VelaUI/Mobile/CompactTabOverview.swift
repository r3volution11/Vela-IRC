// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI
import VelaCore
import VelaIRC
import VelaStore
import VelaTheme

/// What VoiceOver says for the tab overview's cards and network headings
/// (iPhone): each card one stop, the way it reads to the eye.
enum TabOverviewDescriptions {
    /// A card: its name, what's waiting (as the tabs say it, "3 unread",
    /// "not joined", "disconnected"), then the last thing said: "#vela, 2
    /// mentions, wren: see you there".
    static func card(name: String, status: String, lastNick: String?, lastText: String?, empty: String) -> String {
        let last: String
        if let lastText {
            last = [lastNick, lastText].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ": ")
        } else {
            last = empty
        }
        return [name, status, last].filter { !$0.isEmpty }.joined(separator: ", ")
    }

    /// A network's heading, with what its dot shows: "Libera.Chat,
    /// Connecting".
    static func network(name: String, connection: IRCConnectionState) -> String {
        "\(name), \(TabDescriptions.connection(connection))"
    }
}

#if os(iOS)
/// Every open conversation as cards, by network, with the last thing said
/// in each: the tabs' overview on iPhone, where a tab row shows only a few.
/// Opened from the tab row's grid button; tapping a card opens it.
struct CompactTabOverview: View {
    @Environment(AppModel.self) private var app
    @Environment(UIState.self) private var uiState
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss
    /// A sheet, outside the window `MobileRootView` lays out again for a new
    /// text size: read here, so the cards follow it while they're open.
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    /// A card's height at the default text size, taller with the text.
    @ScaledMetric private var cardHeight: CGFloat = 104

    /// Two cards or more to a row; one, the screen's width, at the
    /// accessibility text sizes.
    private var columns: [GridItem] {
        [GridItem(.adaptive(minimum: dynamicTypeSize.isAccessibilitySize ? 280 : 150), spacing: 10)]
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 18) {
                    ForEach(app.sidebarGroups) { group in
                        network(group.network)
                        ForEach(group.children) { network($0) }
                    }
                }
                .padding(16)
            }
            .id(dynamicTypeSize)
            .background(theme[ThemeKey.sidebarBackground])
            // Undo after closing a card's conversation: here, over the
            // window's own notices, which the overview covers.
            .overlay(alignment: .bottom) {
                if let offer = app.undoOffer {
                    UndoNotice(offer: offer)
                        .padding(.horizontal, 24)
                        .padding(.bottom, 16)
                }
            }
            .navigationTitle("Conversations")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private func network(_ session: NetworkSession) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                ConnectionIndicator(state: session.connectionState, size: 7)
                Text(session.displayName)
                    .textCase(.uppercase)
                    .font(.ui(size: 11, weight: .semibold))
                    .tracking(0.6)
                    .foregroundStyle(theme[ThemeKey.sidebarHeaderForeground])
            }
            .padding(.horizontal, 4)
            // The dot is hidden from VoiceOver; its state is in the words.
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(TabOverviewDescriptions.network(name: session.displayName, connection: session.connectionState))
            .accessibilityAddTraits(.isHeader)
            LazyVGrid(columns: columns, spacing: 10) {
                card(session.serverBuffer, in: session)
                ForEach(session.sidebarBuffers) { card($0, in: session) }
            }
        }
    }

    private func card(_ buffer: BufferModel, in session: NetworkSession) -> some View {
        let isSelected = app.selectedBufferID == buffer.id
        let activity = BufferActivity(buffer: buffer, session: session)
        let last = buffer.lines.last(where: \.kind.isConversation)
        let empty = buffer.kind == .server ? "Network console" : "Nothing new"
        let close = ChannelActions.closeAction(for: buffer, in: session, app: app)

        return Button {
            app.select(buffer)
            dismiss()
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Text(BufferTitle.title(for: buffer, in: session))
                        .font(.ui(size: 13, weight: .semibold))
                        .foregroundStyle(theme[activity.isInactive ? ThemeKey.sidebarSecondaryForeground : ThemeKey.sidebarForeground])
                        .lineLimit(1, largeText: 2)
                    Spacer(minLength: 0)
                    // The sidebar's badge: an "@" on mentions with
                    // Differentiate Without Color, and VoiceOver says
                    // "mentions" or "unread" after the count.
                    if activity.hasHighlights {
                        UnreadBadge(count: activity.highlights, isHighlight: true)
                    } else if activity.unread > 0 {
                        UnreadBadge(count: activity.unread)
                    }
                }
                Group {
                    if let last {
                        Text("\(Text(last.nick ?? "").fontWeight(.semibold)) \(IRCFormatting.strip(last.text))")
                    } else {
                        Text(empty)
                    }
                }
                .font(.ui(size: 11))
                .foregroundStyle(theme[ThemeKey.sidebarSecondaryForeground])
                .lineLimit(3)
                .frame(maxWidth: .infinity, alignment: .leading)
                Spacer(minLength: 0)
            }
            .padding(12)
            .frame(height: cardHeight, alignment: .top)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(theme[ThemeKey.chatBackground]))
            .overlay {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(theme[isSelected ? ThemeKey.accent : ThemeKey.sidebarBorder], lineWidth: isSelected ? 2 : 1)
            }
            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
        .contextMenu { BufferContextMenuItems(buffer: buffer, session: session) }
        // One stop per card, its badge in words ("3 unread"), not a bare
        // number.
        .accessibilityLabel(TabOverviewDescriptions.card(
            name: BufferTitle.title(for: buffer, in: session),
            status: TabDescriptions.bufferValue(buffer, in: session),
            lastNick: last?.nick,
            lastText: last.map { IRCFormatting.strip($0.text) },
            empty: empty
        ))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        // A tab's ×, as on the tab row.
        .accessibilityActions {
            if let close {
                Button(close.title) { ChannelActions.closeTab(buffer, app: app, uiState: uiState) }
            }
        }
    }
}
#endif
