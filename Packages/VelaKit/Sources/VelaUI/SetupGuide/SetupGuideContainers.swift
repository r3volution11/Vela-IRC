// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI
import VelaCore
import VelaFoundation
import VelaStore
import VelaTheme

/// Set Up Vela, a page at a time, as the welcome screen: the whole screen
/// on an iPhone (or a narrow iPad window), and the conversation's place on
/// an iPad or a Mac, beside the sidebar.
struct SetupGuideView: View {
    enum Placement {
        /// The whole screen: an iPhone, or a narrow iPad window.
        case fullScreen
        /// In the conversation's place, beside the sidebar.
        case pane
    }

    @Environment(AppModel.self) private var app
    @Environment(UIState.self) private var uiState
    let placement: Placement

    var body: some View {
        GuidePagesContainer(isFullScreen: placement == .fullScreen)
            .environment(\.setupGuideActions, SetupGuideActions(addNetwork: { [uiState] in uiState.networkEditor = .new }))
            // A network added from the guide, or joined through Quick
            // Connect, finishes Connect.
            .onChange(of: app.sessions.count) { old, new in
                if new > old { app.setupGuide.networkAdded() }
            }
            .devTag("Setup guide", tokens: [ThemeKey.chatBackground, ThemeKey.chatForeground])
    }
}

// MARK: - Shared pieces

/// How a page comes in: a short slide from the side, or with Reduce Motion
/// a fade.
private struct GuidePageTransition: ViewModifier {
    @Environment(\.reducesMotion) private var reduceMotion
    let step: SetupGuideStep

    func body(content: Content) -> some View {
        content
            .id(step)
            .transition(reduceMotion ? .opacity : .asymmetric(insertion: .opacity.combined(with: .offset(x: 28)), removal: .opacity))
    }
}

extension View {
    fileprivate func guidePage(_ step: SetupGuideStep) -> some View {
        modifier(GuidePageTransition(step: step))
    }

    /// Pages change with a short animation, or a fade with Reduce Motion;
    /// VoiceOver moves to the new page's title.
    fileprivate func guidePageChanges(_ step: SetupGuideStep, focus: AccessibilityFocusState<Bool>.Binding) -> some View {
        modifier(GuidePageChanges(step: step, focus: focus))
    }
}

private struct GuidePageChanges: ViewModifier {
    @Environment(\.reducesMotion) private var reduceMotion
    let step: SetupGuideStep
    let focus: AccessibilityFocusState<Bool>.Binding

    func body(content: Content) -> some View {
        content
            .animation(reduceMotion ? .easeOut(duration: 0.15) : .snappy(duration: 0.3), value: step)
            .onChange(of: step) {
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(350))
                    focus.wrappedValue = true
                }
            }
    }
}

/// Skip for Now on the first page, Not Now on the rest: closes the guide,
/// keeping what was chosen. Esc does the same.
struct GuideSkipButton: View {
    enum Style {
        /// A capsule, readable over the welcome scene.
        case capsule
        /// A link.
        case link
    }

    @Environment(AppModel.self) private var app
    @Environment(UIState.self) private var uiState
    @Environment(\.theme) private var theme
    var style: Style = .link
    /// Esc closes the guide too; off where Esc belongs to a search field
    /// (Find Your People, where it clears the search).
    var takesEscape = true

    var body: some View {
        let guide = app.setupGuide
        let title = guide.step == .start ? "Skip for Now" : "Not Now"
        Button { guide.skip() } label: {
            Text(title)
                .font(.ui(size: 13, weight: .semibold))
                .lineLimit(1)
                .padding(.horizontal, style == .capsule ? 14 : 4)
                .padding(.vertical, style == .capsule ? 7 : 4)
                .foregroundStyle(theme[style == .capsule ? ThemeKey.popoverForeground : ThemeKey.accentText])
                .background {
                    if style == .capsule {
                        Capsule().fill(theme[ThemeKey.popoverBackground].opacity(0.92))
                            .overlay(Capsule().strokeBorder(theme[ThemeKey.popoverBorder]))
                    }
                }
                .frame(minHeight: Platform.isMac ? nil : 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .linkPointer()
        // Esc, unless the palette or a search is open over the guide.
        .keyboardShortcut(takesEscape && uiState.commandPalette == nil && uiState.messageSearch == nil ? .cancelAction : nil)
        .accessibilityHint("Closes the guide and keeps your choices. Set Up Vela is in Settings whenever you want it.")
        .devTag("Setup guide skip", tokens: style == .capsule ? [ThemeKey.popoverBackground, ThemeKey.popoverForeground] : [ThemeKey.accentText])
    }
}

/// Where the page is in its path: a dot per page, the page's wider (and
/// pages passed filled, those to come outlined), and "2 of 4".
struct GuideProgress: View {
    @Environment(AppModel.self) private var app
    @Environment(\.theme) private var theme
    @Environment(\.increasesContrast) private var increasesContrast

    var body: some View {
        let guide = app.setupGuide
        if let position = guide.position, let path = guide.step.path {
            HStack(spacing: 10) {
                if position.count > 1 {
                    HStack(spacing: 6) {
                        ForEach(Array(guide.stepsInPath.enumerated()), id: \.element) { index, step in
                            let isCurrent = step == guide.step
                            let isPassed = index < position.index - 1
                            Capsule()
                                .fill(isCurrent || isPassed ? theme[ThemeKey.accent].opacity(isCurrent ? 1 : 0.6) : .clear)
                                .overlay {
                                    if !isCurrent && !isPassed {
                                        Capsule().strokeBorder(theme[ThemeKey.chatSecondaryForeground].opacity(increasesContrast ? 1 : 0.6), lineWidth: 1.2)
                                    }
                                }
                                .frame(width: isCurrent ? 20 : 8, height: 8)
                        }
                    }
                }
                Text(position.count > 1 ? "\(position.index) of \(position.count)" : path.title)
                    .font(.ui(size: 12, weight: .medium).monospacedDigit())
                    .foregroundStyle(theme[ThemeKey.chatSecondaryForeground])
                    .lineLimit(1)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(position.count > 1 ? "\(path.title), step \(position.index) of \(position.count)" : path.title)
        }
    }
}

/// Back, where the page is, and Next.
struct GuideBottomBar: View {
    @Environment(AppModel.self) private var app
    @Environment(\.theme) private var theme
    @LargeText private var isLargeText
    @CompactWidth private var isCompactWidth

    var body: some View {
        let guide = app.setupGuide
        Group {
            if isLargeText {
                VStack(spacing: 10) {
                    GuideProgress()
                    HStack(spacing: 12) {
                        back(guide)
                        next(guide)
                    }
                }
            } else {
                HStack(spacing: 12) {
                    back(guide).frame(maxWidth: .infinity, alignment: .leading)
                    GuideProgress()
                    next(guide).frame(maxWidth: .infinity, alignment: .trailing)
                }
            }
        }
        .padding(.horizontal, isCompactWidth ? 16 : 20)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity)
        .background(theme[ThemeKey.inputContainerBackground].ignoresSafeArea(edges: .bottom))
        .overlay(alignment: .top) {
            Rectangle().fill(theme[ThemeKey.titleBarBorder]).frame(height: 1)
        }
        .devTag("Setup guide bar", tokens: [ThemeKey.inputContainerBackground, ThemeKey.titleBarBorder])
    }

    private func back(_ guide: SetupGuide) -> some View {
        Button { guide.back() } label: {
            Label("Back", systemImage: "chevron.left")
        }
        .buttonStyle(GuideProminentButtonStyle(prominent: false))
        .keyboardShortcut("[", modifiers: .command)
        .disabled(!guide.canGoBack)
    }

    private func next(_ guide: SetupGuide) -> some View {
        let isLook = guide.step.path == .look
        return Button(nextTitle(guide)) { guide.next() }
            .buttonStyle(GuideProminentButtonStyle())
            // Return, on the pages with nothing to type in (Connect's
            // search takes Return itself).
            .keyboardShortcut(isLook ? .defaultAction : nil)
    }

    private func nextTitle(_ guide: SetupGuide) -> String {
        if guide.step == .connect { return app.sessions.isEmpty ? "Skip" : "Next" }
        return guide.step == guide.stepsInPath.last ? "Done" : "Next"
    }
}

/// The welcome scene as a band across the top, with the page's title over
/// its faded lower edge: each page's header (Find Your People has its
/// own, which folds away as you search: `FindYourPeopleView`).
struct GuideSceneBand<Accessory: View>: View {
    @Environment(\.theme) private var theme
    @Environment(\.chatStyle) private var style
    /// At the largest text sizes the band grows, so the title has room
    /// under Not Now, which grows with the text.
    @LargeText private var isLargeText
    let title: String
    let spokenTitle: String
    let height: CGFloat
    var titleSize: CGFloat = 30
    /// How far down the scene the band starts, as a share of its height.
    var sceneOffset: CGFloat = 0.30
    var focus: AccessibilityFocusState<Bool>.Binding
    @ViewBuilder var accessory: Accessory

    var body: some View {
        let scene = WelcomeScene(theme: theme)
        let background = theme[ThemeKey.chatBackground]
        let height = isLargeText ? self.height + 90 : self.height
        // Bigger with the text, up to half as big again.
        let titleSize = isLargeText ? min(Platform.uiSize(self.titleSize), self.titleSize * 1.5) : self.titleSize
        ZStack(alignment: .bottom) {
            Color.clear
            GlassTitle(title: LocalizedStringKey(title), scene: scene, font: style.font(size: titleSize, weight: .bold), size: titleSize)
                .lineLimit(isLargeText ? 3 : 2)
                .minimumScaleFactor(0.6)
                .padding(.horizontal, 20)
                .padding(.bottom, 10)
                .accessibilityLabel(spokenTitle)
                .accessibilityFocused(focus)
        }
        .frame(height: height)
        .frame(maxWidth: .infinity)
        .background {
            GeometryReader { proxy in
                let size = proxy.size
                // The status bar's height, above the band: the scene starts
                // under it, so nothing bright sits behind the time.
                let statusBar = max(0, size.height - height)
                // Tall enough to fill the band from `sceneOffset` down; a
                // little wider than an iPhone, so its faded sides are off
                // the screen, and in a wide pane no wider than the welcome
                // screen's, centered.
                let sceneWidth = max(min(size.width * 1.06, 760), height / (1 - sceneOffset) * WelcomeScene.aspectRatio)
                let sceneHeight = sceneWidth / WelcomeScene.aspectRatio
                WelcomeSceneView(scene: scene)
                    .equatable()
                    .frame(width: sceneWidth, height: sceneHeight)
                    .offset(y: statusBar - sceneHeight * sceneOffset)
                    .frame(width: size.width, height: size.height, alignment: .top)
                    .clipped()
                    .overlay {
                        LinearGradient(
                            stops: [.init(color: background.opacity(0), location: 0.35), .init(color: background, location: 1)],
                            startPoint: .top, endPoint: .bottom
                        )
                    }
                    // The status bar on the page's own color, and the scene
                    // fading in under it (or under the window's top edge).
                    .overlay(alignment: .top) {
                        LinearGradient(
                            stops: [
                                .init(color: background, location: 0),
                                .init(color: background, location: statusBar / (statusBar + 30)),
                                .init(color: background.opacity(0), location: 1),
                            ],
                            startPoint: .top, endPoint: .bottom
                        )
                        .frame(height: statusBar + 30)
                    }
            }
            .ignoresSafeArea(edges: .top)
            .accessibilityHidden(true)
        }
        .windowTitleBarArea()
        .overlay(alignment: .topTrailing) {
            accessory
                .padding(.top, 10)
                .padding(.trailing, 12)
        }
    }
}

// MARK: - Pages

/// The guide as the welcome screen, a page at a time: the scene shrinks to
/// a band with the page's title, the page under it, and Back, where it is
/// and Next at the bottom. Find Your People is the welcome screen's own
/// search (`FindYourPeopleView`), its band folding away as you search.
///
/// A page longer than the screen scrolls between the band and the bar,
/// clear of both at its end, and fades into the bar while there's more
/// below, so nothing reads as cut off.
struct GuidePagesContainer: View {
    @Environment(AppModel.self) private var app
    @Environment(UIState.self) private var uiState
    @Environment(\.theme) private var theme
    @CompactWidth private var isCompactWidth
    let isFullScreen: Bool
    @AccessibilityFocusState private var titleFocused: Bool
    /// More of the page below what shows: its foot fades into the bar.
    @State private var hasMoreBelow = false

    var body: some View {
        let guide = app.setupGuide
        let step = guide.step
        let hasNetworks = !app.sessions.isEmpty
        let margin: CGFloat = isCompactWidth ? 16 : 32
        VStack(spacing: 0) {
            if step == .connect {
                FindYourPeopleView(
                    model: uiState.setupGuideSearch(discovery: app.discovery),
                    header: .band,
                    title: step.title(guide: guide, hasNetworks: hasNetworks),
                    spokenTitle: step.spokenTitle(guide: guide, hasNetworks: hasNetworks),
                    subtitle: step.subtitle(guide: guide, hasNetworks: hasNetworks),
                    titleFocus: $titleFocused
                ) {
                    GuideSkipButton(style: .capsule, takesEscape: false)
                } below: {
                    EmptyView()
                } footer: {
                    GuideConnectExtras()
                }
                .guidePage(step)
            } else {
                GuideSceneBand(
                    title: step.title(guide: guide, hasNetworks: hasNetworks),
                    spokenTitle: step.spokenTitle(guide: guide, hasNetworks: hasNetworks),
                    height: isCompactWidth ? (step == .start ? 250 : 118) : (step == .start ? 290 : 150),
                    titleSize: isCompactWidth ? 28 : 32,
                    sceneOffset: step == .start ? (isCompactWidth ? 0.0 : 0.06) : 0.24,
                    focus: $titleFocused
                ) {
                    GuideSkipButton(style: .capsule)
                }
                ScrollViewReader { scroll in
                    ScrollView {
                        VStack(spacing: 22) {
                            Text(step.subtitle(guide: guide, hasNetworks: hasNetworks))
                                .font(.ui(size: 15))
                                .foregroundStyle(theme[ThemeKey.chatSecondaryForeground])
                                .multilineTextAlignment(.center)
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(maxWidth: 520)
                            GuideStepContent(step: step, scroll: scroll, margin: margin)
                        }
                        .frame(maxWidth: 680)
                        .padding(.horizontal, margin)
                        .padding(.top, 4)
                        // Clear of the bar and its fade at the very end.
                        .padding(.bottom, 32)
                        .frame(maxWidth: .infinity)
                        .guidePage(step)
                    }
                    .scrollBounceBehavior(.basedOnSize)
                    .onScrollGeometryChange(for: Bool.self) { geometry in
                        geometry.contentOffset.y + geometry.containerSize.height < geometry.contentSize.height - 2
                    } action: { _, more in
                        hasMoreBelow = more
                    }
                    .mask { GuideBottomFade(isOn: hasMoreBelow) }
                }
            }
            if step.path != nil {
                GuideBottomBar()
            }
        }
        .background(theme[ThemeKey.chatBackground].ignoresSafeArea())
        .guidePageChanges(step, focus: $titleFocused)
    }
}

/// A page's foot fading out above the bar while there's more of it below
/// (a mask: only its opacity counts).
struct GuideBottomFade: View {
    @Environment(\.reducesMotion) private var reduceMotion
    let isOn: Bool

    var body: some View {
        VStack(spacing: 0) {
            Rectangle().fill(.black)
            LinearGradient(colors: [.black, .black.opacity(isOn ? 0 : 1)], startPoint: .top, endPoint: .bottom)
                .frame(height: 28)
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.15), value: isOn)
    }
}
