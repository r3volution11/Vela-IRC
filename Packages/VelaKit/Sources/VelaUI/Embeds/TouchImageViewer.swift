// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import CoreGraphics
#if os(iOS)
import SwiftUI
import UIKit
import UniformTypeIdentifiers
import VelaMedia
import VelaTheme

/// The full-screen image viewer on iPhone and iPad, over everything, on
/// the theme's window color.
///
/// Pinch or double-tap to zoom (double-tap again to fit), drag to look
/// around a zoomed image, and swipe up or down to close. A tap shows or
/// hides the buttons: Close, and Play or Pause for an animation, Copy,
/// Open in Browser and Share, whose sheet saves an image to Photos.
///
/// Without gestures: VoiceOver reads the image as the chat did, swipes up
/// or down on it zoom (it's adjustable), and its actions are Zoom In, Zoom
/// Out and Actual Size; the escape gesture closes. With VoiceOver or Switch
/// Control on, the buttons stay. A keyboard has Esc to close and ⌘+, ⌘−
/// and ⌘0 to zoom: the viewer takes the keys as it opens, and gives them
/// back as it closes. With Reduce Transparency the backdrop and the button
/// panel are solid.
@MainActor
enum ImageViewer {
    private static weak var controller: UIViewController?
    /// What had the keys as the viewer opened, such as the message box or
    /// the messages: the viewer takes them (`ViewerKeyResponderView`), and
    /// closing it gives them back.
    private static weak var keysBefore: UIView?

    /// Whether the viewer is open: a command from the menu bar closes it
    /// first (`MenuInvocation`).
    static var isShowing: Bool { controller != nil }

    /// Whether the viewer is open, for the menu bar to follow: File →
    /// Close Tab (⌘W) says Close Image while it is
    /// (`VelaCommandCatalog.closeTab(inMainWindow:)`).
    static let presence = Presence()

    @Observable @MainActor
    final class Presence {
        fileprivate(set) var isShowing = false
    }

    static func present(_ item: ImageViewerItem, theme: ResolvedTheme, reduceMotion: Bool) {
        dismiss(animated: false)
        guard let presenter = topViewController() else { return }
        keysBefore = (UIResponder.velaFirstResponder as? UIView).flatMap { $0 is UIWindow ? nil : $0 }
        let root = TouchImageViewerView(item: item, onClose: { dismiss() })
            .environment(\.theme, theme)
            .accessibilityPreferences()
            .onDisappear { disappeared() }
        let host = UIHostingController(rootView: root)
        host.view.backgroundColor = .clear
        host.modalPresentationStyle = .overFullScreen
        host.modalTransitionStyle = .crossDissolve
        // The viewer says whether the status bar shows.
        host.modalPresentationCapturesStatusBarAppearance = true
        host.overrideUserInterfaceStyle = theme.kind == .dark ? .dark : .light
        presenter.present(host, animated: !reduceMotion)
        controller = host
        presence.isShowing = true
    }

    static func dismiss(animated: Bool = true) {
        guard let controller else { return }
        self.controller = nil
        presence.isShowing = false
        let keys = keysBefore
        keysBefore = nil
        controller.dismiss(animated: animated && !Platform.reducesMotion) {
            // Unless what had them has gone, or something else took them.
            let now = UIResponder.velaFirstResponder
            guard let keys, keys.window != nil, now == nil || now is UIWindow else { return }
            _ = keys.becomeFirstResponder()
        }
    }

    /// Gone without `dismiss`, as when what it was over went: no longer
    /// showing. (Gone by `dismiss`, it already isn't; a viewer that
    /// replaced it still is.)
    private static func disappeared() {
        guard controller?.presentingViewController == nil else { return }
        controller = nil
        presence.isShowing = false
    }

    /// The share sheet for what's showing: an image as its file (so it
    /// keeps its type, and an animation its frames), a GIF site's video as
    /// its link.
    static func share(_ item: ImageViewerItem) {
        guard let controller else { return }
        let shared: Any
        switch item.media {
        case .image(let image):
            guard let file = try? SharedImageFile.write(image, from: item.mediaURL) else { return }
            shared = file
        case .loopingVideo:
            shared = item.linkURL
        }
        let sheet = UIActivityViewController(activityItems: [shared], applicationActivities: nil)
        if let popover = sheet.popoverPresentationController {
            // iPad: from the bottom corner, where the Share button is.
            let bounds = controller.view.bounds
            popover.sourceView = controller.view
            popover.sourceRect = CGRect(x: bounds.maxX - 60, y: bounds.maxY - 60, width: 1, height: 1)
        }
        controller.present(sheet, animated: true)
    }

    /// The view controller on top in the foreground window.
    private static func topViewController() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let active = scenes.filter { $0.activationState == .foregroundActive }
        let window = (active.isEmpty ? scenes : active).flatMap(\.windows).first(where: \.isKeyWindow)
        var top = window?.rootViewController
        while let presented = top?.presentedViewController, !presented.isBeingDismissed {
            top = presented
        }
        return top
    }
}

/// An image written out for the share sheet, named as its link names it.
enum SharedImageFile {
    static func write(_ image: LoadedImage, from url: URL) throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appending(path: "Shared Images", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appending(path: name(for: url, utType: image.utType))
        try image.data.write(to: file, options: .atomic)
        return file
    }

    /// The link's file name, with the extension its type has when the
    /// name has none ("image" without either).
    static func name(for url: URL, utType: String?) -> String {
        var name = url.lastPathComponent.removingPercentEncoding ?? url.lastPathComponent
        if name.isEmpty || name == "/" { name = "image" }
        name = name.replacingOccurrences(of: "/", with: "-")
        let typeExtension = utType.flatMap { UTType($0)?.preferredFilenameExtension }
        if (name as NSString).pathExtension.isEmpty, let typeExtension {
            name += "." + typeExtension
        }
        return name
    }
}

private struct TouchImageViewerView: View {
    @Environment(\.theme) private var theme
    @Environment(\.reducesMotion) private var reduceMotion
    @Environment(\.displayScale) private var displayScale
    // The system's settings: this window doesn't get `VelaEnvironmentModifier`.
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled
    @Environment(\.accessibilitySwitchControlEnabled) private var switchControlEnabled
    let item: ImageViewerItem
    let onClose: () -> Void

    @State private var still: UIImage?
    @State private var player = AnimatedImagePlayer()
    /// A looping video's play state (an image's is the player's).
    @State private var videoPlaying = false
    @State private var copied = false
    @State private var showsChrome = true

    /// The zoom once a pinch ends, and the pinch under way.
    @State private var zoom: CGFloat = 1
    @State private var pinch: CGFloat = 1
    /// Where a zoomed image is moved to, and the drag under way.
    @State private var pan: CGSize = .zero
    @State private var panDrag: CGSize = .zero
    /// A drag up or down that closes the viewer, at full size.
    @State private var closeDrag: CGFloat = 0

    private static let maxZoom = ViewerZoom.maxZoom
    private static let doubleTapZoom: CGFloat = 2.5

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let fitted = fittedSize(in: size)
            ZStack {
                theme[ThemeKey.windowBackground]
                    .opacity(backdropOpacity)
                    .accessibilityHidden(true)
                imageView
                    .frame(width: fitted.width, height: fitted.height)
                    .scaleEffect(scale)
                    .offset(x: pan.width + panDrag.width, y: pan.height + panDrag.height + closeDrag)
                    .accessibilityElement()
                    .accessibilityLabel(item.accessibilityLabel)
                    .accessibilityAddTraits(.isImage)
                    .accessibilityValue(ViewerZoom.valueDescription(zoom))
                    // Pinching and double-tapping, for VoiceOver (swipe up or
                    // down) and Switch Control or Voice Control (actions).
                    .accessibilityAdjustableAction { direction in
                        switch direction {
                        case .increment: setZoom(ViewerZoom.zoomedIn(from: zoom), fitted: fitted, in: size)
                        case .decrement: setZoom(ViewerZoom.zoomedOut(from: zoom), fitted: fitted, in: size)
                        @unknown default: break
                        }
                    }
                    .accessibilityAction(named: "Zoom In") {
                        setZoom(ViewerZoom.zoomedIn(from: zoom), fitted: fitted, in: size, announce: true)
                    }
                    .accessibilityAction(named: "Zoom Out") {
                        setZoom(ViewerZoom.zoomedOut(from: zoom), fitted: fitted, in: size, announce: true)
                    }
                    .accessibilityAction(named: "Actual Size") {
                        setZoom(actualSizeZoom(fitted: fitted), fitted: fitted, in: size, announce: true)
                    }
            }
            .frame(width: size.width, height: size.height)
            .contentShape(Rectangle())
            .gesture(taps(fitted: fitted, in: size))
            .simultaneousGesture(magnify(fitted: fitted, in: size))
            .simultaneousGesture(drag(fitted: fitted, in: size))
            .background { keyboardCommands(fitted: fitted, in: size) }
        }
        .ignoresSafeArea()
        .overlay {
            if chromeShown {
                chrome
                    .transition(.opacity)
            }
        }
        .statusBarHidden(!chromeShown)
        .onAppear(perform: start)
        .onDisappear { player.pause() }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Image viewer")
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape, onClose)
    }

    private var scale: CGFloat { zoom * pinch }

    private var isZoomed: Bool { scale > 1.01 }

    /// The buttons show unless a tap hid them. With VoiceOver or Switch
    /// Control they always do: activating the image is a tap, and Close
    /// must stay within reach.
    private var chromeShown: Bool {
        showsChrome || voiceOverEnabled || switchControlEnabled
    }

    /// Fades as the image is dragged away to close; solid with Reduce
    /// Transparency, so nothing shows through.
    private var backdropOpacity: Double {
        reduceTransparency ? 1 : 0.97 * (1 - min(abs(closeDrag) / 500, 0.7))
    }

    /// Zooms to `target` about the middle of what's showing, for VoiceOver
    /// and the keyboard (a pinch or a double tap zooms where it is).
    /// `announce` says the new zoom, for actions VoiceOver doesn't read
    /// back by itself (an adjustable value it does).
    private func setZoom(_ target: CGFloat, fitted: CGSize, in size: CGSize, announce: Bool = false) {
        let settled = min(max(target, 1), Self.maxZoom)
        if abs(settled - zoom) > 0.001 {
            let ratio = settled / max(zoom, 1)
            withAnimation(reduceMotion ? nil : .smooth(duration: 0.2)) {
                pan = settled <= 1.01 ? .zero : ViewerPan.clamped(
                    CGSize(width: pan.width * ratio, height: pan.height * ratio),
                    scale: settled, fitted: fitted, in: size
                )
                zoom = settled
            }
        }
        if announce {
            AccessibilityNotification.Announcement(ViewerZoom.valueDescription(settled)).post()
        }
    }

    /// The zoom that shows the image at its own size.
    private func actualSizeZoom(fitted: CGSize) -> CGFloat {
        ViewerZoom.actualSize(natural: item.pixelSize, fitted: fitted)
    }

    /// Esc to close and ⌘+, ⌘− and ⌘0 to zoom, for a keyboard. They're on
    /// buttons nobody sees (and VoiceOver skips): the visible ones come and
    /// go with a tap, and there are none for zooming. The viewer takes the
    /// keys as it opens (`ViewerKeyResponder`): otherwise they'd stay with
    /// the message box behind it, and so would these shortcuts.
    private func keyboardCommands(fitted: CGSize, in size: CGSize) -> some View {
        ZStack {
            ViewerKeyResponder()
                .frame(width: 0, height: 0)
                .accessibilityHidden(true)
            Button("Close", action: onClose)
                .keyboardShortcut(.cancelAction)
                .shortcutOnly()
            Button("Zoom In") { setZoom(ViewerZoom.zoomedIn(from: zoom), fitted: fitted, in: size) }
                .keyboardShortcut("=", modifiers: .command)
                .shortcutOnly()
            Button("Zoom In") { setZoom(ViewerZoom.zoomedIn(from: zoom), fitted: fitted, in: size) }
                .keyboardShortcut("+", modifiers: .command)
                .shortcutOnly()
            Button("Zoom Out") { setZoom(ViewerZoom.zoomedOut(from: zoom), fitted: fitted, in: size) }
                .keyboardShortcut("-", modifiers: .command)
                .shortcutOnly()
            Button("Actual Size") { setZoom(actualSizeZoom(fitted: fitted), fitted: fitted, in: size) }
                .keyboardShortcut("0", modifiers: .command)
                .shortcutOnly()
        }
        .allowsHitTesting(false)
    }

    private func start() {
        switch item.media {
        case .image(let image):
            still = UIImage(data: image.data)
            if image.isAnimated {
                player.load(image.data, frameCount: image.frameCount, maxPixelSize: framePixelBudget(for: image))
                if item.playsWhenOpened(reduceMotion: reduceMotion) { player.play() }
            }
        case .loopingVideo(_, let poster):
            still = poster.map { UIImage(cgImage: $0) }
            videoPlaying = item.playsWhenOpened(reduceMotion: reduceMotion)
        }
    }

    // MARK: Image

    @ViewBuilder
    private var imageView: some View {
        ZStack {
            if let still {
                Image(uiImage: still).resizable().interpolation(.high)
            } else {
                theme[ThemeKey.embedPlaceholderBackground]
            }
            switch item.media {
            case .loopingVideo(let video, _):
                LoopingVideoView(fileURL: video.fileURL, isPlaying: videoPlaying)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            case .image:
                if player.hasFrame {
                    AnimatedFrameView(player: player, cornerRadius: 0)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
        }
    }

    /// Animation frames at their own size, but no bigger than the screen.
    private func framePixelBudget(for image: LoadedImage) -> Int {
        let own = Int(max(image.pixelSize.width, image.pixelSize.height).rounded(.up))
        let screen = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.screen }.first
        guard let screen else { return own }
        let screenPixels = Int((max(screen.bounds.width, screen.bounds.height) * screen.scale).rounded(.up))
        return max(1, min(own, screenPixels))
    }

    /// The image's own size in points, scaled down to fit `available`.
    private func fittedSize(in available: CGSize) -> CGSize {
        let natural = item.pixelSize
        guard natural.width > 0, natural.height > 0, available.width > 0, available.height > 0 else { return .zero }
        let scale = min(1, available.width / natural.width, available.height / natural.height)
        return CGSize(width: (natural.width * scale).rounded(), height: (natural.height * scale).rounded())
    }

    // MARK: Gestures

    /// Double tap zooms in on where it was, or back out; a single tap
    /// shows or hides the buttons.
    private func taps(fitted: CGSize, in size: CGSize) -> some Gesture {
        SpatialTapGesture(count: 2)
            .onEnded { value in
                withAnimation(reduceMotion ? nil : .smooth(duration: 0.25)) {
                    if isZoomed {
                        zoom = 1
                        pan = .zero
                    } else {
                        // Keeps the tapped spot under the finger.
                        let fromCenter = CGSize(
                            width: value.location.x - size.width / 2 - pan.width,
                            height: value.location.y - size.height / 2 - pan.height
                        )
                        zoom = Self.doubleTapZoom
                        pan = ViewerPan.clamped(
                            CGSize(width: -fromCenter.width * (zoom - 1), height: -fromCenter.height * (zoom - 1)),
                            scale: zoom, fitted: fitted, in: size
                        )
                    }
                }
            }
            .exclusively(before: TapGesture().onEnded {
                withAnimation(.easeOut(duration: 0.15)) { showsChrome.toggle() }
            })
    }

    private func magnify(fitted: CGSize, in size: CGSize) -> some Gesture {
        MagnifyGesture()
            .onChanged { value in
                pinch = value.magnification
            }
            .onEnded { value in
                let settled = min(max(zoom * value.magnification, 1), Self.maxZoom)
                withAnimation(reduceMotion ? nil : .smooth(duration: 0.2)) {
                    zoom = settled
                    pinch = 1
                    pan = settled <= 1.01 ? .zero : ViewerPan.clamped(pan, scale: settled, fitted: fitted, in: size)
                }
            }
    }

    /// Zoomed in, a drag moves the image; at full size, a drag up or down
    /// takes it away, and far or fast enough, closes the viewer.
    private func drag(fitted: CGSize, in size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 6)
            .onChanged { value in
                if isZoomed {
                    panDrag = value.translation
                } else {
                    closeDrag = value.translation.height
                }
            }
            .onEnded { value in
                if isZoomed || panDrag != .zero {
                    let moved = CGSize(width: pan.width + value.translation.width, height: pan.height + value.translation.height)
                    withAnimation(reduceMotion ? nil : .smooth(duration: 0.2)) {
                        pan = ViewerPan.clamped(moved, scale: zoom, fitted: fitted, in: size)
                        panDrag = .zero
                    }
                } else if ViewerPan.closes(translation: value.translation.height, predicted: value.predictedEndTranslation.height) {
                    let away = (value.predictedEndTranslation.height >= 0 ? 1 : -1) * size.height
                    withAnimation(reduceMotion ? nil : .easeIn(duration: 0.18)) { closeDrag = away }
                    onClose()
                } else {
                    withAnimation(reduceMotion ? nil : .smooth(duration: 0.2)) { closeDrag = 0 }
                }
            }
    }

    // MARK: Buttons

    private var chrome: some View {
        VStack(spacing: 0) {
            HStack {
                Button("Close", systemImage: "xmark", action: onClose)
                    .labelStyle(.iconOnly)
                    .font(.ui(size: 17, weight: .semibold))
                    .frame(width: 44, height: 44)
                    .buttonStyle(.glass)
                    .buttonBorderShape(.circle)
                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            Spacer()
            VStack(alignment: .leading, spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(EmbedActions.displayName(item.linkURL))
                        .font(.ui(size: 15, weight: .semibold))
                        .foregroundStyle(theme[ThemeKey.windowForeground])
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Text(detailText)
                        .font(.ui(size: 12).monospacedDigit())
                        .foregroundStyle(theme[ThemeKey.chatSecondaryForeground])
                        .lineLimit(1)
                }
                HStack(spacing: 12) {
                    if item.isAnimated {
                        chromeButton(isPlaying ? "Pause" : "Play", systemImage: isPlaying ? "pause.fill" : "play.fill") {
                            togglePlayback()
                        }
                    }
                    Spacer(minLength: 0)
                    chromeButton(copied ? "Copied" : copyTitle, systemImage: copied ? "checkmark" : "doc.on.doc") {
                        switch item.media {
                        case .image(let image): EmbedActions.copyImage(data: image.data, utType: image.utType)
                        case .loopingVideo: EmbedActions.copy(item.linkURL)
                        }
                        copied = true
                    }
                    chromeButton("Open in Browser", systemImage: "safari") {
                        EmbedActions.open(item.linkURL)
                        onClose()
                    }
                    chromeButton("Share", systemImage: "square.and.arrow.up") {
                        ImageViewer.share(item)
                    }
                }
            }
            .padding(16)
            .background(
                theme[ThemeKey.windowBackground].opacity(reduceTransparency ? 1 : 0.88),
                in: RoundedRectangle(cornerRadius: 22, style: .continuous)
            )
            .padding(.horizontal, 12)
            .padding(.bottom, 8)
        }
    }

    private func chromeButton(_ title: String, systemImage: String, action: @escaping () -> Void) -> some View {
        Button(title, systemImage: systemImage, action: action)
            .labelStyle(.iconOnly)
            .font(.ui(size: 17, weight: .medium))
            .frame(width: 44, height: 44)
            .buttonStyle(.glass)
            .buttonBorderShape(.circle)
    }

    private var isPlaying: Bool {
        if case .loopingVideo = item.media { return videoPlaying }
        return player.isPlaying
    }

    private func togglePlayback() {
        if case .loopingVideo = item.media {
            videoPlaying.toggle()
        } else {
            player.toggle()
        }
        item.choosePlayback(isPlaying)
    }

    /// A GIF site's video has nothing worth copying but its link.
    private var copyTitle: String {
        if case .loopingVideo = item.media { return "Copy Link" }
        return "Copy Image"
    }

    private var detailText: String {
        let size = item.pixelSize
        let bytes = ByteCountFormatter.string(fromByteCount: Int64(item.byteCount), countStyle: .file)
        return "\(Int(size.width)) × \(Int(size.height)) · \(bytes) · \(EmbedActions.displayHost(item.linkURL))"
    }
}

/// The viewer's first responder, so a keyboard's keys come to the viewer.
///
/// UIKit leaves the keys where they were when a view controller is
/// presented over another: in the message box, with a keyboard, so the
/// viewer's Esc, ⌘+, ⌘− and ⌘0 went to the message box behind it, and so
/// did what was typed, Tab completing a nick there (#206). Becoming the
/// first responder puts the viewer, and the shortcuts above this view, in
/// the keys' way; `ImageViewer.dismiss` gives them back.
private struct ViewerKeyResponder: UIViewRepresentable {
    func makeUIView(context: Context) -> ViewerKeyResponderView {
        ViewerKeyResponderView()
    }

    func updateUIView(_ view: ViewerKeyResponderView, context: Context) {}
}

final class ViewerKeyResponderView: UIView {
    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        isAccessibilityElement = false
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    override var canBecomeFirstResponder: Bool { true }

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? { nil }

    /// Tab and ⇧Tab, kept here. UIKit presents the viewer over the window
    /// (`.overFullScreen`), not in place of what's behind it, and on iPad
    /// the system's Tab focus didn't stay in it: Tab moved the keys behind
    /// it, to whatever there could take them, such as the nick suggestion
    /// over the message box (iPadOS 26) or a message's selectable text
    /// (iPadOS 27). The viewer's Esc and zoom keys stopped working, and
    /// from the suggestion another Tab or two reached the message box,
    /// completed the nick, and put what was typed next in behind the
    /// viewer. The viewer has nothing for Tab to move to: its buttons are
    /// for touch, VoiceOver, Switch Control and Full Keyboard Access, which
    /// keep to it (`isModal`). Sheets keep Tab in themselves already.
    override var keyCommands: [UIKeyCommand]? { Self.tabCommands }

    private static let tabCommands: [UIKeyCommand] = ([[], .shift] as [UIKeyModifierFlags]).map { modifiers in
        let command = UIKeyCommand(input: "\t", modifierFlags: modifiers, action: #selector(keepTab))
        command.wantsPriorityOverSystemBehavior = true
        return command
    }

    @objc private func keepTab() {}

    override func didMoveToWindow() {
        super.didMoveToWindow()
        guard window != nil else { return }
        // On the next turn: never while SwiftUI is updating the window.
        DispatchQueue.main.async { [weak self] in
            guard let self, self.window != nil, !self.isFirstResponder else { return }
            _ = self.becomeFirstResponder()
        }
    }
}

/// Where a zoomed image may go, and when a drag closes the viewer.
nonisolated enum ViewerPan {
    /// `offset`, kept so the zoomed image still covers the screen where
    /// it's bigger than it, and centered where it's smaller.
    static func clamped(_ offset: CGSize, scale: CGFloat, fitted: CGSize, in size: CGSize) -> CGSize {
        let limitX = max(0, (fitted.width * scale - size.width) / 2)
        let limitY = max(0, (fitted.height * scale - size.height) / 2)
        return CGSize(
            width: min(max(offset.width, -limitX), limitX),
            height: min(max(offset.height, -limitY), limitY)
        )
    }

    /// A drag of `translation` points, heading for `predicted`, closes the
    /// viewer: 120 points, or a flick that would carry it 400.
    static func closes(translation: CGFloat, predicted: CGFloat) -> Bool {
        abs(translation) > 120 || abs(predicted) > 400
    }
}
#endif

/// The touch viewer's zoom without gestures: the steps VoiceOver's swipes,
/// its Zoom In and Zoom Out actions and the keyboard go through, "Actual
/// Size", and how VoiceOver says the zoom. Outside the iOS-only code so the
/// Mac's tests cover it too.
nonisolated enum ViewerZoom {
    /// As far as pinching goes.
    static let maxZoom: CGFloat = 4
    static let steps: [CGFloat] = [1, 1.5, 2, 3, 4]

    /// The next step in from `zoom` (a pinch may have left it between steps).
    static func zoomedIn(from zoom: CGFloat) -> CGFloat {
        steps.first { $0 > zoom + 0.01 } ?? maxZoom
    }

    /// The next step out from `zoom`, down to fitting the screen.
    static func zoomedOut(from zoom: CGFloat) -> CGFloat {
        steps.last { $0 < zoom - 0.01 } ?? 1
    }

    /// The zoom at which an image of `natural` pixels, fitted to the screen
    /// at `fitted` points, shows a point per pixel, as the viewer measures
    /// it: 1 when it already fits, at most `maxZoom`.
    static func actualSize(natural: CGSize, fitted: CGSize) -> CGFloat {
        guard fitted.width > 0, natural.width > 0 else { return 1 }
        return min(max(natural.width / fitted.width, 1), maxZoom)
    }

    /// "Fit to screen", or "Zoom 250%" (of the fitted size).
    static func valueDescription(_ zoom: CGFloat) -> String {
        zoom <= 1.01 ? "Fit to screen" : "Zoom \(Int((zoom * 100).rounded()))%"
    }
}
