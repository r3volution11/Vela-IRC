// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI
#if os(macOS)
import AppKit
#endif

extension View {
    /// A text field's prompt, `prompt`, in `color` on macOS 26 too: the
    /// color its `prompt:` text is given. macOS 27's SwiftUI draws the
    /// prompt in that color; macOS 26's hands the field only the plain
    /// string, which it draws in the system's gray, whatever the theme
    /// (#60). There, the field's own placeholder gets the color. Elsewhere
    /// this adds nothing.
    func promptColor(_ prompt: String, _ color: Color) -> some View {
        modifier(PromptColorModifier(prompt: prompt, color: color))
    }
}

private struct PromptColorModifier: ViewModifier {
    let prompt: String
    let color: Color

    @ViewBuilder
    func body(content: Content) -> some View {
        #if os(macOS)
        if #available(macOS 27, *) {
            content
        } else {
            content.background(PromptColorView(prompt: prompt, color: NSColor(color)))
        }
        #else
        content
        #endif
    }
}

#if os(macOS)
private struct PromptColorView: NSViewRepresentable {
    let prompt: String
    let color: NSColor

    func makeNSView(context: Context) -> PromptColorProbe { PromptColorProbe() }

    func updateNSView(_ probe: PromptColorProbe, context: Context) {
        probe.update(prompt: prompt, color: color)
    }
}

/// Behind a SwiftUI text field, on macOS 26: finds the field (the one
/// nearest with its prompt) and sets its placeholder to the prompt in its
/// color. Again as the field takes the keyboard, since its field editor
/// then draws the placeholder as it was given it, in gray. Nothing runs
/// while you type. (Vela's own AppKit fields, such as the settings
/// editor's `SuggestionTextField`, set their colored placeholder
/// themselves.)
final class PromptColorProbe: NSView {
    private var prompt = ""
    private var color = NSColor.placeholderTextColor
    private weak var field: NSTextField?
    /// The window's first responder, while this view is in the window.
    /// It holds this view weakly, and ends with it (or a new window's).
    private var responderObservation: NSKeyValueObservation?

    override init(frame: NSRect) {
        super.init(frame: frame)
        setAccessibilityElement(false)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    func update(prompt: String, color: NSColor) {
        guard prompt != self.prompt || color != self.color else { return }
        self.prompt = prompt
        self.color = color
        // On the next turn: SwiftUI gives the field its new prompt, the
        // plain one, in this same update.
        DispatchQueue.main.async { [weak self] in self?.apply() }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        // As the field takes the keyboard: once its field editor is set
        // up for it, on the next turn.
        responderObservation = window?.observe(\.firstResponder, options: [.new]) { @Sendable [weak self] _, _ in
            Task { @MainActor [weak self] in self?.responderChanged() }
        }
        DispatchQueue.main.async { [weak self] in self?.apply() }
    }

    private func responderChanged() {
        guard let editor = window?.firstResponder as? NSText else { return }
        if let field {
            guard editor.delegate === field else { return }
        }
        apply()
    }

    private func apply() {
        guard let window, !prompt.isEmpty,
              let field = field.flatMap({ $0.window === window ? $0 : nil }) ?? nearestField(in: window)
        else { return }
        self.field = field
        let font = field.font ?? .systemFont(ofSize: NSFont.systemFontSize)
        field.placeholderAttributedString = NSAttributedString(string: prompt, attributes: [.foregroundColor: color, .font: font])
        field.needsDisplay = true
        field.currentEditor()?.needsDisplay = true
    }

    /// The text field in `window` with this prompt whose middle is nearest
    /// this view's: the one it's behind.
    private func nearestField(in window: NSWindow) -> NSTextField? {
        guard let root = window.contentView else { return nil }
        let middle = convert(CGPoint(x: bounds.midX, y: bounds.midY), to: nil)
        var best: (field: NSTextField, distance: CGFloat)?
        func visit(_ view: NSView) {
            if let candidate = view as? NSTextField,
               (candidate.placeholderAttributedString?.string ?? candidate.placeholderString) == prompt {
                let frame = candidate.convert(candidate.bounds, to: nil)
                let distance = hypot(frame.midX - middle.x, frame.midY - middle.y)
                if distance < best?.distance ?? .infinity { best = (candidate, distance) }
            }
            view.subviews.forEach(visit)
        }
        visit(root)
        return best?.field
    }
}
#endif
