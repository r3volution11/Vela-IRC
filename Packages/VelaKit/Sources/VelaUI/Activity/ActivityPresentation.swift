// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI
import VelaCore
import VelaStore
import VelaTheme

// Where the Activity list shows besides the bell's popover: a panel at the
// top of the main window while the bell is hidden (`activity.showButton`
// off), opened by Go → Activity (⇧⌘A); and, for demo snapshots
// (`--activity`), the popover drawn in the window, since a real popover is
// a window of its own that an offscreen render can't show.

extension View {
    /// The main window's Activity panel, or a snapshot's Activity popover.
    func activityOverlays() -> some View {
        modifier(ActivityOverlays())
    }
}

private struct ActivityOverlays: ViewModifier {
    func body(content: Content) -> some View {
        if ActivitySnapshot.isRequested {
            content.overlayPreferenceValue(ActivityBellAnchorKey.self, alignment: .topLeading) { bell in
                GeometryReader { proxy in
                    ActivitySnapshotPopover(bell: bell.map { proxy[$0] }, containerWidth: proxy.size.width)
                }
            }
        } else {
            content.overlay(alignment: .top) { ActivityPanelHost() }
        }
    }
}

/// Shows the panel while the list is open and there's no bell to hang it
/// from: it's turned off, folded into the header's More menu, or there are
/// no networks (the welcome screen).
private struct ActivityPanelHost: View {
    @Environment(AppModel.self) private var app
    @Environment(UIState.self) private var uiState

    var body: some View {
        if uiState.isActivityShown && (!app.settings[.activityShowButton] || uiState.isActivityBellFolded || app.sessions.isEmpty) {
            ActivityPanel()
        }
    }
}

/// The list at the top of the window, like message search: Esc or a click
/// outside it closes it, and the message box gets the focus back.
private struct ActivityPanel: View {
    @Environment(UIState.self) private var uiState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appeared = false

    var body: some View {
        ZStack(alignment: .top) {
            Color.clear
                .contentShape(Rectangle())
                .onTapGesture { close(openedEntry: false) }
                .accessibilityHidden(true)
            ActivityPanelChrome {
                ActivityListView(close: close(openedEntry:))
            }
            .padding(.horizontal, 16)
            .padding(.top, PaletteMetrics.topInset)
            .opacity(appeared ? 1 : 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onAppear {
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.1)) { appeared = true }
        }
    }

    private func close(openedEntry: Bool) {
        uiState.isActivityShown = false
        // An entry's message takes over; otherwise back to typing.
        if !openedEntry { uiState.focusInput() }
    }
}

/// The panel's rounded, bordered card with a shadow, as message search has.
private struct ActivityPanelChrome<Content: View>: View {
    @Environment(\.theme) private var theme
    @ViewBuilder let content: Content

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: PaletteMetrics.cornerRadius, style: .continuous)
        content
            .clipShape(shape)
            .overlay(shape.strokeBorder(theme[ThemeKey.popoverBorder], lineWidth: 1))
            .shadow(color: ActivitySnapshotPopover.shadowColor(theme), radius: 22, y: 10)
            .accessibilityAddTraits(.isModal)
    }
}

// MARK: - Snapshots

/// Demo snapshots with `--activity` show the list open, drawn in the window
/// under the bell like its popover (`scripts/demo-screenshot.sh <app>
/// out.png --activity --select "#vela"`). With the bell hidden, they show
/// the panel.
@MainActor
enum ActivitySnapshot {
    static let isRequested = SnapshotSupport.isActive && SnapshotSupport.arguments.contains("--activity")
}

/// Where the bell is, for a snapshot's popover. Only set in snapshots.
struct ActivityBellAnchorKey: PreferenceKey {
    static let defaultValue: Anchor<CGRect>? = nil

    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        value = value ?? nextValue()
    }
}

/// Reports the bell's bounds in a snapshot; nothing otherwise.
struct ActivitySnapshotAnchor: ViewModifier {
    func body(content: Content) -> some View {
        if ActivitySnapshot.isRequested {
            content.anchorPreference(key: ActivityBellAnchorKey.self, value: .bounds) { $0 }
        } else {
            content
        }
    }
}

/// The list as the bell's popover draws it: under the bell, with an arrow
/// pointing at it, kept inside the window.
private struct ActivitySnapshotPopover: View {
    @Environment(\.theme) private var theme
    /// The bell, in this view's coordinates; nil while it's hidden.
    let bell: CGRect?
    let containerWidth: CGFloat

    static let arrowHeight: CGFloat = 9
    static let margin: CGFloat = 10

    static func shadowColor(_ theme: ResolvedTheme) -> Color {
        theme.kind == .dark ? theme[ThemeKey.windowBackground].opacity(0.7) : theme[ThemeKey.popoverForeground].opacity(0.2)
    }

    var body: some View {
        if let bell {
            let width = ActivityListView.width
            let x = max(Self.margin, min(bell.midX - width / 2, containerWidth - width - Self.margin))
            let shape = ActivityPopoverShape(arrowX: bell.midX - x, arrowHeight: Self.arrowHeight)
            ActivityListView(close: { _ in }, takesFocus: false)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .padding(.top, Self.arrowHeight)
                .background(shape.fill(theme[ThemeKey.popoverBackground]))
                .overlay(shape.stroke(theme[ThemeKey.popoverBorder], lineWidth: 1))
                .shadow(color: Self.shadowColor(theme), radius: 18, y: 8)
                .offset(x: x, y: bell.maxY + 3)
        } else {
            ActivityPanelChrome {
                ActivityListView(close: { _ in }, takesFocus: false)
            }
            .frame(maxWidth: .infinity, alignment: .top)
            .padding(.top, PaletteMetrics.topInset)
        }
    }
}

/// A popover's outline: a rounded rectangle with an arrow on its top edge,
/// pointing up at `arrowX`.
nonisolated struct ActivityPopoverShape: Shape {
    var arrowX: CGFloat
    var arrowWidth: CGFloat = 20
    var arrowHeight: CGFloat = 9
    var cornerRadius: CGFloat = 10

    func path(in rect: CGRect) -> Path {
        let body = CGRect(x: rect.minX, y: rect.minY + arrowHeight, width: rect.width, height: max(0, rect.height - arrowHeight))
        let radius = min(cornerRadius, body.width / 2, body.height / 2)
        let half = arrowWidth / 2
        let tip = min(max(rect.minX + arrowX, body.minX + radius + half), body.maxX - radius - half)
        var path = Path()
        path.move(to: CGPoint(x: body.minX + radius, y: body.minY))
        path.addLine(to: CGPoint(x: tip - half, y: body.minY))
        path.addLine(to: CGPoint(x: tip, y: rect.minY))
        path.addLine(to: CGPoint(x: tip + half, y: body.minY))
        path.addArc(tangent1End: CGPoint(x: body.maxX, y: body.minY), tangent2End: CGPoint(x: body.maxX, y: body.maxY), radius: radius)
        path.addArc(tangent1End: CGPoint(x: body.maxX, y: body.maxY), tangent2End: CGPoint(x: body.minX, y: body.maxY), radius: radius)
        path.addArc(tangent1End: CGPoint(x: body.minX, y: body.maxY), tangent2End: CGPoint(x: body.minX, y: body.minY), radius: radius)
        path.addArc(tangent1End: CGPoint(x: body.minX, y: body.minY), tangent2End: CGPoint(x: body.maxX, y: body.minY), radius: radius)
        path.closeSubpath()
        return path
    }
}
