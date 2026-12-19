// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

#if os(macOS)
import AppKit
#else
import UIKit
#endif
import SwiftUI
import VelaCore

/// Keys the palette (and the emoji and GIF pickers) handle while their
/// search field has focus.
enum PaletteKey: Equatable {
    case up, down, pageUp, pageDown, submit, cancel
    /// ← and →: the caret moves unless the handler takes them (the
    /// pickers move through their grids).
    case left, right
    /// Tab, ⇧Tab, ⌃Tab or ⌃⇧Tab. The focus stays in the field either way.
    case tab(backward: Bool)
    /// Backspace in an empty field (leaves command mode, like deleting
    /// VS Code's `>`).
    case deleteBackwardWhenEmpty
}

/// The palette's search field: an `NSTextField` that takes focus as soon as
/// it's on screen and reports navigation keys (↑/↓, ←/→, ⌃P/⌃N, Page
/// Up/Down, Return, Esc, Tab) through its field editor's commands, so they
/// work whatever the key bindings and never reach the text. The emoji and
/// GIF pickers use it too.
///
/// The placeholder is drawn here, by SwiftUI, not by the text field. A text
/// field draws its own placeholder until it's focused, and its field editor
/// draws it after; with no background behind them, the first drawing could
/// stay on screen under the second. When the placeholder changed (the
/// pickers' "Search emoji" and "Search KLIPY", or "Search GIFs" for the
/// moment before the GIF service is ready), the two showed on top of each
/// other, unreadable. VoiceOver still reads it from the field.
struct PaletteSearchField: View {
    @Binding var text: String
    var placeholder: String
    var accessibilityLabel: String
    var font: PlatformFont
    var textColor: PlatformColor
    var placeholderColor: PlatformColor
    var caretColor: PlatformColor
    var selectionColor: PlatformColor
    /// Called synchronously for every edit, so results are current before
    /// the next key (e.g. a quick Return) is handled.
    let onTextChange: (String) -> Void
    let onKey: (PaletteKey) -> Bool
    /// iPhone and iPad: the field takes the keyboard as soon as it's on
    /// screen, as the palette's does. Off, it waits for a tap (the pickers,
    /// where the on-screen keyboard would cover what you're picking from).
    /// The Mac's always does.
    var takesFocus = false
    /// What VoiceOver says after the field's name, if anything.
    var accessibilityHint: String? = nil
    /// Whether the field takes the keyboard as it joins the window, on
    /// both platforms; nil for the default above (the Mac's always does,
    /// iPhone and iPad's as `takesFocus` says). An empty tile's does only
    /// while its tile is the active one.
    var takesFocusOnAttach: Bool? = nil
    /// Raised to put the keyboard in the field (an empty tile's Split, ⌘L
    /// and F6): at once, or as it joins the window. Nil: no requests.
    var focusRequest: Int? = nil
    /// The field took the keyboard (true) or let it go (false), a moment
    /// after: never during a view update.
    var onFocusChange: ((Bool) -> Void)? = nil
    /// Asked after Return is handled: whether it replaced the field (an
    /// empty tile given a conversation). If so, the keyboard comes out of
    /// the field, and no request puts it back: it's for the message box
    /// appearing, which doesn't take it from another text field.
    var letsGoOnSubmit: (() -> Bool)? = nil
    /// The tile whose view for what's typed this is (an empty tile's), for
    /// keys typed into another tile's message box (`TileKeyTargets`).
    var keyboardTile: TileID? = nil
    /// Tab, if `onKey` doesn't take it, goes on to the next control, as
    /// from any text field (an empty tile's); the palette's keeps it.
    var tabLeavesField = false

    var body: some View {
        #if os(macOS)
        PaletteTextFieldView(
            text: $text, placeholder: placeholder, accessibilityLabel: accessibilityLabel, accessibilityHint: accessibilityHint,
            font: font, textColor: textColor, caretColor: caretColor, selectionColor: selectionColor,
            takesFocusOnAttach: takesFocusOnAttach ?? true, focusRequest: focusRequest, onFocusChange: onFocusChange,
            letsGoOnSubmit: letsGoOnSubmit, keyboardTile: keyboardTile, tabLeavesField: tabLeavesField,
            onTextChange: onTextChange, onKey: onKey
        )
        .overlay(alignment: .leading) {
            if text.isEmpty {
                Text(placeholder)
                    .font(Font(font))
                    .foregroundStyle(Color(platformColor: placeholderColor))
                    .lineLimit(1)
                    .truncationMode(.tail)
                    // Measured: a borderless field's text starts at its
                    // leading edge, and so does this.
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        #else
        PaletteUITextFieldView(
            text: $text, placeholder: placeholder, accessibilityLabel: accessibilityLabel, accessibilityHint: accessibilityHint,
            font: font, textColor: textColor, placeholderColor: placeholderColor, caretColor: caretColor,
            takesFocus: takesFocusOnAttach ?? takesFocus, focusRequest: focusRequest, onFocusChange: onFocusChange,
            letsGoOnSubmit: letsGoOnSubmit, keyboardTile: keyboardTile, onTextChange: onTextChange, onKey: onKey
        )
        #endif
    }
}

#if os(macOS)
/// The text field itself, without a placeholder of its own
/// (`PaletteSearchField` draws it).
private struct PaletteTextFieldView: NSViewRepresentable {
    @Binding var text: String
    var placeholder: String
    var accessibilityLabel: String
    var accessibilityHint: String?
    var font: NSFont
    var textColor: NSColor
    var caretColor: NSColor
    var selectionColor: NSColor
    var takesFocusOnAttach: Bool
    var focusRequest: Int?
    var onFocusChange: ((Bool) -> Void)?
    var letsGoOnSubmit: (() -> Bool)?
    var keyboardTile: TileID?
    var tabLeavesField: Bool
    let onTextChange: (String) -> Void
    let onKey: (PaletteKey) -> Bool

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeNSView(context: Context) -> PaletteTextField {
        let field = PaletteTextField()
        field.isBordered = false
        field.isBezeled = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.lineBreakMode = .byTruncatingTail
        field.cell?.isScrollable = true
        field.cell?.wraps = false
        field.usesSingleLineMode = true
        field.delegate = context.coordinator
        field.stringValue = text
        field.setContentHuggingPriority(.defaultLow, for: .horizontal)
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        field.onControlTab = { [weak coordinator = context.coordinator] backward in
            _ = coordinator?.parent.onKey(.tab(backward: backward))
        }
        field.onFocusChange = { [weak coordinator = context.coordinator] focused in
            coordinator?.parent.onFocusChange?(focused)
        }
        // A request made before the field was there (Split's) is the
        // joining's to answer.
        context.coordinator.lastFocusRequest = focusRequest
        apply(to: field)
        return field
    }

    func updateNSView(_ field: PaletteTextField, context: Context) {
        context.coordinator.parent = self
        if field.stringValue != text {
            field.stringValue = text
            if let editor = field.currentEditor() {
                editor.selectedRange = NSRange(location: (text as NSString).length, length: 0)
            }
        }
        apply(to: field)
        if let focusRequest, focusRequest != context.coordinator.lastFocusRequest {
            context.coordinator.lastFocusRequest = focusRequest
            field.takeKeyboard()
        }
    }

    private func apply(to field: PaletteTextField) {
        field.font = font
        field.textColor = textColor
        field.caretColor = caretColor
        field.selectionColor = selectionColor
        field.setAccessibilityLabel(accessibilityLabel)
        field.setAccessibilityHelp(accessibilityHint)
        field.setAccessibilityPlaceholderValue(placeholder)
        field.takesFocusOnAttach = takesFocusOnAttach
        field.keyboardTile = keyboardTile
        field.applyEditorColors()
    }

    final class Coordinator: NSObject, NSTextFieldDelegate {
        var parent: PaletteTextFieldView
        var lastFocusRequest: Int?

        init(parent: PaletteTextFieldView) {
            self.parent = parent
        }

        func controlTextDidChange(_ notification: Notification) {
            guard let field = notification.object as? NSTextField else { return }
            let value = field.stringValue
            guard parent.text != value else { return }
            parent.text = value
            parent.onTextChange(value)
        }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
            switch selector {
            case #selector(NSResponder.moveUp(_:)):
                return parent.onKey(.up)
            case #selector(NSResponder.moveDown(_:)):
                return parent.onKey(.down)
            case #selector(NSResponder.moveLeft(_:)):
                return parent.onKey(.left)
            case #selector(NSResponder.moveRight(_:)):
                return parent.onKey(.right)
            case #selector(NSResponder.scrollPageUp(_:)), #selector(NSResponder.pageUp(_:)):
                return parent.onKey(.pageUp)
            case #selector(NSResponder.scrollPageDown(_:)), #selector(NSResponder.pageDown(_:)):
                return parent.onKey(.pageDown)
            case #selector(NSResponder.insertNewline(_:)), #selector(NSResponder.insertNewlineIgnoringFieldEditor(_:)):
                let handled = parent.onKey(.submit)
                // Now, in the key's turn: before the views change.
                if handled, parent.letsGoOnSubmit?() == true { (control as? PaletteTextField)?.letGo() }
                return handled
            case #selector(NSResponder.cancelOperation(_:)):
                return parent.onKey(.cancel)
            case #selector(NSResponder.deleteBackward(_:)):
                return textView.string.isEmpty && parent.onKey(.deleteBackwardWhenEmpty)
            case #selector(NSResponder.insertTab(_:)), #selector(NSResponder.insertBacktab(_:)):
                // The focus stays in the field (the palette's), or goes on.
                let handled = parent.onKey(.tab(backward: selector == #selector(NSResponder.insertBacktab(_:))))
                return handled || !parent.tabLeavesField
            default:
                return false
            }
        }
    }
}

/// Takes first responder when it joins a window (unless
/// `takesFocusOnAttach` is off) and colors its field editor.
///
/// It puts the keyboard in itself with `makeFirstResponder`, once it's in
/// the window, rather than through SwiftUI's `@FocusState`: a focus state
/// set as a view appears (an empty tile's, after Split Right) is settled
/// before the field's own view exists, and SwiftUI then gave the keyboard
/// to a stand-in (the first button, or nothing) and never to the field,
/// so what was typed went nowhere, or stayed in the message box it came
/// from.
final class PaletteTextField: NSTextField {
    var caretColor: NSColor = .textColor
    var selectionColor: NSColor = .selectedTextBackgroundColor
    /// ⌃Tab (`false`) or ⌃⇧Tab (`true`) while the field has focus: no key
    /// binding sends those to the field editor, so they come here as key
    /// equivalents.
    var onControlTab: ((Bool) -> Void)?
    /// Whether joining a window puts the keyboard here.
    var takesFocusOnAttach = true
    /// `PaletteSearchField.keyboardTile`.
    var keyboardTile: TileID? {
        didSet {
            guard keyboardTile != oldValue, window != nil else { return }
            TileKeyTargets.update(self, tile: oldValue, inWindow: false)
            TileKeyTargets.update(self, tile: keyboardTile, inWindow: true)
        }
    }
    /// The field took the keyboard or let it go: told on the next turn, as
    /// focus can move during a view update.
    var onFocusChange: ((Bool) -> Void)?
    /// A request came while the field wasn't in a window.
    private var wantsFocusOnAttach = false
    /// Return let go of the keyboard for what replaces the field
    /// (`letGo()`): no request takes it back.
    private var hasLetGo = false
    private var reportedFocus = false

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let modifiers = event.modifierFlags.intersection([.command, .shift, .option, .control])
        if let onControlTab, event.type == .keyDown, event.keyCode == 48,
           modifiers == .control || modifiers == [.control, .shift],
           let window, window.firstResponder === currentEditor() {
            onControlTab(modifiers.contains(.shift))
            return true
        }
        return super.performKeyEquivalent(with: event)
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        TileKeyTargets.update(self, tile: keyboardTile, inWindow: window != nil)
        guard window != nil else {
            // Gone with the keyboard (an empty tile given a conversation).
            report(false)
            return
        }
        guard takesFocusOnAttach || wantsFocusOnAttach else { return }
        wantsFocusOnAttach = false
        focus()
        // The window may still be settling (the palette opens during a
        // SwiftUI update); make sure focus sticks.
        DispatchQueue.main.async { [weak self] in
            guard let self, self.takesFocusOnAttach else { return }
            self.focus()
        }
    }

    /// A request for the keyboard: now, or as the field joins a window.
    func takeKeyboard() {
        guard !hasLetGo else { return }
        guard window != nil else {
            wantsFocusOnAttach = true
            return
        }
        focus()
    }

    /// Hands the keyboard back to the window, for the view replacing the
    /// field (an empty tile's message box), and doesn't take it again: a
    /// request for the tile's keyboard is that view's now.
    func letGo() {
        hasLetGo = true
        window?.makeFirstResponder(nil)
    }

    private func focus() {
        guard !hasLetGo, let window, window.firstResponder !== currentEditor() else { return }
        window.makeFirstResponder(self)
        // The caret after what's there, not all of it selected: typing
        // after ⇧⌘P's ">" goes on from it rather than replacing it.
        if let editor = currentEditor() {
            editor.selectedRange = NSRange(location: (stringValue as NSString).length, length: 0)
        }
        applyEditorColors()
    }

    override func becomeFirstResponder() -> Bool {
        let accepted = super.becomeFirstResponder()
        if accepted {
            applyEditorColors()
            report(true)
        }
        return accepted
    }

    // The field editor lets go of the keyboard.
    override func textDidEndEditing(_ notification: Notification) {
        super.textDidEndEditing(notification)
        report(false)
    }

    private func report(_ focused: Bool) {
        guard reportedFocus != focused else { return }
        reportedFocus = focused
        guard let onFocusChange else { return }
        DispatchQueue.main.async { onFocusChange(focused) }
    }

    func applyEditorColors() {
        guard let editor = currentEditor() as? NSTextView else { return }
        editor.insertionPointColor = caretColor
        editor.selectedTextAttributes = [.backgroundColor: selectionColor, .foregroundColor: textColor ?? .textColor]
    }
}
#endif

#if os(iOS)
/// iOS: a `UITextField` that reports the palette's keys from a hardware
/// keyboard (↑ ↓, ⌃P ⌃N, Page Up and Down, Return, Esc, Tab, ← →, Backspace
/// in an empty field) before it acts on them itself (Esc, for one, never
/// reached SwiftUI's `onKeyPress` from a text field), and the on-screen
/// keyboard's Go.
private struct PaletteUITextFieldView: UIViewRepresentable {
    @Binding var text: String
    var placeholder: String
    var accessibilityLabel: String
    var accessibilityHint: String?
    var font: UIFont
    var textColor: UIColor
    var placeholderColor: UIColor
    var caretColor: UIColor
    var takesFocus: Bool
    var focusRequest: Int?
    var onFocusChange: ((Bool) -> Void)?
    var letsGoOnSubmit: (() -> Bool)?
    var keyboardTile: TileID?
    let onTextChange: (String) -> Void
    let onKey: (PaletteKey) -> Bool

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeUIView(context: Context) -> PaletteUITextField {
        let field = PaletteUITextField()
        field.delegate = context.coordinator
        field.addTarget(context.coordinator, action: #selector(Coordinator.textChanged(_:)), for: .editingChanged)
        field.autocapitalizationType = .none
        field.autocorrectionType = .no
        field.spellCheckingType = .no
        field.smartQuotesType = .no
        field.returnKeyType = .go
        field.borderStyle = .none
        field.setContentHuggingPriority(.defaultLow, for: .horizontal)
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        field.wantsFocusOnAttach = takesFocus
        context.coordinator.lastFocusRequest = focusRequest
        update(field)
        return field
    }

    func updateUIView(_ field: PaletteUITextField, context: Context) {
        context.coordinator.parent = self
        update(field)
        if let focusRequest, focusRequest != context.coordinator.lastFocusRequest {
            context.coordinator.lastFocusRequest = focusRequest
            if field.hasLetGo {
                // Return let go of it for what replaces the field.
            } else if field.window == nil {
                field.wantsFocusOnAttach = true
            } else {
                // On the next turn: not during the view update.
                DispatchQueue.main.async { [weak field] in _ = field?.becomeFirstResponder() }
            }
        }
    }

    private func update(_ field: PaletteUITextField) {
        if field.text != text { field.text = text }
        field.font = font
        field.textColor = textColor
        field.tintColor = caretColor
        field.attributedPlaceholder = NSAttributedString(
            string: placeholder,
            attributes: [.foregroundColor: placeholderColor, .font: font]
        )
        field.accessibilityLabel = accessibilityLabel
        field.accessibilityHint = accessibilityHint
        field.onKey = onKey
        field.letsGoOnSubmit = letsGoOnSubmit
        field.keyboardTile = keyboardTile
    }

    final class Coordinator: NSObject, UITextFieldDelegate {
        var parent: PaletteUITextFieldView
        var lastFocusRequest: Int?

        init(parent: PaletteUITextFieldView) {
            self.parent = parent
        }

        func textFieldDidBeginEditing(_ field: UITextField) {
            guard let onFocusChange = parent.onFocusChange else { return }
            DispatchQueue.main.async { onFocusChange(true) }
        }

        func textFieldDidEndEditing(_ field: UITextField) {
            guard let onFocusChange = parent.onFocusChange else { return }
            DispatchQueue.main.async { onFocusChange(false) }
        }

        @objc func textChanged(_ field: UITextField) {
            let value = field.text ?? ""
            parent.text = value
            parent.onTextChange(value)
        }

        // Return, on either keyboard.
        func textFieldShouldReturn(_ field: UITextField) -> Bool {
            if parent.onKey(.submit), parent.letsGoOnSubmit?() == true { (field as? PaletteUITextField)?.letGo() }
            return false
        }
    }
}

final class PaletteUITextField: UITextField {
    var onKey: ((PaletteKey) -> Bool)?
    /// Take the keyboard once in a window (`PaletteSearchField.takesFocus`).
    var wantsFocusOnAttach = false
    /// `PaletteSearchField.letsGoOnSubmit`.
    var letsGoOnSubmit: (() -> Bool)?
    /// `PaletteSearchField.keyboardTile`.
    var keyboardTile: TileID? {
        didSet {
            guard keyboardTile != oldValue, window != nil else { return }
            TileKeyTargets.update(self, tile: oldValue, inWindow: false)
            TileKeyTargets.update(self, tile: keyboardTile, inWindow: true)
        }
    }
    /// Return let go of the keyboard for what replaces the field: no
    /// request takes it back.
    private(set) var hasLetGo = false
    /// Keys handled here, whose releases UIKit mustn't see either.
    private var handledPresses: Set<UIKeyboardHIDUsage> = []

    override func didMoveToWindow() {
        super.didMoveToWindow()
        TileKeyTargets.update(self, tile: keyboardTile, inWindow: window != nil)
        guard window != nil, wantsFocusOnAttach, !hasLetGo else { return }
        wantsFocusOnAttach = false
        DispatchQueue.main.async { [weak self] in _ = self?.becomeFirstResponder() }
    }

    /// Hands the keyboard back, for the view replacing the field (an empty
    /// tile's message box, which takes it with a hardware keyboard).
    func letGo() {
        hasLetGo = true
        resignFirstResponder()
    }

    // Esc comes as a key command, never as a press: something above
    // takes it first unless the field asks for it.
    override var keyCommands: [UIKeyCommand]? {
        let escape = UIKeyCommand(input: UIKeyCommand.inputEscape, modifierFlags: [], action: #selector(escapePressed))
        escape.wantsPriorityOverSystemBehavior = true
        return [escape]
    }

    // A turn later (`KeyCommandActions`): on iOS 26 the palette stayed on
    // screen when Esc closed it from here.
    @objc private func escapePressed() {
        KeyCommandActions.run { [weak self] in _ = self?.onKey?(.cancel) }
    }

    override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        var rest: Set<UIPress> = []
        for press in presses {
            if let key = press.key, let paletteKey = paletteKey(for: key), onKey?(paletteKey) == true {
                handledPresses.insert(key.keyCode)
                if paletteKey == .submit, letsGoOnSubmit?() == true { letGo() }
            } else {
                rest.insert(press)
            }
        }
        if !rest.isEmpty { super.pressesBegan(rest, with: event) }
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

    private func paletteKey(for key: UIKey) -> PaletteKey? {
        let flags = key.modifierFlags.intersection([.command, .control, .alternate, .shift])
        switch key.keyCode {
        case .keyboardEscape: return flags.isEmpty ? .cancel : nil
        case .keyboardReturnOrEnter, .keyboardReturn, .keypadEnter: return flags.isEmpty ? .submit : nil
        case .keyboardUpArrow: return flags.isEmpty ? .up : nil
        case .keyboardDownArrow: return flags.isEmpty ? .down : nil
        case .keyboardPageUp: return flags.isEmpty ? .pageUp : nil
        case .keyboardPageDown: return flags.isEmpty ? .pageDown : nil
        case .keyboardLeftArrow: return flags.isEmpty ? .left : nil
        case .keyboardRightArrow: return flags.isEmpty ? .right : nil
        case .keyboardTab:
            return flags.subtracting([.shift, .control]).isEmpty ? .tab(backward: flags.contains(.shift)) : nil
        case .keyboardDeleteOrBackspace:
            return flags.isEmpty && (text ?? "").isEmpty ? .deleteBackwardWhenEmpty : nil
        case .keyboardP: return flags == .control ? .up : nil
        case .keyboardN: return flags == .control ? .down : nil
        default: return nil
        }
    }
}
#endif
