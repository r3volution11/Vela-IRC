// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI
import VelaUI

/// Vela for iPhone and iPad. Like the Mac app, the target only starts
/// `VelaScenes`: everything else lives in VelaKit. App Store builds update
/// through the App Store, so there's no updater.
@main
struct VelaMobileApp: App {
    /// Which ways round Vela may be: on iPhone, as Settings → Layout →
    /// Rotate says (`RotationLock` in VelaUI).
    @UIApplicationDelegateAdaptor(VelaMobileAppDelegate.self) private var appDelegate

    init() {
        // Siri and Shortcuts can launch Vela to run an action: register
        // its App Intents dependencies now, before anything can ask.
        VelaScenes.prepare(appShortcuts: VelaShortcuts.self)
    }

    var body: some Scene {
        VelaScenes(appShortcuts: VelaShortcuts.self)
    }
}
