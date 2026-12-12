// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI
import VelaCore
import VelaFoundation
import VelaStore
import VelaTheme

/// Set Up Vela, in the container `SetupGuideDesign.Container` picks
/// (Pages, Sheet or Side by Side) for where it is: the whole screen on an
/// iPhone, the conversation's place on an iPad or a Mac, or a sheet.
struct SetupGuideView: View {
    enum Placement {
        /// The whole screen: an iPhone, or a narrow iPad window.
        case fullScreen
        /// In the conversation's place, beside the sidebar.
        case pane
        /// In a sheet over the window.
        case sheet
    }

    @Environment(AppModel.self) private var app
    @Environment(UIState.self) private var uiState
    @Environment(\.theme) private var theme
    let placement: Placement
    var container: SetupGuideDesign.Container = SetupGuideDesign.current.container
    /// Add a Network or Bouncer…, from a sheet: its own sheet over it.
    @State private var addingNetwork: NetworkEditorTarget?

    var body: some View {
        Group {
            switch (container, placement) {
            case (_, .sheet): GuideSheetContainer()
            case (.split, .pane): GuideSplitContainer()
            case (.split, .fullScreen): GuideSplitPhoneContainer()
            case (_, .fullScreen): GuidePagesContainer(isFullScreen: true)
            case (_, .pane): GuidePagesContainer(isFullScreen: false)
            }
        }
        .environment(\.setupGuideActions, SetupGuideActions(addNetwork: addNetworkAction))
        // A network added from the guide, or joined through Quick Connect,
        // finishes Connect.
        .onChange(of: app.sessions.count) { old, new in
            if new > old { app.setupGuide.networkAdded() }
        }
        .modifier(GuideSheetDialogs(isSheet: placement == .sheet, addingNetwork: $addingNetwork))
        .devTag("Setup guide", tokens: [ThemeKey.chatBackground, ThemeKey.chatForeground])
    }

    private var addNetworkAction: @MainActor @Sendable () -> Void {
        if placement == .sheet {
            let editor = $addingNetwork
            return { editor.wrappedValue = .new }
        }
        let uiState = uiState
        return { uiState.networkEditor = .new }
    }
}

/// A sheet can't show the window's sheets over it: the guide's sheet has
/// its own Quick Connect and network editor.
private struct GuideSheetDialogs: ViewModifier {
    let isSheet: Bool
    @Binding var addingNetwork: NetworkEditorTarget?

    func body(content: Content) -> some View {
        if isSheet {
            content
                .channelBrowserDialogs()
                .sheet(item: $addingNetwork) { target in
                    Group {
                        #if os(iOS)
                        AddNetworkSheet()
                        #else
                        NetworkEditorView(target: target)
                        #endif
                    }
                    .sheetCorners()
                }
        } else {
            content
        }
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
        .keyboardShortcut(uiState.commandPalette == nil && uiState.messageSearch == nil ? .cancelAction : nil)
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
    var showsCount = true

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
                if showsCount {
                    Text(position.count > 1 ? "\(position.index) of \(position.count)" : path.title)
                        .font(.ui(size: 12, weight: .medium).monospacedDigit())
                        .foregroundStyle(theme[ThemeKey.chatSecondaryForeground])
                        .lineLimit(1)
                }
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
    /// Side by Side's column: narrower, so the count goes.
    var isNarrow = false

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
                    GuideProgress(showsCount: !isNarrow)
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
/// its faded lower edge: Pages' header, and Side by Side's on iPhone.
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

/// A page's title and line, as text (Sheet and Side by Side).
struct GuidePageTitle: View {
    @Environment(AppModel.self) private var app
    @Environment(\.theme) private var theme
    let step: SetupGuideStep
    var size: CGFloat = 24
    var alignment: HorizontalAlignment = .leading
    var focus: AccessibilityFocusState<Bool>.Binding

    var body: some View {
        let guide = app.setupGuide
        let hasNetworks = !app.sessions.isEmpty
        VStack(alignment: alignment, spacing: 6) {
            Text(step.title(guide: guide, hasNetworks: hasNetworks))
                .font(.ui(size: size, weight: .bold))
                .foregroundStyle(theme[ThemeKey.chatForeground])
                .accessibilityAddTraits(.isHeader)
                .accessibilityLabel(step.spokenTitle(guide: guide, hasNetworks: hasNetworks))
                .accessibilityFocused(focus)
            Text(step.subtitle(guide: guide, hasNetworks: hasNetworks))
                .font(.ui(size: 14))
                .foregroundStyle(theme[ThemeKey.chatSecondaryForeground])
                .fixedSize(horizontal: false, vertical: true)
        }
        .multilineTextAlignment(alignment == .center ? .center : .leading)
        .frame(maxWidth: .infinity, alignment: alignment == .center ? .center : .leading)
    }
}

// MARK: - B1: Pages

/// The guide as the welcome screen, a page at a time: the scene shrinks to
/// a band with the page's title, the page under it, and Back, where it is
/// and Next at the bottom. The whole screen on iPhone; a column in the
/// conversation's place on iPad and Mac, beside the sidebar.
struct GuidePagesContainer: View {
    @Environment(AppModel.self) private var app
    @Environment(\.theme) private var theme
    @CompactWidth private var isCompactWidth
    let isFullScreen: Bool
    @AccessibilityFocusState private var titleFocused: Bool

    var body: some View {
        let guide = app.setupGuide
        let step = guide.step
        let hasNetworks = !app.sessions.isEmpty
        let margin: CGFloat = isCompactWidth ? 16 : 32
        VStack(spacing: 0) {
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
                    .padding(.bottom, 28)
                    .frame(maxWidth: .infinity)
                    .guidePage(step)
                }
                .scrollBounceBehavior(.basedOnSize)
            }
            if step.path != nil {
                GuideBottomBar()
            }
        }
        .background(theme[ThemeKey.chatBackground].ignoresSafeArea())
        .guidePageChanges(step, focus: $titleFocused)
    }
}

// MARK: - B2: Sheet

/// The guide in a sheet over the welcome screen: Back, where it is and Not
/// Now along the top, the page, and Next at the bottom. Full height on
/// iPhone; about 720 × 600 on iPad and Mac.
struct GuideSheetContainer: View {
    @Environment(AppModel.self) private var app
    @Environment(\.theme) private var theme
    @CompactWidth private var isCompactWidth
    @LargeText private var isLargeText
    @AccessibilityFocusState private var titleFocused: Bool

    static let size = CGSize(width: 720, height: 600)

    var body: some View {
        let guide = app.setupGuide
        let step = guide.step
        let margin: CGFloat = isCompactWidth ? 18 : 28
        VStack(spacing: 0) {
            header(guide)
            SettingsHairline()
            ScrollViewReader { scroll in
                ScrollView {
                    VStack(spacing: 20) {
                        if step == .start || step == .done {
                            sceneTitle(step)
                        } else {
                            GuidePageTitle(step: step, focus: $titleFocused)
                        }
                        GuideStepContent(step: step, scroll: scroll, margin: margin)
                    }
                    .padding(.horizontal, margin)
                    .padding(.top, 18)
                    .padding(.bottom, 24)
                    .frame(maxWidth: 680)
                    .frame(maxWidth: .infinity)
                    .guidePage(step)
                }
                .scrollBounceBehavior(.basedOnSize)
            }
            if step.path != nil {
                footer(guide)
            }
        }
        .sheetBackground(theme[ThemeKey.chatBackground])
        .guidePageChanges(step, focus: $titleFocused)
    }

    private func header(_ guide: SetupGuide) -> some View {
        let buttons = HStack {
                if guide.canGoBack {
                    Button { guide.back() } label: {
                        Label("Back", systemImage: "chevron.left")
                            .font(.ui(size: 14, weight: .medium))
                            .labelStyle(.titleAndIcon)
                            .frame(minHeight: Platform.isMac ? nil : 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(GuideLinkButtonStyle())
                    .keyboardShortcut("[", modifiers: .command)
                }
                Spacer()
                GuideSkipButton()
            }
        return Group {
            if isLargeText {
                VStack(spacing: 4) {
                    buttons
                    GuideProgress(showsCount: false)
                }
                .padding(.bottom, 8)
            } else {
                ZStack {
                    GuideProgress(showsCount: !isCompactWidth)
                    buttons
                }
            }
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 52)
    }

    /// The first and last pages: the welcome scene, small, with the title.
    private func sceneTitle(_ step: SetupGuideStep) -> some View {
        let guide = app.setupGuide
        let hasNetworks = !app.sessions.isEmpty
        let scene = WelcomeScene(theme: theme)
        let width: CGFloat = isCompactWidth ? 300 : 340
        let height = (width / WelcomeScene.aspectRatio).rounded()
        return VStack(spacing: 6) {
            if !isLargeText {
                WelcomeSceneView(scene: scene)
                    .equatable()
                    .frame(width: width, height: height)
                    .padding(.bottom, -height * 0.16)
            }
            GlassTitle(title: LocalizedStringKey(step.title(guide: guide, hasNetworks: hasNetworks)), scene: scene, font: .ui(size: 28, weight: .bold), size: 28)
                .accessibilityLabel(step.spokenTitle(guide: guide, hasNetworks: hasNetworks))
                .accessibilityFocused($titleFocused)
            Text(step.subtitle(guide: guide, hasNetworks: hasNetworks))
                .font(.ui(size: 14))
                .foregroundStyle(theme[ThemeKey.chatSecondaryForeground])
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 460)
        }
        .frame(maxWidth: .infinity)
    }

    private func footer(_ guide: SetupGuide) -> some View {
        let isLook = guide.step.path == .look
        let title: String = if guide.step == .connect {
            app.sessions.isEmpty ? "Skip" : "Next"
        } else {
            guide.step == guide.stepsInPath.last ? "Done" : "Next"
        }
        return HStack {
            if !isCompactWidth { Spacer() }
            Button(title) { guide.next() }
                .buttonStyle(GuideProminentButtonStyle(fillsWidth: isCompactWidth))
                .keyboardShortcut(isLook ? .defaultAction : nil)
        }
        .padding(.horizontal, isCompactWidth ? 18 : 20)
        .padding(.vertical, 12)
        .background(theme[ThemeKey.chatBackground])
        .overlay(alignment: .top) { SettingsHairline() }
    }
}

// MARK: - B3: Side by Side

/// The pages' list and the page's controls in a column at the left, and a
/// large live preview filling the rest (iPad and Mac).
struct GuideSplitContainer: View {
    @Environment(AppModel.self) private var app
    @Environment(UIState.self) private var uiState
    @Environment(\.theme) private var theme
    @AccessibilityFocusState private var titleFocused: Bool
    /// Connect's search, shared with its results in the preview.
    @State private var search: ChannelSearchModel?

    var body: some View {
        let guide = app.setupGuide
        let step = guide.step
        HStack(spacing: 0) {
            VStack(spacing: 0) {
                HStack {
                    Text("Set Up Vela")
                        .font(.ui(size: 13, weight: .semibold))
                        .foregroundStyle(theme[ThemeKey.chatSecondaryForeground])
                        .accessibilityAddTraits(.isHeader)
                    Spacer()
                    GuideSkipButton()
                }
                .padding(.horizontal, 18)
                .frame(minHeight: 52)
                .windowTitleBarArea()
                GuideStepList()
                    .padding(.horizontal, 10)
                    .padding(.bottom, 10)
                SettingsHairline()
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        GuidePageTitle(step: step, size: 21, focus: $titleFocused)
                        Group {
                            switch step {
                            case .start: GuideStartContent(stacks: true)
                            case .done: GuideDoneContent()
                            default: GuideStepContent(step: step, showsPreview: false, channelSearch: search)
                            }
                        }
                    }
                    .padding(18)
                    .guidePage(step)
                }
                .scrollBounceBehavior(.basedOnSize)
                if step.path != nil {
                    GuideBottomBar(isNarrow: true)
                }
            }
            .frame(width: Platform.isMac ? 380 : 420)
            .background(theme[ThemeKey.chatBackground])
            SettingsHairline(vertical: true)
            GuideLargePreview(step: step, search: search)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(theme[ThemeKey.settingsBackground])
        }
        .guidePageChanges(step, focus: $titleFocused)
        .onAppear {
            guard search == nil else { return }
            search = uiState.setupGuideSearch(discovery: app.discovery)
        }
    }
}

/// The guide's pages as a list, each with whether it's done: the current
/// one selected, passed ones checked. Choosing one goes there.
struct GuideStepList: View {
    @Environment(AppModel.self) private var app
    @Environment(\.theme) private var theme

    var body: some View {
        let guide = app.setupGuide
        VStack(alignment: .leading, spacing: 2) {
            row(.start, guide: guide)
            group(.look, guide: guide)
            group(.connect, guide: guide)
            row(.done, guide: guide)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Pages")
    }

    private func group(_ path: SetupGuidePath, guide: SetupGuide) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(path.title.uppercased())
                .font(.ui(size: 10.5, weight: .semibold))
                .tracking(0.5)
                .foregroundStyle(theme[ThemeKey.chatSecondaryForeground])
                .padding(.horizontal, 10)
                .padding(.top, 8)
                .padding(.bottom, 2)
                .accessibilityAddTraits(.isHeader)
                .accessibilityLabel(path.title)
            ForEach(path.steps, id: \.self) { step in
                row(step, guide: guide)
            }
        }
    }

    private func row(_ step: SetupGuideStep, guide: SetupGuide) -> some View {
        let isCurrent = guide.step == step
        let isDone = step == .start ? guide.step != .start : guide.isDone(step)
        return Button { guide.jump(to: step) } label: {
            HStack(spacing: 9) {
                Image(systemName: isDone ? "checkmark.circle.fill" : (isCurrent ? "circle.inset.filled" : "circle"))
                    .font(.ui(size: 13, weight: .medium))
                    .foregroundStyle(isDone || isCurrent ? theme[ThemeKey.accentText] : theme[ThemeKey.chatSecondaryForeground])
                    .frame(width: 18)
                Text(step.listTitle)
                    .font(.ui(size: 13, weight: isCurrent ? .semibold : .regular))
                    .foregroundStyle(theme[isCurrent ? ThemeKey.sidebarActiveForeground : ThemeKey.chatForeground])
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .frame(minHeight: Platform.isMac ? 28 : 40)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(isCurrent ? theme[ThemeKey.sidebarActiveBackground] : .clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(step.listTitle)
        .accessibilityValue(isDone ? "Done" : (isCurrent ? "Current page" : ""))
        .accessibilityAddTraits(isCurrent ? [.isButton, .isSelected] : .isButton)
        .devTag("Setup guide page row", tokens: isCurrent ? [ThemeKey.sidebarActiveBackground, ThemeKey.sidebarActiveForeground] : [ThemeKey.chatForeground])
    }
}

/// Side by Side's preview: the welcome scene on the first and last pages,
/// the window and a conversation with the choices so far, or Connect's
/// channels.
struct GuideLargePreview: View {
    @Environment(\.theme) private var theme
    let step: SetupGuideStep
    let search: ChannelSearchModel?

    var body: some View {
        switch step {
        case .start, .done:
            GeometryReader { proxy in
                let scene = WelcomeScene(theme: theme)
                let width = min(proxy.size.width - 80, 640)
                let height = (width / WelcomeScene.aspectRatio).rounded()
                // The scene alone: the column has the page's title.
                WelcomeSceneView(scene: scene)
                    .equatable()
                    .frame(width: width, height: height)
                    .frame(width: proxy.size.width, height: proxy.size.height)
            }
            .background(theme[ThemeKey.chatBackground])
        case .connect:
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if let search {
                        WelcomeChannels(model: search, isCompact: false)
                    }
                }
                .padding(32)
                .frame(maxWidth: 900)
                .frame(maxWidth: .infinity)
            }
            .background(theme[ThemeKey.chatBackground])
        default:
            ScrollView {
                GuidePreview(step: step, isLarge: true)
                    .padding(40)
                    .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }
}

/// Side by Side on iPhone: the preview on top, the page's controls under
/// it, and Back and Next at the bottom.
struct GuideSplitPhoneContainer: View {
    @Environment(AppModel.self) private var app
    @Environment(\.theme) private var theme
    @LargeText private var isLargeText
    @AccessibilityFocusState private var titleFocused: Bool

    var body: some View {
        let guide = app.setupGuide
        let step = guide.step
        let hasNetworks = !app.sessions.isEmpty
        VStack(spacing: 0) {
            Group {
                switch step {
                case .start, .done, .connect:
                    GuideSceneBand(
                        title: step.title(guide: guide, hasNetworks: hasNetworks),
                        spokenTitle: step.spokenTitle(guide: guide, hasNetworks: hasNetworks),
                        height: step == .connect ? 118 : 210,
                        titleSize: 28,
                        sceneOffset: step == .connect ? 0.24 : 0.0,
                        focus: $titleFocused
                    ) {
                        GuideSkipButton(style: .capsule)
                    }
                default:
                    VStack(spacing: 4) {
                        HStack {
                            Spacer()
                            GuideSkipButton()
                        }
                        GuidePreview(step: step)
                            // At the largest text sizes, a window onto its
                            // top: the controls stay on screen under it.
                            .frame(maxHeight: isLargeText ? 260 : nil, alignment: .top)
                            .clipped()
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 14)
                    .background(theme[ThemeKey.settingsBackground].ignoresSafeArea(edges: .top))
                    .overlay(alignment: .bottom) { SettingsHairline() }
                }
            }
            ScrollViewReader { scroll in
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        if step.path == .look {
                            GuidePageTitle(step: step, size: 22, focus: $titleFocused)
                        } else {
                            Text(step.subtitle(guide: guide, hasNetworks: hasNetworks))
                                .font(.ui(size: 15))
                                .foregroundStyle(theme[ThemeKey.chatSecondaryForeground])
                                .multilineTextAlignment(.center)
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(maxWidth: .infinity)
                        }
                        GuideStepContent(step: step, showsPreview: step == .connect, scroll: scroll, margin: 16)
                    }
                    .padding(16)
                    .guidePage(step)
                }
                .scrollBounceBehavior(.basedOnSize)
            }
            if step.path != nil {
                GuideBottomBar()
            }
        }
        .background(theme[ThemeKey.chatBackground].ignoresSafeArea())
        .guidePageChanges(step, focus: $titleFocused)
    }
}
