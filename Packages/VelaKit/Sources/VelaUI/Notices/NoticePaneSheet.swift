// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI
import VelaTheme
#if os(macOS)
import AppKit
#endif

/// A decision about one conversation, as a sheet over its pane alone (the
/// Mac and a full-screen iPad): the pane dims and leaves VoiceOver's reach
/// (the pane's view hides itself while it asks), and the sheet drops from
/// the top of it, as Safari's dialogs drop over one tab. The sidebar, the
/// other networks and the rest of the window go on.
///
/// The keyboard stays in the sheet: Tab goes round its field (and, with
/// keyboard navigation, its buttons). Esc, ⌘. and VoiceOver's escape
/// gesture pick `safeChoice` (Not Now, Cancel). The taken nickname's
/// question is one (`NickRequestPaneSheet`).
struct NoticePaneSheet<Actions: View>: View {
    @Environment(\.theme) private var theme
    @Environment(\.reducesMotion) private var reducesMotion
    @Environment(\.increasesContrast) private var increasesContrast
    let words: NoticeWords
    let safeChoice: () -> Void
    @ViewBuilder let actions: Actions
    @State private var arrived = false

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .top) {
                // Clicks on the dimmed pane stop here.
                theme[ThemeKey.chatBackground].opacity(increasesContrast ? 0.8 : 0.62)
                    .contentShape(Rectangle())
                    .onTapGesture {}
                    .accessibilityHidden(true)
                NoticeSheetPanel(words: words, width: max(0, min(440, proxy.size.width - 32))) {
                    actions
                }
                .padding(.top, 60)
                .offset(y: arrived || reducesMotion ? 0 : -40)
                .opacity(arrived ? 1 : 0)
                .accessibilityElement(children: .contain)
                .accessibilityAction(.escape) { safeChoice() }
                #if os(macOS)
                .onExitCommand { safeChoice() }
                #endif
                .onKeyPress(.escape) {
                    safeChoice()
                    return .handled
                }
                .onKeyPress(.tab) {
                    // Tab stays in the sheet: round its field, or with
                    // keyboard navigation on, its controls (SwiftUI moves
                    // the focus between those, and this keeps it from
                    // leaving at the ends).
                    Self.keepsTabInside() ? .handled : .ignored
                }
            }
        }
        .onAppear {
            withAnimation(.spring(duration: 0.45, bounce: 0.1)) { arrived = true }
        }
        .devTag("Pane sheet scrim", tokens: [ThemeKey.chatBackground])
    }

    /// Without keyboard navigation, a field is the sheet's only stop.
    static func keepsTabInside() -> Bool {
        #if os(macOS)
        !NSApp.isFullKeyboardAccessEnabled
        #else
        false
        #endif
    }
}
