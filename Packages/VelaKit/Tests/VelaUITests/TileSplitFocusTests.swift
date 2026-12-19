// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppKit
import SwiftUI
import Testing
@testable import VelaCore
import VelaStore
import VelaTestKit
import VelaTheme
@testable import VelaUI

/// Split Right (⌘D) and Split Down (⇧⌘D), pressed as a person presses
/// them, with the keyboard in a conversation's message box: the new, empty
/// tile's search field takes the keyboard, what's typed lands there and
/// nowhere else, and Return never sends it to the conversation the
/// keyboard came from. From one conversation (the first split, which
/// keeps its tile for the first tile), and from two tiles to three.
extension LinkSelectionTests.TileHostedTests {
    /// The keys and the command they press: the menu bar's Tiles menu.
    enum SplitKey: String, CaseIterable, CustomTestStringConvertible {
        case splitRight
        case splitDown

        var testDescription: String { self == .splitRight ? "⌘D" : "⇧⌘D" }
    }

    /// The window with `names` on screen: one conversation, or each in a
    /// tile (the last one active), its message box with the keyboard.
    private func hostWithKeyboardInMessageBox(_ names: [String]) async throws -> KeyboardHostedWindow {
        let hosted = try await KeyboardHostedWindow.show(size: CGSize(width: 1400, height: 800), configure: { app in
            let session = app.sessions.first { $0.displayName == "Libera.Chat" }!
            let buffers = names.map { session.buffer(named: $0)! }
            app.select(buffers[0])
            for buffer in buffers.dropFirst() { app.split(.trailing, showing: buffer) }
        }, actsAsKey: true)
        try await hosted.settle()
        let last = try #require(names.last)
        hosted.uiState.focusInput()
        let focused = await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(30)) {
            (hosted.window.firstResponder as? ComposerNSTextView)?.accessibilityLabel() == "Message \(last)"
        }
        #expect(focused, "\(last)'s message box has the keyboard to begin with")
        // And the request is answered: none is left for later.
        try await hosted.settle()
        return hosted
    }

    /// `key` as the keyboard sends it: offered to the window's views, then
    /// to the menu bar, whose Tiles menu has Split Right and Split Down
    /// with the catalog's shortcuts and actions, as `VelaCommands` makes it.
    private func press(_ key: SplitKey, in hosted: KeyboardHostedWindow, layOut: Bool = true) throws {
        let catalog = VelaCommandCatalog.forTests(app: hosted.app, uiState: hosted.uiState)
        let command = key == .splitRight ? catalog.splitRight : catalog.splitDown
        #expect(command.isEnabled)
        let menu = NSMenu(title: "Tiles")
        let target = MenuTarget()
        for command in [catalog.splitRight, catalog.splitDown] {
            let item = NSMenuItem(title: command.title, action: #selector(MenuTarget.runCommand(_:)), keyEquivalent: "d")
            item.keyEquivalentModifierMask = command.shortcut?.modifiers.contains(.shift) == true ? [.command, .shift] : .command
            item.representedObject = MenuAction(command.perform)
            item.target = target
            item.isEnabled = command.isEnabled
            menu.addItem(item)
        }
        let shift = key == .splitDown
        let event = try #require(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: shift ? [.command, .shift] : .command,
            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: hosted.window.windowNumber,
            context: nil, characters: shift ? "D" : "d", charactersIgnoringModifiers: "d",
            isARepeat: false, keyCode: 2
        ))
        if !hosted.window.performKeyEquivalent(with: event) {
            #expect(menu.performKeyEquivalent(with: event), "the Tiles menu took \(key.testDescription)")
        }
        // The display cycle that ends the key's turn, as for a window on
        // screen: it lays the window out, and SwiftUI updates the tiles
        // there (an offscreen window waits for SwiftUI's own update).
        if layOut { hosted.window.contentView?.layoutSubtreeIfNeeded() }
    }

    /// The window's message box for `name`.
    private func messageBox(_ name: String, in hosted: KeyboardHostedWindow) -> ComposerNSTextView? {
        KeyboardHostedWindow.findAll(in: hosted.host) {
            ($0 as? ComposerNSTextView)?.accessibilityLabel() == "Message \(name)"
        }.first as? ComposerNSTextView
    }

    /// The empty tile's search field, with the keyboard.
    private func searchFieldHasKeyboard(_ hosted: KeyboardHostedWindow) -> Bool {
        guard let editor = hosted.window.firstResponder as? NSTextView, editor.isFieldEditor,
              let field = editor.delegate as? NSTextField
        else { return false }
        return field.placeholderString == "Search conversations by name"
            || field.accessibilityLabel() == "Choose a conversation for this tile"
            || field.placeholderAttributedString?.string == "Search conversations by name"
    }

    /// After a split from `from`'s message box: the new tile is active and
    /// empty, its field has the keyboard, typing lands there (`from`'s box
    /// stays empty), and Return opens the match in the new tile without
    /// sending anything to `from`.
    private func expectKeyboardInNewTile(_ hosted: KeyboardHostedWindow, tiles: Int, from name: String) async throws {
        let session = try hosted.session("Libera.Chat")
        let from = try #require(session.buffer(named: name))
        #expect(session.connectionState == .connected && from.isJoined, "Return in \(name)'s message box would send")
        let new = hosted.app.activeTileID
        #expect(hosted.app.tileGroup?.layout.count == tiles)
        #expect(hosted.app.tileGroup?.layout.tile(new)?.bufferID == nil, "a new, empty tile, active")
        let focused = await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(30)) { searchFieldHasKeyboard(hosted) }
        #expect(focused, "the new tile's search field has the keyboard, not \(String(describing: hosted.window.firstResponder))")
        // Which F6 goes on from: reported on the next turn.
        let reported = await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(30)) { hosted.uiState.focusedTile == new }
        #expect(reported, "the window knows the new tile has the keyboard")

        let typed = "swi"
        try await hosted.press(.text(typed))
        let editor = hosted.window.firstResponder as? NSTextView
        #expect(editor?.isFieldEditor == true && editor?.string == typed, "typing went to the search field")
        #expect(messageBox(name, in: hosted)?.string.isEmpty == true, "\(name)'s message box has nothing in it")
        #expect(hosted.app.activeTileID == new, "typing didn't move the active tile")

        try await hosted.press(.return)
        let opened = await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(30)) {
            hosted.app.tileGroup?.layout.tile(new)?.bufferID?.foldedName == "#swift"
        }
        #expect(opened, "Return opened #swift in the new tile")
        let swiftHasKeyboard = await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(30)) {
            (hosted.window.firstResponder as? ComposerNSTextView)?.accessibilityLabel() == "Message #swift"
        }
        #expect(swiftHasKeyboard, "and its message box has the keyboard")
        try await hosted.settle()
        #expect(!from.lines.contains { $0.isSelf && $0.text.contains(typed) }, "nothing was sent to \(name)")
        #expect(!InputHistoryStore.shared.entries(for: from.id).contains(typed))
    }

    @Test(arguments: SplitKey.allCases)
    func theFirstSplitPutsTheKeyboardInTheNewTile(_ key: SplitKey) async throws {
        let hosted = try await hostWithKeyboardInMessageBox(["#vela"])
        defer { hosted.close() }
        #expect(hosted.app.tileGroup == nil, "one conversation, no tiles")
        try press(key, in: hosted)
        try await expectKeyboardInNewTile(hosted, tiles: 2, from: "#vela")
    }

    /// Keys typed in the same turn as ⌘D, before the new tile's field is
    /// in the window, and Return: the message box the keyboard came from
    /// still has it, but none of it goes in, and nothing is sent. Then the
    /// field has the keyboard.
    @Test(arguments: [["#vela"], ["#vela", "#macdev"]])
    func keysTypedAsTheTileOpensStayOutOfTheMessageBox(_ names: [String]) async throws {
        let hosted = try await hostWithKeyboardInMessageBox(names)
        defer { hosted.close() }
        let name = try #require(names.last)
        let beeps = BeepCount()
        defer { beeps.stop() }
        try press(.splitRight, in: hosted, layOut: false)
        hosted.typeAtOnce("hey\r")
        #expect(beeps.count == 4, "each key dropped, with a beep: the field isn't there yet")
        hosted.window.contentView?.layoutSubtreeIfNeeded()
        try await hosted.settle()
        #expect(messageBox(name, in: hosted)?.string.isEmpty == true, "\(name)'s message box has nothing in it")
        let from = try #require(try hosted.session("Libera.Chat").buffer(named: name))
        #expect(!from.lines.contains { $0.isSelf && $0.text.contains("hey") }, "nothing was sent to \(name)")
        try await expectKeyboardInNewTile(hosted, tiles: names.count + 1, from: name)
    }

    /// The empty tile's field lets go of the keyboard: typing and Return
    /// still go to no other tile's message box, and nothing is sent.
    @Test func typingAfterTheFieldLetsGoStaysOutOfOtherTiles() async throws {
        let hosted = try await hostWithKeyboardInMessageBox(["#vela", "#macdev"])
        defer { hosted.close() }
        try press(.splitRight, in: hosted)
        let new = hosted.app.activeTileID
        let focused = await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(30)) { searchFieldHasKeyboard(hosted) }
        #expect(focused, "the new tile's search field has the keyboard")
        hosted.window.makeFirstResponder(nil)
        try await hosted.press(.text("hey"))
        try await hosted.press(.return)
        let session = try hosted.session("Libera.Chat")
        for name in ["#vela", "#macdev"] {
            #expect(messageBox(name, in: hosted)?.string.isEmpty == true, "\(name)'s message box has nothing in it")
            let buffer = try #require(session.buffer(named: name))
            #expect(!buffer.lines.contains { $0.isSelf && $0.text.contains("hey") }, "nothing was sent to \(name)")
        }
        #expect(hosted.app.activeTileID == new, "the empty tile is still the active one")
    }

    @Test(arguments: SplitKey.allCases)
    func aThirdTilePutsTheKeyboardInTheNewTile(_ key: SplitKey) async throws {
        let hosted = try await hostWithKeyboardInMessageBox(["#vela", "#macdev"])
        defer { hosted.close() }
        #expect(hosted.app.tileGroup?.layout.count == 2)
        try press(key, in: hosted)
        try await expectKeyboardInNewTile(hosted, tiles: 3, from: "#macdev")
    }
}

// MARK: The typing gate, in use

extension LinkSelectionTests.TileHostedTests {
    /// The tile showing `name`.
    private func tile(_ name: String, in hosted: KeyboardHostedWindow) throws -> TileID {
        let buffer = try #require(try hosted.session("Libera.Chat").buffer(named: name))
        return try #require(hosted.app.tileGroup?.layout.tile(showing: buffer.id)?.id)
    }

    /// A click in another tile's message box makes that tile the active
    /// one: the first key, straight after, lands there.
    @Test func aClickInAnotherTilesMessageBoxTakesTheFirstKey() async throws {
        let hosted = try await hostWithKeyboardInMessageBox(["#vela", "#swift"])
        defer { hosted.close() }
        let beeps = BeepCount()
        defer { beeps.stop() }
        try await hosted.click("Message #vela")
        hosted.typeAtOnce("hi")
        #expect(messageBox("#vela", in: hosted)?.string == "hi")
        #expect(messageBox("#swift", in: hosted)?.string.isEmpty == true)
        #expect(hosted.app.activeTileID == (try tile("#vela", in: hosted)))
        #expect(beeps.count == 0)
    }

    /// ⌘[ (or a click on another tile's header, which leaves the keys
    /// where they were), then typing in the same moment, before the
    /// keyboard has moved: every key goes to the active tile's box.
    @Test(arguments: [true, false])
    func keysJustAfterSwitchingTilesGoToTheActiveOne(_ byCommand: Bool) async throws {
        let hosted = try await hostWithKeyboardInMessageBox(["#vela", "#swift"])
        defer { hosted.close() }
        let beeps = BeepCount()
        defer { beeps.stop() }
        let vela = try tile("#vela", in: hosted)
        if byCommand {
            let command = VelaCommandCatalog.forTests(app: hosted.app, uiState: hosted.uiState).previousTile
            command.perform()
        } else {
            hosted.app.activateTile(vela)
        }
        #expect(hosted.app.activeTileID == vela)
        hosted.typeAtOnce("hi")
        #expect(messageBox("#vela", in: hosted)?.string == "hi", "nothing dropped")
        #expect(messageBox("#swift", in: hosted)?.string.isEmpty == true)
        #expect((hosted.window.firstResponder as? ComposerNSTextView)?.accessibilityLabel() == "Message #vela")
        #expect(beeps.count == 0)
        try await hosted.settle()
        #expect((hosted.window.firstResponder as? ComposerNSTextView)?.accessibilityLabel() == "Message #vela")
    }

    /// VoiceOver (or Tab) putting the keyboard in another tile's message
    /// box: typing there makes its tile the active one, and goes in.
    @Test func typingWhereVoiceOverMovedTheKeyboardMakesThatTileActive() async throws {
        let hosted = try await hostWithKeyboardInMessageBox(["#vela", "#swift"])
        defer { hosted.close() }
        let box = try #require(messageBox("#vela", in: hosted))
        hosted.window.makeFirstResponder(box)
        hosted.typeAtOnce("hi")
        #expect(box.string == "hi")
        #expect(hosted.app.activeTileID == (try tile("#vela", in: hosted)))
        #expect(messageBox("#swift", in: hosted)?.string.isEmpty == true)
    }

    /// Text being composed (an input method's marked text) in the active
    /// tile's box: the next key goes in, as ever.
    @Test func composingInTheActiveTilesBoxIsNeverHeldUp() async throws {
        let hosted = try await hostWithKeyboardInMessageBox(["#vela", "#swift"])
        defer { hosted.close() }
        let box = try #require(messageBox("#swift", in: hosted))
        box.setMarkedText("にほ", selectedRange: NSRange(location: 2, length: 0), replacementRange: NSRange(location: NSNotFound, length: 0))
        #expect(box.hasMarkedText())
        box.insertText("日本", replacementRange: NSRange(location: NSNotFound, length: 0))
        hosted.typeAtOnce("a")
        #expect(box.string == "日本a")
    }

    /// ⇧F6 from the empty tile's field to #swift's message box, then F6
    /// back and typing in the same moment: the keys go to the field.
    @Test func f6IntoTheEmptyTileTakesTheKeysStraightAway() async throws {
        let hosted = try await hostWithKeyboardInMessageBox(["#vela", "#swift"])
        defer { hosted.close() }
        try press(.splitRight, in: hosted)
        let new = hosted.app.activeTileID
        #expect(await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(30)) { searchFieldHasKeyboard(hosted) })
        // Reported on the next turn, and where F6 goes on from.
        #expect(await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(30)) { hosted.uiState.focusedTile == new })
        let catalog = VelaCommandCatalog.forTests(app: hosted.app, uiState: hosted.uiState)
        catalog.previousArea.perform()
        let inSwift = await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(30)) {
            (hosted.window.firstResponder as? ComposerNSTextView)?.accessibilityLabel() == "Message #swift"
        }
        #expect(inSwift, "⇧F6 went back to #swift's message box")
        try await hosted.settle()
        let beeps = BeepCount()
        defer { beeps.stop() }
        catalog.nextArea.perform()
        #expect(hosted.app.activeTileID == new)
        hosted.typeAtOnce("mac")
        #expect(searchFieldHasKeyboard(hosted))
        #expect((hosted.window.firstResponder as? NSTextView)?.string == "mac", "every key went to the field")
        #expect(messageBox("#swift", in: hosted)?.string.isEmpty == true)
        #expect(beeps.count == 0)
    }

    /// Return straight after the last letter, before the list has caught
    /// up: it opens what matches what was typed, or with no match, nothing.
    @Test func aQuickReturnOpensWhatMatchesWhatWasTyped() async throws {
        let hosted = try await hostWithKeyboardInMessageBox(["#vela"])
        defer { hosted.close() }
        try press(.splitRight, in: hosted)
        let new = hosted.app.activeTileID
        #expect(await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(30)) { searchFieldHasKeyboard(hosted) })
        hosted.typeAtOnce("hey\r")
        try await hosted.settle()
        #expect(hosted.app.tileGroup?.layout.tile(new)?.bufferID == nil, "nothing matches \"hey\": the tile stays empty")
        #expect(searchFieldHasKeyboard(hosted))
        (hosted.window.firstResponder as? NSTextView)?.selectAll(nil)
        hosted.typeAtOnce("mac\r")
        let opened = await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(30)) {
            hosted.app.tileGroup?.layout.tile(new)?.bufferID?.foldedName == "#macdev"
        }
        #expect(opened, "Return opened #macdev, what \"mac\" matches")
    }

    /// The empty tile's field let go of the keyboard: ⌘L puts it back
    /// there, and typing lands there.
    @Test func focusMessageBoxPutsTheKeysBackInTheEmptyTilesField() async throws {
        let hosted = try await hostWithKeyboardInMessageBox(["#vela", "#swift"])
        defer { hosted.close() }
        try press(.splitRight, in: hosted)
        #expect(await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(30)) { searchFieldHasKeyboard(hosted) })
        let catalog = VelaCommandCatalog.forTests(app: hosted.app, uiState: hosted.uiState)
        hosted.window.makeFirstResponder(nil)
        try await hosted.settle()
        catalog.focusInput.perform()
        let back = await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(30)) { searchFieldHasKeyboard(hosted) }
        #expect(back, "⌘L put it back in the field")
        try await hosted.press(.text("mac"))
        #expect((hosted.window.firstResponder as? NSTextView)?.string == "mac")
        for name in ["#vela", "#swift"] {
            #expect(messageBox(name, in: hosted)?.string.isEmpty == true)
        }
    }
}

/// Counts beeps (`Beep.sound`) until `stop()`.
@MainActor
private final class BeepCount {
    private(set) var count = 0
    private let sound = Beep.sound

    init() {
        Beep.sound = { [weak self] in self?.count += 1 }
    }

    func stop() { Beep.sound = sound }
}

/// A menu item's action: a catalog command's.
@MainActor
private final class MenuAction: NSObject {
    let perform: () -> Void
    init(_ perform: @escaping () -> Void) { self.perform = perform }
}

@MainActor
private final class MenuTarget: NSObject {
    @objc func runCommand(_ sender: NSMenuItem) {
        (sender.representedObject as? MenuAction)?.perform()
    }
}
