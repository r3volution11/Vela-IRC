// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI
import VelaCore
import VelaTheme

@MainActor
enum DiscoverActions {
    /// Shows Discover in place of the conversation.
    static func show(app: AppModel, uiState: UIState) {
        app.clearSelection()
        uiState.showsDiscover = true
        #if !os(macOS)
        uiState.compactPanel = nil
        #endif
    }
}

/// Discover, at the top of the sidebar, above the networks.
struct SidebarDiscoverRow: View {
    @Environment(AppModel.self) private var app
    @Environment(UIState.self) private var uiState
    @Environment(\.theme) private var theme
    @Environment(\.chatStyle) private var style
    @State private var hovering = false

    var body: some View {
        let isSelected = uiState.showsDiscover && app.selectedBufferID == nil
        let foreground = theme[isSelected ? ThemeKey.sidebarActiveForeground : ThemeKey.sidebarForeground]
        HStack(spacing: SidebarMetrics.iconGap) {
            Image(systemName: "safari")
                .font(.system(size: style.sidebarFontSize, weight: .medium))
                .foregroundStyle(theme[ThemeKey.accentText])
                .frame(width: SidebarMetrics.iconColumn)
            Text("Discover")
                .font(.system(size: style.sidebarFontSize, weight: isSelected ? .medium : .regular))
                .foregroundStyle(foreground)
            Spacer(minLength: 4)
        }
        .padding(.horizontal, SidebarMetrics.rowPadding)
        .frame(height: style.sidebarRowHeight)
        .background { SidebarRowBackground(isSelected: isSelected, isHovering: hovering) }
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .onTapGesture { DiscoverActions.show(app: app, uiState: uiState) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Discover")
        .accessibilityHint("Find channels about what you're into, on your networks and across IRC.")
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { DiscoverActions.show(app: app, uiState: uiState) }
    }
}
