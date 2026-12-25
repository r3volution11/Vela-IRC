// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

#if os(iOS)
import OSLog
import SwiftUI
import UIKit
import VelaCore
import VelaStore

/// Vela's delegate on iPhone and iPad (`@UIApplicationDelegateAdaptor` in
/// the app target). It says which ways round Vela may be: on iPhone, what
/// Settings → Layout → Rotate chooses (`navigation.rotation`); on iPad,
/// every way, as an iPad window can't lock its rotation.
public final class VelaMobileAppDelegate: NSObject, UIApplicationDelegate {
    public func application(_ application: UIApplication, supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        RotationLock.supportedOrientations
    }
}

/// Keeps Vela upright or sideways on iPhone, as `navigation.rotation`
/// says. The app delegate answers from it whenever UIKit asks, so Vela
/// launches the chosen way round; a change in Settings (or the palette, or
/// settings.json) tells UIKit to ask again, and turns Vela at once when
/// it's the other way round (`followsRotationLock()`).
@MainActor
enum RotationLock {
    /// The app's settings, from `VelaScenes` as it starts. Until then, Vela
    /// turns with the iPhone, as the Info.plist allows.
    static var settings: SettingsStore?

    nonisolated private static let log = Logger(subsystem: "io.github.r3volution11.Vela", category: "RotationLock")

    /// What the app delegate answers.
    static var supportedOrientations: UIInterfaceOrientationMask {
        mask(for: settings?[.navigationRotation] ?? .withDevice)
    }

    static func mask(for rotation: PhoneRotation) -> UIInterfaceOrientationMask {
        UIInterfaceOrientationMask(rotation.orientations(onPhone: Platform.isPhone))
    }

    /// Tells UIKit the orientations changed, for every view controller in
    /// `scene` (the window's and the sheets over it, such as Settings), and
    /// on iPhone, with a choice that locks, turns Vela to it at once.
    /// UIKit draws the turn itself, as it does when the iPhone turns.
    static func apply(_ rotation: PhoneRotation, in scene: UIWindowScene) {
        for window in scene.windows {
            var controller = window.rootViewController
            while let current = controller {
                current.setNeedsUpdateOfSupportedInterfaceOrientations()
                controller = current.presentedViewController
            }
        }
        guard Platform.isPhone, rotation.locks else { return }
        scene.requestGeometryUpdate(.iOS(interfaceOrientations: mask(for: rotation))) { error in
            log.error("Couldn't turn Vela for navigation.rotation \(rotation.rawValue, privacy: .public): \(error.localizedDescription, privacy: .public)")
        }
    }
}

extension UIInterfaceOrientationMask {
    init(_ orientations: Set<PhoneRotation.Orientation>) {
        self = []
        for orientation in orientations {
            switch orientation {
            case .portrait: insert(.portrait)
            case .portraitUpsideDown: insert(.portraitUpsideDown)
            case .landscapeLeft: insert(.landscapeLeft)
            case .landscapeRight: insert(.landscapeRight)
            }
        }
    }
}

extension View {
    /// Turns Vela as `navigation.rotation` says when it changes (see
    /// ``RotationLock``). Only a small view behind the window reads the
    /// setting, so a change to another setting rebuilds nothing else.
    func followsRotationLock() -> some View {
        background(RotationLockFollower().allowsHitTesting(false).accessibilityHidden(true))
    }
}

private struct RotationLockFollower: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        RotationLockProbe(rotation: app.settings[.navigationRotation])
    }
}

/// Finds the window scene and applies the choice to it, once per change.
private struct RotationLockProbe: UIViewRepresentable {
    let rotation: PhoneRotation

    func makeUIView(context: Context) -> ProbeView { ProbeView() }

    func updateUIView(_ uiView: ProbeView, context: Context) {
        uiView.rotation = rotation
    }

    final class ProbeView: UIView {
        var rotation: PhoneRotation? {
            didSet { apply() }
        }

        /// The choice last applied to the scene, so a redraw doesn't turn
        /// Vela again.
        private var applied: PhoneRotation?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            apply()
        }

        private func apply() {
            guard let rotation, rotation != applied, let scene = window?.windowScene else { return }
            applied = rotation
            RotationLock.apply(rotation, in: scene)
        }
    }
}
#endif
