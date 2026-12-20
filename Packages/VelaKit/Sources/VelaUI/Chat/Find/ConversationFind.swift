// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI
import VelaCore
import VelaIRC

// Find in Conversation: ⌘F finds words in the open conversation's loaded
// lines, as Safari and Xcode find in a page. Every match is tinted and the
// current one filled with the accent, its text bold; ⌘G and ⇧⌘G step
// through them, newest first: match 1 is the one nearest the bottom, and
// ⌘G goes up to older ones.
//
// - On the Mac, a bar under the title bar and the tabs
//   (`ConversationFindBar`).
// - On iPhone and iPad, iPadOS's own find bar (`UIFindInteraction`), with
//   ⌘F, ⌘G and ⇧⌘G from the system (`ConversationFindTouch`).
//
// The highlights cost only the rows that have matches: the list marks
// those lines (`MessageListController.applyFind`), their renderings are
// drawn again with the matches over them (`MessageTextCache`), and every
// other row compares equal and isn't touched. Matching runs off the main
// actor, after a pause in typing.

/// One match: a line, and which of its occurrences of the words.
nonisolated struct ConversationFindMatch: Hashable, Sendable {
    let line: UUID
    /// Counted from the start of the line's text.
    let occurrence: Int
}

/// A line to look in: what the conversation shows of it.
nonisolated struct ConversationFindLine: Equatable, Sendable {
    let id: UUID
    /// Its text: as drawn (formatting codes taken out) once
    /// `ConversationFindMatching.search` has it.
    let text: String
    let nick: String?
}

/// How words match. The Mac's bar always ignores case and finds words
/// anywhere; iPadOS's find bar has options for both (`ConversationFindSession`).
nonisolated struct ConversationFindOptions: Equatable, Sendable {
    enum WordMatch: Sendable {
        /// Anywhere in a word.
        case contains
        /// At the start of a word.
        case startsWith
        /// Whole words only.
        case wholeWord
    }

    var matchesCase = false
    var wordMatch = WordMatch.contains
}

/// Matching, apart from the views.
nonisolated enum ConversationFindMatching {
    /// Every occurrence of `query` in `text`, in order, ignoring accents,
    /// and case unless `options` match it. Occurrences don't overlap.
    static func ranges(of query: String, in text: String, options: ConversationFindOptions = ConversationFindOptions()) -> [Range<String.Index>] {
        guard !query.isEmpty else { return [] }
        let compare: String.CompareOptions = options.matchesCase ? [.diacriticInsensitive] : [.caseInsensitive, .diacriticInsensitive]
        var ranges: [Range<String.Index>] = []
        var start = text.startIndex
        while start < text.endIndex,
              let range = text.range(of: query, options: compare, range: start..<text.endIndex) {
            if fits(range, in: text, wordMatch: options.wordMatch) {
                ranges.append(range)
                start = range.upperBound
            } else {
                start = text.index(after: range.lowerBound)
            }
        }
        return ranges
    }

    /// Whether `range` starts a word (and, for whole words, ends one).
    private static func fits(_ range: Range<String.Index>, in text: String, wordMatch: ConversationFindOptions.WordMatch) -> Bool {
        func isWordCharacter(_ character: Character) -> Bool { character.isLetter || character.isNumber || character == "_" }
        switch wordMatch {
        case .contains:
            return true
        case .startsWith, .wholeWord:
            if range.lowerBound > text.startIndex, isWordCharacter(text[text.index(before: range.lowerBound)]) { return false }
            if wordMatch == .wholeWord, range.upperBound < text.endIndex, isWordCharacter(text[range.upperBound]) { return false }
            return true
        }
    }

    /// The matches in `lines`, whose text may still have formatting codes
    /// (`MessageListController.findableLines()`), newest first, and the
    /// lines they're in as drawn, for VoiceOver: off the main actor.
    static func search(_ lines: [ConversationFindLine], query: String, options: ConversationFindOptions = ConversationFindOptions()) -> (matches: [ConversationFindMatch], lines: [UUID: ConversationFindLine]) {
        guard !Self.query(query).isEmpty else { return ([], [:]) }
        let drawn = lines.map { ConversationFindLine(id: $0.id, text: IRCFormatting.strip($0.text), nick: $0.nick) }
        let found = matches(in: drawn, query: query, options: options)
        guard !found.isEmpty else { return ([], [:]) }
        let matched = Set(found.map(\.line))
        var byID: [UUID: ConversationFindLine] = [:]
        for line in drawn where matched.contains(line.id) { byID[line.id] = line }
        return (found, byID)
    }

    /// The words to look for: what's typed, trimmed of spaces at its ends.
    static func query(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespaces)
    }

    /// The matches in `lines` (oldest first, as the conversation shows
    /// them), newest first: the last line's last occurrence, then up.
    static func matches(in lines: [ConversationFindLine], query: String, options: ConversationFindOptions = ConversationFindOptions()) -> [ConversationFindMatch] {
        let query = Self.query(query)
        guard !query.isEmpty else { return [] }
        var matches: [ConversationFindMatch] = []
        for line in lines.reversed() {
            let count = ranges(of: query, in: line.text, options: options).count
            for occurrence in stride(from: count - 1, through: 0, by: -1) {
                matches.append(ConversationFindMatch(line: line.id, occurrence: occurrence))
            }
        }
        return matches
    }

    /// "4 of 17", "No matches", or nothing while nothing's typed.
    static func countText(current: Int, count: Int, query: String) -> String {
        guard !Self.query(query).isEmpty else { return "" }
        return count == 0 ? "No matches" : "\(current + 1) of \(count)"
    }

    /// The count as VoiceOver reads it: "Match 4 of 17".
    static func countAccessibilityLabel(current: Int, count: Int, query: String) -> String {
        guard !Self.query(query).isEmpty else { return "" }
        return count == 0 ? "No matches" : "Match \(current + 1) of \(count)"
    }

    /// What VoiceOver says on reaching a match: "Match 3 of 12, nadia:
    /// reads the release notes".
    static func announcement(current: Int, count: Int, line: ConversationFindLine?) -> String {
        let place = "Match \(current + 1) of \(count)"
        guard let line else { return place }
        return [place, [line.nick, line.text].compactMap { $0 }.joined(separator: ": ")].joined(separator: ", ")
    }

    /// What VoiceOver says once typing pauses: how many there are.
    static func resultsAnnouncement(count: Int) -> String {
        count == 0 ? "No matches" : StatusAnnouncement.count(count, "match", "matches")
    }

    /// The index `delta` steps from `current` among `count` matches, round
    /// the ends: +1 is Find Next (older), -1 Find Previous (newer).
    static func step(from current: Int, by delta: Int, count: Int) -> Int {
        guard count > 0 else { return 0 }
        return ((current + delta) % count + count) % count
    }
}

/// A demo render's find on iPhone and iPad: the system's find bar opens
/// with `text` typed, on its `match`th match from the newest.
struct DemoConversationFind {
    let text: String
    let match: Int
}

/// What the message text cache draws over the lines with matches
/// (`MessageTextCache.setFind`).
nonisolated struct ConversationFindHighlight: Equatable, Sendable {
    /// The words, as typed (trimmed).
    var query: String
    /// The lines with a match.
    var lines: Set<UUID>
    var current: ConversationFindMatch?
    var options = ConversationFindOptions()
    /// Underline every match too (Differentiate Without Color): not by
    /// color alone.
    var underlines = false

    /// The lines whose highlights differ between `old` and `new`: only those
    /// rows are drawn again.
    static func changedLines(from old: ConversationFindHighlight?, to new: ConversationFindHighlight?) -> Set<UUID> {
        switch (old, new) {
        case (nil, nil): return []
        case (let old?, nil): return old.lines
        case (nil, let new?): return new.lines
        case (let old?, let new?):
            if old.query != new.query || old.options != new.options || old.underlines != new.underlines {
                return old.lines.union(new.lines)
            }
            var changed = old.lines.symmetricDifference(new.lines)
            if old.current != new.current {
                if let line = old.current?.line { changed.insert(line) }
                if let line = new.current?.line { changed.insert(line) }
            }
            return changed
        }
    }
}

/// Find in Conversation while it's open in a window (`UIState.conversationFind`).
/// What's typed changes this object only: the window around it is told as
/// it opens and closes, and the list when what's highlighted changes.
@MainActor
@Observable
final class ConversationFindModel: Identifiable {
    let id = UUID()
    let bufferID: BufferID
    /// What's typed.
    private(set) var query = ""
    /// How it matches (iPadOS's find bar's options).
    private(set) var options = ConversationFindOptions()
    private(set) var matches: [ConversationFindMatch] = []
    /// Index into `matches`, newest first.
    private(set) var current = 0
    /// The words searched for, once matching has caught up with typing.
    private(set) var searchedQuery = ""
    /// And how they were matched.
    private(set) var searchedOptions = ConversationFindOptions()
    /// Bumped as what's highlighted changes: the list reads it.
    private(set) var highlightRevision = 0
    /// The current match's line, for the list to bring into view when it's
    /// off screen.
    private(set) var scrollRequest: ScrollRequest?
    /// Bumped by ⌘F while it's open: the field takes the keys again.
    private(set) var focusRequest = 0

    struct ScrollRequest: Equatable {
        let line: UUID
        let token = UUID()
    }

    /// The conversation's lines as it shows them, oldest first: set by the
    /// list while it's on screen.
    @ObservationIgnored var lineSource: (() -> [ConversationFindLine])?
    /// Told after each search and step: the system's find bar on iPhone
    /// and iPad asks again how many there are and which one it's on.
    @ObservationIgnored var onResultsChanged: (() -> Void)?
    /// Each match's line, for VoiceOver: kept from the last search.
    @ObservationIgnored private var lines: [UUID: ConversationFindLine] = [:]
    /// The search waiting for a pause in typing.
    @ObservationIgnored private var typingTask: Task<Void, Never>?
    /// A search for changed lines is waiting (`linesChanged`).
    @ObservationIgnored private var refreshWaiting = false
    @ObservationIgnored private var searchesStarted = 0
    /// Closed: nothing more is searched or shown.
    @ObservationIgnored private var isClosed = false
    /// The match a demo render asked for (`setQuery(_:landingOn:)`), until
    /// a search finds it.
    @ObservationIgnored private var landing: Int?
    /// Steps asked for (Return, ⌘G, ↑) before matching caught up with
    /// typing: taken in what the search finds (`step(_:)`).
    @ObservationIgnored private var stepsWaiting = 0
    /// The words and options a search under way is matching, until it's
    /// done.
    @ObservationIgnored private var searchUnderWay: (query: String, options: ConversationFindOptions)?
    /// Words are typed that haven't been searched yet: Find Next and
    /// Previous work already (`canStep`). Changes as a pause in typing
    /// starts and ends, not with each key.
    private(set) var awaitsSearch = false
    /// The pause in typing before a search.
    nonisolated static let debounce: Duration = .milliseconds(150)

    init(bufferID: BufferID) {
        self.bufferID = bufferID
    }

    var currentMatch: ConversationFindMatch? {
        matches.indices.contains(current) ? matches[current] : nil
    }

    /// Whether Find Next and Previous (⌘G, ⇧⌘G) do anything: there are
    /// matches, or words typed that a step searches first.
    var canStep: Bool { !matches.isEmpty || awaitsSearch }

    /// What's typed (or how it matches) isn't what was last searched.
    private var isBehindTyping: Bool {
        ConversationFindMatching.query(query) != searchedQuery || options != searchedOptions
    }

    var countText: String {
        ConversationFindMatching.countText(current: current, count: matches.count, query: searchedQuery)
    }

    /// The lines with a match: made once per search, not per look.
    @ObservationIgnored private(set) var linesWithMatches: Set<UUID> = []

    /// What the list draws.
    func highlight(underlines: Bool) -> ConversationFindHighlight? {
        let query = ConversationFindMatching.query(searchedQuery)
        guard !query.isEmpty, !matches.isEmpty else { return nil }
        return ConversationFindHighlight(query: query, lines: linesWithMatches, current: currentMatch, options: searchedOptions, underlines: underlines)
    }

    /// A new query, typed: searched after a pause in typing. `landingOn`:
    /// the match to go to once it's found (demo renders), rather than the
    /// newest.
    func setQuery(_ text: String, options: ConversationFindOptions? = nil, landingOn match: Int? = nil) {
        let options = options ?? self.options
        let isChanged = ConversationFindMatching.query(text) != ConversationFindMatching.query(query) || options != self.options
        query = text
        if options != self.options { self.options = options }
        if let match { landing = match }
        // Other words: they start on their first match, as new words do,
        // whatever was pressed for the last ones.
        if isChanged { stepsWaiting = 0 }
        let awaits = isBehindTyping && !ConversationFindMatching.query(text).isEmpty
        if awaitsSearch != awaits { awaitsSearch = awaits }
        // The same words again (iPadOS's find bar can send them as it
        // steps) while a step's search is on its way: that one does.
        if !isChanged, stepsWaiting != 0 { return }
        searchSoon(after: Self.debounce)
    }

    /// Starts a search for what's typed, after `pause` (a pause in typing)
    /// or at once, in place of one that's waiting.
    private func searchSoon(after pause: Duration?) {
        typingTask?.cancel()
        typingTask = Task { @MainActor [weak self] in
            if let pause { try? await Task.sleep(for: pause) }
            guard !Task.isCancelled else { return }
            await self?.search()
        }
    }

    /// The conversation's list is on screen with its lines (`lineSource`
    /// set): what's typed is searched for there.
    func linesAttached() {
        linesChanged()
    }

    /// The conversation's lines changed (a new message, older history):
    /// searched again, staying on the same match where it's still there.
    /// A busy channel's lines come in one after another: one search waits
    /// for them all, and isn't put off by each.
    func linesChanged() {
        guard !isClosed, !refreshWaiting, !ConversationFindMatching.query(query).isEmpty else { return }
        refreshWaiting = true
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: Self.debounce)
            guard let self, !self.isClosed else { return }
            self.refreshWaiting = false
            await self.search()
        }
    }

    /// Searches now (demo renders, tests).
    func searchNow() async {
        typingTask?.cancel()
        await search()
    }

    /// Matches what's typed in the lines as they are now. Of searches that
    /// overlap, the last one started wins.
    private func search() async {
        searchesStarted &+= 1
        let generation = searchesStarted
        let query = ConversationFindMatching.query(self.query)
        let options = self.options
        searchUnderWay = (query, options)
        defer { if generation == searchesStarted { searchUnderWay = nil } }
        let source = query.isEmpty ? [] : (lineSource?() ?? [])
        let (found, foundLines) = await Task.detached(priority: .userInitiated) {
            ConversationFindMatching.search(source, query: query, options: options)
        }.value
        guard !isClosed, generation == searchesStarted, ConversationFindMatching.query(self.query) == query, self.options == options else { return }
        // Read after the matching: a step pressed while it ran counts.
        let steps = stepsWaiting
        stepsWaiting = 0
        if awaitsSearch { awaitsSearch = false }
        let previous = currentMatch
        lines = foundLines
        linesWithMatches = Set(foundLines.keys)
        let isNewQuery = query != ConversationFindMatching.query(searchedQuery) || options != searchedOptions
        searchedQuery = query
        searchedOptions = options
        matches = found
        // The same words: on the same match, where it still is.
        current = (isNewQuery ? nil : previous.flatMap { found.firstIndex(of: $0) }) ?? 0
        var landed = false
        if let landing, !found.isEmpty {
            current = min(landing, found.count - 1)
            self.landing = nil
            landed = true
        }
        // Return, ⌘G or an arrow pressed before the pause in typing ended:
        // taken from the match these words show first, as after the pause.
        let stepped = steps != 0 && !found.isEmpty
        if stepped { current = ConversationFindMatching.step(from: current, by: steps, count: found.count) }
        highlightRevision &+= 1
        onResultsChanged?()
        if isNewQuery || landed || stepped {
            requestScroll()
            if stepped {
                announceCurrent()
            } else if !query.isEmpty {
                StatusAnnouncement.post(ConversationFindMatching.resultsAnnouncement(count: found.count))
            }
        }
    }

    /// Find Next (+1, older) or Find Previous (-1, newer). Right after
    /// typing, before the pause that searches, what's typed is searched at
    /// once and the step taken in what that finds: never in the last
    /// words' matches. With `waitsForTyping` false (iPhone and iPad's
    /// find bar, which steps on its own as words are typed into it), a
    /// step then is dropped, and the words start on their first match.
    func step(_ delta: Int, waitsForTyping: Bool = true) {
        guard !isClosed else { return }
        if isBehindTyping {
            guard waitsForTyping else { return }
            stepsWaiting += delta
            let typed = ConversationFindMatching.query(query)
            if searchUnderWay.map({ $0.query == typed && $0.options == options }) != true {
                searchSoon(after: nil)
            }
            return
        }
        guard !matches.isEmpty else { return }
        current = ConversationFindMatching.step(from: current, by: delta, count: matches.count)
        highlightRevision &+= 1
        onResultsChanged?()
        requestScroll()
        announceCurrent()
    }

    /// Says which match it's on, and its line, for VoiceOver.
    private func announceCurrent() {
        let line = currentMatch.flatMap { lines[$0.line] }
        StatusAnnouncement.post(ConversationFindMatching.announcement(current: current, count: matches.count, line: line), priority: .immediate)
    }

    /// The field takes the keys again (⌘F while it's open).
    func requestFocus() {
        focusRequest &+= 1
    }

    private func requestScroll() {
        if let line = currentMatch?.line { scrollRequest = ScrollRequest(line: line) }
    }

    /// Stops a search under way: it's closing.
    func cancel() {
        isClosed = true
        typingTask?.cancel()
    }
}

extension UIState {
    /// Find in Conversation… (⌘F, the palette, the conversation's menu): on
    /// the Mac, the bar; on iPhone and iPad, the system's find bar, which
    /// opens the model as it starts (`ConversationFindTouch`).
    func showConversationFind(bufferID: BufferID) {
        #if os(macOS)
        openConversationFind(bufferID: bufferID)
        #else
        commandField = nil
        commandPalette = nil
        // After the palette or the menu has gone, so the find bar's field
        // can take the keys.
        Task { @MainActor [weak self] in
            self?.conversationFindPresenter?()
        }
        #endif
    }

    /// Opens Find in Conversation in the selected conversation (⌘F), or,
    /// when it's open, puts the keys back in its field. Closes what else
    /// would be over the conversation (Search or Commands, the palette).
    func openConversationFind(bufferID: BufferID) {
        commandField = nil
        commandPalette = nil
        if let find = conversationFind, find.bufferID == bufferID {
            find.requestFocus()
            return
        }
        conversationFind?.cancel()
        conversationFind = ConversationFindModel(bufferID: bufferID)
    }

    /// Opens Find in Conversation with `text` typed, on its `match`th
    /// match from the newest (demo renders: `--find`, `--find-current`).
    func startConversationFind(bufferID: BufferID, text: String, match: Int) {
        #if os(macOS)
        openConversationFind(bufferID: bufferID)
        conversationFind?.setQuery(text, landingOn: max(0, match))
        #else
        demoConversationFind = DemoConversationFind(text: text, match: max(0, match))
        #endif
    }

    /// Closes it and clears the highlights; the message box gets the keys.
    func closeConversationFind(focusingMessageBox: Bool = true) {
        guard let find = conversationFind else { return }
        find.cancel()
        conversationFind = nil
        #if os(iOS)
        conversationFindDismisser?()
        #endif
        if focusingMessageBox { focusInput() }
    }
}

/// Marks the current match's text in its row (`MessageBodyText`), so the
/// list can measure whether it's all in view
/// (`MessageListController.findMatchScrollDistance(for:)`). Draws nothing.
#if os(macOS)
struct FindMatchAnchor: NSViewRepresentable {
    @Environment(MessageListController.self) private var controller
    let line: UUID

    final class AnchorView: NSView {
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }

    // Both: a new view isn't always updated right after it's made. The
    // controller keeps it weakly.
    func makeNSView(context: Context) -> AnchorView {
        let view = AnchorView()
        view.setAccessibilityElement(false)
        controller.setFindMatchView(view, line: line)
        return view
    }

    func updateNSView(_ view: AnchorView, context: Context) {
        controller.setFindMatchView(view, line: line)
    }
}
#else
struct FindMatchAnchor: UIViewRepresentable {
    @Environment(MessageListController.self) private var controller
    let line: UUID

    final class AnchorView: UIView {
        override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? { nil }
    }

    func makeUIView(context: Context) -> AnchorView {
        let view = AnchorView()
        view.isAccessibilityElement = false
        view.isUserInteractionEnabled = false
        controller.setFindMatchView(view, line: line)
        return view
    }

    func updateUIView(_ view: AnchorView, context: Context) {
        controller.setFindMatchView(view, line: line)
    }
}
#endif
