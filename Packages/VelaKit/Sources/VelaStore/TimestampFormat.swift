// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation

/// Turns the timestamp settings (`chat.clock`, `chat.timestampSeconds`,
/// `chat.timestampFormat`) into the Unicode date pattern chat uses.
public enum TimestampFormat {
    /// The pattern timestamps use: `custom` when it has any non-space
    /// characters, otherwise one for `clock`, with or without seconds.
    ///
    /// `.system` asks `locale` for its hour cycle. Pass
    /// `Locale.autoupdatingCurrent` to follow the Mac's 24-hour time setting,
    /// which shows up as an hour-cycle preference on the current locale.
    public static func pattern(clock: TimestampClock, seconds: Bool, custom: String = "", locale: Locale) -> String {
        if !custom.allSatisfy(\.isWhitespace) { return custom }
        switch clock {
        case .twelveHour:
            return seconds ? "h:mm:ss a" : "h:mm a"
        case .twentyFourHour:
            return seconds ? "HH:mm:ss" : "HH:mm"
        case .system:
            let template = seconds ? "jmmss" : "jmm"
            guard let pattern = DateFormatter.dateFormat(fromTemplate: template, options: 0, locale: locale) else {
                return seconds ? "HH:mm:ss" : "HH:mm"
            }
            // ICU puts a narrow no-break space before AM/PM ("h:mm\u{202F}a").
            // A plain space keeps System and 12-hour identical, and keeps the
            // pattern readable when it seeds a custom format.
            return pattern.replacingOccurrences(of: "\u{202F}", with: " ")
        }
    }

    /// A formatter that writes `pattern` exactly as given, using `locale`'s
    /// language and region (for AM/PM symbols).
    ///
    /// It drops the Mac's 12/24-hour override: `DateFormatter` applies that
    /// override even to fixed patterns, which would turn an explicit 12-hour
    /// choice (or a custom `h:mm a`) into 24-hour times, and vice versa.
    /// ``pattern(clock:seconds:custom:locale:)`` already honors it for the
    /// System clock.
    public static func formatter(pattern: String, locale: Locale) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: locale.identifier)
        formatter.dateFormat = pattern
        return formatter
    }

    /// Whether `time`, as chat's timestamp format wrote it, is already in
    /// square brackets (`[HH:mm:ss]` makes `[14:47:09]`), spaces either
    /// side aside.
    public static func isBracketed(_ time: String) -> Bool {
        time.first(where: { !$0.isWhitespace }) == "[" && time.last(where: { !$0.isWhitespace }) == "]"
    }

    /// `time` in square brackets, as Classic writes it (`[14:47]`), unless
    /// the timestamp format already put it in some: `[HH:mm:ss]` draws
    /// `[14:47:09]`, not `[[14:47:09]]`.
    public static func bracketed(_ time: String) -> String {
        isBracketed(time) ? time : "[\(time)]"
    }

    // MARK: Shorter times

    /// What a time gives up when there's little room for it (Columns on a
    /// small screen): its seconds first, then its AM/PM.
    public enum CompactField: Sendable {
        /// Seconds and their fractions (`s`, `S`).
        case seconds
        /// AM/PM and the other day periods (`a`, `b`, `B`).
        case dayPeriod
    }

    /// `pattern` without `field` and the separator that goes with it:
    /// `h:mm:ss a` → `h:mm a` → `h:mm`, `[HH:mm:ss]` → `[HH:mm]`,
    /// `a h:mm` → `h:mm`. Quoted text stays as it is, and the hour field is
    /// never touched, so a 12-hour clock never turns into a 24-hour one or
    /// back.
    ///
    /// A custom format loses the field only when what's left still has an
    /// hour and minutes; otherwise (`mm:ss`, `h a`) it comes back as it is.
    /// A pattern without the field comes back as it is too.
    public static func compact(_ pattern: String, dropping field: CompactField) -> String {
        var tokens = PatternToken.tokens(of: pattern)
        let letters: Set<Character> = field == .seconds ? ["s", "S"] : ["a", "b", "B"]
        var index = tokens.startIndex
        var dropped = false
        while index < tokens.endIndex {
            guard case .field(let letter, _) = tokens[index], letters.contains(letter) else {
                index += 1
                continue
            }
            // The field with the separators before it ("h:mm:ss" loses
            // ":ss", "h:mm a" loses " a"), or, first in the pattern, the
            // spaces after it ("a h:mm" loses "a "). An opening bracket
            // stays ("[HH:mm:ss]").
            var start = index
            while start > tokens.startIndex, case .other(let separator) = tokens[start - 1], !"[({<".contains(separator) {
                start -= 1
            }
            var end = index + 1
            if start == index {
                while end < tokens.endIndex, case .other(let separator) = tokens[end], separator.isWhitespace {
                    end += 1
                }
            }
            tokens.removeSubrange(start..<end)
            index = start
            dropped = true
        }
        guard dropped else { return pattern }
        // Still a time: an hour and minutes.
        let fields = Set(tokens.compactMap { token -> Character? in
            if case .field(let letter, _) = token { return letter }
            return nil
        })
        guard !fields.isDisjoint(with: ["h", "H", "k", "K"]), fields.contains("m") else { return pattern }
        return tokens.map(\.text).joined()
    }

    /// A pattern in pieces: runs of one field letter (`HH`, `mm`), quoted
    /// text (`'h'`), and everything else a character at a time.
    private enum PatternToken {
        case field(Character, Int)
        case quoted(String)
        case other(Character)

        var text: String {
            switch self {
            case .field(let letter, let count): String(repeating: letter, count: count)
            case .quoted(let text): text
            case .other(let character): String(character)
            }
        }

        static func tokens(of pattern: String) -> [PatternToken] {
            var tokens: [PatternToken] = []
            var characters = Substring(pattern)
            while let first = characters.first {
                if first == "'" {
                    // Up to the closing quote ("''" inside is a quote).
                    var quoted = "'"
                    characters = characters.dropFirst()
                    while let next = characters.first {
                        quoted.append(next)
                        characters = characters.dropFirst()
                        if next == "'" { break }
                    }
                    tokens.append(.quoted(quoted))
                } else if first.isASCII, first.isLetter {
                    let run = characters.prefix { $0 == first }
                    tokens.append(.field(first, run.count))
                    characters = characters.dropFirst(run.count)
                } else {
                    tokens.append(.other(first))
                    characters = characters.dropFirst()
                }
            }
            return tokens
        }
    }
}
