// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI

extension View {
    /// On iPhone and iPad, a sheet that takes a keyboard's keys from the
    /// window behind it as it opens, so its own shortcuts reach it, such as
    /// ⌘F in Settings → Advanced, Esc in a Recap or Return in Find
    /// Channels, and gives them back as it closes, as a Mac's window does
    /// when its sheet goes. (The Mac's Settings is a window of its own,
    /// which has them.) Every sheet Vela shows has it, after its
    /// `sheetCorners()`: `SheetKeysSourceTests` checks the sources.
    ///
    /// With the keys in the message box, opening Settings left them behind
    /// it: the message box gives them up (#163), and the window's hosting
    /// view took them, outside the sheet's responder chain, so none of the
    /// sheet's shortcuts matched (#207). Other sheets lost them the same
    /// way a second or so after opening, with a nick started in the message
    /// box, and the messages kept them outright, with what they answer: Esc
    /// didn't close a Recap over them, and ↑ and ↓ moved the selection
    /// behind it (#221). With nothing holding the keys, UIKit finds a
    /// sheet's shortcuts by itself; with a field in the sheet holding them,
    /// this leaves them there.
    func takesKeysFromBehind() -> some View {
        #if os(iOS)
        background {
            SheetKeysResponder()
                .frame(width: 0, height: 0)
                .accessibilityHidden(true)
        }
        #else
        self
        #endif
    }
}

#if os(iOS)
import UIKit

private struct SheetKeysResponder: UIViewRepresentable {
    func makeUIView(context: Context) -> SheetKeysResponderView {
        SheetKeysResponderView()
    }

    func updateUIView(_ view: SheetKeysResponderView, context: Context) {}
}

/// Draws nothing, lets every touch through, and brings up no on-screen
/// keyboard: it only holds the keys for the sheet it's in.
final class SheetKeysResponderView: UIView {
    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        isAccessibilityElement = false
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    override var canBecomeFirstResponder: Bool { true }

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? { nil }

    /// What had the keys behind the sheet as this took them, such as the
    /// messages or the sidebar: they get them back as the sheet goes. (The
    /// message box takes back its own, `ComposerTextView`.)
    private weak var keysBefore: UIView?

    override func didMoveToWindow() {
        super.didMoveToWindow()
        guard window != nil else { return }
        // On the next turn: never while SwiftUI is updating the window.
        DispatchQueue.main.async { [weak self] in self?.claimFromBehind() }
    }

    override func willMove(toWindow newWindow: UIWindow?) {
        if newWindow == nil { giveBack() }
        super.willMove(toWindow: newWindow)
    }

    /// Becomes the first responder unless a view in this sheet already is.
    func claimFromBehind() {
        guard window != nil, !isFirstResponder else { return }
        let holder = (UIResponder.velaFirstResponder as? UIView).flatMap { $0 is UIWindow ? nil : $0 }
        if let holder, let sheet = presentedView, holder.isDescendant(of: sheet) { return }
        if becomeFirstResponder() { keysBefore = holder }
    }

    /// As the sheet goes: the keys back to what had them before it, unless
    /// something outside the sheet has taken them since.
    private func giveBack() {
        guard let keys = keysBefore else { return }
        keysBefore = nil
        guard keys.window != nil else { return }
        if let holder = UIResponder.velaFirstResponder as? UIView, !(holder is UIWindow), holder !== self,
           !(presentedView.map(holder.isDescendant(of:)) ?? false) {
            return
        }
        _ = keys.becomeFirstResponder()
    }

    /// The view of the presented view controller this is in: the sheet's,
    /// whose children (a navigation stack's panes) are in it too.
    private var presentedView: UIView? {
        var responder: UIResponder? = self
        while let current = responder {
            if var controller = current as? UIViewController, controller.presentingViewController != nil {
                while let parent = controller.parent { controller = parent }
                return controller.view
            }
            responder = current.next
        }
        return nil
    }
}
#endif
