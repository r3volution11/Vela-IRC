// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

// Mac-only: window activation and the AppKit first responder.
#if os(macOS)

#if os(macOS)
import AppKit
#else
import UIKit
#endif
import SwiftUI

/// A view the keyboard focus is moved to on purpose, to go through a list
/// with the keyboard (the sidebar, the messages, the member list, Activity).
/// Bringing Vela to the front leaves the focus there.
protocol KeyboardNavigationView: NSView {}

/// Bringing Vela to the front (a global shortcut, ⌘Tab, the Dock) puts the
/// keyboard focus in the message box, so what you type goes there. The focus
/// stays where it was in another text field (the command palette, search),
/// in a list you're going through with the keyboard, and in an expanded
/// video. A click that brings Vela forward goes where you clicked.
@MainActor
enum ActivationFocus {
    /// Whether the focus at `responder` gives way to the message box.
    static func movesToMessageBox(from responder: NSResponder?) -> Bool {
        guard let responder else { return true }
        // Already there.
        if responder is ComposerNSTextView { return false }
        // A text field's editor: keep typing there. Selected message text
        // (not editable) gives way.
        if let textView = responder as? NSTextView { return !textView.isEditable }
        if responder is KeyboardNavigationView { return false }
        return true
    }

    /// Moves the focus in `window` to its message box, if it should go there.
    static func settle(_ window: NSWindow, uiState: UIState) {
        // Keys go to an expanded video, not the message box behind it.
        guard EmbedPlayerStore.shared.expandedKey == nil,
              movesToMessageBox(from: window.firstResponder)
        else { return }
        uiState.focusInput()
    }
}

/// Watches for Vela coming to the front, for the main window's focus.
struct ActivationFocusBridge: NSViewRepresentable {
    let uiState: UIState

    func makeCoordinator() -> Coordinator { Coordinator(uiState: uiState) }

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        context.coordinator.view = view
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {}

    @MainActor
    final class Coordinator {
        let uiState: UIState
        weak var view: NSView?
        private var observer: NSObjectProtocol?

        init(uiState: UIState) {
            self.uiState = uiState
            observer = NotificationCenter.default.addObserver(
                forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.appBecameActive() }
            }
        }

        isolated deinit {
            if let observer { NotificationCenter.default.removeObserver(observer) }
        }

        private func appBecameActive() {
            // A click brought Vela forward: the focus goes where you clicked.
            guard NSEvent.pressedMouseButtons == 0 else { return }
            // After AppKit has made the window key again.
            DispatchQueue.main.async { [weak self] in
                guard let self, let window = self.view?.window, window.isKeyWindow else { return }
                ActivationFocus.settle(window, uiState: self.uiState)
            }
        }
    }
}

#endif
