// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

#if os(macOS)
import AppKit
#else
import UIKit
#endif
import SwiftUI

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

    var body: some View {
        #if os(macOS)
        PaletteTextFieldView(
            text: $text, placeholder: placeholder, accessibilityLabel: accessibilityLabel, accessibilityHint: accessibilityHint,
            font: font, textColor: textColor, caretColor: caretColor, selectionColor: selectionColor,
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
            takesFocus: takesFocus, onTextChange: onTextChange, onKey: onKey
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
    }

    private func apply(to field: PaletteTextField) {
        field.font = font
        field.textColor = textColor
        field.caretColor = caretColor
        field.selectionColor = selectionColor
        field.setAccessibilityLabel(accessibilityLabel)
        field.setAccessibilityHelp(accessibilityHint)
        field.setAccessibilityPlaceholderValue(placeholder)
        field.applyEditorColors()
    }

    final class Coordinator: NSObject, NSTextFieldDelegate {
        var parent: PaletteTextFieldView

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
                return parent.onKey(.submit)
            case #selector(NSResponder.cancelOperation(_:)):
                return parent.onKey(.cancel)
            case #selector(NSResponder.deleteBackward(_:)):
                return textView.string.isEmpty && parent.onKey(.deleteBackwardWhenEmpty)
            case #selector(NSResponder.insertTab(_:)), #selector(NSResponder.insertBacktab(_:)):
                // The focus stays in the field.
                _ = parent.onKey(.tab(backward: selector == #selector(NSResponder.insertBacktab(_:))))
                return true
            default:
                return false
            }
        }
    }
}

/// Takes first responder when it joins a window and colors its field editor.
final class PaletteTextField: NSTextField {
    var caretColor: NSColor = .textColor
    var selectionColor: NSColor = .selectedTextBackgroundColor
    /// ⌃Tab (`false`) or ⌃⇧Tab (`true`) while the field has focus: no key
    /// binding sends those to the field editor, so they come here as key
    /// equivalents.
    var onControlTab: ((Bool) -> Void)?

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
        guard window != nil else { return }
        focus()
        // The window may still be settling (the palette opens during a
        // SwiftUI update); make sure focus sticks.
        DispatchQueue.main.async { [weak self] in self?.focus() }
    }

    private func focus() {
        guard let window, window.firstResponder !== currentEditor() else { return }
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
        if accepted { applyEditorColors() }
        return accepted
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
        update(field)
        return field
    }

    func updateUIView(_ field: PaletteUITextField, context: Context) {
        context.coordinator.parent = self
        update(field)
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
    }

    final class Coordinator: NSObject, UITextFieldDelegate {
        var parent: PaletteUITextFieldView

        init(parent: PaletteUITextFieldView) {
            self.parent = parent
        }

        @objc func textChanged(_ field: UITextField) {
            let value = field.text ?? ""
            parent.text = value
            parent.onTextChange(value)
        }

        // Return, on either keyboard.
        func textFieldShouldReturn(_ field: UITextField) -> Bool {
            _ = parent.onKey(.submit)
            return false
        }
    }
}

final class PaletteUITextField: UITextField {
    var onKey: ((PaletteKey) -> Bool)?
    /// Take the keyboard once in a window (`PaletteSearchField.takesFocus`).
    var wantsFocusOnAttach = false
    /// Keys handled here, whose releases UIKit mustn't see either.
    private var handledPresses: Set<UIKeyboardHIDUsage> = []

    override func didMoveToWindow() {
        super.didMoveToWindow()
        guard window != nil, wantsFocusOnAttach else { return }
        wantsFocusOnAttach = false
        DispatchQueue.main.async { [weak self] in _ = self?.becomeFirstResponder() }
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
