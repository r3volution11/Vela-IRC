// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

#if os(macOS)
import AppKit
#else
import UIKit
#endif
import VelaFoundation

/// How a nick put in by completion (Tab, or a suggestion over the message
/// box) or by Mention in a person's menu looks in the message box: bold,
/// in that person's nick color, as in the message list (#184), for as long
/// as its text still reads as that nick. Only how it looks: what's sent,
/// saved as a draft, copied or brought back with ↑ is the plain text, with
/// no IRC formatting.
///
/// A completed nick's characters carry `nickKey`, its value the nick, with
/// the bold font and the color. The text storage keeps them with their
/// characters through edits, undo and redo, so after an edit only the
/// marked text around it is looked at (`brokenRanges`): what no longer
/// reads as its nick goes back to plain. The Mac's `NSTextView` and iOS's
/// `UITextView` (`ComposerTextView`) share these rules. Ranges are UTF-16.
nonisolated enum CompletedNickStyle {
    /// Marks a completed nick's characters. Its value is the nick, a
    /// `String`, so the text can be archived (a copy, a drag) as it is.
    static let nickKey = NSAttributedString.Key("VelaCompletedNick")

    /// The nick in a completion of a nick, `candidate`, put in at
    /// `location`: the candidate without its separator (`wren: ` is
    /// `wren`), which stays plain. Nil when nothing's left.
    static func nickRange(of candidate: String, at location: Int) -> (range: NSRange, nick: String)? {
        let nick = ComposerSuggestions.title(for: candidate)
        guard let last = nick.last, last != " ", last != ":" else { return nil }
        return (NSRange(location: location, length: (nick as NSString).length), nick)
    }

    /// Whether `text` reads as `nick`, with the IRC case folding nick
    /// colors match nicks with (`NickColors.fold`): `Wren` is still wren.
    static func reads(_ text: String, as nick: String) -> Bool {
        text.utf16.count == nick.utf16.count && NickColors.fold(text) == NickColors.fold(nick)
    }

    /// After an edit that left `editedRange` (in the text as it is now),
    /// the marked text around it that doesn't read as its nick any more,
    /// to go back to plain. Marks the edit didn't reach aren't looked at.
    ///
    /// - A nick edited into something else (a letter typed into it or
    ///   taken out) goes plain, all of it.
    /// - What was typed right next to a nick, if it took the nick's look,
    ///   goes plain, and the nick stays as it is (`wren` + `'s`).
    /// - A nick that still reads as itself stays, as when redo puts it back.
    static func brokenRanges(in text: NSAttributedString, editedRange: NSRange) -> [NSRange] {
        let length = text.length
        guard length > 0 else { return [] }
        let editStart = min(max(0, editedRange.location), length)
        let edited = NSRange(location: editStart, length: min(max(0, editedRange.length), length - editStart))
        // A character either side of the edit: a mark the edit touched
        // has one there.
        let end = min(length, NSMaxRange(edited) + 1)
        let whole = NSRange(location: 0, length: length)
        let string = text.string as NSString
        var broken: [NSRange] = []
        var location = max(0, edited.location - 1)
        while location < end {
            var run = NSRange(location: location, length: 1)
            let value = text.attribute(nickKey, at: location, longestEffectiveRange: &run, in: whole)
            location = max(location + 1, NSMaxRange(run))
            guard let nick = value as? String else { continue }
            broken += brokenParts(of: run, nick: nick, in: string, edited: edited)
        }
        return broken
    }

    /// The parts of the marked `run` that go plain.
    private static func brokenParts(of run: NSRange, nick: String, in string: NSString, edited: NSRange) -> [NSRange] {
        if reads(string.substring(with: run), as: nick) { return [] }
        let typed = NSIntersectionRange(run, edited)
        // All of it is new, or none of it is: it's what it reads as.
        guard typed.length > 0, typed != run else { return [run] }
        // Typed into or next to the nick, with its look: what was typed
        // goes plain, and what's on either side is checked on its own.
        var parts = [typed]
        let before = NSRange(location: run.location, length: typed.location - run.location)
        let after = NSRange(location: NSMaxRange(typed), length: NSMaxRange(run) - NSMaxRange(typed))
        for part in [before, after] where part.length > 0 && !reads(string.substring(with: part), as: nick) {
            parts.append(part)
        }
        return parts
    }

    /// Every completed nick in `text`, where it is.
    static func nicks(in text: NSAttributedString) -> [(range: NSRange, nick: String)] {
        var found: [(range: NSRange, nick: String)] = []
        text.enumerateAttribute(nickKey, in: NSRange(location: 0, length: text.length)) { value, range, _ in
            if let nick = value as? String { found.append((range, nick)) }
        }
        return found
    }

    // MARK: Styling

    /// What the message box's text looks like, and its completed nicks.
    struct Fonts {
        /// The message box's own font and color, for everything else.
        var regular: PlatformFont
        var color: PlatformColor
        /// The bold of `regular`.
        var bold: PlatformFont
        /// `regular` has no bold of its own (Monaco): the nick is drawn
        /// heavier with a stroke, so it's bold all the same.
        var synthesizesBold: Bool
    }

    /// Makes `range` of `text` the completed `nick`, in `color` (nil: the
    /// message box's own, with nick colors off), bold either way.
    static func mark(_ text: NSMutableAttributedString, range: NSRange, nick: String, color: PlatformColor?, fonts: Fonts) {
        guard range.length > 0, NSMaxRange(range) <= text.length else { return }
        var attributes: [NSAttributedString.Key: Any] = [
            nickKey: nick,
            .font: fonts.bold,
            .foregroundColor: color ?? fonts.color,
        ]
        if fonts.synthesizesBold { attributes[.strokeWidth] = syntheticBoldStroke }
        text.addAttributes(attributes, range: range)
    }

    /// The look of text Vela just put in at `inserted` with a nick in it:
    /// a completion (`nickRange(of:at:)`) or a mention
    /// (`ComposerInsertion.mention(_:before:)`). All of it goes plain
    /// first, as it may have taken the look of what it went in over (the
    /// last candidate, a nick before the caret), then `nick` is marked, in
    /// its `color`, if its text reads as that nick.
    static func style(
        _ text: NSMutableAttributedString,
        inserted: NSRange,
        nick: (range: NSRange, nick: String)?,
        color: (String) -> PlatformColor?,
        fonts: Fonts
    ) {
        guard NSMaxRange(inserted) <= text.length else { return }
        clear(text, range: inserted, fonts: fonts)
        guard let nick, NSMaxRange(nick.range) <= text.length,
              reads((text.string as NSString).substring(with: nick.range), as: nick.nick)
        else { return }
        mark(text, range: nick.range, nick: nick.nick, color: color(nick.nick), fonts: fonts)
    }

    /// Back to plain: the message box's own font and color.
    static func clear(_ text: NSMutableAttributedString, range: NSRange, fonts: Fonts) {
        guard range.length > 0, NSMaxRange(range) <= text.length else { return }
        text.removeAttribute(nickKey, range: range)
        text.removeAttribute(.strokeWidth, range: range)
        text.addAttributes([.font: fonts.regular, .foregroundColor: fonts.color], range: range)
    }

    /// Puts back plain what an edit that left `editedRange` broke
    /// (`brokenRanges`). True if anything changed.
    @discardableResult
    static func repair(_ text: NSMutableAttributedString, editedRange: NSRange, fonts: Fonts) -> Bool {
        let broken = brokenRanges(in: text, editedRange: editedRange)
        for range in broken { clear(text, range: range, fonts: fonts) }
        return !broken.isEmpty
    }

    /// Draws every completed nick again, after the font or the colors
    /// changed (a new theme, text size or nick color setting).
    static func restyle(_ text: NSMutableAttributedString, fonts: Fonts, color: (String) -> PlatformColor?) {
        for (range, nick) in nicks(in: text) {
            mark(text, range: range, nick: nick, color: color(nick), fonts: fonts)
        }
    }

    /// Makes all of `text` plain, as text Vela puts in whole is (a history
    /// entry, a draft). True if there was a completed nick in it.
    @discardableResult
    static func clearAll(_ text: NSMutableAttributedString, fonts: Fonts) -> Bool {
        let found = nicks(in: text)
        for (range, _) in found { clear(text, range: range, fonts: fonts) }
        return !found.isEmpty
    }

    /// `attributes` without a completed nick's look, for what's typed next
    /// to one; nil when they don't have it.
    static func plainTypingAttributes(_ attributes: [NSAttributedString.Key: Any], fonts: Fonts) -> [NSAttributedString.Key: Any]? {
        guard attributes[nickKey] != nil else { return nil }
        var plain = attributes
        plain[nickKey] = nil
        plain[.strokeWidth] = nil
        plain[.font] = fonts.regular
        plain[.foregroundColor] = fonts.color
        return plain
    }

    /// Whether `range` of `text` has a completed nick in it.
    static func hasNick(in text: NSAttributedString, range: NSRange) -> Bool {
        let range = NSIntersectionRange(range, NSRange(location: 0, length: text.length))
        guard range.length > 0 else { return false }
        var found = false
        text.enumerateAttribute(nickKey, in: range) { value, _, stop in
            if value != nil {
                found = true
                stop.pointee = true
            }
        }
        return found
    }

    /// A stroke as wide as 3% of the font's size, filled: how text is drawn
    /// bold in a font that has no bold.
    static let syntheticBoldStroke: Double = -3
}

extension CompletedNickStyle.Fonts {
    /// The message box's font and color, and the bold of that font.
    @MainActor
    init(regular: PlatformFont, color: PlatformColor) {
        self.regular = regular
        self.color = color
        #if os(macOS)
        let bold = NSFontManager.shared.convert(regular, toHaveTrait: .boldFontMask)
        let isBold = NSFontManager.shared.traits(of: bold).contains(.boldFontMask)
        #else
        let traits = regular.fontDescriptor.symbolicTraits.union(.traitBold)
        let bold = regular.fontDescriptor.withSymbolicTraits(traits).map { UIFont(descriptor: $0, size: regular.pointSize) } ?? regular
        let isBold = bold.fontDescriptor.symbolicTraits.contains(.traitBold)
        #endif
        self.bold = isBold ? bold : regular
        self.synthesizesBold = !isBold
    }
}
