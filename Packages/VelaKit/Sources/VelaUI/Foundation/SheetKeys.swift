// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI

extension View {
    /// On iPhone and iPad, a sheet that takes a keyboard's keys from the
    /// window behind it as it opens, so its own shortcuts reach it, such as
    /// ⌘F in Settings → Advanced. (The Mac's Settings is a window of its
    /// own, which has them.)
    ///
    /// With the keys in the message box, opening Settings left them behind
    /// it: the message box gives them up (#163), and the window's hosting
    /// view took them, outside the sheet's responder chain, so none of the
    /// sheet's shortcuts matched (#207). With nothing holding the keys,
    /// UIKit finds a sheet's shortcuts by itself; with a field in the sheet
    /// holding them, this leaves them there.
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

    override func didMoveToWindow() {
        super.didMoveToWindow()
        guard window != nil else { return }
        // On the next turn: never while SwiftUI is updating the window.
        DispatchQueue.main.async { [weak self] in self?.claimFromBehind() }
    }

    /// Becomes the first responder unless a view in this sheet already is.
    func claimFromBehind() {
        guard window != nil, !isFirstResponder else { return }
        if let holder = UIResponder.velaFirstResponder as? UIView, !(holder is UIWindow),
           let sheet = presentedView, holder.isDescendant(of: sheet) {
            return
        }
        _ = becomeFirstResponder()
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
