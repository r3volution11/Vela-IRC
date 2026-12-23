// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI
#if os(iOS)
import UIKit
#endif

/// What a text field holds, for what the keyboard does to it as it's typed.
enum TextTyping: Sendable {
    /// Names, addresses, commands and words to match: nicks, servers,
    /// highlight words and the like. Kept as typed: no automatic capitals,
    /// autocorrect or smart punctuation on iPhone and iPad (#106: "r3v"
    /// became "R3v"), and no autocorrect on the Mac.
    case verbatim
    /// Sentences, such as a kick reason or a theme's description: the
    /// keyboard's capitals and corrections, as in a message.
    case prose
}

extension View {
    /// The keyboard's behavior for a text field holding `typing`. It
    /// changes nothing about how the field looks.
    func typing(_ typing: TextTyping) -> some View {
        modifier(TextTypingModifier(typing: typing))
    }
}

private struct TextTypingModifier: ViewModifier {
    let typing: TextTyping

    @ViewBuilder
    func body(content: Content) -> some View {
        switch typing {
        case .verbatim:
            // On the Mac a field's editor never capitalizes or makes quotes
            // and dashes smart, and corrects only with its spelling checked;
            // this turns the correcting off for certain.
            content
                .autocorrectionDisabled()
                #if os(iOS)
                .textInputAutocapitalization(.never)
                .background(PlainPunctuation().accessibilityHidden(true))
                #endif
        case .prose:
            // Nothing set, so nothing changes: an explicit "don't disable"
            // would turn on the Mac's spelling underlines.
            content
        }
    }
}

#if os(iOS)
/// Behind a field kept as typed, on iPhone and iPad: turns off the smart
/// quotes, dashes and spacing of the UIKit view SwiftUI draws the field
/// with, which no SwiftUI modifier reaches. With them, "don't" became
/// "don’t", a highlight word that never matches what IRC sends.
private struct PlainPunctuation: UIViewRepresentable {
    func makeUIView(context: Context) -> PlainPunctuationView { PlainPunctuationView() }

    func updateUIView(_ view: PlainPunctuationView, context: Context) {
        view.apply()
    }
}

/// Finds the text field (or text view) it's behind, the one whose middle
/// is nearest its own, once it's in a window and again only if SwiftUI
/// replaces the field. While you type it only checks that it still has
/// the field.
final class PlainPunctuationView: UIView {
    private weak var input: UIView?
    /// Looks a few times at most, on the next turns too, for a field laid
    /// out after this view; then waits for a new window.
    private var searches = 0
    private static let maxSearches = 4

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        isAccessibilityElement = false
        accessibilityElementsHidden = true
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        searches = 0
        apply()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        apply()
    }

    func apply() {
        guard let window, !bounds.isEmpty else { return }
        if let input, input.window === window { return }
        guard searches < Self.maxSearches else { return }
        searches += 1
        guard let found = nearestInput() else {
            DispatchQueue.main.async { [weak self] in self?.apply() }
            return
        }
        input = found
        searches = 0
        Self.turnOffSmartPunctuation(found)
    }

    /// Smart quotes, dashes and spacing off. The keyboard reads them as the
    /// field takes it, so a field that has it already reloads it.
    static func turnOffSmartPunctuation(_ view: UIView) {
        switch view {
        case let field as UITextField:
            guard field.smartQuotesType != .no || field.smartDashesType != .no || field.smartInsertDeleteType != .no else { return }
            field.smartQuotesType = .no
            field.smartDashesType = .no
            field.smartInsertDeleteType = .no
            if field.isFirstResponder { field.reloadInputViews() }
        case let text as UITextView:
            guard text.smartQuotesType != .no || text.smartDashesType != .no || text.smartInsertDeleteType != .no else { return }
            text.smartQuotesType = .no
            text.smartDashesType = .no
            text.smartInsertDeleteType = .no
            if text.isFirstResponder { text.reloadInputViews() }
        default:
            break
        }
    }

    /// The editable text field or text view whose middle is inside this
    /// view and nearest its middle: looked for among this view's nearest
    /// ancestors' subviews, where SwiftUI puts the field beside it, not
    /// over the whole window.
    private func nearestInput() -> UIView? {
        let frame = convert(bounds, to: nil)
        let middle = CGPoint(x: frame.midX, y: frame.midY)
        var best: (view: UIView, distance: CGFloat)?
        func visit(_ view: UIView) {
            let editable = (view as? UITextField)?.isEnabled ?? (view as? UITextView)?.isEditable ?? false
            if editable {
                let candidate = view.convert(view.bounds, to: nil)
                let center = CGPoint(x: candidate.midX, y: candidate.midY)
                let distance = hypot(center.x - middle.x, center.y - middle.y)
                if frame.contains(center), distance < best?.distance ?? .infinity { best = (view, distance) }
                return
            }
            view.subviews.forEach(visit)
        }
        var ancestor = superview
        for _ in 0..<Self.ancestorsToSearch {
            guard let current = ancestor else { break }
            visit(current)
            if let best { return best.view }
            ancestor = current.superview
        }
        return nil
    }

    private static let ancestorsToSearch = 6
}
#endif
