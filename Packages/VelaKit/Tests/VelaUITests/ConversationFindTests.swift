// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import SwiftUI
import Testing
@testable import VelaCore
import VelaStore
import VelaTestKit
import VelaTheme
@testable import VelaUI

/// Find in Conversation: what matches, in which order ("4 of 17", newest
/// first), and that only the rows with matches are drawn again.
@MainActor
@Suite("Find in Conversation")
struct ConversationFindTests {
    private let session = NetworkSession(config: NetworkConfig(name: "Libera", host: "irc.test", nick: "doug"), database: nil)
    private let buffer = BufferModel(id: BufferID(networkID: UUID(), foldedName: "#vela"), name: "#vela", kind: .channel)

    private func line(_ text: String, nick: String = "nadia") -> ConversationFindLine {
        ConversationFindLine(id: UUID(), text: text, nick: nick)
    }

    // MARK: Matching

    @Test func matchesIgnoreCaseAndAccents() {
        let ranges = ConversationFindMatching.ranges(of: "cafe", in: "Café, cafe or CAFE?")
        #expect(ranges.count == 3)
        #expect(ConversationFindMatching.ranges(of: "", in: "anything").isEmpty)
        // Occurrences don't overlap.
        #expect(ConversationFindMatching.ranges(of: "aa", in: "aaaa").count == 2)
    }

    /// iPadOS's find bar's options: Match Case, and Starts With or Whole
    /// Words. Accents are ignored either way.
    @Test func theFindBarsOptionsMatch() {
        let text = "The theme, then THE end: thé"
        #expect(ConversationFindMatching.ranges(of: "the", in: text).count == 5)
        var options = ConversationFindOptions(matchesCase: true)
        #expect(ConversationFindMatching.ranges(of: "the", in: text, options: options).count == 3, "theme, then, thé")
        options = ConversationFindOptions(wordMatch: .startsWith)
        #expect(ConversationFindMatching.ranges(of: "the", in: text, options: options).count == 5)
        #expect(ConversationFindMatching.ranges(of: "hem", in: text, options: options).isEmpty, "not mid-word")
        options = ConversationFindOptions(wordMatch: .wholeWord)
        #expect(ConversationFindMatching.ranges(of: "the", in: text, options: options).count == 3, "The, THE, thé")
        // A candidate that doesn't fit doesn't hide one right after it.
        #expect(ConversationFindMatching.ranges(of: "aa", in: "baa aa", options: options).count == 1)

        // The highlight draws what the options found, and new options draw
        // every line again.
        let id = UUID()
        let plain = ConversationFindHighlight(query: "the", lines: [id], current: nil)
        var whole = plain
        whole.options = options
        #expect(ConversationFindHighlight.changedLines(from: plain, to: whole) == [id])
    }

    /// Match 1 is the newest: the last line's last occurrence. ⌘G goes up
    /// to older ones.
    @Test func matchesAreNewestFirst() {
        let old = line("the cat and the dog")
        let middle = line("nothing here")
        let new = line("The end")
        let matches = ConversationFindMatching.matches(in: [old, middle, new], query: "the")
        #expect(matches == [
            ConversationFindMatch(line: new.id, occurrence: 0),
            ConversationFindMatch(line: old.id, occurrence: 1),
            ConversationFindMatch(line: old.id, occurrence: 0),
        ])
        // Spaces at the ends of what's typed don't count.
        #expect(ConversationFindMatching.matches(in: [old, middle, new], query: "  the ") == matches)
        #expect(ConversationFindMatching.matches(in: [old], query: "   ").isEmpty)
    }

    /// Formatting codes are taken out first, as the list draws the text, so
    /// a bold word still matches and its occurrences line up with the
    /// rendering's.
    @Test func searchLooksAtTheTextAsDrawn() {
        let bold = line("\u{02}re\u{02}lease notes, \u{03}4release\u{03} day")
        let other = line("nothing")
        let (matches, lines) = ConversationFindMatching.search([bold, other], query: "release")
        #expect(matches.count == 2)
        #expect(lines[bold.id]?.text == "release notes, release day")
        #expect(lines[other.id] == nil, "only the lines with matches are kept")
    }

    @Test func theCountReadsAsSafarisDoes() {
        #expect(ConversationFindMatching.countText(current: 3, count: 17, query: "the") == "4 of 17")
        #expect(ConversationFindMatching.countText(current: 0, count: 0, query: "zebra") == "No matches")
        #expect(ConversationFindMatching.countText(current: 0, count: 0, query: " ") == "")
        #expect(ConversationFindMatching.countAccessibilityLabel(current: 3, count: 17, query: "the") == "Match 4 of 17")
        let found = ConversationFindLine(id: UUID(), text: "reads the release notes", nick: "nadia")
        #expect(ConversationFindMatching.announcement(current: 2, count: 12, line: found) == "Match 3 of 12, nadia: reads the release notes")
        #expect(ConversationFindMatching.resultsAnnouncement(count: 1) == "1 match")
        #expect(ConversationFindMatching.resultsAnnouncement(count: 0) == "No matches")
    }

    /// Find Next (+1) goes older and wraps from the oldest to the newest;
    /// Find Previous (-1) the other way.
    @Test func steppingWrapsRound() {
        #expect(ConversationFindMatching.step(from: 0, by: 1, count: 17) == 1)
        #expect(ConversationFindMatching.step(from: 16, by: 1, count: 17) == 0)
        #expect(ConversationFindMatching.step(from: 0, by: -1, count: 17) == 16)
        #expect(ConversationFindMatching.step(from: 0, by: 1, count: 0) == 0)
    }

    // MARK: What's drawn again

    @Test func onlyChangedLinesAreDrawnAgain() {
        let a = UUID(), b = UUID(), c = UUID()
        let first = ConversationFindHighlight(query: "the", lines: [a, b], current: ConversationFindMatch(line: a, occurrence: 0))
        #expect(ConversationFindHighlight.changedLines(from: nil, to: first) == [a, b])
        #expect(ConversationFindHighlight.changedLines(from: first, to: first).isEmpty)
        // A step to another line: those two lines.
        var stepped = first
        stepped.current = ConversationFindMatch(line: b, occurrence: 0)
        #expect(ConversationFindHighlight.changedLines(from: first, to: stepped) == [a, b])
        // A step within a line: that line.
        var within = first
        within.current = ConversationFindMatch(line: a, occurrence: 1)
        #expect(ConversationFindHighlight.changedLines(from: first, to: within) == [a])
        // A new line came in with a match: just it.
        var grown = first
        grown.lines.insert(c)
        #expect(ConversationFindHighlight.changedLines(from: first, to: grown) == [c])
        // Other words: every line either has.
        var other = first
        other.query = "then"
        other.lines = [c]
        #expect(ConversationFindHighlight.changedLines(from: first, to: other) == [a, b, c])
        // Closing: the lines it had.
        #expect(ConversationFindHighlight.changedLines(from: first, to: nil) == [a, b])
    }

    /// Every match tinted, the current one filled and bold (more than its
    /// color), and with Differentiate Without Color, underlined.
    @Test func matchesAreMarkedBeyondColor() throws {
        let palette = MessageTextPalette.cached(theme: .fallbackDark, style: ChatStyle())
        let chatLine = ChatLine(kind: .message, nick: "theo", text: "also the Swift blog has a post on the new defaults")
        let rendered = MessageTextRenderer.render(chatLine.text, palette: palette, options: MessageTextOptions(renderFormatting: true, selfNick: "doug", channelTypes: ["#"]))
        let find = ConversationFindHighlight(query: "the", lines: [chatLine.id], current: ConversationFindMatch(line: chatLine.id, occurrence: 1))
        let marked = MessageTextCache.markFinds(in: rendered, line: chatLine.id, find: find, palette: palette)

        let ranges = ConversationFindMatching.ranges(of: "the", in: rendered.plain)
        #expect(ranges.count == 2)
        let tinted = try #require(MessageTextRenderer.attributedRange(ranges[0], in: rendered.plain, attributed: marked.attributed))
        let current = try #require(MessageTextRenderer.attributedRange(ranges[1], in: rendered.plain, attributed: marked.attributed))
        #expect(marked.attributed[tinted].backgroundColor == palette.findHighlight)
        #expect(marked.attributed[tinted].inlinePresentationIntent?.contains(.stronglyEmphasized) != true)
        #expect(marked.attributed[current].backgroundColor == palette.findCurrentMatch)
        #expect(marked.attributed[current].foregroundColor == palette.findCurrentMatchText)
        #expect(marked.attributed[current].inlinePresentationIntent?.contains(.stronglyEmphasized) == true)
        #expect(marked.attributed[tinted].underlineStyle == nil)
        // The text itself doesn't change.
        #expect(String(marked.attributed.characters) == rendered.plain)

        var underlined = find
        underlined.underlines = true
        let both = MessageTextCache.markFinds(in: rendered, line: chatLine.id, find: underlined, palette: palette)
        #expect(both.attributed[tinted].underlineStyle == .single)
        #expect(both.attributed[current].underlineStyle == .single)
    }

    /// The list stamps only the lines whose highlights changed, so only
    /// their rows run again; every other row compares equal.
    @Test func theListStampsOnlyRowsWithMatches() {
        let controller = MessageListController(buffer: buffer, session: session)
        let palette = MessageTextPalette.cached(theme: .fallbackDark, style: ChatStyle())
        _ = controller.prepareText(palette: palette, options: MessageTextOptions(renderFormatting: true, selfNick: "doug", channelTypes: ["#"]))
        let lines = [
            ChatLine(kind: .message, nick: "nadia", text: "reads the release notes"),
            ChatLine(kind: .message, nick: "wren", text: "can you review it?"),
            ChatLine(kind: .join, nick: "lukas", text: "the join"),
            ChatLine(kind: .message, nick: "theo", text: "the Swift blog"),
        ]
        let items = controller.displayCache.items(for: lines, options: MessageDisplayOptions())
        // What people said, not events.
        #expect(controller.findableLines().map(\.id) == [lines[0].id, lines[1].id, lines[3].id])

        func stamps() -> [UUID: Int] {
            Dictionary(uniqueKeysWithValues: items.compactMap { item -> (UUID, Int)? in
                guard case .line(let lineItem) = item else { return nil }
                return (lineItem.line.id, controller.textStamp(for: item))
            })
        }
        let before = stamps()
        let find = ConversationFindHighlight(query: "the", lines: [lines[0].id, lines[3].id], current: ConversationFindMatch(line: lines[3].id, occurrence: 0))
        controller.applyFind(find)
        let opened = stamps()
        #expect(opened[lines[0].id] != before[lines[0].id])
        #expect(opened[lines[3].id] != before[lines[3].id])
        #expect(opened[lines[1].id] == before[lines[1].id])
        #expect(opened[lines[2].id] == before[lines[2].id])
        // Drawn with the highlight now; the Show Text sheet's text without.
        #expect(controller.textCache.rendered(lines[3]).attributed.runs.contains { $0.backgroundColor == palette.findCurrentMatch })
        #expect(!controller.textCache.rendered(lines[3], showingFind: false).attributed.runs.contains { $0.backgroundColor == palette.findCurrentMatch })
        #expect(!controller.textCache.rendered(lines[1]).attributed.runs.contains { $0.backgroundColor == palette.findHighlight })

        // The same again: nothing.
        controller.applyFind(find)
        #expect(stamps() == opened)

        // ⌘G to the older match: only the two lines it moved between.
        var stepped = find
        stepped.current = ConversationFindMatch(line: lines[0].id, occurrence: 0)
        controller.applyFind(stepped)
        let afterStep = stamps()
        #expect(afterStep[lines[0].id] != opened[lines[0].id])
        #expect(afterStep[lines[3].id] != opened[lines[3].id])
        #expect(afterStep[lines[1].id] == opened[lines[1].id])

        // Closed: the highlights go.
        controller.applyFind(nil)
        #expect(!controller.textCache.rendered(lines[0]).attributed.runs.contains { $0.backgroundColor == palette.findCurrentMatch || $0.backgroundColor == palette.findHighlight })
    }

    // MARK: The model

    @Test func theModelSearchesStepsAndKeepsItsPlace() async {
        let lines = [line("the first"), line("then the second"), line("no match"), line("the last")]
        var source = lines
        let find = ConversationFindModel(bufferID: buffer.id)
        find.lineSource = { source }
        find.setQuery("the")
        #expect(await RunningDeadline.wait(timeout: .seconds(30)) { find.matches.count == 4 })
        #expect(find.current == 0)
        #expect(find.currentMatch?.line == lines[3].id, "the newest first")
        #expect(find.countText == "1 of 4")
        let firstRequest = find.scrollRequest
        #expect(firstRequest?.line == lines[3].id)

        // ⌘G: older.
        find.step(1)
        #expect(find.currentMatch == ConversationFindMatch(line: lines[1].id, occurrence: 1))
        #expect(find.countText == "2 of 4")
        #expect(find.scrollRequest != firstRequest)
        // ⇧⌘G twice: back past the newest, round to the oldest.
        find.step(-1)
        find.step(-1)
        #expect(find.currentMatch == ConversationFindMatch(line: lines[0].id, occurrence: 0))

        // A new message with a match: still on the same one, now 5 of 5.
        source.append(line("the newest"))
        find.linesChanged()
        #expect(await RunningDeadline.wait(timeout: .seconds(30)) { find.matches.count == 5 })
        #expect(find.currentMatch == ConversationFindMatch(line: lines[0].id, occurrence: 0))
        #expect(find.countText == "5 of 5")

        // Nothing found.
        find.setQuery("zebra")
        #expect(await RunningDeadline.wait(timeout: .seconds(30)) { find.searchedQuery == "zebra" })
        #expect(find.matches.isEmpty)
        #expect(find.countText == "No matches")
        #expect(find.highlight(underlines: false) == nil)
    }

    /// Return, ⌘G or ↑ pressed right after typing, before the pause that
    /// starts a search: the words typed are searched at once, and the step
    /// goes from the match that search shows first (the newest), as it
    /// would after the pause, not through the last words' matches.
    @Test func aStepRightAfterTypingFindsTheNewWordsFirst() async throws {
        let lines = [line("the line one"), line("the next"), line("the line two"), line("the end"), line("the line three")]
        let find = ConversationFindModel(bufferID: buffer.id)
        find.lineSource = { lines }
        #expect(!find.canStep, "nothing typed")
        find.setQuery("the")
        #expect(await RunningDeadline.wait(timeout: .seconds(30)) { find.matches.count == 5 })
        #expect(find.countText == "1 of 5")

        // " line", then Return at once: the second "the line" from the
        // newest.
        find.setQuery("the line")
        #expect(find.canStep)
        find.step(1)
        #expect(await RunningDeadline.wait(timeout: .seconds(30)) { find.searchedQuery == "the line" })
        #expect(find.matches.count == 3)
        #expect(find.countText == "2 of 3")
        #expect(find.currentMatch?.line == lines[2].id)
        #expect(find.scrollRequest?.line == lines[2].id)
        // The search it would have waited for doesn't take it back to 1.
        try await Task.sleep(for: ConversationFindModel.debounce * 3)
        #expect(find.countText == "2 of 3")

        // ⇧Return at once after a change: the previous one, round to the
        // oldest.
        find.setQuery("the l")
        find.step(-1)
        #expect(await RunningDeadline.wait(timeout: .seconds(30)) { find.searchedQuery == "the l" })
        #expect(find.countText == "3 of 3")
        #expect(find.currentMatch?.line == lines[0].id)

        // ⌘G twice on a first search (nothing found before): both are taken.
        let fresh = ConversationFindModel(bufferID: buffer.id)
        fresh.lineSource = { lines }
        fresh.setQuery("line")
        #expect(fresh.canStep, "⌘G is there before the first search")
        fresh.step(1)
        fresh.step(1)
        #expect(await RunningDeadline.wait(timeout: .seconds(30)) { fresh.searchedQuery == "line" })
        #expect(fresh.countText == "3 of 3")

        // A step, then more typing before the search: the new words start
        // on their first match, as new words do.
        find.setQuery("the e")
        find.step(1)
        find.setQuery("the end")
        #expect(await RunningDeadline.wait(timeout: .seconds(30)) { find.searchedQuery == "the end" })
        #expect(find.countText == "1 of 1")
    }

    /// iPhone and iPad's find bar steps on its own as words are typed into
    /// it, before they're searched: those words still open on their first
    /// match (the newest), not their second.
    @Test func theFindBarsOwnStepWhileTypingIsDropped() async throws {
        let lines = [line("nonisolated one"), line("other"), line("nonisolated two")]
        let find = ConversationFindModel(bufferID: buffer.id)
        find.lineSource = { lines }
        find.setQuery("noni")
        find.step(1, waitsForTyping: false)
        #expect(await RunningDeadline.wait(timeout: .seconds(30)) { find.searchedQuery == "noni" })
        #expect(find.countText == "1 of 2")
        #expect(find.currentMatch?.line == lines[2].id)
        // Once searched, its arrows step as before.
        find.step(1, waitsForTyping: false)
        #expect(find.countText == "2 of 2")
    }

    /// A busy channel: lines coming in faster than the pause before a
    /// search don't keep putting it off.
    @Test func aBusyChannelStillGetsResults() async throws {
        var source: [ConversationFindLine] = []
        let find = ConversationFindModel(bufferID: buffer.id)
        find.lineSource = { source }
        find.setQuery("the")
        #expect(await RunningDeadline.wait(timeout: .seconds(30)) { find.searchedQuery == "the" })
        #expect(find.matches.isEmpty)
        // A line every 40 ms for 1.2 seconds, against a 150 ms pause.
        var foundDuringBurst = false
        for index in 0..<30 {
            source.append(line("the line \(index)"))
            find.linesChanged()
            try await Task.sleep(for: .milliseconds(40))
            if !find.matches.isEmpty { foundDuringBurst = true }
        }
        #expect(foundDuringBurst, "the search waited for the lines to stop")
        #expect(await RunningDeadline.wait(timeout: .seconds(30)) { find.matches.count == 30 })
        // Closed: nothing more comes in.
        find.cancel()
        source.append(line("the last"))
        find.linesChanged()
        try await Task.sleep(for: .milliseconds(400))
        #expect(find.matches.count == 30)
    }

    /// A render's `--find-current 3`: on the third match from the newest.
    @Test func aDemoLandsOnTheMatchItAskedFor() async {
        let lines = (0..<6).map { line("the line \($0)") }
        let find = ConversationFindModel(bufferID: buffer.id)
        find.lineSource = { lines }
        find.setQuery("the", landingOn: 2)
        #expect(await RunningDeadline.wait(timeout: .seconds(30)) { find.matches.count == 6 })
        #expect(find.currentMatch?.line == lines[3].id)
        #expect(find.countText == "3 of 6")
        #expect(DemoArguments.conversationFind(from: ["--demo", "--find", "the", "--find-current", "4"])! == ("the", 4))
        #expect(DemoArguments.conversationFind(from: ["--find", "release"])! == ("release", 1))
        #expect(DemoArguments.conversationFind(from: ["--demo"]) == nil)
    }

    /// ⌘F opens it on the selected conversation; again, the field gets the
    /// keys; Search or Commands and the palette close; closing clears it.
    @Test func openingAndClosing() {
        let uiState = UIState()
        uiState.commandField = CommandFieldModel(text: "")
        uiState.openConversationFind(bufferID: buffer.id)
        let find = uiState.conversationFind
        #expect(find != nil)
        #expect(uiState.commandField == nil)
        uiState.openConversationFind(bufferID: buffer.id)
        #expect(uiState.conversationFind === find, "the same one")
        #expect(find?.focusRequest == 1)
        uiState.closeConversationFind(focusingMessageBox: false)
        #expect(uiState.conversationFind == nil)
    }
}
