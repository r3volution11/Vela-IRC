// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

#if os(macOS)
import AppKit
#else
import UIKit
#endif
import SwiftUI

// The keyboard focus of the sidebar, the tabs and the member list: one
// invisible AppKit view per area that becomes the first responder when the
// area is asked to take the focus (⌥⌘1, ⌥⌘4, F6) and turns the keys it gets
// into moves. The area draws where the keyboard is from its own state (the
// selected row, the highlighted member), so no row takes the focus itself.
// On iPad (and iPhone) with a hardware keyboard it's the same, with a UIKit
// view (`KeyboardFocusUIView`) that becomes the first responder.
//
// AppKit's first responder rather than SwiftUI's focus: SwiftUI documents
// buttons and other "activate" views as focusable only with Keyboard
// navigation on in System Settings (`FocusInteractions.activate`), and a
// focusable view that edits takes the focus on every click, which would
// leave a channel clicked in the sidebar without its message box.
// `makeFirstResponder` works either way, and the view says at once when it
// gains or loses the focus, before a selection made with the keyboard
// brings in a new message box (which leaves the focus to the area that
// reports having it; see `UIState.focusedArea`).

/// A key an area does something with.
enum NavigationKey: Equatable {
    case up, down, left, right
    case home, end, pageUp, pageDown
    case `return`, escape, space
    /// ⇧F10, or the context-menu key of a PC keyboard: an item's menu.
    case menu
    /// Letters, digits and other printable characters, typed without ⌘, ⌃
    /// or ⌥ (Shift is fine): type-select, or the member list's filter.
    case text(String)

    /// A key from a hardware keyboard on iPad and iPhone, by its USB HID
    /// usage (`UIKey.keyCode`), the modifiers held and the characters it
    /// types; nil for one the areas leave alone, as on the Mac. Apart from
    /// UIKit, so tests on the Mac can check it.
    init?(hidUsage: Int, modifiers: NavigationModifiers, characters: String) {
        switch hidUsage {
        case 0x52: self = .up
        case 0x51: self = .down
        case 0x50: self = .left
        case 0x4F: self = .right
        case 0x4A: self = .home
        case 0x4D: self = .end
        case 0x4B: self = .pageUp
        case 0x4E: self = .pageDown
        // Return, Enter on a keypad, and the other Return some keyboards send.
        case 0x28, 0x58, 0x9E: self = .return
        case 0x29: self = .escape
        case 0x2C: self = .space
        // The context-menu key of a PC keyboard.
        case 0x65: self = .menu
        case 0x43 where modifiers == .shift: self = .menu
        // ⌘. comes as its own key, typing UIKit's name for Esc, which iPadOS
        // takes it as; other keys without a character of their own type
        // UIKit's names for them too ("UIKeyInputF6"): not text.
        default:
            if characters == Self.uiKitEscape {
                self = .escape
                return
            }
            guard modifiers.subtracting(.shift).isEmpty, Self.isPrintable(characters),
                  !characters.hasPrefix(Self.uiKitKeyPrefix) else { return nil }
            self = .text(characters)
            return
        }
        if self != .menu, !modifiers.isEmpty { return nil }
    }

    /// `UIKeyCommand.inputEscape`, and what UIKit's names for keys begin
    /// with (the messages' keys check them too, `MessageKeyCommand`).
    nonisolated static let uiKitEscape = "UIKeyInputEscape"
    nonisolated static let uiKitKeyPrefix = "UIKeyInput"

    #if os(macOS)
    /// The key `event` is, or nil for one the areas leave alone (anything
    /// with ⌘, ⌃ or ⌥ goes on to the menus and the rest of the window).
    init?(_ event: NSEvent) {
        let modifiers = event.modifierFlags.intersection([.command, .control, .option, .shift])
        switch event.keyCode {
        case 126: self = .up
        case 125: self = .down
        case 123: self = .left
        case 124: self = .right
        case 115: self = .home
        case 119: self = .end
        case 116: self = .pageUp
        case 121: self = .pageDown
        case 36, 76: self = .return
        case 53: self = .escape
        case 49: self = .space
        case 110: self = .menu
        case 109 where modifiers == .shift: self = .menu
        default:
            guard modifiers.subtracting(.shift).isEmpty, let characters = event.characters,
                  Self.isPrintable(characters) else { return nil }
            self = .text(characters)
            return
        }
        // Shift, ⌘, ⌃ and ⌥ arrows and the like are other commands (⌥⌘↓,
        // ⇧⌘[…); ⇧F10 has been checked above.
        if self != .menu, !modifiers.isEmpty { return nil }
    }
    #else
    /// The key `key` is, or nil for one the areas leave alone.
    init?(_ key: UIKey) {
        self.init(hidUsage: key.keyCode.rawValue, modifiers: NavigationModifiers(key.modifierFlags), characters: key.characters)
    }
    #endif

    /// Text without control characters or the function keys' private-use
    /// characters (arrows, F-keys, Home…), and not a space.
    static func isPrintable(_ characters: String) -> Bool {
        guard !characters.isEmpty else { return false }
        return characters.unicodeScalars.allSatisfy { scalar in
            !CharacterSet.controlCharacters.contains(scalar)
                && !CharacterSet.whitespacesAndNewlines.contains(scalar)
                && !(0xF700...0xF8FF).contains(scalar.value)
        }
    }
}

/// The modifier keys held with a key, as the areas and the messages
/// (`MessageKeyCommand`) see them on iPad and iPhone. Nonisolated: it's
/// only a value, and `MessageKeyCommand`, which reads it, is nonisolated.
nonisolated struct NavigationModifiers: OptionSet, Equatable {
    let rawValue: Int
    static let shift = NavigationModifiers(rawValue: 1)
    static let command = NavigationModifiers(rawValue: 2)
    static let control = NavigationModifiers(rawValue: 4)
    static let option = NavigationModifiers(rawValue: 8)
}

#if os(iOS)
extension NavigationModifiers {
    /// ⇧, ⌘, ⌃ and ⌥ among a UIKit key's flags (Caps Lock and the others
    /// aren't modifiers here).
    nonisolated init(_ flags: UIKeyModifierFlags) {
        var modifiers: NavigationModifiers = []
        if flags.contains(.shift) { modifiers.insert(.shift) }
        if flags.contains(.command) { modifiers.insert(.command) }
        if flags.contains(.control) { modifiers.insert(.control) }
        if flags.contains(.alternate) { modifiers.insert(.option) }
        self = modifiers
    }
}
#endif

#if os(macOS)
/// Lets an area take the keyboard focus, and tells whether it has it, from
/// outside SwiftUI's updates (key handlers, `onChange`).
@MainActor
final class KeyboardFocusHandle {
    fileprivate weak var view: KeyboardFocusView?

    /// The area's view is the window's first responder.
    var hasFocus: Bool { view?.hasFocus ?? false }

    /// The window the area is in.
    var window: NSWindow? { view?.window }

    /// The area's view, the size of the area: something to open a menu
    /// from.
    var anchorView: NSView? { view }

    /// Makes the area the first responder, as soon as it's in a window.
    func focus() {
        view?.takeFocus()
    }

    /// Gives the focus up to the window, so the next message box takes it.
    func resign() {
        guard let view, view.hasFocus, let window = view.window else { return }
        window.makeFirstResponder(nil)
    }

    /// Return or Esc: on to the message box, which takes the focus from
    /// here.
    func goToMessageBox(_ uiState: UIState) {
        uiState.focusInput()
    }

    /// A row in the area was clicked (or pressed with VoiceOver) to open
    /// it: the focus goes to the message box, as after any click on a
    /// channel, rather than staying with the keyboard here. Call it before
    /// selecting, so the new message box doesn't leave the focus here.
    func yieldToClick(_ uiState: UIState) {
        guard hasFocus else { return }
        resign()
        uiState.focusInput()
    }
}

/// The view that has the keyboard focus for an area, placed behind it.
struct KeyboardFocusArea: NSViewRepresentable {
    let handle: KeyboardFocusHandle
    /// Called at once when the area gains or loses the focus.
    let onFocusChange: (Bool) -> Void
    /// A key pressed while the area has the focus, and when (the event's
    /// timestamp, for type-select); false passes it on.
    let onKey: (NavigationKey, TimeInterval) -> Bool
    /// iPad and iPhone only: what VoiceOver calls the area and what's
    /// chosen in it. On the Mac the view isn't an element; moves are
    /// announced (`KeyboardAnnouncement`).
    var label = ""
    var value: () -> String? = { nil }

    func makeNSView(context: Context) -> KeyboardFocusView {
        let view = KeyboardFocusView()
        handle.view = view
        update(view)
        return view
    }

    func updateNSView(_ view: KeyboardFocusView, context: Context) {
        handle.view = view
        update(view)
    }

    private func update(_ view: KeyboardFocusView) {
        view.onFocusChange = onFocusChange
        view.onKey = onKey
    }
}

/// Invisible, and never hit by the pointer: clicks go to the rows in front
/// of it, and it only becomes the first responder when asked.
final class KeyboardFocusView: NSView, KeyboardNavigationView {
    var onFocusChange: (Bool) -> Void = { _ in }
    var onKey: (NavigationKey, TimeInterval) -> Bool = { _, _ in false }
    private(set) var hasFocus = false
    private var wantsFocusOnAttach = false

    override var acceptsFirstResponder: Bool { true }

    // Out of the Tab loop: Tab from an empty message box goes where it
    // always has, and ⌥⌘1–⌥⌘4 and F6 are the way in.
    override var canBecomeKeyView: Bool { false }

    override func becomeFirstResponder() -> Bool {
        setHasFocus(true)
        return true
    }

    override func resignFirstResponder() -> Bool {
        setHasFocus(false)
        return true
    }

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        // Taken out of the window with the focus (the member list hidden,
        // the sidebar swapped for tabs): no resign comes.
        if newWindow == nil { setHasFocus(false) }
        super.viewWillMove(toWindow: newWindow)
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        // Asked before it was in a window: the member list, shown to take
        // the focus.
        guard wantsFocusOnAttach, let window else { return }
        wantsFocusOnAttach = false
        window.makeFirstResponder(self)
    }

    func takeFocus() {
        guard let window else {
            wantsFocusOnAttach = true
            return
        }
        if window.firstResponder !== self { window.makeFirstResponder(self) }
    }

    override func keyDown(with event: NSEvent) {
        if let key = NavigationKey(event), onKey(key, event.timestamp) { return }
        // Tab and ⇧Tab go on along the window's key views, as from
        // anywhere else.
        if event.keyCode == 48, event.modifierFlags.intersection([.command, .control, .option]).isEmpty, let window {
            if event.modifierFlags.contains(.shift) {
                window.selectPreviousKeyView(nil)
            } else {
                window.selectNextKeyView(nil)
            }
            return
        }
        super.keyDown(with: event)
    }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    // The rows are what VoiceOver reads; moves are announced
    // (`KeyboardAnnouncement`).
    override func isAccessibilityElement() -> Bool { false }

    private func setHasFocus(_ focused: Bool) {
        guard hasFocus != focused else { return }
        hasFocus = focused
        onFocusChange(focused)
    }
}

#else
/// Lets an area take the keyboard focus, and tells whether it has it, from
/// outside SwiftUI's updates (key handlers, `onChange`): on iPad and
/// iPhone with a hardware keyboard, as on the Mac.
@MainActor
final class KeyboardFocusHandle {
    fileprivate weak var view: KeyboardFocusUIView?
    /// Asked for the focus before the area's view was made or was in a
    /// window (the member list or a panel, shown to take it): it takes the
    /// focus as it arrives.
    fileprivate var wantsFocus = false

    /// The area's view is the first responder.
    var hasFocus: Bool { view?.hasFocus ?? false }

    /// Makes the area the first responder, as soon as it's in a window.
    func focus() {
        if let view, view.window != nil {
            view.takeFocus()
        } else {
            wantsFocus = true
        }
    }

    /// Gives the focus up, so the next message box takes it.
    func resign() {
        wantsFocus = false
        guard let view, view.hasFocus else { return }
        _ = view.resignFirstResponder()
    }

    /// Return or Esc: on to the message box. A plain request waits for a
    /// keyboard to be seen and for no area to have the focus (`InputBar`'s
    /// `yieldsFocus`, so a channel the keys select doesn't take it from
    /// here); a key was pressed, so there's a keyboard, and the message box
    /// takes it as for something to type, as from the messages. With a
    /// keyboard attached, no on-screen keyboard comes up.
    func goToMessageBox(_ uiState: UIState) {
        resign()
        uiState.focusInput(forTyping: true)
    }

    /// A row in the area was tapped (or pressed with VoiceOver or Full
    /// Keyboard Access) to open it: the focus goes to the message box, as
    /// after any tap on a channel. Call it before selecting.
    func yieldToClick(_ uiState: UIState) {
        wantsFocus = false
        guard hasFocus else { return }
        resign()
        uiState.focusInput()
    }
}

/// The view that has the keyboard focus for an area, placed behind it.
struct KeyboardFocusArea: UIViewRepresentable {
    let handle: KeyboardFocusHandle
    /// Called at once when the area gains or loses the focus.
    let onFocusChange: (Bool) -> Void
    /// A key pressed while the area has the focus, and when (the press's
    /// timestamp, for type-select); false passes it on.
    let onKey: (NavigationKey, TimeInterval) -> Bool
    /// What VoiceOver calls the area while it has the focus ("Sidebar").
    var label = ""
    /// What's chosen in it ("#vela, 3 unread"), read when VoiceOver asks.
    var value: () -> String? = { nil }

    func makeUIView(context: Context) -> KeyboardFocusUIView {
        let view = KeyboardFocusUIView()
        updateUIView(view, context: context)
        return view
    }

    func updateUIView(_ view: KeyboardFocusUIView, context: Context) {
        handle.view = view
        view.handle = handle
        view.onFocusChange = onFocusChange
        view.onKey = onKey
        view.label = label
        view.value = value
    }

    static func dismantleUIView(_ view: KeyboardFocusUIView, coordinator: ()) {
        view.onKey = { _, _ in false }
    }
}

/// Invisible, and never hit by a touch: taps go to the rows in front of
/// it, and it only becomes the first responder when asked. The arrows and
/// the other keys come to it as presses; Esc as a key command, which
/// something above would otherwise take first (as for the messages'
/// `MessageKeyView`).
final class KeyboardFocusUIView: UIView {
    var onFocusChange: (Bool) -> Void = { _ in }
    var onKey: (NavigationKey, TimeInterval) -> Bool = { _, _ in false }
    weak var handle: KeyboardFocusHandle?
    var label = ""
    var value: () -> String? = { nil }
    private(set) var hasFocus = false
    /// Keys handled here, whose releases UIKit mustn't see either.
    private var handledPresses: Set<UIKeyboardHIDUsage> = []

    /// What UI tests find the area that has the focus by.
    static let accessibilityID = "keyboard-focus-area"

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var canBecomeFirstResponder: Bool { true }

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? { nil }

    func takeFocus() {
        handle?.wantsFocus = false
        guard window != nil, !isFirstResponder else { return }
        _ = becomeFirstResponder()
    }

    override func becomeFirstResponder() -> Bool {
        let accepted = super.becomeFirstResponder()
        if accepted {
            setHasFocus(true)
            // It's an element now (see Accessibility): VoiceOver goes to it.
            UIAccessibility.post(notification: .layoutChanged, argument: self)
        }
        return accepted
    }

    override func resignFirstResponder() -> Bool {
        let accepted = super.resignFirstResponder()
        if accepted, hasFocus {
            setHasFocus(false)
            UIAccessibility.post(notification: .layoutChanged, argument: nil)
        }
        return accepted
    }

    override func canPerformAction(_ action: Selector, withSender sender: Any?) -> Bool {
        if let find = ConversationFindRouting.canPerform(action, from: self) { return find }
        return super.canPerformAction(action, withSender: sender)
    }

    // ⌘F, ⌘G and ⇧⌘G (the system's Edit → Find): Find in Conversation
    // (`ConversationFindRouting`).
    override func find(_ sender: Any?) { ConversationFindRouting.find(from: self) }
    override func findNext(_ sender: Any?) { ConversationFindRouting.step(1, from: self) }
    override func findPrevious(_ sender: Any?) { ConversationFindRouting.step(-1, from: self) }

    override func willMove(toWindow newWindow: UIWindow?) {
        // Taken out of the window with the focus (the member list hidden,
        // a panel closed): the area doesn't have it any more.
        if newWindow == nil { setHasFocus(false) }
        super.willMove(toWindow: newWindow)
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        guard let window, handle?.wantsFocus == true else { return }
        // Asked before it was in a window: once the window has settled.
        DispatchQueue.main.async { [weak self] in
            guard let self, self.window === window, self.handle?.wantsFocus == true else { return }
            self.takeFocus()
        }
    }

    // MARK: Keys

    override var keyCommands: [UIKeyCommand]? {
        let escape = UIKeyCommand(input: UIKeyCommand.inputEscape, modifierFlags: [], action: #selector(escapePressed))
        escape.wantsPriorityOverSystemBehavior = true
        return [escape] + AreaCycleKeys.commands + UndoKeys.commands
    }

    @objc private func escapePressed() {
        let time = ProcessInfo.processInfo.systemUptime
        KeyCommandActions.run { [weak self] in _ = self?.onKey(.escape, time) }
    }

    override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        var unhandled: Set<UIPress> = []
        for press in presses {
            if let key = press.key, let navigation = NavigationKey(key), onKey(navigation, press.timestamp) {
                handledPresses.insert(key.keyCode)
            } else {
                unhandled.insert(press)
            }
        }
        if !unhandled.isEmpty { super.pressesBegan(unhandled, with: event) }
    }

    override func pressesEnded(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        let rest = presses.filter { press in
            guard let code = press.key?.keyCode else { return true }
            return handledPresses.remove(code) == nil
        }
        if !rest.isEmpty { super.pressesEnded(rest, with: event) }
    }

    override func pressesCancelled(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        let rest = presses.filter { press in
            guard let code = press.key?.keyCode else { return true }
            return handledPresses.remove(code) == nil
        }
        if !rest.isEmpty { super.pressesCancelled(rest, with: event) }
    }

    // MARK: Accessibility

    // An element only while it has the focus, saying what's chosen there;
    // otherwise the rows are what there is to read. Moves are announced
    // too (`KeyboardAnnouncement`).
    override var isAccessibilityElement: Bool {
        get { hasFocus }
        set {}
    }

    override var accessibilityLabel: String? {
        get { label }
        set {}
    }

    override var accessibilityValue: String? {
        get { hasFocus ? value() : nil }
        set {}
    }

    // Only while it has the focus: UI tests see views with an identifier
    // whether they're elements or not.
    override var accessibilityIdentifier: String? {
        get { hasFocus ? Self.accessibilityID : nil }
        set {}
    }

    private func setHasFocus(_ focused: Bool) {
        guard hasFocus != focused else { return }
        hasFocus = focused
        onFocusChange(focused)
    }
}

/// F6 and ⇧F6 (Focus Next Area, Focus Previous Area) on iPad and iPhone.
/// The menus' shortcut for them is the Mac's F6 character, which UIKit
/// doesn't match to the F6 key, so the views that take the keyboard (the
/// areas, the messages, the message box) offer UIKit's own, which do what
/// the menu items do.
@MainActor
enum AreaCycleKeys {
    /// Moves the focus to the next area (true) or the previous one: set
    /// by the window (`MobileRootView`).
    static var perform: ((Bool) -> Void)?

    static var commands: [UIKeyCommand] {
        [
            UIKeyCommand(input: UIKeyCommand.f6, modifierFlags: [], action: #selector(UIResponder.velaFocusNextArea(_:))),
            UIKeyCommand(input: UIKeyCommand.f6, modifierFlags: .shift, action: #selector(UIResponder.velaFocusPreviousArea(_:))),
        ]
    }
}

/// ⌘Z and ⇧⌘Z (Undo, Redo) from the views that take the keyboard without
/// being text: the areas, the messages, and `UndoResponder`. A text view
/// handles them itself (its typing first, then up the responder chain),
/// but nothing does for these on iPhone, nor on iPad unless the menu bar's
/// Undo is enabled for them. They undo on the window's undo manager, where
/// leaving, removing and closing and Activity's Remove and Clear All are
/// registered (`AppModel.undoManager`).
@MainActor
enum UndoKeys {
    static var commands: [UIKeyCommand] {
        [
            UIKeyCommand(input: "z", modifierFlags: .command, action: #selector(UIResponder.velaUndo(_:))),
            UIKeyCommand(input: "z", modifierFlags: [.command, .shift], action: #selector(UIResponder.velaRedo(_:))),
        ]
    }
}

// The key commands' actions, for whichever view has the focus. Prefixed:
// UIResponder is UIKit's.
extension UIResponder {
    @objc(vela_undo:) func velaUndo(_ sender: Any?) {
        guard let undoManager, undoManager.canUndo else { return }
        undoManager.undo()
    }

    @objc(vela_redo:) func velaRedo(_ sender: Any?) {
        guard let undoManager, undoManager.canRedo else { return }
        undoManager.redo()
    }

    @objc(vela_focusNextArea:) func velaFocusNextArea(_ sender: Any?) {
        KeyCommandActions.run { AreaCycleKeys.perform?(true) }
    }

    @objc(vela_focusPreviousArea:) func velaFocusPreviousArea(_ sender: Any?) {
        KeyCommandActions.run { AreaCycleKeys.perform?(false) }
    }
}

/// Runs the action of a key command one of Vela's views adds itself (Esc in
/// the areas, the messages and the palette's field; F6) on the next turn
/// of the main queue, rather than while UIKit is still handing out the key.
///
/// Why: on iOS 26, SwiftUI updates the views in the middle of such an
/// action, as soon as an observed value is about to change and while it
/// still holds the old one, and then doesn't update them again for the
/// change itself. Esc in the palette's list of a member's actions set the
/// palette to nil and the palette stayed on screen. iOS 27 updates the
/// views after the change. A turn later, SwiftUI sees the change as it
/// sees any other. The menus' shortcuts, which SwiftUI runs itself, and
/// keys the views handle as presses (`pressesBegan`) aren't affected.
@MainActor
enum KeyCommandActions {
    static func run(_ action: @escaping @MainActor () -> Void) {
        DispatchQueue.main.async { action() }
    }
}
#endif

/// What the keyboard moved to, said by VoiceOver: the areas' rows aren't
/// the first responder themselves, so VoiceOver wouldn't say it otherwise.
@MainActor
enum KeyboardAnnouncement {
    static func post(_ text: String) {
        #if os(macOS)
        guard !text.isEmpty, NSWorkspace.shared.isVoiceOverEnabled else { return }
        NSAccessibility.post(
            element: NSApp as Any,
            notification: .announcementRequested,
            userInfo: [.announcement: text, .priority: NSAccessibilityPriorityLevel.high.rawValue]
        )
        #else
        guard !text.isEmpty, UIAccessibility.isVoiceOverRunning else { return }
        UIAccessibility.post(notification: .announcement, argument: text)
        #endif
    }
}

/// Typing a name's first letters to go to it, as in Finder's lists: what's
/// typed within a second of the last key adds up; a letter typed on its own
/// (or again and again) goes to the next name starting with it.
struct TypeSelect {
    /// How long after the last key typing starts over.
    static let timeout: TimeInterval = 1

    private(set) var typed = ""
    private var lastTime: TimeInterval?

    /// Adds `text`, typed at `time` (an event's timestamp).
    mutating func type(_ text: String, at time: TimeInterval) {
        let continues = lastTime.map { time >= $0 && time - $0 <= Self.timeout } ?? false
        if !continues { typed = "" }
        typed += text
        lastTime = time
    }

    mutating func reset() {
        typed = ""
        lastTime = nil
    }

    /// The index of the item to go to among `names` (each item's names, any
    /// of which may match), from `current`; nil when none starts with
    /// what's typed. Wraps around.
    func match(in names: [[String]], current: Int?) -> Int? {
        guard let first = typed.first, !names.isEmpty else { return nil }
        // "v", or "vvv": the next one with a v. "ve": this one, if it fits.
        let cycles = typed.allSatisfy { $0 == first }
        let query = cycles ? String(first) : typed
        let start: Int
        if let current, names.indices.contains(current) {
            start = cycles ? current + 1 : current
        } else {
            start = 0
        }
        for offset in 0..<names.count {
            let index = (start + offset) % names.count
            if names[index].contains(where: { Self.name($0, startsWith: query) }) { return index }
        }
        return nil
    }

    static func name(_ name: String, startsWith query: String) -> Bool {
        name.range(of: query, options: [.anchored, .caseInsensitive, .diacriticInsensitive, .widthInsensitive]) != nil
    }
}
