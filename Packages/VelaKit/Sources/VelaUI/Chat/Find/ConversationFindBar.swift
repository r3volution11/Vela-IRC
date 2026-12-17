// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

#if os(macOS)
import AppKit
import SwiftUI
import VelaCore
import VelaTheme

/// Find in Conversation on the Mac: a bar across the conversation, under
/// the title bar and the tabs, as Safari's and Xcode's are. The field, how
/// many it found ("4 of 17"), ↑ for the next match (older) and ↓ for the
/// previous one (newer), and Done.
///
/// In the field: Return goes to the next match and ⇧Return to the
/// previous one, as ↑ and ↓ do; ⌘G and ⇧⌘G work wherever the keys are
/// (Edit → Find); Esc closes it, as Done does, and the message box gets
/// the keys back.
struct ConversationFindBar: View {
    @Environment(UIState.self) private var uiState
    @Environment(\.theme) private var theme
    @Environment(\.increasesContrast) private var increasesContrast
    let find: ConversationFindModel
    let buffer: BufferModel

    var body: some View {
        HStack(spacing: 8) {
            field
                .frame(maxWidth: 420)
            Text(find.countText)
                .font(.ui(size: 12).monospacedDigit())
                .foregroundStyle(theme[ThemeKey.titleBarSecondaryForeground])
                .fixedSize()
                .accessibilityLabel(ConversationFindMatching.countAccessibilityLabel(current: find.current, count: find.matches.count, query: find.searchedQuery))
            HStack(spacing: 2) {
                stepButton("chevron.up", label: "Next Match", hint: "Older", help: "Next match, older (⌘G)", delta: 1)
                stepButton("chevron.down", label: "Previous Match", hint: "Newer", help: "Previous match, newer (⇧⌘G)", delta: -1)
            }
            Spacer(minLength: 0)
            Button("Done") { uiState.closeConversationFind() }
                .buttonStyle(.plain)
                .font(.ui(size: 12.5, weight: .medium))
                .foregroundStyle(theme[ThemeKey.accentText])
                .padding(.horizontal, 6)
                .help("Close the find bar (Esc)")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(theme[ThemeKey.chatFindBarBackground])
        .overlay(alignment: .bottom) {
            Rectangle().fill(theme[ThemeKey.chatFindBarBorder]).frame(height: 1)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Find in Conversation")
        .devTag("Find bar", tokens: [ThemeKey.chatFindBarBackground, ThemeKey.chatFindBarBorder, ThemeKey.inputBackground, ThemeKey.focusBorder])
    }

    private var field: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .font(.ui(size: 12, weight: .medium))
                .foregroundStyle(theme[ThemeKey.inputPlaceholder])
                .accessibilityHidden(true)
            PaletteSearchField(
                text: Binding(get: { find.query }, set: { find.setQuery($0) }),
                placeholder: "Find in \(buffer.name)",
                accessibilityLabel: "Find in \(buffer.name)",
                font: .ui(size: 13),
                textColor: theme.color(ThemeKey.inputForeground).platformColor,
                placeholderColor: theme.color(ThemeKey.inputPlaceholder).platformColor,
                caretColor: theme.color(ThemeKey.accent).platformColor,
                selectionColor: theme.color(ThemeKey.chatSelectionBackground).platformColor,
                onTextChange: { _ in },
                onKey: handle,
                accessibilityHint: "Return for the next match, older; Shift-Return for the previous one"
            )
            // ⌘F again, while it's open: a new field takes the keys.
            .id(find.focusRequest)
            .frame(height: 17)
        }
        .padding(.horizontal, 8)
        .frame(height: 26)
        .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(theme[ThemeKey.inputBackground]))
        .overlay(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .strokeBorder(theme[ThemeKey.focusBorder], lineWidth: 1.5 + (increasesContrast ? 0.5 : 0))
        )
        .help("Find in Conversation (⌘F)")
    }

    private func stepButton(_ symbol: String, label: String, hint: String, help: String, delta: Int) -> some View {
        let isEnabled = !find.matches.isEmpty
        return Button { find.step(delta) } label: {
            Image(systemName: symbol)
                .font(.ui(size: 12, weight: .semibold))
                .frame(width: 26, height: 24)
                .foregroundStyle(theme[isEnabled ? ThemeKey.titleBarForeground : ThemeKey.titleBarSecondaryForeground])
                .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(theme[ThemeKey.chatHoverBackground]))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .help(help)
        .accessibilityLabel(label)
        .accessibilityHint(hint)
    }

    private func handle(_ key: PaletteKey) -> Bool {
        switch key {
        case .submit:
            // ⇧Return: the previous match, newer, as in Safari.
            find.step(NSApp.currentEvent?.modifierFlags.contains(.shift) == true ? -1 : 1)
        case .up: find.step(1)
        case .down: find.step(-1)
        case .cancel: uiState.closeConversationFind()
        default: return false
        }
        return true
    }
}
#endif
