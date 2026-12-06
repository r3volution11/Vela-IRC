// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

#if os(iOS)
import SwiftUI
import VelaCore
import VelaStore
import VelaTheme

/// The main window on iPhone and iPad.
///
/// - With room (an iPad in regular width), it's the Mac's window: the
///   sidebar or tabs, the conversation and the member list side by side
///   (`RegularMobileLayout`).
/// - Compact (iPhone, or a narrow iPad window), the conversation fills the
///   screen and the sidebar and the member list slide over it, from a
///   button or a swipe (`CompactMobileLayout`).
struct MobileRootView: View {
    @Environment(UIState.self) private var uiState
    @Environment(\.theme) private var theme
    @Environment(\.horizontalSizeClass) private var sizeClass

    var body: some View {
        @Bindable var uiState = uiState
        Group {
            if sizeClass == .compact {
                CompactMobileLayout()
            } else {
                RegularMobileLayout()
            }
        }
        // An expanded video fills the window, below the command palette.
        .overlay {
            ExpandedVideoOverlay()
        }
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
        // Under the status bar, the title bar's color; under the home
        // indicator, the message box's.
        .background {
            VStack(spacing: 0) {
                theme[ThemeKey.titleBarBackground]
                theme[ThemeKey.inputContainerBackground]
            }
            .ignoresSafeArea()
        }
        .mainWindowSupport()
        .reportsSystemEvents()
        .sheet(isPresented: $uiState.showsSettings) {
            SettingsRootView()
        }
    }
}

/// The Mac's window on an iPad with room: sidebar | conversation | members.
private struct RegularMobileLayout: View {
    @Environment(AppModel.self) private var app
    @Environment(\.chatStyle) private var style

    /// The member list's width while its divider is dragged.
    @State private var memberListDragWidth: Double?

    var body: some View {
        let settings = app.settings
        let selectedBuffer = app.selectedBuffer
        let showMembers = settings[.memberListVisible] && selectedBuffer?.kind == .channel

        HStack(spacing: 0) {
            if style.navigationStyle == .sidebar {
                SidebarContainer()
            }
            ChatColumnView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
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
        .animation(.snappy(duration: 0.2), value: showMembers)
    }
}

/// The conversation alone, with the sidebar and the members sliding over
/// it: on iPhone, and in an iPad window too narrow for the Mac's panes.
private struct CompactMobileLayout: View {
    @Environment(AppModel.self) private var app
    @Environment(UIState.self) private var uiState
    @Environment(\.theme) private var theme
    @Environment(\.chatStyle) private var style
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// How far a swipe has to go to open or close a panel.
    private static let swipeDistance: CGFloat = 60

    var body: some View {
        let panel = uiState.compactPanel
        let usesSidebar = style.navigationStyle == .sidebar
        let buffer = app.selectedBuffer

        GeometryReader { proxy in
            let drawerWidth = min(320, proxy.size.width - 56)
            ChatColumnView()
                .overlay {
                    if panel != nil {
                        Color.black.opacity(0.35)
                            .ignoresSafeArea()
                            .onTapGesture { close() }
                            .accessibilityLabel("Close")
                            .accessibilityAddTraits(.isButton)
                            .transition(.opacity)
                    }
                }
                .overlay(alignment: .leading) {
                    if panel == .sidebar {
                        SidebarTreeView(hasKeyboardFocus: false)
                            .frame(width: drawerWidth)
                            .frame(maxHeight: .infinity)
                            .background(theme[ThemeKey.sidebarBackground])
                            .transition(.move(edge: .leading))
                    }
                }
                .overlay(alignment: .trailing) {
                    if panel == .members, let buffer, buffer.kind == .channel, let session = app.selectedSession {
                        MemberListView(buffer: buffer, session: session)
                            .frame(width: drawerWidth)
                            .frame(maxHeight: .infinity)
                            .background(theme[ThemeKey.memberListBackground])
                            .transition(.move(edge: .trailing))
                    }
                }
                .simultaneousGesture(swipe(usesSidebar: usesSidebar, hasMembers: buffer?.kind == .channel))
                .environment(\.compactShell, shell(usesSidebar: usesSidebar))
        }
        .animation(reduceMotion ? .easeOut(duration: 0.15) : .snappy(duration: 0.28), value: panel)
        // Picking a conversation in the sidebar, or a person's private
        // conversation in the members panel, shows it.
        .onChange(of: app.selectedBufferID) { close() }
    }

    private func shell(usesSidebar: Bool) -> CompactShell {
        CompactShell(
            showsSidebarButton: usesSidebar,
            toggleSidebar: { toggle(.sidebar) },
            toggleMembers: { toggle(.members) }
        )
    }

    private func toggle(_ panel: CompactPanel) {
        uiState.compactPanel = uiState.compactPanel == panel ? nil : panel
    }

    private func close() {
        uiState.compactPanel = nil
    }

    /// Right shows the sidebar (or closes the members); left shows the
    /// members (or closes the sidebar). Mostly-vertical drags are the
    /// message list's.
    private func swipe(usesSidebar: Bool, hasMembers: Bool) -> some Gesture {
        DragGesture(minimumDistance: 24)
            .onEnded { value in
                let dx = value.translation.width
                let dy = value.translation.height
                guard abs(dx) > abs(dy) * 1.5, abs(dx) > Self.swipeDistance else { return }
                switch (dx > 0, uiState.compactPanel) {
                case (true, .members?), (false, .sidebar?):
                    close()
                case (true, nil) where usesSidebar:
                    uiState.compactPanel = .sidebar
                case (false, nil) where hasMembers:
                    uiState.compactPanel = .members
                default:
                    break
                }
            }
    }
}
#endif
