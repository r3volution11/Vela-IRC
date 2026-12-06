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
    @State private var wasInBackground = false

    func body(content: Content) -> some View {
        content
            .onChange(of: scenePhase, initial: true) { _, phase in
                switch phase {
                case .active:
                    if wasInBackground {
                        wasInBackground = false
                        AppLifecycle.report(.resuming)
                    }
                    AppLifecycle.report(.becameActive)
                case .inactive:
                    AppLifecycle.report(.resignedActive)
                case .background:
                    wasInBackground = true
                    AppLifecycle.report(.suspending)
                @unknown default:
                    break
                }
            }
            .background(SceneAppearanceProbe().allowsHitTesting(false).accessibilityHidden(true))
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
