// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

#if os(macOS)
import AppKit
import CoreImage
#else
import UIKit
#endif
import SwiftUI
import VelaCore
import VelaIntelligence
import VelaStore
import VelaTheme

/// Demo-mode screenshots without screen-recording permission or a visible window:
///
///     Vela --demo --snapshot /tmp/shot.png [--size 1280x800] [--snapshot-delay 3] [--theme Lighter] [--preset tabbed]
///     Vela --demo --snapshot /tmp/pane.png --settings-pane intelligence [--settings-scroll 400] [--size 820x640]
///     Vela --demo --snapshot /tmp/shot.png --theme Palenight --accent Cyan
///     Vela --demo --snapshot /tmp/shot.png --themes-dir /path/in/container --theme "My Theme"
///     Vela --demo --snapshot /tmp/editor.png --theme-editor "Palenight"
///     Vela --demo --snapshot /tmp/about.png --about [--size 440x560]
///     Vela --demo --snapshot /tmp/new.png --whats-new [--whats-new-frame poster] [--size 480x420]
///     Vela --demo --snapshot /tmp/welcome.png --no-networks --theme Lighter
///     Vela --demo --snapshot /tmp/welcome.png --no-networks --topic programming
///     Vela --demo --snapshot /tmp/quick.png --quick-connect "##programming" [--quick-connect-phase nick-in-use]
///     Vela --demo --snapshot /tmp/recap.png --recap [--recap-place network] [--recap-span 240]
///         [--recap-output log] [--recap-person wren] [--recap-detail] [--size 780x1000]
///
/// The main UI (or, with `--settings-pane <id>`, the Settings window on that
/// pane; ids are `SettingsPane` raw values; with `--theme-editor <theme>`,
/// the Theme Editor started from that theme; with `--about`, the About
/// window; with `--recap`, a Recap window with canned results, for the
/// selected buffer, or its network or every network with `--recap-place
/// network|everywhere`, over `--recap-span <minutes>|today|unread`, as a
/// summary or a log, about `--recap-person <nick>`, with `--recap-detail`
/// opening More detail on its first topic) is hosted in a transparent
/// offscreen window (independent of SwiftUI's scene restoration), rendered
/// to a PNG after the delay, and the app quits. `--settings-scroll <points>`
/// scrolls the pane down before the capture, `--settings-section <id>`
/// scrolls it to a section (`bySize` opens By Window Size), and
/// `--accent <name>` picks
/// one of the theme's accent swatches, as Settings → Appearance would.
/// `--no-networks` starts the demo without networks, so the main window
/// shows the welcome screen of a first launch (`--topic <id>` starts it on
/// a topic, with its channels), and `--no-selection` keeps the networks
/// but opens no conversation ("Pick a conversation"). `--quick-connect
/// <channel>` draws Quick Connect for one of the demo's channels on its
/// own, at the step `--quick-connect-phase` names (see `DemoArguments`).
/// `--icloud` makes iCloud sync available, with a temporary folder in place
/// of iCloud Drive: the welcome screen's Sync with iCloud, and Settings →
/// iCloud Sync working (`--set sync.enabled=true` turns it on).
/// `--activity` shows the Activity list open, drawn in the window under the
/// bell as its popover looks (`ActivitySnapshot`).
/// Demo mode uses a temporary Themes folder (see `DemoArguments`), which
/// `--themes-dir` fills with copies of a folder's themes. Used by
/// `scripts/demo-screenshot.sh`, CI and docs.
@MainActor
enum SnapshotSupport {
    static let arguments = ProcessInfo.processInfo.arguments

    static var outputPath: String? { value(after: "--snapshot") }

    static var isActive: Bool { outputPath != nil && arguments.contains("--demo") }

    /// `--settings-pane <id>`: render this Settings pane instead of the main window.
    private static var settingsPaneID: String? { value(after: "--settings-pane") }

    #if os(macOS)
    private static var window: NSWindow?

    static func scheduleOffscreenCapture(app: AppModel, themeStore: ThemeStore, uiState: UIState, services: SceneServices) {
        NotificationCenter.default.addObserver(
            forName: NSApplication.didFinishLaunchingNotification,
            object: nil,
            queue: .main
        ) { _ in
            MainActor.assumeIsolated {
                run(app: app, themeStore: themeStore, uiState: uiState, services: services)
            }
        }
    }

    private static func run(app: AppModel, themeStore: ThemeStore, uiState: UIState, services: SceneServices) {
        guard let path = outputPath else { return }
        // The main window starts these itself; a Settings pane on its own
        // (and --accent, which needs the theme list) can't wait for it.
        themeStore.start()
        app.start()
        if let accent = value(after: "--accent") {
            selectAccent(named: accent, app: app, themeStore: themeStore)
        }
        let content: AnyView
        let defaultSize: CGSize
        var mainWindowMinimum: CGSize?
        if let base = value(after: "--theme-editor") {
            if let info = themeStore.info(for: base) {
                ThemeEditorHandoff.shared.requestedBase = info
            } else {
                FileHandle.standardError.write(Data("snapshot: no theme called \"\(base)\"; the editor starts from the theme in use\n".utf8))
            }
            content = AnyView(
                ThemeEditorView()
                    .velaEnvironment(app: app, themeStore: themeStore, uiState: uiState, services: services, isPrimary: false)
            )
            defaultSize = CGSize(width: 760, height: 680)
        } else if DemoArguments.opensFormatEditor(from: arguments), value(after: "--settings-pane") == nil {
            // The custom layout's format editor, a sheet, drawn on its own.
            uiState.demoFormatEditor = false
            content = AnyView(
                SheetSnapshot(content: MessageFormatEditor())
                    .velaEnvironment(app: app, themeStore: themeStore, uiState: uiState, services: services, isPrimary: false)
            )
            defaultSize = CGSize(width: 620, height: 720)
        } else if arguments.contains("--recap") {
            content = AnyView(
                RecapSnapshotView(scope: recapScope(app: app), expandsDetail: arguments.contains("--recap-detail"))
                    .velaEnvironment(app: app, themeStore: themeStore, uiState: uiState, services: services, isPrimary: false)
            )
            defaultSize = CGSize(width: 780, height: 1000)
        } else if let channel = DemoArguments.quickConnectChannel(from: arguments) {
            // A sheet isn't in the window's view tree: drawn on its own.
            uiState.demoQuickConnect = nil
            content = AnyView(
                SheetSnapshot(content: QuickConnectSheet(
                    channel: channel,
                    phase: DemoArguments.quickConnectPhase(from: arguments, channel: channel),
                    showsLogin: DemoArguments.quickConnectShowsLogin(from: arguments)
                ))
                    .velaEnvironment(app: app, themeStore: themeStore, uiState: uiState, services: services, isPrimary: false)
            )
            defaultSize = CGSize(width: 480, height: 600)
        } else if arguments.contains("--find-channels"), let network = app.discovery.searchableSessions.first {
            content = AnyView(
                FindChannelsSheet(networkID: network.id)
                    .channelBrowserDialogs()
                    .velaEnvironment(app: app, themeStore: themeStore, uiState: uiState, services: services, isPrimary: false)
            )
            defaultSize = CGSize(width: 700, height: 640)
        } else if let network = DemoArguments.channelListNetwork(from: arguments, in: app) {
            content = AnyView(
                NetworkChannelsView(networkID: network, initialSelection: DemoArguments.channelListSelection(from: arguments))
                    .velaEnvironment(app: app, themeStore: themeStore, uiState: uiState, services: services, isPrimary: false)
            )
            defaultSize = CGSize(width: 1000, height: 700)
        } else if arguments.contains("--whats-new") {
            // What's New's window; --whats-new-frame shows stills of its
            // clips (a playing video isn't in a snapshot).
            content = AnyView(
                WhatsNewView()
                    .velaEnvironment(app: app, themeStore: themeStore, uiState: uiState, services: services, isPrimary: false)
            )
            defaultSize = CGSize(width: 560, height: 640)
        } else if arguments.contains("--about") {
            content = AnyView(
                AboutView()
                    .velaEnvironment(app: app, themeStore: themeStore, uiState: uiState, services: services, isPrimary: false)
            )
            defaultSize = CGSize(width: 440, height: 560)
        } else if let id = settingsPaneID {
            guard let pane = SettingsPane(rawValue: id) else {
                let ids = SettingsPane.allCases.map(\.rawValue).joined(separator: ", ")
                FileHandle.standardError.write(Data("snapshot failed: unknown settings pane \"\(id)\" (use one of: \(ids))\n".utf8))
                DemoScratch.removeOwn()
                exit(1)
            }
            // --settings-section <id>: scrolled to that section (and By
            // Window Size, `bySize`, opened), as on iPhone and iPad.
            if let section = DemoArguments.settingsSection(from: arguments) {
                uiState.settingsSectionReveal = SettingsReveal(pane: pane, section: section)
            }
            content = AnyView(
                SettingsRootView(initialPane: pane)
                    .velaEnvironment(app: app, themeStore: themeStore, uiState: uiState, services: services, isPrimary: false)
            )
            defaultSize = CGSize(width: 820, height: 600)
        } else {
            content = AnyView(
                MainWindowView()
                    .velaEnvironment(app: app, themeStore: themeStore, uiState: uiState, services: services, isPrimary: true)
            )
            defaultSize = CGSize(width: 1280, height: 800)
            mainWindowMinimum = CGSize(width: 640, height: 420)
        }
        var size = value(after: "--size").flatMap(parseSize) ?? defaultSize
        // The main window is never smaller than its minimum (640 × 420 of
        // content, MainWindowView): asked for less, a shot would show its
        // content squeezed into a frame it can't fit, cut off at the top
        // and bottom (the message box half gone), which no window shows.
        if mainWindowMinimum != nil, size.width < 640 || size.height < 420 {
            FileHandle.standardError.write(Data("snapshot: \(Int(size.width))x\(Int(size.height)) is under the main window's minimum, 640x420; drawn at that\n".utf8))
            size = CGSize(width: max(640, size.width), height: max(420, size.height))
        }
        let hosting = NSHostingView(rootView: AnyView(content.frame(width: size.width, height: size.height)))
        let window = OffscreenWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isReleasedWhenClosed = false
        window.contentView = hosting
        window.alphaValue = 0
        window.ignoresMouseEvents = true
        // Far from any screen, so the real pointer can't trigger hover states
        // (OffscreenWindow keeps AppKit from moving it back onto a screen).
        window.setFrameOrigin(NSPoint(x: -30_000, y: -30_000))
        window.orderFrontRegardless()
        self.window = window

        let delay = value(after: "--snapshot-delay").flatMap(Double.init) ?? 3
        if let offset = value(after: "--settings-scroll").flatMap(Double.init) {
            DispatchQueue.main.asyncAfter(deadline: .now() + max(0, delay - 1)) {
                scroll(window, down: offset)
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
            #if DEBUG
            // --snow-frames <folder>: the December snow, frame by frame at
            // 30 a second from --snow-time, for a clip (Debug only).
            if let folder = value(after: "--snow-frames") {
                let count = value(after: "--snow-frame-count").flatMap(Int.init) ?? 210
                let start = value(after: "--snow-time").flatMap(Double.init) ?? 0
                Task { @MainActor in
                    for index in 0..<count {
                        SnowFrameClock.shared.time = start + Double(index) / 30
                        try? await Task.sleep(for: .milliseconds(40))
                        capture(window, to: URL(fileURLWithPath: folder).appending(path: String(format: "frame-%04d.png", index)))
                    }
                    DemoScratch.removeOwn()
                    exit(0)
                }
                return
            }
            #endif
            Task { @MainActor in
                await SnapshotBackdrop.shared.prepare(blur: app.settings[.tabsTopicBlur]) { bitmap(of: window) }
                capture(window, to: URL(fileURLWithPath: path))
                DemoScratch.removeOwn()
                exit(0)
            }
        }
    }

    /// Switches the theme in use to its accent swatch called `name` ("Cyan",
    /// or "Default"), writing settings the way the accent picker does.
    private static func selectAccent(named name: String, app: AppModel, themeStore: ThemeStore) {
        let settings = app.settings
        let reference = settings[.appearanceSwitching] == .fixed ? settings[.appearanceTheme] : nil
        guard let info = reference.flatMap(themeStore.info(for:)) ?? themeStore.currentInfo,
              let palette = AccentActions.palette(for: info, themeStore: themeStore)
        else { return }
        let matches = { (swatch: AccentSwatch) in
            swatch.name.caseInsensitiveCompare(name) == .orderedSame
                || (swatch.isDefault && name.caseInsensitiveCompare("Default") == .orderedSame)
        }
        guard let swatch = palette.swatches.first(where: matches) else {
            let names = palette.swatches.map(\.name).joined(separator: ", ")
            FileHandle.standardError.write(Data("snapshot: \(info.name) has no accent called \"\(name)\" (try: \(names))\n".utf8))
            return
        }
        AccentActions.select(swatch, in: palette, settings: settings)
    }

    /// Scrolls a Settings pane's page down by `offset` points, clamped to
    /// its content. The page is the widest scroll view, outermost first:
    /// Settings' sidebar scrolls too, and comes first.
    private static func scroll(_ window: NSWindow, down offset: CGFloat) {
        guard let root = window.contentView else { return }
        root.layoutSubtreeIfNeeded()
        var page: NSScrollView?
        var queue: [NSView] = [root]
        while !queue.isEmpty {
            let view = queue.removeFirst()
            if let scrollView = view as? NSScrollView, scrollView.documentView != nil {
                if scrollView.frame.width > (page?.frame.width ?? 0) { page = scrollView }
                continue
            }
            queue.append(contentsOf: view.subviews)
        }
        guard let scrollView = page, let document = scrollView.documentView else { return }
        let clip = scrollView.contentView
        let maxOffset = max(0, document.frame.height - clip.bounds.height)
        let y = min(max(0, offset), maxOffset)
        clip.scroll(to: NSPoint(x: clip.bounds.origin.x, y: document.isFlipped ? y : maxOffset - y))
        scrollView.reflectScrolledClipView(clip)
    }

    private static func bitmap(of window: NSWindow) -> NSBitmapImageRep? {
        // The theme frame includes the traffic-light buttons.
        guard let view = window.contentView?.superview ?? window.contentView else { return nil }
        view.layoutSubtreeIfNeeded()
        view.displayIfNeeded()
        let bounds = view.bounds
        guard let rep = view.bitmapImageRepForCachingDisplay(in: bounds) else { return nil }
        view.cacheDisplay(in: bounds, to: rep)
        return rep
    }

    private static func capture(_ window: NSWindow, to url: URL) {
        guard let data = bitmap(of: window)?.representation(using: .png, properties: [:]) else { return }
        do {
            try data.write(to: url)
            FileHandle.standardOutput.write(Data("snapshot: \(url.path)\n".utf8))
        } catch {
            FileHandle.standardError.write(Data("snapshot failed: \(error.localizedDescription)\n".utf8))
        }
    }

    /// AppKit moves a titled window onto a screen when it's ordered front,
    /// which would put this invisible window under the real pointer and let
    /// hover states (such as the message toolbar) into the shot. Keep the
    /// frame exactly where it's set instead.
    private final class OffscreenWindow: NSWindow {
        override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
    }
    #endif

    /// The Recap `--recap` shows: the selected buffer (or `--recap-place`),
    /// since the first unread message (or `--recap-span`), as a summary
    /// (or `--recap-output log`). The demo's iPhone and iPad sheet reads
    /// it too, as a log unless `--recap-output summary` (`AppInstances`).
    static func recapScope(app: AppModel, defaultOutput: RecapScope.Output = .summary) -> RecapScope {
        let buffer = app.selectedBuffer
        var place: RecapScope.Place = buffer.map { $0.kind == .server ? .network($0.id.networkID) : .buffer($0.id) } ?? .everywhere
        switch value(after: "--recap-place") {
        case "network": if let id = buffer?.id.networkID ?? app.sessions.first?.id { place = .network(id) }
        case "everywhere": place = .everywhere
        default: break
        }
        var span = RecapScope.Span.sinceUnread
        switch value(after: "--recap-span") {
        case "today": span = .today
        case "unread", nil: break
        case let minutes?: if let count = Int(minutes) { span = .last(minutes: count) }
        }
        let output: RecapScope.Output = switch value(after: "--recap-output") {
        case "log": .log
        case "summary": .summary
        default: defaultOutput
        }
        return RecapScope(place: place, person: value(after: "--recap-person"), span: span, output: output)
    }

    private static func value(after flag: String) -> String? {
        guard let index = arguments.firstIndex(of: flag), arguments.indices.contains(index + 1) else { return nil }
        return arguments[index + 1]
    }

    private static func parseSize(_ text: String) -> CGSize? {
        let parts = text.lowercased().split(separator: "x").compactMap { Double($0) }
        guard parts.count == 2 else { return nil }
        return CGSize(width: parts[0], height: parts[1])
    }
}

#if os(macOS)
/// What's behind the floating topic in a snapshot, blurred. A material blurs
/// only in a window on screen: drawn offscreen, the messages behind it stay
/// sharp. So a snapshot is drawn twice: without the strip, for this picture,
/// then with the strip over it (`TopicBar`).
@MainActor @Observable
final class SnapshotBackdrop {
    static let shared = SnapshotBackdrop()

    private(set) var hidesStrip = false
    /// The whole window, blurred.
    private(set) var image: NSImage?
    /// The strips on screen: with none, a snapshot is drawn once.
    @ObservationIgnored var strips = 0

    func prepare(blur: Double, _ draw: () -> NSBitmapImageRep?) async {
        guard strips > 0 else { return }
        hidesStrip = true
        try? await Task.sleep(for: .milliseconds(300))
        if let rep = draw(), let window = rep.cgImage {
            // Measured against the strip in a window: a material's opacity
            // softens its blur, and what's behind never shows sharp.
            let sigma = 30 * blur * CGFloat(window.width) / rep.size.width
            let input = CIImage(cgImage: window)
            let blurred = input.clampedToExtent().applyingGaussianBlur(sigma: sigma).cropped(to: input.extent)
            if let output = CIContext().createCGImage(blurred, from: input.extent) {
                image = NSImage(cgImage: output, size: rep.size)
            }
        }
        hidesStrip = false
        try? await Task.sleep(for: .milliseconds(300))
    }
}
#endif

/// A sheet drawn on its own for a snapshot: its own height, at the top,
/// below the window's buttons, on the sheet's color.
private struct SheetSnapshot<Content: View>: View {
    @Environment(\.theme) private var theme
    let content: Content

    var body: some View {
        content
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, 28)
            .frame(maxHeight: .infinity, alignment: .top)
            .background(theme[ThemeKey.popoverBackground])
    }
}
