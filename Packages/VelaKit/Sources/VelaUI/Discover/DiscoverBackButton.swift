// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI
import VelaCore
import VelaTheme

/// Back to the conversation Discover was opened from, at the start of
/// Discover's header in Focus, which has no tabs or sidebar beside it
/// (with tabs, they stay with Discover). "‹ #vela"; just the chevron at
/// the accessibility text sizes, where the name and "Discover" didn't fit
/// side by side. VoiceOver hears "Back to #vela".
struct DiscoverBackButton: View {
    @Environment(AppModel.self) private var app
    @Environment(UIState.self) private var uiState
    @Environment(\.theme) private var theme
    @LargeText private var isLargeText

    var body: some View {
        if let id = uiState.discoverReturnBufferID, let session = app.session(for: id.networkID),
           let buffer = id == session.serverBuffer.id ? session.serverBuffer : session.buffers.first(where: { $0.id == id }) {
            let name = BufferTitle.title(for: buffer, in: session)
            Button {
                app.select(buffer)
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "chevron.backward")
                        .font(.ui(size: 14, upTo: 24, weight: .semibold))
                    if !isLargeText {
                        Text(name)
                            .font(.ui(size: 14, weight: .medium))
                            .lineLimit(1)
                    }
                }
                .foregroundStyle(theme[ThemeKey.accent])
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Back to \(name)")
            .accessibilityLabel("Back to \(name)")
            #if os(iOS)
            .accessibilityShowsLargeContentViewer {
                Label("Back to \(name)", systemImage: "chevron.backward")
            }
            #endif
        }
    }
}
