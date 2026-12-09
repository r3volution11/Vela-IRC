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
import VelaFoundation
import VelaStore
import VelaTheme

// Pieces of the window's layout that the shared views use too.

/// A themed 1-pt divider (2 pt with Increase Contrast) with a wider
/// invisible grab area for resizing.
///
/// While dragging, the pane follows `liveWidth`; the width is saved
/// (`onCommit`) once, when the drag ends. Saving on every step re-ran
/// everything that reads settings, the whole chat included.
///
/// Without a drag: VoiceOver hears it as an adjustable "Sidebar width" or
/// "Member list width" in points, a swipe up or down (or VO-↑/↓) a
/// `step` wider or narrower; and with keyboard navigation on, Tab
/// reaches it and ← → move it. Each step is saved at once.
struct PaneDivider: View {
    @Environment(\.theme) private var theme
    /// With Increase Contrast the line and its focus mark are a point wider.
    @Environment(\.increasesContrast) private var increasesContrast
    let width: Double
    let range: ClosedRange<Double>
    /// The side of the divider the resized pane is on.
    let edge: HorizontalEdge
    var colorKey: String = ThemeKey.paneDivider
    /// The pane's width during a drag; nil otherwise.
    @Binding var liveWidth: Double?
    let onCommit: (Double) -> Void

    @State private var dragStartWidth: Double?
    @FocusState private var isFocused: Bool

    /// Points per VoiceOver adjustment or arrow key.
    nonisolated static let step: Double = 10

    /// `width` a `step` wider (or narrower), kept within `range`.
    nonisolated static func steppedWidth(_ width: Double, wider: Bool, range: ClosedRange<Double>) -> Double {
        min(range.upperBound, max(range.lowerBound, width + (wider ? step : -step)))
    }

    /// Whether → (or ←) widens the pane: the divider moves the way the
    /// arrow points, so → widens a pane on its left and narrows one on
    /// its right.
    nonisolated static func widens(rightArrow: Bool, edge: HorizontalEdge) -> Bool {
        rightArrow == (edge == .leading)
    }

    /// The panes it resizes: the sidebar (or a network's channels beside
    /// the rail) on its left, the member list on its right.
    private var accessibilityName: String {
        edge == .leading ? "Sidebar width" : "Member list width"
    }

    private func step(wider: Bool) {
        let new = Self.steppedWidth(width, wider: wider, range: range)
        if new != width { onCommit(new) }
    }

    var body: some View {
        Rectangle()
            .fill(theme[colorKey])
            .frame(width: ContrastStrength.lineWidth(1, increasesContrast: increasesContrast))
            .overlay {
                if isFocused {
                    Capsule()
                        .fill(theme[ThemeKey.focusBorder])
                        .frame(width: ContrastStrength.lineWidth(3, increasesContrast: increasesContrast))
                        .padding(.vertical, 4)
                        .allowsHitTesting(false)
                }
            }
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
            .focusable(interactions: .activate)
            .focusEffectDisabled()
            .focused($isFocused)
            .onKeyPress(keys: [.leftArrow, .rightArrow]) { press in
                step(wider: Self.widens(rightArrow: press.key == .rightArrow, edge: edge))
                return .handled
            }
            // A slider to VoiceOver: a value it moves a step at a time. (An
            // adjustable action alone gives the Mac's element no role at
            // all, so VoiceOver couldn't say what it is.)
            .accessibilityRepresentation {
                Slider(
                    value: Binding(
                        get: { liveWidth ?? width },
                        set: { new in if new != width { step(wider: new > width) } }
                    ),
                    in: range,
                    step: Self.step
                ) {
                    Text(accessibilityName)
                }
            }
            .accessibilityValue("\(Int((liveWidth ?? width).rounded())) points")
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
        let offersSync = welcome && WelcomeSyncOffer.shows(app)
        GeometryReader { proxy in
            // The scene scales with the pane, keeping its shape; the title
            // rises over its faded bottom edge.
            let textHeight: CGFloat = (welcome ? 80 : 36) + (offersSync ? 64 : 0)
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
                    WelcomeSyncOffer()
                        .padding(.top, 16)
                }
            }
            .padding(.horizontal, WelcomeLayout.horizontalMargin)
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .windowTitleBarArea()
    }
}


/// On the welcome screen, under Add Network: iCloud sync, for someone who
/// already uses Vela on another device. Turned on, it brings their
/// networks over, and the welcome screen gives way to them. Says so when
/// another device has already shared networks. Shown only where sync is
/// available (this build has Vela's iCloud container, iCloud Drive is on).
private struct WelcomeSyncOffer: View {
    @Environment(\.theme) private var theme
    @Environment(\.chatStyle) private var style
    @Environment(AppModel.self) private var app

    /// Whether it has something to show, for the welcome screen's layout.
    static func shows(_ app: AppModel) -> Bool {
        guard let sync = app.cloudSync else { return false }
        return app.settings[.syncEnabled] ? sync.state != .notInThisBuild : sync.isAvailable == true
    }

    var body: some View {
        if let sync = app.cloudSync {
            VStack(spacing: 8) {
                if app.settings[.syncEnabled] {
                    status(sync)
                } else if sync.isAvailable == true {
                    note(sync.sharedNetworksFound == true
                         ? "Your networks are in iCloud from another device."
                         : "Use Vela on another Mac, iPhone or iPad?")
                    Button("Sync with iCloud") { app.settings[.syncEnabled] = true }
                        .buttonStyle(ThemedButtonStyle())
                        .accessibilityHint("Turns on iCloud sync on this \(DeviceWords.device), and brings your networks, passwords, themes and settings from your other devices.")
                }
            }
            .multilineTextAlignment(.center)
            .task { sync.lookForSharedNetworks() }
        }
    }

    @ViewBuilder
    private func status(_ sync: CloudSyncController) -> some View {
        switch sync.state {
        case .syncing, .downloading:
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                note("Bringing your networks from iCloud…")
            }
            .accessibilityElement(children: .combine)
        case .iCloudUnavailable:
            note("Sign in to iCloud and turn on iCloud Drive, and your networks come over.")
        case .upToDate:
            note("Nothing in iCloud yet. Networks you add here go to your other devices.")
        case .off, .notInThisBuild:
            EmptyView()
        }
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(style.bodyFont)
            .foregroundStyle(theme[ThemeKey.chatSecondaryForeground])
    }
}
