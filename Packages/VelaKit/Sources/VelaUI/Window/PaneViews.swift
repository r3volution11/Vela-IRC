// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

#if os(macOS)
import AppKit
#else
import UIKit
#endif
import SwiftUI
import VelaCore
import VelaStore
import VelaTheme

// Pieces of the window's layout that the shared views use too.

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
                    #if os(macOS)
                    .pointerStyle(.frameResize(position: edge == .leading ? .trailing : .leading))
                    #endif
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
    /// On an iPhone the scene runs edge to edge, and past the edges.
    @CompactWidth private var isCompactWidth

    var body: some View {
        let welcome = app.sessions.isEmpty
        let scene = WelcomeScene(theme: theme)
        GeometryReader { proxy in
            // The scene scales with the pane, keeping its shape; the title
            // rises over its faded bottom edge.
            let textHeight: CGFloat = welcome ? 80 : 36
            let sceneSize = isCompactWidth
                ? WelcomeLayout.compactSceneSize(in: proxy.size, textHeight: textHeight)
                : WelcomeLayout.sceneSize(in: proxy.size, textHeight: textHeight)
            // A scene wider than the screen mustn't make the title wider.
            let titleSize = WelcomeLayout.titleSize(sceneWidth: sceneSize?.width, maximum: isCompactWidth ? (proxy.size.width / 12).rounded() : .infinity)
            let lift = WelcomeLayout.titleLift(sceneHeight: sceneSize?.height)
            VStack(spacing: 0) {
                if let sceneSize {
                    WelcomeSceneView(scene: scene)
                        .equatable()
                        .frame(width: sceneSize.width, height: sceneSize.height)
                        // Cropped evenly at the sides when it's wider than the screen.
                        .frame(width: min(sceneSize.width, proxy.size.width))
                        .clipped()
                        .padding(.horizontal, isCompactWidth ? -WelcomeLayout.horizontalMargin : 0)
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
