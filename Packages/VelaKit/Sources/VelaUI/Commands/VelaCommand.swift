// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI

/// One user-invokable action, shared by the menu bar and the command palette
/// so their titles, shortcuts and enabled states never drift apart.
///
/// Commands are cheap values built on demand by ``VelaCommandCatalog``; a
/// menu builds the few it shows, the palette builds them all when it opens.
struct VelaCommand: Identifiable {
    /// Stable identifier (`"view.toggleMemberList"`), used for the palette's
    /// recently-used list. Per-network commands append the network's id.
    let id: String
    let category: Category
    /// The palette's name for the category, when it isn't
    /// `category.rawValue`: a setting's Settings group ("Messages").
    var categoryTitle: String?
    /// The palette title without its category, VS Code style:
    /// `"Toggle Member List"` is shown as "View: Toggle Member List".
    let title: String
    /// What it does, in one short sentence without a final period, shown
    /// under the title in the palette and read after it by VoiceOver
    /// ("Shows or hides the people in the channel"). Searched too, ranked
    /// below the title. At most ``summaryLimit`` characters, so it stays
    /// one line on the Mac and iPad and two on an iPhone held upright
    /// (`CommandSummaryTests`).
    var summary: String?
    /// The menu bar title, when it differs from `title` (often dynamic, e.g.
    /// "Hide Member List").
    var menuTitle: String?
    var shortcut: KeyboardShortcut?
    /// Extra words the palette matches on (not displayed).
    var keywords: [String] = []
    /// A short note the palette shows at the end of the row, such as
    /// "nothing new" (not shown in menus).
    var detail: String?
    /// Disabled commands are greyed out in menus and hidden from the palette.
    var isEnabled = true
    /// For choices and toggles: whether it's the current state. Menus show a
    /// checkmark; the palette shows one on the right.
    var isChecked: Bool?
    /// Commands that only make sense in menus (e.g. "Command Palette…").
    var showsInPalette = true
    let perform: () -> Void

    enum Category: String, CaseIterable {
        /// Your own AI models: the default, and providers.
        case ai = "AI"
        case appearance = "Appearance"
        case buffer = "Buffer"
        case channel = "Channel"
        case chat = "Chat"
        case go = "Go"
        case help = "Help"
        /// iCloud sync (Settings → iCloud Sync).
        case iCloud = "iCloud"
        /// Settings → Integrations: Alfred and Raycast.
        case integrations = "Integrations"
        /// Window layouts (Settings → Presets).
        case layout = "Layout"
        case media = "Media"
        case messageBox = "Message Box"
        /// Message styles (Settings → Presets).
        case messageStyle = "Message Style"
        /// Densities (Settings → Presets).
        case density = "Density"
        case network = "Network"
        case notifications = "Notifications"
        case settings = "Settings"
        case tabs = "Tabs"
        case text = "Text"
        case theme = "Theme"
        case tiles = "Tiles"
        case typing = "Typing"
        /// The update channel (Settings → Updates).
        case updates = "Updates"
        case view = "View"
        #if DEBUG && os(macOS)
        /// Vela Dev's Developer menu.
        case developer = "Developer"
        #endif
    }

    /// The longest ``summary``, in characters.
    static let summaryLimit = 72

    /// It acts on the conversation: it puts the keys there, goes to
    /// another tab or network, or opens something over it, such as Go's
    /// commands (Go to Conversation…, Next Tab, Focus Messages), the
    /// command palette, Tiles, Emoji & GIFs, Catch Me Up, and closing or
    /// reopening a tab. On iPhone and iPad a sheet over the conversation
    /// hides it and has the keys, so while one is open these wait for it
    /// to close (`CommandMenuButton`, `MenuInvocation`), as on the Mac
    /// they leave the keys with the window in front.
    var actsOnTheConversation: Bool {
        Self.conversationCommands.contains(id) || Self.conversationCommandPrefixes.contains(where: id.hasPrefix)
    }

    private static let conversationCommands: Set<String> = ["view.commandPalette", "buffer.close", "chat.findInConversation"]
    private static let conversationCommandPrefixes = ["go.", "tiles.", "messageBox.", "buffer.reopen", "buffer.catchUp"]

    /// "View: Toggle Member List".
    var paletteTitle: String { "\(paletteCategory): \(title)" }

    /// "View", or ``categoryTitle``.
    var paletteCategory: String { categoryTitle ?? category.rawValue }

    var resolvedMenuTitle: String { menuTitle ?? title }

    /// The shortcut as menu-style glyphs, e.g. `["⇧", "⌘", "M"]`.
    var shortcutGlyphs: [String] { shortcut.map(ShortcutGlyphs.glyphs(for:)) ?? [] }
}

// MARK: - Shortcut glyphs

/// Renders `KeyboardShortcut`s the way macOS menus do (⌃⌥⇧⌘, then the key).
enum ShortcutGlyphs {
    static func glyphs(for shortcut: KeyboardShortcut) -> [String] {
        glyphs(modifiers: shortcut.modifiers, key: shortcut.key)
    }

    static func glyphs(modifiers: EventModifiers, key: KeyEquivalent) -> [String] {
        let (modifiers, key) = unshifted(modifiers, key)
        var parts: [String] = []
        if modifiers.contains(.control) { parts.append("⌃") }
        if modifiers.contains(.option) { parts.append("⌥") }
        if modifiers.contains(.shift) { parts.append("⇧") }
        if modifiers.contains(.command) { parts.append("⌘") }
        parts.append(keyGlyph(key))
        return parts
    }

    /// A shortcut written as a shifted character (`⌘{`, which menus need
    /// for ⇧⌘[) as the keys you press: ⇧ and the unshifted key, the way
    /// the menu bar shows it.
    static func unshifted(_ modifiers: EventModifiers, _ key: KeyEquivalent) -> (EventModifiers, KeyEquivalent) {
        switch key.character {
        case "{": (modifiers.union(.shift), "[")
        case "}": (modifiers.union(.shift), "]")
        default: (modifiers, key)
        }
    }

    static func string(for shortcut: KeyboardShortcut) -> String {
        glyphs(for: shortcut).joined()
    }

    static func keyGlyph(_ key: KeyEquivalent) -> String {
        switch key {
        case .upArrow: "↑"
        case .downArrow: "↓"
        case .leftArrow: "←"
        case .rightArrow: "→"
        case .return: "↩"
        case .escape: "⎋"
        case .delete: "⌫"
        case .deleteForward: "⌦"
        case .tab: "⇥"
        case .space: "Space"
        case _ where functionKeyNumber(key) != nil: "F\(functionKeyNumber(key)!)"
        case .home: "↖"
        case .end: "↘"
        case .pageUp: "⇞"
        case .pageDown: "⇟"
        default: String(key.character).uppercased()
        }
    }

    /// F1–F35's number (AppKit's `NSF1FunctionKey`… characters).
    static func functionKeyNumber(_ key: KeyEquivalent) -> Int? {
        guard let scalar = key.character.unicodeScalars.first, (0xF704...0xF726).contains(scalar.value) else { return nil }
        return Int(scalar.value - 0xF704) + 1
    }

    /// Spoken form for VoiceOver, e.g. "Shift Command M".
    static func spoken(_ shortcut: KeyboardShortcut) -> String {
        var words: [String] = []
        let (modifiers, key) = unshifted(shortcut.modifiers, shortcut.key)
        if modifiers.contains(.control) { words.append("Control") }
        if modifiers.contains(.option) { words.append("Option") }
        if modifiers.contains(.shift) { words.append("Shift") }
        if modifiers.contains(.command) { words.append("Command") }
        switch key {
        case .upArrow: words.append("Up Arrow")
        case .downArrow: words.append("Down Arrow")
        case .leftArrow: words.append("Left Arrow")
        case .rightArrow: words.append("Right Arrow")
        case "+": words.append("Plus")
        case "-": words.append("Minus")
        case ",": words.append("Comma")
        case "[": words.append("Left Bracket")
        case "]": words.append("Right Bracket")
        case .tab: words.append("Tab")
        default: words.append(keyGlyph(key))
        }
        return words.joined(separator: " ")
    }
}

// MARK: - Menu items

/// A menu bar button for a command: its menu title, shortcut and enabled
/// state. On iPhone and iPad it's dimmed while a sheet is over the
/// conversation it acts on (``VelaCommand/actsOnTheConversation``).
struct CommandMenuButton: View {
    #if os(iOS)
    @Environment(UIState.self) private var uiState: UIState?
    #endif
    let command: VelaCommand

    init(_ command: VelaCommand) {
        self.command = command
    }

    var body: some View {
        #if os(iOS)
        let uiState = uiState
        let waits = MenuInvocation.waitsForASheet(command, uiState: uiState)
        #else
        let uiState: UIState? = nil
        let waits = false
        #endif
        Button(command.resolvedMenuTitle) { [command] in MenuInvocation.run(command, uiState: uiState) }
            .keyboardShortcut(command.shortcut)
            .disabled(!command.isEnabled || waits)
    }
}

/// A command run from the menu bar or by its shortcut, while it runs. A
/// shortcut is a key, so there's a keyboard, whatever GameController says
/// (in the iOS Simulator, it never counts the keys XCUITest presses): the
/// palette's field takes the keys (`VelaCommandCatalog.togglePalette`).
/// UIKit runs an iPad's menu bar item and its shortcut alike, so one
/// chosen there by touch counts as well. The palette and Search or
/// Commands run commands themselves, as they always have.
///
/// On iPhone and iPad, the image viewer closes first: it covers the
/// window, and a command acted on what's behind it, out of sight. Close
/// Tab (⌘W) asked to remove the channel behind it, ⇧⌘] went on to another
/// conversation, and ⌘P opened Go to Conversation under it, with the keys.
/// ⌘W closes the viewer alone, what's in front, as it closes Settings;
/// the viewer's own keys, Esc, ⌘+, ⌘− and ⌘0, come to it before the menus'.
///
/// A sheet over the conversation, such as a Recap, Find Channels or
/// Settings, keeps it: a command that acts on the conversation waits for
/// it to close (``VelaCommand/actsOnTheConversation``). ⌥⌘2 put the keys
/// in the messages behind a Recap, so Esc didn't close it, ⇧⌘] went on
/// to another conversation out of sight, and ⌘P opened Go to Conversation
/// under it. On the Mac, they act on the main window and leave the keys
/// with the window in front; a sheet there is in the same window as the
/// conversation, and taking the keys behind it took them from the sheet.
/// What has its own place, such as the Theme menu, text size, Settings
/// or a Recap, still works.
@MainActor
enum MenuInvocation {
    private(set) static var isRunning = false

    /// `command`, unless it waits for a sheet over the conversation.
    /// `uiState`'s state as it's pressed, not as the menu was drawn.
    static func run(_ command: VelaCommand, uiState: UIState? = nil) {
        #if os(iOS)
        if waitsForASheet(command, uiState: uiState) { return }
        if ImageViewer.isShowing {
            let closesTab = command.id == "file.closeTab"
            // At once before another command, so what it shows shows.
            ImageViewer.dismiss(animated: closesTab)
            if closesTab { return }
        }
        #endif
        isRunning = true
        defer { isRunning = false }
        command.perform()
    }

    #if os(iOS)
    /// A sheet is over the conversation `command` acts on.
    static func waitsForASheet(_ command: VelaCommand, uiState: UIState?) -> Bool {
        command.actsOnTheConversation && uiState?.coversConversation == true
    }
    #endif
}

/// A checkmarked menu item for a choice or toggle command.
struct CommandMenuToggle: View {
    let command: VelaCommand

    init(_ command: VelaCommand) {
        self.command = command
    }

    var body: some View {
        Toggle(command.resolvedMenuTitle, isOn: Binding(
            get: { command.isChecked ?? false },
            set: { _ in command.perform() }
        ))
        .keyboardShortcut(command.shortcut)
        .disabled(!command.isEnabled)
    }
}
