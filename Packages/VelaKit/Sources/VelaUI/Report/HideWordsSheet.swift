// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI
import VelaCore
import VelaIRC
import VelaTheme

/// Hide Messages Like This…: adds a word or phrase to the word filter
/// (`chat.hiddenWords`). Filled in with the text selected in the message;
/// otherwise it offers the message's words to pick from, or to type one.
/// Return hides; Esc cancels.
struct HideWordsSheet: View {
    @Environment(AppModel.self) private var app
    @Environment(UIState.self) private var uiState
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss
    let request: HideWordsRequest

    @State private var phrase: String
    @FocusState private var fieldFocused: Bool

    init(request: HideWordsRequest) {
        self.request = request
        _phrase = State(initialValue: request.phrase ?? "")
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("Hide Messages Like This")
                    .font(.ui(size: 15, weight: .semibold))
                    .foregroundStyle(foreground)
                    .accessibilityAddTraits(.isHeader)
                Text("Messages from others that say this word or phrase show as one line you can open, in every channel and private conversation. They don't notify you, count as unread, show in Activity or go to Catch Me Up, Recap or an AI provider.")
                    .font(.ui(size: 13))
                    .foregroundStyle(foreground)
                    .fixedSize(horizontal: false, vertical: true)
                TextField("Word or phrase", text: $phrase, prompt: Text("A word or phrase"))
                    .textFieldStyle(.roundedBorder)
                    .font(.ui(size: 13))
                    .autocorrectionDisabled()
                    #if os(iOS)
                    .textInputAutocapitalization(.never)
                    #endif
                    .focused($fieldFocused)
                    .onSubmit(hide)
                    .accessibilityLabel("Word or phrase to hide")
                let words = Self.words(in: request.line.text)
                if request.phrase == nil, !words.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Or pick one from the message:")
                            .font(.ui(size: 12))
                            .foregroundStyle(secondary)
                        FlowLayout(spacing: 6, lineSpacing: 6) {
                            ForEach(words, id: \.self) { word in
                                Button(word) { phrase = word }
                                    .buttonStyle(ThemedButtonStyle())
                                    .accessibilityLabel("Use \(word)")
                            }
                        }
                    }
                }
                Text("Whole words only, whatever their case or accents. Change the list in Settings → Messages → Hidden Words.")
                    .font(.ui(size: 11.5))
                    .foregroundStyle(secondary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack {
                    Spacer()
                    Button("Cancel") { dismiss() }
                        .buttonStyle(ThemedButtonStyle())
                        .keyboardShortcut(.cancelAction)
                    Button("Hide", action: hide)
                        .buttonStyle(ThemedButtonStyle(prominent: true))
                        .keyboardShortcut(.defaultAction)
                        .disabled(HiddenWordsFilter.normalized(phrase) == nil)
                }
            }
            .padding(20)
        }
        .presentationWidth(420)
        #if os(macOS)
        .frame(minHeight: 260, idealHeight: 340, maxHeight: 560)
        #endif
        .background(theme[ThemeKey.popoverBackground])
        .onAppear { fieldFocused = true }
    }

    private func hide() {
        guard let word = app.addHiddenWord(phrase) else { return }
        KeyboardAnnouncement.post("Hiding messages that say \(word)")
        dismiss()
    }

    /// The message's words to offer, in order, each once, ignoring case:
    /// at least two letters, at most ``wordLimit`` of them.
    static func words(in text: String) -> [String] {
        let plain = IRCFormatting.strip(text)
        var seen: Set<String> = []
        var words: [String] = []
        let pieces = plain.split { !($0.isLetter || $0.isNumber || $0 == "'" || $0 == "’") }
        for piece in pieces {
            let word = String(piece).trimmingCharacters(in: CharacterSet(charactersIn: "'’"))
            guard word.count >= 2, word.contains(where: \.isLetter), seen.insert(word.lowercased()).inserted else { continue }
            words.append(word)
            if words.count == wordLimit { break }
        }
        return words
    }

    static let wordLimit = 30

    private var foreground: Color { theme[ThemeKey.popoverForeground] }
    private var secondary: Color { theme[ThemeKey.popoverForeground].opacity(0.72) }
}
