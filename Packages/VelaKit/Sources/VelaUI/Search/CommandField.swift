// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

#if os(iOS)
import GameController
#endif
import SwiftUI
import VelaCore
import VelaIntents

// Search or Commands: one field for searching messages and for running
// commands and changing settings, as VS Code's command center is. Typing
// searches messages; ">" first lists the command palette's commands, with
// every setting's switch among them, checked while it's on.
//
// - On the Mac and a full-screen iPad, the field sits at the start of the
//   title bar's buttons (`CommandFieldBar`), and its results drop down
//   from it (`CommandFieldOverlay`).
// - On iPhone, in a narrow iPad window, at the accessibility text sizes and
//   where the title bar is short of room, a magnifying glass takes its
//   place (`CommandFieldMagnifier`), and the panel it opens carries a field
//   of its own at the top.
//
// ⇧⌘F opens it on messages, as VS Code's Search does, and ⇧⌘P on commands,
// with ">" filled in; Esc, its Close button (×) or a click elsewhere
// closes it. ⌘F is left for finding in the
// conversation. Message search's other ways in (vela://search, AppleScript's
// `search`, Spotlight's "Search in Vela") open it too, on messages whatever
// the words they bring start with: a ">" there is searched for.

/// What the field lists.
nonisolated enum CommandFieldMode: Equatable, Sendable {
    /// Messages that have the words typed.
    case messages
    /// The command palette's commands and the settings' switches and
    /// choices: ">" typed first.
    case commands

    /// ">" first lists commands, as in VS Code; anything else searches.
    static func mode(for text: String) -> CommandFieldMode {
        text.hasPrefix(CommandField.commandPrefix) ? .commands : .messages
    }
}

/// The field's words and rules, apart from its views.
nonisolated enum CommandField {
    /// Typed first, it lists commands and settings.
    static let commandPrefix = ">"
    /// What ⇧⌘P and Commands… fill in: the prefix and a space, so what's
    /// typed after it reads apart from it ("> unread").
    static let commandsText = "> "

    static let placeholder = "Search or type > for commands"
    /// VoiceOver's name for the field, and for the magnifying glass.
    static let accessibilityLabel = "Search or Commands"
    static let accessibilityHint = "Searches messages. Type a greater-than sign first for commands and settings."
    /// The pointer's tooltip.
    static let help = "Search messages (⇧⌘F), or type > for commands and settings (⇧⌘P)"
    /// The Close button (×) in its card: what VoiceOver calls it, and its
    /// tooltip.
    static let closeLabel = "Close"
    static let closeHelp = "Close (Esc)"
    /// The shortcut the field shows: Search Messages… (⇧⌘F, as VS Code's
    /// Search). ⌘F is left for finding in the conversation.
    static let keyHint = "⇧⌘F"

    /// What a mode starts with: nothing to search for yet, or the prefix.
    static func initialText(for mode: CommandFieldMode) -> String {
        mode == .commands ? commandsText : ""
    }

    /// The words to search messages for: the text, trimmed.
    static func messageQuery(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespaces)
    }

    /// The command to look for: what follows ">", without the spaces
    /// before it ("> unread" and ">unread" are both "unread").
    static func commandQuery(_ text: String) -> String {
        guard text.hasPrefix(commandPrefix) else { return text }
        return String(text.dropFirst(commandPrefix.count).drop { $0 == " " })
    }

    /// The text after an edit that took it from `old` to `new`. Deleting
    /// the space ⇧⌘P put after ">" takes the ">" too, so one Backspace goes
    /// back to messages, as deleting VS Code's ">" does.
    static func text(afterEditFrom old: String, to new: String) -> String {
        old == commandsText && new == commandPrefix ? "" : new
    }

    /// The line under the field (or at the top of the panel): what's
    /// listed, and how to get to the other list.
    static func hint(for mode: CommandFieldMode, scope: String? = nil) -> String {
        switch mode {
        case .messages: "\(scope.map { "Messages in \($0)" } ?? "Messages") · type > for commands and settings"
        case .commands: "Commands and settings · delete > to search messages"
        }
    }

    /// What VoiceOver says as the list changes from one to the other.
    static func modeAnnouncement(_ mode: CommandFieldMode) -> String {
        mode == .commands ? "Commands and settings" : "Messages"
    }

    /// What VoiceOver says once typing pauses on commands: how many there
    /// are, and of what.
    static func commandsAnnouncement(count: Int) -> String {
        count == 0 ? "No matching commands" : StatusAnnouncement.count(count, "command or setting", "commands and settings")
    }

    /// What ⇧⌘F (`messages`) or ⇧⌘P (`commands`) does, with the field
    /// closed (`openText` nil) or open with `openText` in it: opens it,
    /// switches it to the other list, or, pressed again, closes it (as the
    /// palette's shortcuts do, and Spotlight's).
    enum Toggle: Equatable {
        case open(String)
        case close
    }

    static func toggle(_ mode: CommandFieldMode, openText: String?) -> Toggle {
        toggle(mode, openMode: openText.map(CommandFieldMode.mode(for:)))
    }

    /// `toggle(_:openText:)` for a field open on `openMode` (nil: closed),
    /// which the words it opened with can decide (`openSearch`).
    static func toggle(_ mode: CommandFieldMode, openMode: CommandFieldMode?) -> Toggle {
        guard let openMode else { return .open(initialText(for: mode)) }
        return openMode == mode ? .close : .open(initialText(for: mode))
    }
}

/// The field while it's open: what's typed, and what it found. Its own
/// object, so a keystroke reaches only the field and its results: views
/// that only ask whether it's open read `UIState.commandField`, which
/// changes as it opens and closes, never as you type.
@MainActor
@Observable
final class CommandFieldModel: Identifiable {
    let id = UUID()
    /// What's typed.
    var text: String {
        didSet {
            // Their ">" deleted, the words it opened with are typing like
            // any other: a ">" typed first lists commands again.
            if searchesOpeningText, !text.hasPrefix(CommandField.commandPrefix) { searchesOpeningText = false }
        }
    }
    /// What it opened with: words to search for at once (vela://search,
    /// Spotlight), with no pause for typing.
    let openingText: String
    /// Opened to search for words that start with ">" (vela://search,
    /// AppleScript's `search`, Spotlight): they're searched as they are,
    /// ">" and all, in the conversation or network asked for, as 2.0 did,
    /// not taken for commands. Until that ">" is deleted.
    private(set) var searchesOpeningText = false
    /// Message search in one conversation or network (vela://search,
    /// AppleScript), or nil for all.
    let bufferID: BufferID?
    let networkID: UUID?
    /// Opened for typing: the field takes the keyboard on iPhone and iPad
    /// (the Mac's always does). True for searching, and with a keyboard
    /// attached; a list of commands opened by touch leaves the on-screen
    /// keyboard down until the field is tapped, as the palette did.
    let wantsKeyboard: Bool
    /// A hardware keyboard was attached as it opened, or it was opened by
    /// its shortcut: closing it gives the message box the keys back (as
    /// the palette does).
    let openedWithKeyboard: Bool
    /// Opened by ⇧⌘P or ⇧⌘F: a key was pressed, so a keyboard is attached,
    /// whatever GameController says (`keyboardAttached`). In the iOS
    /// Simulator, it never counts the keys XCUITest presses (`typeKey`).
    let openedByShortcut: Bool

    // Messages
    var messageResults: [MessageSearchResult] = []
    var isSearching = false

    // Commands, prepared when the list first shows, ranked as you type.
    var commandItems: [PaletteItem]?
    var commandRows: [PaletteRow] = []

    /// The highlighted row in the list showing.
    var selection = 0
    /// The row under the pointer: a command's id, or a message's.
    var hoveredID: String?

    /// - Parameters:
    ///   - searching: what's typed is searched for even if it starts with
    ///     ">" (`openSearch`).
    ///   - byShortcut: opened by ⇧⌘P or ⇧⌘F (`openedByShortcut`).
    init(text: String, bufferID: BufferID? = nil, networkID: UUID? = nil, wantsKeyboard: Bool? = nil, searching: Bool = false, byShortcut: Bool = false) {
        self.text = text
        openingText = text
        searchesOpeningText = searching && text.hasPrefix(CommandField.commandPrefix)
        self.bufferID = bufferID
        self.networkID = networkID
        let keyboard = byShortcut || Self.keyboardAttached
        openedWithKeyboard = keyboard
        openedByShortcut = byShortcut
        self.wantsKeyboard = wantsKeyboard ?? (keyboard || searching || CommandFieldMode.mode(for: text) == .messages)
    }

    var mode: CommandFieldMode { searchesOpeningText ? .messages : .mode(for: text) }
    var messageQuery: String { CommandField.messageQuery(text) }
    var commandQuery: String { CommandField.commandQuery(text) }

    /// The request message search runs for what's typed.
    var searchRequest: MessageSearchRequest {
        MessageSearchRequest(query: messageQuery, bufferID: bufferID, networkID: networkID)
    }

    /// Ranks the commands for what's typed, with the highlight on the first.
    func rerankCommands() {
        guard let commandItems else { return }
        commandRows = PaletteRanker.rows(for: commandItems, query: commandQuery, list: .commands)
        selection = 0
    }

    /// How many rows the list showing has.
    var rowCount: Int {
        mode == .commands ? commandRows.count : messageResults.count
    }

    /// Moves the highlight `delta` rows: round the ends among commands, as
    /// the palette does; up to them among messages, as search did.
    func move(by delta: Int, wrapping: Bool) {
        let count = rowCount
        guard count > 0 else { return }
        let target = selection + delta
        selection = wrapping ? (target % count + count) % count : min(count - 1, max(0, target))
    }

    /// A hardware keyboard is attached: always on the Mac.
    static var keyboardAttached: Bool {
        #if os(iOS)
        GCKeyboard.coalesced != nil
        #else
        true
        #endif
    }
}

// MARK: - Opening and closing

extension CommandField {
    /// Opens the field on `mode`: ⇧⌘F and the magnifying glass on messages,
    /// ⇧⌘P and Commands… on commands. Closes what else would be in front
    /// of it (the palette, Activity).
    @MainActor
    static func open(_ mode: CommandFieldMode, uiState: UIState, wantsKeyboard: Bool? = nil) {
        open(CommandFieldModel(text: initialText(for: mode), wantsKeyboard: wantsKeyboard), uiState: uiState)
    }

    /// Opens the field with `text` typed in it (demo mode's renders): on
    /// iPhone and iPad without the on-screen keyboard, as a still shows it
    /// best (the approved pictures, the palette's shots).
    @MainActor
    static func open(text: String, uiState: UIState) {
        open(CommandFieldModel(text: text, wantsKeyboard: CommandFieldModel.keyboardAttached), uiState: uiState)
    }

    /// Message search for `request`: vela://search, AppleScript's `search`,
    /// Spotlight's "Search in Vela".
    @MainActor
    static func openSearch(_ request: MessageSearchRequest, uiState: UIState) {
        open(CommandFieldModel(text: request.query, bufferID: request.bufferID, networkID: request.networkID, wantsKeyboard: true, searching: true), uiState: uiState)
    }

    @MainActor
    private static func open(_ model: CommandFieldModel, uiState: UIState) {
        uiState.commandPalette = nil
        uiState.isActivityShown = false
        uiState.commandField = model
    }

    /// ⇧⌘F or ⇧⌘P: opens the field on `mode`, switches it there, or closes
    /// it (`toggle(_:openText:)`). The field takes the keys.
    ///
    /// UIKit runs a menu bar item and its shortcut alike, so on an iPad
    /// **View → Command Palette…** and **Edit → Search Messages…** count as
    /// the shortcut, even chosen by touch: the field takes the on-screen
    /// keyboard as it opens (as it always has), and the message box keeps
    /// it after a command.
    @MainActor
    static func toggle(_ mode: CommandFieldMode, uiState: UIState) {
        switch toggle(mode, openMode: uiState.commandField?.mode) {
        case .open(let text):
            open(CommandFieldModel(text: text, byShortcut: true), uiState: uiState)
        case .close:
            close(uiState: uiState)
        }
    }

    /// Closes the field and gives the keys back to the message box: on the
    /// Mac always, on iPhone and iPad when it opened with a keyboard
    /// attached (see `CommandPaletteView.close()`).
    ///
    /// Opened by its shortcut, the message box takes them as for something
    /// to type (as `KeyboardFocusArea.goToMessageBox` does after a key): a
    /// plain request waits for GameController to see a keyboard, and until
    /// it does, the keys went nowhere. With a keyboard attached, no
    /// on-screen keyboard comes up.
    @MainActor
    static func close(uiState: UIState) {
        guard let model = uiState.commandField else { return }
        uiState.commandField = nil
        if model.openedWithKeyboard { uiState.focusInput(forTyping: model.openedByShortcut) }
    }
}
