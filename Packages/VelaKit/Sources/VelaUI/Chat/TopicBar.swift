// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI
#if !os(macOS)
import UIKit
#endif
import VelaCore
import VelaIRC
import VelaMedia
import VelaStore
import VelaTheme

/// What a tile's message list and the topic floating over it (`TopicBar`)
/// tell each other. The list says whether it's at the newest line, which
/// changes as the reader leaves it or comes back, never per frame.
@Observable
final class TopicBarModel {
    /// The list follows the newest line, with no message picked with the
    /// keyboard: the bar shows. Away from it, the bar is under the tabs, so
    /// nothing the reader scrolls or jumps to is behind it.
    private(set) var listIsAtRest = true
    /// The bar's height as last laid out, kept while it's away: the room
    /// the list leaves above its first row (`\.topicRoom`), so the oldest
    /// lines of a short conversation aren't behind the bar.
    fileprivate(set) var height: CGFloat = 0
    /// How the list opens links, for the topic's.
    @ObservationIgnored var openURL: OpenURLAction?

    func listChanged(isAtNewest: Bool, hasSelection: Bool) {
        let atRest = isAtNewest && !hasSelection
        if listIsAtRest != atRest { listIsAtRest = atRest }
    }
}

extension EnvironmentValues {
    /// The tile's topic bar, for its message list to say where it is.
    @Entry var topicBar: TopicBarModel?
    /// Room the list leaves above its first row for the topic bar.
    @Entry var topicRoom: CGFloat = 0
}

nonisolated enum TopicBarLook {
    /// The theme color's opacity over the messages, from what's set
    /// (`tabs.topicOpacity`). Solid with Reduce Transparency or Increase
    /// Contrast on, as system bars are.
    static func opacity(_ set: Double, reduceTransparency: Bool, increasesContrast: Bool) -> Double {
        reduceTransparency || increasesContrast ? 1 : min(1, max(0, set))
    }

    /// How much of the blur shows under it (`tabs.topicBlur`): none where
    /// nothing would show through.
    static func blur(_ set: Double, opacity: Double) -> Double {
        opacity >= 1 ? 0 : min(1, max(0, set))
    }

    /// Whether a tile has the bar at all: a channel, with its tabs in the
    /// title bar, where no header shows the topic. (Several tiles have
    /// headers of their own.)
    static func isOffered(isOn: Bool, kind: BufferKind, tabsInTitleBar: Bool) -> Bool {
        isOn && tabsInTitleBar && kind == .channel
    }
}

/// The channel's topic with tabs in the title bar: a strip floating over
/// the top of the messages, in the theme's colors, which the messages show
/// through, blurred (`tabs.showTopic`, `tabs.topicOpacity`,
/// `tabs.topicBlur`). Scrolling up to older messages slides it away under
/// the title bar, as web pages do with their headers, and coming back to
/// the newest brings it back. Clicking it opens the topic's popover.
struct TopicBar: View {
    @Environment(AppModel.self) private var app
    @Environment(UIState.self) private var uiState
    @Environment(\.reducesMotion) private var reduceMotion
    let buffer: BufferModel
    let session: NetworkSession
    let model: TopicBarModel

    @State private var showsPopover = false

    /// Room under the bar for its shadow, in what clips it.
    private static let shadowRoom: CGFloat = 10

    var body: some View {
        // Find in Conversation's matches can be anywhere in view.
        let isFinding = uiState.conversationFind?.bufferID == buffer.id
        let isShown = (model.listIsAtRest && !isFinding) || showsPopover
        ZStack(alignment: .top) {
            if isShown {
                strip
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { model.height = $0 }
                    .transition(reduceMotion ? .opacity : .move(edge: .top))
            }
        }
        .frame(maxWidth: .infinity, alignment: .top)
        .padding(.bottom, Self.shadowRoom)
        // Under the title bar, not over it.
        .clipped()
        .padding(.bottom, -Self.shadowRoom)
        .animation(reduceMotion ? nil : .snappy(duration: 0.25), value: isShown)
    }

    private var strip: some View {
        TopicStrip(topic: buffer.topic.map { IRCFormatting.strip($0) } ?? "", isJoined: buffer.isJoined, open: { showsPopover.toggle() })
            .popover(isPresented: $showsPopover, arrowEdge: TopicPopover.arrowEdge) {
                TopicPopover(buffer: buffer, session: session)
            }
            .environment(\.openURL, model.openURL ?? OpenURLAction { _ in .systemAction })
    }
}

/// The strip itself: the topic, on the theme's color over a blur.
private struct TopicStrip: View {
    @Environment(\.theme) private var theme
    @Environment(\.underlinesLinks) private var underlinesLinks
    let topic: String
    let isJoined: Bool
    let open: () -> Void

    var body: some View {
        Text(topic.isEmpty ? AttributedString(isJoined ? "No topic" : "Not joined") : linked)
            .font(.ui(size: 12))
            .foregroundStyle(theme[ThemeKey.titleBarTopicForeground])
            .tint(theme[ThemeKey.titleBarTopicLink])
            .lineSpacing(2)
            .lineLimit(3)
            .truncationMode(.tail)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background { TopicStripBackground() }
            .contentShape(Rectangle())
            .onTapGesture(perform: open)
            .help(topic)
            .accessibilityLabel(topic.isEmpty ? "No topic" : "Topic: \(topic)")
            .accessibilityHint("Shows the whole topic, and who set it.")
            .accessibilityAddTraits(.isButton)
            .modifier(AccessibilityDefaultAction(open))
            .modifier(HiddenBehindSnapshot())
    }

    /// The topic with its links to click.
    private var linked: AttributedString {
        var text = AttributedString()
        var rest = topic.startIndex
        for link in LinkDetector.links(in: topic) {
            text += AttributedString(topic[rest..<link.range.lowerBound])
            var piece = AttributedString(topic[link.range])
            piece.link = link.url
            if underlinesLinks { piece.underlineStyle = .single }
            text += piece
            rest = link.range.upperBound
        }
        return text + AttributedString(topic[rest...])
    }
}

private struct TopicStripBackground: View {
    @Environment(AppModel.self) private var app
    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.increasesContrast) private var increasesContrast

    var body: some View {
        let opacity = TopicBarLook.opacity(
            app.settings[.tabsTopicOpacity], reduceTransparency: reduceTransparency, increasesContrast: increasesContrast
        )
        let blur = TopicBarLook.blur(app.settings[.tabsTopicBlur], opacity: opacity)
        ZStack {
            if blur > 0 {
                TopicStripBlur(amount: blur)
            }
            theme[ThemeKey.titleBarTopicBackground].opacity(opacity)
        }
        .overlay(alignment: .bottom) {
            Rectangle().fill(theme[ThemeKey.titleBarBorder]).frame(height: 1)
        }
        .compositingGroup()
        .shadow(color: theme[ThemeKey.windowBackground].opacity(theme.kind == .dark ? 0.4 : 0.15), radius: 4, y: 1)
        .devTag(
            "Topic bar",
            tokens: [ThemeKey.titleBarTopicBackground, ThemeKey.titleBarTopicForeground, ThemeKey.titleBarTopicLink, ThemeKey.titleBarBorder]
        )
    }
}

/// The blur, as strong as asked. On the Mac a material's opacity softens its
/// blur; on iPhone and iPad it would mix the blur with the sharp messages
/// behind it, so a UIKit one is stopped partway (`PartialBlur`). A demo
/// snapshot can't draw either, and has a blurred picture of what's behind
/// (`SnapshotBackdrop`).
private struct TopicStripBlur: View {
    let amount: Double

    var body: some View {
        #if os(macOS)
        if SnapshotSupport.isActive, let image = SnapshotBackdrop.shared.image {
            GeometryReader { proxy in
                let frame = proxy.frame(in: .global)
                Image(nsImage: image)
                    .offset(x: -frame.minX, y: -frame.minY)
                    .frame(width: frame.width, height: frame.height, alignment: .topLeading)
                    .clipped()
            }
        } else {
            Rectangle().fill(.ultraThinMaterial).opacity(amount)
        }
        #else
        PartialBlur(amount: amount)
        #endif
    }
}

#if !os(macOS)
/// The system's ultra-thin material at part of its blur: its animation from
/// none, paused at `amount`.
private struct PartialBlur: UIViewRepresentable {
    let amount: Double

    func makeUIView(context: Context) -> BlurView { BlurView() }
    func updateUIView(_ view: BlurView, context: Context) { view.amount = amount }
    static func dismantleUIView(_ view: BlurView, coordinator: ()) { view.stop() }

    final class BlurView: UIVisualEffectView {
        var amount = 0.0 {
            didSet { if amount != oldValue { restart() } }
        }
        private var animator: UIViewPropertyAnimator?
        private var restarting: Task<Void, Never>?

        init() {
            super.init(effect: nil)
            isUserInteractionEnabled = false
            // The system ends paused animations while the app is away.
            NotificationCenter.default.addObserver(
                self, selector: #selector(restart), name: UIApplication.willEnterForegroundNotification, object: nil
            )
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError("init(coder:) isn't used") }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            if window == nil { stop() } else { restart() }
        }

        /// An animator can't be let go of while it's paused.
        func stop() {
            restarting?.cancel()
            restarting = nil
            animator?.stopAnimation(true)
            animator = nil
        }

        /// On the next turn of the run loop: SwiftUI updates views with
        /// animations off, where the whole blur would come at once.
        @objc private func restart() {
            restarting?.cancel()
            restarting = Task { [weak self] in
                guard !Task.isCancelled else { return }
                self?.start()
            }
        }

        private func start() {
            stop()
            effect = nil
            guard window != nil, amount > 0 else { return }
            let animator = UIViewPropertyAnimator(duration: 1, curve: .linear) { [weak self] in
                self?.effect = UIBlurEffect(style: .systemUltraThinMaterial)
            }
            animator.pausesOnCompletion = true
            animator.fractionComplete = amount
            self.animator = animator
        }
    }
}
#endif

/// Leaves the strip out while a demo snapshot takes the picture of what's
/// behind it.
private struct HiddenBehindSnapshot: ViewModifier {
    func body(content: Content) -> some View {
        #if os(macOS)
        if SnapshotSupport.isActive {
            content
                .opacity(SnapshotBackdrop.shared.hidesStrip ? 0 : 1)
                .onAppear { SnapshotBackdrop.shared.strips += 1 }
                .onDisappear { SnapshotBackdrop.shared.strips -= 1 }
        } else {
            content
        }
        #else
        content
        #endif
    }
}

/// Hands the list the room it leaves for the topic (`\.topicRoom`), from a
/// body of its own, so the tile's doesn't run as the topic's height changes.
struct TopicRoom: ViewModifier {
    let model: TopicBarModel?

    func body(content: Content) -> some View {
        content.environment(\.topicRoom, model?.height ?? 0)
    }
}
