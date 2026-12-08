// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI
import VelaCore
import VelaTheme

/// A round initials avatar tinted with the nick's theme color.
struct AvatarView: View {
    @Environment(\.theme) private var theme
    let nick: String
    var size: CGFloat = 32
    /// The conversation the avatar is shown in, whose nick colors it uses.
    var buffer: BufferModel? = nil
    /// Your own avatar, in your nick's color (`chat.selfNick`) as everywhere.
    var isSelf = false

    var body: some View {
        let color = isSelf ? theme.color(ThemeKey.chatSelfNick) : theme.nickColor(for: nick, in: buffer)
        ZStack {
            Circle().fill(color.color.opacity(theme.kind == .dark ? 0.28 : 0.2))
            Circle().strokeBorder(color.color.opacity(0.45), lineWidth: 1)
            Text(Self.initials(for: nick))
                .font(.system(size: size * 0.42, weight: .semibold, design: .rounded))
                .foregroundStyle(color.color)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    static func initials(for nick: String) -> String {
        let letters = nick.unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) }
        guard let first = letters.first else { return "?" }
        return String(Character(first)).uppercased()
    }
}

/// Unread count badge; highlight badges use the highlight colors.
///
/// With Differentiate Without Color, a mention badge starts with "@", so
/// it doesn't need its color to tell it from an unread count. An "@" rather
/// than another shape: it reads at a badge's size, in any theme, and it's
/// what a mention is on IRC.
struct UnreadBadge: View {
    @Environment(\.theme) private var theme
    @Environment(\.differentiatesWithoutColor) private var differentiatesWithoutColor
    let count: Int
    var isHighlight = false
    /// The count's size, from rows that size their text themselves (the
    /// sidebar's and the tabs' come from `ChatStyle`, already scaled on
    /// iPhone and iPad). Nil: 10 points on the Mac, scaled with the text
    /// size on iPhone and iPad as `Font.ui` is.
    var fontSize: CGFloat? = nil

    var body: some View {
        let fontSize = fontSize ?? Platform.uiSize(10)
        Text(Self.text(count: count, isHighlight: isHighlight, differentiatesWithoutColor: differentiatesWithoutColor))
            .font(.system(size: fontSize, weight: .semibold).monospacedDigit())
            .padding(.horizontal, 5)
            .frame(minWidth: fontSize + 8, minHeight: fontSize + 6)
            .foregroundStyle(theme[isHighlight ? ThemeKey.sidebarHighlightBadgeForeground : ThemeKey.sidebarBadgeForeground])
            .background(
                Capsule().fill(theme[isHighlight ? ThemeKey.sidebarHighlightBadgeBackground : ThemeKey.sidebarBadgeBackground])
            )
            .devTag(
                isHighlight ? "Mention badge" : "Unread badge",
                tokens: isHighlight
                    ? [ThemeKey.sidebarHighlightBadgeBackground, ThemeKey.sidebarHighlightBadgeForeground]
                    : [ThemeKey.sidebarBadgeBackground, ThemeKey.sidebarBadgeForeground],
                font: .system(size: fontSize, weight: .semibold).monospacedDigit(),
                padding: EdgeInsets(top: 0, leading: 5, bottom: 0, trailing: 5)
            )
            .accessibilityLabel(Self.accessibilityLabel(count: count, isHighlight: isHighlight))
    }

    /// What the badge shows: the count ("999+" past 999), after an "@" on
    /// a mention badge with Differentiate Without Color.
    nonisolated static func text(count: Int, isHighlight: Bool, differentiatesWithoutColor: Bool) -> String {
        let number = count > 999 ? "999+" : "\(count)"
        return isHighlight && differentiatesWithoutColor ? "@" + number : number
    }

    /// What VoiceOver says for the badge where it's read on its own: "1
    /// mention", "3 unread". The "@" isn't spoken.
    nonisolated static func accessibilityLabel(count: Int, isHighlight: Bool) -> String {
        guard isHighlight else { return "\(count) unread" }
        return count == 1 ? "1 mention" : "\(count) mentions"
    }
}

/// An "@" for a mention where there's no count to badge (unread counts
/// hidden): with Differentiate Without Color, in place of a dot that only
/// its color told from an unread one. Hidden from VoiceOver; the row says
/// "mentions".
struct MentionMark: View {
    @Environment(\.theme) private var theme
    /// Its color token: the color the plain mention dot would have.
    let key: String
    let size: CGFloat

    var body: some View {
        Image(systemName: "at")
            .font(.system(size: size, weight: .bold))
            .foregroundStyle(theme[key])
            .accessibilityHidden(true)
    }
}

/// Button style drawn entirely from theme tokens.
struct ThemedButtonStyle: ButtonStyle {
    var prominent = false

    func makeBody(configuration: Configuration) -> some View {
        ThemedButtonBody(configuration: configuration, prominent: prominent)
    }

    /// The fill token: `button.hoverBackground` under the pointer for a
    /// primary button. A secondary button has no hover color of its own.
    static func fillKey(prominent: Bool, isHovering: Bool) -> String {
        guard prominent else { return ThemeKey.buttonSecondaryBackground }
        return isHovering ? ThemeKey.buttonHoverBackground : ThemeKey.buttonBackground
    }
}

private struct ThemedButtonBody: View {
    @Environment(\.theme) private var theme
    @Environment(\.isEnabled) private var isEnabled
    let configuration: ButtonStyleConfiguration
    let prominent: Bool

    @State private var isHovering = false

    var body: some View {
        configuration.label
            .font(.ui(size: 13, weight: .medium))
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
            .foregroundStyle(theme[prominent ? ThemeKey.buttonForeground : ThemeKey.buttonSecondaryForeground])
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(theme[ThemedButtonStyle.fillKey(prominent: prominent, isHovering: isHovering && isEnabled)])
                    .opacity(configuration.isPressed ? 0.8 : 1)
            )
            .devTag(
                prominent ? "Button (primary)" : "Button",
                tokens: [
                    ThemedButtonStyle.fillKey(prominent: prominent, isHovering: isHovering && isEnabled),
                    prominent ? ThemeKey.buttonForeground : ThemeKey.buttonSecondaryForeground,
                ],
                font: .system(size: 13, weight: .medium),
                padding: EdgeInsets(top: 6, leading: 14, bottom: 6, trailing: 14)
            )
            .opacity(isEnabled ? 1 : 0.45)
            .contentShape(Rectangle())
            .onHover { isHovering = $0 }
    }
}

/// Small borderless icon button for headers and toolbars.
struct IconButton: View {
    @Environment(\.theme) private var theme
    let systemImage: String
    let help: String
    var isActive = false
    /// What VoiceOver says, when it's more than the tooltip ("Activity, 3
    /// unread" for "Activity (⇧⌘A)").
    var accessibilityLabel: String? = nil
    /// For a button that turns something on and off (the member list,
    /// inline media): whether it's on. VoiceOver then hears a toggle and
    /// its state, since the tint alone shows it only to the eye. Give it
    /// an `accessibilityLabel` naming the thing ("Member List"), not the
    /// tooltip's action ("Hide Member List"), so the name doesn't change
    /// under VoiceOver as the state does. Nil for a plain button.
    var isSelected: Bool? = nil
    let action: () -> Void

    @State private var hovering = false

    /// A pointer's size on the Mac; a finger's, 44 points, on iPhone and iPad.
    #if os(macOS)
    private static let size = CGSize(width: 26, height: 24)
    #else
    private static let size = CGSize(width: 44, height: 44)
    #endif

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                // A toolbar's buttons keep their size at every text size,
                // as the system's bars do: the glyph grows only so far, and
                // a touch and hold shows the name large (the Large Content
                // Viewer, at the accessibility sizes).
                .font(.ui(size: 13, upTo: 24, weight: .medium))
                .frame(width: Self.size.width, height: Self.size.height)
                .foregroundStyle(theme[isActive ? ThemeKey.accent : ThemeKey.titleBarSecondaryForeground])
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(hovering ? theme[ThemeKey.chatHoverBackground] : .clear)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(help)
        #if os(iOS)
        .accessibilityShowsLargeContentViewer {
            Label(accessibilityLabel ?? help, systemImage: systemImage)
        }
        #endif
        .accessibilityLabel(accessibilityLabel ?? help)
        .accessibilityAddTraits(toggleTraits)
        .onHover { hovering = $0 }
    }

    private var toggleTraits: AccessibilityTraits {
        guard let isSelected else { return [] }
        return isSelected ? [.isToggle, .isSelected] : .isToggle
    }
}
