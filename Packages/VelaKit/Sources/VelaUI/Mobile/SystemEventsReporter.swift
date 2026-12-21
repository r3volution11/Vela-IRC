// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

#if os(iOS)
import SwiftUI
import UIKit
import VelaCore
import VelaTheme

extension View {
    /// Tells VelaCore and VelaTheme what the Mac reads from AppKit: the
    /// scene's phase (`AppLifecycle`) and the system's light or dark
    /// setting (`SystemAppearance`).
    func reportsSystemEvents() -> some View {
        modifier(SystemEventsReporter())
    }

    /// Draws the window, and the sheets, menus and keyboard in it, light or
    /// dark, as the theme is. Unlike `preferredColorScheme(_:)`, which
    /// SwiftUI applies to the whole scene, this leaves the scene with the
    /// system's setting, which `reportsSystemEvents()` reads, and whose
    /// changes it hears.
    func windowInterfaceStyle(_ style: UIUserInterfaceStyle) -> some View {
        background(WindowInterfaceStyle(style: style).allowsHitTesting(false).accessibilityHidden(true))
    }
}

private struct SystemEventsReporter: ViewModifier {
    @Environment(\.scenePhase) private var scenePhase
    @State private var grace = BackgroundGrace()

    func body(content: Content) -> some View {
        content
            .onChange(of: scenePhase, initial: true) { _, phase in
                switch phase {
                case .active:
                    grace.enterForeground()
                    AppLifecycle.report(.becameActive)
                case .inactive:
                    // On screen again, if it was in the background, though
                    // not yet active (an alert over it, say): the open
                    // connections check themselves now.
                    grace.enterForeground()
                    AppLifecycle.report(.resignedActive)
                case .background:
                    grace.enterBackground()
                @unknown default:
                    break
                }
            }
            .background(SceneAppearanceProbe().allowsHitTesting(false).accessibilityHidden(true))
    }
}

/// Keeps Vela running for a short while in the background, so a moment in
/// another app goes on live, then reports `.suspending` while iOS still
/// gives Vela time to act on it (`AppModel.systemWillSuspend()`): it leaves
/// its connections open for iOS to suspend, or, with
/// `connection.keepOpenInBackground` off, quits every network politely.
/// Back in the foreground, on screen (`.inactive`) or active, `.resuming`
/// checks the open connections, or reconnects, but only if it got that
/// far.
@MainActor
private final class BackgroundGrace {
    /// How long Vela runs in the background: within the time iOS grants a
    /// background task (about 30 seconds).
    static let duration: Duration = .seconds(25)
    /// Time for the QUITs to go out, or the keepalives to stop and the
    /// history to be written, before iOS suspends Vela.
    static let quitTime: Duration = .seconds(1)

    private var task: Task<Void, Never>?
    private var backgroundTask: UIBackgroundTaskIdentifier = .invalid
    private var suspended = false

    func enterBackground() {
        guard task == nil, !suspended else { return }
        backgroundTask = UIApplication.shared.beginBackgroundTask(withName: "Stay connected briefly") { [weak self] in
            // iOS is out of patience: leave now.
            MainActor.assumeIsolated { self?.suspend() }
        }
        task = Task { [weak self] in
            try? await Task.sleep(for: Self.duration)
            guard !Task.isCancelled else { return }
            self?.suspend()
        }
    }

    /// Back on screen; nothing to do if Vela never left (or is leaving:
    /// `.inactive` comes on the way to the background too).
    func enterForeground() {
        task?.cancel()
        task = nil
        if suspended {
            suspended = false
            AppLifecycle.report(.resuming)
        }
        endBackgroundTask()
    }

    private func suspend() {
        task?.cancel()
        task = nil
        guard !suspended else { return }
        suspended = true
        AppLifecycle.report(.suspending)
        Task { [weak self] in
            try? await Task.sleep(for: Self.quitTime)
            self?.endBackgroundTask()
        }
    }

    private func endBackgroundTask() {
        guard backgroundTask != .invalid else { return }
        UIApplication.shared.endBackgroundTask(backgroundTask)
        backgroundTask = .invalid
    }
}

/// Reads light or dark from the window scene, not from the window or the
/// environment: those have the theme's (`windowInterfaceStyle(_:)`).
private struct SceneAppearanceProbe: UIViewRepresentable {
    func makeUIView(context: Context) -> ProbeView { ProbeView() }
    func updateUIView(_ uiView: ProbeView, context: Context) {}

    final class ProbeView: UIView {
        private var registration: (any UITraitChangeRegistration)?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            guard registration == nil, let scene = window?.windowScene else { return }
            Self.report(scene.traitCollection)
            registration = scene.registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (scene: UIWindowScene, _: UITraitCollection) in
                Self.report(scene.traitCollection)
            }
        }

        private static func report(_ traits: UITraitCollection) {
            SystemAppearance.report(traits.userInterfaceStyle == .dark ? .dark : .light)
        }
    }
}

private struct WindowInterfaceStyle: UIViewRepresentable {
    let style: UIUserInterfaceStyle

    func makeUIView(context: Context) -> StyleView {
        let view = StyleView()
        view.style = style
        return view
    }

    func updateUIView(_ uiView: StyleView, context: Context) {
        uiView.style = style
    }

    final class StyleView: UIView {
        var style: UIUserInterfaceStyle = .unspecified {
            didSet { apply() }
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            apply()
        }

        private func apply() {
            guard let window, window.overrideUserInterfaceStyle != style else { return }
            window.overrideUserInterfaceStyle = style
        }
    }
}
#endif
