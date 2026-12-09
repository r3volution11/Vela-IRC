// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import VelaIRC

// What Vela keeps out of sight, for App Review's rules on what people
// write (guideline 1.2):
//
// - People you ignore (a network's ignore masks, `NetworkSession
//   .ignoreMatcher`): their lines never arrive, and the ones already here
//   are left out of the list, Catch Me Up and Recap.
// - Messages that say a hidden word (`chat.hiddenWords`, `HiddenWordsFilter`)
//   or that you hid one at a time (Hide This Message, `AppModel
//   .hiddenMessages`): they show as one collapsed line you can open, and
//   don't notify, count as unread, go to Activity, load link previews or
//   reach Catch Me Up, Recap or an AI provider.
//
// The word filter is compiled once per change of the setting (`AppModel
// .hiddenWords`), never per line; an empty list costs one check.

/// The word filter (`chat.hiddenWords`): whole words and phrases, matched
/// ignoring case and accents ("Café" hides "cafe" and "CAFÉ", but not
/// "cafeteria"), in a message's text without its formatting codes.
nonisolated public struct HiddenWordsFilter: Sendable, Equatable {
    /// The words and phrases as set, for comparing.
    public let words: [String]
    private let regex: NSRegularExpression?

    public static let none = HiddenWordsFilter(words: [])

    public init(words: [String]) {
        self.words = words
        let terms = words.compactMap(Self.pattern(for:))
        guard !terms.isEmpty else {
            regex = nil
            return
        }
        regex = try? NSRegularExpression(pattern: "(?:\(terms.joined(separator: "|")))", options: [.caseInsensitive])
    }

    /// Nothing to hide: the setting is empty (or only blanks).
    public var isEmpty: Bool { regex == nil }

    /// Whether `text` says one of the words or phrases.
    public func matches(_ text: String) -> Bool {
        guard let regex, !text.isEmpty else { return false }
        let plain = IRCFormatting.strip(text)
        // Plain ASCII needs no folding: the pattern ignores case already.
        let folded = plain.utf8.allSatisfy { $0 < 0x80 } ? plain : Self.fold(plain)
        return regex.firstMatch(in: folded, range: NSRange(folded.startIndex..., in: folded)) != nil
    }

    public static func == (lhs: HiddenWordsFilter, rhs: HiddenWordsFilter) -> Bool {
        lhs.words == rhs.words
    }

    /// A word or phrase, trimmed, as the setting should keep it; nil for
    /// blanks.
    public static func normalized(_ word: String) -> String? {
        let trimmed = word.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        return trimmed.isEmpty ? nil : trimmed
    }

    /// Case, accents and full-width forms folded away.
    static func fold(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
    }

    /// `word` as a pattern: folded, escaped, with any run of spaces in a
    /// phrase matching any run of white space, and word boundaries at the
    /// ends that are letters or digits (so ":)" still matches after "hi").
    static func pattern(for word: String) -> String? {
        guard let normalized = normalized(word) else { return nil }
        let folded = fold(normalized)
        let body = folded.split(separator: " ").map { NSRegularExpression.escapedPattern(for: String($0)) }.joined(separator: "\\s+")
        let leading = folded.first.map(isWordCharacter) == true ? "(?<![\\p{L}\\p{N}\\p{M}_])" : ""
        let trailing = folded.last.map(isWordCharacter) == true ? "(?![\\p{L}\\p{N}\\p{M}_])" : ""
        return leading + body + trailing
    }

    private static func isWordCharacter(_ character: Character) -> Bool {
        character.isLetter || character.isNumber || character == "_"
    }
}

/// Everything that keeps lines from someone, or saying something, out of
/// sight in one conversation: the network's ignore masks, the word filter
/// (in channels and private conversations only), and the messages hidden
/// one at a time. Cheap to copy and to compare (by what it was made
/// from), so the message list rebuilds its rows only when it changes.
nonisolated public struct LineHiding: Sendable, Equatable {
    public var ignore: IgnoreMatcher
    public var words: HiddenWordsFilter
    /// Keys of the messages hidden one at a time (``key(for:)``).
    public var hiddenMessages: Set<String>

    public static let none = LineHiding()

    public init(ignore: IgnoreMatcher = IgnoreMatcher(masks: []), words: HiddenWordsFilter = .none, hiddenMessages: Set<String> = []) {
        self.ignore = ignore
        self.words = words
        self.hiddenMessages = hiddenMessages
    }

    /// Nothing is hidden: each line costs one check.
    public var isEmpty: Bool { ignore.isEmpty && words.isEmpty && hiddenMessages.isEmpty }

    /// Whether `nick` (with `userHost`, when known) is ignored. Your own
    /// lines never are.
    public func isIgnored(nick: String?, userHost: String?, isSelf: Bool = false) -> Bool {
        guard !isSelf, !ignore.isEmpty, let nick, !nick.isEmpty else { return false }
        return ignore.matches("\(nick)!\(userHost ?? "*@*")")
    }

    /// Whether a line from someone else is hidden by a word or by hand
    /// (shown collapsed), as opposed to ignored (left out).
    public func isHidden(text: String, key: String, isSelf: Bool, isConversation: Bool) -> Bool {
        guard !isSelf, isConversation else { return false }
        if !hiddenMessages.isEmpty, hiddenMessages.contains(key) { return true }
        return !words.isEmpty && words.matches(text)
    }

    public func isIgnored(_ line: ChatLine) -> Bool {
        line.kind.isConversation && isIgnored(nick: line.nick, userHost: line.userHost, isSelf: line.isSelf)
    }

    public func isHidden(_ line: ChatLine) -> Bool {
        isHidden(text: line.text, key: Self.key(for: line), isSelf: line.isSelf, isConversation: line.kind.isConversation)
    }

    /// Ignored or hidden: what notifications, Activity, Catch Me Up, Recap
    /// and AI providers never get.
    public func excludes(_ line: ChatLine) -> Bool {
        guard !isEmpty else { return false }
        return isIgnored(line) || isHidden(line)
    }

    /// How a message hidden by hand is remembered: its IRCv3 `msgid`, which
    /// a replayed copy keeps, or else its line's id.
    public static func key(for line: ChatLine) -> String {
        key(msgid: line.msgid, id: line.id)
    }

    public static func key(msgid: String?, id: UUID) -> String {
        msgid.map { "msgid:\($0)" } ?? id.uuidString
    }
}
