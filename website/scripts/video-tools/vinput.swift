// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

// vinput: a person's mouse and keyboard for website/scripts/videos-mac.sh,
// run inside the macOS VM over SSH (never on your own Mac: it moves the
// real pointer). The pointer glides to where it clicks, and text is typed a
// key at a time, so a recording reads like someone using Vela. Elements are
// found by their accessibility label, so a flow needn't know coordinates.
//
//   vinput move <x> <y> [seconds]       glide the pointer (screen points)
//   vinput sync <x> <y>                 put the pointer there at once, noted
//                                       in VINPUT_LOG as sync (below)
//   vinput click <x> <y> [seconds] [rest]
//                                       glide there, rest a moment (0.12 s
//                                       unless [rest] says), then click (also
//                                       double-click, right-click)
//   vinput click-el <label> [options]   glide to an element, then click (also
//                                       double-click-el; move-el only glides)
//   vinput drag <x1> <y1> <x2> <y2> [seconds]
//                                       glide to the first point, press, hold a
//                                       moment, drag to the second (at a hand's
//                                       pace unless [seconds] says), let go
//   vinput drag-path <x> <y> <x> <y> <seconds> <hold> [<x> <y> <seconds> <hold>…]
//                                       a drag in legs: press at the first point,
//                                       glide to each next one over its seconds and
//                                       hold it there, still pressed, for its hold;
//                                       let go at the last (a window's edge dragged,
//                                       held a while, and on)
//   vinput find <label> [options]       print the element's "x y w h"
//   vinput dump [depth] [app]           an app's elements, for finding labels
//   vinput scroll <lines> [steps]       scroll where the pointer is
//   vinput type <text> [seconds/key]    type, a key at a time
//   vinput key <combo>                  e.g. cmd+shift+p, return, escape, down
//   vinput wait-el <label> [options]    wait (up to 10 s) for an element
//   vinput now                          the time, in seconds
//   vinput display [<w> <h>]            the screen's size in points, or set
//                                       it to that HiDPI size (this login only)
//   vinput backdrop <#RRGGBB>           a plain color over the desktop's picture
//                                       and widgets, behind every window, until
//                                       it's stopped (kill): for a flow whose
//                                       window gets smaller than what it records
//
// Options for an element: --role AXButton, --contains (a label containing
// the text, not equal to it), --nth N (the Nth match, from 1), --window N
// (only that window, from 1, front to back), --offset dx,dy (from the
// element's center), --app <name> (default Vela).
// An element's label is its title, description, value or identifier.
//
// With VINPUT_LOG set to a file, each input it sends is noted there the
// moment it's posted, as "<seconds since 1970> <kind>": a mouse button's
// press and release (down, up), a key's press (key), each typed
// character (type) and a scroll's start (scroll). A recording's gate
// (cadence.zsh --inputs) can tell a still that a click or a key ended,
// which is the flow's pace, from the app stopping drawing. A recording's
// first frame comes a little after the recorder starts, so the log's
// times are put on the recording's clock by `sync`, the pointer's jump to
// a point, found in the frames.

import AppKit
import ApplicationServices
import Foundation

setvbuf(stdout, nil, _IONBF, 0)

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data("vinput: \(message)\n".utf8))
    exit(1)
}

// MARK: The log of inputs

let inputLog: FileHandle? = ProcessInfo.processInfo.environment["VINPUT_LOG"].flatMap { path in
    if !FileManager.default.fileExists(atPath: path) { FileManager.default.createFile(atPath: path, contents: nil) }
    let handle = FileHandle(forWritingAtPath: path)
    handle?.seekToEndOfFile()
    return handle
}

func note(_ kind: String) {
    inputLog?.write(Data((String(format: "%.3f ", Date().timeIntervalSince1970) + kind + "\n").utf8))
}

// MARK: The pointer

func pointer() -> CGPoint { CGEvent(source: nil)?.location ?? .zero }

func post(_ type: CGEventType, at point: CGPoint, button: CGMouseButton = .left, clicks: Int64 = 1) {
    let event = CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: point, mouseButton: button)!
    event.setIntegerValueField(.mouseEventClickState, value: clicks)
    event.post(tap: .cghidEventTap)
}

/// Glides the pointer along an eased curve, slow, quicker, slow, as a hand
/// moves one: a sine's ease in and out, whose fastest is about one and a
/// half times its average (a cubic's was three). 120 moves a second, each
/// on a steady clock rather than after the last one's sleep, so every
/// frame of a 60 Hz recording finds the pointer a little further on.
func glide(to target: CGPoint, seconds: Double? = nil, dragging: Bool = false) {
    let start = pointer()
    let distance = hypot(target.x - start.x, target.y - start.y)
    let duration = seconds ?? min(0.9, max(0.35, Double(distance) / 1100))
    let rate = 120.0
    let steps = max(1, Int((duration * rate).rounded()))
    let began = DispatchTime.now().uptimeNanoseconds
    for step in 1...steps {
        let t = Double(step) / Double(steps)
        let eased = (1 - cos(.pi * t)) / 2
        let point = CGPoint(x: start.x + (target.x - start.x) * eased, y: start.y + (target.y - start.y) * eased)
        post(dragging ? .leftMouseDragged : .mouseMoved, at: point)
        let due = began + UInt64(duration * t * 1_000_000_000)
        let now = DispatchTime.now().uptimeNanoseconds
        if due > now { usleep(useconds_t((due - now) / 1000)) }
    }
}

/// How long a hand takes to drag something `distance` points: about 600
/// points a second on average (900 at its fastest, in the middle), and
/// never less than half a second or more than 1.8.
func dragSeconds(_ distance: CGFloat) -> Double {
    min(1.8, max(0.5, Double(distance) / 600))
}

func click(at point: CGPoint, count: Int = 1, right: Bool = false, seconds: Double? = nil, rest: Double = 0.12) {
    glide(to: point, seconds: seconds)
    if rest > 0 { usleep(useconds_t(rest * 1_000_000)) }
    for n in 1...count {
        post(right ? .rightMouseDown : .leftMouseDown, at: point, button: right ? .right : .left, clicks: Int64(n))
        note("down")
        usleep(70_000)
        post(right ? .rightMouseUp : .leftMouseUp, at: point, button: right ? .right : .left, clicks: Int64(n))
        note("up")
        if n < count { usleep(90_000) }
    }
}

/// Presses at `start`, holds a moment (long enough for a drag and drop
/// to begin, and to see it), drags to `end` along an eased curve at a
/// hand's pace (`dragSeconds`, unless `seconds` says), rests, and lets go.
func drag(from start: CGPoint, to end: CGPoint, seconds: Double?) {
    glide(to: start)
    usleep(120_000)
    post(.leftMouseDown, at: start)
    note("down")
    usleep(220_000)
    // A few points first, so a drag and drop starts where it was pressed.
    let nudge = CGPoint(x: start.x + (end.x > start.x ? 4 : -4), y: start.y + (end.y > start.y ? 4 : -4))
    post(.leftMouseDragged, at: nudge)
    usleep(120_000)
    glide(to: end, seconds: seconds ?? dragSeconds(hypot(end.x - nudge.x, end.y - nudge.y)), dragging: true)
    // The drop target shows where it'll land before it's let go.
    usleep(380_000)
    post(.leftMouseDragged, at: end)
    usleep(100_000)
    post(.leftMouseUp, at: end)
    note("up")
}

/// `drag`, in legs: each glides to its point at its pace and holds there,
/// still pressed, before the next; it lets go at the last.
func dragPath(from start: CGPoint, legs: [(point: CGPoint, seconds: Double, hold: Double)]) {
    guard let first = legs.first, let last = legs.last else { return }
    glide(to: start)
    usleep(120_000)
    post(.leftMouseDown, at: start)
    note("down")
    usleep(220_000)
    let nudge = CGPoint(x: start.x + (first.point.x > start.x ? 4 : -4), y: start.y)
    post(.leftMouseDragged, at: nudge)
    usleep(120_000)
    for leg in legs {
        glide(to: leg.point, seconds: leg.seconds, dragging: true)
        if leg.hold > 0 { usleep(useconds_t(leg.hold * 1_000_000)) }
    }
    usleep(380_000)
    post(.leftMouseDragged, at: last.point)
    usleep(100_000)
    post(.leftMouseUp, at: last.point)
    note("up")
}

// MARK: The keyboard

let keyCodes: [String: CGKeyCode] = [
    "a": 0, "s": 1, "d": 2, "f": 3, "h": 4, "g": 5, "z": 6, "x": 7, "c": 8, "v": 9, "b": 11, "q": 12,
    "w": 13, "e": 14, "r": 15, "y": 16, "t": 17, "1": 18, "2": 19, "3": 20, "4": 21, "6": 22, "5": 23,
    "=": 24, "9": 25, "7": 26, "-": 27, "8": 28, "0": 29, "]": 30, "o": 31, "u": 32, "[": 33, "i": 34,
    "p": 35, "l": 37, "j": 38, "'": 39, "k": 40, ";": 41, "\\": 42, ",": 43, "/": 44, "n": 45, "m": 46,
    ".": 47, "`": 50, "return": 36, "tab": 48, "space": 49, "delete": 51, "escape": 53, "left": 123,
    "right": 124, "down": 125, "up": 126, "home": 115, "end": 119, "pageup": 116, "pagedown": 121,
]

func press(_ combo: String) {
    var flags: CGEventFlags = []
    var key = ""
    for part in combo.lowercased().split(separator: "+").map(String.init) {
        switch part {
        case "cmd", "command": flags.insert(.maskCommand)
        case "shift": flags.insert(.maskShift)
        case "opt", "option", "alt": flags.insert(.maskAlternate)
        case "ctrl", "control": flags.insert(.maskControl)
        default: key = part
        }
    }
    guard let code = keyCodes[key] else { fail("no key named \(key)") }
    for down in [true, false] {
        let event = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: down)!
        event.flags = flags
        event.post(tap: .cghidEventTap)
        if down { note("key") }
        usleep(30_000)
    }
}

func type(_ text: String, perKey: Double) {
    for character in text {
        let units = Array(String(character).utf16)
        for down in [true, false] {
            let event = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: down)!
            event.keyboardSetUnicodeString(stringLength: units.count, unicodeString: units)
            event.flags = []
            event.post(tap: .cghidEventTap)
            if down { note("type") }
            usleep(20_000)
        }
        // A little unevenly, as people type.
        usleep(useconds_t(perKey * Double.random(in: 0.7...1.3) * 1_000_000))
    }
}

// MARK: Accessibility

func attribute(_ element: AXUIElement, _ name: String) -> AnyObject? {
    var value: AnyObject?
    return AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success ? value : nil
}

func string(_ element: AXUIElement, _ name: String) -> String? {
    attribute(element, name) as? String
}

func frame(_ element: AXUIElement) -> CGRect? {
    guard let position = attribute(element, kAXPositionAttribute), let size = attribute(element, kAXSizeAttribute) else { return nil }
    var point = CGPoint.zero, extent = CGSize.zero
    AXValueGetValue(position as! AXValue, .cgPoint, &point)
    AXValueGetValue(size as! AXValue, .cgSize, &extent)
    return CGRect(origin: point, size: extent)
}

func labels(_ element: AXUIElement) -> [String] {
    [kAXTitleAttribute, kAXDescriptionAttribute, kAXValueAttribute, kAXIdentifierAttribute]
        .compactMap { string(element, $0) }.filter { !$0.isEmpty }
}

func children(_ element: AXUIElement) -> [AXUIElement] {
    (attribute(element, kAXChildrenAttribute) as? [AXUIElement]) ?? []
}

func application(named name: String) -> AXUIElement {
    guard AXIsProcessTrusted() else { fail("not allowed to use accessibility") }
    let app = NSWorkspace.shared.runningApplications.first { $0.localizedName == name || $0.executableURL?.lastPathComponent == name }
    guard let app else { fail("\(name) isn't running") }
    return AXUIElementCreateApplication(app.processIdentifier)
}

struct Query {
    var label = ""
    var role: String?
    var contains = false
    var nth = 1
    var window: Int?
    var offset = CGPoint.zero
    var app = "Vela"

    init(_ arguments: ArraySlice<String>) {
        var iterator = arguments.makeIterator()
        while let argument = iterator.next() {
            switch argument {
            case "--role": role = iterator.next()
            case "--contains": contains = true
            case "--nth": nth = Int(iterator.next() ?? "1") ?? 1
            case "--window": window = Int(iterator.next() ?? "1")
            case "--app": app = iterator.next() ?? app
            case "--offset":
                let parts = (iterator.next() ?? "0,0").split(separator: ",").compactMap { Double($0) }
                if parts.count == 2 { offset = CGPoint(x: parts[0], y: parts[1]) }
            default: label = argument
            }
        }
    }

    func matches(_ element: AXUIElement) -> Bool {
        if let role, string(element, kAXRoleAttribute) != role { return false }
        return labels(element).contains { contains ? $0.localizedCaseInsensitiveContains(label) : $0 == label }
    }

    /// The matching elements, breadth first, front window first.
    func find() -> [AXUIElement] {
        let root = application(named: app)
        var windows = (attribute(root, kAXWindowsAttribute) as? [AXUIElement]) ?? []
        if let window { windows = windows.indices.contains(window - 1) ? [windows[window - 1]] : [] }
        // Menus and popovers outside the windows too, when not asked for one window.
        var queue = window == nil ? windows + children(root).filter { child in !windows.contains { CFEqual($0, child) } } : windows
        var found: [AXUIElement] = []
        var visited = 0
        while !queue.isEmpty, visited < 20_000 {
            let element = queue.removeFirst()
            visited += 1
            if matches(element) {
                found.append(element)
                if found.count >= nth { break }
            }
            queue.append(contentsOf: children(element))
        }
        return found
    }

    func rect(waiting seconds: Double = 0) -> CGRect? {
        let deadline = Date().addingTimeInterval(seconds)
        repeat {
            let found = find()
            if found.count >= nth, let rect = frame(found[nth - 1]), rect.width > 0 { return rect }
            if seconds > 0 { usleep(200_000) }
        } while Date() < deadline
        return nil
    }
}

func dump(_ element: AXUIElement, depth: Int, maxDepth: Int) {
    let role = string(element, kAXRoleAttribute) ?? "?"
    let text = labels(element).map { "\"\($0.prefix(70))\"" }.joined(separator: " ")
    let box = frame(element).map { String(format: "%.0f,%.0f %.0fx%.0f", $0.minX, $0.minY, $0.width, $0.height) } ?? ""
    print(String(repeating: "  ", count: depth) + "\(role) \(text) [\(box)]")
    guard depth < maxDepth else { return }
    for child in children(element) { dump(child, depth: depth + 1, maxDepth: maxDepth) }
}

// MARK: Commands

let arguments = CommandLine.arguments
guard arguments.count >= 2 else { fail("no command") }
func number(_ index: Int) -> Double {
    guard arguments.indices.contains(index), let value = Double(arguments[index]) else { fail("expected a number") }
    return value
}

switch arguments[1] {
case "now":
    print(String(format: "%.3f", Date().timeIntervalSince1970))
case "move":
    glide(to: CGPoint(x: number(2), y: number(3)), seconds: arguments.count > 4 ? number(4) : nil)
case "sync":
    post(.mouseMoved, at: CGPoint(x: number(2), y: number(3)))
    note("sync")
case "click":
    click(at: CGPoint(x: number(2), y: number(3)), seconds: arguments.count > 4 ? number(4) : nil,
          rest: arguments.count > 5 ? number(5) : 0.12)
case "double-click":
    click(at: CGPoint(x: number(2), y: number(3)), count: 2)
case "right-click":
    click(at: CGPoint(x: number(2), y: number(3)), right: true)
case "drag":
    drag(from: CGPoint(x: number(2), y: number(3)), to: CGPoint(x: number(4), y: number(5)),
         seconds: arguments.count > 6 ? number(6) : nil)
case "drag-path":
    var legs: [(point: CGPoint, seconds: Double, hold: Double)] = []
    var index = 4
    while arguments.count > index + 3 {
        legs.append((CGPoint(x: number(index), y: number(index + 1)), number(index + 2), number(index + 3)))
        index += 4
    }
    dragPath(from: CGPoint(x: number(2), y: number(3)), legs: legs)
case "find", "click-el", "double-click-el", "move-el", "wait-el":
    let query = Query(arguments.dropFirst(2))
    let waiting: Double = arguments[1] == "find" ? 0 : 10
    guard let rect = query.rect(waiting: waiting) else { fail("no element \"\(query.label)\"") }
    let point = CGPoint(x: rect.midX + query.offset.x, y: rect.midY + query.offset.y)
    switch arguments[1] {
    case "click-el": click(at: point)
    case "double-click-el": click(at: point, count: 2)
    case "move-el": glide(to: point)
    default: print(String(format: "%.0f %.0f %.0f %.0f", rect.minX, rect.minY, rect.width, rect.height))
    }
case "dump":
    let root = application(named: arguments.count > 3 ? arguments[3] : "Vela")
    dump(root, depth: 0, maxDepth: arguments.count > 2 ? Int(arguments[2]) ?? 12 : 12)
case "scroll":
    // Lines down (negative: up), in small pixel steps, like a trackpad.
    let lines = number(2)
    let steps = arguments.count > 3 ? Int(number(3)) : 24
    let pixels = Int32(lines * 16 / Double(steps))
    for step in 0..<steps {
        CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 1, wheel1: -pixels, wheel2: 0, wheel3: 0)?
            .post(tap: .cghidEventTap)
        // Only its start: a still that ends mid-scroll is a stall.
        if step == 0 { note("scroll") }
        usleep(16_000)
    }
case "type":
    type(arguments[2], perKey: arguments.count > 3 ? number(3) : 0.11)
case "key":
    press(arguments[2])
case "display":
    let display = CGMainDisplayID()
    guard arguments.count > 3 else {
        let mode = CGDisplayCopyDisplayMode(display)!
        print(mode.width, mode.height)
        break
    }
    let (width, height) = (Int(number(2)), Int(number(3)))
    let options = [kCGDisplayShowDuplicateLowResolutionModes: true] as CFDictionary
    let modes = (CGDisplayCopyAllDisplayModes(display, options) as? [CGDisplayMode]) ?? []
    guard let mode = modes.first(where: { $0.width == width && $0.height == height && $0.pixelWidth == width * 2 }) else {
        fail("no \(width)×\(height) HiDPI mode; set the VM's display first (tart set <vm> --display \(width)x\(height))")
    }
    var config: CGDisplayConfigRef?
    CGBeginDisplayConfiguration(&config)
    CGConfigureDisplayWithDisplayMode(config, display, mode, nil)
    guard CGCompleteDisplayConfiguration(config, .forSession) == .success else { fail("couldn't change the display") }
case "backdrop":
    // A borderless window over each screen, above the desktop's icons and
    // widgets (the widgets are two levels over the icons) and below every
    // app's windows, that takes no clicks and never the focus. It stays
    // until the process is stopped.
    let hex = (arguments.count > 2 ? arguments[2] : "").trimmingCharacters(in: CharacterSet(charactersIn: "#"))
    guard hex.count == 6, let rgb = UInt32(hex, radix: 16) else { fail("backdrop needs a color, like #282E3F") }
    let color = NSColor(
        srgbRed: CGFloat((rgb >> 16) & 0xFF) / 255, green: CGFloat((rgb >> 8) & 0xFF) / 255,
        blue: CGFloat(rgb & 0xFF) / 255, alpha: 1
    )
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)
    let windows = NSScreen.screens.map { screen in
        let window = NSWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.backgroundColor = color
        window.isOpaque = true
        window.hasShadow = false
        window.ignoresMouseEvents = true
        window.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 20)
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        window.isReleasedWhenClosed = false
        window.orderFrontRegardless()
        return window
    }
    print("backdrop on \(windows.count) screen\(windows.count == 1 ? "" : "s")")
    app.run()
default:
    fail("unknown command \(arguments[1])")
}
