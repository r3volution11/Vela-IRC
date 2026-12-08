// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation

/// The message box's text rules that don't depend on the text view: the
/// Mac's `NSTextView` and iOS's `UITextView` (`ComposerTextView`) share
/// them. Ranges and offsets are UTF-16, as both text views use.
nonisolated enum ComposerEditing {
    /// A `:shortcode:` just typed, ending at `caret`: the range to replace
    /// and the emoji that replaces it. Nil unless it's a known code that
    /// starts the text or follows a space.
    static func emojiShortcode(endingAt caret: Int, in text: NSString) -> (range: NSRange, emoji: String)? {
        guard caret >= 3, caret <= text.length, text.character(at: caret - 1) == 0x3A else { return nil }
        var start = caret - 2
        while start >= 0, caret - start <= 40 {
            let character = text.character(at: start)
            if character == 0x3A { break }
            guard isShortcodeCharacter(character) else { return nil }
            start -= 1
        }
        guard start >= 0, caret - start > 2, text.character(at: start) == 0x3A else { return nil }
        if start > 0, !isSpace(text.character(at: start - 1)) { return nil }
        let code = text.substring(with: NSRange(location: start + 1, length: caret - start - 2))
        guard let emoji = EmojiShortcodes.emoji(for: code) else { return nil }
        return (NSRange(location: start, length: caret - start), emoji)
    }

    /// The word before `caret` that Tab completes, and whether it starts a
    /// line (where a nick gets a colon). Nil right after a space.
    static func completionWord(endingAt caret: Int, in text: NSString) -> (range: NSRange, word: String, atLineStart: Bool)? {
        guard caret <= text.length else { return nil }
        var start = caret
        while start > 0, !isSpace(text.character(at: start - 1)) {
            start -= 1
        }
        guard start < caret else { return nil }
        let range = NSRange(location: start, length: caret - start)
        let atLineStart = start == 0 || text.character(at: start - 1) == 0x0A
        return (range, text.substring(with: range), atLineStart)
    }

    /// Smart punctuation and its plain form: what goes into IRC syntax,
    /// where a curly quote or a long dash would break it.
    static let smartPunctuation: [String: String] = [
        "\u{201C}": "\"", "\u{201D}": "\"", "\u{2018}": "'", "\u{2019}": "'", "\u{2014}": "--", "\u{2013}": "-",
    ]

    static func isSpace(_ character: unichar) -> Bool {
        guard let scalar = Unicode.Scalar(character) else { return false }
        return CharacterSet.whitespacesAndNewlines.contains(scalar)
    }

    private static func isShortcodeCharacter(_ character: unichar) -> Bool {
        switch character {
        case 0x30...0x39, 0x41...0x5A, 0x61...0x7A, 0x5F, 0x2B, 0x2D: true // 0-9 A-Z a-z _ + -
        default: false
        }
    }
}

/// What the suggestion bar over the message box offers (iPhone and iPad):
/// Tab completion's candidates for the word before the caret, as it's
/// typed, since an on-screen keyboard has no Tab.
nonisolated struct ComposerSuggestions: Equatable, Sendable {
    /// The word being completed, as typed.
    var word: String
    /// Full replacements, Tab's order, each with its separator (`wren: `).
    var candidates: [String]

    /// What a candidate shows as: without its separator.
    static func title(for candidate: String) -> String {
        var title = candidate
        while let last = title.last, last == " " || last == ":" { title.removeLast() }
        return title.isEmpty ? candidate : title
    }

    /// The most the bar offers.
    static let maxShown = 8

    /// Whether `word` gets suggestions as it's typed: a command after `/`
    /// starting a line, an emoji after `:` and two letters, every channel
    /// after `#` and everyone after `@`, and otherwise a nick once two
    /// letters are typed.
    static func suggests(_ word: String, atLineStart: Bool) -> Bool {
        if word.hasPrefix("/") { return atLineStart && word.count >= 2 && !word.hasPrefix("//") }
        if word.hasPrefix(":") { return word.count >= 3 }
        if word.hasPrefix("#") || word.hasPrefix("@") { return true }
        return word.count >= 2
    }

    /// What VoiceOver says when the bar appears: Tab's first choice and
    /// how many there are, "3 suggestions, first wren". Said once as it
    /// appears, not again for each letter typed while it stays.
    var announcement: String {
        guard let first = candidates.first else { return "" }
        let name = Self.title(for: first)
        if candidates.count == 1 { return "Suggestion: \(name)" }
        return "\(candidates.count) suggestions, first \(name)"
    }

    /// What VoiceOver says after Tab (or ⇧Tab) puts in `candidate`, the
    /// `index`th of `count` (from 0): "wren, 2 of 5", or "wren" when it's
    /// the only one. The text changes with no other word from VoiceOver.
    static func completionAnnouncement(_ candidate: String, index: Int, count: Int) -> String {
        let name = title(for: candidate)
        guard count > 1 else { return name }
        return "\(name), \(index + 1) of \(count)"
    }
}

/// A suggestion picked from the bar, delivered once per `id`: it replaces
/// the word before the caret, as Tab would.
nonisolated struct ComposerSuggestionPick: Equatable, Sendable {
    let id = UUID()
    let candidate: String
}
