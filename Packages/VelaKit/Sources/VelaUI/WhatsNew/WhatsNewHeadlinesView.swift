// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AVFoundation
import ImageIO
import SwiftUI
import VelaTheme

/// The headlines at the top of What's New, in the look `look` names
/// (``WhatsNewHeadlineLook``). The area takes the theme's colors and is
/// set apart from the notes under it: by a panel a step deeper than the
/// window, by a band tinted with the accent, or by raised cards.
///
/// A title and its line never share space with a clip: each has its own
/// part of the layout, the text wrapping and the headline growing as it
/// needs (`HeadlineRowLayout`, `ClipStageLayout`).
struct WhatsNewHeadlinesView: View {
    @Environment(\.theme) private var theme
    @Environment(\.increasesContrast) private var increasesContrast
    @LargeText private var isLargeText

    let headlines: [WhatsNewHeadline]
    let look: WhatsNewHeadlineLook
    /// The tallest a clip's frame may be, from the height the notes have.
    let maxClipHeight: CGFloat
    /// The notes' side margin: the band runs past it to the window's edges.
    let margin: CGFloat

    var body: some View {
        switch look {
        case .panel: panel
        case .band: band
        case .cards: cards
        }
    }

    private var borderWidth: CGFloat {
        ContrastStrength.lineWidth(1, increasesContrast: increasesContrast)
    }

    /// The area's edge, as strong as the text with Increase Contrast.
    private var borderColor: Color {
        increasesContrast ? theme[ThemeKey.whatsNewTitle].opacity(0.6) : theme[ThemeKey.whatsNewBorder]
    }

    // MARK: A: the panel

    private var panel: some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        return VStack(alignment: .leading, spacing: 22) {
            ForEach(headlines) { headline in
                VStack(alignment: .leading, spacing: 10) {
                    HeadlineClipView(headline: headline, maxHeight: maxClipHeight)
                    HeadlineText(headline: headline)
                }
            }
        }
        .padding(16)
        .background(shape.fill(theme[ThemeKey.whatsNewPanelBackground]))
        .overlay(shape.strokeBorder(borderColor, lineWidth: borderWidth))
        .devTag("What's New headlines", tokens: [ThemeKey.whatsNewPanelBackground, ThemeKey.whatsNewBorder])
        .padding(.horizontal, margin)
    }

    // MARK: B: the band

    private var band: some View {
        VStack(alignment: .leading, spacing: 24) {
            ForEach(headlines) { headline in
                HeadlineRowLayout(allowsSideBySide: !isLargeText) {
                    HeadlineClipView(headline: headline, maxHeight: maxClipHeight)
                    HeadlineText(headline: headline)
                }
            }
        }
        .padding(.horizontal, margin)
        .padding(.vertical, 24)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme[ThemeKey.whatsNewBandBackground])
        .overlay(alignment: .top) { rule }
        .overlay(alignment: .bottom) { rule }
        .devTag("What's New headlines", tokens: [ThemeKey.whatsNewBandBackground, ThemeKey.whatsNewBorder])
    }

    private var rule: some View {
        Rectangle()
            .fill(borderColor)
            .frame(height: borderWidth)
            .accessibilityHidden(true)
    }

    // MARK: C: cards

    private var cards: some View {
        VStack(alignment: .leading, spacing: 18) {
            ForEach(headlines) { headline in
                HeadlineCard(headline: headline, maxClipHeight: maxClipHeight, borderColor: borderColor, borderWidth: borderWidth)
            }
        }
        .padding(.horizontal, margin)
    }
}

/// Look C's card: the clip, then the text, on a surface raised above the
/// window by a shadow and an outline.
private struct HeadlineCard: View {
    @Environment(\.theme) private var theme
    let headline: WhatsNewHeadline
    let maxClipHeight: CGFloat
    let borderColor: Color
    let borderWidth: CGFloat

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        VStack(alignment: .leading, spacing: 12) {
            HeadlineClipView(headline: headline, maxHeight: maxClipHeight)
            HeadlineText(headline: headline)
                .padding(.horizontal, 4)
                .padding(.bottom, 4)
        }
        .padding(12)
        .background(shape.fill(theme[ThemeKey.whatsNewCardBackground]))
        .overlay(shape.strokeBorder(borderColor, lineWidth: borderWidth))
        .shadow(color: .black.opacity(theme.kind == .dark ? 0.38 : 0.11), radius: 12, y: 4)
        .devTag("What's New headline card", tokens: [ThemeKey.whatsNewCardBackground, ThemeKey.whatsNewBorder])
    }
}

/// A headline's title and line, as one element for VoiceOver.
struct HeadlineText: View {
    @Environment(\.theme) private var theme
    let headline: WhatsNewHeadline

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(headline.title)
                .font(.ui(size: 15, weight: .semibold))
                .foregroundStyle(theme[ThemeKey.whatsNewTitle])
            Text(headline.line)
                .font(.ui(size: 13))
                .foregroundStyle(theme[ThemeKey.whatsNewText])
        }
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(headline.accessibilityLabel)
        .devTag("Headline text", tokens: [ThemeKey.whatsNewTitle, ThemeKey.whatsNewText], font: .ui(size: 15, weight: .semibold))
    }
}

// MARK: - The clip

/// A headline's clip: its poster until it plays, then the video, muted
/// and looping, while it's on screen. With Reduce Motion it waits for
/// Play, and then loops until Pause. In demo mode `--whats-new-frame`
/// shows a still instead (``WhatsNewHeadlineStill``).
struct HeadlineClipView: View {
    @Environment(\.theme) private var theme
    @Environment(\.reducesMotion) private var reducesMotion
    @Environment(\.increasesContrast) private var increasesContrast
    @Environment(\.displayScale) private var displayScale
    let headline: WhatsNewHeadline
    let maxHeight: CGFloat

    @State private var still: CGImage?
    /// How many pixels across `still` was decoded for.
    @State private var stillBudget = 0
    @State private var size: CGSize = .zero
    /// Most of the clip is on screen.
    @State private var isVisible = false
    /// Set when the user plays or pauses it.
    @State private var userPlayback: Bool?
    /// The player exists: made once the clip has been on screen a moment,
    /// let go when it leaves.
    @State private var hasPlayer = false
    @State private var hovering = false

    private let demoStill = WhatsNewHeadlineStill.current

    static let cornerRadius: CGFloat = 8
    /// How long a clip waits on screen before its player is made.
    static let playerDelay: Duration = .milliseconds(150)

    private var isPlaying: Bool {
        WhatsNewHeadlinePlayback.shouldPlay(
            isVisible: isVisible, isStill: demoStill != nil, userChoice: userPlayback, reduceMotion: reducesMotion
        )
    }

    /// Playing, or a demo still standing in for a clip that would be.
    private var appearsPlaying: Bool {
        isPlaying || (demoStill != nil && WhatsNewHeadlinePlayback.shouldPlay(
            isVisible: true, isStill: false, userChoice: userPlayback, reduceMotion: reducesMotion
        ))
    }

    /// The still's decode size: the frame's longer side in pixels, rounded
    /// up to steps of 320 so resizing the window doesn't decode it again
    /// and again, and never past the clip's own size.
    private var budget: Int {
        let longest = max(size.width, size.height) * displayScale
        guard longest > 0 else { return 0 }
        let stepped = Int((longest / 320).rounded(.up)) * 320
        return min(stepped, Int(max(headline.pixelSize.width, headline.pixelSize.height)))
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Self.cornerRadius, style: .continuous)
        ClipStageLayout(aspectRatio: headline.aspectRatio, maxHeight: maxHeight) {
            ZStack {
                if let still {
                    Image(decorative: still, scale: 1)
                        .resizable()
                        .interpolation(.high)
                } else {
                    theme[ThemeKey.whatsNewMediaBackground]
                }
                if hasPlayer, let url = headline.clipURL {
                    HeadlineVideoView(fileURL: url, isPlaying: isPlaying)
                        .allowsHitTesting(false)
                }
            }
            .clipShape(shape)
            .overlay(shape.strokeBorder(mediaBorder, lineWidth: ContrastStrength.lineWidth(1, increasesContrast: increasesContrast)))
            .accessibilityHidden(true)
            .overlay { playButton }
            .overlay(alignment: .bottomTrailing) { pauseButton }
            .onHover { hovering = $0 }
            .onGeometryChange(for: CGSize.self, of: { $0.size }) { size = $0 }
            .devTag("Headline clip", tokens: [ThemeKey.whatsNewMediaBorder])
        }
        .background(shape.fill(theme[ThemeKey.whatsNewMediaBackground]))
        .devTag("Headline stage", tokens: [ThemeKey.whatsNewMediaBackground])
        .task(id: budget) { await loadStill() }
        .onScrollVisibilityChange(threshold: 0.3) { isVisible = $0 }
        .task(id: isPlaying) {
            guard isPlaying, !hasPlayer else { return }
            // A clip scrolled past never builds a player; Play starts at once.
            if userPlayback != true {
                do { try await Task.sleep(for: Self.playerDelay) } catch { return }
            }
            hasPlayer = true
        }
        .onChange(of: isVisible) { _, visible in
            // Off screen, the player goes, and its decoder with it; the
            // poster stands in until it's back.
            if !visible { hasPlayer = false }
        }
        .onDisappear {
            isVisible = false
            hasPlayer = false
        }
    }

    private var mediaBorder: Color {
        increasesContrast ? theme[ThemeKey.whatsNewTitle].opacity(0.55) : theme[ThemeKey.whatsNewMediaBorder]
    }

    @ViewBuilder
    private var playButton: some View {
        if WhatsNewHeadlinePlayback.showsPlayButton(isPlaying: appearsPlaying, userChoice: userPlayback, reduceMotion: reducesMotion) {
            Button {
                userPlayback = true
            } label: {
                PlayGlyph(diameter: 44, hovering: hovering)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .help("Play Video")
            .accessibilityLabel("Play Video")
            .accessibilityValue(headline.title)
        }
    }

    @ViewBuilder
    private var pauseButton: some View {
        if appearsPlaying {
            Button {
                userPlayback = false
            } label: {
                ClipPauseGlyph()
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Pause Video")
            .accessibilityLabel("Pause Video")
            .accessibilityValue(headline.title)
            .accessibilityShowsLargeContentViewer {
                Image(systemName: "pause.fill")
                Text("Pause Video")
            }
        }
    }

    private func loadStill() async {
        let budget = budget
        guard budget > 0, budget != stillBudget else { return }
        guard let image = await Self.decodeStill(headline, demoStill: demoStill, maxPixelSize: budget) else { return }
        still = image
        stillBudget = budget
    }

    /// The poster, or with `--whats-new-frame <seconds>` that frame of the
    /// clip, decoded off the main actor at `maxPixelSize` on its longer side.
    @concurrent
    private static func decodeStill(_ headline: WhatsNewHeadline, demoStill: WhatsNewHeadlineStill?, maxPixelSize: Int) async -> CGImage? {
        if case .time(let seconds)? = demoStill, let url = headline.clipURL {
            let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
            generator.appliesPreferredTrackTransform = true
            generator.maximumSize = CGSize(width: maxPixelSize, height: maxPixelSize)
            generator.requestedTimeToleranceBefore = .zero
            generator.requestedTimeToleranceAfter = .zero
            return try? await generator.image(at: CMTime(seconds: seconds, preferredTimescale: 600)).image
        }
        guard let url = headline.posterURL, let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }
}

/// The round Pause button in a playing clip's corner.
private struct ClipPauseGlyph: View {
    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        Image(systemName: "pause.fill")
            .font(.ui(size: 11, upTo: 15, weight: .bold))
            .foregroundStyle(theme[ThemeKey.settingsForeground])
            .frame(width: 28, height: 28)
            .background(Circle().fill(theme[ThemeKey.settingsBackground].opacity(reduceTransparency ? 1 : 0.85)))
            .overlay(Circle().strokeBorder(theme[ThemeKey.whatsNewMediaBorder], lineWidth: 1))
            .accessibilityHidden(true)
    }
}

// MARK: - Layouts

/// A clip's frame: as wide as it's offered and as tall as the clip at
/// that width, up to `maxHeight`. A clip that would be taller (an
/// iPhone's) is fitted into that height and centered, the frame's own
/// color either side of it.
nonisolated struct ClipStageLayout: Layout {
    /// The clip's width divided by its height.
    var aspectRatio: CGFloat
    var maxHeight: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let ratio = safeRatio
        let fallback = min(maxHeight * ratio, 480)
        let width = proposal.width.flatMap { $0.isFinite && $0 > 0 ? $0 : nil } ?? fallback
        return CGSize(width: width, height: min(width / ratio, maxHeight).rounded())
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let clip = Self.fitted(ratio: safeRatio, in: bounds.size)
        for subview in subviews {
            subview.place(at: CGPoint(x: bounds.midX, y: bounds.midY), anchor: .center, proposal: ProposedViewSize(clip))
        }
    }

    /// The clip's size inside a frame of `size`: as large as fits.
    static func fitted(ratio: CGFloat, in size: CGSize) -> CGSize {
        guard size.width > 0, size.height > 0 else { return .zero }
        if size.width / ratio <= size.height {
            return CGSize(width: size.width, height: (size.width / ratio).rounded())
        }
        return CGSize(width: (size.height * ratio).rounded(), height: size.height)
    }

    private var safeRatio: CGFloat {
        aspectRatio.isFinite && aspectRatio > 0 ? aspectRatio : 16.0 / 10.0
    }
}

/// Look B's headline: the clip beside its text where the row is wide
/// enough, the clip above the text otherwise (and always at the
/// accessibility text sizes). Two subviews: the clip, then the text. The
/// text gets a column of its own and grows the row as it wraps.
nonisolated struct HeadlineRowLayout: Layout {
    var allowsSideBySide = true
    /// Narrower than this, the clip goes above the text.
    var minimumSideBySideWidth: CGFloat = 440
    /// The clip's share of the row, side by side.
    var clipFraction: CGFloat = 0.46
    var columnSpacing: CGFloat = 18
    var stackedSpacing: CGFloat = 10

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard subviews.count == 2 else { return .zero }
        let width = proposal.width.flatMap { $0.isFinite && $0 > 0 ? $0 : nil } ?? 520
        let (clip, text) = sizes(width: width, subviews: subviews)
        if isSideBySide(width) {
            return CGSize(width: width, height: max(clip.height, text.height))
        }
        return CGSize(width: width, height: clip.height + stackedSpacing + text.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count == 2 else { return }
        let (clip, text) = sizes(width: bounds.width, subviews: subviews)
        if isSideBySide(bounds.width) {
            subviews[0].place(at: CGPoint(x: bounds.minX, y: bounds.midY - clip.height / 2), proposal: ProposedViewSize(clip))
            let x = bounds.minX + clip.width + columnSpacing
            subviews[1].place(at: CGPoint(x: x, y: bounds.midY - text.height / 2), proposal: ProposedViewSize(text))
        } else {
            subviews[0].place(at: bounds.origin, proposal: ProposedViewSize(clip))
            subviews[1].place(at: CGPoint(x: bounds.minX, y: bounds.minY + clip.height + stackedSpacing), proposal: ProposedViewSize(text))
        }
    }

    func isSideBySide(_ width: CGFloat) -> Bool {
        allowsSideBySide && width >= minimumSideBySideWidth
    }

    /// The clip's and the text's sizes in a row `width` wide.
    private func sizes(width: CGFloat, subviews: Subviews) -> (clip: CGSize, text: CGSize) {
        let clipWidth = isSideBySide(width) ? (width * clipFraction).rounded(.down) : width
        let textWidth = isSideBySide(width) ? width - clipWidth - columnSpacing : width
        let clip = subviews[0].sizeThatFits(ProposedViewSize(width: clipWidth, height: nil))
        let text = subviews[1].sizeThatFits(ProposedViewSize(width: textWidth, height: nil))
        return (CGSize(width: clipWidth, height: clip.height), CGSize(width: textWidth, height: text.height))
    }
}

// MARK: - The player

/// A headline's video, muted and looping, with no controls of its own.
/// Its player is its own (not `LoopingPlayerPool`'s), let go with the view.
#if os(macOS)
struct HeadlineVideoView: NSViewRepresentable {
    let fileURL: URL
    let isPlaying: Bool

    func makeNSView(context: Context) -> HeadlineVideoPlatformView {
        let view = HeadlineVideoPlatformView()
        view.update(fileURL: fileURL, isPlaying: isPlaying)
        return view
    }

    func updateNSView(_ view: HeadlineVideoPlatformView, context: Context) {
        view.update(fileURL: fileURL, isPlaying: isPlaying)
    }

    static func dismantleNSView(_ view: HeadlineVideoPlatformView, coordinator: ()) {
        view.tearDown()
    }
}
#else
struct HeadlineVideoView: UIViewRepresentable {
    let fileURL: URL
    let isPlaying: Bool

    func makeUIView(context: Context) -> HeadlineVideoPlatformView {
        let view = HeadlineVideoPlatformView()
        view.update(fileURL: fileURL, isPlaying: isPlaying)
        return view
    }

    func updateUIView(_ view: HeadlineVideoPlatformView, context: Context) {
        view.update(fileURL: fileURL, isPlaying: isPlaying)
    }

    static func dismantleUIView(_ view: HeadlineVideoPlatformView, coordinator: ()) {
        view.tearDown()
    }
}
#endif

/// `HeadlineVideoView`'s view: an `AVPlayerLayer` playing a
/// `LoopingPlayer`. It plays only while its window can be seen (on the Mac,
/// not hidden behind other windows, minimized or on another Space) and the
/// app is in front (iPhone and iPad), whatever SwiftUI asks.
final class HeadlineVideoPlatformView: PlatformView {
    private let playerLayer = AVPlayerLayer()
    private var looping: LoopingPlayer?
    private var wantsPlaying = false
    private var canBeSeen = true
    /// The app's going to the background and coming back (iPhone and iPad).
    private var appObservers: [NSObjectProtocol] = []
    /// Its window's being covered, minimized or shown again (the Mac).
    private var windowObserver: NSObjectProtocol?

    /// Whether the player is playing now, for tests.
    var isPlayerPlaying: Bool { (looping?.player.rate ?? 0) > 0 }

    override init(frame frameRect: CGRect) {
        super.init(frame: frameRect)
        playerLayer.videoGravity = .resizeAspect
        playerLayer.backgroundColor = CGColor(gray: 0, alpha: 0)
        #if os(macOS)
        wantsLayer = true
        layer?.addSublayer(playerLayer)
        setAccessibilityElement(false)
        #else
        layer.addSublayer(playerLayer)
        isUserInteractionEnabled = false
        isAccessibilityElement = false
        appObservers = [
            observe(UIApplication.didEnterBackgroundNotification, object: nil) { $0.canBeSeen = false },
            observe(UIApplication.didBecomeActiveNotification, object: nil) { $0.canBeSeen = true },
        ]
        #endif
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    #if os(macOS)
    override func layout() {
        super.layout()
        layOutPlayer()
    }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func scrollWheel(with event: NSEvent) {
        nextResponder?.scrollWheel(with: event)
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if let windowObserver { NotificationCenter.default.removeObserver(windowObserver) }
        windowObserver = nil
        guard let window else { return }
        canBeSeen = window.occlusionState.contains(.visible)
        windowObserver = observe(NSWindow.didChangeOcclusionStateNotification, object: window) { view in
            view.canBeSeen = view.window?.occlusionState.contains(.visible) ?? false
        }
        applyPlayback()
    }
    #else
    override func layoutSubviews() {
        super.layoutSubviews()
        layOutPlayer()
    }
    #endif

    private func layOutPlayer() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        playerLayer.frame = bounds
        CATransaction.commit()
    }

    func update(fileURL: URL, isPlaying: Bool) {
        if fileURL != looping?.fileURL {
            looping?.invalidate()
            let looping = LoopingPlayer(fileURL: fileURL)
            playerLayer.player = looping.player
            self.looping = looping
        }
        wantsPlaying = isPlaying
        applyPlayback()
    }

    private func applyPlayback() {
        guard let player = looping?.player else { return }
        if wantsPlaying, canBeSeen {
            if player.rate == 0 { player.play() }
        } else {
            player.pause()
        }
    }

    /// Lets the player go, with its decoder.
    func tearDown() {
        for observer in appObservers + [windowObserver].compactMap({ $0 }) {
            NotificationCenter.default.removeObserver(observer)
        }
        appObservers = []
        windowObserver = nil
        looping?.invalidate()
        playerLayer.player = nil
        looping = nil
    }

    /// Calls `change`, then plays or pauses to match, on each `name`.
    private func observe(
        _ name: Notification.Name,
        object: AnyObject?,
        _ change: @escaping @MainActor (HeadlineVideoPlatformView) -> Void
    ) -> NSObjectProtocol {
        NotificationCenter.default.addObserver(forName: name, object: object, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                change(self)
                self.applyPlayback()
            }
        }
    }
}
