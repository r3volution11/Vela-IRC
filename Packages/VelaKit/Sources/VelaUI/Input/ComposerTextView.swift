// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

#if os(macOS)
import AppKit
#else
import GameController
import UIKit
#endif
import os
import SwiftUI
import VelaCore
import VelaTheme

/// Colors, font and text settings for the composer's text view.
struct ComposerAppearance: Equatable {
    var font: PlatformFont
    var textColor: PlatformColor
    var placeholderColor: PlatformColor
    var caretColor: PlatformColor
    var selectionColor: PlatformColor
    var placeholder: String
    /// Spelling, autocorrect, substitutions and Writing Tools.
    var textChecking: TextCheckingOptions
    var accessibilityLabel: String
    /// What completed nicks' colors come from: when they change, the nicks
    /// in the box are colored again (`ComposerActions.nickColor`).
    var nickColors = ComposerNickColors()
}

/// What a nick's color in the message list comes from: the theme's nick
/// colors and your own nick's, and the nick color settings. Only compared,
/// so a completed nick in the message box (`CompletedNickStyle`) follows a
/// new theme, Increase Contrast and the settings.
struct ComposerNickColors: Equatable {
    var themeID = ""
    var palette: [ThemeColor] = []
    var selfNick: ThemeColor?
    var colorNicks = true
    var shades = false

    init() {}

    init(theme: ResolvedTheme, colorNicks: Bool) {
        themeID = theme.id
        palette = theme.nickPalette
        selfNick = theme.color(ThemeKey.chatSelfNick)
        self.colorNicks = colorNicks
        shades = theme.usesNickShades
    }
}

/// What text checking needs to know about the conversation: words it must
/// leave alone.
struct ComposerTextContext {
    /// Members (or the other person in a query), plus your own nick.
    var nicks: [String]
    /// Characters that start a channel name on this network.
    var channelTypes: Set<Character>
}

/// What the composer asks of its owner.
struct ComposerActions {
    /// Return was pressed (without ⇧/⌥).
    var submit: () -> Void
    /// The user changed the text (typing, pasting, completing) — not
    /// programmatic updates, and not edits made while Writing Tools works.
    var userEdited: (String) -> Void
    /// ↑ on the first line. Return true if a history entry was recalled.
    var historyPrevious: () -> Bool
    /// ↓ on the last line. Return true if handled.
    var historyNext: () -> Bool
    /// Escape. Return true if something was dismissed.
    var escape: () -> Bool
    /// Page Up, Page Down, Home and End (and Esc with nothing to cancel,
    /// `.present`) scroll the message list instead of the text. Return
    /// false when there's no list to scroll.
    var scrollMessages: (MessageListScroll) -> Bool = { _ in false }
    /// A paste is about to happen. Return true to take it over (it's not inserted).
    var interceptPaste: (String) -> Bool
    /// Tab-completion candidates for the word before the caret.
    var completions: (_ word: String, _ atLineStart: Bool) -> [String]
    /// Whether the candidates for `word` are nicks, not commands, channels
    /// or emoji: a completed nick shows bold, in its color (#184).
    var completesNicks: (_ word: String) -> Bool = { _ in false }
    /// The color the message list gives `nick`, for a completed nick; nil
    /// with nick colors off, where it's bold in the box's own color.
    var nickColor: (_ nick: String) -> PlatformColor? = { _ in nil }
    /// iPhone and iPad: what the suggestion bar should offer now, as the
    /// text or the caret moves (nil: nothing).
    var suggestionsChanged: (ComposerSuggestions?) -> Void = { _ in }
    /// A spelling or substitution switch was flipped in the Edit menu or
    /// the right-click menu; save it so it sticks.
    var textCheckingToggled: (TextCheckingToggle, Bool) -> Void = { _, _ in }
    /// Nicks and channel types, read when text is checked.
    var textContext: () -> ComposerTextContext = { ComposerTextContext(nicks: [], channelTypes: ["#", "&"]) }
    /// Delete with the caret at the very start and nothing selected.
    /// Return true if something before the text (a GIF) was removed.
    var deleteBackwardAtStart: () -> Bool = { false }
    /// iPhone and iPad: opens the emoji and GIF picker, from the menu a
    /// long press in the text brings up, where it's called `title`.
    var picker: (title: String, show: () -> Void)?
}

/// What the composer's owner can have its text view do at once, where a
/// binding reaches it only at the next update.
@MainActor
final class ComposerControl {
    /// Takes what's being composed as typed, and reports the text
    /// (`Coordinator.commitComposition()`). A send does it first, so the
    /// message has all of it and the box can empty (#168).
    var commitComposition: () -> Void = {}
}

/// Text to insert at the caret, delivered once per `id`.
struct ComposerInsertion: Equatable {
    let id = UUID()
    let text: String
    /// `text` is a nick to mention: it's spaced (or followed by a colon)
    /// for where the caret is (`mentionText(for:before:)`).
    var isMention = false

    /// A nick mentioned from a menu: `nick: ` to start a message,
    /// ` nick ` after a word, `nick ` after a space.
    static func mentionText(for nick: String, before preceding: String) -> String {
        mention(nick, before: preceding).text
    }

    /// `mentionText(for:before:)`, and where the nick is in it: the nick
    /// shows bold, in its color, as a completed one does (#184), and the
    /// colon and spaces around it stay plain (`CompletedNickStyle`).
    static func mention(_ nick: String, before preceding: String) -> (text: String, nickRange: NSRange) {
        let nickRange = NSRange(location: 0, length: (nick as NSString).length)
        guard let last = preceding.last else { return ("\(nick): ", nickRange) }
        if last.isWhitespace { return ("\(nick) ", nickRange) }
        return (" \(nick) ", NSRange(location: 1, length: nickRange.length))
    }
}

/// The composer's multi-line editor: an `NSTextView` that grows from one line
/// to `maxLines` and then scrolls, with chat key handling (Return sends,
/// ⇧Return/⌥Return insert a newline, Tab completes, ↑/↓ walk history,
/// Escape dismisses, or with nothing to dismiss jumps to the newest
/// message; Page Up/Down, Home and End scroll the messages) and
/// `:shortcode:` emoji replacement.
///
/// macOS text checking (spelling, grammar, autocorrect, text replacements,
/// smart quotes and dashes) follows ``ComposerAppearance/textChecking`` and
/// never changes IRC syntax (``ProtectedTextRanges``) or text Vela put
/// there itself. Writing Tools gets the panel experience (the view stays
/// on TextKit 1); while it works, Return doesn't send and typing
/// indicators and emoji replacement pause.
#if os(macOS)
struct ComposerTextView: NSViewRepresentable {
    @Binding var text: String
    @Binding var height: CGFloat
    @Binding var isFocused: Bool
    var appearance: ComposerAppearance
    /// Changing this focuses the editor.
    var focusRequest: Int
    /// iOS's on-screen keyboard; the Mac goes by `focusRequest`, which
    /// changes with it.
    var typingRequest = 0
    /// Whether another area of the window has the keyboard focus (the
    /// sidebar, the messages, the member list): a new editor, after
    /// switching channels, then leaves it there instead of taking it.
    var yieldsFocus: () -> Bool = { false }
    /// iPhone and iPad's sheets over the conversation; the Mac's take the
    /// keys themselves, and Settings is a window of its own.
    var isCovered = false
    /// With several tiles: whether what's typed may go in (`TypingGate`).
    /// Nil outside the window's tiles.
    var typingGate: TypingGate?
    var insertion: ComposerInsertion?
    /// iPhone and iPad's suggestion bar; the Mac completes with Tab.
    var suggestionPick: ComposerSuggestionPick?
    var maxLines = 8
    var actions: ComposerActions
    /// Filled in with what the owner can have this text view do at once.
    var control: ComposerControl?

    static let verticalInset: CGFloat = 7

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    func makeNSView(context: Context) -> NSScrollView {
        let coordinator = context.coordinator
        let scrollView = NSScrollView()
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder
        scrollView.hasVerticalScroller = false
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.scrollerStyle = .overlay
        scrollView.verticalScrollElasticity = .none

        let textView = ComposerNSTextView(usingTextLayoutManager: false)
        let contentSize = scrollView.contentSize
        textView.frame = NSRect(origin: .zero, size: contentSize)
        textView.minSize = NSSize(width: 0, height: 0)
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.textContainer?.containerSize = NSSize(width: contentSize.width, height: CGFloat.greatestFiniteMagnitude)
        textView.textContainer?.widthTracksTextView = true
        textView.textContainer?.lineFragmentPadding = 0
        textView.textContainerInset = NSSize(width: 0, height: Self.verticalInset)

        textView.drawsBackground = false
        textView.isRichText = false
        textView.importsGraphics = false
        textView.allowsImageEditing = false
        textView.allowsUndo = true
        textView.usesFindBar = false
        textView.usesFontPanel = false
        // Spelling, grammar, autocorrect, text replacements, smart quotes and
        // dashes and Writing Tools come from the appearance (see apply).
        // These stay off: they'd change what's sent.
        textView.isAutomaticLinkDetectionEnabled = false
        textView.isAutomaticDataDetectionEnabled = false
        textView.isAutomaticTextCompletionEnabled = false
        textView.smartInsertDeleteEnabled = false
        textView.allowedWritingToolsResultOptions = .plainText
        textView.focusRingType = .none
        textView.setAccessibilityRole(.textArea)

        textView.delegate = coordinator
        textView.textStorage?.delegate = coordinator
        textView.onPaste = { [weak coordinator] text in coordinator?.parent.actions.interceptPaste(text) ?? false }
        textView.onFocusChange = { [weak coordinator] focused in coordinator?.focusChanged(focused) }
        textView.passesTypingOn = { [weak coordinator] deliver in coordinator?.passesTypingOn(deliver) ?? false }
        textView.keyboardTile = typingGate?.tile
        textView.onWidthChange = { [weak coordinator] in coordinator?.updateHeight(deferred: true) }
        textView.onAttachedToWindow = { [weak coordinator] in
            guard let coordinator, !coordinator.parent.yieldsFocus() else { return }
            coordinator.focus(force: false)
        }
        textView.onTextCheckingToggle = { [weak coordinator] toggle, isOn in coordinator?.textCheckingToggled(toggle, isOn: isOn) }
        textView.onWillCheckText = { [weak coordinator] in coordinator?.refreshIgnoredWords() }
        textView.textCheckingFilter = { [weak coordinator] results in coordinator?.filter(results) ?? results }
        textView.onWillType = { [weak coordinator] event in coordinator?.willType(event) }
        textView.onWillChangeText = { [weak coordinator] in coordinator?.willChangeText() }
        control?.commitComposition = { [weak coordinator] in coordinator?.willSend() }

        scrollView.documentView = textView
        coordinator.textView = textView
        coordinator.scrollView = scrollView
        coordinator.apply(appearance)
        coordinator.lastFocusRequest = focusRequest
        coordinator.setInitialText(text)
        coordinator.updateHeight(deferred: true)
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        let coordinator = context.coordinator
        coordinator.parent = self
        guard let textView = coordinator.textView else { return }
        textView.keyboardTile = typingGate?.tile

        if coordinator.appliedAppearance != appearance {
            coordinator.apply(appearance)
            coordinator.updateHeight(deferred: true)
        }
        // Writing Tools owns the text until it's done.
        if textView.string != text, !textView.hasMarkedText(), !coordinator.isWritingToolsActive {
            coordinator.replaceAll(with: text)
        }
        if let insertion, insertion.id != coordinator.lastInsertionID {
            coordinator.lastInsertionID = insertion.id
            // On the next turn: the edit reports the new text through the
            // binding, which a write during this update loses. The next
            // update then put the old text back (a Mention chosen while
            // the message box didn't have the focus came to nothing).
            DispatchQueue.main.async { [weak coordinator] in coordinator?.insert(insertion) }
        }
        if focusRequest != coordinator.lastFocusRequest {
            coordinator.lastFocusRequest = focusRequest
            if typingGate?.answersFocusRequest() ?? true { coordinator.focus(force: true) }
        }
    }

    static func dismantleNSView(_ scrollView: NSScrollView, coordinator: Coordinator) {
        coordinator.endWritingToolsUndoGroup()
    }

    // MARK: Coordinator

    final class Coordinator: NSObject, NSTextViewDelegate, @preconcurrency NSTextStorageDelegate {
        var parent: ComposerTextView
        weak var textView: ComposerNSTextView?
        weak var scrollView: NSScrollView?
        var appliedAppearance: ComposerAppearance?
        var lastFocusRequest = 0
        var lastInsertionID: UUID?
        /// `TypingGate.stamp()` as the box took the keyboard.
        private var typingStamp: Int?

        private var reportedFocus = false
        private var isProgrammaticChange = false
        private var isApplyingCompletion = false
        /// Inserting text for the user (an edited paste): a user edit, but
        /// never autocorrected.
        private var isInserting = false
        private var completion: CompletionState?
        /// The box's font and color, and the bold completed nicks take
        /// (`CompletedNickStyle`).
        private var nickFonts: CompletedNickStyle.Fonts?
        /// What changed in the text since completed nicks were last
        /// looked at.
        private var nickEdit: NSRange?

        /// Text Vela put in itself, which autocorrect leaves alone.
        private(set) var insertedRanges = InsertedTextRanges()
        /// Nicks last given to the spell checker to ignore.
        private var ignoredNicks: Set<String> = []
        private var lastNicks: [String]?
        private var nickSet = NickSet([String]())

        // Writing Tools
        private var writingToolsUndo = WritingToolsUndoGroup()
        private var textBeforeWritingTools: String?
        /// When Writing Tools' session began or last changed the text.
        private var writingToolsActivity = ContinuousClock.now
        /// How long Writing Tools may do nothing and still hold the keys.
        var writingToolsPatience: Duration = .seconds(30)
        /// A Return or Tab has been held back in this session: the next
        /// one goes through.
        private var heldKeyForWritingTools = false
        nonisolated private static let log = Logger(subsystem: "io.github.r3volution11.Vela", category: "WritingTools")

        private struct CompletionState {
            var range: NSRange
            var candidates: [String]
            var index: Int
            /// The candidates are nicks (`ComposerActions.completesNicks`).
            var isNick: Bool
        }

        init(parent: ComposerTextView) {
            self.parent = parent
        }

        func apply(_ appearance: ComposerAppearance) {
            appliedAppearance = appearance
            guard let textView else { return }
            textView.font = appearance.font
            textView.textColor = appearance.textColor
            textView.insertionPointColor = appearance.caretColor
            textView.typingAttributes = [.font: appearance.font, .foregroundColor: appearance.textColor]
            textView.selectedTextAttributes = [.backgroundColor: appearance.selectionColor, .foregroundColor: appearance.textColor]
            // The font and color just went over all the text: completed
            // nicks take theirs again, in the new theme, size or settings.
            let fonts = CompletedNickStyle.Fonts(regular: appearance.font, color: appearance.textColor)
            nickFonts = fonts
            if let storage = textView.textStorage, storage.length > 0 {
                storage.beginEditing()
                CompletedNickStyle.restyle(storage, fonts: fonts, color: parent.actions.nickColor)
                storage.endEditing()
            }
            applyTextChecking(appearance.textChecking)
            textView.placeholder = NSAttributedString(
                string: appearance.placeholder,
                attributes: [.font: appearance.font, .foregroundColor: appearance.placeholderColor]
            )
            textView.setAccessibilityLabel(appearance.accessibilityLabel)
            textView.setAccessibilityPlaceholderValue(appearance.placeholder)
        }

        /// Sets only what changed, so a pending check isn't restarted for nothing.
        private func applyTextChecking(_ options: TextCheckingOptions) {
            guard let textView else { return }
            if textView.isContinuousSpellCheckingEnabled != options.spelling {
                textView.isContinuousSpellCheckingEnabled = options.spelling
            }
            if textView.isGrammarCheckingEnabled != options.grammar {
                textView.isGrammarCheckingEnabled = options.grammar
            }
            if textView.isAutomaticSpellingCorrectionEnabled != options.autocorrect {
                textView.isAutomaticSpellingCorrectionEnabled = options.autocorrect
            }
            if textView.isAutomaticTextReplacementEnabled != options.textReplacements {
                textView.isAutomaticTextReplacementEnabled = options.textReplacements
            }
            if textView.isAutomaticQuoteSubstitutionEnabled != options.smartQuotes {
                textView.isAutomaticQuoteSubstitutionEnabled = options.smartQuotes
            }
            if textView.isAutomaticDashSubstitutionEnabled != options.smartDashes {
                textView.isAutomaticDashSubstitutionEnabled = options.smartDashes
            }
            let behavior: NSWritingToolsBehavior = options.writingTools ? .default : .none
            if textView.writingToolsBehavior != behavior {
                textView.writingToolsBehavior = behavior
            }
        }

        // MARK: Text checking

        /// The Edit menu or right-click menu flipped a switch on the text
        /// view; save it as a setting (which re-applies it here).
        func textCheckingToggled(_ toggle: TextCheckingToggle, isOn: Bool) {
            parent.actions.textCheckingToggled(toggle, isOn)
        }

        /// Keeps the conversation's nicks out of the spell checker's
        /// complaints. Called before each check; cheap when nothing changed.
        func refreshIgnoredWords() {
            guard let textView, textView.isContinuousSpellCheckingEnabled else { return }
            let wanted = Set(currentContext().nicks)
            guard wanted != ignoredNicks else { return }
            let checker = NSSpellChecker.shared
            let tag = textView.spellCheckerDocumentTag
            // Keep words the user chose to ignore with "Ignore Spelling".
            var words = Set(checker.ignoredWords(inSpellDocumentWithTag: tag) ?? [])
            words.subtract(ignoredNicks)
            words.formUnion(wanted)
            ignoredNicks = wanted
            checker.setIgnoredWords(Array(words), inSpellDocumentWithTag: tag)
        }

        /// The conversation's nicks and channel types, with ``nickSet`` kept
        /// in step.
        private func currentContext() -> ComposerTextContext {
            let context = parent.actions.textContext()
            if context.nicks != lastNicks {
                lastNicks = context.nicks
                nickSet = NickSet(context.nicks)
            }
            return context
        }

        func protectedRanges(for text: String) -> ProtectedTextRanges {
            let context = currentContext()
            return ProtectedTextRanges.compute(text: text, nicks: nickSet, channelTypes: context.channelTypes)
        }

        /// Drops corrections that would touch IRC syntax or text Vela put
        /// there, and spelling underlines on nicks, channels, links and code.
        func filter(_ results: [NSTextCheckingResult]) -> [NSTextCheckingResult] {
            guard let textView, !results.isEmpty else { return results }
            let text = textView.string
            return TextCheckingFilter.filter(
                results,
                textLength: (text as NSString).length,
                protected: protectedRanges(for: text),
                inserted: insertedRanges.ranges,
                allowsSubstitutions: !isWritingToolsActive
            )
        }

        func textStorage(
            _ textStorage: NSTextStorage,
            didProcessEditing editedMask: NSTextStorageEditActions,
            range editedRange: NSRange,
            changeInLength delta: Int
        ) {
            guard editedMask.contains(.editedCharacters) else { return }
            insertedRanges.record(
                editedRange: editedRange,
                changeInLength: delta,
                inserted: isProgrammaticChange || isApplyingCompletion || isInserting || isWritingToolsActive
            )
            // Looked at once the edit is done (`repairCompletedNicks`),
            // not while the text storage is still processing it.
            nickEdit = nickEdit.map { NSUnionRange($0, editedRange) } ?? editedRange
        }

        /// A completed nick an edit made into something else goes back to
        /// plain (`CompletedNickStyle.brokenRanges`). Cheap: it looks only
        /// at the characters either side of the edit.
        private func repairCompletedNicks() {
            guard let textView, let edited = nickEdit, !textView.hasMarkedText(), !isWritingToolsActive,
                  let fonts = nickFonts, let storage = textView.textStorage
            else { return }
            nickEdit = nil
            let broken = CompletedNickStyle.brokenRanges(in: storage, editedRange: edited)
            guard !broken.isEmpty else { return }
            storage.beginEditing()
            for range in broken { CompletedNickStyle.clear(storage, range: range, fonts: fonts) }
            storage.endEditing()
        }

        /// What's typed next to a completed nick doesn't take its look.
        func textView(
            _ textView: NSTextView,
            shouldChangeTypingAttributes oldTypingAttributes: [String: Any],
            toAttributes newTypingAttributes: [NSAttributedString.Key: Any]
        ) -> [NSAttributedString.Key: Any] {
            guard let fonts = nickFonts else { return newTypingAttributes }
            return CompletedNickStyle.plainTypingAttributes(newTypingAttributes, fonts: fonts) ?? newTypingAttributes
        }

        // MARK: Composing

        /// Takes what an input method is composing (a Japanese or Chinese
        /// word not yet confirmed, an accent waiting for its letter) as
        /// typed, and reports the text. It's marked text until then, which
        /// the binding doesn't have, and which the box keeps when its text
        /// is set: a send without this went without it and left it all in
        /// the box, to go again with the next (#168). The input method lets
        /// go of it too, so the next key starts afresh: unmarked only, the
        /// next Japanese letter typed the word again in front of itself.
        func commitComposition() {
            guard let textView, textView.hasMarkedText() else { return }
            textView.unmarkText()
            textView.inputContext?.discardMarkedText()
            let value = textView.string
            if parent.text != value { parent.text = value }
        }

        // MARK: Writing Tools

        /// Writing Tools is working on the text: its session is open (from
        /// will-begin to did-end) and AppKit still says so. Either can
        /// outlast the session alone. AppKit's `isWritingToolsActive` can
        /// stay true after did-end (macOS 27's Writing Tools button, opened
        /// under the pointer and put away, left it so), and a session can
        /// end with no did-end. Read alone, either kept Return from sending
        /// in that message box until switching conversations made a new
        /// one (#155).
        ///
        /// Both together can be wrong as well: a session begins and neither
        /// ever says it's over, as after macOS had looked at what's on
        /// screen for Apple Intelligence (#303). So it counts only while
        /// Writing Tools does something, and typing, sending or a second
        /// Return or Tab ends it (`endWritingToolsSession(because:)`).
        /// Nothing macOS leaves out may cost anyone their Return key.
        var isWritingToolsActive: Bool {
            writingToolsUndo.isSessionActive && (textView?.isWritingToolsActive ?? false)
                && writingToolsActivity.duration(to: .now) < writingToolsPatience
        }

        /// A session AppKit is done with, though no did-end came, or one
        /// that has gone quiet, ends as did-end would end it: its undo
        /// group closes, and what it changed is reported.
        private func endFinishedWritingToolsSession() {
            guard !isWritingToolsActive else { return }
            endWritingToolsSession(because: "it's done or quiet")
        }

        /// Ends Vela's side of a session that's still open, if one is.
        private func endWritingToolsSession(because reason: StaticString) {
            guard writingToolsUndo.isSessionActive, let textView else { return }
            Self.log.notice("Ended a session without a did-end: \(String(describing: reason), privacy: .public). AppKit says active: \(textView.isWritingToolsActive, privacy: .public)")
            textViewWritingToolsDidEnd(textView)
        }

        /// Before a key goes in. You type on, so you're not waiting for
        /// Writing Tools, whatever macOS says.
        func willType(_ event: NSEvent) {
            guard writingToolsUndo.isSessionActive, event.modifierFlags.isDisjoint(with: [.command, .control]),
                  let key = event.characters?.unicodeScalars.first?.value,
                  // Not Return, Tab, Esc or the arrows and function keys.
                  key >= 0x20, !(0xF700...0xF8FF).contains(key) else { return }
            endWritingToolsSession(because: "typing")
        }

        /// Sending takes the text as it stands.
        func willSend() {
            endWritingToolsSession(because: "sending")
            commitComposition()
        }

        func textViewWritingToolsWillBegin(_ textView: NSTextView) {
            Self.log.notice("A session began")
            writingToolsUndo.sessionWillBegin()
            writingToolsActivity = .now
            heldKeyForWritingTools = false
            textBeforeWritingTools = textView.string
            // The result is its own undo step, apart from what was typed.
            textView.breakUndoCoalescing()
            completion = nil
        }

        func textViewWritingToolsDidEnd(_ textView: NSTextView) {
            writingToolsUndo.sessionDidEnd()
            textView.breakUndoCoalescing()
            repairCompletedNicks()
            let value = textView.string
            if parent.text != value { parent.text = value }
            if let before = textBeforeWritingTools, before != value {
                parent.actions.userEdited(value)
            }
            textBeforeWritingTools = nil
            updateHeight(deferred: true)
        }

        func textView(_ textView: NSTextView, writingToolsIgnoredRangesInEnclosingRange enclosingRange: NSRange) -> [NSValue] {
            protectedRanges(for: textView.string)
                .ranges(in: enclosingRange)
                .map { NSValue(range: $0) }
        }

        /// Called before every text change. Writing Tools' edits are grouped
        /// into one undo step (see ``WritingToolsUndoGroup``).
        func willChangeText() {
            if writingToolsUndo.isSessionActive { writingToolsActivity = .now }
            writingToolsUndo.textWillChange(textView?.undoManager)
        }

        func endWritingToolsUndoGroup() {
            writingToolsUndo.close()
        }

        // MARK: Focus

        func focus(force: Bool) {
            guard let textView else { return }
            guard let window = textView.window else {
                textView.wantsFocusOnAttach = true
                return
            }
            if !force && !Self.mayTakeFocus(from: window.firstResponder) { return }
            window.makeFirstResponder(textView)
        }

        /// Don't pull focus out of another text field, or out of a list the
        /// user is moving through with the keyboard (e.g. the sidebar).
        private static func mayTakeFocus(from responder: NSResponder?) -> Bool {
            guard let responder else { return true }
            if responder is ComposerNSTextView || responder is NSWindow { return true }
            if responder is NSTextView { return false }
            if responder is NSTableView {
                let type = NSApp.currentEvent?.type
                return !(type == .keyDown || type == .keyUp)
            }
            return true
        }

        func focusChanged(_ focused: Bool) {
            // Deferred: focus can move during a SwiftUI update (makeFirstResponder
            // from updateNSView). Compare against the last report, not the
            // binding, which may not have caught up yet.
            guard reportedFocus != focused else { return }
            reportedFocus = focused
            // Where the window's tiles stood as it took the keyboard.
            typingStamp = focused ? parent.typingGate?.stamp() : nil
            // Also before each check; this covers a draft checked on focus.
            if focused { refreshIgnoredWords() }
            reportFocus(focused)
        }

        /// Typing goes where the focus is: the box taking it makes its tile
        /// the active one, as it says it has it, if it has it still and no
        /// tile was made active meanwhile (`TypingGate.tookKeyboard`).
        private func reportFocus(_ focused: Bool) {
            let binding = parent.$isFocused
            let gate = parent.typingGate
            let stamp = typingStamp
            Task { @MainActor [weak self] in
                binding.wrappedValue = focused
                if focused, self?.reportedFocus == true { gate?.tookKeyboard(at: stamp) }
            }
        }

        /// Before a key or a paste goes in: with several tiles, whether it's
        /// another tile's now (`TypingGate`). If so, that tile's box or
        /// field takes the keyboard and `deliver` hands it the key (or,
        /// with none there yet, the key is dropped with a beep), and this
        /// returns true.
        func passesTypingOn(_ deliver: (PlatformView) -> Void) -> Bool {
            guard !Self.isPassingOn, let gate = parent.typingGate, let tile = gate.redirect(since: typingStamp) else { return false }
            Self.isPassingOn = true
            defer { Self.isPassingOn = false }
            if let target = gate.takeKeyboard(for: tile, in: textView?.window) {
                deliver(target)
            } else {
                Beep.play()
            }
            return true
        }

        /// A key on its way to another tile's view.
        private static var isPassingOn = false

        // MARK: Text

        /// Replaces the whole text (send, history recall, draft restore)
        /// without reporting it as a user edit. Undoable.
        func replaceAll(with newText: String) {
            guard let textView else { return }
            let full = NSRange(location: 0, length: (textView.string as NSString).length)
            // A correction offered for the old text has nothing left to correct.
            NSSpellChecker.shared.dismissCorrectionIndicator(for: textView)
            isProgrammaticChange = true
            if textView.shouldChangeText(in: full, replacementString: newText) {
                textView.replaceCharacters(in: full, with: newText)
                textView.didChangeText()
            }
            isProgrammaticChange = false
            clearCompletedNicks()
            textView.setSelectedRange(NSRange(location: (newText as NSString).length, length: 0))
            completion = nil
            textView.needsDisplay = true
            updateHeight(deferred: true)
            textView.scrollRangeToVisible(textView.selectedRange())
        }

        /// The text the view starts with (a restored draft): not undoable,
        /// and never autocorrected.
        func setInitialText(_ initial: String) {
            guard let textView else { return }
            isProgrammaticChange = true
            textView.string = initial
            isProgrammaticChange = false
            nickEdit = nil
        }

        /// Inserts text from outside (a mention, an edited paste) at the
        /// selection.
        func insert(_ insertion: ComposerInsertion) {
            guard let textView else { return }
            guard insertion.isMention else {
                insert(insertion.text)
                return
            }
            let text = textView.string as NSString
            let caret = min(textView.selectedRange().location, text.length)
            let mention = ComposerInsertion.mention(insertion.text, before: text.substring(to: caret))
            guard let inserted = insert(mention.text) else { return }
            // The nick looks as a completed one does (#184).
            let nickRange = NSRange(location: inserted.location + mention.nickRange.location, length: mention.nickRange.length)
            styleInsertedNick((nickRange, insertion.text), in: inserted)
        }

        /// Inserts `string` at the selection as a user edit (it's reported
        /// and undoable) that autocorrect leaves alone. Where it went, nil
        /// if the text view turned it down.
        @discardableResult
        func insert(_ string: String) -> NSRange? {
            guard let textView else { return nil }
            let range = textView.selectedRange()
            var inserted: NSRange?
            isInserting = true
            if textView.shouldChangeText(in: range, replacementString: string) {
                textView.replaceCharacters(in: range, with: string)
                inserted = NSRange(location: range.location, length: (string as NSString).length)
                // Caret after the text before reporting, as typing would
                // (emoji replacement looks just before it).
                textView.setSelectedRange(NSRange(location: range.location + (string as NSString).length, length: 0))
                textView.didChangeText()
            }
            isInserting = false
            textView.scrollRangeToVisible(textView.selectedRange())
            return inserted
        }

        func textDidChange(_ notification: Notification) {
            guard let textView else { return }
            textView.needsDisplay = true
            repairCompletedNicks()
            if !isApplyingCompletion { completion = nil }
            updateHeight(deferred: false)
            guard !isProgrammaticChange else { return }
            let value = textView.string
            if isWritingToolsActive {
                // Keep the binding (and the draft) current, but it's not
                // typing: no indicator, no emoji replacement. Reported once
                // when Writing Tools is done.
                if parent.text != value { parent.text = value }
                return
            }
            if !isApplyingCompletion, !textView.hasMarkedText() {
                replaceEmojiShortcodeBeforeCaret()
            }
            let current = textView.string
            if parent.text != current { parent.text = current }
            parent.actions.userEdited(current)
        }

        func textViewDidChangeSelection(_ notification: Notification) {
            if !isApplyingCompletion { completion = nil }
        }

        /// Return and Tab: held back once while Writing Tools works.
        private static let heldOnce: Set<Selector> = [
            #selector(NSResponder.insertNewline(_:)), #selector(NSResponder.insertTab(_:)), #selector(NSResponder.insertBacktab(_:)),
        ]

        func textView(_ textView: NSTextView, doCommandBy selector: Selector) -> Bool {
            // A key from you: a session that ended unannounced ends now.
            endFinishedWritingToolsSession()
            if isWritingToolsActive, heldKeyForWritingTools, Self.heldOnce.contains(selector) {
                endWritingToolsSession(because: "a second key")
            }
            if isWritingToolsActive {
                switch selector {
                // Return doesn't send, Tab doesn't complete and ↑/↓ only
                // move the caret: nothing replaces text Writing Tools is
                // working on. The beep says the key was heard; the next
                // one goes through.
                case _ where Self.heldOnce.contains(selector):
                    Self.log.notice("Held a key back")
                    heldKeyForWritingTools = true
                    Beep.play()
                    return true
                case #selector(NSResponder.cancelOperation(_:)):
                    return true
                default:
                    return false
                }
            }
            switch selector {
            case #selector(NSResponder.insertNewline(_:)):
                // An input method that wants Return to confirm a word
                // keeps it; one that passes it on (Korean, an accent) has
                // let go of what it composed first. What's still marked is
                // taken as typed, as they would, and Return does the rest.
                commitComposition()
                let flags = NSApp.currentEvent?.modifierFlags ?? []
                if flags.contains(.shift) || flags.contains(.option) {
                    textView.insertNewlineIgnoringFieldEditor(nil)
                } else {
                    parent.actions.submit()
                }
                return true
            case #selector(NSResponder.insertTab(_:)):
                return complete(forward: true)
            case #selector(NSResponder.insertBacktab(_:)):
                return complete(forward: false)
            case #selector(NSResponder.moveUp(_:)):
                return isCaretOnFirstLine() && parent.actions.historyPrevious()
            case #selector(NSResponder.moveDown(_:)):
                return isCaretOnLastLine() && parent.actions.historyNext()
            case #selector(NSResponder.deleteBackward(_:)):
                let selection = textView.selectedRange()
                return selection.location == 0 && selection.length == 0 && parent.actions.deleteBackwardAtStart()
            case #selector(NSResponder.cancelOperation(_:)):
                // A pending paste or a reply first, as before; then a Tab
                // completion being cycled through, which ends, leaving the
                // word. With nothing to cancel: back to the newest message,
                // like Jump to Present.
                if parent.actions.escape() {
                    // Cancelled.
                } else if completion != nil {
                    completion = nil
                } else {
                    _ = parent.actions.scrollMessages(.present)
                }
                // Never fall through to NSTextView's completion popup.
                return true
            // The message list, not the text, which is a few lines at most
            // (⌘↑ and ⌘↓ still move the caret to its start and end).
            // fn-↑ and fn-↓ are Page Up and Page Down.
            case #selector(NSResponder.scrollPageUp(_:)):
                return parent.actions.scrollMessages(.pageUp)
            case #selector(NSResponder.scrollPageDown(_:)):
                return parent.actions.scrollMessages(.pageDown)
            case #selector(NSResponder.scrollToBeginningOfDocument(_:)):
                return parent.actions.scrollMessages(.top)
            case #selector(NSResponder.scrollToEndOfDocument(_:)):
                return parent.actions.scrollMessages(.present)
            default:
                return false
            }
        }

        // MARK: Height

        func updateHeight(deferred: Bool) {
            guard let textView, let layoutManager = textView.layoutManager, let container = textView.textContainer else { return }
            layoutManager.ensureLayout(for: container)
            let font = textView.font ?? parent.appearance.font
            let lineHeight = layoutManager.defaultLineHeight(for: font)
            let used = max(layoutManager.usedRect(for: container).height, lineHeight)
            let insets = textView.textContainerInset.height * 2
            let maxHeight = lineHeight * CGFloat(max(1, parent.maxLines)) + insets
            let target = min(used + insets, maxHeight).rounded(.up)
            scrollView?.hasVerticalScroller = used + insets > maxHeight + 0.5
            guard abs(target - parent.height) > 0.5 else { return }
            let binding = parent.$height
            if deferred {
                Task { @MainActor in
                    binding.wrappedValue = target
                    textView.scrollRangeToVisible(textView.selectedRange())
                }
            } else {
                binding.wrappedValue = target
                textView.scrollRangeToVisible(textView.selectedRange())
            }
        }

        // MARK: Lines

        private func lineRect(at location: Int) -> NSRect? {
            guard let textView, let layoutManager = textView.layoutManager else { return nil }
            let length = (textView.string as NSString).length
            if length == 0 { return .zero }
            if location >= length {
                if layoutManager.extraLineFragmentTextContainer != nil {
                    return layoutManager.extraLineFragmentRect
                }
                let glyph = layoutManager.glyphIndexForCharacter(at: length - 1)
                return layoutManager.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil)
            }
            let glyph = layoutManager.glyphIndexForCharacter(at: location)
            return layoutManager.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil)
        }

        private func isCaretOnFirstLine() -> Bool {
            guard let textView else { return false }
            let selection = textView.selectedRange()
            guard selection.length == 0, let caret = lineRect(at: selection.location), let first = lineRect(at: 0) else {
                return false
            }
            return caret.minY <= first.minY + 0.5
        }

        private func isCaretOnLastLine() -> Bool {
            guard let textView else { return false }
            let selection = textView.selectedRange()
            let length = (textView.string as NSString).length
            guard selection.length == 0, let caret = lineRect(at: selection.location), let last = lineRect(at: length) else {
                return false
            }
            return caret.minY >= last.minY - 0.5
        }

        // MARK: Completion

        private func complete(forward: Bool) -> Bool {
            guard let textView else { return true }
            // An input method that wants Tab (to go through its choices)
            // keeps it; one that passes it on is done with what it
            // composed, as with Return. Ignoring Tab here left the box
            // dead to it, without a beep, for as long as it held marked
            // text (#296).
            commitComposition()
            // Nothing typed: Tab moves focus like it does elsewhere.
            if textView.string.isEmpty {
                if forward {
                    textView.window?.selectNextKeyView(nil)
                } else {
                    textView.window?.selectPreviousKeyView(nil)
                }
                return true
            }
            let text = textView.string as NSString
            let selection = textView.selectedRange()

            // Repeated Tab: cycle through the same candidates.
            if var state = completion, selection.length == 0, NSMaxRange(state.range) == selection.location,
               NSMaxRange(state.range) <= text.length,
               text.substring(with: state.range) == state.candidates[state.index] {
                let count = state.candidates.count
                state.index = (state.index + (forward ? 1 : count - 1)) % count
                state.range = replace(state.range, with: state.candidates[state.index])
                styleCompletion(state)
                completion = state
                announce(state)
                return true
            }

            guard selection.length == 0,
                  let target = ComposerEditing.completionWord(endingAt: selection.location, in: text)
            else { return true }
            let candidates = parent.actions.completions(target.word, target.atLineStart)
            guard !candidates.isEmpty else {
                Beep.play()
                StatusAnnouncement.post("No completions", priority: .immediate)
                return true
            }
            let index = forward ? 0 : candidates.count - 1
            let range = replace(target.range, with: candidates[index])
            let state = CompletionState(range: range, candidates: candidates, index: index, isNick: parent.actions.completesNicks(target.word))
            styleCompletion(state)
            completion = state
            announce(state)
            return true
        }

        /// A nick Tab put in shows bold, in its color; its separator, and
        /// what's typed after it, are plain (`CompletedNickStyle`).
        private func styleCompletion(_ state: CompletionState) {
            guard state.isNick else { return }
            let nick = CompletedNickStyle.nickRange(of: state.candidates[state.index], at: state.range.location)
            styleInsertedNick(nick, in: state.range)
        }

        /// A nick Vela put in at `inserted`, with Tab or Mention, shows
        /// bold, in its color; the rest of what it put in, and what's typed
        /// after it, are plain (`CompletedNickStyle.style`).
        private func styleInsertedNick(_ nick: (range: NSRange, nick: String)?, in inserted: NSRange) {
            guard let textView, let storage = textView.textStorage, let fonts = nickFonts else { return }
            storage.beginEditing()
            CompletedNickStyle.style(storage, inserted: inserted, nick: nick, color: parent.actions.nickColor, fonts: fonts)
            storage.endEditing()
            textView.typingAttributes = [.font: fonts.regular, .foregroundColor: fonts.color]
        }

        /// Text Vela puts in whole (a history entry, a draft) is plain, as
        /// it's sent.
        private func clearCompletedNicks() {
            guard let textView, let storage = textView.textStorage, storage.length > 0, let fonts = nickFonts else { return }
            nickEdit = nil
            storage.beginEditing()
            CompletedNickStyle.clearAll(storage, fonts: fonts)
            storage.endEditing()
        }

        /// Says what Tab put in, and where it is among the choices: the
        /// text changes under the caret without a word from VoiceOver.
        private func announce(_ state: CompletionState) {
            StatusAnnouncement.post(
                ComposerSuggestions.completionAnnouncement(state.candidates[state.index], index: state.index, count: state.candidates.count),
                priority: .immediate
            )
        }

        /// Replaces `range` as an undoable user edit and puts the caret after it.
        @discardableResult
        private func replace(_ range: NSRange, with string: String) -> NSRange {
            guard let textView else { return range }
            isApplyingCompletion = true
            defer { isApplyingCompletion = false }
            if textView.shouldChangeText(in: range, replacementString: string) {
                textView.replaceCharacters(in: range, with: string)
                textView.didChangeText()
            }
            let inserted = NSRange(location: range.location, length: (string as NSString).length)
            textView.setSelectedRange(NSRange(location: NSMaxRange(inserted), length: 0))
            return inserted
        }

        /// Turns a just-typed `:shortcode:` into its emoji.
        private func replaceEmojiShortcodeBeforeCaret() {
            guard let textView, textView.selectedRange().length == 0,
                  let match = ComposerEditing.emojiShortcode(endingAt: textView.selectedRange().location, in: textView.string as NSString)
            else { return }
            replace(match.range, with: match.emoji)
        }
    }
}

/// Groups a Writing Tools session's edits into one undo step. The group
/// opens lazily, at the session's first change, so a session that changes
/// nothing leaves no empty step behind, and closes when the session ends.
///
/// The session is tracked from will-begin to did-end here, not read from
/// `NSTextView.isWritingToolsActive`, which can still be true after did-end:
/// a change arriving then must not open a group nothing would close.
struct WritingToolsUndoGroup {
    /// Between Writing Tools' will-begin and did-end.
    private(set) var isSessionActive = false
    /// The undo manager holding the open group, if any (kept, since the
    /// view may have left its window by the time it closes).
    private weak var undoManager: UndoManager?

    /// Whether a group is open.
    var isOpen: Bool { undoManager != nil }

    mutating func sessionWillBegin() {
        // A session that never reported its end doesn't leave its group open.
        close()
        isSessionActive = true
    }

    /// Text is about to change.
    mutating func textWillChange(_ undoManager: UndoManager?) {
        guard isSessionActive, self.undoManager == nil, let undoManager else { return }
        undoManager.beginUndoGrouping()
        self.undoManager = undoManager
    }

    mutating func sessionDidEnd() {
        isSessionActive = false
        close()
    }

    /// Closes the open group, if any (also when the composer goes away).
    mutating func close() {
        guard let undoManager else { return }
        self.undoManager = nil
        if undoManager.groupingLevel > 0 {
            undoManager.endUndoGrouping()
        }
    }
}

/// The text view behind the composer: draws its placeholder, reports focus,
/// width changes and pastes, and can take focus as soon as it's in a window.
/// Reports the Edit menu's spelling and substitution switches so they're
/// saved, and filters text checking so IRC syntax isn't corrected.
final class ComposerNSTextView: NSTextView {
    var placeholder: NSAttributedString? {
        didSet { needsDisplay = true }
    }
    var onPaste: ((String) -> Bool)?
    var onFocusChange: ((Bool) -> Void)?
    var onWidthChange: (() -> Void)?
    var onAttachedToWindow: (() -> Void)?
    /// Hands a key or a paste that's another tile's to that tile's view
    /// (`TypingGate`); true if it did (or dropped it).
    var passesTypingOn: (((PlatformView) -> Void) -> Bool)?
    /// The tile this is the message box of (`TileKeyTargets`).
    var keyboardTile: TileID? {
        didSet {
            guard keyboardTile != oldValue, window != nil else { return }
            TileKeyTargets.update(self, tile: oldValue, inWindow: false)
            TileKeyTargets.update(self, tile: keyboardTile, inWindow: true)
        }
    }
    /// A spelling or substitution switch was flipped; reports its new state.
    var onTextCheckingToggle: ((TextCheckingToggle, Bool) -> Void)?
    /// Text is about to be checked.
    var onWillCheckText: (() -> Void)?
    /// Removes results that must not be applied.
    var textCheckingFilter: (([NSTextCheckingResult]) -> [NSTextCheckingResult])?
    /// Text is about to change.
    var onWillChangeText: (() -> Void)?
    /// A key is about to go in.
    var onWillType: ((NSEvent) -> Void)?
    var wantsFocusOnAttach = true

    // MARK: Text checking

    override func toggleContinuousSpellChecking(_ sender: Any?) {
        super.toggleContinuousSpellChecking(sender)
        onTextCheckingToggle?(.spelling, isContinuousSpellCheckingEnabled)
    }

    override func toggleGrammarChecking(_ sender: Any?) {
        super.toggleGrammarChecking(sender)
        onTextCheckingToggle?(.grammar, isGrammarCheckingEnabled)
    }

    override func toggleAutomaticSpellingCorrection(_ sender: Any?) {
        super.toggleAutomaticSpellingCorrection(sender)
        onTextCheckingToggle?(.autocorrect, isAutomaticSpellingCorrectionEnabled)
    }

    override func toggleAutomaticTextReplacement(_ sender: Any?) {
        super.toggleAutomaticTextReplacement(sender)
        onTextCheckingToggle?(.textReplacements, isAutomaticTextReplacementEnabled)
    }

    override func toggleAutomaticQuoteSubstitution(_ sender: Any?) {
        super.toggleAutomaticQuoteSubstitution(sender)
        onTextCheckingToggle?(.smartQuotes, isAutomaticQuoteSubstitutionEnabled)
    }

    override func toggleAutomaticDashSubstitution(_ sender: Any?) {
        super.toggleAutomaticDashSubstitution(sender)
        onTextCheckingToggle?(.smartDashes, isAutomaticDashSubstitutionEnabled)
    }

    override func checkText(in range: NSRange, types checkingTypes: NSTextCheckingTypes, options: [NSSpellChecker.OptionKey: Any] = [:]) {
        onWillCheckText?()
        super.checkText(in: range, types: checkingTypes, options: options)
    }

    override func handleTextCheckingResults(
        _ results: [NSTextCheckingResult],
        forRange range: NSRange,
        types checkingTypes: NSTextCheckingTypes,
        options: [NSSpellChecker.OptionKey: Any] = [:],
        orthography: NSOrthography,
        wordCount: Int
    ) {
        let kept = textCheckingFilter?(results) ?? results
        super.handleTextCheckingResults(
            kept, forRange: range, types: checkingTypes, options: options, orthography: orthography, wordCount: wordCount
        )
    }

    // Both, in case one doesn't go through the other. Reporting twice is harmless.
    override func shouldChangeText(inRanges affectedRanges: [NSValue], replacementStrings: [String]?) -> Bool {
        onWillChangeText?()
        return super.shouldChangeText(inRanges: affectedRanges, replacementStrings: replacementStrings)
    }

    override func shouldChangeText(in affectedCharRange: NSRange, replacementString: String?) -> Bool {
        onWillChangeText?()
        return super.shouldChangeText(in: affectedCharRange, replacementString: replacementString)
    }

    override func becomeFirstResponder() -> Bool {
        let accepted = super.becomeFirstResponder()
        if accepted { onFocusChange?(true) }
        return accepted
    }

    override func resignFirstResponder() -> Bool {
        let accepted = super.resignFirstResponder()
        if accepted { onFocusChange?(false) }
        return accepted
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        TileKeyTargets.update(self, tile: keyboardTile, inWindow: window != nil)
        guard window != nil, wantsFocusOnAttach else { return }
        wantsFocusOnAttach = false
        // Let the window settle (the previous buffer's composer is going away).
        DispatchQueue.main.async { [weak self] in
            self?.onAttachedToWindow?()
        }
    }

    override func setFrameSize(_ newSize: NSSize) {
        let widthChanged = abs(newSize.width - frame.width) > 0.5
        super.setFrameSize(newSize)
        if widthChanged { onWidthChange?() }
    }

    override func keyDown(with event: NSEvent) {
        // Another tile is the active one now: the key is its box's.
        if passesTypingOn?({ $0.window?.sendEvent(event) }) == true { return }
        onWillType?(event)
        super.keyDown(with: event)
    }

    override func paste(_ sender: Any?) {
        if passesTypingOn?({ _ in NSApp.sendAction(#selector(NSText.paste(_:)), to: nil, from: sender) }) == true { return }
        if let text = NSPasteboard.general.string(forType: .string), onPaste?(text) == true { return }
        pasteAsPlainText(sender)
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard string.isEmpty, !hasMarkedText(), let placeholder else { return }
        let origin = textContainerOrigin
        let padding = textContainer?.lineFragmentPadding ?? 0
        let rect = NSRect(
            x: origin.x + padding,
            y: origin.y,
            width: max(0, bounds.width - origin.x * 2 - padding * 2),
            height: max(0, bounds.height - origin.y)
        )
        placeholder.draw(with: rect, options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine])
    }
}
#else
/// The message box's editor on iPhone and iPad: a `UITextView` that grows
/// from one line to `maxLines` and then scrolls. Return sends; with a
/// keyboard, ⇧Return or ⌥Return adds a line, Tab completes, ↑/↓ walk
/// history, Escape dismisses, and Page Up/Down, Home and End scroll the
/// messages, as on the Mac. `:shortcode:`s become emoji.
///
/// Autocorrect, smart punctuation and spelling stay out of IRC syntax
/// (`ProtectedTextRanges`: commands, nicks, channels, links, code), though
/// iOS has no way to switch them off for part of the text:
/// - While the caret is in or right after protected text, the view turns
///   them off and reloads the keyboard, so it offers nothing there.
/// - A correction the keyboard makes to protected text anyway is refused,
///   and one that the next keystroke makes protected (the `:` of `teh:`)
///   is undone, putting back what was typed.
/// - Smart quotes and dashes typed into protected text go in straight.
///
/// A focus request (a new conversation, coming back to Vela) brings the
/// keyboard up only with a hardware keyboard: on a touch screen, the
/// on-screen one would cover the conversation each time. Text put in for
/// you (a mention) and a request to write (Reply, `typingRequest`) always
/// do.
struct ComposerTextView: UIViewRepresentable {
    @Binding var text: String
    @Binding var height: CGFloat
    @Binding var isFocused: Bool
    var appearance: ComposerAppearance
    /// Incremented to put the keyboard focus here.
    var focusRequest: Int
    /// Incremented, with `focusRequest`, when you asked to write
    /// (`UIState.focusInput(forTyping:)`): the on-screen keyboard comes up.
    var typingRequest = 0
    var yieldsFocus: () -> Bool = { false }
    /// A sheet or a question is over the conversation, such as Settings
    /// (`UIState.coversConversation`): the keys aren't this message box's
    /// until it goes (#163). UIKit leaves a text view behind a sheet the
    /// first responder: letters didn't go in, but the keys it answers
    /// itself did, so Tab completed a nick there, and ↑, Esc and ⌘Z went
    /// to it too.
    var isCovered = false
    /// With several tiles: whether what's typed may go in (`TypingGate`).
    /// Nil outside the window's tiles.
    var typingGate: TypingGate?
    var insertion: ComposerInsertion?
    /// A suggestion picked from the bar over the message box
    /// (`ComposerSuggestions`), which completes the word before the caret.
    var suggestionPick: ComposerSuggestionPick?
    var maxLines = 8
    var actions: ComposerActions
    /// Filled in with what the owner can have this text view do at once.
    var control: ComposerControl?

    static let verticalInset: CGFloat = 7

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeUIView(context: Context) -> ComposerUITextView {
        let coordinator = context.coordinator
        // The designated initializer, which is TextKit 2 since iOS 16.
        // (`init(usingTextLayoutManager:)` skips Swift's initialization:
        // the subclass's stored properties would be left unset.)
        let textView = ComposerUITextView(frame: .zero, textContainer: nil)
        coordinator.textView = textView
        textView.coordinator = coordinator
        textView.delegate = coordinator
        textView.textStorage.delegate = coordinator
        textView.backgroundColor = .clear
        textView.isScrollEnabled = false
        textView.textContainerInset = UIEdgeInsets(top: Self.verticalInset, left: 0, bottom: Self.verticalInset, right: 0)
        textView.textContainer.lineFragmentPadding = 0
        textView.returnKeyType = .send
        textView.keyboardDismissMode = .interactive
        textView.accessibilityIdentifier = "composer"
        textView.keyboardTile = typingGate?.tile
        textView.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        textView.setContentHuggingPriority(.defaultLow, for: .horizontal)
        coordinator.lastFocusRequest = focusRequest
        coordinator.lastTypingRequest = typingRequest
        coordinator.apply(appearance)
        coordinator.setInitialText(text)
        control?.commitComposition = { [weak coordinator] in coordinator?.commitComposition() }
        return textView
    }

    func updateUIView(_ textView: ComposerUITextView, context: Context) {
        let coordinator = context.coordinator
        coordinator.parent = self
        textView.keyboardTile = typingGate?.tile
        if coordinator.appliedAppearance != appearance {
            coordinator.apply(appearance)
            coordinator.updateHeight(deferred: true)
        }
        if textView.text != text, textView.markedTextRange == nil {
            coordinator.replaceAll(with: text)
        }
        if let insertion, insertion.id != coordinator.lastInsertionID {
            coordinator.lastInsertionID = insertion.id
            // On the next turn, as on the Mac: the edit reports the new text
            // through the binding, which a write during this update loses.
            DispatchQueue.main.async { [weak coordinator] in coordinator?.insert(insertion) }
        }
        if let suggestionPick, suggestionPick.id != coordinator.lastSuggestionPickID {
            coordinator.lastSuggestionPickID = suggestionPick.id
            // On the next turn, as an insertion is.
            DispatchQueue.main.async { [weak coordinator] in coordinator?.applySuggestion(suggestionPick.candidate) }
        }
        // The keyboard moves on the next turn too, never during this
        // update: taking it here had the window's hosting view read its
        // responder while SwiftUI was still updating it, and with a panel
        // putting its keyboard area away at the same time, at the
        // accessibility text sizes, that loop never ended and Vela froze.
        // Whether to answer is decided now, from the request as it is.
        textView.isCovered = isCovered
        if isCovered != coordinator.wasCovered {
            coordinator.wasCovered = isCovered
            if isCovered {
                // Owed from now: the sheet may take them before the next
                // turn (`takesKeysFromBehind()`).
                if textView.isFirstResponder { coordinator.owesKeys = true }
                DispatchQueue.main.async { [weak coordinator] in coordinator?.giveUpKeysToCover() }
            } else if coordinator.owesKeys {
                coordinator.owesKeys = false
                DispatchQueue.main.async { [weak coordinator] in coordinator?.focus() }
            }
        }
        if typingRequest != coordinator.lastTypingRequest {
            coordinator.lastTypingRequest = typingRequest
            coordinator.lastFocusRequest = focusRequest
            if typingGate?.answersFocusRequest() ?? true {
                DispatchQueue.main.async { [weak coordinator] in coordinator?.focus() }
            }
        } else if focusRequest != coordinator.lastFocusRequest {
            coordinator.lastFocusRequest = focusRequest
            if coordinator.answersFocusRequest() {
                DispatchQueue.main.async { [weak coordinator] in coordinator?.focus() }
            }
        }
    }

    // MARK: Coordinator

    final class Coordinator: NSObject, UITextViewDelegate, @preconcurrency NSTextStorageDelegate {
        var parent: ComposerTextView
        weak var textView: ComposerUITextView?
        var appliedAppearance: ComposerAppearance?
        var lastFocusRequest = 0
        var lastTypingRequest = 0
        /// `isCovered`, as last seen.
        var wasCovered = false
        /// A sheet came over the conversation while this had the keys, or a
        /// request for them came while one was there: they're this message
        /// box's again as it goes.
        var owesKeys = false
        var lastSuggestionPickID: UUID?
        /// What the suggestion bar was last told.
        private var reportedSuggestions: ComposerSuggestions?
        var lastInsertionID: UUID?
        /// `TypingGate.stamp()` as the box took the keyboard.
        private var typingStamp: Int?

        private var reportedFocus = false
        private var isProgrammaticChange = false
        private var isApplyingCompletion = false
        private var completion: CompletionState?
        /// The box's font and color, and the bold completed nicks take
        /// (`CompletedNickStyle`).
        private var nickFonts: CompletedNickStyle.Fonts?
        /// What changed in the text since completed nicks were last
        /// looked at.
        private var nickEdit: NSRange?
        private var lastNicks: [String]?
        private var nickSet = NickSet([String]())

        /// The user's text checking (Settings → Messages → Typing).
        private var checking = TextCheckingOptions.off
        /// Checking is off for now: the caret is in or after protected text.
        private var isInProtectedText = false
        /// The last correction the keyboard was allowed: where it is now and
        /// what was typed, until the next keystroke.
        private var pendingCorrection: (corrected: NSRange, original: String)?
        private var isUndoingCorrection = false

        private struct CompletionState {
            var range: NSRange
            var candidates: [String]
            var index: Int
            /// The candidates are nicks (`ComposerActions.completesNicks`).
            var isNick: Bool
        }

        init(parent: ComposerTextView) {
            self.parent = parent
        }

        func apply(_ appearance: ComposerAppearance) {
            appliedAppearance = appearance
            guard let textView else { return }
            textView.font = appearance.font
            textView.textColor = appearance.textColor
            textView.tintColor = appearance.caretColor
            textView.typingAttributes = [.font: appearance.font, .foregroundColor: appearance.textColor]
            // The font and color just went over all the text: completed
            // nicks take theirs again, in the new theme, size or settings.
            let fonts = CompletedNickStyle.Fonts(regular: appearance.font, color: appearance.textColor)
            nickFonts = fonts
            let storage = textView.textStorage
            if storage.length > 0 {
                storage.beginEditing()
                CompletedNickStyle.restyle(storage, fonts: fonts, color: parent.actions.nickColor)
                storage.endEditing()
            }
            textView.promptLabel.text = appearance.placeholder
            textView.promptLabel.font = appearance.font
            textView.promptLabel.textColor = appearance.placeholderColor
            textView.accessibilityLabel = appearance.accessibilityLabel
            checking = appearance.textChecking
            applyTextInputTraits()
        }

        /// The keyboard's switches: the user's settings, all off in
        /// protected text. `.default` follows iOS's own keyboard settings.
        private func applyTextInputTraits() {
            guard let textView else { return }
            let on = !isInProtectedText
            let autocorrection: UITextAutocorrectionType = on && checking.autocorrect ? .default : .no
            let spelling: UITextSpellCheckingType = on && checking.spelling ? .default : .no
            let quotes: UITextSmartQuotesType = on && checking.smartQuotes ? .default : .no
            let dashes: UITextSmartDashesType = on && checking.smartDashes ? .default : .no
            let writingTools: UIWritingToolsBehavior = checking.writingTools ? .default : .none
            var changed = false
            if textView.autocorrectionType != autocorrection { textView.autocorrectionType = autocorrection; changed = true }
            if textView.spellCheckingType != spelling { textView.spellCheckingType = spelling; changed = true }
            if textView.smartQuotesType != quotes { textView.smartQuotesType = quotes; changed = true }
            if textView.smartDashesType != dashes { textView.smartDashesType = dashes; changed = true }
            if textView.writingToolsBehavior != writingTools { textView.writingToolsBehavior = writingTools }
            // The keyboard reads the switches when it attaches; reloading
            // makes it read them again.
            if changed, textView.isFirstResponder { textView.reloadInputViews() }
        }

        // MARK: Protected text

        private func currentContext() -> ComposerTextContext {
            let context = parent.actions.textContext()
            if context.nicks != lastNicks {
                lastNicks = context.nicks
                nickSet = NickSet(context.nicks)
            }
            return context
        }

        func protectedRanges(for text: String) -> ProtectedTextRanges {
            let context = currentContext()
            return ProtectedTextRanges.compute(text: text, nicks: nickSet, channelTypes: context.channelTypes)
        }

        /// Protected in the whole text, or in the text cut at `end`: how the
        /// keyboard sees a word typed in front of other text.
        private func isProtected(_ range: NSRange, in text: String, cutAt end: Int) -> Bool {
            if protectedRanges(for: text).intersects(range) { return true }
            let ns = text as NSString
            return protectedRanges(for: ns.substring(to: min(end, ns.length))).intersects(range)
        }

        /// The caret is inside or right after protected text.
        private func caretInProtectedText() -> Bool {
            guard let textView else { return false }
            let selection = textView.selectedRange
            guard selection.length == 0 else { return false }
            let text = textView.text ?? ""
            let caret = selection.location
            let prefix = (text as NSString).substring(to: min(caret, (text as NSString).length))
            let spans = protectedRanges(for: text).spans + protectedRanges(for: prefix).spans
            return spans.contains { $0.range.length > 0 && $0.range.location < caret && caret <= NSMaxRange($0.range) }
        }

        func updateProtectedTextTraits() {
            let protected = caretInProtectedText()
            guard protected != isInProtectedText else { return }
            isInProtectedText = protected
            applyTextInputTraits()
        }

        /// The plain form of smart punctuation about to go into protected
        /// text; nil to insert it as it is.
        func straightened(_ inserted: String) -> String? {
            guard let plain = ComposerEditing.smartPunctuation[inserted], let textView else { return nil }
            let selection = textView.selectedRange
            let candidate = ((textView.text ?? "") as NSString).replacingCharacters(in: selection, with: plain)
            let insertedRange = NSRange(location: selection.location, length: (plain as NSString).length)
            return protectedRanges(for: candidate).intersects(insertedRange) ? plain : nil
        }

        /// The keyboard's own rewrite (autocorrect, a text replacement, a
        /// candidate) rather than a keystroke: it replaces characters that
        /// aren't the selection with different ones.
        private func isKeyboardRewrite(range: NSRange, replacement: String, in textView: UITextView) -> Bool {
            guard range.length > 0, !replacement.isEmpty, range != textView.selectedRange else { return false }
            return ((textView.text ?? "") as NSString).substring(with: range) != replacement
        }

        // MARK: Composing

        /// Takes what the keyboard is composing (a Japanese or Chinese word
        /// not yet confirmed) as typed, and reports the text, as on the
        /// Mac. The binding has it already, but the box keeps marked text
        /// when its text is set: the Send button sent the message and left
        /// it in the box, to go again (#168).
        func commitComposition() {
            guard let textView, textView.markedTextRange != nil else { return }
            textView.unmarkText()
            let value = textView.text ?? ""
            if parent.text != value { parent.text = value }
        }

        // MARK: Editing

        func textView(_ textView: UITextView, shouldChangeTextInRanges ranges: [NSValue], replacementText text: String) -> Bool {
            guard !isProgrammaticChange, !isApplyingCompletion, !isUndoingCorrection else { return true }
            // Another tile is the active one now: what's typed is its box's
            // (a Return or a deletion just moves the keyboard there).
            let passedOn = passesTypingOn { target in
                guard !text.isEmpty, text != "\n" else { return }
                (target as? UIKeyInput)?.insertText(text)
            }
            if passedOn { return false }
            let nsRanges = ranges.map(\.rangeValue)
            let range = nsRanges.dropFirst().reduce(nsRanges.first ?? NSRange(location: 0, length: 0)) { NSUnionRange($0, $1) }

            // Return sends, unless the keyboard's ⇧Return or ⌥Return asked
            // for a new line.
            if text == "\n" {
                if self.textView?.takeNewlineRequest() == true { return true }
                pendingCorrection = nil
                parent.actions.submit()
                return false
            }

            // The keystroke right after an allowed correction (the ":" of
            // "teh:") can make what was typed protected: refuse it, and put
            // back the original with the keystroke.
            if let pending = pendingCorrection {
                pendingCorrection = nil
                if range.length == 0, range.location == NSMaxRange(pending.corrected), !text.isEmpty,
                   undoCorrection(pending, then: text, in: textView) {
                    return false
                }
            }

            guard isKeyboardRewrite(range: range, replacement: text, in: textView) else { return true }
            let current = textView.text ?? ""
            guard isProtected(range, in: current, cutAt: NSMaxRange(range)) else {
                pendingCorrection = (NSRange(location: range.location, length: (text as NSString).length), (current as NSString).substring(with: range))
                return true
            }
            // The keyboard sends what ended the word (a space, ":", ",") as
            // a keystroke of its own after this, so refusing loses nothing.
            return false
        }

        /// Puts `pending`'s original back, followed by `keystroke`, if that
        /// makes the original protected. True when it did.
        private func undoCorrection(_ pending: (corrected: NSRange, original: String), then keystroke: String, in textView: UITextView) -> Bool {
            let current = (textView.text ?? "") as NSString
            guard NSMaxRange(pending.corrected) <= current.length else { return false }
            let originalRange = NSRange(location: pending.corrected.location, length: (pending.original as NSString).length)
            let restored = current.replacingCharacters(in: pending.corrected, with: pending.original + keystroke)
            guard isProtected(originalRange, in: restored, cutAt: NSMaxRange(originalRange) + (keystroke as NSString).length),
                  let start = textView.position(from: textView.beginningOfDocument, offset: pending.corrected.location),
                  let end = textView.position(from: start, offset: pending.corrected.length),
                  let correctedRange = textView.textRange(from: start, to: end)
            else { return false }
            isUndoingCorrection = true
            textView.replace(correctedRange, withText: pending.original + keystroke)
            isUndoingCorrection = false
            return true
        }

        func textViewDidChange(_ textView: UITextView) {
            guard let textView = self.textView else { return }
            repairCompletedNicks()
            if !isApplyingCompletion { completion = nil }
            textView.updatePlaceholder()
            updateHeight(deferred: false)
            refreshSuggestions()
            // Vela's own changes; `replace(_:with:)` reports its own.
            guard !isProgrammaticChange, !isApplyingCompletion else { return }
            if textView.markedTextRange == nil, replaceEmojiShortcodeBeforeCaret() { return }
            reportEdit()
        }

        /// Tells the owner what the text is now, after the user changed it.
        private func reportEdit() {
            guard let textView else { return }
            let current = textView.text ?? ""
            if parent.text != current { parent.text = current }
            parent.actions.userEdited(current)
            updateProtectedTextTraits()
        }

        func textViewDidChangeSelection(_ textView: UITextView) {
            if !isApplyingCompletion { completion = nil }
            // UIKit takes the typing attributes from the text before the
            // caret: what's typed next to a completed nick doesn't take
            // its look.
            if let fonts = nickFonts, let plain = CompletedNickStyle.plainTypingAttributes(textView.typingAttributes, fonts: fonts) {
                textView.typingAttributes = plain
            }
            updateProtectedTextTraits()
            refreshSuggestions()
        }

        // MARK: Completed nicks

        func textStorage(
            _ textStorage: NSTextStorage,
            didProcessEditing editedMask: NSTextStorage.EditActions,
            range editedRange: NSRange,
            changeInLength delta: Int
        ) {
            guard editedMask.contains(.editedCharacters) else { return }
            // Looked at once the edit is done (`repairCompletedNicks`),
            // not while the text storage is still processing it.
            nickEdit = nickEdit.map { NSUnionRange($0, editedRange) } ?? editedRange
        }

        /// A completed nick an edit made into something else goes back to
        /// plain (`CompletedNickStyle.brokenRanges`). Cheap: it looks only
        /// at the characters either side of the edit.
        private func repairCompletedNicks() {
            guard let textView, let edited = nickEdit, textView.markedTextRange == nil, !textView.isWritingToolsActive,
                  let fonts = nickFonts
            else { return }
            nickEdit = nil
            let storage = textView.textStorage
            let broken = CompletedNickStyle.brokenRanges(in: storage, editedRange: edited)
            guard !broken.isEmpty else { return }
            storage.beginEditing()
            for range in broken { CompletedNickStyle.clear(storage, range: range, fonts: fonts) }
            storage.endEditing()
        }

        /// A nick Tab or the suggestion bar put in shows bold, in its
        /// color; its separator, and what's typed after it, are plain.
        private func styleCompletion(_ candidate: String, in range: NSRange) {
            styleInsertedNick(CompletedNickStyle.nickRange(of: candidate, at: range.location), in: range)
        }

        /// A nick Vela put in at `inserted`, with Tab, the suggestion bar
        /// or Mention, shows bold, in its color; the rest of what it put
        /// in, and what's typed after it, are plain
        /// (`CompletedNickStyle.style`).
        private func styleInsertedNick(_ nick: (range: NSRange, nick: String)?, in inserted: NSRange) {
            guard let textView, let fonts = nickFonts else { return }
            let storage = textView.textStorage
            storage.beginEditing()
            CompletedNickStyle.style(storage, inserted: inserted, nick: nick, color: parent.actions.nickColor, fonts: fonts)
            storage.endEditing()
            textView.typingAttributes = [.font: fonts.regular, .foregroundColor: fonts.color]
        }

        /// Text Vela puts in whole (a history entry, a draft) is plain, as
        /// it's sent.
        private func clearCompletedNicks() {
            guard let textView, let fonts = nickFonts, textView.textStorage.length > 0 else { return }
            nickEdit = nil
            let storage = textView.textStorage
            storage.beginEditing()
            CompletedNickStyle.clearAll(storage, fonts: fonts)
            storage.endEditing()
        }

        // MARK: Suggestions

        /// Tells the bar over the message box what to offer for the word
        /// before the caret: Tab's candidates, when the word gets them as
        /// it's typed (`ComposerSuggestions.suggests`). Nothing while
        /// something's selected, a word is being composed (marked text) or
        /// the box isn't being typed in.
        func refreshSuggestions() {
            guard let textView else { return }
            var suggestions: ComposerSuggestions?
            let selection = textView.selectedRange
            if textView.isFirstResponder, textView.markedTextRange == nil, selection.length == 0,
               let target = ComposerEditing.completionWord(endingAt: selection.location, in: (textView.text ?? "") as NSString),
               ComposerSuggestions.suggests(target.word, atLineStart: target.atLineStart) {
                let candidates = parent.actions.completions(target.word, target.atLineStart)
                if !candidates.isEmpty {
                    suggestions = ComposerSuggestions(word: target.word, candidates: Array(candidates.prefix(ComposerSuggestions.maxShown)))
                }
            }
            guard suggestions != reportedSuggestions else { return }
            reportedSuggestions = suggestions
            let report = parent.actions.suggestionsChanged
            // Not during SwiftUI's update of this view.
            DispatchQueue.main.async { report(suggestions) }
        }

        /// A suggestion was picked: it replaces the word before the caret,
        /// as Tab would.
        func applySuggestion(_ candidate: String) {
            guard let textView, textView.markedTextRange == nil else { return }
            let selection = textView.selectedRange
            guard selection.length == 0,
                  let target = ComposerEditing.completionWord(endingAt: selection.location, in: (textView.text ?? "") as NSString)
            else { return }
            completion = nil
            let inserted = replace(target.range, with: candidate)
            if parent.actions.completesNicks(target.word) { styleCompletion(candidate, in: inserted) }
            refreshSuggestions()
        }

        /// Touch and hold in the message box: the emoji and GIF picker
        /// too, after Paste, so it's at hand with the smiley hidden
        /// (#297). With text selected, the menu is about that text.
        func textView(_ textView: UITextView, editMenuForTextIn range: NSRange, suggestedActions: [UIMenuElement]) -> UIMenu? {
            guard range.length == 0, let picker = parent.actions.picker else { return nil }
            let action = UIAction(title: picker.title, image: UIImage(systemName: "face.smiling")) { _ in picker.show() }
            var children = suggestedActions
            let edit = children.firstIndex { ($0 as? UIMenu)?.identifier == .standardEdit }
            children.insert(action, at: edit.map { $0 + 1 } ?? 0)
            return UIMenu(children: children)
        }

        func textView(_ textView: UITextView, writingToolsIgnoredRangesInEnclosingRange enclosingRange: NSRange) -> [NSValue] {
            protectedRanges(for: textView.text ?? "").ranges(in: enclosingRange).map { NSValue(range: $0) }
        }

        /// Completed nicks are looked at once Writing Tools is done with
        /// the text, as on the Mac.
        func textViewWritingToolsDidEnd(_ textView: UITextView) {
            repairCompletedNicks()
        }

        // MARK: Focus

        func textViewDidBeginEditing(_ textView: UITextView) {
            focusChanged(true)
            updateProtectedTextTraits()
            refreshSuggestions()
        }

        func textViewDidEndEditing(_ textView: UITextView) {
            focusChanged(false)
            refreshSuggestions()
        }

        private func focusChanged(_ focused: Bool) {
            guard reportedFocus != focused else { return }
            reportedFocus = focused
            // Where the window's tiles stood as it took the keyboard.
            typingStamp = focused ? parent.typingGate?.stamp() : nil
            // As on the Mac: its tile becomes the active one, unless
            // another did meanwhile (`TypingGate.tookKeyboard`).
            let binding = parent.$isFocused
            let gate = parent.typingGate
            let stamp = typingStamp
            Task { @MainActor [weak self] in
                binding.wrappedValue = focused
                if focused, self?.reportedFocus == true { gate?.tookKeyboard(at: stamp) }
            }
        }

        /// Before a key or a paste goes in: with several tiles, whether it's
        /// another tile's now (`TypingGate`). If so, that tile's box or
        /// field takes the keyboard and `deliver` hands it the key (or,
        /// with none there yet, the key is dropped with a beep), and this
        /// returns true.
        func passesTypingOn(_ deliver: (PlatformView) -> Void) -> Bool {
            guard !Self.isPassingOn, let gate = parent.typingGate, let tile = gate.redirect(since: typingStamp) else { return false }
            Self.isPassingOn = true
            defer { Self.isPassingOn = false }
            if let target = gate.takeKeyboard(for: tile, in: textView?.window) {
                deliver(target)
            } else {
                Beep.play()
            }
            return true
        }

        /// A key on its way to another tile's view.
        private static var isPassingOn = false

        /// Whether a focus request is honored: with a hardware keyboard
        /// attached (iPad with a keyboard works like the Mac), or when the
        /// keys are in another tile's message box, which they leave for this
        /// one (⌘], ⌘1–⌘6); otherwise it would bring up the on-screen
        /// keyboard unasked.
        func answersFocusRequest() -> Bool {
            (GCKeyboard.coalesced != nil || textView?.anotherInWindowHasKeys == true) && !parent.yieldsFocus()
        }

        func focus() {
            guard let textView else { return }
            if textView.isCovered {
                owesKeys = true
            } else if textView.window == nil {
                textView.wantsFocusOnAttach = true
            } else {
                textView.becomeFirstResponder()
            }
        }

        /// A sheet came over the conversation: it has the keys, until it
        /// goes (`isCovered`).
        func giveUpKeysToCover() {
            guard let textView, textView.isCovered, textView.isFirstResponder else { return }
            owesKeys = true
            textView.resignFirstResponder()
        }

        /// The message box before this one, in its tile, had seen requests
        /// up to `focus` and `typing`: one made since, as the conversation
        /// changed, is answered here, as `updateUIView` answers one.
        func answerRequests(after focus: Int, typing: Int) {
            let answers = if lastTypingRequest != typing {
                parent.typingGate?.answersFocusRequest() ?? true
            } else {
                lastFocusRequest != focus && answersFocusRequest()
            }
            if answers { DispatchQueue.main.async { [weak self] in self?.focus() } }
        }

        // MARK: Text

        /// The text the view starts with (a restored draft): not undoable,
        /// never autocorrected.
        func setInitialText(_ initial: String) {
            guard let textView else { return }
            isProgrammaticChange = true
            textView.text = initial
            isProgrammaticChange = false
            nickEdit = nil
            textView.updatePlaceholder()
        }

        /// Replaces the whole text (send, history recall, a draft) without
        /// reporting it as a user edit. Undoable.
        func replaceAll(with newText: String) {
            guard let textView, let full = textView.textRange(from: textView.beginningOfDocument, to: textView.endOfDocument) else { return }
            isProgrammaticChange = true
            textView.replace(full, withText: newText)
            isProgrammaticChange = false
            clearCompletedNicks()
            textView.selectedRange = NSRange(location: (newText as NSString).length, length: 0)
            completion = nil
            pendingCorrection = nil
            textView.updatePlaceholder()
            updateHeight(deferred: true)
            updateProtectedTextTraits()
        }

        /// Text from outside (a mention, an edited paste) at the selection,
        /// as a user edit that autocorrect leaves alone; then the keyboard.
        func insert(_ insertion: ComposerInsertion) {
            guard let textView else { return }
            if insertion.isMention {
                let text = (textView.text ?? "") as NSString
                let caret = min(textView.selectedRange.location, text.length)
                let mention = ComposerInsertion.mention(insertion.text, before: text.substring(to: caret))
                let inserted = replace(textView.selectedRange, with: mention.text)
                // The nick looks as a completed one does (#184).
                let nickRange = NSRange(location: inserted.location + mention.nickRange.location, length: mention.nickRange.length)
                styleInsertedNick((nickRange, insertion.text), in: inserted)
            } else {
                replace(textView.selectedRange, with: insertion.text)
            }
            focus()
            // Mention, from a menu (on iPhone, in the members panel that
            // goes for it): VoiceOver goes where the keyboard went.
            if insertion.isMention {
                UIAccessibility.post(notification: .layoutChanged, argument: textView)
            }
        }

        /// Replaces `range` as an undoable user edit and puts the caret
        /// after it.
        @discardableResult
        private func replace(_ range: NSRange, with string: String) -> NSRange {
            guard let textView,
                  let start = textView.position(from: textView.beginningOfDocument, offset: range.location),
                  let end = textView.position(from: start, offset: range.length),
                  let textRange = textView.textRange(from: start, to: end)
            else { return range }
            isApplyingCompletion = true
            textView.replace(textRange, withText: string)
            isApplyingCompletion = false
            let inserted = NSRange(location: range.location, length: (string as NSString).length)
            // Caret after the text before reporting, as typing would.
            textView.selectedRange = NSRange(location: NSMaxRange(inserted), length: 0)
            reportEdit()
            return inserted
        }

        /// Turns a just-typed `:shortcode:` into its emoji. True if it did.
        private func replaceEmojiShortcodeBeforeCaret() -> Bool {
            guard let textView, textView.selectedRange.length == 0,
                  let match = ComposerEditing.emojiShortcode(endingAt: textView.selectedRange.location, in: (textView.text ?? "") as NSString)
            else { return false }
            replace(match.range, with: match.emoji)
            return true
        }

        // MARK: Keys

        /// Tab with a keyboard: completes the word before the caret, and
        /// again cycles through the candidates. False to let Tab move the
        /// focus (nothing typed).
        func complete(forward: Bool) -> Bool {
            guard let textView, textView.markedTextRange == nil else { return true }
            let text = (textView.text ?? "") as NSString
            guard text.length > 0 else { return false }
            let selection = textView.selectedRange
            if var state = completion, selection.length == 0, NSMaxRange(state.range) == selection.location,
               NSMaxRange(state.range) <= text.length,
               text.substring(with: state.range) == state.candidates[state.index] {
                let count = state.candidates.count
                state.index = (state.index + (forward ? 1 : count - 1)) % count
                state.range = replace(state.range, with: state.candidates[state.index])
                if state.isNick { styleCompletion(state.candidates[state.index], in: state.range) }
                completion = state
                announce(state)
                return true
            }
            guard selection.length == 0,
                  let target = ComposerEditing.completionWord(endingAt: selection.location, in: text)
            else { return true }
            let candidates = parent.actions.completions(target.word, target.atLineStart)
            guard !candidates.isEmpty else {
                Beep.play()
                StatusAnnouncement.post("No completions", priority: .immediate)
                return true
            }
            let index = forward ? 0 : candidates.count - 1
            let range = replace(target.range, with: candidates[index])
            let state = CompletionState(range: range, candidates: candidates, index: index, isNick: parent.actions.completesNicks(target.word))
            if state.isNick { styleCompletion(candidates[index], in: range) }
            completion = state
            announce(state)
            return true
        }

        /// Says what Tab put in, and where it is among the choices: the
        /// text changes under the caret without a word from VoiceOver.
        private func announce(_ state: CompletionState) {
            StatusAnnouncement.post(
                ComposerSuggestions.completionAnnouncement(state.candidates[state.index], index: state.index, count: state.candidates.count),
                priority: .immediate
            )
        }

        /// Escape with a keyboard: a pending paste or a reply first; then a
        /// completion being cycled through; then back to the newest message.
        func escape() {
            if parent.actions.escape() {
                return
            }
            if completion != nil {
                completion = nil
            } else {
                _ = parent.actions.scrollMessages(.present)
            }
        }

        func caretIsOnFirstLine() -> Bool {
            guard let textView, let selection = textView.selectedTextRange, selection.isEmpty else { return false }
            return textView.caretRect(for: selection.start).minY <= textView.caretRect(for: textView.beginningOfDocument).minY + 0.5
        }

        func caretIsOnLastLine() -> Bool {
            guard let textView, let selection = textView.selectedTextRange, selection.isEmpty else { return false }
            return textView.caretRect(for: selection.start).minY >= textView.caretRect(for: textView.endOfDocument).minY - 0.5
        }

        // MARK: Height

        func updateHeight(deferred: Bool) {
            guard let textView, textView.bounds.width > 0 else { return }
            let font = textView.font ?? parent.appearance.font
            let insets = textView.textContainerInset.top + textView.textContainerInset.bottom
            let single = (font.lineHeight + insets).rounded(.up)
            let fitting = textView.sizeThatFits(CGSize(width: textView.bounds.width, height: .greatestFiniteMagnitude)).height
            let maxHeight = (font.lineHeight * CGFloat(max(1, parent.maxLines)) + insets).rounded(.up)
            let target = min(max(fitting, single), maxHeight).rounded(.up)
            let scrolls = fitting > maxHeight + 0.5
            if textView.isScrollEnabled != scrolls { textView.isScrollEnabled = scrolls }
            guard abs(target - parent.height) > 0.5 else { return }
            let binding = parent.$height
            if deferred {
                Task { @MainActor in binding.wrappedValue = target }
            } else {
                binding.wrappedValue = target
            }
        }
    }
}

/// The message box's `UITextView`: the keyboard's keys, paste, the
/// placeholder, and smart punctuation kept out of protected text.
final class ComposerUITextView: UITextView {
    weak var coordinator: ComposerTextView.Coordinator?
    /// "Message #vela" while the text is empty. (Not `placeholderLabel`:
    /// UITextView has a private one of that name.)
    let promptLabel: UILabel = {
        let label = UILabel()
        label.isAccessibilityElement = false
        label.numberOfLines = 1
        return label
    }()
    /// A focus request came before the view was in a window.
    var wantsFocusOnAttach = false
    /// A sheet is over the conversation (`ComposerTextView.isCovered`):
    /// nothing gives this the keys meanwhile.
    var isCovered = false

    override var canBecomeFirstResponder: Bool {
        !isCovered && super.canBecomeFirstResponder
    }
    /// A hardware key was pressed here since the last touch: there's a
    /// keyboard, whatever GameController says (in the iOS Simulator, it
    /// never counts the keys XCUITest presses). The on-screen keyboard's
    /// keys aren't presses.
    private var keyPressedSinceTouch = false
    /// The window this gave up the keys in, for as long as it takes to be
    /// taken out of it: UIKit resigns a view's first responder just before
    /// it calls `willMove(toWindow:)`.
    private weak var resignedIn: UIWindow?
    /// The tile this is the message box of (`TileKeyTargets`).
    var keyboardTile: TileID? {
        didSet {
            guard keyboardTile != oldValue, window != nil else { return }
            TileKeyTargets.update(self, tile: oldValue, inWindow: false)
            TileKeyTargets.update(self, tile: keyboardTile, inWindow: true)
        }
    }
    /// ⇧Return or ⌥Return asked for the next "\n" to be a new line.
    private var newlineRequested = false
    /// Keys handled here, whose releases UIKit mustn't see either.
    private var handledPresses: Set<UIKeyboardHIDUsage> = []
    private var lastLayoutWidth: CGFloat = 0

    func updatePlaceholder() {
        promptLabel.isHidden = !(text ?? "").isEmpty
    }

    // F6 and ⇧F6 from the message box, which the menus' shortcut doesn't
    // match on iOS (`AreaCycleKeys`).
    override var keyCommands: [UIKeyCommand]? {
        (super.keyCommands ?? []) + AreaCycleKeys.commands
    }

    override func canPerformAction(_ action: Selector, withSender sender: Any?) -> Bool {
        // The conversation's, not the message box's own: it has no find
        // bar (`isFindInteractionEnabled` is off).
        if let find = ConversationFindRouting.canPerform(action, from: self) { return find }
        return super.canPerformAction(action, withSender: sender)
    }

    // ⌘F, ⌘G and ⇧⌘G (the system's Edit → Find): Find in Conversation
    // (`ConversationFindRouting`).
    override func find(_ sender: Any?) { ConversationFindRouting.find(from: self) }
    override func findNext(_ sender: Any?) { ConversationFindRouting.step(1, from: self) }
    override func findPrevious(_ sender: Any?) { ConversationFindRouting.step(-1, from: self) }

    /// ⌘Z or ⇧⌘Z (`redo`) on the window's undo stack (leaving, removing
    /// and closing; Activity's Remove and Clear All) while the message box
    /// has nothing of its own to undo or redo. Its typing has a stack of
    /// its own, as text views on iOS do, so typing is undone first, as on
    /// the Mac; after that, ⌘Z goes on to what you did in the window. The
    /// text view takes ⌘Z as a key press, before any key command, so it's
    /// caught there (`pressesBegan`). Returns whether it undid anything.
    private func undoInWindow(redo: Bool) -> Bool {
        guard let shared = window?.undoManager, shared !== undoManager else { return false }
        if redo {
            guard undoManager?.canRedo != true, shared.canRedo else { return false }
            shared.redo()
        } else {
            guard undoManager?.canUndo != true, shared.canUndo else { return false }
            shared.undo()
        }
        return true
    }

    @objc private func redoInWindow() {
        window?.undoManager?.redo()
    }

    func takeNewlineRequest() -> Bool {
        defer { newlineRequested = false }
        return newlineRequested
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        if promptLabel.superview !== self { addSubview(promptLabel) }
        promptLabel.frame = CGRect(
            x: textContainerInset.left,
            y: textContainerInset.top,
            width: max(0, bounds.width - textContainerInset.left - textContainerInset.right),
            height: promptLabel.font?.lineHeight ?? 20
        )
        // Above the text's own views, which the text view adds as it lays out.
        bringSubviewToFront(promptLabel)
        if abs(bounds.width - lastLayoutWidth) > 0.5 {
            lastLayoutWidth = bounds.width
            coordinator?.updateHeight(deferred: true)
        }
    }

    override func willMove(toWindow newWindow: UIWindow?) {
        if newWindow == nil, let window { handOn(in: window, hadKeys: isFirstResponder || resignedIn === window) }
        super.willMove(toWindow: newWindow)
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil { Self.inWindows.add(self) } else { Self.inWindows.remove(self) }
        TileKeyTargets.update(self, tile: keyboardTile, inWindow: window != nil)
        if window != nil, wantsFocusOnAttach {
            wantsFocusOnAttach = false
            becomeFirstResponder()
        }
        if let window, let handoff = Self.handoff, handoff.window === window, handoff.tile == keyboardTile {
            Self.handoff = nil
            receive(handoff)
        }
    }

    override func resignFirstResponder() -> Bool {
        let hadKeys = isFirstResponder
        let resigned = super.resignFirstResponder()
        if hadKeys, resigned, let window {
            resignedIn = window
            DispatchQueue.main.async { [weak self] in self?.resignedIn = nil }
        }
        return resigned
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        keyPressedSinceTouch = false
        super.touchesBegan(touches, with: event)
    }

    // MARK: The keys, from one conversation's message box to the next

    /// What a message box taken out of its window as its conversation went
    /// leaves the next one to appear in its tile and window, in the same
    /// update (each conversation has a message box of its own,
    /// `InputBar(...).id(buffer.id)`).
    private struct Handoff {
        weak var window: UIWindow?
        let tile: TileID?
        /// It had the keys, with a keyboard: the next one takes them.
        let keys: Bool
        /// The focus requests it had seen (`ComposerTextView.focusRequest`
        /// and `typingRequest`). One made since came with the change of
        /// conversation (⌘P's choice, a tab, ⌘1–⌘9), and is the next one's.
        let focusRequest: Int
        let typingRequest: Int
    }

    @MainActor private static var handoff: Handoff?

    /// Taken out of `window`, as another conversation shows. With the keys
    /// and a keyboard (⌥⌘↓, say), the next conversation's message box
    /// takes them, as the Mac's does as it appears: a keyboard is one
    /// GameController reports, or one whose key was pressed here since the
    /// last touch. Without one, the on-screen keyboard goes down with the
    /// message box it was for, rather than staying up over the messages.
    private func handOn(in window: UIWindow, hadKeys: Bool) {
        let handoff = Handoff(
            window: window,
            tile: keyboardTile,
            keys: hadKeys && (GCKeyboard.coalesced != nil || keyPressedSinceTouch),
            focusRequest: coordinator?.lastFocusRequest ?? 0,
            typingRequest: coordinator?.lastTypingRequest ?? 0
        )
        // SwiftUI puts the next one in before it takes this one out.
        if let next = Self.inWindows.allObjects.first(where: { $0 !== self && $0.window === window && $0.keyboardTile == keyboardTile }) {
            next.receive(handoff)
            return
        }
        Self.handoff = handoff
        // Only for this update: a message box that appears later is for
        // something else.
        DispatchQueue.main.async { Self.handoff = nil }
    }

    private func receive(_ handoff: Handoff) {
        if handoff.keys {
            takeKeys()
        } else {
            coordinator?.answerRequests(after: handoff.focusRequest, typing: handoff.typingRequest)
        }
    }

    /// On the next turn, as for a focus request (`ComposerTextView`),
    /// unless another area has taken the keys meanwhile.
    private func takeKeys() {
        keyPressedSinceTouch = true
        DispatchQueue.main.async { [weak self] in
            guard let self, self.window != nil, self.coordinator?.parent.yieldsFocus() != true else { return }
            self.becomeFirstResponder()
        }
    }

    /// The message boxes in windows: with tiles, a window has one in each.
    @MainActor private static let inWindows = NSHashTable<ComposerUITextView>.weakObjects()

    /// Another message box in this one's window has the keys: another
    /// tile's.
    var anotherInWindowHasKeys: Bool {
        guard let window else { return false }
        return Self.inWindows.allObjects.contains { $0 !== self && $0.window === window && $0.isFirstResponder }
    }

    override func insertText(_ text: String) {
        if let plain = coordinator?.straightened(text) {
            super.insertText(plain)
        } else {
            super.insertText(text)
        }
    }

    override func deleteBackward() {
        let selection = selectedRange
        if selection.location == 0, selection.length == 0, coordinator?.parent.actions.deleteBackwardAtStart() == true {
            return
        }
        super.deleteBackward()
    }

    // What's copied is the text as it's sent: a completed nick's bold and
    // color are only how it looks here (#184).
    override func copy(_ sender: Any?) {
        let styled = selectionHasCompletedNick
        super.copy(sender)
        if styled { Self.makePasteboardPlain() }
    }

    override func cut(_ sender: Any?) {
        let styled = selectionHasCompletedNick
        super.cut(sender)
        if styled { Self.makePasteboardPlain() }
    }

    private var selectionHasCompletedNick: Bool {
        CompletedNickStyle.hasNick(in: textStorage, range: selectedRange)
    }

    private static func makePasteboardPlain() {
        guard let string = UIPasteboard.general.string else { return }
        UIPasteboard.general.string = string
    }

    override func paste(_ sender: Any?) {
        let passedOn = coordinator?.passesTypingOn { _ in
            UIApplication.shared.sendAction(#selector(UIResponderStandardEditActions.paste(_:)), to: nil, from: sender, for: nil)
        }
        if passedOn == true { return }
        if let string = UIPasteboard.general.string, coordinator?.parent.actions.interceptPaste(string) == true {
            return
        }
        super.paste(sender)
    }

    // MARK: Hardware keyboard

    override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        if presses.contains(where: { $0.key != nil }) { keyPressedSinceTouch = true }
        guard presses.count == 1, let key = presses.first?.key, let coordinator, markedTextRange == nil else {
            return super.pressesBegan(presses, with: event)
        }
        let modifiers = key.modifierFlags.intersection([.shift, .alternate, .command, .control])
        let handled: Bool
        switch key.keyCode {
        case .keyboardReturnOrEnter where modifiers == .shift || modifiers == .alternate:
            newlineRequested = true
            insertText("\n")
            handled = true
        case .keyboardTab where modifiers.isEmpty || modifiers == .shift:
            handled = coordinator.complete(forward: modifiers.isEmpty)
        case .keyboardUpArrow where modifiers.isEmpty:
            handled = coordinator.caretIsOnFirstLine() && coordinator.parent.actions.historyPrevious()
        case .keyboardDownArrow where modifiers.isEmpty:
            handled = coordinator.caretIsOnLastLine() && coordinator.parent.actions.historyNext()
        case .keyboardEscape:
            coordinator.escape()
            handled = true
        case .keyboardPageUp:
            handled = coordinator.parent.actions.scrollMessages(.pageUp)
        case .keyboardPageDown:
            handled = coordinator.parent.actions.scrollMessages(.pageDown)
        case .keyboardHome:
            handled = coordinator.parent.actions.scrollMessages(.top)
        case .keyboardEnd:
            handled = coordinator.parent.actions.scrollMessages(.present)
        case .keyboardZ where modifiers == .command || modifiers == [.command, .shift]:
            handled = undoInWindow(redo: modifiers.contains(.shift))
        default:
            handled = false
        }
        if handled {
            handledPresses.insert(key.keyCode)
        } else {
            super.pressesBegan(presses, with: event)
        }
    }

    override func pressesEnded(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        let unhandled = presses.filter { press in
            guard let code = press.key?.keyCode, handledPresses.contains(code) else { return true }
            handledPresses.remove(code)
            return false
        }
        if !unhandled.isEmpty { super.pressesEnded(unhandled, with: event) }
    }

    override func pressesCancelled(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        let unhandled = presses.filter { press in
            guard let code = press.key?.keyCode, handledPresses.contains(code) else { return true }
            handledPresses.remove(code)
            return false
        }
        if !unhandled.isEmpty { super.pressesCancelled(unhandled, with: event) }
    }
}
#endif
