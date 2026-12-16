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
    func leavesRoomForWindowControls(_ edge: WindowControlsEdge = .leading) -> some View {
        #if os(iOS)
        modifier(WindowControlsRoom(edge: edge))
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
            guard window != nil else { return }
            let plain = directionalEdgeInsets(for: .safeArea())
            let room: CGFloat
            switch edge {
            case .leading:
                room = directionalEdgeInsets(for: .safeArea(cornerAdaptation: .horizontal)).leading - plain.leading
            case .top:
                room = directionalEdgeInsets(for: .safeArea(cornerAdaptation: .vertical)).top - plain.top
            }
            let measured = max(0, room.rounded())
            guard measured != reported else { return }
            reported = measured
            // Not in the middle of SwiftUI's layout pass.
            DispatchQueue.main.async { [onChange] in onChange?(measured) }
        }
    }
}
#endif
