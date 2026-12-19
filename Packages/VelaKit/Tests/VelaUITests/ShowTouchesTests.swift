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

    @Test func theLookComesFromTheArguments() {
        #expect(TouchLook.argument == "--touch-look")
        #expect(TouchLook(arguments: ["Vela", "--show-touches"]) == .a)
        #expect(TouchLook(arguments: ["Vela", "--show-touches", "--touch-look", "b"]) == .b)
        #expect(TouchLook(arguments: ["Vela", "--touch-look", "C", "--demo"]) == .c)
        #expect(TouchLook(arguments: ["Vela", "--touch-look", "z"]) == .a)
        #expect(TouchLook(arguments: ["Vela", "--touch-look"]) == .a)
    }

    /// a is the look the overlay first had; b is as it was asked for.
    @Test func eachLookDrawsItsMark() throws {
        let a = TouchLook.a.style
        #expect(a.fill.alpha == 0.72 && a.ring.alpha == 0.55 && a.ringWidth == 2.5 && a.dot == nil)
        let b = TouchLook.b.style
        #expect(b.fill.components?.first == 1 && b.fill.alpha == 0.45)
        #expect(b.ring.components?.first == 0 && b.ring.alpha == 0.6 && b.ringWidth == 2 && b.shadow == 0)
        for look in TouchLook.allCases {
            let canvas = ShowTouchesCanvas(scale: 2, look: look, color: .plain)
            canvas.beginMark(1, at: CGPoint(x: 10, y: 20), diameter: 44)
            let mark = try #require(canvas.layer.sublayers?.first { $0.cornerRadius == 22 })
            #expect(mark.borderWidth == look.style.ringWidth)
            #expect(mark.backgroundColor?.alpha == look.style.fill.alpha)
            #expect((mark.sublayers ?? []).count == (look.style.dot == nil ? 0 : 1))
            canvas.endMark(1)
            #expect(canvas.markCount == 0)
        }
    }

    @Test func theColorComesFromTheArguments() {
        #expect(TouchColor.argument == "--touch-color")
        #expect(TouchColor(arguments: ["Vela", "--show-touches", "--touch-look", "c"]) == .plain)
        #expect(TouchColor(arguments: ["Vela", "--touch-look", "c", "--touch-color", "rim"]) == .rim)
        #expect(TouchColor(arguments: ["Vela", "--touch-color", "Dot", "--demo"]) == .dot)
        #expect(TouchColor(arguments: ["Vela", "--touch-color", "ripple"]) == .ripple)
        #expect(TouchColor(arguments: ["Vela", "--touch-color", "blue"]) == .plain)
        #expect(TouchColor(arguments: ["Vela", "--touch-color"]) == .plain)
    }

    /// Yellow, red, purple, green and orange, in turn, and round again.
    @Test func touchesTakeTheColorsInTurn() throws {
        #expect(TouchColor.sequence == [TouchColor.yellow, TouchColor.red, TouchColor.purple, TouchColor.green, TouchColor.orange])
        let canvas = ShowTouchesCanvas(scale: 2, look: .c, color: .dot)
        var dots: [CGColor] = []
        for id in 1...6 {
            canvas.beginMark(id, at: CGPoint(x: 40, y: 40), diameter: 44)
            let mark = try #require(canvas.layer.sublayers?.last { $0.cornerRadius == 22 })
            let dot = try #require(mark.sublayers?.first)
            #expect(dot.bounds.width == TouchColor.dotDiameter && dot.borderWidth == TouchColor.dotEdge)
            #expect(dot.borderColor == TouchLook.c.style.ring)
            dots.append(try #require(dot.backgroundColor))
            canvas.endMark(id)
        }
        #expect(dots == TouchColor.sequence + [TouchColor.yellow])
        #expect(canvas.turn == 6)
    }

    @Test func theRimIsARainbowInsideTheRing() throws {
        let canvas = ShowTouchesCanvas(scale: 2, look: .c, color: .rim)
        canvas.beginMark(1, at: CGPoint(x: 40, y: 40), diameter: 44)
        let mark = try #require(canvas.layer.sublayers?.first { $0.cornerRadius == 22 })
        let rim = try #require(mark.sublayers?.compactMap { $0 as? CAGradientLayer }.first)
        #expect(rim.type == .conic)
        #expect(rim.colors?.count == TouchColor.rimColors.count)
        #expect(rim.locations?.first?.doubleValue == 0 && rim.locations?.last?.doubleValue == 1)
        let band = try #require(rim.mask as? CAShapeLayer)
        #expect(band.lineWidth == TouchColor.rimWidth)
        // The white dot stays as it is.
        let dot = try #require(mark.sublayers?.first { !($0 is CAGradientLayer) })
        #expect(dot.backgroundColor == TouchLook.c.style.ring && dot.bounds.width == 8)
        canvas.endMark(1)
    }

    @Test func aRippleSpreadsInTheMarksColor() throws {
        let canvas = ShowTouchesCanvas(scale: 2, look: .c, color: .ripple)
        canvas.beginMark(1, at: CGPoint(x: 40, y: 40), diameter: 44)
        canvas.beginMark(2, at: CGPoint(x: 90, y: 40), diameter: 44)
        // Nothing colored while the finger is down.
        #expect(canvas.layer.sublayers?.contains { $0.borderColor == TouchColor.red } == false)
        canvas.endMark(2)
        let ring = try #require(canvas.layer.sublayers?.first { $0.borderColor == TouchColor.red })
        #expect(ring.position == CGPoint(x: 90, y: 40))
        #expect(ring.borderWidth == TouchColor.rippleWidth)
        #expect(ring.animation(forKey: "ripple") != nil)
        canvas.endMark(1)
        #expect(canvas.layer.sublayers?.contains { $0.borderColor == TouchColor.yellow } == true)
        #expect(canvas.markCount == 0)
    }

    /// Plain, the look is as it was: a white dot, no rim, no ripple.
    @Test func plainAddsNoColor() throws {
        let canvas = ShowTouchesCanvas(scale: 2, look: .c, color: .plain)
        canvas.beginMark(1, at: CGPoint(x: 40, y: 40), diameter: 44)
        let mark = try #require(canvas.layer.sublayers?.first { $0.cornerRadius == 22 })
        #expect(mark.sublayers?.count == 1)
        #expect(mark.sublayers?.first?.backgroundColor == TouchLook.c.style.ring)
        let before = canvas.layer.sublayers?.count
        canvas.endMark(1)
        #expect(canvas.layer.sublayers?.count == before)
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
