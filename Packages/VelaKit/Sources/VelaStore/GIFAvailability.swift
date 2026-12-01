// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

/// Whether the message box's picker offers GIF search. It's in every build,
/// on by default (`gifs.enabled`): releases carry Vela's KLIPY key, which
/// scripts/release.sh reads from 1Password (scripts/verify-release.sh checks
/// it's there), and development builds (Vela Dev) read it from the
/// git-ignored Config/Secrets.xcconfig, or go without and say so.
///
/// GIFs cost nothing until they're used: nothing about GIF search is made,
/// and no GIF service is contacted, until the picker's GIFs tab is shown.
/// Turned off, there's no GIFs tab at all.
public enum GIFAvailability {
    /// Whether the picker offers GIF search now (`gifs.enabled`). The
    /// picker's GIFs tab, its smiley's tooltip and VoiceOver label, and the
    /// Edit menu item all follow this, so with GIFs turned off they never
    /// mention GIFs.
    @MainActor
    public static func isOn(in settings: SettingsStore) -> Bool {
        settings[.gifsEnabled]
    }
}
