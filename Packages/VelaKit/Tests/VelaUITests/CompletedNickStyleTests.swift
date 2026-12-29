// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppKit
import Testing
@testable import VelaUI

/// A nick completed in the message box, or put in with Mention, shows
/// bold, in its nick color, for as long as it reads as that nick (#184):
/// which edits leave it so, and which take it back to plain
/// (`CompletedNickStyle`).
@MainActor
struct CompletedNickStyleTests {
    // MARK: The nick in a completion

    @Test func theNickIsTheCandidateWithoutItsSeparator() throws {
        let start = try #require(CompletedNickStyle.nickRange(of: "wren: ", at: 0))
        #expect(start.nick == "wren")
        #expect(start.range == NSRange(location: 0, length: 4))
        let later = try #require(CompletedNickStyle.nickRange(of: "wren ", at: 6))
        #expect(later.range == NSRange(location: 6, length: 4), "the space after it stays plain")
        #expect(CompletedNickStyle.nickRange(of: "", at: 0) == nil)
        #expect(CompletedNickStyle.nickRange(of: ": ", at: 0) == nil)
    }

    @Test func theNickInAMentionIsWithoutItsColonAndSpaces() {
        let start = ComposerInsertion.mention("wren", before: "")
        #expect(start.text == "wren: ")
        #expect(start.nickRange == NSRange(location: 0, length: 4))
        let afterSpace = ComposerInsertion.mention("wren", before: "thanks ")
        #expect(afterSpace.text == "wren ")
        #expect(afterSpace.nickRange == NSRange(location: 0, length: 4))
        let afterWord = ComposerInsertion.mention("wren", before: "thanks")
        #expect(afterWord.text == " wren ")
        #expect(afterWord.nickRange == NSRange(location: 1, length: 4), "the space before it stays plain")
        let wide = ComposerInsertion.mention("léa😀", before: "")
        #expect(wide.nickRange == NSRange(location: 0, length: 5), "UTF-16, as the text storage counts")
    }

    @Test func aNickReadsAsItselfWithIRCCaseFolding() {
        #expect(CompletedNickStyle.reads("Wren", as: "wren"))
        #expect(CompletedNickStyle.reads("wren[m]", as: "wren{m}"))
        #expect(!CompletedNickStyle.reads("wre", as: "wren"))
        #expect(!CompletedNickStyle.reads("wrens", as: "wren"))
    }

    // MARK: Edits

    @Test func typingAfterTheSeparatorLeavesTheNick() {
        // "wren: " completed, then "hi" typed after it, plain.
        let text = marked("wren: hi", nicks: [("wren", 0, 4)])
        #expect(CompletedNickStyle.brokenRanges(in: text, editedRange: NSRange(location: 6, length: 2)).isEmpty)
    }

    @Test func aLetterTypedIntoTheNickMakesItPlain() {
        // "wr" + "x" + "en": the x is plain, as typing is.
        let text = marked("wrxen: ", nicks: [("wren", 0, 2), ("wren", 3, 2)])
        let broken = CompletedNickStyle.brokenRanges(in: text, editedRange: NSRange(location: 2, length: 1))
        #expect(broken == [NSRange(location: 0, length: 2), NSRange(location: 3, length: 2)])
    }

    @Test func aLetterThatTookTheNicksLookGoesPlainWithIt() {
        // The x took the nick's look (typing attributes from before it).
        let text = marked("wrxen: ", nicks: [("wren", 0, 5)])
        let broken = CompletedNickStyle.brokenRanges(in: text, editedRange: NSRange(location: 2, length: 1))
        #expect(covered(broken) == IndexSet(integersIn: 0..<5))
    }

    @Test func typingRightAfterTheNickLeavesItBold() {
        // "wren" + "'s", where the "'s" took its look: only that goes plain.
        let text = marked("wren's ", nicks: [("wren", 0, 6)])
        let broken = CompletedNickStyle.brokenRanges(in: text, editedRange: NSRange(location: 4, length: 2))
        #expect(broken == [NSRange(location: 4, length: 2)])
    }

    @Test func typingRightBeforeTheNickLeavesItBold() {
        let text = marked("@wren ", nicks: [("wren", 0, 5)])
        let broken = CompletedNickStyle.brokenRanges(in: text, editedRange: NSRange(location: 0, length: 1))
        #expect(broken == [NSRange(location: 0, length: 1)])
    }

    @Test func deletingALetterOfTheNickMakesItPlain() {
        // "wren: " with the e deleted.
        let text = marked("wrn: ", nicks: [("wren", 0, 3)])
        let broken = CompletedNickStyle.brokenRanges(in: text, editedRange: NSRange(location: 2, length: 0))
        #expect(broken == [NSRange(location: 0, length: 3)])
    }

    @Test func deletingTheSeparatorLeavesTheNick() {
        // "wren: hi" with the colon deleted.
        let text = marked("wren hi", nicks: [("wren", 0, 4)])
        #expect(CompletedNickStyle.brokenRanges(in: text, editedRange: NSRange(location: 4, length: 0)).isEmpty)
    }

    @Test func aNickPutBackWholeStays() {
        // Redo puts the nick back with its look; so does a change of case.
        let redone = marked("wren: ", nicks: [("wren", 0, 4)])
        #expect(CompletedNickStyle.brokenRanges(in: redone, editedRange: NSRange(location: 0, length: 6)).isEmpty)
        let recased = marked("Wren: ", nicks: [("wren", 0, 4)])
        #expect(CompletedNickStyle.brokenRanges(in: recased, editedRange: NSRange(location: 0, length: 1)).isEmpty)
    }

    @Test func textPutInOverANickDoesntKeepItsLook() {
        // The next candidate, put in over the last, took its look.
        let text = marked("kenji: ", nicks: [("wren", 0, 7)])
        #expect(CompletedNickStyle.brokenRanges(in: text, editedRange: NSRange(location: 0, length: 7)) == [NSRange(location: 0, length: 7)])
    }

    @Test func onlyTheNickAnEditReachedIsLookedAt() {
        let text = marked("wren: kenx ", nicks: [("wren", 0, 4), ("kenji", 6, 4)])
        let broken = CompletedNickStyle.brokenRanges(in: text, editedRange: NSRange(location: 9, length: 1))
        #expect(covered(broken) == IndexSet(integersIn: 6..<10), "kenji, which the x went into, and not wren")
    }

    @Test func editsOutsideTheTextAreSafe() {
        let text = marked("wren", nicks: [("wren", 0, 4)])
        #expect(CompletedNickStyle.brokenRanges(in: text, editedRange: NSRange(location: 40, length: 3)).isEmpty)
        #expect(CompletedNickStyle.brokenRanges(in: NSAttributedString(string: ""), editedRange: NSRange(location: 0, length: 0)).isEmpty)
    }

    // MARK: Styling

    @Test func aMarkedNickIsBoldInItsColor() throws {
        let fonts = Self.fonts
        let text = NSMutableAttributedString(string: "wren: ", attributes: [.font: fonts.regular, .foregroundColor: fonts.color])
        CompletedNickStyle.mark(text, range: NSRange(location: 0, length: 4), nick: "wren", color: .systemPink, fonts: fonts)
        #expect(text.attribute(CompletedNickStyle.nickKey, at: 0, effectiveRange: nil) as? String == "wren")
        let font = try #require(text.attribute(.font, at: 0, effectiveRange: nil) as? NSFont)
        #expect(NSFontManager.shared.traits(of: font).contains(.boldFontMask))
        #expect(font.pointSize == fonts.regular.pointSize, "the same size as the text around it")
        #expect(text.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? NSColor == .systemPink)
        #expect(text.attribute(CompletedNickStyle.nickKey, at: 4, effectiveRange: nil) == nil, "the separator is plain")
        #expect(text.string == "wren: ", "only the look changes")
    }

    @Test func aMentionPutInStylesOnlyTheNick() throws {
        // " wren " mentioned after "thanks", right after kenji's completed
        // nick, whose look it took as it went in.
        let fonts = Self.fonts
        let text = NSMutableAttributedString(string: "kenji wren ", attributes: [.font: fonts.regular, .foregroundColor: fonts.color])
        CompletedNickStyle.mark(text, range: NSRange(location: 0, length: 11), nick: "kenji", color: .systemOrange, fonts: fonts)
        let mention = ComposerInsertion.mention("wren", before: "kenji")
        let inserted = NSRange(location: 5, length: (mention.text as NSString).length)
        let nick = NSRange(location: inserted.location + mention.nickRange.location, length: mention.nickRange.length)
        CompletedNickStyle.style(text, inserted: inserted, nick: (nick, "wren"), color: { $0 == "wren" ? .systemTeal : nil }, fonts: fonts)

        #expect(CompletedNickStyle.nicks(in: text).map(\.nick) == ["kenji", "wren"])
        #expect(CompletedNickStyle.nicks(in: text).map(\.range) == [NSRange(location: 0, length: 5), nick])
        #expect(text.attribute(.foregroundColor, at: 6, effectiveRange: nil) as? NSColor == .systemTeal)
        let font = try #require(text.attribute(.font, at: 6, effectiveRange: nil) as? NSFont)
        #expect(NSFontManager.shared.traits(of: font).contains(.boldFontMask))
        for location in [5, 10] {
            #expect(text.attribute(CompletedNickStyle.nickKey, at: location, effectiveRange: nil) == nil, "the space at \(location) is plain")
            #expect(text.attribute(.font, at: location, effectiveRange: nil) as? NSFont == fonts.regular)
        }
        #expect(text.string == "kenji wren ", "only the look changes")
    }

    @Test func styleLeavesTextThatIsntTheNickPlain() {
        let fonts = Self.fonts
        let text = NSMutableAttributedString(string: "kenji ")
        CompletedNickStyle.style(text, inserted: NSRange(location: 0, length: 6), nick: (NSRange(location: 0, length: 5), "wren"), color: { _ in .systemTeal }, fonts: fonts)
        #expect(CompletedNickStyle.nicks(in: text).isEmpty)
        CompletedNickStyle.style(text, inserted: NSRange(location: 0, length: 6), nick: (NSRange(location: 4, length: 9), "wren"), color: { _ in .systemTeal }, fonts: fonts)
        #expect(CompletedNickStyle.nicks(in: text).isEmpty, "past the end")
    }

    @Test func withNickColorsOffItsStillBold() throws {
        let fonts = Self.fonts
        let text = NSMutableAttributedString(string: "wren ")
        CompletedNickStyle.mark(text, range: NSRange(location: 0, length: 4), nick: "wren", color: nil, fonts: fonts)
        let font = try #require(text.attribute(.font, at: 0, effectiveRange: nil) as? NSFont)
        #expect(NSFontManager.shared.traits(of: font).contains(.boldFontMask))
        #expect(text.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? NSColor == fonts.color)
    }

    @Test func aFontWithNoBoldIsDrawnHeavier() throws {
        // Monaco has no bold: the nick gets a filled stroke instead, so
        // it never stands out by its color alone.
        let monaco = try #require(NSFont(name: "Monaco", size: 13))
        let fonts = CompletedNickStyle.Fonts(regular: monaco, color: .labelColor)
        #expect(fonts.synthesizesBold)
        let text = NSMutableAttributedString(string: "wren ")
        CompletedNickStyle.mark(text, range: NSRange(location: 0, length: 4), nick: "wren", color: .systemPink, fonts: fonts)
        let stroke = try #require(text.attribute(.strokeWidth, at: 0, effectiveRange: nil) as? Double)
        #expect(stroke < 0, "filled as well as stroked")
        CompletedNickStyle.clear(text, range: NSRange(location: 0, length: 4), fonts: fonts)
        #expect(text.attribute(.strokeWidth, at: 0, effectiveRange: nil) == nil)
        #expect(!Self.fonts.synthesizesBold, "the system font has a bold of its own")
    }

    @Test func repairPutsBackThePlainLook() throws {
        let fonts = Self.fonts
        let text = NSMutableAttributedString(string: "wrn: ", attributes: [.font: fonts.regular, .foregroundColor: fonts.color])
        CompletedNickStyle.mark(text, range: NSRange(location: 0, length: 3), nick: "wren", color: .systemPink, fonts: fonts)
        #expect(CompletedNickStyle.repair(text, editedRange: NSRange(location: 2, length: 0), fonts: fonts))
        #expect(CompletedNickStyle.nicks(in: text).isEmpty)
        #expect(text.attribute(.font, at: 0, effectiveRange: nil) as? NSFont == fonts.regular)
        #expect(text.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? NSColor == fonts.color)
    }

    @Test func restyleRecolorsEveryNick() {
        let fonts = Self.fonts
        let text = NSMutableAttributedString(string: "wren: kenji ")
        CompletedNickStyle.mark(text, range: NSRange(location: 0, length: 4), nick: "wren", color: .systemPink, fonts: fonts)
        CompletedNickStyle.mark(text, range: NSRange(location: 6, length: 5), nick: "kenji", color: .systemPink, fonts: fonts)
        CompletedNickStyle.restyle(text, fonts: fonts) { $0 == "wren" ? .systemTeal : .systemOrange }
        #expect(text.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? NSColor == .systemTeal)
        #expect(text.attribute(.foregroundColor, at: 6, effectiveRange: nil) as? NSColor == .systemOrange)
        #expect(CompletedNickStyle.nicks(in: text).map(\.nick) == ["wren", "kenji"])
    }

    @Test func clearAllLeavesPlainText() {
        let fonts = Self.fonts
        let text = NSMutableAttributedString(string: "wren: hi")
        CompletedNickStyle.mark(text, range: NSRange(location: 0, length: 4), nick: "wren", color: .systemPink, fonts: fonts)
        #expect(CompletedNickStyle.clearAll(text, fonts: fonts))
        #expect(!CompletedNickStyle.hasNick(in: text, range: NSRange(location: 0, length: text.length)))
        #expect(!CompletedNickStyle.clearAll(text, fonts: fonts), "nothing left to clear")
    }

    @Test func whatsTypedNextToANickIsPlain() throws {
        let fonts = Self.fonts
        let next: [NSAttributedString.Key: Any] = [
            CompletedNickStyle.nickKey: "wren", .font: fonts.bold, .foregroundColor: NSColor.systemPink, .strokeWidth: -3.0,
        ]
        let plain = try #require(CompletedNickStyle.plainTypingAttributes(next, fonts: fonts))
        #expect(plain[CompletedNickStyle.nickKey] == nil)
        #expect(plain[.strokeWidth] == nil)
        #expect(plain[.font] as? NSFont == fonts.regular)
        #expect(plain[.foregroundColor] as? NSColor == fonts.color)
        #expect(CompletedNickStyle.plainTypingAttributes([.font: fonts.regular], fonts: fonts) == nil, "already plain")
    }

    @Test func hasNickLooksOnlyInTheRange() {
        let text = marked("hi wren", nicks: [("wren", 3, 4)])
        #expect(CompletedNickStyle.hasNick(in: text, range: NSRange(location: 0, length: 7)))
        #expect(!CompletedNickStyle.hasNick(in: text, range: NSRange(location: 0, length: 3)))
        #expect(!CompletedNickStyle.hasNick(in: text, range: NSRange(location: 20, length: 3)))
    }

    // MARK: Helpers

    private static var fonts: CompletedNickStyle.Fonts {
        CompletedNickStyle.Fonts(regular: .systemFont(ofSize: 13), color: .labelColor)
    }

    /// `string` with `nicks` (nick, location, length) marked, as a text
    /// storage has them after the edit being checked.
    private func marked(_ string: String, nicks: [(String, Int, Int)]) -> NSMutableAttributedString {
        let text = NSMutableAttributedString(string: string)
        for (nick, location, length) in nicks {
            text.addAttribute(CompletedNickStyle.nickKey, value: nick, range: NSRange(location: location, length: length))
        }
        return text
    }

    private func covered(_ ranges: [NSRange]) -> IndexSet {
        var set = IndexSet()
        for range in ranges { set.insert(integersIn: range.location..<NSMaxRange(range)) }
        return set
    }
}
