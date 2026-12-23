// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

// Mac-only: the Mac's window shell. iPhone and iPad have their own layouts.
#if os(macOS)

#if os(macOS)
import AppKit
#else
import UIKit
#endif
import SwiftUI
import VelaCore
import VelaIntelligence
import VelaStore
import VelaTheme

/// The main window: sidebar | chat | member list, all drawn with theme
/// tokens. A custom split (not NavigationSplitView) keeps the system glass
/// sidebar from overriding the theme; themes opt into macOS materials with
/// `vibrancy` (see `SurfaceFill` and `ThemeVibrancy`).
///
/// Making room for the conversation (`navigation.whenNoRoom`, Keep Both
/// Open by default on the Mac), it decides what fits as it's laid out,
/// from the window's width (`PaneDefaults`): the member list starts hidden
/// where it doesn't fit beside the sidebar and a readable conversation,
/// and shown there, the sidebar steps back under the conversation to its
/// rail.
///
/// In a Medium or Narrow window (Vela 2.7, `WindowSizes`, by the window's
/// committed size), the sidebar steps back to its rail whenever the member
/// list shows, room or not (`PanePick.railByMembers`); the Mac has no
/// panels. A size's commit lays that out at once, without the slide that
/// showing or hiding the list has.
struct MainWindowView: View {
    @Environment(AppModel.self) private var app
    @Environment(UIState.self) private var uiState
    @Environment(\.theme) private var theme
    @Environment(\.effectiveVibrancy) private var vibrancy
    @Environment(\.appearsActive) private var appearsActive
    @Environment(\.chatStyle) private var style
    /// With Reduce Motion the member list appears in place, without sliding in.
    @Environment(\.reducesMotion) private var reduceMotion

    /// The member list's width while its divider is dragged (see `PaneDivider`).
    @State private var memberListDragWidth: Double?

    /// Stacked vertically inside the narrow rail, side by side whenever the
    /// sidebar (or the hover-expanded rail) is wide enough.
    private var trafficLightLayout: TrafficLightLayout {
        // A sidebar stepped back shows its rail too.
        let usesRail = style.navigationStyle == .sidebar
            && (app.settings[.sidebarCollapsed] || PaneRoom.shared.sidebarSteppedBack)
            && !uiState.isRailHoverExpanded
        if usesRail { return .vertical(columnWidth: SidebarMetrics.railWidth) }
        // Tabs on top above several tiles: the network row is the title
        // strip, a little shorter than a header (`StripTabStack`).
        if app.tilesOnScreen, style.navigationStyle == .tabs, style.tabPlacement == .top {
            return .horizontal(stripHeight: StripTabStack.windowTopRowHeight)
        }
        return .horizontal(stripHeight: 52)
    }

    var body: some View {
        let settings = app.settings
        let selectedBuffer = app.selectedBuffer
        let usesSidebar = style.navigationStyle == .sidebar
        let makesRoom = settings.makesRoomForConversation
        // Vela's pick for the window's size: `own` while the window sizes
        // are off, and until the window is measured.
        let pick = settings.panePick(at: uiState.windowSizes.window, navigation: style.navigationStyle, chosen: style.bySize.windowLayout)
        let byRail = pick == .railByMembers

        // The window's width as it's laid out, for what fits (unread with
        // Keep Both Open, the Mac's default, which lays out as it always has).
        GeometryReader { proxy in
            let wide = settings.widePanes(
                navigation: style.navigationStyle, fontSize: style.fontSize,
                window: makesRoom || byRail ? Double(proxy.size.width) : nil, isChannel: selectedBuffer?.kind == .channel,
                pick: pick
            )
            let stepsBack = wide.sidebarStepsBack
            HStack(spacing: 0) {
                if usesSidebar {
                    // Stepped back, it keeps its width under the
                    // conversation, which covers all but its rail.
                    SidebarContainer()
                        .environment(\.sidebarStepsBack, stepsBack)
                        .frame(width: stepsBack ? SidebarMetrics.railWidth : nil, alignment: .leading)
                }

                HStack(spacing: 0) {
                    ChatColumnView()
                        .frame(minWidth: 360, maxWidth: .infinity, maxHeight: .infinity)

                    if wide.showsMembers, let buffer = selectedBuffer, let session = app.selectedSession {
                        PaneDivider(
                            width: settings[.memberListWidth],
                            range: 120...320,
                            edge: .trailing,
                            colorKey: ThemeKey.memberListBorder,
                            liveWidth: $memberListDragWidth
                        ) { settings[.memberListWidth] = $0 }
                        MemberListView(buffer: buffer, session: session)
                            .frame(width: memberListDragWidth ?? settings[.memberListWidth])
                            .transition(reduceMotion ? .identity : .move(edge: .trailing))
                    }
                }
                // Over a sidebar that steps back under it.
                .modifier(OverSteppedBackSidebar(isOn: (makesRoom || byRail) && usesSidebar, stepsBack: stepsBack))
            }
            // Showing or hiding the list slides; a size's commit, whose
            // transaction turns animations off (`WindowSizes.commit`), lays
            // its panes out at once.
            .animation(reduceMotion ? nil : .snappy(duration: 0.2), value: wide.showsMembers)
            .animation(reduceMotion ? nil : .snappy(duration: 0.28), value: stepsBack)
            .environment(\.wideMemberListShown, wide.memberListShown)
            .onChange(of: wide.hasRoom, initial: true) { _, room in
                PaneRoom.shared.membersHaveRoom = room
            }
            .onChange(of: stepsBack, initial: true) { _, steps in
                PaneRoom.shared.sidebarSteppedBack = steps
            }
            // What the panes would take at another size, for a commit that
            // changes them (`WindowSizes.paneRoom`).
            .tellsPaneRoom(PaneRoomInputs(
                window: Double(proxy.size.width), style: style, isChannel: selectedBuffer?.kind == .channel
            ), settings: settings, sizes: uiState.windowSizes)
        }
        // Tabs in the title bar give way to another layout where they
        // don't fit (`TitleBarFallback`): the window's width, for that.
        .tracksTitleBarFallback()
        // Its size, Narrow, Medium or Wide, for what fits it (`WindowSizes`).
        .measuresWindowSize()
        // A conversation dragged onto the tiles: where it would go.
        .overlay {
            TileDropOverlay()
        }
        // An expanded video fills the window, below the command palette.
        .overlay {
            ExpandedVideoOverlay()
        }
        // The Activity list while the bell is hidden (or a snapshot's), under
        // the palette.
        .activityOverlays()
        // Search or Commands, dropping down from the title bar's field
        // (or at the top, with a field of its own), under the palette.
        .commandFieldOverlay()
        .overlay(alignment: .top) {
            if let mode = uiState.commandPalette {
                CommandPaletteView(mode: mode)
                    .id(mode)
            }
        }
        .overlay(alignment: .top) {
            AutomationNoticeOverlay()
        }
        // Set Up Vela over the whole window, where it covers the screen.
        .setupGuidePresentation()
        .themedWindowBorder()
        .background(WindowBackdrop())
        .background(WindowConfigurator(theme: theme, vibrancy: vibrancy, trafficLights: trafficLightLayout))
        .background(WindowUndoManagerBridge(app: app))
        // Coming to the front puts the focus in the message box.
        .background(ActivationFocusBridge(uiState: uiState))
        // ⌘1–⌘9, with tabs or the sidebar.
        .background { TabShortcutButtons() }
        // File → Close Tab closes a tab only when this window is in front.
        .focusedSceneValue(\.isVelaMainWindow, true)
        .ignoresSafeArea()
        .frame(minWidth: 640, minHeight: 420)
        // A new layout (navigation.style) isn't animated: an animation here
        // covered the whole window, resizing the chat column and laying out
        // the message list on every frame for its whole length. Switching
        // lays it out once.
        .onChange(of: appearsActive, initial: true) { _, active in
            app.isWindowActive = active
        }
        // Quick Connect for channel links, whatever the window shows (the
        // welcome screen and Discover have their own for their channels).
        .channelBrowserDialogs(takesLinks: true)
        // Sheets, dialogs, links, Spotlight and what switching
        // conversations does (shared with iOS).
        .mainWindowSupport()
    }
}

/// Applies theme-driven window chrome: transparent title bar, background
/// color and light/dark appearance for system-drawn controls. With vibrancy
/// the window lets what's behind it through to the materials.
struct WindowConfigurator: NSViewRepresentable {
    let theme: ResolvedTheme
    /// The vibrancy drawn (`none` with Reduce Transparency on).
    var vibrancy: ThemeVibrancy = .none
    var trafficLights: TrafficLightLayout = .horizontal(stripHeight: 52)

    func makeCoordinator() -> TrafficLightPositioner { TrafficLightPositioner() }

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        let positioner = context.coordinator
        // The layout now, kept current by `updateNSView` until the window is
        // there. (Set later, it would undo a layout decided after the first
        // pass, as a sidebar stepping back for the member list is.)
        positioner.update(trafficLights)
        DispatchQueue.main.async {
            configure(view.window)
            if let window = view.window {
                positioner.attach(to: window)
            }
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        configure(nsView.window)
        context.coordinator.update(trafficLights)
        if let window = nsView.window { context.coordinator.attach(to: window) }
    }

    static func dismantleNSView(_ nsView: NSView, coordinator: TrafficLightPositioner) {
        coordinator.detach()
    }

    private func configure(_ window: NSWindow?) {
        guard let window else { return }
        WindowChrome.apply(
            to: window,
            backgroundColor: vibrancy.isTranslucent ? .clear : theme.color(ThemeKey.windowBackground).nsColor,
            isOpaque: !vibrancy.isTranslucent,
            appearanceName: theme.appearanceName
        )
        WindowChrome.applySelectionColor(theme.color(ThemeKey.chatSelectionBackground).nsColor, to: window)
    }
}

#endif
