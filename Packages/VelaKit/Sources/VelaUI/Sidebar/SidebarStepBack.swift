// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI
import VelaStore
import VelaTheme

// A sidebar that steps back for the member list (`PaneDefaults`): where the
// sidebar, a readable conversation and the member list don't all fit, the
// conversation slides over the sidebar, and the rail stays in view as a
// strip. The rail's sidebar button brings the sidebar back and hides the
// member list; touching and holding the strip, or right-clicking it, offers
// Keep Both Lists Open (`navigation.whenNoRoom`'s `keepBoth`).

extension EnvironmentValues {
    /// The sidebar has stepped back under the conversation to a strip, for
    /// the member list's room: the tree shows its rail
    /// (`SidebarContainer`), Rail and Channels its rail of networks
    /// (`RailAndChannelsSidebar`).
    @Entry var sidebarStepsBack = false
}

/// What a stepped-back sidebar's strip says and does.
@MainActor
enum SidebarStepBack {
    /// The rail's sidebar button, while the sidebar is stepped back.
    static let showTitle = "Show Sidebar"
    static let showHint = "Shows your networks and channels, and hides the member list."
    /// Rail and Channels' networks, while their channels are stepped back.
    static let networkHint = "Shows its channels, and hides the member list."
    /// The strip's menu item, and its action for VoiceOver.
    static let keepBothTitle = "Keep Both Lists Open"

    /// Brings the sidebar forward by hiding the member list, as someone's
    /// choice (`memberList.visible`), as the title bar's button would.
    static func bringForward(_ settings: SettingsStore) {
        settings.memberListShown = false
    }

    /// Keep Both Lists Open: both lists stay where there's no room for
    /// both, and the conversation gets narrower (`navigation.whenNoRoom`).
    static func keepBoth(_ settings: SettingsStore) {
        settings[.navigationWhenNoRoom] = .keepBoth
    }
}

/// Show Sidebar and Keep Both Lists Open, at the top of a menu on a
/// stepped-back sidebar's strip (its tiles'), where a long menu can't
/// scroll them out of sight. Nothing while it's forward.
struct StepBackMenuItems: View {
    let settings: SettingsStore
    let isShown: Bool

    var body: some View {
        if isShown {
            Button {
                SidebarStepBack.bringForward(settings)
            } label: {
                Label(SidebarStepBack.showTitle, systemImage: "sidebar.left")
            }
            Button {
                SidebarStepBack.keepBoth(settings)
            } label: {
                Label(SidebarStepBack.keepBothTitle, systemImage: "rectangle.split.3x1")
            }
            Divider()
        }
    }
}

extension View {
    /// A menu with Keep Both Lists Open (and Show Sidebar, if
    /// `offersShowSidebar`) on part of a stepped-back sidebar's strip, only
    /// while it's stepped back: a strip is made stepped back or not, and
    /// stays so while it shows, so the menu comes and goes with it.
    @ViewBuilder
    func stepBackMenu(isOn: Bool, settings: SettingsStore, offersShowSidebar: Bool = false) -> some View {
        if isOn {
            contextMenu {
                if offersShowSidebar {
                    Button {
                        SidebarStepBack.bringForward(settings)
                    } label: {
                        Label(SidebarStepBack.showTitle, systemImage: "sidebar.left")
                    }
                }
                Button {
                    SidebarStepBack.keepBoth(settings)
                } label: {
                    Label(SidebarStepBack.keepBothTitle, systemImage: "rectangle.split.3x1")
                }
            }
        } else {
            self
        }
    }
}

/// The conversation and the member list over a sidebar that can step back
/// under them: in front of it from the moment it steps back until it's all
/// the way forward again (so it slides out from under them, rather than
/// jumping in front), with their edge (`StepBackEdge`). Otherwise the
/// sidebar stays in front, for its divider's grab area and the tree a
/// collapsed rail floats.
struct OverSteppedBackSidebar: ViewModifier {
    /// Whether the sidebar can step back here at all (making room, with a
    /// sidebar).
    let isOn: Bool
    let stepsBack: Bool

    @State private var staysInFront = false
    @State private var settling: Task<Void, Never>?
    #if DEBUG
    /// For tests: the window's, which keeps its record of the steps.
    @Environment(UIState.self) private var uiState: UIState?
    #endif

    func body(content: Content) -> some View {
        let inFront = stepsBack || staysInFront
        content
            .background(alignment: .leading) {
                if isOn {
                    StepBackEdge(isOn: stepsBack)
                }
            }
            .zIndex(inFront ? 2 : 0)
            #if DEBUG
            // For tests: whether this step was animated (a size's commit
            // never is).
            .transaction(value: stepsBack) { [stepsBack, uiState] in
                uiState?.stepBackMotion.record(stepsBack: stepsBack, animated: $0.animation != nil)
            }
            #endif
            .onChange(of: stepsBack) { _, steps in
                settling?.cancel()
                if steps {
                    staysInFront = true
                } else {
                    // Until the sidebar's slide forward is done.
                    settling = Task {
                        try? await Task.sleep(for: .milliseconds(400))
                        guard !Task.isCancelled else { return }
                        staysInFront = false
                    }
                }
            }
            .onDisappear { settling?.cancel() }
    }
}

#if DEBUG
/// For tests: whether a window's sidebar last stepped back or forward with
/// an animation (`OverSteppedBackSidebar`), kept on the window's `UIState`
/// (`stepBackMotion`). Debug builds only.
struct StepBackMotion {
    /// Where the sidebar last went: stepped back, or forward.
    private(set) var lastStep: Bool?
    /// Whether it went there with an animation.
    private(set) var lastStepAnimated: Bool?

    /// The sidebar went back or forward, `animated` or not. Only a change
    /// is a step: where one update runs several transactions, SwiftUI
    /// (macOS 27.0) can call the value's transaction again in a later one,
    /// with the value it already had, after `.animation(value:)` has added
    /// its slide there. Nothing moves then, since the step was laid out in
    /// the first, but read alone that call said a size's commit slid.
    mutating func record(stepsBack: Bool, animated: Bool) {
        guard stepsBack != lastStep else { return }
        lastStep = stepsBack
        lastStepAnimated = animated
    }
}
#endif

/// The conversation's edge over a sidebar that's stepped back: its own
/// colors to the screen's edges (the title bar's above, the message box's
/// below, as `MobileRootView` draws them), casting `sidebar.stepBackShadow`
/// on the strip: a soft, wide shadow barely offset, so the conversation
/// reads as just above the strip. With Increase Contrast the shadow is
/// half again as strong, and with Increase Contrast or Reduce Transparency
/// a solid `sidebar.border` line marks the edge, so it never rests on the
/// shadow alone; with Reduce Transparency there's no shadow.
struct StepBackEdge: View {
    @Environment(\.theme) private var theme
    @Environment(\.increasesContrast) private var increasesContrast
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    let isOn: Bool

    var body: some View {
        VStack(spacing: 0) {
            theme[ThemeKey.titleBarBackground]
            theme[ThemeKey.inputContainerBackground]
        }
        .shadow(color: isOn && !reduceTransparency ? shadow : .clear, radius: Self.shadowRadius, x: Self.shadowOffset)
        .overlay(alignment: .leading) {
            if isOn && (increasesContrast || reduceTransparency) {
                let width = ContrastStrength.lineWidth(1, increasesContrast: true)
                Rectangle()
                    .fill(theme[ThemeKey.sidebarBorder])
                    .frame(width: width)
                    // On the strip, just outside the conversation: inside
                    // it, the conversation's own background covered it.
                    .offset(x: -width)
            }
        }
        .ignoresSafeArea(edges: .vertical)
        .accessibilityHidden(true)
        .allowsHitTesting(false)
        .devTag("Step-back edge", tokens: [ThemeKey.sidebarStepBackShadow, ThemeKey.sidebarBorder])
    }

    /// The shadow's blur, wide and soft, and how far it's cast over the
    /// strip: barely, as from just above it.
    static let shadowRadius: CGFloat = 24
    static let shadowOffset: CGFloat = -2

    /// `sidebar.stepBackShadow`, half again as strong with Increase
    /// Contrast.
    private var shadow: Color {
        var color = theme.color(ThemeKey.sidebarStepBackShadow)
        if increasesContrast { color.alpha = min(1, color.alpha * 1.5) }
        return color.color
    }
}
