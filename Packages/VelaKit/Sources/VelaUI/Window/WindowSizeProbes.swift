// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

#if os(macOS)
import AppKit
#else
import UIKit
#endif
import SwiftUI
import VelaStore

// What feeds a window's `WindowSizes`: its size as it's laid out, and what's
// live, from the window itself (the Mac's live resize and full screen, an
// iPhone or iPad turning) and from what's dragged. Each is on the window's
// root, or on the divider dragged: nothing per row, and nothing at all
// while the window sizes are off (`WindowSizeFeature`), when these leave
// the view as it was.

extension View {
    /// The window's size, for its `WindowSizes` (`UIState.windowSizes`):
    /// on the window's root, measured as it's laid out (on iPhone and
    /// iPad, inside the safe area, and as if the keyboard were down), with
    /// what makes it live.
    func measuresWindowSize() -> some View {
        modifier(WindowSizeMeasuring())
    }

    /// While `isOn` (a divider dragged), `change` is live for the window's
    /// sizes: nothing commits until it ends.
    func windowSizeLive(_ change: WindowSizes.LiveChange, isOn: Bool) -> some View {
        modifier(WindowSizeLiveChange(change: change, isOn: isOn))
    }
}

private struct WindowSizeMeasuring: ViewModifier {
    @Environment(UIState.self) private var uiState
    @Environment(\.chatStyle) private var style

    func body(content: Content) -> some View {
        let sizes = uiState.windowSizes
        if sizes.isActive {
            let em = style.fontSize
            content
                .background {
                    Color.clear
                        #if os(iOS)
                        // A short window is short with the keyboard down:
                        // the keyboard coming up changes nothing.
                        .ignoresSafeArea(.keyboard)
                        #endif
                        .onGeometryChange(for: CGSize.self) { $0.size } action: { size in
                            sizes.measure(window: size, em: em)
                        }
                }
                .onChange(of: em) { _, em in sizes.measureWindowAgain(em: em) }
                #if os(macOS)
                .background(LiveResizeProbe(sizes: sizes))
                #else
                .background(SizeTransitionProbe(sizes: sizes))
                #endif
        } else {
            content
        }
    }
}

private struct WindowSizeLiveChange: ViewModifier {
    /// Optional: a divider can be drawn where there's no window state.
    @Environment(UIState.self) private var uiState: UIState?
    let change: WindowSizes.LiveChange
    let isOn: Bool

    func body(content: Content) -> some View {
        if let sizes = uiState?.windowSizes, sizes.isActive {
            content
                .onChange(of: isOn) { _, on in
                    if on { sizes.beginLive(change) } else { sizes.endLive(change) }
                }
                .onDisappear {
                    if isOn { sizes.endLive(change) }
                }
        } else {
            content
        }
    }
}

#if os(macOS)
/// The Mac's window resized by an edge, or going into or out of full
/// screen: live for its `WindowSizes`, from AppKit's notifications (SwiftUI
/// says nothing of a live resize). A window tiled, zoomed or resized by a
/// script has no live resize: its sizes commit once it rests.
struct LiveResizeProbe: NSViewRepresentable {
    let sizes: WindowSizes

    func makeNSView(context: Context) -> ProbeView {
        ProbeView(sizes: sizes)
    }

    func updateNSView(_ view: ProbeView, context: Context) {}

    static func dismantleNSView(_ view: ProbeView, coordinator: ()) {
        view.stop()
    }

    final class ProbeView: NSView {
        private let sizes: WindowSizes
        private var observers: [NSObjectProtocol] = []

        init(sizes: WindowSizes) {
            self.sizes = sizes
            super.init(frame: .zero)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            stop()
            guard let window else { return }
            let changes: [(Notification.Name, WindowSizes.LiveChange, Bool)] = [
                (NSWindow.willStartLiveResizeNotification, .windowResize, true),
                (NSWindow.didEndLiveResizeNotification, .windowResize, false),
                (NSWindow.willEnterFullScreenNotification, .fullScreen, true),
                (NSWindow.didEnterFullScreenNotification, .fullScreen, false),
                (NSWindow.willExitFullScreenNotification, .fullScreen, true),
                (NSWindow.didExitFullScreenNotification, .fullScreen, false),
            ]
            for (name, change, begins) in changes {
                observers.append(NotificationCenter.default.addObserver(forName: name, object: window, queue: .main) { [sizes] _ in
                    MainActor.assumeIsolated {
                        if begins { sizes.beginLive(change) } else { sizes.endLive(change) }
                    }
                })
            }
        }

        func stop() {
            observers.forEach(NotificationCenter.default.removeObserver)
            observers.removeAll()
            sizes.endLive(.windowResize)
            sizes.endLive(.fullScreen)
        }
    }
}
#else
/// An iPhone or iPad turning, or its window resized by Stage Manager or a
/// split: UIKit says so before it lays the new size out, and the sizes are
/// live until the turn ends, as a Mac window's are through a live resize.
/// The turn lays the conversation out at its new size in the style it
/// had, as with the window sizes off, and the new sizes commit once it's
/// over. Where no transition is reported, the window's sizes commit once
/// it rests.
///
/// Not committed before the turn, though that would lay the new style out
/// once rather than twice: UIKit animates the turn's layout, the list's
/// scroll offset with it, from where it was on screen. Rows in another
/// message style are new views, laid out where they end up with nothing
/// to animate from, so as the offset slid to the newest line the list
/// showed whatever was there on the way: older messages, or nothing past
/// the end (an iPhone turned sideways into Columns, for about 0.4 s). And
/// the sizes before a turn are a guess: a Plus or Pro Max's counted the
/// room its sideways safe area takes as the conversation's, so Columns
/// showed as the turn began, then Modern again once it ended.
struct SizeTransitionProbe: UIViewControllerRepresentable {
    let sizes: WindowSizes

    func makeUIViewController(context: Context) -> ProbeController {
        ProbeController(sizes: sizes)
    }

    func updateUIViewController(_ controller: ProbeController, context: Context) {}

    static func dismantleUIViewController(_ controller: ProbeController, coordinator: ()) {
        controller.sizes.endLive(.sizeTransition)
    }

    final class ProbeController: UIViewController {
        let sizes: WindowSizes

        init(sizes: WindowSizes) {
            self.sizes = sizes
            super.init(nibName: nil, bundle: nil)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

        override func loadView() {
            let view = UIView()
            view.isUserInteractionEnabled = false
            view.isAccessibilityElement = false
            self.view = view
        }

        override func viewWillTransition(to size: CGSize, with coordinator: any UIViewControllerTransitionCoordinator) {
            super.viewWillTransition(to: size, with: coordinator)
            guard let old = view.window?.bounds.size, old != size else { return }
            sizes.beginLive(.sizeTransition)
            coordinator.animate(alongsideTransition: nil) { [sizes] _ in
                sizes.endLive(.sizeTransition)
            }
        }
    }
}
#endif
