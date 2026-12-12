// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Observation
import VelaFoundation

/// The Community Terms that App Store builds (iPhone, iPad and the Mac App
/// Store edition, ``AppEdition/appStore``) show at first launch, once per
/// device, before Vela can be used. The direct download never shows them.
///
/// The text lives here and only here (the screen is `CommunityTermsView`
/// in VelaUI); website/terms.md has the same paragraphs, and a test keeps
/// the two the same.
nonisolated public enum CommunityTerms {
    /// The version of the terms. Raise it when they change enough that
    /// everyone should agree again: a device that agreed to an older
    /// version sees them once more.
    public static let version = 1

    public static let title = "Community Terms"

    /// The terms, a paragraph each, as approved for 2.0 on 2026-12-12.
    /// velairc.app/terms has the same words.
    public static let paragraphs = [
        "Vela connects you to IRC networks that other people run. By using Vela, you agree not to post or share harassment, threats or hate; sexual content involving minors or anything else illegal; or spam.",
        "There's no tolerance for objectionable content or abusive people. You can report any message or person to the people who run that network or channel, ignore anyone, and hide messages with words you choose. Vela doesn't run IRC networks: each network's staff enforce its rules and can remove people from it.",
    ]

    public static let agreeTitle = "Agree"
    public static let readTitle = "Read the Community Terms"
    /// The terms on the website, with what Vela is.
    public static let url = URL(string: "https://velairc.app/terms")!

    /// The user defaults key for the version agreed to on this device.
    /// User defaults stay on the device: iCloud sync shares settings.json,
    /// never these.
    public static let agreedVersionKey = "Vela.communityTermsAgreedVersion"

    /// Shows the terms in this run whatever the edition, for screenshots
    /// and UI tests: `--demo --community-terms`. Demo runs skip them
    /// otherwise.
    public static let showArgument = "--community-terms"

    /// Whether to show the terms before anything else at launch.
    ///
    /// - Parameters:
    ///   - edition: Only App Store builds ask.
    ///   - agreedVersion: The version agreed to on this device, 0 for none.
    ///   - isForced: ``showArgument`` was given.
    ///   - isAutomated: A demo, screenshot, benchmark or test run, which
    ///     never asks unless forced.
    public static func isRequired(edition: AppEdition, agreedVersion: Int, isForced: Bool, isAutomated: Bool) -> Bool {
        if isForced { return true }
        guard edition == .appStore, !isAutomated else { return false }
        return agreedVersion < version
    }
}

/// Whether the Community Terms are showing, and Agree. One per app: the
/// main window (and on the Mac, Settings and Vela's other windows) shows
/// the terms in place of its content while ``isShowing``, and Vela starts
/// (restores its networks and connects) only once they're agreed to
/// (``waitUntilAgreed()``).
///
/// Costs one user defaults read at launch, and nothing after.
@MainActor
@Observable
public final class CommunityTermsGate {
    /// Whether the terms are showing: they're required, and not agreed yet.
    public private(set) var isShowing: Bool

    @ObservationIgnored private let defaults: UserDefaults
    /// Whether Agree is remembered. Demo and test runs share the real
    /// app's user defaults, so they never write the record.
    @ObservationIgnored private let savesAgreement: Bool
    @ObservationIgnored private var waiters: [UUID: CheckedContinuation<Bool, Never>] = [:]

    public init(isShowing: Bool, savesAgreement: Bool, defaults: UserDefaults = .standard) {
        self.isShowing = isShowing
        self.savesAgreement = savesAgreement
        self.defaults = defaults
    }

    /// The gate for this run: required for `edition` unless this device
    /// agreed (``CommunityTerms/isRequired(edition:agreedVersion:isForced:isAutomated:)``).
    public static func launch(
        edition: AppEdition = .current,
        arguments: [String] = ProcessInfo.processInfo.arguments,
        isAutomated: Bool,
        defaults: UserDefaults = .standard
    ) -> CommunityTermsGate {
        let required = CommunityTerms.isRequired(
            edition: edition,
            agreedVersion: defaults.integer(forKey: CommunityTerms.agreedVersionKey),
            isForced: arguments.contains(CommunityTerms.showArgument),
            isAutomated: isAutomated
        )
        return CommunityTermsGate(isShowing: required, savesAgreement: !isAutomated, defaults: defaults)
    }

    /// Agree: remembers it on this device (except in demo and test runs),
    /// hides the terms and lets Vela start.
    public func agree() {
        guard isShowing else { return }
        if savesAgreement {
            defaults.set(CommunityTerms.version, forKey: CommunityTerms.agreedVersionKey)
        }
        isShowing = false
        let waiting = waiters.values
        waiters.removeAll()
        for waiter in waiting { waiter.resume(returning: true) }
    }

    /// Returns true at once when the terms aren't showing, else once
    /// they're agreed to; false if the task is cancelled first (the Mac's
    /// main window closed while they showed).
    public func waitUntilAgreed() async -> Bool {
        guard isShowing else { return true }
        guard !Task.isCancelled else { return false }
        let id = UUID()
        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                if isShowing {
                    waiters[id] = continuation
                } else {
                    continuation.resume(returning: true)
                }
            }
        } onCancel: {
            Task { @MainActor [weak self] in
                self?.waiters.removeValue(forKey: id)?.resume(returning: false)
            }
        }
    }
}
