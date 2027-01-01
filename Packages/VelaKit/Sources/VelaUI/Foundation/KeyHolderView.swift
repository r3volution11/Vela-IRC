// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

#if os(iOS)
import UIKit

/// An invisible view that only holds a keyboard's keys: the messages', a
/// sheet's, the sidebar's and the others' that take the keys without
/// editing text. It draws nothing, no touch hits it, and it never brings up
/// the on-screen keyboard. On iOS 27.2 a plain view that was the first
/// responder got one as a menu opened, such as Settings' "Use a
/// high-contrast theme": its input view, an empty one, is what keeps the
/// keyboard down, and the keys still come to it.
class KeyHolderView: UIView {
    override var canBecomeFirstResponder: Bool { true }

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? { nil }

    override var inputView: UIView? { noKeyboard }

    /// Its own: UIKit puts the input view in the window's scene.
    private lazy var noKeyboard = UIView(frame: .zero)
}
#endif
