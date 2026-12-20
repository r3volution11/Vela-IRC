// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

#if os(macOS)
import AppKit
import Testing
@testable import VelaUI

/// The main window's traffic lights (`TrafficLightPositioner`), in a real
/// titled window offscreen, set up as `WindowChrome` sets Vela's.
@MainActor
@Suite("Traffic lights", .serialized)
struct TrafficLightPositionerTests {
    private func makeWindow() -> NSWindow {
        let window = NSWindow(
            contentRect: CGRect(x: -9000, y: -9000, width: 900, height: 600),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.orderFrontRegardless()
        return window
    }

    private func container(of window: NSWindow) throws -> NSView {
        try #require(window.standardWindowButton(.closeButton)?.superview?.superview)
    }

    @Test func theTitleBarKeepsToTheButtons() throws {
        let window = makeWindow()
        defer { window.orderOut(nil) }
        let positioner = TrafficLightPositioner()
        positioner.attach(to: window)
        defer { positioner.detach() }
        let container = try container(of: window)
        #expect(container.frame.height == 52)
        #expect(container.frame.width < 120, "only as wide as the buttons, so it never swallows clicks meant for the header")
    }

    /// macOS 26 drew the window's rounded border across the small title-bar
    /// container: a plate behind the buttons, rounded at both top corners.
    /// 27 draws none, and Vela leaves its title bar alone there.
    @Test func noPlateBehindTheButtons() throws {
        let window = makeWindow()
        defer { window.orderOut(nil) }
        let container = try container(of: window)
        let decorations = container.subviews.filter(TrafficLightPositioner.isTitlebarDecoration)
        let hiddenBefore = decorations.map(\.isHidden)
        let positioner = TrafficLightPositioner()
        positioner.attach(to: window)
        defer { positioner.detach() }

        if #available(macOS 27, *) {
            #expect(decorations.map(\.isHidden) == hiddenBefore)
        } else {
            #expect(!decorations.isEmpty, "macOS 26's title bar has its decoration view")
            #expect(decorations.allSatisfy { $0.isHidden })

            // Shown again (as AppKit might), it's hidden at the next layout,
            // the rail's stacked buttons included.
            decorations.forEach { $0.isHidden = false }
            positioner.update(.vertical(columnWidth: SidebarMetrics.railWidth))
            #expect(decorations.allSatisfy { $0.isHidden })
        }
    }
}
#endif
