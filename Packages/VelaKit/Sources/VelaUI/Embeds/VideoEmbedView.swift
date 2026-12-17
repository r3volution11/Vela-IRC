// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI
import VelaCore
import VelaMedia
import VelaTheme

/// A YouTube/Vimeo/Twitch/Streamable/Reddit video.
///
/// Reddit videos play from their HLS stream in AVKit, and a Reddit "GIF" (a
/// video without sound) loops, muted. Vela can't tell whether a Reddit post
/// is NSFW, so their facade shows no picture of the video until it plays.
///
/// Player (full): a card with the provider badge, title and author over a
/// thumbnail facade up to `maxPlayerWidth` wide; clicking ▶ swaps in the real
/// player (a web view) at the video's aspect ratio, and × collapses it again.
/// Clicking the title or the line above it opens the link.
/// Compact: a one-line title row with ▶ that expands the player underneath;
/// a click anywhere on the row does the same.
/// A playing player can be expanded to fill the window; its spot here then
/// shows a placeholder.
///
/// The title, provider, community and author can be selected and copied
/// (drag, double- or triple-click) without opening or playing anything
/// (`linkClickArea`).
///
/// Nothing is loaded from the provider until the user clicks play; the
/// facade only fetches the thumbnail. The player itself lives in
/// `EmbedPlayerStore`, so it survives this view being re-created.
struct VideoEmbedView: View {
    @Environment(\.theme) private var theme
    @Environment(\.underlinesLinks) private var underlinesLinks
    @Environment(\.chatStyle) private var style
    @Environment(UIState.self) private var uiState
    @Environment(\.embedBlur) private var blur
    /// The line and link this video belongs to.
    let playerKey: EmbedPlayerKey
    /// The conversation its line is in: the player pauses as it leaves the
    /// screen (`EmbedPlayerStore.screenChanged(shown:)`).
    var bufferID: BufferID?
    let linkURL: URL
    let embed: EmbedInfo
    /// The link's policy; the thumbnail goes through it.
    let policy: MediaPolicy
    let compact: Bool
    var animateAppearance = false
    let onHide: () -> Void

    /// Widest a video player (or its facade) gets; 16:9 at this width is 315 tall.
    static let maxPlayerWidth: CGFloat = 560
    /// The player plus the card's accent bar and padding.
    private static let cardMaxWidth: CGFloat = maxPlayerWidth + 4 + 24
    /// The compact row's cap, the same as a Minimal link card's.
    private static let compactRowMaxWidth: CGFloat = LinkCardView.maxWidth

    /// The tallest a player gets: at least 315 (16:9 at full width), or the
    /// images' maximum height if that's taller. Portrait videos (Shorts) get
    /// more height so they aren't tiny.
    static func playerMaxHeight(aspectRatio: CGFloat, maxImageHeight: CGFloat) -> CGFloat {
        aspectRatio < 1 ? max(maxImageHeight, 490) : max(maxImageHeight, 315)
    }

    @State private var hoveringFacade = false
    /// The pointer is over the title or the line above it: the title is underlined.
    @State private var hoveringTitle = false
    @State private var hoveringHeader = false

    private var brand: Color {
        EmbedColors.color(hex: embed.provider.brandColor) ?? theme[ThemeKey.embedAccent]
    }

    private var playerMaxHeight: CGFloat {
        Self.playerMaxHeight(aspectRatio: embed.aspectRatio, maxImageHeight: style.maxImageHeight)
    }

    private var title: String? {
        embed.title.flatMap { $0.isEmpty ? nil : $0 }
    }

    private var store: EmbedPlayerStore { .shared }

    /// Inline, expanded, or nil while the facade shows.
    private var placement: EmbedPlayerPlacement? { store.placement(of: playerKey) }

    private var isPlaying: Bool { placement != nil }

    var body: some View {
        Group {
            if compact { compactBody } else { fullBody }
        }
        .embedFadeIn(animateAppearance)
        .contextMenu {
            Button(isPlaying ? "Stop Video" : "Play Video") { isPlaying ? stop() : play() }
            if isPlaying, embed.isGIF == true {
                // A Reddit "GIF" has no controls: it pauses like a GIF.
                let held = store.isLoopHeld(playerKey)
                Button(held ? "Play Animation" : "Pause Animation") { store.setLoopPlaying(held, for: playerKey) }
            }
            EmbedPlayerMenuItems(key: playerKey, onStartIfNeeded: play)
            Button("Open in Browser") { EmbedActions.open(linkURL) }
            Divider()
            EmbedLinkMenuItems(url: linkURL, onHide: onHide)
        }
    }

    private var playerSource: EmbedPlayerSource {
        guard embed.provider.playsNatively else { return .embed(embed) }
        return embed.isGIF == true ? .silentLoop(embed.embedURL) : .file(embed.embedURL)
    }

    private func play() {
        store.start(
            playerKey,
            source: playerSource,
            info: EmbedPlayerInfo(
                linkURL: linkURL,
                title: title,
                provider: embed.provider,
                siteName: embed.provider.displayName,
                aspectRatio: embed.aspectRatio
            ),
            bufferID: bufferID
        )
    }

    private func stop() {
        store.stop(playerKey)
    }

    // MARK: Full

    private var fullBody: some View {
        EmbedColumnLayout(spacing: 6, minWidth: 260, maxWidth: Self.cardMaxWidth - 4 - 24) {
            header
                .linkClickArea(linkURL)
                .onHoverUnlessHeld { hoveringHeader = $0 }
                .help("Open \(linkURL.absoluteString)")
            if let title {
                titleText(title, lineLimit: 2, size: style.fontSize + 1)
            }
            player(maxWidth: Self.maxPlayerWidth)
                .padding(.top, 2)
                .embedPrimaryMedia()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .embedCard(accent: brand)
        .frame(maxWidth: Self.cardMaxWidth, alignment: .leading)
    }

    private var header: some View {
        HStack(spacing: 6) {
            ProviderBadge(provider: embed.provider)
            if let community = embed.community, !community.isEmpty {
                Text("·").foregroundStyle(theme[ThemeKey.embedSiteName])
                Text(community)
                    .foregroundStyle(theme[ThemeKey.embedSiteName])
                    .lineLimit(1)
            }
            if let author = embed.authorName, !author.isEmpty {
                Text("·").foregroundStyle(theme[ThemeKey.embedSiteName])
                Text(author)
                    .foregroundStyle(theme[ThemeKey.embedSiteName])
                    .lineLimit(1)
            }
        }
        .font(style.font(size: max(9, style.fontSize - 2), weight: .medium))
        .textSelection(.enabled)
    }

    /// The video's title: a click opens the link, a drag selects.
    private func titleText(_ title: String, lineLimit: Int, size: Double) -> some View {
        Text(title)
            .font(style.font(size: size, weight: .semibold))
            .foregroundStyle(theme[ThemeKey.embedTitle])
            .underline(hoveringTitle || hoveringHeader || underlinesLinks)
            .lineLimit(lineLimit)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: lineLimit > 1)
            .textSelection(.enabled)
            .linkClickArea(linkURL)
            .onHoverUnlessHeld { hoveringTitle = $0 }
            .help("Open \(linkURL.absoluteString)")
            .accessibilityAddTraits(.isLink)
            .accessibilityAction { EmbedActions.open(linkURL) }
    }

    private func player(maxWidth: CGFloat) -> some View {
        FittedMediaLayout(aspectRatio: embed.aspectRatio, naturalSize: nil, maxWidth: maxWidth, maxHeight: playerMaxHeight) {
            switch placement {
            case .expanded:
                ExpandedPlayerPlaceholder(cornerRadius: 6) {
                    ExpandedVideoOverlay.returnToChat(uiState: uiState)
                }
            case .inline:
                ZStack {
                    // Letterboxing behind the video is always black.
                    Color.black
                    EmbedPlayerHost(key: playerKey, placement: .inline)
                }
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                .overlay(alignment: .topTrailing) {
                    PlayerOverlayButtons(key: playerKey, onClose: stop)
                        .padding(8)
                }
            case nil:
                ZStack {
                    Color.black
                    facade
                        .blurredMedia(embed.thumbnailURL.map { .url($0) } ?? .none, policy: policy, kind: .video)
                }
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            }
        }
        .embedPlayerVisibility(playerKey)
    }

    private var facade: some View {
        Button {
            play()
        } label: {
            ZStack {
                if let thumbnail = embed.thumbnailURL {
                    RemoteImageView(
                        url: thumbnail,
                        maxPixelSize: EmbedImagePipeline.pixelBudget(forPoints: Self.maxPlayerWidth),
                        policy: policy
                    ) {
                        theme[ThemeKey.embedPlaceholderBackground]
                    }
                } else {
                    // No picture of the video (Reddit) until it plays.
                    theme[ThemeKey.embedPlaceholderBackground]
                }
                PlayGlyph(diameter: 54, hovering: hoveringFacade)
            }
            .overlay(alignment: .bottomLeading) {
                if embed.isGIF == true {
                    AnimationBadge(compact: false, isPlaying: false, hovering: false, toggle: nil).padding(8)
                }
            }
            .contentShape(Rectangle())
            .clipped()
        }
        .buttonStyle(.plain)
        .onHoverUnlessHeld { hoveringFacade = $0 }
        .animation(.easeOut(duration: 0.12), value: hoveringFacade)
        .help("Play \(title ?? "video") here")
        .accessibilityLabel("Play \(embed.isGIF == true ? "GIF" : "video"): \(title ?? linkURL.absoluteString), \(embed.provider.displayName)")
        .accessibilityHint("Starts the \(embed.provider.displayName) player inline")
    }

    // MARK: Compact

    /// The compact row's ▶ (or a click on the row): plays the video, or
    /// closes the player. The first click on a blurred row only shows it.
    private func toggleCompactPlayer() {
        if !isPlaying, blur.isBlurred {
            blur.reveal()
            return
        }
        isPlaying ? stop() : play()
    }

    private var compactBody: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 7) {
                Button(action: toggleCompactPlayer) {
                    Image(systemName: isPlaying ? "stop.circle.fill" : "play.circle.fill")
                        .font(.system(size: max(12, style.fontSize + 1)))
                        .foregroundStyle(theme[ThemeKey.accent])
                }
                .buttonStyle(.plain)
                .outsideLinkClickArea()
                ProviderBadge(provider: embed.provider)
                    .textSelection(.enabled)
                if let community = embed.community, !community.isEmpty {
                    Text(community)
                        .font(style.font(size: max(9, style.fontSize - 2)))
                        .foregroundStyle(theme[ThemeKey.embedSiteName])
                        .lineLimit(1)
                        .textSelection(.enabled)
                }
                Text(title ?? EmbedActions.displayHost(linkURL))
                    .font(style.font(size: max(10, style.fontSize - 1), weight: .semibold))
                    .foregroundStyle(theme[ThemeKey.embedTitle])
                    .lineLimit(1)
                    .textSelection(.enabled)
                if let author = embed.authorName, !author.isEmpty {
                    Text("· \(author)")
                        .font(style.font(size: max(9, style.fontSize - 2)))
                        .foregroundStyle(theme[ThemeKey.embedSiteName])
                        .lineLimit(1)
                        .textSelection(.enabled)
                }
                if !isPlaying, let thumbnail = embed.thumbnailURL {
                    RemoteImageView(url: thumbnail, maxPixelSize: EmbedImagePipeline.pixelBudget(forPoints: 40), policy: policy) {
                        theme[ThemeKey.embedPlaceholderBackground]
                    }
                    .blurredMedia(.url(thumbnail), policy: policy, kind: .video, cornerRadius: 4)
                    .frame(width: 34, height: 22)
                    .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                }
            }
            .padding(.leading, 8)
            .padding(.trailing, isPlaying || embed.thumbnailURL == nil ? 10 : 4)
            .padding(.vertical, 4)
            .frame(minHeight: 28)
            .embedCard(accent: brand, cornerRadius: 6, accentWidth: 3)
            // A click anywhere plays (or closes) the video; a drag selects.
            .linkClickArea(linkURL, perform: toggleCompactPlayer)
            .frame(maxWidth: Self.compactRowMaxWidth, alignment: .leading)
            .help(isPlaying ? "Close the player" : "Play \(title ?? "video") here")
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(isPlaying ? "Close video" : "Play video"): \(title ?? linkURL.absoluteString), \(embed.provider.displayName)")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { toggleCompactPlayer() }

            if isPlaying {
                player(maxWidth: Self.maxPlayerWidth)
            }
        }
    }
}

// MARK: - Player chrome

/// Expand and × over a playing inline player.
struct PlayerOverlayButtons: View {
    let key: EmbedPlayerKey
    let onClose: () -> Void

    var body: some View {
        HStack(spacing: 6) {
            MediaOverlayButton(systemImage: "arrow.up.left.and.arrow.down.right", label: "Expand video") {
                EmbedPlayerStore.shared.expand(key)
            }
            MediaOverlayButton(systemImage: "xmark", label: "Close player", action: onClose)
        }
    }
}

/// "Expand Video" (starting the player first if needed), or "Return Video
/// to Chat" while it's expanded.
struct EmbedPlayerMenuItems: View {
    @Environment(UIState.self) private var uiState
    let key: EmbedPlayerKey
    let onStartIfNeeded: () -> Void

    var body: some View {
        let store = EmbedPlayerStore.shared
        if store.placement(of: key) == .expanded {
            Button("Return Video to Chat") { ExpandedVideoOverlay.returnToChat(uiState: uiState) }
        } else {
            Button("Expand Video") {
                if !store.isLive(key) { onStartIfNeeded() }
                store.expand(key)
            }
        }
    }
}

/// What a player's spot in its line shows while the player is expanded:
/// the same size as the player, with a way back.
struct ExpandedPlayerPlaceholder: View {
    @Environment(\.theme) private var theme
    @Environment(\.underlinesLinks) private var underlinesLinks
    @Environment(\.chatStyle) private var style
    var cornerRadius: CGFloat = 6
    let onReturn: () -> Void

    @State private var hovering = false

    var body: some View {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .fill(theme[ThemeKey.embedPlaceholderBackground])
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(theme[ThemeKey.embedBorder], lineWidth: 1)
            )
            .overlay {
                HStack(spacing: 6) {
                    Image(systemName: "arrow.up.left.and.arrow.down.right")
                        .foregroundStyle(theme[ThemeKey.embedSiteName])
                    Text("Playing in expanded view")
                        .foregroundStyle(theme[ThemeKey.embedSiteName])
                    Text("·")
                        .foregroundStyle(theme[ThemeKey.embedSiteName])
                    Button(action: onReturn) {
                        Text("Return")
                            .foregroundStyle(theme[ThemeKey.accent])
                            .underline(hovering || underlinesLinks)
                    }
                    .buttonStyle(.plain)
                    .onHoverUnlessHeld { hovering = $0 }
                    .linkPointer()
                    .help("Return the video to the chat")
                }
                .font(style.font(size: max(10, style.fontSize - 1), weight: .medium))
                .lineLimit(1)
                .padding(.horizontal, 12)
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Playing in expanded view")
            .accessibilityAction(named: "Return video to chat", onReturn)
    }
}

extension View {
    /// Reports whether a player's spot in its line is in view: scrolling it
    /// out of view pauses an inline player, and back into view plays a
    /// muted loop again (`EmbedPlayerStore`).
    func embedPlayerVisibility(_ key: EmbedPlayerKey) -> some View {
        modifier(EmbedPlayerVisibility(key: key))
    }
}

private struct EmbedPlayerVisibility: ViewModifier {
    @Environment(\.reducesMotion) private var reduceMotion
    let key: EmbedPlayerKey

    func body(content: Content) -> some View {
        content
            .onScrollVisibilityChange(threshold: 0.2) { visible in
                EmbedPlayerStore.shared.inlineVisibilityChanged(key, isVisible: visible, reduceMotion: reduceMotion)
            }
            .onDisappear {
                EmbedPlayerStore.shared.inlineSpotDisappeared(key)
            }
    }
}
