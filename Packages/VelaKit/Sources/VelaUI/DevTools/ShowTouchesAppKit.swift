// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

#if DEBUG && os(macOS)

import AppKit

/// `--show-touches` on the Mac (`ShowTouches`): a mark at the pointer
/// while a mouse button is down (`TouchMark`), and the keys at the bottom
/// left of the window they went to. It watches Vela's own events with a local monitor,
/// passing every one on untouched, and draws in a click-through panel over
/// each screen, made the first time it's needed.
///
/// While macOS shows an inline prediction (the gray rest of a word), the
/// keys that match it go to the prediction and never reach Vela as key
/// events, so the caption misses them. For recordings, turn off "Show
/// inline predictive text" in System Settings → Keyboard → Text Input.
@MainActor
final class ShowTouchesAppKit {
    static private(set) var shared: ShowTouchesAppKit?

    static func install() {
        guard shared == nil else { return }
        let overlay = ShowTouchesAppKit()
        overlay.start()
        shared = overlay
    }

    private static let clickDiameter: CGFloat = 34
    /// A click shows at least this long, so a quick one isn't missed.
    private static let shortestClick: TimeInterval = 0.25

    private var monitor: Any?
    private var panels: [CGDirectDisplayID: ShowTouchesPanel] = [:]
    private lazy var keys = KeyCaptionTimer { [weak self] text in self?.showCaption(text) }
    /// Where the caption goes: the window the keys went to, or the one
    /// that window is attached to (a sheet's, a popover's).
    private weak var captionWindow: NSWindow?
    private var captionDisplay: CGDirectDisplayID?

    /// The button held down now: its mark, and the screen it's drawn on.
    private var click: (id: Int, display: CGDirectDisplayID, began: Date)?
    private var clickCount = 0
    private var pointerTimer: Timer?

    private func start() {
        let mask: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .otherMouseDown, .keyDown, .flagsChanged]
        monitor = NSEvent.addLocalMonitorForEvents(matching: mask) { event in
            MainActor.assumeIsolated { ShowTouchesAppKit.shared?.handle(event) }
            return event
        }
        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { _ in
            MainActor.assumeIsolated { ShowTouchesAppKit.shared?.screensChanged() }
        }
    }

    private func handle(_ event: NSEvent) {
        switch event.type {
        case .leftMouseDown, .rightMouseDown, .otherMouseDown:
            mouseDown()
        case .keyDown:
            guard !event.isARepeat, let key = Self.captionKey(for: event) else { return }
            if let window = Self.anchorWindow(for: event.window) { captionWindow = window }
            keys.press(key.key, modifiers: key.modifiers)
        case .flagsChanged:
            if let window = Self.anchorWindow(for: event.window) { captionWindow = window }
            keys.modifiersChanged(to: Self.modifiers(event.modifierFlags))
        default:
            break
        }
    }

    // MARK: Clicks

    private func mouseDown() {
        if let click { panels[click.display]?.canvas.endMark(click.id) }
        let location = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { NSMouseInRect(location, $0.frame, false) }) ?? NSScreen.main,
              let panel = panel(for: screen)
        else { return }
        clickCount += 1
        click = (clickCount, panel.display, Date())
        panel.canvas.beginMark(clickCount, at: panel.point(fromScreen: location), diameter: Self.clickDiameter)
        // On screen now, before the click's own work: the monitor runs
        // before AppKit sends the click on, and the mark would otherwise go
        // to the screen with whatever the click changes, at the end of the
        // run loop's turn. So it shows when the button went down, and grows
        // in while a click that takes a while (a Settings change that
        // redraws its pane) is worked on, as a person sees it happen.
        CATransaction.flush()
        // Follows the pointer until the button comes up, as AppKit's own
        // tracking loops (a split view's divider, a slider) keep the drag
        // and the mouse-up from the monitor. A timer in the common modes
        // fires in those loops too.
        if pointerTimer == nil {
            let timer = Timer(timeInterval: 1.0 / 60, repeats: true) { _ in
                MainActor.assumeIsolated { ShowTouchesAppKit.shared?.followPointer() }
            }
            RunLoop.main.add(timer, forMode: .common)
            pointerTimer = timer
        }
    }

    private func followPointer() {
        guard let click, let panel = panels[click.display] else {
            stopFollowing()
            return
        }
        panel.canvas.moveMark(click.id, to: panel.point(fromScreen: NSEvent.mouseLocation))
        if NSEvent.pressedMouseButtons == 0, Date().timeIntervalSince(click.began) >= Self.shortestClick {
            panel.canvas.endMark(click.id)
            self.click = nil
            stopFollowing()
        }
    }

    private func stopFollowing() {
        pointerTimer?.invalidate()
        pointerTimer = nil
    }

    // MARK: Keys

    private func showCaption(_ text: String) {
        let window = captionWindow ?? NSApp.keyWindow ?? NSApp.mainWindow
        guard !text.isEmpty, let window, let screen = window.screen ?? NSScreen.main, let panel = panel(for: screen) else {
            if let captionDisplay { panels[captionDisplay]?.canvas.hideCaption() }
            return
        }
        if let captionDisplay, captionDisplay != panel.display { panels[captionDisplay]?.canvas.hideCaption() }
        captionDisplay = panel.display
        // The window's bottom-left corner, in a little.
        let inset: CGFloat = 14
        let corner = panel.point(fromScreen: CGPoint(x: window.frame.minX + inset, y: window.frame.minY + inset))
        panel.canvas.setCaption(text, corner: corner)
    }

    /// The window a key's caption goes in: the main window rather than a
    /// sheet or popover over it.
    private static func anchorWindow(for window: NSWindow?) -> NSWindow? {
        var window = window
        while let parent = window?.sheetParent ?? window?.parent { window = parent }
        return window
    }

    static func modifiers(_ flags: NSEvent.ModifierFlags) -> KeyCaption.Modifiers {
        var modifiers: KeyCaption.Modifiers = []
        if flags.contains(.control) { modifiers.insert(.control) }
        if flags.contains(.option) { modifiers.insert(.option) }
        if flags.contains(.shift) { modifiers.insert(.shift) }
        if flags.contains(.command) { modifiers.insert(.command) }
        return modifiers
    }

    /// A key-down event as the caption takes it.
    static func captionKey(for event: NSEvent) -> (key: KeyCaption.Key, modifiers: KeyCaption.Modifiers)? {
        KeyCaption.key(
            named: KeyCaption.name(macKeyCode: event.keyCode),
            characters: event.characters,
            baseCharacters: event.characters(byApplyingModifiers: []),
            modifiers: modifiers(event.modifierFlags)
        )
    }

    // MARK: Panels

    private func panel(for screen: NSScreen) -> ShowTouchesPanel? {
        guard let display = screen.displayID else { return nil }
        if let panel = panels[display] { return panel }
        let panel = ShowTouchesPanel(screen: screen, display: display)
        panels[display] = panel
        return panel
    }

    private func screensChanged() {
        for (display, panel) in panels {
            if let screen = NSScreen.screens.first(where: { $0.displayID == display }) {
                panel.cover(screen)
            } else {
                panel.orderOut(nil)
                panels[display] = nil
            }
        }
    }
}

/// A clear panel over a whole screen, above every window, that takes no
/// clicks and never the focus: what `ShowTouchesCanvas` draws in.
private final class ShowTouchesPanel: NSPanel {
    let canvas: ShowTouchesCanvas
    let display: CGDirectDisplayID

    init(screen: NSScreen, display: CGDirectDisplayID) {
        self.display = display
        canvas = ShowTouchesCanvas(scale: screen.backingScaleFactor)
        super.init(contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        ignoresMouseEvents = true
        level = .screenSaver
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        isExcludedFromWindowsMenu = true
        animationBehavior = .none
        let view = NSView(frame: CGRect(origin: .zero, size: screen.frame.size))
        view.wantsLayer = true
        view.setAccessibilityElement(false)
        // Top-left coordinates, as the canvas draws on iPhone and iPad.
        canvas.layer.isGeometryFlipped = true
        canvas.layer.frame = view.bounds
        canvas.layer.autoresizingMask = [.layerWidthSizable, .layerHeightSizable]
        view.layer?.addSublayer(canvas.layer)
        contentView = view
        cover(screen)
        orderFrontRegardless()
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    func cover(_ screen: NSScreen) {
        setFrame(screen.frame, display: false)
        canvas.scale = screen.backingScaleFactor
    }

    /// A point in screen coordinates (from the bottom left of the main
    /// screen) in the canvas's (from this screen's top left).
    func point(fromScreen point: CGPoint) -> CGPoint {
        CGPoint(x: point.x - frame.minX, y: frame.maxY - point.y)
    }
}

private extension NSScreen {
    var displayID: CGDirectDisplayID? {
        (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
    }
}

#endif
