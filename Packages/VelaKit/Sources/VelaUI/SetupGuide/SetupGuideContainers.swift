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
            // One surface, named, in front of the app it covers.
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Set Up Vela")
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
    @Environment(\.increasesContrast) private var increasesContrast
    var style: Style = .link
    /// Esc closes the guide too; off where Esc belongs to a search field
    /// (Find Your People, where it clears the search).
    var takesEscape = true

    var body: some View {
        let guide = app.setupGuide
        Button { guide.skip() } label: {
            Text("Not Now")
                .font(.ui(size: 13, weight: .semibold))
                .lineLimit(1)
                .padding(.horizontal, style == .capsule ? 14 : 4)
                .padding(.vertical, style == .capsule ? 7 : 4)
                .foregroundStyle(theme[style == .capsule ? ThemeKey.popoverForeground : ThemeKey.accentText])
                .background {
                    if style == .capsule {
                        Capsule().fill(theme[ThemeKey.popoverBackground].opacity(increasesContrast ? 1 : 0.92))
                            .overlay(Capsule().strokeBorder(theme[ThemeKey.popoverBorder]))
                    }
                }
                .frame(minHeight: Platform.isMac ? nil : 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .linkPointer()
        // Esc, unless the palette or a search is open over the guide.
        .keyboardShortcut(takesEscape && uiState.commandPalette == nil && uiState.commandField == nil ? .cancelAction : nil)
        .accessibilityHint("Closes the guide and keeps your choices. Set Up Vela is in Settings whenever you want it.")
        .devTag("Setup guide skip", tokens: style == .capsule ? [ThemeKey.popoverBackground, ThemeKey.popoverForeground] : [ThemeKey.accentText])
    }
}

/// Where the page is: a dot per page, the page's wider (and pages passed
/// filled, those to come outlined), and "2 of 5". Nothing for a guide of
/// one page (the first launch's nickname).
struct GuideProgress: View {
    @Environment(AppModel.self) private var app
    @Environment(\.theme) private var theme
    @Environment(\.increasesContrast) private var increasesContrast

    var body: some View {
        let guide = app.setupGuide
        let position = guide.position
        if position.count > 1 {
            HStack(spacing: 10) {
                HStack(spacing: 6) {
                    ForEach(Array(guide.steps.enumerated()), id: \.element) { index, step in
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
                .accessibilityHidden(true)
                Text("\(position.index) of \(position.count)")
                    .font(.ui(size: 12, weight: .medium).monospacedDigit())
                    .foregroundStyle(theme[ThemeKey.chatSecondaryForeground])
                    .lineLimit(1)
                    .accessibilityLabel("Step \(position.index) of \(position.count)")
            }
        }
    }
}

/// Back (or Skip), where the page is and Next in a row: the buttons at the
/// bar's ends and the step in its middle. Its ideal width is what that
/// takes with the step centered (twice the wider button's, and the step's),
/// so `ViewThatFits` takes it only where "2 of 4" shows whole.
///
/// An `HStack` with the buttons' frames as wide as they could be offered
/// the step only a third of the bar first: on a 375-point iPhone that's
/// 106 points, and the dots with "2 of 4" need 113, so it read "2…" with
/// room to spare between the buttons.
struct GuideBarRow: Layout {
    var spacing: CGFloat

    /// The ends' widths twice over (the wider one's), with the middle's.
    private func idealWidth(_ sizes: [CGSize]) -> CGFloat {
        guard let first = sizes.first, let last = sizes.last, sizes.count > 1 else { return sizes.first?.width ?? 0 }
        let middle = sizes.dropFirst().dropLast().map(\.width).reduce(0, +)
        return 2 * max(first.width, last.width) + middle + spacing * CGFloat(sizes.count - 1)
    }

    func makeCache(subviews: Subviews) -> [CGSize] {
        subviews.map { $0.sizeThatFits(.unspecified) }
    }

    func updateCache(_ cache: inout [CGSize], subviews: Subviews) {
        cache = makeCache(subviews: subviews)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout [CGSize]) -> CGSize {
        let ideal = idealWidth(cache)
        let height = cache.map(\.height).max() ?? 0
        if let width = proposal.width, width.isFinite { return CGSize(width: max(width, ideal), height: height) }
        return CGSize(width: ideal, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout [CGSize]) {
        for (index, subview) in subviews.enumerated() {
            let size = ProposedViewSize(cache[index])
            if index == 0 {
                subview.place(at: CGPoint(x: bounds.minX, y: bounds.midY), anchor: .leading, proposal: size)
            } else if index == subviews.count - 1 {
                subview.place(at: CGPoint(x: bounds.maxX, y: bounds.midY), anchor: .trailing, proposal: size)
            } else {
                subview.place(at: CGPoint(x: bounds.midX, y: bounds.midY), anchor: .center, proposal: size)
            }
        }
    }
}

/// Back, where the page is, and Next (Continue on Choose a Nickname, Done
/// on the last page), in a row where "2 of 4" fits between the buttons, and
/// where it doesn't (a small iPhone at the larger text sizes, and every
/// iPhone and iPad at the accessibility sizes), the step above them.
/// `onNext` comes first and can hold the page there (Choose a Nickname,
/// with something wrong).
///
/// On the first launch's Choose a Nickname, the ways straight past it sit
/// beside Continue (`NickPageExit`): always in view, the keyboard up or
/// not, at every text size. In Set Up Vela, Skip there goes on to the
/// look pages.
struct GuideBottomBar: View {
    @Environment(AppModel.self) private var app
    @Environment(\.theme) private var theme
    @LargeText private var isLargeText
    @CompactWidth private var isCompactWidth
    var onNext: (() -> Bool)?

    var body: some View {
        let guide = app.setupGuide
        Group {
            if guide.step == .nick, guide.flow == .firstLaunch {
                if isCompactWidth || isLargeText {
                    VStack(spacing: 6) {
                        NickPageExitButtons()
                        next(guide, fillsWidth: true)
                    }
                } else {
                    HStack(spacing: 12) {
                        NickPageExitButtons()
                        Spacer(minLength: 12)
                        next(guide)
                    }
                }
            } else if isLargeText {
                stacked(guide)
            } else {
                ViewThatFits(in: .horizontal) {
                    GuideBarRow(spacing: 12) {
                        if guide.canGoBack || skipsStep(guide) { leading(guide) } else { Color.clear.frame(width: 1, height: 1) }
                        GuideProgress()
                        next(guide)
                    }
                    stacked(guide)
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

    /// Where the page is, above Back and Next.
    private func stacked(_ guide: SetupGuide) -> some View {
        VStack(spacing: 10) {
            GuideProgress()
            HStack(spacing: 12) {
                leading(guide)
                next(guide)
            }
        }
    }

    /// Set Up Vela's Choose a Nickname: Skip, on to the look pages.
    private func skipsStep(_ guide: SetupGuide) -> Bool {
        guide.step == .nick && guide.flow == .setUp
    }

    /// Back, or on Set Up Vela's Choose a Nickname, Skip.
    @ViewBuilder
    private func leading(_ guide: SetupGuide) -> some View {
        if guide.canGoBack {
            back(guide)
        } else if skipsStep(guide) {
            Button { guide.next() } label: {
                Text("Skip")
                    .font(.ui(size: 13, upTo: 24, weight: .medium))
                    .frame(minHeight: Platform.isMac ? nil : 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(GuideLinkButtonStyle())
            .accessibilityHint("Keeps your nickname as it is, and goes on to the theme.")
        }
    }

    private func back(_ guide: SetupGuide) -> some View {
        Button { guide.back() } label: {
            Label("Back", systemImage: "chevron.left")
        }
        .buttonStyle(GuideProminentButtonStyle(prominent: false))
        .keyboardShortcut("[", modifiers: .command)
    }

    private func next(_ guide: SetupGuide, fillsWidth: Bool = false) -> some View {
        let step = guide.step
        return Button(nextTitle(guide)) {
            // Once per page: Return in a field and the default button can
            // both come here.
            guard guide.isShowing, guide.step == step, onNext?() ?? true else { return }
            guide.next()
        }
        .buttonStyle(GuideProminentButtonStyle(fillsWidth: fillsWidth))
        .keyboardShortcut(.defaultAction)
    }

    private func nextTitle(_ guide: SetupGuide) -> String {
        if guide.step == .nick { return "Continue" }
        return guide.isLastStep ? "Done" : "Next"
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
                WelcomeSceneArt(scene: scene)
                    .frame(width: sceneWidth, height: sceneHeight)
                    // Decoration: nothing for VoiceOver, here as well as on
                    // the band's background (iOS's audit still found the
                    // offset scene as an element with no description).
                    .accessibilityHidden(true)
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

/// The first launch's ways straight past Choose a Nickname (`NickPageExit`),
/// as quiet links beside Continue: in a row, or at the accessibility text
/// sizes one above another. Esc is Skip.
struct NickPageExitButtons: View {
    @Environment(AppModel.self) private var app
    @Environment(UIState.self) private var uiState
    @LargeText private var isLargeText

    var body: some View {
        let layout = isLargeText
            ? AnyLayout(VStackLayout(spacing: 0))
            : AnyLayout(HStackLayout(spacing: 18))
        layout { buttons }
            .devTag("Nickname exits", tokens: [ThemeKey.accentText])
    }

    private var buttons: some View {
        ForEach(NickPageExit.allCases, id: \.self) { exit in
            Button { exit.take(app: app, uiState: uiState) } label: {
                Text(exit.title)
                    .font(.ui(size: 13, upTo: 24, weight: .medium))
                    .lineLimit(1)
                    .fixedSize()
                    .frame(minHeight: Platform.isMac ? 24 : 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(GuideLinkButtonStyle())
            .keyboardShortcut(exit == .skip && uiState.commandPalette == nil && uiState.commandField == nil ? .cancelAction : nil)
            .accessibilityHint(exit.hint)
        }
    }
}

// MARK: - Pages

/// The guide a page at a time, as the welcome screen: Already Use Vela?
/// (a first launch's, with a bar of its own), Choose a Nickname, then the
/// look pages under a band of the welcome scene with the page's title,
/// with Back, where it is and Next at the bottom.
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
        let margin: CGFloat = isCompactWidth ? 16 : 32
        let nickPage = uiState.nickPageModel(app: app)
        VStack(spacing: 0) {
            if step == .sync {
                AlreadyUseVelaPage(titleFocus: $titleFocused)
                    .guidePage(step)
            } else if step == .nick {
                YourNickPage(model: nickPage, titleFocus: $titleFocused) {
                    // Once: Return in a field and the default button can
                    // both come here.
                    guard guide.isShowing, guide.step == .nick else { return }
                    if nickPage.commit(to: app.settings) { guide.next() }
                }
                .guidePage(step)
            } else {
                GuideSceneBand(
                    title: step.title,
                    spokenTitle: step.spokenTitle(guide: guide),
                    height: isCompactWidth ? 118 : 150,
                    titleSize: isCompactWidth ? 28 : 32,
                    sceneOffset: 0.24,
                    focus: $titleFocused
                ) {
                    GuideSkipButton(style: .capsule)
                }
                ScrollView {
                    VStack(spacing: 22) {
                        Text(step.subtitle)
                            .font(.ui(size: 15))
                            .foregroundStyle(theme[ThemeKey.chatSecondaryForeground])
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                            // On the page's own color, not on the title's
                            // glow, which reaches its top: under the glow's
                            // faint gradient Apple's audit couldn't find the
                            // text's background on iPad, and failed text
                            // that's 8.5:1 in Vela Night High Contrast.
                            .background(theme[ThemeKey.chatBackground])
                            .frame(maxWidth: 520)
                        GuideStepContent(step: step)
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
            if step == .sync {
                AlreadyUseVelaBar()
            } else {
                GuideBottomBar(onNext: step == .nick ? { nickPage.commit(to: app.settings) } : nil)
            }
        }
        .background(theme[ThemeKey.chatBackground].ignoresSafeArea())
        .guidePageChanges(step, focus: $titleFocused)
    }
}

/// A page's foot fading out above the bar while there's more of it below
/// (a mask: only its opacity counts). With Increase Contrast, no fade:
/// text there stays at full contrast, cut off at the bar.
struct GuideBottomFade: View {
    @Environment(\.reducesMotion) private var reduceMotion
    @Environment(\.increasesContrast) private var increasesContrast
    let isOn: Bool

    var body: some View {
        let fades = isOn && !increasesContrast
        VStack(spacing: 0) {
            Rectangle().fill(.black)
            LinearGradient(colors: [.black, .black.opacity(fades ? 0 : 1)], startPoint: .top, endPoint: .bottom)
                .frame(height: 28)
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.15), value: fades)
    }
}
