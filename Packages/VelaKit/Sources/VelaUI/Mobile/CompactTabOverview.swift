// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

#if os(iOS)
import SwiftUI
import VelaCore
import VelaIRC
import VelaStore
import VelaTheme

/// Every open conversation as cards, by network, with the last thing said
/// in each: the tabs' overview on iPhone, where a tab row shows only a few.
/// Opened from the tab row's grid button; tapping a card opens it.
struct CompactTabOverview: View {
    @Environment(AppModel.self) private var app
    @Environment(UIState.self) private var uiState
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss

    private let columns = [GridItem(.adaptive(minimum: 150), spacing: 10)]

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
            .background(theme[ThemeKey.sidebarBackground])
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

        return Button {
            app.select(buffer)
            dismiss()
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Text(BufferTitle.title(for: buffer, in: session))
                        .font(.ui(size: 13, weight: .semibold))
                        .foregroundStyle(theme[activity.isInactive ? ThemeKey.sidebarSecondaryForeground : ThemeKey.sidebarForeground])
                        .lineLimit(1)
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
                        Text(buffer.kind == .server ? "Network console" : "Nothing new")
                    }
                }
                .font(.ui(size: 11))
                .foregroundStyle(theme[ThemeKey.sidebarSecondaryForeground])
                .lineLimit(3)
                .frame(maxWidth: .infinity, alignment: .leading)
                Spacer(minLength: 0)
            }
            .padding(12)
            .frame(height: 104, alignment: .top)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(theme[ThemeKey.chatBackground]))
            .overlay {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(theme[isSelected ? ThemeKey.accent : ThemeKey.sidebarBorder], lineWidth: isSelected ? 2 : 1)
            }
            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
        .contextMenu { BufferContextMenuItems(buffer: buffer, session: session) }
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
#endif
