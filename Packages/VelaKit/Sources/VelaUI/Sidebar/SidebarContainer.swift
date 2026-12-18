// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI
import VelaCore
import VelaStore
import VelaTheme

/// The sidebar column shown when `navigation.style` is `sidebar`: the tree
/// (resizable via `sidebar.width`) or, when `sidebar.collapsed` is on, the
/// icon rail. Hovering the rail floats the full tree over the chat without
/// changing the layout; on iPhone and iPad, so does a swipe right on it.
///
/// It's the window's `.navigation` area: ⌥⌘1 or F6 give it the keyboard
/// focus, and the keys move through the tree or the rail alike
/// (`SidebarKeyboard`). The focus stays here as the tree and the rail swap.
struct SidebarContainer: View {
    @Environment(AppModel.self) private var app
    @Environment(UIState.self) private var uiState
    @Environment(\.theme) private var theme
    @Environment(\.reducesMotion) private var reduceMotion
    @Environment(\.roundsSidebarPanel) private var roundsPanel
    /// The iPad's wide layout's width, for the sidebar's default there
    /// (`PaneDefaults`).
    @Environment(\.wideLayoutWidth) private var layoutWidth
    /// Whether the wide layout shows the member list, as it decided.
    @Environment(\.wideMemberListShown) private var wideMemberListShown
    /// Stepped back to a strip, for the member list's room (the prototype).
    @Environment(\.sidebarStepBack) private var stepBack

    @State private var railHovering = false
    @State private var overlayHovering = false
    @State private var hoverTask: Task<Void, Never>?
    /// Something in the rail, or in the floating tree, is being dragged.
    @State private var railReordering = false
    @State private var overlayReordering = false
    /// The tree's width while its divider is dragged (see `PaneDivider`).
    @State private var dragWidth: Double?
    @State private var keyboard = SidebarKeyboardFocus()
    /// For drawing the ring on the row the keyboard is on.
    @State private var hasKeyboardFocus = false

    var body: some View {
        let settings = app.settings
        let collapsed = settings[.sidebarCollapsed]
        let width = SidebarMetrics.clampedWidth(
            dragWidth?.rounded() ?? settings.sidebarWidth(inWindow: layoutWidth, memberListShown: wideMemberListShown)
        )
        // B and C show the rail while stepped back; A keeps the tree, under
        // the conversation, behind one button.
        let showsRail = collapsed || (stepBack.map { $0.look != .tucked } ?? false)
        let tucked = stepBack?.look == .tucked

        ZStack(alignment: .topLeading) {
            if showsRail {
                SidebarRailView(hasKeyboardFocus: hasKeyboardFocus, onReorderingChange: { railReordering = $0 })
                    .onHover { inside in
                        guard stepBack == nil else { return }
                        railHovering = inside
                        updateHoverExpansion()
                    }
                    #if os(iOS)
                    .simultaneousGesture(peekSwipe(opens: true))
                    #endif
                    .transition(.opacity)
            } else {
                HStack(spacing: 0) {
                    SidebarTreeView(hasKeyboardFocus: hasKeyboardFocus)
                    PaneDivider(width: width, range: SidebarMetrics.widthRange, edge: .leading, liveWidth: $dragWidth) { newWidth in
                        settings[.sidebarWidth] = newWidth.rounded()
                    }
                    .overlay {
                        // PaneDivider draws `pane.divider`; the sidebar's own edge token wins.
                        Rectangle()
                            .fill(theme[ThemeKey.sidebarBorder])
                            .frame(width: 1)
                            .allowsHitTesting(false)
                    }
                }
                .transition(.opacity)
            }
        }
        // B's rail takes only its own width; A and C keep the sidebar's,
        // under the conversation, so it slides over the sidebar.
        .frame(width: collapsed || stepBack?.look == .rail ? SidebarMetrics.railWidth : width + 1, alignment: .leading)
        .frame(maxHeight: .infinity)
        // A floating panel on iPad, rounded here, under the floating tree.
        .modifier(FloatingPanelShape(isOn: roundsPanel))
        .modifier(SidebarKeyboardArea(keyboard: keyboard, hasKeyboardFocus: $hasKeyboardFocus))
        // Under the conversation (A), all of it out of VoiceOver's reach:
        // the strip's button stands for it.
        .accessibilityHidden(true, isEnabled: tucked)
        .overlay(alignment: .leading) {
            if let stepBack, tucked {
                StepBackStrip(stepBack: stepBack)
            }
        }
        #if os(iOS)
        .overlay(alignment: .topLeading) {
            // Floated by a swipe: the rest of the window dims, and a tap
            // there puts the tree away. Wider than the rail it hangs off,
            // to the window's far edge, under the tree.
            if collapsed && uiState.isRailHoverExpanded && uiState.isRailPeekByTouch {
                Color.black.opacity(0.2)
                    .frame(width: 4000)
                    .frame(maxHeight: .infinity)
                    .ignoresSafeArea()
                    .contentShape(Rectangle())
                    .onTapGesture { closeTouchPeek() }
                    .accessibilityLabel("Close Sidebar")
                    .accessibilityAddTraits(.isButton)
                    .transition(.opacity)
            }
        }
        #endif
        .overlay(alignment: .topLeading) {
            if collapsed && uiState.isRailHoverExpanded {
                floatingTree(width: width)
            }
        }
        .environment(\.sidebarKeyboardFocus, keyboard.handle)
        // Lets the floating tree (and the divider's grab area) sit above the chat.
        .zIndex(1)
        .animation(reduceMotion ? nil : .snappy(duration: 0.24), value: collapsed)
        .animation(reduceMotion ? nil : .snappy(duration: 0.28), value: showsRail)
        .onChange(of: stepBack != nil) {
            hoverTask?.cancel()
            railHovering = false
            uiState.isRailHoverExpanded = false
        }
        // ⌥⌘1 or F6 into a sidebar under the conversation (A) brings it
        // forward, as the strip does.
        .onChange(of: hasKeyboardFocus) { _, focused in
            if focused, tucked { stepBack?.bringForward() }
        }
        .onChange(of: collapsed) {
            hoverTask?.cancel()
            railHovering = false
            overlayHovering = false
            railReordering = false
            overlayReordering = false
            uiState.isRailHoverExpanded = false
        }
        .onChange(of: railReordering) { _, dragging in
            // A rail drag that began just before the tree floated open
            // would carry on out of sight beneath it.
            if dragging && uiState.isRailHoverExpanded {
                overlayHovering = false
                withAnimation(reduceMotion ? .easeOut(duration: 0.12) : .snappy(duration: 0.22)) {
                    uiState.isRailHoverExpanded = false
                }
            }
            updateHoverExpansion()
        }
        .onChange(of: overlayReordering) {
            updateHoverExpansion()
        }
        .onDisappear {
            hoverTask?.cancel()
            uiState.isRailHoverExpanded = false
        }
        #if os(iOS)
        // A swipe's tree goes once you pick from it.
        .onChange(of: app.selectedBufferID) {
            if uiState.isRailPeekByTouch { closeTouchPeek() }
        }
        .onChange(of: uiState.isRailHoverExpanded) { _, expanded in
            if !expanded { uiState.isRailPeekByTouch = false }
        }
        #endif
    }

    #if os(iOS)
    /// With no pointer to hover, a swipe right on the rail floats the tree
    /// over the conversation, and a swipe left on the tree puts it away;
    /// so do a tap outside it and a pick. It goes
    /// as soon as the drag is clearly one, with the finger still down.
    private func peekSwipe(opens: Bool) -> some Gesture {
        DragGesture(minimumDistance: 20)
            .onChanged { value in
                let dx = value.translation.width
                guard abs(dx) > 40, abs(dx) > abs(value.translation.height) * 1.5, (dx > 0) == opens,
                      !railReordering, !overlayReordering else { return }
                // Stepped back, a swipe in brings the sidebar forward.
                if opens, let stepBack {
                    stepBack.bringForward()
                    return
                }
                if opens {
                    // Pinned for touch even if a hover floated it first.
                    guard !uiState.isRailPeekByTouch else { return }
                    hoverTask?.cancel()
                    uiState.isRailPeekByTouch = true
                    withAnimation(reduceMotion ? .easeOut(duration: 0.12) : .snappy(duration: 0.22)) {
                        uiState.isRailHoverExpanded = true
                    }
                } else if uiState.isRailHoverExpanded {
                    closeTouchPeek()
                }
            }
    }

    private func closeTouchPeek() {
        withAnimation(reduceMotion ? .easeOut(duration: 0.12) : .snappy(duration: 0.22)) {
            uiState.isRailHoverExpanded = false
        }
        uiState.isRailPeekByTouch = false
    }
    #endif

    private func floatingTree(width: CGFloat) -> some View {
        SidebarTreeView(isFloating: true, hasKeyboardFocus: hasKeyboardFocus, onReorderingChange: { overlayReordering = $0 })
            .frame(width: max(width, 180))
            .frame(maxHeight: .infinity)
            .overlay(alignment: .trailing) {
                Rectangle().fill(theme[ThemeKey.sidebarBorder]).frame(width: 1)
            }
            // Rounded like the panel it floats out of (`navigation.panes`).
            .modifier(FloatingPanelShape(isOn: roundsPanel))
            .compositingGroup()
            .shadow(radius: 1, x: 0.5)
            .shadow(radius: 18, x: 6)
            .onHover { inside in
                overlayHovering = inside
                updateHoverExpansion()
            }
            #if os(iOS)
            .simultaneousGesture(peekSwipe(opens: false))
            #endif
            .transition(
                reduceMotion
                    ? .opacity
                    : .move(edge: .leading).combined(with: .opacity)
            )
    }

    /// Expands after the pointer rests on the rail; collapses shortly after it
    /// leaves both the rail and the floating tree. Holds still while an item
    /// is dragged in either (the pointer may wander off the floating tree
    /// mid-drag), then catches up when the drag ends.
    private func updateHoverExpansion() {
        hoverTask?.cancel()
        guard !railReordering, !overlayReordering else { return }
        let expanded = uiState.isRailHoverExpanded
        let pointerInside = railHovering || overlayHovering
        guard expanded != pointerInside else { return }
        #if os(iOS)
        // Floated by a swipe: it stays until a tap outside or a pick,
        // wherever a pointer is.
        if uiState.isRailPeekByTouch { return }
        #endif
        let delay = pointerInside ? SidebarMetrics.hoverExpandDelay : SidebarMetrics.hoverCollapseDelay
        hoverTask = Task {
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled, app.settings[.sidebarCollapsed] else { return }
            withAnimation(reduceMotion ? .easeOut(duration: 0.12) : .snappy(duration: 0.22)) {
                uiState.isRailHoverExpanded = pointerInside
            }
        }
    }
}

/// The sidebar's keyboard focus and what's been typed to select. Not
/// observed: only key handlers read it.
@MainActor
final class SidebarKeyboardFocus {
    let handle = KeyboardFocusHandle()
    var typeSelect = TypeSelect()
}

/// The sidebar's share of the keyboard (⌥⌘1, F6), behind the sidebar or
/// its rail, and on iPad and iPhone behind the rail's channels and the
/// panel of networks and channels over the conversation: ↑ and ↓ select
/// as they go, ← and → fold a network, typing goes to a name, and Return
/// or Esc go on to the message box (`SidebarKeyboard`), putting a panel
/// over the conversation away.
struct SidebarKeyboardArea: ViewModifier {
    @Environment(AppModel.self) private var app
    @Environment(UIState.self) private var uiState
    @Environment(\.reducesMotion) private var reduceMotion
    @AppStorage(SidebarMetrics.collapsedNetworksKey) private var collapsedNetworks = NetworkIDSet()
    let keyboard: SidebarKeyboardFocus
    /// For drawing the ring on the row the keyboard is on.
    @Binding var hasKeyboardFocus: Bool
    /// Networks fold in the tree and the rail. The rail's channels show one
    /// network at a time, never folded: there ← and → do nothing.
    var folds = true

    func body(content: Content) -> some View {
        content
            .background {
                KeyboardFocusArea(
                    handle: keyboard.handle,
                    onFocusChange: focusChanged,
                    onKey: handleKey,
                    label: String(localized: "Sidebar"),
                    value: { [app] in app.selectedBufferID.flatMap { describe($0, in: app) } }
                )
            }
            .onChange(of: uiState.focusRequest, initial: true) { _, request in
                guard request?.area == .navigation else { return }
                uiState.takeFocusRequest(for: .navigation)
                keyboard.handle.focus()
            }
    }

    private var collapsed: NetworkIDSet {
        folds ? collapsedNetworks : NetworkIDSet()
    }

    /// Told at once, before a key can select another channel and bring in
    /// its message box, which then leaves the focus here.
    private func focusChanged(_ focused: Bool) {
        uiState.setFocused(.navigation, focused)
        if focused {
            keyboard.typeSelect.reset()
            if let id = app.selectedBufferID { announce(id, prefix: String(localized: "Sidebar")) }
        }
        Task { @MainActor in hasKeyboardFocus = focused }
    }

    private func handleKey(_ key: NavigationKey, at time: TimeInterval) -> Bool {
        let collapsed = collapsed
        let rows = SidebarKeyboard.rows(in: app, collapsed: collapsed)
        let cursorID = SidebarKeyboard.cursor(selected: app.selectedBufferID, in: app, collapsed: collapsed)
        let cursor = cursorID.flatMap { id in rows.firstIndex { $0.id == id } }
        guard let action = SidebarKeyboard.action(
            for: key, rows: rows, cursor: cursor, collapsed: collapsed, typeSelect: &keyboard.typeSelect, time: time
        ) else { return false }
        switch action {
        case .select(let id):
            app.select(bufferID: id)
            announce(id)
        case .collapse(let id), .expand(let id):
            guard folds else { break }
            withAnimation(reduceMotion ? nil : .snappy(duration: 0.2)) {
                collapsedNetworks.toggle(id)
            }
            KeyboardAnnouncement.post(collapsedNetworks.contains(id) ? "Collapsed" : "Expanded")
        case .focusMessageBox:
            // Out of the panel over the conversation, in a compact layout.
            if uiState.isCompactLayout { uiState.showCompactPanel(nil, selectedNetwork: nil) }
            keyboard.handle.goToMessageBox(uiState)
        case .nothing:
            break
        }
        return true
    }

    /// Says the row VoiceOver would: "#vela, 3 unread".
    private func announce(_ id: BufferID, prefix: String? = nil) {
        guard let description = describe(id, in: app) else { return }
        KeyboardAnnouncement.post([prefix, description].compactMap { $0 }.joined(separator: ", "))
    }

    private func describe(_ id: BufferID, in app: AppModel) -> String? {
        guard let session = app.session(for: id.networkID), let buffer = session.buffer(id: id) else { return nil }
        let name: String
        let activity: BufferActivity
        switch buffer.kind {
        case .server:
            name = session.displayName
            activity = BufferActivity(headerOf: session, isCollapsed: collapsed.contains(session.id))
        case .channel:
            name = buffer.name
            activity = BufferActivity(buffer: buffer, session: session)
        case .query:
            name = "Conversation with \(buffer.name)"
            activity = BufferActivity(buffer: buffer, session: session)
        }
        return [name, activity.accessibilityDescription].filter { !$0.isEmpty }.joined(separator: ", ")
    }
}

/// The strip of a sidebar stepped back under the conversation (the
/// prototype's A): its rows show, and all of it is one button that brings
/// the sidebar forward and puts the member list away. So does a swipe in.
private struct StepBackStrip: View {
    let stepBack: SidebarStepBack

    var body: some View {
        Button {
            stepBack.bringForward()
        } label: {
            Color.clear
                .contentShape(Rectangle())
                .frame(width: stepBack.look.stripWidth)
                .frame(maxHeight: .infinity)
        }
        .buttonStyle(.plain)
        .simultaneousGesture(
            DragGesture(minimumDistance: 20).onEnded { value in
                if value.translation.width > 40, value.translation.width > abs(value.translation.height) {
                    stepBack.bringForward()
                }
            }
        )
        .accessibilityLabel("Show Sidebar")
        .accessibilityHint("Shows your networks and channels, and hides the member list.")
        .ignoresSafeArea(edges: .vertical)
    }
}
