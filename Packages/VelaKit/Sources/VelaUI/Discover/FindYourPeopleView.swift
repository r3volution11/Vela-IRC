// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI
import VelaCore
import VelaFoundation
import VelaTheme

/// Find Your People, the welcome screen: the welcome scene and its title, a
/// line, the search, the topics, and what's at its foot (Add a Network or
/// Bouncer…, iCloud).
///
/// Searching takes the screen, as iOS's search does:
///
/// - The scene and the title slide up out of view, the search box docks at
///   the top with Cancel beside it, and the results fill the screen.
/// - Typing a search, or picking a topic (or the busiest channels), fades
///   the topics away and brings the results in where they were. A topic
///   shows as a token in the search box, with an × that clears it.
/// - On iPhone and iPad that happens as the field takes the focus, so the
///   field moves once, before any typing, and then stays put at the top,
///   above the keyboard. On the Mac it happens with the first letter.
/// - Cancel (or Esc) clears the search and the topic and brings the
///   welcome back; the field's × clears the text and stays.
///
/// Motion is a quick spring; with Reduce Motion, things fade in and out in
/// place. The scene is drawn once at a fixed size: sliding it away only
/// moves and clips it, so it isn't drawn again frame by frame.
struct FindYourPeopleView<Accessory: View, Below: View, Footer: View>: View {
    @Environment(\.theme) private var theme
    @Environment(\.chatStyle) private var style
    @Environment(\.reducesMotion) private var reduceMotion
    @Environment(UIState.self) private var uiState
    @CompactWidth private var isCompactWidth

    @Bindable var model: ChannelSearchModel
    let title: String
    let subtitle: String
    let titleFocus: AccessibilityFocusState<Bool>.Binding
    let accessory: Accessory
    let below: Below
    let footer: Footer

    /// The search field has the keyboard's focus.
    @State private var fieldFocused = false

    init(
        model: ChannelSearchModel,
        title: String,
        subtitle: String,
        titleFocus: AccessibilityFocusState<Bool>.Binding,
        @ViewBuilder accessory: () -> Accessory,
        @ViewBuilder below: () -> Below,
        @ViewBuilder footer: () -> Footer
    ) {
        self.model = model
        self.title = title
        self.subtitle = subtitle
        self.titleFocus = titleFocus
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
            ScrollViewReader { scroll in
                ScrollView {
                    // One plain stack, so VoiceOver reads the title, the
                    // search, then the topics or results, in that order. As
                    // the search takes the screen it scrolls to the top,
                    // and stays there while you type.
                    VStack(spacing: 0) {
                        VStack(spacing: 0) {
                            hero(in: proxy.size, margin: margin, searching: searching)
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

    /// The welcome scene and title. At rest the title rises over the
    /// scene's foot; searching, both slide up out of view.
    @ViewBuilder
    private func hero(in size: CGSize, margin: CGFloat, searching: Bool) -> some View {
        let scene = WelcomeScene(theme: theme)
        if let sceneSize = WelcomeLayout.welcomeSceneSize(in: size, compact: isCompactWidth) {
            let titleSize = WelcomeLayout.titleSize(sceneWidth: sceneSize.width, maximum: isCompactWidth ? (size.width / 12).rounded() : .infinity)
            let lift = WelcomeLayout.titleLift(sceneHeight: sceneSize.height)
            let titleHeight = (titleSize * 1.3).rounded()
            let restHeight = sceneSize.height + titleHeight - lift + 6
            ZStack(alignment: .top) {
                WelcomeSceneView(scene: scene)
                    .equatable()
                    .frame(width: sceneSize.width, height: sceneSize.height)
                    .frame(width: min(sceneSize.width, size.width))
                    .clipped()
                GlassTitle(title: LocalizedStringKey(title), scene: scene, font: style.font(size: titleSize, weight: .bold), size: titleSize)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .padding(.horizontal, margin)
                    .frame(height: titleHeight)
                    .offset(y: sceneSize.height - lift)
                    .accessibilityFocused(titleFocus)
            }
            // Slides up as it goes, while the frame closes over it.
            .offset(y: searching ? -restHeight * 0.35 : 0)
            .opacity(searching ? 0 : 1)
            .frame(maxWidth: .infinity)
            .frame(height: searching ? 0 : restHeight, alignment: .top)
            .clipped()
            .overlay(alignment: .topTrailing) {
                if !searching {
                    accessory
                        .padding(.top, 8)
                        .padding(.trailing, margin)
                        .transition(.opacity)
                }
            }
            // The scene moves the window, as the title bar does.
            .windowTitleBarArea()
        } else if !searching {
            // Too small for the scene: the title alone.
            VStack(spacing: 8) {
                accessory
                Text(title)
                    .font(.ui(size: 24, weight: .bold))
                    .foregroundStyle(theme[ThemeKey.chatForeground])
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityFocused(titleFocus)
            }
            .padding(.top, 16)
            .padding(.bottom, 6)
            .transition(.opacity)
        }
    }

    // MARK: At rest

    /// The line under the title, and what the screen adds under it.
    private func restLines(margin: CGFloat) -> some View {
        VStack(spacing: 6) {
            Text(subtitle)
                .font(style.bodyFont)
                .foregroundStyle(theme[ThemeKey.chatSecondaryForeground])
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            below
        }
        .frame(maxWidth: 560)
        .padding(.horizontal, margin)
        .padding(.bottom, 8)
    }

    // MARK: The search

    /// The search box: a topic as a token in it, and Cancel beside it while
    /// searching.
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
                onCancel: cancel
            )
            .frame(maxWidth: 600)
            if searching {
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
