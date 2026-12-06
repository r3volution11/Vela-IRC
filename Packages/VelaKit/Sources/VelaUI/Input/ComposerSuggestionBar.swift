// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

#if os(iOS)
import SwiftUI
import VelaCore
import VelaTheme

/// Tab completion for a touch screen: a row over the message box offering
/// what Tab would for the word being typed (`ComposerSuggestions`). People
/// show in their nick colors, people who spoke here lately first; a tap
/// completes the word as Tab does (`wren: ` to start a message).
struct ComposerSuggestionBar: View {
    @Environment(\.theme) private var theme
    @Environment(\.chatStyle) private var style
    let suggestions: ComposerSuggestions
    let buffer: BufferModel
    let session: NetworkSession
    let pick: (String) -> Void

    var body: some View {
        // As wide as its suggestions, and scrolling sideways once they
        // don't fit.
        ViewThatFits(in: .horizontal) {
            row
            ScrollView(.horizontal) { row }
                .scrollIndicators(.never)
        }
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(theme[ThemeKey.popoverBackground])
                .shadow(color: theme[ThemeKey.windowBackground].opacity(theme.kind == .dark ? 0.5 : 0.18), radius: 6, y: 2)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(theme[ThemeKey.popoverBorder], lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .frame(maxWidth: .infinity, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Suggestions")
        .devTag("Suggestions", tokens: [ThemeKey.popoverBackground, ThemeKey.popoverBorder, ThemeKey.inputBackground, ThemeKey.inputBorder])
    }

    private var row: some View {
        HStack(spacing: 6) {
            ForEach(suggestions.candidates, id: \.self) { candidate in
                Button {
                    pick(candidate)
                } label: {
                    Text(ComposerSuggestions.title(for: candidate))
                        .font(.ui(size: 14, weight: .medium))
                        .foregroundStyle(color(for: candidate))
                        .lineLimit(1)
                        .padding(.horizontal, 12)
                        .frame(minHeight: 32)
                        .background(Capsule().fill(theme[ThemeKey.inputBackground]))
                        .overlay(Capsule().strokeBorder(theme[ThemeKey.inputBorder], lineWidth: 1))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(ComposerSuggestions.title(for: candidate))
                .accessibilityHint("Completes the word you're typing")
            }
        }
        .padding(6)
    }

    /// A nick in its color; a command, channel or emoji in the text's.
    private func color(for candidate: String) -> Color {
        let word = suggestions.word
        if word.hasPrefix("/") || word.hasPrefix(":") || word.hasPrefix("#") || session.isupport.isChannel(word) {
            return theme[ThemeKey.inputForeground]
        }
        let nick = ComposerSuggestions.title(for: candidate)
        return theme.nickDisplayColor(nick, isSelf: nick == session.nick, colorNicks: style.colorNicks, in: buffer)
    }
}
#endif
