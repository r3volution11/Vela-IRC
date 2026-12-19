// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

#if DEBUG

import CoreText
import Foundation
import QuartzCore
#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// `--show-touches`, for Vela Dev only: draws what a screen recording
/// doesn't show by itself, for clips of a feature at work.
///
/// - On iPhone and iPad, a circle under each finger, following it as it
///   drags and fading as it lifts: real touches and XCUITest's alike
///   (`ShowTouchesUIKit`).
/// - On the Mac, a ring at the pointer while a mouse button is down
///   (`ShowTouchesAppKit`).
/// - On both, a caption at the bottom left with the keys as they're
///   pressed, and for a moment after: "⌘D", "⌥⌘1", "Return", and typed
///   text as it reads (`KeyCaption`).
///
/// It draws in a window of its own above Vela's, which takes no touch,
/// click or key and never the focus. Like the rest of DevTools, none of it
/// is in release builds. See CONTRIBUTING.md, "Developer tools".
///
/// `--touch-look a|b|c` picks how touches and clicks are drawn
/// (`TouchLook`), while one is being chosen; a is the default. With c,
/// `--touch-color rim|dot|ripple` adds a little color (`TouchColor`).
@MainActor
enum ShowTouches {
    static let argument = "--show-touches"

    /// The look given at launch.
    private(set) static var look = TouchLook.a
    /// The color given at launch, if any.
    private(set) static var color = TouchColor.plain

    /// Starts it when Vela was launched with `--show-touches`.
    static func installIfAsked(arguments: [String] = ProcessInfo.processInfo.arguments) {
        guard arguments.contains(argument) else { return }
        look = TouchLook(arguments: arguments)
        color = TouchColor(arguments: arguments)
        #if os(macOS)
        ShowTouchesAppKit.install()
        #else
        ShowTouchesUIKit.install()
        #endif
    }
}

/// How a touch or a click is drawn: `--touch-look a`, `b` or `c`, three
/// looks to choose from. Each is in fixed colors, to read over every theme.
enum TouchLook: String, CaseIterable {
    /// A white disc at 72% with a 2.5-point dark ring at 55%, and a soft
    /// shadow. The default.
    case a
    /// A white disc at 45% with a 2-point dark ring at 60%, no shadow.
    case b
    /// A dark disc at 28% with a bold white ring, a dark halo around it,
    /// and a white dot where the finger or the pointer is.
    case c

    static let argument = "--touch-look"

    /// The look after `--touch-look`, or a when none or another is given.
    init(arguments: [String]) {
        guard let index = arguments.firstIndex(of: Self.argument), arguments.indices.contains(index + 1),
              let look = TouchLook(rawValue: arguments[index + 1].lowercased())
        else {
            self = .a
            return
        }
        self = look
    }

    struct Style {
        var fill: CGColor
        var ring: CGColor
        var ringWidth: CGFloat
        /// The shadow's darkness, 0 for none.
        var shadow: CGFloat
        var shadowRadius: CGFloat
        /// Core Animation's own offset for a, which falls a little; none
        /// for c, whose shadow is a halo all the way round.
        var shadowOffset = CGSize(width: 0, height: -3)
        /// A dot at the center, its diameter, or nil for none.
        var dot: CGFloat?
    }

    var style: Style {
        switch self {
        case .a:
            Style(fill: CGColor(gray: 1, alpha: 0.72), ring: CGColor(gray: 0, alpha: 0.55), ringWidth: 2.5,
                  shadow: 0.35, shadowRadius: 4, dot: nil)
        case .b:
            Style(fill: CGColor(gray: 1, alpha: 0.45), ring: CGColor(gray: 0, alpha: 0.6), ringWidth: 2,
                  shadow: 0, shadowRadius: 0, dot: nil)
        case .c:
            // The shadow follows the opaque ring, so it rings it in dark on
            // a light theme; the white ring carries it on a dark one.
            Style(fill: CGColor(gray: 0, alpha: 0.28), ring: CGColor(gray: 1, alpha: 1), ringWidth: 3.5,
                  shadow: 0.7, shadowRadius: 3, shadowOffset: .zero, dot: 8)
        }
    }
}

/// A little color in a look's white ring: `--touch-color rim`, `dot` or
/// `ripple`, three ways to choose from, for look c. Plain white is the
/// default.
///
/// The colors are fixed, like the rest of the overlay: a yellow, a red, a
/// purple, a green and an orange, saturated enough to read on Vela's dark
/// and light themes and the high-contrast ones without glowing. The white
/// ring stays, so a mark still reads on every theme; the color is extra.
enum TouchColor: String, CaseIterable {
    /// No color: the look as it is.
    case plain
    /// A thin rainbow band just inside the white ring, the same on every
    /// mark.
    case rim
    /// The dot takes the next color on each touch or click, so a run of
    /// them reads as a sequence. It keeps a thin white edge.
    case dot
    /// As a touch lifts or a click ends, a ring in the next color spreads
    /// out from the mark and fades (in place, with Reduce Motion on).
    case ripple

    static let argument = "--touch-color"

    /// The color after `--touch-color`, or plain when none or another is
    /// given.
    init(arguments: [String]) {
        guard let index = arguments.firstIndex(of: Self.argument), arguments.indices.contains(index + 1),
              let color = TouchColor(rawValue: arguments[index + 1].lowercased())
        else {
            self = .plain
            return
        }
        self = color
    }

    /// The colors a run of touches takes in turn.
    static let sequence: [CGColor] = [yellow, red, purple, green, orange]

    static let yellow = CGColor(srgbRed: 0xF8 / 255, green: 0xCC / 255, blue: 0x2F / 255, alpha: 1)   // #F8CC2F
    static let red = CGColor(srgbRed: 0xF1 / 255, green: 0x49 / 255, blue: 0x49 / 255, alpha: 1)      // #F14949
    static let purple = CGColor(srgbRed: 0xA7 / 255, green: 0x68 / 255, blue: 0xE4 / 255, alpha: 1)   // #A768E4
    static let green = CGColor(srgbRed: 0x3F / 255, green: 0xC1 / 255, blue: 0x68 / 255, alpha: 1)    // #3FC168
    static let orange = CGColor(srgbRed: 0xF8 / 255, green: 0x8A / 255, blue: 0x2F / 255, alpha: 1)   // #F88A2F
    /// Only a sliver, between the purple and the green of the rim.
    static let blue = CGColor(srgbRed: 0x4F / 255, green: 0x8D / 255, blue: 0xEC / 255, alpha: 1)     // #4F8DEC

    /// The rim's colors, clockwise from the top, as a rainbow goes: each
    /// of the five holds for a stretch and runs quickly into the next.
    static let rimColors: [(color: CGColor, at: Double)] = [
        (yellow, 0), (yellow, 0.11), (orange, 0.2), (orange, 0.31), (red, 0.4), (red, 0.51),
        (purple, 0.6), (purple, 0.7), (blue, 0.755), (green, 0.81), (green, 0.91), (yellow, 1),
    ]

    /// The rim's width, inside the white ring.
    static let rimWidth: CGFloat = 2.5
    /// The colored dot's size, and its white edge.
    static let dotDiameter: CGFloat = 10
    static let dotEdge: CGFloat = 1.5
    /// The ripple's ring, how far it spreads, and how long it takes.
    static let rippleWidth: CGFloat = 3
    static let rippleScale: CGFloat = 1.75
    static let rippleDuration: CFTimeInterval = 0.55
}

// MARK: - The keys

/// What the caption says: each shortcut as Apple writes it ("⌥⌘1",
/// "⇧⌘P"), keys with names by their name ("Return", "Esc", "←"), and
/// typed characters run together as the text they type. The oldest go
/// first when it gets long. Platform-free, so the tests can drive it.
struct KeyCaption: Equatable {
    struct Modifiers: OptionSet, Hashable {
        let rawValue: Int
        static let control = Modifiers(rawValue: 1 << 0)
        static let option = Modifiers(rawValue: 1 << 1)
        static let shift = Modifiers(rawValue: 1 << 2)
        static let command = Modifiers(rawValue: 1 << 3)

        /// Apple's order: ⌃⌥⇧⌘.
        var glyphs: String {
            var text = ""
            if contains(.control) { text += "⌃" }
            if contains(.option) { text += "⌥" }
            if contains(.shift) { text += "⇧" }
            if contains(.command) { text += "⌘" }
            return text
        }

        /// ⌘, ⌥ or ⌃: the key is a shortcut, not typing.
        var makesShortcut: Bool { !subtracting(.shift).isEmpty }
    }

    enum Key: Equatable {
        /// A key that types: "d", "1", "/"; "D" with Shift.
        case character(String)
        /// A key with a name: "Return", "Space", "Tab", "Esc", "Delete", "←".
        case named(String)
    }

    /// The most characters it shows; past that, what came first goes.
    static let maxLength = 32
    static let separator = "  "

    private(set) var chunks: [String] = []
    /// The last chunk is typed text, which the next character joins.
    private var isTyping = false
    /// The modifier keys down now.
    private(set) var modifiersDown: Modifiers = []
    /// Modifier keys went down and no key with them yet: they show on
    /// their own ("⌘") until one comes.
    private var showsModifiersAlone = false

    var text: String {
        var shown = chunks
        if holdsModifiersAlone { shown.append(modifiersDown.glyphs) }
        return Self.fitted(shown).joined(separator: Self.separator)
    }

    /// ⌘, ⌥ or ⌃ held with no other key yet. The caption stays up while
    /// they're held. (Shift alone isn't shown: it's how capitals are typed.)
    var holdsModifiersAlone: Bool { showsModifiersAlone && modifiersDown.makesShortcut }

    mutating func press(_ key: Key, modifiers: Modifiers) {
        showsModifiersAlone = false
        switch key {
        case .character(let character) where !modifiers.makesShortcut:
            type(character)
        case .named("Space") where modifiers.isEmpty && isTyping:
            type(" ")
        default:
            isTyping = false
            chunks.append(Self.label(for: key, modifiers: modifiers))
        }
        chunks = Self.fitted(chunks)
    }

    mutating func modifiersChanged(to modifiers: Modifiers) {
        if !modifiers.subtracting(modifiersDown).isEmpty { showsModifiersAlone = true }
        if modifiers.isEmpty { showsModifiersAlone = false }
        modifiersDown = modifiers
    }

    /// Empties it once it has been shown, keeping which modifiers are down.
    mutating func clear() {
        chunks = []
        isTyping = false
        showsModifiersAlone = false
    }

    static func label(for key: Key, modifiers: Modifiers) -> String {
        switch key {
        case .character(let character): modifiers.glyphs + character.uppercased()
        case .named(let name): modifiers.glyphs + name
        }
    }

    private mutating func type(_ text: String) {
        if isTyping, let last = chunks.popLast() {
            chunks.append(last + text)
        } else {
            chunks.append(text)
            isTyping = true
        }
    }

    /// The newest chunks that fit in `maxLength`, the oldest of them cut
    /// short ("…llo world") if it alone is too long.
    private static func fitted(_ chunks: [String]) -> [String] {
        var kept: [String] = []
        var length = 0
        for chunk in chunks.reversed() {
            let added = chunk.count + (kept.isEmpty ? 0 : separator.count)
            if length + added <= maxLength {
                kept.insert(chunk, at: 0)
                length += added
            } else {
                if kept.isEmpty { kept = ["…" + chunk.suffix(maxLength - 1)] }
                break
            }
        }
        return kept
    }

    // MARK: From the platforms' key events

    /// A key event as the caption takes it, or nil for a key it skips (a
    /// modifier key alone, Caps Lock, a key that types nothing).
    /// `characters` is what the key types with every modifier;
    /// `baseCharacters`, with none.
    static func key(named name: String?, characters: String?, baseCharacters: String?, modifiers: Modifiers) -> (key: Key, modifiers: Modifiers)? {
        if let name { return (.named(name), modifiers) }
        // Typing takes the character Shift makes ("A", "?"); a shortcut is
        // written with its key's own ("⇧⌘/", "⌥⌘1").
        let text = modifiers.makesShortcut ? baseCharacters : characters
        guard let text, !text.isEmpty,
              text.unicodeScalars.allSatisfy({ !$0.properties.isNoncharacterCodePoint && $0.properties.generalCategory != .control && $0.properties.generalCategory != .privateUse })
        else { return nil }
        return (.character(text), modifiers)
    }

    /// Names for the keys that type nothing you'd read, by their USB HID
    /// usage (UIKit's `UIKeyboardHIDUsage`).
    static func name(hidUsage usage: Int) -> String? {
        switch usage {
        case 0x28: "Return"
        case 0x29: "Esc"
        case 0x2A: "Delete"
        case 0x2B: "Tab"
        case 0x2C: "Space"
        case 0x3A...0x45: "F\(usage - 0x3A + 1)"
        case 0x4A: "Home"
        case 0x4B: "Page Up"
        case 0x4C: "Forward Delete"
        case 0x4D: "End"
        case 0x4E: "Page Down"
        case 0x4F: "→"
        case 0x50: "←"
        case 0x51: "↓"
        case 0x52: "↑"
        case 0x58: "Enter"
        default: nil
        }
    }

    /// What a key types with no modifiers, by its HID usage, on a US
    /// keyboard: for a key whose characters UIKit has replaced with a name.
    static func character(hidUsage usage: Int) -> String? {
        switch usage {
        case 0x04...0x1D: String(UnicodeScalar(UInt8(0x61 + usage - 0x04)))
        case 0x1E...0x26: String(usage - 0x1E + 1)
        case 0x27: "0"
        case 0x2D: "-"
        case 0x2E: "="
        case 0x2F: "["
        case 0x30: "]"
        case 0x31: "\\"
        case 0x33: ";"
        case 0x34: "'"
        case 0x35: "`"
        case 0x36: ","
        case 0x37: "."
        case 0x38: "/"
        default: nil
        }
    }

    /// The modifier a key is, by its HID usage (the left and right
    /// Control, Shift, Option and Command keys).
    static func modifier(hidUsage usage: Int) -> Modifiers? {
        switch usage {
        case 0xE0, 0xE4: .control
        case 0xE1, 0xE5: .shift
        case 0xE2, 0xE6: .option
        case 0xE3, 0xE7: .command
        default: nil
        }
    }

    /// The same names by the Mac's virtual key codes (`kVK_…`).
    static func name(macKeyCode code: UInt16) -> String? {
        switch code {
        case 36: "Return"
        case 76: "Enter"
        case 48: "Tab"
        case 49: "Space"
        case 51: "Delete"
        case 53: "Esc"
        case 117: "Forward Delete"
        case 115: "Home"
        case 119: "End"
        case 116: "Page Up"
        case 121: "Page Down"
        case 123: "←"
        case 124: "→"
        case 125: "↓"
        case 126: "↑"
        case 122: "F1"
        case 120: "F2"
        case 99: "F3"
        case 118: "F4"
        case 96: "F5"
        case 97: "F6"
        case 98: "F7"
        case 100: "F8"
        case 101: "F9"
        case 109: "F10"
        case 103: "F11"
        case 111: "F12"
        default: nil
        }
    }
}

/// The caption over time: up as keys are pressed, gone a moment after the
/// last, kept while ⌘, ⌥ or ⌃ is held on its own.
@MainActor
final class KeyCaptionTimer {
    static let holdTime: Duration = .milliseconds(1600)

    private(set) var caption = KeyCaption()
    private var hideTask: Task<Void, Never>?
    /// Shows the caption's text; "" hides it.
    private let show: (String) -> Void

    init(show: @escaping (String) -> Void) {
        self.show = show
    }

    func press(_ key: KeyCaption.Key, modifiers: KeyCaption.Modifiers) {
        caption.press(key, modifiers: modifiers)
        changed()
    }

    func modifiersChanged(to modifiers: KeyCaption.Modifiers) {
        let before = caption.text
        caption.modifiersChanged(to: modifiers)
        // Shift going down or up while typing changes nothing on screen.
        if caption.text != before || caption.holdsModifiersAlone { changed() }
    }

    private func changed() {
        show(caption.text)
        hideTask?.cancel()
        guard !caption.holdsModifiersAlone else { return }
        hideTask = Task { [weak self] in
            try? await Task.sleep(for: Self.holdTime)
            guard !Task.isCancelled, let self else { return }
            self.caption.clear()
            self.show("")
        }
    }
}

// MARK: - Drawing

/// Draws the marks and the caption in a layer, for a window of its own
/// over Vela's (an `NSPanel` on the Mac, a `UIWindow` on iPhone and iPad).
/// Its coordinates start at the top left on both.
///
/// It draws in fixed colors, not theme tokens, so it reads the same over
/// every theme, dark or light: a circle in one of the `TouchLook`s for a
/// touch or a click, white text on a dark capsule for the keys. Like the
/// other developer tools, it's the one exception to theme tokens only.
@MainActor
final class ShowTouchesCanvas {
    private enum Style {
        static let shadow = CGColor(gray: 0, alpha: 0.35)
        static let capsuleFill = CGColor(gray: 0.07, alpha: 0.86)
        static let capsuleBorder = CGColor(gray: 1, alpha: 0.28)
        static let text = CGColor(gray: 1, alpha: 1)
        static let fade: CFTimeInterval = 0.3
        #if os(macOS)
        static let fontSize: CGFloat = 16
        #else
        static let fontSize: CGFloat = 18
        #endif
        static let padding = CGSize(width: 14, height: 7)
    }

    /// A touch or a click being drawn, and the color it took.
    private struct Mark {
        let layer: CALayer
        let color: CGColor
    }

    let layer = CALayer()
    private var marks: [AnyHashable: Mark] = [:]
    private let capsule = CALayer()
    private let captionText = CATextLayer()
    private let font: CTFont
    /// How touches and clicks are drawn, and with what color.
    let look: TouchLook
    let color: TouchColor
    /// How many marks have begun: the next takes the color after.
    private(set) var turn = 0

    init(scale: CGFloat, look: TouchLook = ShowTouches.look, color: TouchColor = ShowTouches.color) {
        self.look = look
        self.color = color
        #if os(macOS)
        font = NSFont.systemFont(ofSize: Style.fontSize, weight: .semibold)
        #else
        font = UIFont.systemFont(ofSize: Style.fontSize, weight: .semibold)
        #endif
        layer.masksToBounds = false
        capsule.backgroundColor = Style.capsuleFill
        capsule.borderColor = Style.capsuleBorder
        capsule.borderWidth = 1
        capsule.shadowColor = Style.shadow
        capsule.shadowOpacity = 1
        capsule.shadowRadius = 6
        capsule.shadowOffset = CGSize(width: 0, height: 2)
        capsule.opacity = 0
        captionText.font = font
        captionText.fontSize = Style.fontSize
        captionText.foregroundColor = Style.text
        captionText.alignmentMode = .left
        capsule.addSublayer(captionText)
        layer.addSublayer(capsule)
        self.scale = scale
        applyScale()
    }

    /// The screen's scale, for sharp text.
    var scale: CGFloat {
        didSet { if scale != oldValue { applyScale() } }
    }

    var markCount: Int { marks.count }
    private(set) var captionShown = ""

    // MARK: Marks

    /// A touch or a click starts at `point`.
    func beginMark(_ id: AnyHashable, at point: CGPoint, diameter: CGFloat) {
        marks[id]?.layer.removeFromSuperlayer()
        let tint = TouchColor.sequence[turn % TouchColor.sequence.count]
        turn += 1
        let mark = CALayer()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let style = look.style
        mark.bounds = CGRect(x: 0, y: 0, width: diameter, height: diameter)
        mark.cornerRadius = diameter / 2
        mark.backgroundColor = style.fill
        mark.borderColor = style.ring
        mark.borderWidth = style.ringWidth
        if style.shadow > 0 {
            mark.shadowColor = CGColor(gray: 0, alpha: style.shadow)
            mark.shadowOpacity = 1
            mark.shadowRadius = style.shadowRadius
            mark.shadowOffset = style.shadowOffset
        }
        if color == .rim {
            mark.addSublayer(Self.rim(diameter: diameter, inside: style.ringWidth))
        }
        if let size = style.dot {
            let dot = CALayer()
            let colored = color == .dot
            let diameter = colored ? TouchColor.dotDiameter : size
            dot.bounds = CGRect(x: 0, y: 0, width: diameter, height: diameter)
            dot.cornerRadius = diameter / 2
            dot.backgroundColor = colored ? tint : style.ring
            if colored {
                dot.borderColor = style.ring
                dot.borderWidth = TouchColor.dotEdge
            }
            dot.position = CGPoint(x: mark.bounds.midX, y: mark.bounds.midY)
            mark.addSublayer(dot)
        }
        mark.position = point
        layer.insertSublayer(mark, below: capsule)
        CATransaction.commit()
        if !Platform.reducesMotion {
            let grow = CABasicAnimation(keyPath: "transform.scale")
            grow.fromValue = 0.6
            grow.toValue = 1
            grow.duration = 0.12
            mark.add(grow, forKey: "grow")
        }
        marks[id] = Mark(layer: mark, color: tint)
    }

    /// The touch or the pointer moved.
    func moveMark(_ id: AnyHashable, to point: CGPoint) {
        guard let mark = marks[id]?.layer else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        mark.position = point
        CATransaction.commit()
    }

    /// The finger lifted or the button came up: the mark fades (and with
    /// `TouchColor.ripple`, a ring in its color spreads out).
    func endMark(_ id: AnyHashable) {
        guard let ended = marks.removeValue(forKey: id) else { return }
        let mark = ended.layer
        if color == .ripple { ripple(from: mark, color: ended.color) }
        CATransaction.begin()
        CATransaction.setAnimationDuration(Style.fade)
        mark.opacity = 0
        if !Platform.reducesMotion { mark.transform = CATransform3DMakeScale(1.3, 1.3, 1) }
        CATransaction.commit()
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(Style.fade + 0.05))
            mark.removeFromSuperlayer()
        }
    }

    /// `TouchColor.rim`: a band of the rainbow just inside the ring.
    private static func rim(diameter: CGFloat, inside ringWidth: CGFloat) -> CALayer {
        let gradient = CAGradientLayer()
        gradient.type = .conic
        gradient.frame = CGRect(x: 0, y: 0, width: diameter, height: diameter)
        gradient.startPoint = CGPoint(x: 0.5, y: 0.5)
        gradient.endPoint = CGPoint(x: 0.5, y: 0)
        gradient.colors = TouchColor.rimColors.map(\.color)
        gradient.locations = TouchColor.rimColors.map { NSNumber(value: $0.at) }
        let band = CAShapeLayer()
        let inset = ringWidth + TouchColor.rimWidth / 2
        band.path = CGPath(ellipseIn: gradient.bounds.insetBy(dx: inset, dy: inset), transform: nil)
        band.fillColor = nil
        band.strokeColor = CGColor(gray: 0, alpha: 1)
        band.lineWidth = TouchColor.rimWidth
        gradient.mask = band
        return gradient
    }

    /// `TouchColor.ripple`: a ring in the mark's color, from the mark's
    /// edge outward, fading as it goes. With Reduce Motion it stays the
    /// mark's size and fades over it, as if the ring had turned that color.
    private func ripple(from mark: CALayer, color: CGColor) {
        let ring = CALayer()
        let still = Platform.reducesMotion
        let spread = still ? 1 : TouchColor.rippleScale
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        ring.bounds = mark.bounds
        ring.cornerRadius = mark.cornerRadius
        ring.borderColor = color
        ring.borderWidth = TouchColor.rippleWidth
        // The same dark halo as the mark's, so a yellow reads on white.
        ring.shadowColor = CGColor(gray: 0, alpha: 0.5)
        ring.shadowOpacity = 1
        ring.shadowRadius = 2
        ring.shadowOffset = .zero
        ring.position = mark.position
        ring.opacity = 0
        ring.transform = CATransform3DMakeScale(spread, spread, 1)
        // Under the mark as it spreads, so it comes out from behind the
        // white ring; over it when it stays put.
        if still { layer.insertSublayer(ring, above: mark) } else { layer.insertSublayer(ring, below: mark) }
        CATransaction.commit()
        // Full color while it clears the white ring, then fading.
        let fade = CAKeyframeAnimation(keyPath: "opacity")
        fade.values = [1, 1, 0]
        fade.keyTimes = [0, 0.4, 1]
        let grow = CABasicAnimation(keyPath: "transform.scale")
        grow.fromValue = 1
        grow.toValue = spread
        grow.timingFunction = CAMediaTimingFunction(name: .easeOut)
        let group = CAAnimationGroup()
        group.animations = still ? [fade] : [fade, grow]
        group.duration = TouchColor.rippleDuration
        ring.add(group, forKey: "ripple")
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(TouchColor.rippleDuration + 0.05))
            ring.removeFromSuperlayer()
        }
    }

    // MARK: Caption

    /// Shows `text` in the capsule, its bottom-left corner at `corner`;
    /// "" fades it out.
    func setCaption(_ text: String, corner: CGPoint) {
        captionShown = text
        guard !text.isEmpty else {
            CATransaction.begin()
            CATransaction.setAnimationDuration(Style.fade)
            capsule.opacity = 0
            CATransaction.commit()
            return
        }
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
        ]))
        var ascent: CGFloat = 0
        var descent: CGFloat = 0
        var leading: CGFloat = 0
        let width = ceil(CTLineGetTypographicBounds(line, &ascent, &descent, &leading))
        let textHeight = ceil(ascent + descent)
        let size = CGSize(width: width + Style.padding.width * 2, height: textHeight + Style.padding.height * 2)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        captionText.string = text
        captionText.frame = CGRect(x: Style.padding.width, y: Style.padding.height, width: width + 2, height: textHeight + 2)
        capsule.frame = CGRect(x: corner.x, y: corner.y - size.height, width: size.width, height: size.height)
        capsule.cornerRadius = size.height / 2
        capsule.opacity = 1
        CATransaction.commit()
    }

    func hideCaption() {
        setCaption("", corner: .zero)
    }

    private func applyScale() {
        layer.contentsScale = scale
        captionText.contentsScale = scale
        capsule.contentsScale = scale
    }
}

#endif
