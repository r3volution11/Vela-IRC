// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

// `--show-touches` exists only in Debug builds, and so do its tests.
#if DEBUG

import AppKit
import Testing
@testable import VelaUI

@MainActor
@Suite("Developer tools: show touches")
struct ShowTouchesTests {
    private typealias Key = KeyCaption.Key

    @Test func shortcutsAreWrittenAsAppleWritesThem() {
        var caption = KeyCaption()
        caption.press(.character("d"), modifiers: .command)
        #expect(caption.text == "⌘D")
        caption.clear()
        caption.press(.character("1"), modifiers: [.command, .option])
        #expect(caption.text == "⌥⌘1")
        caption.clear()
        caption.press(.character("p"), modifiers: [.shift, .command, .control])
        #expect(caption.text == "⌃⇧⌘P")
        caption.clear()
        caption.press(.named("Return"), modifiers: [])
        caption.press(.named("Tab"), modifiers: .shift)
        #expect(caption.text == "Return  ⇧Tab")
    }

    @Test func typedTextReadsAsText() {
        var caption = KeyCaption()
        for character in "Hi" { caption.press(.character(String(character)), modifiers: character.isUppercase ? .shift : []) }
        caption.press(.named("Space"), modifiers: [])
        for character in "all" { caption.press(.character(String(character)), modifiers: []) }
        caption.press(.named("Return"), modifiers: [])
        #expect(caption.text == "Hi all  Return")
        // Space on its own, not after typing, is named.
        caption.clear()
        caption.press(.named("Space"), modifiers: [])
        #expect(caption.text == "Space")
        // A shortcut ends the typing; what's typed next starts afresh.
        caption.clear()
        caption.press(.character("a"), modifiers: [])
        caption.press(.character("z"), modifiers: .command)
        caption.press(.character("b"), modifiers: [])
        #expect(caption.text == "a  ⌘Z  b")
    }

    @Test func modifiersShowWhileHeldAlone() {
        var caption = KeyCaption()
        caption.modifiersChanged(to: .command)
        #expect(caption.text == "⌘")
        #expect(caption.holdsModifiersAlone)
        caption.modifiersChanged(to: [.command, .option])
        #expect(caption.text == "⌥⌘")
        caption.press(.character("1"), modifiers: [.command, .option])
        #expect(caption.text == "⌥⌘1")
        #expect(!caption.holdsModifiersAlone)
        caption.modifiersChanged(to: [])
        #expect(caption.text == "⌥⌘1")
        // Shift alone is how capitals are typed: never shown on its own.
        caption.clear()
        caption.modifiersChanged(to: .shift)
        #expect(caption.text.isEmpty)
        #expect(!caption.holdsModifiersAlone)
    }

    @Test func theOldestKeysGoFirstWhenItsLong() {
        var caption = KeyCaption()
        for _ in 0..<12 { caption.press(.character("k"), modifiers: .command) }
        #expect(caption.text.count <= KeyCaption.maxLength)
        #expect(caption.text.hasSuffix("⌘K  ⌘K"))
        caption.clear()
        let long = "the quick brown fox jumps over the lazy dog"
        for character in long { caption.press(.character(String(character)), modifiers: []) }
        #expect(caption.text.count == KeyCaption.maxLength)
        #expect(caption.text == "…" + long.suffix(KeyCaption.maxLength - 1))
    }

    @Test func keysWithNamesAndKeysThatTypeNothing() {
        #expect(KeyCaption.name(hidUsage: 0x28) == "Return")
        #expect(KeyCaption.name(hidUsage: 0x2C) == "Space")
        #expect(KeyCaption.name(hidUsage: 0x50) == "←")
        #expect(KeyCaption.name(hidUsage: 0x3A) == "F1")
        #expect(KeyCaption.name(hidUsage: 0x45) == "F12")
        #expect(KeyCaption.name(hidUsage: 0x07) == nil)  // d
        // ⌘. reaches UIKit as Esc, named "UIKeyInputEscape": the period key's own.
        #expect(KeyCaption.character(hidUsage: 0x37) == ".")
        #expect(KeyCaption.character(hidUsage: 0x04) == "a")
        #expect(KeyCaption.character(hidUsage: 0x1D) == "z")
        #expect(KeyCaption.character(hidUsage: 0x1E) == "1")
        #expect(KeyCaption.character(hidUsage: 0x27) == "0")
        #expect(KeyCaption.modifier(hidUsage: 0xE3) == .command)
        #expect(KeyCaption.modifier(hidUsage: 0xE6) == .option)
        #expect(KeyCaption.name(macKeyCode: 36) == "Return")
        #expect(KeyCaption.name(macKeyCode: 53) == "Esc")
        #expect(KeyCaption.name(macKeyCode: 2) == nil)  // d
        // An arrow's private-use character, or a control character, is no text.
        #expect(KeyCaption.key(named: nil, characters: "\u{F700}", baseCharacters: "\u{F700}", modifiers: []) == nil)
        #expect(KeyCaption.key(named: nil, characters: "\u{1B}", baseCharacters: "\u{1B}", modifiers: []) == nil)
    }

    /// The Mac's key events: a shortcut by its key's own character, typing
    /// by the one Shift makes.
    @Test func macKeyEvents() throws {
        func event(_ characters: String, _ base: String, code: UInt16, _ flags: NSEvent.ModifierFlags) throws -> NSEvent {
            try #require(NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0, windowNumber: 0, context: nil,
                characters: characters, charactersIgnoringModifiers: base, isARepeat: false, keyCode: code
            ))
        }
        let commandD = try #require(ShowTouchesAppKit.captionKey(for: event("d", "d", code: 2, .command)))
        #expect(KeyCaption.label(for: commandD.key, modifiers: commandD.modifiers) == "⌘D")
        let optionCommand1 = try #require(ShowTouchesAppKit.captionKey(for: event("¡", "1", code: 18, [.option, .command])))
        #expect(KeyCaption.label(for: optionCommand1.key, modifiers: optionCommand1.modifiers) == "⌥⌘1")
        let returnKey = try #require(ShowTouchesAppKit.captionKey(for: event("\r", "\r", code: 36, [])))
        #expect(returnKey.key == .named("Return"))
        let capitalA = try #require(ShowTouchesAppKit.captionKey(for: event("A", "A", code: 0, .shift)))
        #expect(capitalA.key == .character("A"))
        let arrow = try #require(ShowTouchesAppKit.captionKey(for: event("\u{F702}", "\u{F702}", code: 123, [.function, .numericPad])))
        #expect(arrow.key == .named("←"))
        #expect(arrow.modifiers.isEmpty)
    }

    @Test func marksComeAndGo() async throws {
        let canvas = ShowTouchesCanvas(scale: 2)
        canvas.beginMark(1, at: CGPoint(x: 10, y: 20), diameter: 40)
        canvas.beginMark(2, at: CGPoint(x: 50, y: 60), diameter: 40)
        #expect(canvas.markCount == 2)
        canvas.moveMark(1, to: CGPoint(x: 30, y: 40))
        canvas.endMark(1)
        #expect(canvas.markCount == 1)
        canvas.endMark(2)
        #expect(canvas.markCount == 0)
        canvas.setCaption("⌘D", corner: CGPoint(x: 14, y: 300))
        #expect(canvas.captionShown == "⌘D")
        canvas.hideCaption()
        #expect(canvas.captionShown.isEmpty)
    }

    /// The one look: a dark disc in a bold white ring, a dark halo, a white
    /// dot at the point, and a rainbow band just inside the ring.
    @Test func aMarkIsAWhiteRingWithARainbowInside() throws {
        let canvas = ShowTouchesCanvas(scale: 2)
        canvas.beginMark(1, at: CGPoint(x: 40, y: 40), diameter: 44)
        let mark = try #require(canvas.layer.sublayers?.first { $0.cornerRadius == 22 })
        #expect(mark.position == CGPoint(x: 40, y: 40))
        #expect(mark.borderColor == TouchMark.ring && mark.borderWidth == TouchMark.ringWidth)
        #expect(mark.backgroundColor == TouchMark.fill)
        #expect(mark.shadowColor == TouchMark.halo && mark.shadowOffset == .zero)
        #expect(mark.sublayers?.count == 2)
        let rim = try #require(mark.sublayers?.compactMap { $0 as? CAGradientLayer }.first)
        #expect(rim.type == .conic)
        #expect(rim.colors?.count == TouchMark.rimColors.count)
        #expect(rim.locations?.first?.doubleValue == 0 && rim.locations?.last?.doubleValue == 1)
        let band = try #require(rim.mask as? CAShapeLayer)
        #expect(band.lineWidth == TouchMark.rimWidth)
        // Just inside the white ring: the band's outer edge meets the ring's inner one.
        let bandOuter = try #require(band.path?.boundingBox).insetBy(dx: -TouchMark.rimWidth / 2, dy: -TouchMark.rimWidth / 2)
        #expect(bandOuter == mark.bounds.insetBy(dx: TouchMark.ringWidth, dy: TouchMark.ringWidth))
        let dot = try #require(mark.sublayers?.first { !($0 is CAGradientLayer) })
        #expect(dot.backgroundColor == TouchMark.ring && dot.bounds.width == TouchMark.dotDiameter)
        #expect(dot.position == CGPoint(x: 22, y: 22))
        canvas.endMark(1)
        #expect(canvas.markCount == 0)
    }

    /// Mostly yellow, orange, red, purple and green, as a rainbow goes,
    /// with a sliver of blue, and round to yellow again.
    @Test func theRainbowsColors() {
        let colors = TouchMark.rimColors.map(\.color)
        #expect(colors.first == TouchMark.yellow && colors.last == TouchMark.yellow)
        var order: [CGColor] = []
        for color in colors where order.last != color { order.append(color) }
        #expect(order == [TouchMark.yellow, TouchMark.orange, TouchMark.red, TouchMark.purple, TouchMark.blue, TouchMark.green, TouchMark.yellow])
        #expect(TouchMark.rimColors.map(\.at) == TouchMark.rimColors.map(\.at).sorted())
        #expect(TouchMark.rimColors.filter { $0.color == TouchMark.blue }.count == 1)
    }

    /// It stays while the finger or the button is down, and follows it.
    @Test func aMarkStaysWhileDown() throws {
        let canvas = ShowTouchesCanvas(scale: 2)
        canvas.beginMark(1, at: CGPoint(x: 40, y: 40), diameter: 44)
        canvas.moveMark(1, to: CGPoint(x: 120, y: 80))
        let mark = try #require(canvas.layer.sublayers?.first { $0.cornerRadius == 22 })
        #expect(mark.position == CGPoint(x: 120, y: 80))
        #expect(mark.opacity == 1)
        // A second begin for the same id replaces it rather than adding one.
        canvas.beginMark(1, at: CGPoint(x: 10, y: 10), diameter: 44)
        #expect(canvas.markCount == 1)
        #expect(canvas.layer.sublayers?.filter { $0.cornerRadius == 22 }.count == 1)
        canvas.endMark(1)
        #expect(canvas.markCount == 0)
    }

    /// Release builds have none of it, and Debug builds only with the
    /// argument.
    @Test func onlyWithTheArgument() {
        #expect(ShowTouches.argument == "--show-touches")
        ShowTouches.installIfAsked(arguments: ["Vela", "--demo"])
        #expect(ShowTouchesAppKit.shared == nil)
    }
}

#endif
