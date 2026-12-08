// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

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
/// Open in Safari and Share, whose sheet saves an image to Photos.
@MainActor
enum ImageViewer {
    private static weak var controller: UIViewController?

    static func present(_ item: ImageViewerItem, theme: ResolvedTheme, reduceMotion: Bool) {
        dismiss(animated: false)
        guard let presenter = topViewController() else { return }
        let root = TouchImageViewerView(item: item, onClose: { dismiss() })
            .environment(\.theme, theme)
            .accessibilityPreferences()
        let host = UIHostingController(rootView: root)
        host.view.backgroundColor = .clear
        host.modalPresentationStyle = .overFullScreen
        host.modalTransitionStyle = .crossDissolve
        // The viewer says whether the status bar shows.
        host.modalPresentationCapturesStatusBarAppearance = true
        host.overrideUserInterfaceStyle = theme.kind == .dark ? .dark : .light
        presenter.present(host, animated: !reduceMotion)
        controller = host
    }

    static func dismiss(animated: Bool = true) {
        guard let controller else { return }
        self.controller = nil
        controller.dismiss(animated: animated && !Platform.reducesMotion)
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

    private static let maxZoom: CGFloat = 4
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
                    .accessibilityLabel(EmbedActions.displayName(item.linkURL))
                    .accessibilityAddTraits(.isImage)
            }
            .frame(width: size.width, height: size.height)
            .contentShape(Rectangle())
            .gesture(taps(fitted: fitted, in: size))
            .simultaneousGesture(magnify(fitted: fitted, in: size))
            .simultaneousGesture(drag(fitted: fitted, in: size))
        }
        .ignoresSafeArea()
        .overlay {
            if showsChrome {
                chrome
                    .transition(.opacity)
            }
        }
        .statusBarHidden(!showsChrome)
        .onAppear(perform: start)
        .onDisappear { player.pause() }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Image viewer")
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape, onClose)
    }

    private var scale: CGFloat { zoom * pinch }

    private var isZoomed: Bool { scale > 1.01 }

    /// Fades as the image is dragged away to close.
    private var backdropOpacity: Double {
        0.97 * (1 - min(abs(closeDrag) / 500, 0.7))
    }

    private func start() {
        switch item.media {
        case .image(let image):
            still = UIImage(data: image.data)
            if image.isAnimated {
                player.load(image.data, frameCount: image.frameCount, maxPixelSize: framePixelBudget(for: image))
                if !reduceMotion { player.play() }
            }
        case .loopingVideo(_, let poster):
            still = poster.map { UIImage(cgImage: $0) }
            videoPlaying = !reduceMotion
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
                    chromeButton("Open in Safari", systemImage: "safari") {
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
                theme[ThemeKey.windowBackground].opacity(0.88),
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
