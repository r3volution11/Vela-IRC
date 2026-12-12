// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI
import VelaCore
import VelaFoundation
import VelaTheme

/// Find Your People: the welcome screen, and the setup guide's page of the
/// same name. The welcome scene and its title, a line, the search, the
/// topics, and what's at its foot (Add a Network or Bouncer…, iCloud).
///
/// Searching makes room for the results:
///
/// - Typing a search, or picking a topic (or the busiest channels), fades
///   the topics away and brings the results in where they were. A topic
///   shows as a token in the search box, with an × that clears it.
/// - The scene makes way as `SetupGuideDesign.Results` says: it collapses
///   into a band (R1), slides away with the search docked at the top and a
///   Cancel (R2), or stays behind the results, dimmed and softened (R3).
/// - On iPhone and iPad that happens as the field takes the focus, so the
///   field moves once, before any typing, and then stays put at the top,
///   above the keyboard. On the Mac it happens with the first letter.
/// - Clearing the search or the topic (the ×, Cancel or Esc) brings the
///   topics and the scene back.
///
/// Motion is a quick spring; with Reduce Motion, things fade in and out in
/// place. The scene is drawn once at a fixed size: collapsing it only
/// changes how much of it shows, so it isn't drawn again frame by frame.
struct FindYourPeopleView<Accessory: View, Below: View, Footer: View>: View {
    enum Header {
        /// The welcome screen: the scene large, the title over its foot,
        /// scrolling with the page.
        case hero
        /// The guide's page: the scene as a band across the top with the
        /// title in it (under the status bar on iPhone too).
        case band
    }

    @Environment(\.theme) private var theme
    @Environment(\.chatStyle) private var style
    @Environment(\.reducesMotion) private var reduceMotion
    @Environment(UIState.self) private var uiState
    @CompactWidth private var isCompactWidth
    @LargeText private var isLargeText

    @Bindable var model: ChannelSearchModel
    let header: Header
    let title: String
    let spokenTitle: String
    let subtitle: String
    let titleFocus: AccessibilityFocusState<Bool>.Binding
    let results: SetupGuideDesign.Results
    let accessory: Accessory
    let below: Below
    let footer: Footer

    /// The search field has the keyboard's focus.
    @State private var fieldFocused = false

    init(
        model: ChannelSearchModel,
        header: Header,
        title: String,
        spokenTitle: String? = nil,
        subtitle: String,
        titleFocus: AccessibilityFocusState<Bool>.Binding,
        results: SetupGuideDesign.Results = SetupGuideDesign.current.results,
        @ViewBuilder accessory: () -> Accessory,
        @ViewBuilder below: () -> Below,
        @ViewBuilder footer: () -> Footer
    ) {
        self.model = model
        self.header = header
        self.title = title
        self.spokenTitle = spokenTitle ?? title
        self.subtitle = subtitle
        self.titleFocus = titleFocus
        self.results = results
        self.accessory = accessory()
        self.below = below()
        self.footer = footer()
    }

    static var topID: String { "findYourPeople.top" }

    /// Something was asked for: a search, a topic, or the busiest channels.
    private var isActive: Bool { model.hasRequest }

    /// The search has the screen: something asked for, and on iPhone and
    /// iPad, the field with the focus.
    private var isSearching: Bool {
        #if os(iOS)
        isActive || fieldFocused
        #else
        isActive
        #endif
    }

    /// Quick and smooth; nothing moves with Reduce Motion.
    private var motion: Animation? { reduceMotion ? nil : .spring(duration: 0.35, bounce: 0.12) }
    private var fade: Animation { .easeOut(duration: 0.2) }

    var body: some View {
        let searching = isSearching
        GeometryReader { proxy in
            let margin: CGFloat = isCompactWidth ? 16 : WelcomeLayout.horizontalMargin
            ZStack(alignment: .top) {
                if results == .r3, searching {
                    FindYourPeopleBackdrop(size: proxy.size)
                        .transition(.opacity.animation(fade))
                }
                VStack(spacing: 0) {
                    if header == .band {
                        band(searching: searching)
                    }
                    ScrollViewReader { scroll in
                        ScrollView {
                            // One plain stack, so VoiceOver reads the title,
                            // the search, then the topics or results, in
                            // that order. As the search takes the screen
                            // it scrolls to the top, and stays there while
                            // you type.
                            VStack(spacing: 0) {
                                VStack(spacing: 0) {
                                    if header == .hero {
                                        hero(in: proxy.size, margin: margin, searching: searching)
                                    }
                                    if !searching {
                                        restLines(margin: margin)
                                            .transition(.opacity.animation(fade))
                                    }
                                }
                                .id(Self.topID)
                                searchBar(searching: searching, margin: margin)
                                content(margin: margin)
                            }
                            .frame(maxWidth: 1080)
                            .frame(maxWidth: .infinity)
                        }
                        .scrollBounceBehavior(.basedOnSize)
                        #if os(iOS)
                        .scrollDismissesKeyboard(.interactively)
                        #endif
                        // The search at the top as it takes the screen.
                        .onChange(of: searching) { _, now in
                            guard now else { return }
                            withAnimation(motion) { scroll.scrollTo(Self.topID, anchor: .top) }
                        }
                    }
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .animation(motion, value: searching)
        .animation(motion, value: isActive)
        // Typing takes over from a topic or the busiest channels.
        .onChange(of: model.query) { _, query in
            guard !query.isEmpty else { return }
            model.topic = nil
            model.showsPopular = false
        }
        .onAppear {
            if uiState.takeDemoSearchFocus() { fieldFocused = true }
        }
        .devTag("Find Your People", tokens: [ThemeKey.chatBackground, ThemeKey.chatForeground])
    }

    // MARK: The scene

    /// The welcome screen's scene and title. At rest the title rises over
    /// the scene's foot; searching, the scene shows only a band (R1), slides
    /// up out of view (R2) or fades into the backdrop (R3).
    @ViewBuilder
    private func hero(in size: CGSize, margin: CGFloat, searching: Bool) -> some View {
        let scene = WelcomeScene(theme: theme)
        if let sceneSize = WelcomeLayout.welcomeSceneSize(in: size, compact: isCompactWidth) {
            let titleSize = WelcomeLayout.titleSize(sceneWidth: sceneSize.width, maximum: isCompactWidth ? (size.width / 12).rounded() : .infinity)
            let lift = WelcomeLayout.titleLift(sceneHeight: sceneSize.height)
            let titleHeight = (titleSize * 1.3).rounded()
            let state: SetupGuideDesign.Results? = searching ? results : nil
            let bandHeight: CGFloat = isCompactWidth ? 92 : 108
            let restHeight = sceneSize.height + titleHeight - lift + 6
            let height: CGFloat = switch state {
            case nil: restHeight
            case .r1?: bandHeight
            case .r2?, .r3?: 0
            }
            let titleScale: CGFloat = state == .r1 ? 0.6 : 1
            // Where the title's frame sits: over the scene's foot at rest,
            // inside the band's foot (shrunk about its middle) in R1.
            let titleY: CGFloat = switch state {
            case nil, .r3?: sceneSize.height - lift
            case .r1?: bandHeight - 4 - titleHeight * (1 + titleScale) / 2
            case .r2?: -titleHeight
            }
            ZStack(alignment: .top) {
                WelcomeSceneView(scene: scene)
                    .equatable()
                    .frame(width: sceneSize.width, height: sceneSize.height)
                    // R1: the band shows the moon (or sun) and the peaks.
                    .offset(y: state == .r1 ? -sceneSize.height * 0.1 : 0)
                    .frame(width: min(sceneSize.width, size.width), height: state == .r1 ? bandHeight : sceneSize.height, alignment: .top)
                    .clipped()
                    .overlay(alignment: .bottom) {
                        if state == .r1 {
                            bandFoot.frame(height: bandHeight * 0.6)
                                .transition(.opacity)
                        }
                    }
                    .opacity(state == .r3 ? 0 : 1)
                GlassTitle(title: LocalizedStringKey(title), scene: scene, font: style.font(size: titleSize, weight: .bold), size: titleSize)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .padding(.horizontal, margin)
                    .frame(height: titleHeight)
                    .scaleEffect(titleScale)
                    .offset(y: titleY)
                    .opacity(state == nil || state == .r1 ? 1 : 0)
                    .accessibilityLabel(spokenTitle)
                    .accessibilityFocused(titleFocus)
            }
            // R2 slides the whole of it up as it goes.
            .offset(y: state == .r2 ? -restHeight * 0.35 : 0)
            .frame(maxWidth: .infinity)
            .frame(height: height, alignment: .top)
            .clipped()
            // The scene moves the window, as the title bar does.
            .windowTitleBarArea()
        } else if !searching {
            // Too small for the scene: the title alone.
            Text(title)
                .font(.ui(size: 24, weight: .bold))
                .foregroundStyle(theme[ThemeKey.chatForeground])
                .accessibilityAddTraits(.isHeader)
                .accessibilityLabel(spokenTitle)
                .accessibilityFocused(titleFocus)
                .padding(.top, 16)
                .padding(.bottom, 6)
                .transition(.opacity)
        }
    }

    /// The guide's band: the scene across the top with the title in it. In
    /// R1 it narrows to a slimmer band, the title shrinking with it; in R2
    /// it slides up out of view; in R3 it fades into the backdrop.
    private func band(searching: Bool) -> some View {
        let scene = WelcomeScene(theme: theme)
        let background = theme[ThemeKey.chatBackground]
        let state: SetupGuideDesign.Results? = searching ? results : nil
        let restHeight: CGFloat = (isCompactWidth ? 118 : 150) + (isLargeText ? 90 : 0)
        let height: CGFloat = switch state {
        case nil: restHeight
        case .r1?: isCompactWidth ? 64 : 72
        case .r2?, .r3?: 0
        }
        let baseSize: CGFloat = isCompactWidth ? 28 : 32
        let titleSize = isLargeText ? min(Platform.uiSize(baseSize), baseSize * 1.5) : baseSize
        return ZStack(alignment: .bottom) {
            Color.clear
            GlassTitle(title: LocalizedStringKey(title), scene: scene, font: style.font(size: titleSize, weight: .bold), size: titleSize)
                .lineLimit(isLargeText ? 3 : 2)
                .minimumScaleFactor(0.6)
                .padding(.horizontal, 20)
                .scaleEffect(state == .r1 ? 0.66 : 1, anchor: .bottom)
                .padding(.bottom, state == .r1 ? 6 : 10)
                .opacity(state == nil || state == .r1 ? 1 : 0)
                .accessibilityLabel(spokenTitle)
                .accessibilityFocused(titleFocus)
        }
        .frame(height: height)
        .frame(maxWidth: .infinity)
        .background {
            GeometryReader { proxy in
                let size = proxy.size
                // The status bar's height above the band: the scene starts
                // under it, on the page's own color.
                let statusBar = max(0, size.height - height)
                // Sized once, from the band at rest: collapsing only shows
                // less of it, never draws it again.
                let sceneWidth = max(min(size.width * 1.06, 760), restHeight / 0.76 * WelcomeScene.aspectRatio)
                let sceneHeight = sceneWidth / WelcomeScene.aspectRatio
                let shift: CGFloat = switch state {
                case nil, .r3?: sceneHeight * 0.24
                case .r1?: sceneHeight * 0.16
                case .r2?: sceneHeight * 0.24 + restHeight
                }
                WelcomeSceneView(scene: scene)
                    .equatable()
                    .frame(width: sceneWidth, height: sceneHeight)
                    .offset(y: statusBar - shift)
                    .frame(width: size.width, height: size.height, alignment: .top)
                    .clipped()
                    .overlay {
                        LinearGradient(
                            stops: [.init(color: background.opacity(0), location: 0.35), .init(color: background, location: 1)],
                            startPoint: .top, endPoint: .bottom
                        )
                    }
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
                    .opacity(state == .r3 ? 0 : 1)
            }
            .ignoresSafeArea(edges: .top)
            .accessibilityHidden(true)
        }
        .clipped()
        .windowTitleBarArea()
        .overlay(alignment: .topTrailing) {
            if state == nil {
                accessory
                    .padding(.top, 10)
                    .padding(.trailing, 12)
                    .transition(.opacity)
            }
        }
    }

    /// The R1 band's foot, fading into the page.
    private var bandFoot: some View {
        let background = theme[ThemeKey.chatBackground]
        return LinearGradient(colors: [background.opacity(0), background], startPoint: .top, endPoint: .bottom)
            .allowsHitTesting(false)
    }

    // MARK: At rest

    /// The line under the title, and what the screen adds under it.
    private func restLines(margin: CGFloat) -> some View {
        VStack(spacing: 6) {
            Text(subtitle)
                .font(header == .hero ? style.bodyFont : .ui(size: 15))
                .foregroundStyle(theme[ThemeKey.chatSecondaryForeground])
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            below
        }
        .frame(maxWidth: 560)
        .padding(.horizontal, margin)
        .padding(.top, header == .band ? 4 : 0)
        .padding(.bottom, 8)
    }

    // MARK: The search

    /// The search box: a topic as a token in it, and in R2 Cancel beside it
    /// while searching.
    private func searchBar(searching: Bool, margin: CGFloat) -> some View {
        HStack(spacing: 14) {
            ChannelSearchField(
                text: $model.query,
                placeholder: DiscoverSearchBox.placeholder,
                shortPlaceholder: DiscoverSearchBox.shortPlaceholder,
                isLarge: true,
                token: token,
                removeToken: clearRequest,
                isFocused: $fieldFocused,
                // R1 and R3: the × brings the welcome back; R2 stays docked
                // until Cancel, as iOS's search does.
                onClear: { if results != .r2 { fieldFocused = false } },
                onCancel: cancel
            )
            .frame(maxWidth: 600)
            if results == .r2, searching {
                Button("Cancel", action: cancel)
                    .buttonStyle(GuideLinkButtonStyle())
                    .font(.ui(size: 15, weight: .medium))
                    .frame(minHeight: Platform.isMac ? nil : 44)
                    .accessibilityHint("Clears the search and shows the welcome again.")
                    .transition(reduceMotion ? .opacity : .move(edge: .trailing).combined(with: .opacity))
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, margin)
        .padding(.vertical, 10)
    }

    /// The token for what the search is for, when it isn't typed.
    private var token: ChannelSearchToken? {
        guard model.trimmedQuery.isEmpty else { return nil }
        if let topic = model.topic { return ChannelSearchToken(title: topic.title, symbol: topic.symbol) }
        if model.showsPopular { return ChannelSearchToken(title: "Popular", symbol: "flame") }
        return nil
    }

    private func clearRequest() {
        model.topic = nil
        model.showsPopular = false
    }

    /// Cancel, or Esc in the field: the search, the topic and the focus go,
    /// and the welcome comes back.
    private func cancel() {
        model.query = ""
        clearRequest()
        fieldFocused = false
    }

    // MARK: Topics, then results

    /// The topics, where the results come in once something's asked for,
    /// and the screen's foot.
    private func content(margin: CGFloat) -> some View {
        VStack(spacing: 18) {
            if isActive {
                WelcomeChannels(model: model, isCompact: isCompactWidth)
                    .transition(.opacity.animation(fade))
            } else {
                VStack(spacing: 16) {
                    DiscoverSearchNote()
                    DiscoverTopicChips(model: model)
                    // Show Popular Channels, until something's asked for.
                    WelcomeChannels(model: model, isCompact: isCompactWidth)
                }
                .transition(.opacity.animation(fade))
            }
            footer
                .padding(.top, 12)
            if isActive {
                DiscoverSearchNote()
                    .padding(.top, 4)
            }
        }
        .padding(.horizontal, margin)
        .padding(.top, 10)
        .padding(.bottom, 32)
    }
}

/// R3's backdrop: the welcome scene filling the screen behind the results,
/// dimmed and softened. Drawn once, small, and scaled up, which softens it
/// for nothing; a light blur smooths what's left.
struct FindYourPeopleBackdrop: View {
    @Environment(\.theme) private var theme
    let size: CGSize

    var body: some View {
        let scene = WelcomeScene(theme: theme)
        let width = max(size.width, size.height * WelcomeScene.aspectRatio)
        let height = width / WelcomeScene.aspectRatio
        let factor: CGFloat = 5
        WelcomeSceneView(scene: scene)
            .equatable()
            .frame(width: width / factor, height: height / factor)
            .drawingGroup()
            .scaleEffect(factor)
            .frame(width: size.width, height: size.height)
            .clipped()
            .blur(radius: 4)
            .overlay { theme[ThemeKey.chatBackground].opacity(0.55) }
            .ignoresSafeArea()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .devTag("Find Your People backdrop", tokens: [ThemeKey.chatBackground])
    }
}
