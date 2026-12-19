// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

#if DEBUG && os(iOS)

import ObjectiveC
import UIKit

/// `--show-touches` on iPhone and iPad (`ShowTouches`): a mark under each
/// finger for as long as it's down (`TouchMark`), and the hardware
/// keyboard's keys at the bottom left.
///
/// Every event the app gets passes through `UIApplication.sendEvent(_:)`,
/// XCUITest's synthesized touches and keys included, so that's where it
/// looks: it swaps in a `sendEvent` that hands the event on first, untouched,
/// and then notes its touches and presses. It draws in a window of its
/// own over each scene's, which hit-tests to nothing, so every touch goes
/// to the windows below, and never becomes key.
@MainActor
final class ShowTouchesUIKit {
    static private(set) var shared: ShowTouchesUIKit?

    static func install() {
        guard shared == nil else { return }
        shared = ShowTouchesUIKit()
        let original = class_getInstanceMethod(UIApplication.self, #selector(UIApplication.sendEvent(_:)))
        let noting = class_getInstanceMethod(UIApplication.self, #selector(UIApplication.showTouchesSendEvent(_:)))
        if let original, let noting { method_exchangeImplementations(original, noting) }
        // The caption stays above the on-screen keyboard.
        NotificationCenter.default.addObserver(forName: UIResponder.keyboardWillChangeFrameNotification, object: nil, queue: .main) { note in
            let frame = (note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? NSValue)?.cgRectValue
            MainActor.assumeIsolated { shared?.keyboardMoved(to: frame) }
        }
        NotificationCenter.default.addObserver(forName: UIResponder.keyboardWillHideNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { shared?.keyboardMoved(to: nil) }
        }
        // Keys let go of while Vela is away are never seen going up.
        NotificationCenter.default.addObserver(forName: UIApplication.willResignActiveNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { shared?.modifierKeys = [:] }
        }
    }

    private static let touchDiameter: CGFloat = 44

    private var windows: [ObjectIdentifier: ShowTouchesWindow] = [:]
    private lazy var keys = KeyCaptionTimer { [weak self] text in self?.showCaption(text) }
    private weak var captionScene: UIWindowScene?
    /// The on-screen keyboard, in the screen's coordinates, while it's up.
    private var keyboardFrame: CGRect?
    /// Each press's phase as last seen: an event can come through twice.
    private var pressPhases: [ObjectIdentifier: UIPress.Phase] = [:]
    /// The modifier keys down, by their HID usage.
    private var modifierKeys: [Int: KeyCaption.Modifiers] = [:]

    fileprivate func note(_ event: UIEvent) {
        // A hardware keyboard's events are UIPressesEvents of a type of
        // their own (not `.presses`), so they're known by their class.
        if let event = event as? UIPressesEvent {
            notePresses(event.allPresses)
        } else if event.type == .touches {
            noteTouches(event.allTouches ?? [])
        }
    }

    // MARK: Touches

    private func noteTouches(_ touches: Set<UITouch>) {
        for touch in touches {
            guard let scene = touch.window?.windowScene, let window = window(for: scene) else { continue }
            let id = ObjectIdentifier(touch)
            switch touch.phase {
            case .began:
                window.canvas.beginMark(id, at: touch.location(in: window), diameter: Self.touchDiameter)
            case .moved:
                window.canvas.moveMark(id, to: touch.location(in: window))
            case .ended, .cancelled:
                window.canvas.endMark(id)
            default:
                break
            }
        }
    }

    // MARK: Keys

    private func notePresses(_ presses: Set<UIPress>) {
        for press in presses {
            guard let key = press.key else { continue }
            let id = ObjectIdentifier(press)
            guard pressPhases[id] != press.phase else { continue }
            pressPhases[id] = press.phase
            let usage = key.keyCode.rawValue
            switch press.phase {
            case .began:
                if let scene = keyScene { captionScene = scene }
                if let modifier = KeyCaption.modifier(hidUsage: usage) {
                    modifierKeys[usage] = modifier
                    keys.modifiersChanged(to: modifiersDown)
                } else if let caption = Self.captionKey(for: key) {
                    // With the modifier keys seen down: UIKit drops the ⌘
                    // from a ⌘. it has turned into Esc.
                    keys.press(caption.key, modifiers: caption.modifiers.union(modifiersDown))
                }
            case .ended, .cancelled:
                pressPhases[id] = nil
                if modifierKeys.removeValue(forKey: usage) != nil {
                    keys.modifiersChanged(to: modifiersDown)
                }
            default:
                break
            }
        }
    }

    private var modifiersDown: KeyCaption.Modifiers {
        modifierKeys.values.reduce(into: []) { $0.formUnion($1) }
    }

    private var keyScene: UIWindowScene? {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive && $0.keyWindow != nil }
    }

    static func captionKey(for key: UIKey) -> (key: KeyCaption.Key, modifiers: KeyCaption.Modifiers)? {
        var modifiers: KeyCaption.Modifiers = []
        if key.modifierFlags.contains(.control) { modifiers.insert(.control) }
        if key.modifierFlags.contains(.alternate) { modifiers.insert(.option) }
        if key.modifierFlags.contains(.shift) { modifiers.insert(.shift) }
        if key.modifierFlags.contains(.command) { modifiers.insert(.command) }
        // UIKit names some keys it has translated, such as the Esc that ⌘.
        // makes ("UIKeyInputEscape"): those are written as the key pressed.
        func typed(_ characters: String) -> String? {
            characters.hasPrefix("UIKeyInput") ? KeyCaption.character(hidUsage: key.keyCode.rawValue) : characters
        }
        return KeyCaption.key(
            named: KeyCaption.name(hidUsage: key.keyCode.rawValue),
            characters: typed(key.characters),
            baseCharacters: typed(key.charactersIgnoringModifiers),
            modifiers: modifiers
        )
    }

    private func keyboardMoved(to frame: CGRect?) {
        keyboardFrame = frame
        let text = keys.caption.text
        if !text.isEmpty { showCaption(text) }
    }

    private func showCaption(_ text: String) {
        guard let scene = captionScene ?? keyScene, let window = window(for: scene) else { return }
        for (id, other) in windows where id != ObjectIdentifier(scene) { other.canvas.hideCaption() }
        guard !text.isEmpty else {
            window.canvas.hideCaption()
            return
        }
        // The bottom-left corner of the app's window, inside its safe area
        // (clear of the home indicator and the rounded corners), and above
        // the on-screen keyboard when it's up.
        let insets = scene.keyWindow?.safeAreaInsets ?? window.safeAreaInsets
        var bottom = window.bounds.maxY - max(insets.bottom, 8) - 8
        if let keyboardFrame {
            let keyboard = window.convert(keyboardFrame, from: scene.screen.coordinateSpace)
            if keyboard.intersects(window.bounds) { bottom = min(bottom, keyboard.minY - 12) }
        }
        window.canvas.setCaption(text, corner: CGPoint(x: max(insets.left, 8) + 12, y: bottom))
    }

    // MARK: Windows

    /// The scene's overlay window, made the first time, and sized to the
    /// scene as it is now (an iPad window can be resized at any time).
    private func window(for scene: UIWindowScene) -> ShowTouchesWindow? {
        let id = ObjectIdentifier(scene)
        let window = windows[id] ?? {
            let window = ShowTouchesWindow(windowScene: scene)
            windows[id] = window
            return window
        }()
        let bounds = scene.coordinateSpace.bounds
        if window.frame != bounds { window.frame = bounds }
        window.canvas.scale = scene.screen.scale
        return window
    }
}

/// A clear window above the scene's others that draws `ShowTouchesCanvas`
/// and takes nothing: it hit-tests to nothing, can't become key, and
/// VoiceOver and XCUITest never see it.
private final class ShowTouchesWindow: UIWindow {
    let canvas: ShowTouchesCanvas

    override init(windowScene: UIWindowScene) {
        canvas = ShowTouchesCanvas(scale: windowScene.screen.scale)
        super.init(windowScene: windowScene)
        windowLevel = .statusBar + 1
        backgroundColor = .clear
        isOpaque = false
        isUserInteractionEnabled = false
        accessibilityElementsHidden = true
        layer.addSublayer(canvas.layer)
        isHidden = false
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var canBecomeKey: Bool { false }

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? { nil }

    override func layoutSubviews() {
        super.layoutSubviews()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        canvas.layer.frame = bounds
        CATransaction.commit()
    }
}

extension UIApplication {
    /// Swapped with `sendEvent(_:)` by `ShowTouchesUIKit.install()`: this
    /// name then runs UIKit's own, which delivers the event as always.
    @objc(vela_showTouchesSendEvent:) dynamic fileprivate func showTouchesSendEvent(_ event: UIEvent) {
        showTouchesSendEvent(event)
        ShowTouchesUIKit.shared?.note(event)
    }
}

#endif
