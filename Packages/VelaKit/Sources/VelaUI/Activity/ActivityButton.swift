// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI
import VelaCore
import VelaStore
import VelaTheme

/// The Activity bell, at the trailing end of the channel buttons (the
/// header, the title-bar tabs, and the empty title strip when nothing is
/// selected), with a count of unread mentions. It opens the Activity list
/// in a popover, as Go → Activity (⇧⌘A) does. Hidden while
/// `activity.showButton` is off; the list then opens as a panel at the top
/// of the window (`ActivityOverlay`).
///
/// It reads only the unread count, not the entries, so recording a mention
/// redraws the bell and nothing else. The list is made while it's open and
/// dropped after it closes.
struct ActivityButton: View {
    @Environment(AppModel.self) private var app
    @Environment(UIState.self) private var uiState
    #if os(iOS)
    @Environment(\.theme) private var theme
    #endif

    /// The list's views outlive the popover only through its closing
    /// animation: SwiftUI keeps a closed popover's content otherwise, and
    /// with it the list's observation of every new entry.
    @State private var keepsContent = false

    static var help: String {
        "Activity (\(ShortcutGlyphs.string(for: VelaCommandCatalog.Shortcuts.activity)))"
    }

    var body: some View {
        if app.settings[.activityShowButton] {
            let unread = app.activity.unreadCount
            let isShown = uiState.isActivityShown
            IconButton(
                systemImage: "bell",
                help: Self.help,
                isActive: isShown || ActivitySnapshot.isRequested,
                accessibilityLabel: ActivityFormat.buttonAccessibilityLabel(unread: unread)
            ) {
                // A tap: the list leaves the keyboard where it is, unless
                // one is attached (⇧⌘A takes it, `activityWantsKeyboard`).
                uiState.activityWantsKeyboard = false
                uiState.isActivityShown.toggle()
            }
            .devTag(
                "ActivityButton",
                tokens: [
                    isShown ? ThemeKey.accent : ThemeKey.titleBarSecondaryForeground, ThemeKey.chatHoverBackground,
                    ThemeKey.activityBadgeBackground, ThemeKey.activityBadgeForeground,
                ]
            )
            .overlay(alignment: .topTrailing) {
                if let text = ActivityFormat.badgeText(for: unread) {
                    ActivityBadge(text: text)
                        .offset(x: 5, y: -3)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            .popover(isPresented: popoverBinding, arrowEdge: PopoverEdge.below) {
                if isShown || keepsContent {
                    ActivityListView { _ in uiState.isActivityShown = false }
                        #if os(iOS)
                        // A popover on iPhone too, under the bell, not a
                        // sheet with the list adrift in it.
                        .presentationCompactAdaptation(.popover)
                        .presentationBackground(theme[ThemeKey.popoverBackground])
                        #endif
                }
            }
            .onChange(of: isShown) { _, shown in
                guard !shown else {
                    keepsContent = true
                    return
                }
                Task {
                    try? await Task.sleep(for: .milliseconds(400))
                    if !uiState.isActivityShown { keepsContent = false }
                }
            }
            .modifier(ActivitySnapshotAnchor())
        }
    }

    /// The popover follows `UIState.isActivityShown`; a snapshot draws the
    /// list in the window instead (`ActivitySnapshot`).
    private var popoverBinding: Binding<Bool> {
        Binding(
            get: { uiState.isActivityShown && !ActivitySnapshot.isRequested },
            set: { uiState.isActivityShown = $0 }
        )
    }
}

/// The count on the bell, in `activity.badgeBackground` and
/// `activity.badgeForeground`.
struct ActivityBadge: View {
    @Environment(\.theme) private var theme
    let text: String

    var body: some View {
        Text(text)
            // On the bell, which keeps its size at every text size.
            .font(.ui(size: 9, upTo: 15, weight: .bold).monospacedDigit())
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 3.5)
            .frame(minWidth: 14, minHeight: 14)
            .foregroundStyle(theme[ThemeKey.activityBadgeForeground])
            .background(Capsule().fill(theme[ThemeKey.activityBadgeBackground]))
            .devTag(
                "ActivityButton badge",
                tokens: [ThemeKey.activityBadgeBackground, ThemeKey.activityBadgeForeground],
                font: .system(size: 9, weight: .bold).monospacedDigit(),
                padding: EdgeInsets(top: 0, leading: 3.5, bottom: 0, trailing: 3.5)
            )
    }
}
