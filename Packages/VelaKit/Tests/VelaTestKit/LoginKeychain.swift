// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing
import VelaStore

/// Whether tests can save to the real login keychain in this process.
///
/// Not over SSH (in a test VM, say): with no GUI session the login keychain
/// stays locked, unlocking it would need a prompt, and every save fails
/// with "User interaction is not allowed". A test that saves to the real
/// keychain is skipped then, rather than failing: `@Test(.savesToLoginKeychain)`.
public enum LoginKeychain {
    /// Why saving fails here, or `nil` when it works. Checked once per run,
    /// with a throwaway item under a test service of its own (never
    /// Vela's), removed straight away.
    public static let unavailableReason: String? = {
        let keychain = Keychain(service: "io.github.r3volution11.Vela.tests.\(UUID().uuidString)")
        let account = "probe"
        do {
            try keychain.setSecret("probe", account: account)
        } catch {
            print("Skipping the tests that save to the login keychain: \(error)")
            return "\(error)"
        }
        keychain.deleteSecret(account: account)
        return nil
    }()

    public static var isWritable: Bool { unavailableReason == nil }
}

extension Trait where Self == ConditionTrait {
    /// Runs the test only where it can save to the real login keychain
    /// (see ``LoginKeychain``).
    public static var savesToLoginKeychain: Self {
        .enabled(if: LoginKeychain.isWritable, "Saves to the login keychain, which is locked here (over SSH, say)")
    }
}
