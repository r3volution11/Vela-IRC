// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation

// Set Up Vela: the setup guide's pages, its two paths, and what each device
// remembers about it. The guide itself is `SetupGuide` in VelaCore; its
// pages are drawn in VelaUI (`SetupGuideView`).

/// A page of the setup guide.
public enum SetupGuideStep: String, CaseIterable, Sendable {
    /// "Welcome to Vela": Make It Yours or Connect, in either order.
    case start
    /// Make It Yours, 1: the theme, and how it switches by day and night.
    case theme
    /// Make It Yours, 2: the window layout and the message style.
    case layout
    /// Make It Yours, 3: the text size and the density.
    case text
    /// Make It Yours, 4: the sidebar and the panels, for this device.
    case sidebar
    /// Connect: find a channel, add a network or bouncer, or sync.
    case connect
    /// The end of a path: the other path, or finish.
    case done

    /// The path the page is part of; nil for the first and last pages.
    public var path: SetupGuidePath? {
        switch self {
        case .theme, .layout, .text, .sidebar: .look
        case .connect: .connect
        case .start, .done: nil
        }
    }
}

/// One of the guide's two ways through, which people take in either order.
public enum SetupGuidePath: String, CaseIterable, Sendable {
    /// Make It Yours: the look and the layout.
    case look
    /// Connect: a channel, a network or a bouncer.
    case connect

    /// Its pages, in order.
    public var steps: [SetupGuideStep] {
        switch self {
        case .look: [.theme, .layout, .text, .sidebar]
        case .connect: [.connect]
        }
    }

    /// The path the guide offers after this one.
    public var other: SetupGuidePath {
        self == .look ? .connect : .look
    }
}

/// How the guide ended on a device.
public enum SetupGuideOutcome: String, Sendable {
    /// Finished: it never starts by itself again.
    case finished
    /// Skip for Now or Not Now: it doesn't start by itself again either,
    /// and Set Up Vela… resumes where it was.
    case skipped
}

/// Whether someone upgrading from Vela 1 is offered the guide.
public enum SetupGuideUpgradeOffer: String, Sendable {
    /// Waiting to be shown.
    case pending
    /// Shown and answered (taken or closed): never shown again.
    case answered

    /// The ``LaunchRecord`` migration id.
    public static let id = "setupGuideOffer"

    /// Decides, once per device, whether this launch is someone's first of
    /// Vela 2 after Vela 1 there (an existing install, last seen at a 1.x
    /// version or before What's New kept one). Records the offer as
    /// pending if so. Returns true when it did.
    @MainActor
    @discardableResult
    public static func run(isExistingInstall: Bool, previousVersion: String?, record: LaunchRecord, version: String) -> Bool {
        guard !record.hasRun(id) else { return false }
        record.markRun(id, version: version)
        guard isExistingInstall, isBeforeVela2(previousVersion) else { return false }
        var progress = record.setupGuide
        progress.upgradeOffer = .pending
        record.setupGuide = progress
        return true
    }

    /// "1.6.1" and "1.6.1 Beta 2" are; "2.0" and "2.0 Beta 1" aren't. No
    /// version (an install from before What's New) is.
    static func isBeforeVela2(_ version: String?) -> Bool {
        guard let version else { return true }
        let major = version.prefix { $0.isNumber }
        guard let number = Int(major) else { return true }
        return number < 2
    }
}

/// What a device remembers about the setup guide: in ``LaunchRecord``
/// (user defaults), never in settings.json, so it never syncs. Each Mac,
/// iPhone and iPad has its own.
public struct SetupGuideProgress: Equatable, Sendable {
    /// How it ended, if it did.
    public var outcome: SetupGuideOutcome?
    /// The page it was on, for Continue Setup; nil until it's first opened
    /// and once it's finished.
    public var step: SetupGuideStep?
    /// The paths taken to the end.
    public var completedPaths: Set<SetupGuidePath> = []
    /// The offer to someone upgrading from Vela 1.
    public var upgradeOffer: SetupGuideUpgradeOffer?

    public init(outcome: SetupGuideOutcome? = nil, step: SetupGuideStep? = nil, completedPaths: Set<SetupGuidePath> = [], upgradeOffer: SetupGuideUpgradeOffer? = nil) {
        self.outcome = outcome
        self.step = step
        self.completedPaths = completedPaths
        self.upgradeOffer = upgradeOffer
    }

    enum Keys {
        static let outcome = "Vela.setupGuide.outcome"
        static let step = "Vela.setupGuide.step"
        static let completedPaths = "Vela.setupGuide.completedPaths"
        static let upgradeOffer = "Vela.setupGuide.upgradeOffer"
    }

    init(read: (String) -> String?) {
        outcome = read(Keys.outcome).flatMap(SetupGuideOutcome.init(rawValue:))
        step = read(Keys.step).flatMap(SetupGuideStep.init(rawValue:))
        completedPaths = Set((read(Keys.completedPaths) ?? "").split(separator: ",").compactMap { SetupGuidePath(rawValue: String($0)) })
        upgradeOffer = read(Keys.upgradeOffer).flatMap(SetupGuideUpgradeOffer.init(rawValue:))
    }

    func write(to write: (String, String?) -> Void) {
        write(Keys.outcome, outcome?.rawValue)
        write(Keys.step, step?.rawValue)
        let paths = SetupGuidePath.allCases.filter(completedPaths.contains).map(\.rawValue)
        write(Keys.completedPaths, paths.isEmpty ? nil : paths.joined(separator: ","))
        write(Keys.upgradeOffer, upgradeOffer?.rawValue)
    }
}
