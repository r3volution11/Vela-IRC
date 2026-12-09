// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import VelaUI

/// The Mac App Store edition's updater: none. The App Store updates this
/// edition, so it never links Sparkle, and Vela shows nothing of its own
/// updates (no Settings → Updates, Check for Updates…, update status in
/// About or Beta channel).
///
/// It stands in for `Vela/SparkleUpdater.swift`, which this target leaves
/// out, so the shared `Vela/VelaApp.swift` builds unchanged.
enum VelaUpdater {
    static func make() -> any AppUpdater {
        DisabledUpdater(reason: .appStore)
    }
}
