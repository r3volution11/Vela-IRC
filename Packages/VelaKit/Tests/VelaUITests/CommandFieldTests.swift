// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import SwiftUI
import Testing
import VelaCore
import VelaIntelligence
import VelaIntents
import VelaStore
import VelaTheme
@testable import VelaUI

/// Search or Commands' rules, apart from its views: ">" first lists
/// commands, ⇧⌘F and ⇧⌘P open, switch and close it, and what it says.
@Suite("Search or Commands: the field's rules")
struct CommandFieldTests {
    @Test func greaterThanFirstListsCommands() {
        #expect(CommandFieldMode.mode(for: "") == .messages)
        #expect(CommandFieldMode.mode(for: "release") == .messages)
        #expect(CommandFieldMode.mode(for: "a > b") == .messages)
        // Only first: a space before it is a search for ">".
        #expect(CommandFieldMode.mode(for: " >unread") == .messages)
        #expect(CommandFieldMode.mode(for: ">") == .commands)
        #expect(CommandFieldMode.mode(for: "> ") == .commands)
        #expect(CommandFieldMode.mode(for: "> unread") == .commands)
        #expect(CommandFieldMode.mode(for: ">unread") == .commands)
    }

    @Test func whatEachListLooksFor() {
        #expect(CommandField.commandQuery("> unread") == "unread")
        #expect(CommandField.commandQuery(">unread") == "unread")
        #expect(CommandField.commandQuery(">   toggle member") == "toggle member")
        #expect(CommandField.commandQuery("> ") == "")
        #expect(CommandField.commandQuery(">") == "")
        #expect(CommandField.messageQuery("  release notes ") == "release notes")
        #expect(CommandField.messageQuery("   ") == "")
    }

    @Test func shiftCommandPFillsInTheGreaterThanSign() {
        #expect(CommandField.initialText(for: .commands) == "> ")
        #expect(CommandField.initialText(for: .messages) == "")
        #expect(CommandFieldMode.mode(for: CommandField.initialText(for: .commands)) == .commands)
    }

    /// One Backspace after ⇧⌘P goes back to messages: deleting the space
    /// takes the ">" with it. Other edits are left as they are.
    @Test func oneBackspaceLeavesCommands() {
        #expect(CommandField.text(afterEditFrom: "> ", to: ">") == "")
        #expect(CommandField.text(afterEditFrom: ">", to: "") == "")
        #expect(CommandField.text(afterEditFrom: ">x", to: ">") == ">")
        #expect(CommandField.text(afterEditFrom: "> u", to: "> ") == "> ")
        #expect(CommandField.text(afterEditFrom: "", to: ">") == ">")
        #expect(CommandField.text(afterEditFrom: "rel", to: "rele") == "rele")
    }

    /// ⇧⌘F and ⇧⌘P open it on their list, switch it there from the other,
    /// and close it when it's already on theirs.
    @Test func shortcutsOpenSwitchAndClose() {
        #expect(CommandField.toggle(.messages, openText: nil) == .open(""))
        #expect(CommandField.toggle(.commands, openText: nil) == .open("> "))
        #expect(CommandField.toggle(.messages, openText: "release") == .close)
        #expect(CommandField.toggle(.messages, openText: "") == .close)
        #expect(CommandField.toggle(.commands, openText: "> unread") == .close)
        #expect(CommandField.toggle(.commands, openText: "release") == .open("> "))
        #expect(CommandField.toggle(.messages, openText: "> unread") == .open(""))
    }

    @Test func theLineSaysWhatsListed() {
        #expect(CommandField.hint(for: .messages) == "Messages · type > for commands and settings")
        #expect(CommandField.hint(for: .messages, scope: "#vela") == "Messages in #vela · type > for commands and settings")
        #expect(CommandField.hint(for: .commands) == "Commands and settings · delete > to search messages")
        #expect(CommandField.hint(for: .commands, scope: "#vela") == "Commands and settings · delete > to search messages")
    }

    /// VoiceOver hears the field's name and what typing ">" does, which
    /// list shows as it changes, and how many rows it has.
    @Test func voiceOverHearsTheNameTheModeAndTheCount() {
        #expect(CommandField.accessibilityLabel == "Search or Commands")
        #expect(CommandField.accessibilityHint.contains("greater-than sign"))
        #expect(CommandField.placeholder == "Search or type > for commands")
        #expect(CommandField.modeAnnouncement(.commands) == "Commands and settings")
        #expect(CommandField.modeAnnouncement(.messages) == "Messages")
        #expect(CommandField.commandsAnnouncement(count: 0) == "No matching commands")
        #expect(CommandField.commandsAnnouncement(count: 1) == "1 command or setting")
        #expect(CommandField.commandsAnnouncement(count: 12) == "12 commands and settings")
        #expect(MessageSearch.resultsAnnouncement(count: 3) == "3 messages found")
    }

    /// The field shows where the title bar has room for it beside the
    /// conversation's name; short of it, a magnifying glass.
    @Test func roomForTheField() {
        let field: CGFloat = 270
        let reserved: CGFloat = 16 + 12 + CommandFieldMetrics.buttonWidth * 3
        let needed = reserved + field + CommandFieldMetrics.trailingGap + CommandFieldMetrics.minimumTitleWidth
        #expect(CommandFieldMetrics.hasRoom(width: needed, reserved: reserved, field: field))
        #expect(!CommandFieldMetrics.hasRoom(width: needed - 1, reserved: reserved, field: field))
        // Bigger text wants more room for the name.
        #expect(!CommandFieldMetrics.hasRoom(width: needed, reserved: reserved, field: field, scale: 1.5))
        // The Mac's narrowest conversation column (360) has no room.
        #expect(!CommandFieldMetrics.hasRoom(width: 360, reserved: reserved, field: field))
    }

    /// The Mac's field is wide enough for its placeholder to read whole
    /// beside the glass and ⇧⌘F ("Search or type > for comm…" was cut
    /// off at 240 points), and no wider than 320.
    @MainActor
    @Test func theMacsFieldFitsItsPlaceholder() {
        let width = CommandFieldMetrics.width
        #expect(width >= 240 && width <= 320, "\(width)")
        let text = (CommandField.placeholder as NSString).size(withAttributes: [.font: PlatformFont.ui(size: CommandFieldMetrics.fontSize)]).width
        let key = (CommandField.keyHint as NSString).size(withAttributes: [.font: PlatformFont.ui(size: CommandFieldMetrics.keyFontSize, weight: .medium)]).width
        let chrome: CGFloat = 10 + CommandFieldMetrics.glassWidth + 6 + 6 + 10 + 10
        #expect(width >= chrome + text + key, "\(width) < \(chrome + text + key)")
        // At the widths people use, with the sidebar and the member list
        // open, the title bar has room for it: 1280 and 1440 points wide,
        // less a 220-point sidebar and a 180-point member list.
        let reserved: CGFloat = 16 + 12 + CommandFieldMetrics.buttonWidth * 3
        for window: CGFloat in [1280, 1440] {
            #expect(CommandFieldMetrics.hasRoom(width: window - 220 - 180, reserved: reserved), "\(window)")
        }
    }

    /// The results hang from the field: their right edge under its right
    /// edge, as wide as the palette where there's room, inside the window.
    @Test func resultsDropFromTheField() {
        let wide = CommandFieldMetrics.dropFrame(under: CGRect(x: 808, y: 14, width: 240, height: 24))
        #expect(wide.maxX == 1048)
        #expect(wide.width == PaletteMetrics.width)
        #expect(wide.minY == 38 + CommandFieldMetrics.dropGap)

        // Near the window's left edge: no further than its margin.
        let narrow = CommandFieldMetrics.dropFrame(under: CGRect(x: 160, y: 14, width: 240, height: 24))
        #expect(narrow.minX == CommandFieldMetrics.edgeMargin)
        #expect(narrow.maxX == 400)
        // Never narrower than the field.
        let tight = CommandFieldMetrics.dropFrame(under: CGRect(x: 4, y: 14, width: 240, height: 24))
        #expect(tight.width >= 240)
    }
}

/// Opening, the keys' list moves, and finding commands and settings.
@MainActor
@Suite("Search or Commands: opening, moving and finding")
struct CommandFieldStateTests {
    private func catalog(_ app: AppModel, uiState: UIState) -> (VelaCommandCatalog, URL) {
        let themes = FileManager.default.temporaryDirectory.appending(path: "VelaCommandFieldTests-\(UUID().uuidString)")
        let catalog = VelaCommandCatalog(VelaCommandContext(
            app: app, themeStore: ThemeStore(userThemesDirectory: themes), uiState: uiState,
            openWindow: EnvironmentValues().openWindow,
            openSettings: EnvironmentValues().openSettings
        ))
        return (catalog, themes)
    }

    /// ⇧⌘F is Search Messages… and ⇧⌘P the Command Palette…, as in VS
    /// Code, and nothing else in the catalog takes either; ⌘F, ⌘G and ⇧⌘G
    /// are Find in Conversation's alone, and only on the Mac: iPhone and
    /// iPad leave them to the system's Edit → Find.
    @Test func shiftCommandFAndShiftCommandP() throws {
        let app = AppModel.demo()
        let (catalog, themes) = catalog(app, uiState: UIState())
        defer { try? FileManager.default.removeItem(at: themes) }
        #expect(catalog.searchMessages.shortcut == VelaCommandCatalog.Shortcuts.searchMessages)
        #expect(ShortcutGlyphs.string(for: VelaCommandCatalog.Shortcuts.searchMessages) == "⇧⌘F")
        #expect(CommandField.keyHint == ShortcutGlyphs.string(for: VelaCommandCatalog.Shortcuts.searchMessages))
        #expect(catalog.commandPalette.shortcut == VelaCommandCatalog.Shortcuts.commandPalette)
        #expect(ShortcutGlyphs.string(for: VelaCommandCatalog.Shortcuts.commandPalette) == "⇧⌘P")
        // ⌘P and ⌘K stay Go to Conversation.
        #expect(catalog.goToConversation.shortcut == KeyboardShortcut("p", modifiers: .command))
        #expect(VelaCommandCatalog.Shortcuts.goToConversationAlternate == KeyboardShortcut("k", modifiers: .command))

        let all = catalog.all + [catalog.commandPalette]
        let taking = { (shortcut: KeyboardShortcut) in all.filter { $0.shortcut == shortcut }.map(\.id) }
        #expect(Set(taking(VelaCommandCatalog.Shortcuts.searchMessages)) == ["go.searchMessages"])
        #expect(Set(taking(VelaCommandCatalog.Shortcuts.commandPalette)) == ["view.commandPalette"])
        #if os(macOS)
        #expect(taking(KeyboardShortcut("f", modifiers: .command)) == ["chat.findInConversation"])
        let steps = [catalog.findNext, catalog.findPrevious]
        #expect(steps.map(\.shortcut) == [KeyboardShortcut("g", modifiers: .command), KeyboardShortcut("g", modifiers: [.command, .shift])])
        #expect((all + steps).filter { $0.shortcut?.key == "g" }.count == 2, "nothing else takes ⌘G or ⇧⌘G")
        #else
        #expect(taking(KeyboardShortcut("f", modifiers: .command)).isEmpty)
        #endif
    }

    /// ⇧⌘F opens it on messages, ⇧⌘P on commands with ">" filled in; the
    /// other switches it, and the same one again closes it.
    @Test func theShortcutsOpenSwitchAndCloseIt() {
        let app = AppModel.demo()
        let uiState = UIState()
        let (catalog, themes) = catalog(app, uiState: uiState)
        defer { try? FileManager.default.removeItem(at: themes) }

        catalog.searchMessages.perform()
        #expect(uiState.commandField?.text == "")
        #expect(uiState.commandField?.mode == .messages)
        let first = uiState.commandField?.id

        catalog.commandPalette.perform()
        #expect(uiState.commandField?.text == "> ")
        #expect(uiState.commandField?.mode == .commands)
        #expect(uiState.commandField?.id != first)

        catalog.commandPalette.perform()
        #expect(uiState.commandField == nil)

        catalog.commandPalette.perform()
        catalog.searchMessages.perform()
        #expect(uiState.commandField?.mode == .messages)
        catalog.searchMessages.perform()
        #expect(uiState.commandField == nil)
    }

    /// Closing it gives the message box the keys back. Opened by ⇧⌘P or
    /// ⇧⌘F, a key was pressed, so there's a keyboard whatever GameController
    /// says (in the iOS Simulator it never sees the keys XCUITest types):
    /// the request is one for typing, which doesn't wait for a keyboard to
    /// be seen. Opened another way, it's a plain one, made with a keyboard
    /// attached (always, on the Mac).
    @Test func closingGivesTheMessageBoxTheKeys() {
        let app = AppModel.demo()
        let uiState = UIState()
        let (catalog, themes) = catalog(app, uiState: uiState)
        defer { try? FileManager.default.removeItem(at: themes) }

        for command in [catalog.commandPalette, catalog.searchMessages] {
            command.perform()
            #expect(uiState.commandField?.openedByShortcut == true)
            #expect(uiState.commandField?.openedWithKeyboard == true)
            #expect(uiState.commandField?.wantsKeyboard == true)
            let (focus, typing) = (uiState.focusInputToken, uiState.typingFocusToken)
            CommandField.close(uiState: uiState)
            #expect(uiState.commandField == nil)
            #expect(uiState.focusInputToken == focus &+ 1)
            #expect(uiState.typingFocusToken == typing &+ 1, "as for typing")
        }

        // The shortcut pressed again closes it the same way.
        catalog.commandPalette.perform()
        let typing = uiState.typingFocusToken
        catalog.commandPalette.perform()
        #expect(uiState.commandField == nil)
        #expect(uiState.typingFocusToken == typing &+ 1)

        // Commands… by touch, or the title bar's field.
        CommandField.open(.commands, uiState: uiState)
        #expect(uiState.commandField?.openedByShortcut == false)
        #expect(uiState.commandField?.openedWithKeyboard == CommandFieldModel.keyboardAttached)
        let (focus, typingBefore) = (uiState.focusInputToken, uiState.typingFocusToken)
        CommandField.close(uiState: uiState)
        #expect(uiState.focusInputToken == (CommandFieldModel.keyboardAttached ? focus &+ 1 : focus))
        #expect(uiState.typingFocusToken == typingBefore, "not for typing")
    }

    /// It takes the palette's and Activity's place, and the palette (Go to
    /// Conversation) takes its.
    @Test func itAndThePaletteTakeTurns() {
        let uiState = UIState()
        uiState.commandPalette = .buffers
        uiState.isActivityShown = true
        CommandField.open(.messages, uiState: uiState)
        #expect(uiState.commandPalette == nil)
        #expect(!uiState.isActivityShown)
        #expect(uiState.commandField != nil)

        VelaCommandCatalog.togglePalette(.buffers, uiState: uiState, openWindow: EnvironmentValues().openWindow)
        #expect(uiState.commandPalette == .buffers)
        #expect(uiState.commandField == nil)
    }

    /// Commands… by touch leaves the on-screen keyboard down, as the
    /// palette did; searching, the field takes it.
    @Test func whatTakesTheKeyboard() {
        let uiState = UIState()
        CommandField.open(.messages, uiState: uiState, wantsKeyboard: true)
        #expect(uiState.commandField?.wantsKeyboard == true)
        CommandField.open(.commands, uiState: uiState, wantsKeyboard: false)
        #expect(uiState.commandField?.wantsKeyboard == false)
        // On the Mac a keyboard is always attached.
        #expect(CommandFieldModel(text: "> ").wantsKeyboard == CommandFieldModel.keyboardAttached)
        #expect(CommandFieldModel(text: "").wantsKeyboard)
    }

    /// vela://search, AppleScript's `search` and Spotlight open it with
    /// their words typed, in their conversation or network.
    @Test func searchOpensItWithItsWordsAndScope() {
        let app = AppModel.demo()
        let uiState = UIState()
        let vela = app.sessions.flatMap(\.buffers).first { $0.name == "#vela" }
        AutomationPresenterBridge(uiState: uiState).openSearch(MessageSearchRequest(query: "release", bufferID: vela?.id))
        let model = uiState.commandField
        #expect(model?.text == "release")
        #expect(model?.openingText == "release")
        #expect(model?.mode == .messages)
        #expect(model?.bufferID == vela?.id)
        #expect(model?.searchRequest.query == "release")
        #expect(model?.searchRequest.bufferID == vela?.id)
        #expect(model?.wantsKeyboard == true)
    }

    /// A vela://search link whose words start with ">" searches for them,
    /// ">" and all, in the conversation it names, as 2.0 did: it doesn't
    /// list commands for the rest (with the top one highlighted, for
    /// Return to run). Alfred, Raycast and scripts send such links.
    @Test func aLinksGreaterThanIsSearchedFor() async throws {
        let app = AppModel.demo()
        await app.ready()
        let uiState = UIState()
        let vela = try #require(app.sessions.flatMap(\.buffers).first { $0.name == "#vela" })
        let presenter = AutomationPresenterBridge(uiState: uiState)
        let automation = VelaAutomation(app: app, services: .demo(), presenter: presenter)
        let router = VelaLinkRouter(automation: automation)
        #expect(router.open(try #require(URL(string: "vela://search?q=%3Eimplying&channel=%23vela&network=Libera.Chat"))) == .shown)
        let model = try #require(uiState.commandField)
        #expect(model.mode == .messages)
        #expect(model.searchRequest.query == ">implying")
        #expect(model.searchRequest.bufferID == vela.id)
        #expect(CommandField.hint(for: model.mode, scope: vela.name) == "Messages in #vela · type > for commands and settings")
        withExtendedLifetime(presenter) {}
    }

    /// AppleScript's `search`, likewise: "search \">implying\" in
    /// conversation \"#vela\"" searches #vela for ">implying".
    @Test func aScriptsGreaterThanIsSearchedFor() throws {
        let app = AppModel.demo()
        let uiState = UIState()
        let vela = try #require(app.sessions.flatMap(\.buffers).first { $0.name == "#vela" })
        let presenter = AutomationPresenterBridge(uiState: uiState)
        let automation = VelaAutomation(app: app, services: .demo(), presenter: presenter)
        _ = try ScriptCommandHandler.handle(
            .search, direct: ">implying",
            arguments: [ScriptArgument.scope: ScriptConversation(bufferID: vela.id)],
            automation: automation
        )
        let model = try #require(uiState.commandField)
        #expect(model.mode == .messages)
        #expect(model.searchRequest.query == ">implying")
        #expect(model.searchRequest.bufferID == vela.id)
        withExtendedLifetime(presenter) {}
    }

    /// Opened on words that start with ">", the field searches for them
    /// until that ">" is deleted; then a ">" typed by hand lists commands,
    /// as ever. ⇧⌘F closes it, as it closes any search; ⇧⌘P switches it.
    @Test func aGreaterThanTypedByHandStillListsCommands() {
        let uiState = UIState()
        CommandField.openSearch(MessageSearchRequest(query: ">implying"), uiState: uiState)
        let model = uiState.commandField
        #expect(model?.mode == .messages)
        model?.text = ">implying more"
        #expect(model?.mode == .messages)
        #expect(model?.messageQuery == ">implying more")
        model?.text = "implying"
        #expect(model?.mode == .messages)
        model?.text = ">"
        #expect(model?.mode == .commands)
        model?.text = ">implying"
        #expect(model?.mode == .commands, "once its >'s gone, the search doesn't come back")

        CommandField.openSearch(MessageSearchRequest(query: ">implying"), uiState: uiState)
        CommandField.toggle(.messages, uiState: uiState)
        #expect(uiState.commandField == nil)
        CommandField.openSearch(MessageSearchRequest(query: ">implying"), uiState: uiState)
        CommandField.toggle(.commands, uiState: uiState)
        #expect(uiState.commandField?.text == "> ")
        #expect(uiState.commandField?.mode == .commands)

        // Typed into the field, or opened any other way, ">" lists commands.
        #expect(CommandFieldModel(text: ">implying").mode == .commands)
        #expect(CommandField.toggle(.messages, openMode: nil) == .open(""))
        #expect(CommandField.toggle(.messages, openMode: .messages) == .close)
        #expect(CommandField.toggle(.commands, openMode: .messages) == .open("> "))
    }

    /// Typing after ">" finds commands, settings' switches among them, each
    /// checked while it's on.
    @Test func typingFindsCommandsAndSettings() throws {
        let app = AppModel.demo()
        let uiState = UIState()
        let (catalog, themes) = catalog(app, uiState: uiState)
        defer { try? FileManager.default.removeItem(at: themes) }
        let model = CommandFieldModel(text: "> toggle member list")
        model.commandItems = PaletteSource.commandItems(catalog.all, history: [])
        model.rerankCommands()
        #expect(model.commandRows.first?.id == "view.toggleMemberList")
        #expect(model.selection == 0)

        // Nothing typed after ">": every command, as the palette lists them.
        model.text = "> "
        model.rerankCommands()
        #expect(model.commandRows.count == model.commandItems?.count)

        // A switch: checked while it's on, not while it's off.
        app.settings[.chatShowUnreadMarker] = true
        let on = PaletteSource.commandItems(catalog.all, history: [])
        let onRow = try #require(on.first { $0.id == "chat.toggleNewLine" })
        guard case .command(let onCommand) = onRow.payload else { Issue.record("not a command"); return }
        #expect(onCommand.isChecked == true)
        app.settings[.chatShowUnreadMarker] = false
        let off = PaletteSource.commandItems(catalog.all, history: [])
        let offRow = try #require(off.first { $0.id == onRow.id })
        guard case .command(let offCommand) = offRow.payload else { Issue.record("not a command"); return }
        #expect(offCommand.isChecked == false)
        #expect(CommandPaletteView.accessibilityLabel(for: PaletteRow(item: onRow)).contains(", on"))
    }

    /// ↑ and ↓ go round the ends among commands, as the palette's do, and
    /// stop at them among messages, as search's did.
    @Test func movingThroughTheList() {
        let model = CommandFieldModel(text: "> ")
        model.commandRows = (0..<3).map { index in
            PaletteRow(item: PaletteItem(
                id: "c\(index)", payload: .action(PaletteAction(id: "c\(index)", title: "C\(index)") {}),
                label: FuzzyTarget("C\(index)"), detail: nil, combined: nil, keywords: [], order: index
            ))
        }
        model.move(by: -1, wrapping: true)
        #expect(model.selection == 2)
        model.move(by: 1, wrapping: true)
        #expect(model.selection == 0)

        model.text = "release"
        model.messageResults = (0..<3).map { index in
            MessageSearchResult(
                id: UUID(), bufferID: BufferID(networkID: UUID(), foldedName: "#vela"), bufferName: "#vela",
                networkName: "Libera.Chat", nick: "nadia", text: "release \(index)", time: .now
            )
        }
        model.selection = 0
        model.move(by: -1, wrapping: false)
        #expect(model.selection == 0)
        model.move(by: 10, wrapping: false)
        #expect(model.selection == 2)
        #expect(model.rowCount == 3)
    }

    @Test func demoArguments() {
        #expect(DemoArguments.commandFieldText(from: ["--demo", "--command-field", "> unread"]) == "> unread")
        #expect(DemoArguments.commandFieldText(from: ["--demo"]) == nil)
        #expect(DemoArguments.commandPalette(from: ["--palette", "commands"]) == .commands)
    }
}
