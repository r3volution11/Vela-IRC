// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI
#if os(iOS)
import UIKit
#endif

extension View {
    /// Room at the leading edge for iPadOS's window controls (close,
    /// minimize, full screen), which sit over a window's top-leading corner
    /// with Windowed Apps or Stage Manager. Without it, a header that starts
    /// at the window's edge had its first thing, the conversation's name or
    /// the sidebar's button, drawn under them.
    ///
    /// The room is what UIKit says the controls need where this view is
    /// (the safe area adapted to the window's corner, beyond the plain safe
    /// area), so it's none in full screen, on iPhone, and wherever the view
    /// isn't in the window's corner (beside a sidebar). Nothing on the Mac,
    /// whose headers leave room for the traffic lights themselves
    /// (`trafficLightInset(style:sidebarCollapsed:)`).
    ///
    /// `edge` is where the room goes: `.leading` for a header, which then
    /// starts after the controls; `.top` for a rail at the window's edge,
    /// too narrow to start after them, whose first button goes below them.
    /// `room`, when given, is told how much it is: a header that fits its
    /// buttons to its width counts it.
    func leavesRoomForWindowControls(_ edge: WindowControlsEdge = .leading, room: Binding<CGFloat>? = nil) -> some View {
        #if os(iOS)
        modifier(WindowControlsRoom(edge: edge, told: room))
        #else
        self
        #endif
    }
}

/// Where `leavesRoomForWindowControls(_:)` makes room.
enum WindowControlsEdge {
    case leading
    case top
}

#if os(iOS)
private struct WindowControlsRoom: ViewModifier {
    let edge: WindowControlsEdge
    let told: Binding<CGFloat>?
    @State private var room: CGFloat = 0

    func body(content: Content) -> some View {
        content
            .padding(edge == .leading ? .leading : .top, room)
            // Measured over the whole of it, padding included: its leading
            // edge stays where it is, so the room doesn't change what's
            // measured.
            .background {
                WindowControlsProbe(edge: edge) { measured in
                    if measured != room { room = measured }
                    if let told, told.wrappedValue != measured { told.wrappedValue = measured }
                }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
    }
}

/// Reports how far the window's top-leading controls reach into the view
/// it's behind, as it's laid out, moved or the window resized.
private struct WindowControlsProbe: UIViewRepresentable {
    let edge: WindowControlsEdge
    let onChange: (CGFloat) -> Void

    func makeUIView(context: Context) -> ProbeView {
        let view = ProbeView()
        view.edge = edge
        view.onChange = onChange
        view.isUserInteractionEnabled = false
        return view
    }

    func updateUIView(_ view: ProbeView, context: Context) {
        view.onChange = onChange
        view.report()
    }

    final class ProbeView: UIView {
        var edge = WindowControlsEdge.leading
        var onChange: ((CGFloat) -> Void)?
        private var reported: CGFloat?

        override func layoutSubviews() {
            super.layoutSubviews()
            report()
        }

        override func safeAreaInsetsDidChange() {
            super.safeAreaInsetsDidChange()
            report()
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            report()
        }

        func report() {
            guard let window else { return }
            let measured = max(0, max(ownRoom(), room(in: window)).rounded())
            guard measured != reported else { return }
            reported = measured
            // Not in the middle of SwiftUI's layout pass.
            DispatchQueue.main.async { [onChange] in onChange?(measured) }
        }

        /// What UIKit says the controls need where this view is: its safe
        /// area adapted to the window's corner, beyond its plain one.
        private func ownRoom() -> CGFloat {
            let plain = directionalEdgeInsets(for: .safeArea())
            switch edge {
            case .leading:
                return directionalEdgeInsets(for: .safeArea(cornerAdaptation: .horizontal)).leading - plain.leading
            case .top:
                return directionalEdgeInsets(for: .safeArea(cornerAdaptation: .vertical)).top - plain.top
            }
        }

        /// The same, worked out from the window's safe area and where this
        /// view is in it. A view SwiftUI lays out below the window's top
        /// safe area can get no safe area of its own at all, so `ownRoom()`
        /// was nothing there: in a window as narrow as an iPhone, the
        /// header's sidebar button, at the top-leading corner, sat under
        /// the controls.
        ///
        /// The controls' corner reaches as far in as the window's safe area
        /// adapted across (`.horizontal`) and as far down as it adapted
        /// downward (`.vertical`); none in full screen, where both are the
        /// plain safe area.
        private func room(in window: UIWindow) -> CGFloat {
            let plain = window.directionalEdgeInsets(for: .safeArea())
            let across = window.directionalEdgeInsets(for: .safeArea(cornerAdaptation: .horizontal)).leading
            let down = window.directionalEdgeInsets(for: .safeArea(cornerAdaptation: .vertical)).top
            guard across > plain.leading || down > plain.top else { return 0 }
            let frame = convert(bounds, to: window)
            let leading = window.effectiveUserInterfaceLayoutDirection == .rightToLeft
                ? window.bounds.width - frame.maxX : frame.minX
            // Only a view in the corner itself: from the window's leading
            // edge, and starting above the controls' bottom. One beside a
            // rail or a sidebar has them over its neighbor.
            guard leading <= plain.leading + 0.5, frame.minY < down else { return 0 }
            switch edge {
            case .leading:
                return max(0, across - leading) - max(0, plain.leading - leading)
            case .top:
                return max(0, down - frame.minY) - max(0, plain.top - frame.minY)
            }
        }
    }
}
#endif
