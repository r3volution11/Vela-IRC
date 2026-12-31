// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI
import VelaCore
import VelaStore

/// Tabs in the title bar give way to another layout where they don't fit
/// (`tabs.titleBarFallback`): on an iPhone held upright, in a narrow window,
/// with several networks or big text, the networks and the title bar's
/// buttons left no room for a single channel tab.
///
/// The rule counts channel tabs at their narrowest: fewer than three fit
/// beside the networks, and the fallback layout shows; four fit again, and
/// the title bar's tabs come back. The tab's width between the two keeps a
/// window resized across the edge from flipping back and forth.
///
/// How it knows: while the title bar's tabs show, their row measures its
/// room (`measuresTitleBarTabRoom`), and the window's width less that room
/// is what everything else in the title bar takes. While the fallback
/// shows, the window's width less that tells what the tabs would get
/// (`TitleBarFallbackTracking`). Measured as the window is laid out, never
/// per tab or per frame.
nonisolated enum TitleBarFallback {
    /// Fewer channel tabs than this fitting switches to the fallback.
    static let minimumTabs = 3
    /// This many fitting again switches back.
    static let returningTabs = 4

    /// How many channel tabs at their narrowest fit in `room` points, each
    /// taking `slot` (a tab's minimum width and the gap after it).
    static func tabsThatFit(room: CGFloat, slot: CGFloat) -> Int {
        guard slot > 0, room > 0 else { return 0 }
        return Int((room / slot).rounded(.down))
    }

    /// Whether the fallback shows, from whether it did and how many tabs
    /// fit now.
    static func isActive(wasActive: Bool, tabsThatFit: Int) -> Bool {
        wasActive ? tabsThatFit < returningTabs : tabsThatFit < minimumTabs
    }
}

/// What a window knows about its title bar's room for tabs
/// (`UIState.titleBarFit`).
struct TitleBarFit: Equatable {
    /// The fallback layout shows in place of the title bar's tabs.
    var isActive = false
    /// The window's width that isn't the tabs' room (the networks, the
    /// title bar's buttons, a member list beside it), measured while the
    /// title bar's tabs showed. Nil until then.
    var fixedWidth: CGFloat?
    /// A channel tab's minimum width and the gap after it.
    var slot: CGFloat?
    /// The window's width, as last laid out.
    var windowWidth: CGFloat = 0

    /// The title bar's tabs, measured with `room` for channel tabs.
    mutating func measured(tabRoom room: CGFloat, slot: CGFloat) {
        guard !isActive else { return }
        self.slot = slot
        fixedWidth = windowWidth > 0 ? windowWidth - room : nil
        isActive = TitleBarFallback.isActive(wasActive: false, tabsThatFit: TitleBarFallback.tabsThatFit(room: room, slot: slot))
    }

    /// The window laid out `width` wide. While the fallback shows, the
    /// title bar's tabs come back once four would fit; with nothing
    /// measured yet, a wide (regular) window tries them, which measures.
    mutating func windowResized(to width: CGFloat, isCompact: Bool) {
        guard width != windowWidth else { return }
        windowWidth = width
        guard isActive else { return }
        if let fixedWidth, let slot {
            let fit = TitleBarFallback.tabsThatFit(room: width - fixedWidth, slot: slot)
            isActive = TitleBarFallback.isActive(wasActive: true, tabsThatFit: fit)
        } else if !isCompact {
            isActive = false
        }
    }
}

extension ChatStyle {
    /// The layout that shows: with tabs in the title bar and the fallback
    /// active, `fallback`'s in place of them.
    func applyingTitleBarFallback(_ fallback: TabTitleBarFallback, isActive: Bool) -> ChatStyle {
        guard isActive, navigationStyle == .tabs, tabPlacement == .titleBar else { return self }
        var style = self
        switch fallback {
        case .top: style.tabPlacement = .top
        case .bottom: style.tabPlacement = .bottom
        case .sidebar: style.navigationStyle = .sidebar
        case .focus: style.navigationStyle = .focus
        case .none: break
        }
        return style
    }
}

extension View {
    /// The main window's tracking of `UIState.titleBarFit`: its width, and
    /// starting over when what the title bar holds changes (the layout, the
    /// networks, the text size). On iPhone and in a narrow iPad window
    /// (compact), the fallback starts out showing: the title bar never has
    /// room there for three channel tabs beside its buttons.
    func tracksTitleBarFallback() -> some View {
        modifier(TitleBarFallbackTracking())
    }

    /// On the title bar's channel row, or the tiles' row while the tiles
    /// show: measures the room its tabs get (`room`, already less the
    /// row's insets and what else it holds), for `UIState.titleBarFit`.
    func measuresTitleBarTabRoom(isTitleBar: Bool, slot: CGFloat, room: @escaping (CGFloat) -> CGFloat) -> some View {
        modifier(TitleBarTabRoom(isTitleBar: isTitleBar, slot: slot, room: room))
    }
}

private struct TitleBarFallbackTracking: ViewModifier {
    @Environment(AppModel.self) private var app
    @Environment(UIState.self) private var uiState
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// What the title bar holds: when it changes, what was measured no
    /// longer says what fits.
    private var contents: [String] {
        let settings = app.settings
        let shown = uiState.shownWindowLayout(settings: settings)
        return [
            shown.navigation.rawValue, shown.tabPlacement.rawValue,
            settings[.tabsTitleBarFallback].rawValue, settings[.tabsServerRow].rawValue,
            "\(settings[.tabsHeight])", "\(TabActions.networkTabs(app: app).count)", "\(dynamicTypeSize)",
            "\(uiState.isCompactLayout)",
        ]
    }

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGFloat.self) { $0.size.width.rounded() } action: { width in
                uiState.titleBarFit.windowResized(to: width, isCompact: uiState.isCompactLayout)
            }
            .onChange(of: contents, initial: true) {
                let width = uiState.titleBarFit.windowWidth
                var fit = TitleBarFit()
                fit.windowWidth = width
                fit.isActive = uiState.isCompactLayout
                uiState.titleBarFit = fit
            }
    }
}

private struct TitleBarTabRoom: ViewModifier {
    @Environment(UIState.self) private var uiState
    let isTitleBar: Bool
    let slot: CGFloat
    let room: (CGFloat) -> CGFloat

    func body(content: Content) -> some View {
        if isTitleBar {
            content.onGeometryChange(for: CGFloat.self) { $0.size.width.rounded() } action: { width in
                uiState.titleBarFit.measured(tabRoom: room(width), slot: slot)
            }
        } else {
            content
        }
    }
}
