// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI
import VelaCore
import VelaTheme

/// Vela's notice capsule, in the popover's colors: a symbol, a line or two
/// of text, and any buttons, as the connection bubble draws it. Used for
/// the short notices at the top of the window (a link Vela couldn't
/// follow) and, on iPhone and iPad, for Undo after leaving or closing a
/// channel and for Back to Recap after jumping from a Recap.
struct NoticeCapsule<Actions: View>: View {
    @Environment(\.theme) private var theme
    let systemImage: String
    /// The symbol's color; the accent's text color when nil.
    var symbolKey: String?
    let message: String
    /// The name the inspector shows for it.
    var devName = "Notice"
    @ViewBuilder var actions: Actions

    var body: some View {
        HStack(spacing: 8) {
            Group {
                if systemImage == UserMenu.recapSymbol {
                    RecapGlyph(size: 11)
                } else {
                    Image(systemName: systemImage)
                        .font(.ui(size: 11, weight: .semibold))
                }
            }
                .foregroundStyle(theme[symbolKey ?? ThemeKey.accentText])
                .accessibilityHidden(true)
            Text(message)
                .font(.ui(size: 12))
                .foregroundStyle(theme[ThemeKey.popoverForeground])
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
            actions
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(Capsule().fill(theme[ThemeKey.popoverBackground]))
        .overlay(Capsule().strokeBorder(theme[ThemeKey.popoverBorder], lineWidth: 1))
        .devTag(devName, tokens: [ThemeKey.popoverBackground, ThemeKey.popoverForeground, ThemeKey.popoverBorder])
    }
}

extension NoticeCapsule where Actions == EmptyView {
    init(systemImage: String, symbolKey: String? = nil, message: String, devName: String = "Notice") {
        self.init(systemImage: systemImage, symbolKey: symbolKey, message: message, devName: devName) { EmptyView() }
    }
}

/// A notice's button, link-like in the accent color, with a finger-sized
/// target around it (the connection bubble's Reconnect).
struct NoticeActionButton: View {
    @Environment(\.theme) private var theme
    let title: String
    var hint: String?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.ui(size: 12, weight: .semibold))
                .foregroundStyle(theme[ThemeKey.accentText])
                .touchTargetInset(10)
        }
        .buttonStyle(.plain)
        .touchTargetOutset(10)
        .accessibilityHint(hint ?? "")
    }
}

/// A notice's ×.
struct NoticeCloseButton: View {
    @Environment(\.theme) private var theme
    var label = "Close"
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark")
                .font(.ui(size: 10, weight: .bold))
                .foregroundStyle(theme[ThemeKey.popoverForeground])
                .frame(width: 16, height: 16)
                .touchTargetInset(14, edges: .all)
        }
        .buttonStyle(.plain)
        .touchTargetOutset(14, edges: .all)
        .help(label)
        .accessibilityLabel(label)
    }
}
