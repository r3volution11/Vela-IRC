// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppKit
import CoreSpotlight
import SwiftUI
import VelaCore
import VelaIntelligence
import VelaStore
import VelaTheme

/// The main window: sidebar | chat | member list, all drawn with theme
/// tokens. A custom split (not NavigationSplitView) keeps the system glass
/// sidebar from overriding the theme; themes opt into macOS materials with
/// `vibrancy` (see `SurfaceFill` and `ThemeVibrancy`).
struct MainWindowView: View {
    @Environment(AppModel.self) private var app
    @Environment(UIState.self) private var uiState
    @Environment(IntelligenceServices.self) private var intelligence
    @Environment(\.theme) private var theme
    @Environment(\.effectiveVibrancy) private var vibrancy
    @Environment(\.appearsActive) private var appearsActive
    @Environment(\.chatStyle) private var style

    /// The member list's width while its divider is dragged (see `PaneDivider`).
    @State private var memberListDragWidth: Double?

    /// Stacked vertically inside the narrow rail, side by side whenever the
    /// sidebar (or the hover-expanded rail) is wide enough.
    private var trafficLightLayout: TrafficLightLayout {
        let usesRail = style.navigationStyle == .sidebar
            && app.settings[.sidebarCollapsed]
            && !uiState.isRailHoverExpanded
        return usesRail ? .vertical(columnWidth: SidebarMetrics.railWidth) : .horizontal(stripHeight: 52)
    }

    var body: some View {
        @Bindable var uiState = uiState
        let settings = app.settings
        let selectedBuffer = app.selectedBuffer
        let showMembers = settings[.memberListVisible] && selectedBuffer?.kind == .channel

        HStack(spacing: 0) {
            if style.navigationStyle == .sidebar {
                SidebarContainer()
            }

            ChatColumnView()
                .frame(minWidth: 360, maxWidth: .infinity, maxHeight: .infinity)

            if showMembers, let buffer = selectedBuffer, let session = app.selectedSession {
                PaneDivider(
                    width: settings[.memberListWidth],
                    range: 120...320,
                    edge: .trailing,
                    colorKey: ThemeKey.memberListBorder,
                    liveWidth: $memberListDragWidth
                ) { settings[.memberListWidth] = $0 }
                MemberListView(buffer: buffer, session: session)
                    .frame(width: memberListDragWidth ?? settings[.memberListWidth])
                    .transition(.move(edge: .trailing))
            }
        }
        // An expanded video fills the window, below the command palette.
        .overlay {
            ExpandedVideoOverlay()
        }
        // The Activity list while the bell is hidden (or a snapshot's), under
        // the palette.
        .activityOverlays()
        .overlay(alignment: .top) {
            if let mode = uiState.commandPalette {
                CommandPaletteView(mode: mode)
                    .id(mode)
            } else if let search = uiState.messageSearch {
                MessageSearchPanel(request: search)
                    .id(search.id)
            }
        }
        .overlay(alignment: .top) {
            AutomationNoticeOverlay()
        }
        .themedWindowBorder()
        .background(WindowBackdrop())
        .background(WindowConfigurator(theme: theme, vibrancy: vibrancy, trafficLights: trafficLightLayout))
        .background(WindowUndoManagerBridge(app: app))
        // Coming to the front puts the focus in the message box.
        .background(ActivationFocusBridge(uiState: uiState))
        .background { ChannelConfirmationDialog() }
        // ⌘1–⌘9, with tabs or the sidebar.
        .background { TabShortcutButtons() }
        // File → Close Tab closes a tab only when this window is in front.
        .focusedSceneValue(\.isVelaMainWindow, true)
        .ignoresSafeArea()
        .frame(minWidth: 640, minHeight: 420)
        .animation(.snappy(duration: 0.2), value: showMembers)
        // A new layout (navigation.style) isn't animated: an animation here
        // covered the whole window, resizing the chat column and laying out
        // the message list on every frame for its whole length. Switching
        // lays it out once.
        .onChange(of: appearsActive, initial: true) { _, active in
            app.isWindowActive = active
        }
        // Switching conversations pauses (and un-expands) videos; closing
        // the window stops them.
        .onChange(of: app.selectedBufferID) { _, _ in
            // The expanded player had the keyboard focus.
            if EmbedPlayerStore.shared.selectedBufferChanged() { uiState.focusInput() }
        }
        // A Catch Me Up card stays, and keeps summarizing, while you're in
        // other buffers; only a "nothing new" card closes when you leave,
        // and cards of closed buffers go.
        .onChange(of: app.selectedBufferID, initial: true) { _, selected in
            intelligence.catchUp.selectionChanged(to: selected) { id in
                app.session(for: id.networkID)?.buffer(id: id) != nil
            }
        }
        // Turning Catch Me Up off closes every card.
        .onChange(of: app.settings[.intelligenceCatchUp]) { _, isOn in
            if !isOn { intelligence.catchUp.closeAll() }
        }
        .onDisappear {
            EmbedPlayerStore.shared.stopAll()
        }
        // vela:// links normally arrive through LinkEventHandler; one that
        // launched Vela may come this way first (the router ignores the
        // same link twice).
        .onOpenURL { url in
            LinkEventHandler.shared?.router.open(url)
        }
        // A message chosen in Spotlight, or "Search in Vela".
        .onContinueUserActivity(CSSearchableItemActionType) { activity in
            SpotlightActivity.open(activity, app: app, uiState: uiState)
        }
        .onContinueUserActivity(CSQueryContinuationActionType) { activity in
            SpotlightActivity.open(activity, app: app, uiState: uiState)
        }
        .sheet(item: $uiState.networkEditor) { target in
            NetworkEditorView(target: target)
        }
        .sheet(item: $uiState.joinChannelNetwork) { networkID in
            JoinChannelSheet(networkID: networkID)
        }
        .sheet(item: $uiState.kickRequest) { request in
            KickReasonSheet(request: request)
        }
        .sheet(item: $uiState.aiConsent) { request in
            AIConsentSheet(request: request)
        }
        .confirmationDialog(
            "Remove \(uiState.networkPendingRemoval.flatMap { app.session(for: $0)?.displayName } ?? "network")?",
            isPresented: Binding(
                get: { uiState.networkPendingRemoval != nil },
                set: { if !$0 { uiState.networkPendingRemoval = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("Remove Network", role: .destructive) {
                if let id = uiState.networkPendingRemoval { app.removeNetwork(id: id) }
                uiState.networkPendingRemoval = nil
            }
        } message: {
            Text("Its settings, saved passwords and message history on this Mac will be deleted.")
        }
        .historyDialogs($uiState.historyDialog)
        .updateChannelDialogs()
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
        let layout = trafficLights
        DispatchQueue.main.async {
            configure(view.window)
            if let window = view.window {
                positioner.update(layout)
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

/// A themed 1-pt divider with a wider invisible grab area for resizing.
///
/// While dragging, the pane follows `liveWidth`; the width is saved
/// (`onCommit`) once, when the drag ends. Saving on every step re-ran
/// everything that reads settings, the whole chat included.
struct PaneDivider: View {
    @Environment(\.theme) private var theme
    let width: Double
    let range: ClosedRange<Double>
    /// The side of the divider the resized pane is on.
    let edge: HorizontalEdge
    var colorKey: String = ThemeKey.paneDivider
    /// The pane's width during a drag; nil otherwise.
    @Binding var liveWidth: Double?
    let onCommit: (Double) -> Void

    @State private var dragStartWidth: Double?

    var body: some View {
        Rectangle()
            .fill(theme[colorKey])
            .frame(width: 1)
            .overlay {
                Color.clear
                    .frame(width: 8)
                    .contentShape(Rectangle())
                    .pointerStyle(.frameResize(position: edge == .leading ? .trailing : .leading))
                    .gesture(
                        DragGesture(minimumDistance: 1, coordinateSpace: .global)
                            .onChanged { value in
                                let start = dragStartWidth ?? width
                                if dragStartWidth == nil { dragStartWidth = width }
                                let delta = edge == .leading ? value.translation.width : -value.translation.width
                                liveWidth = min(range.upperBound, max(range.lowerBound, start + delta))
                            }
                            .onEnded { _ in
                                if let liveWidth { onCommit(liveWidth) }
                                liveWidth = nil
                                dragStartWidth = nil
                            }
                    )
            }
            .zIndex(1)
    }
}

/// Shown when no buffer is selected (first launch).
struct EmptyStateView: View {
    @Environment(\.theme) private var theme
    @Environment(\.chatStyle) private var style
    @Environment(AppModel.self) private var app
    @Environment(UIState.self) private var uiState

    var body: some View {
        let welcome = app.sessions.isEmpty
        let scene = WelcomeScene(theme: theme)
        GeometryReader { proxy in
            // The scene scales with the pane, keeping its shape; the title
            // rises over its faded bottom edge.
            let sceneSize = WelcomeLayout.sceneSize(in: proxy.size, textHeight: welcome ? 80 : 36)
            let titleSize = WelcomeLayout.titleSize(sceneWidth: sceneSize?.width)
            let lift = WelcomeLayout.titleLift(sceneHeight: sceneSize?.height)
            VStack(spacing: 0) {
                if let sceneSize {
                    WelcomeSceneView(scene: scene)
                        .equatable()
                        .frame(width: sceneSize.width, height: sceneSize.height)
                }
                GlassTitle(
                    title: welcome ? "Welcome to Vela" : "Pick a Conversation",
                    scene: scene,
                    font: style.font(size: titleSize, weight: .bold),
                    size: titleSize
                )
                .offset(y: -lift)
                .padding(.bottom, 6 - lift)
                Text(welcome
                     ? "Add an IRC network or bouncer to get started."
                     : "Choose a channel or conversation from the sidebar.")
                    .font(style.bodyFont)
                    .foregroundStyle(theme[ThemeKey.chatSecondaryForeground])
                    .multilineTextAlignment(.center)
                if welcome {
                    Button("Add Network…") { uiState.networkEditor = .new }
                        .buttonStyle(ThemedButtonStyle(prominent: true))
                        .padding(.top, 20)
                }
            }
            .padding(.horizontal, WelcomeLayout.horizontalMargin)
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .windowTitleBarArea()
    }
}
