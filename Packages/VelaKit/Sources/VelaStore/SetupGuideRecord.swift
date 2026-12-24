// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation

// Set Up Vela: the setup guide's pages, the ways through them, and what
// each device remembers about it. The guide itself is `SetupGuide` in
// VelaCore; its pages are drawn in VelaUI (`SetupGuideView`).

/// A page of the setup guide.
public enum SetupGuideStep: String, CaseIterable, Sendable {
    /// Already Use Vela?: Sync with iCloud, or set up this device on its
    /// own. Only a first launch asks, where iCloud is available
    /// (``SetupGuideFlow/steps(asksAboutSync:)``).
    case sync
    /// Choose a Nickname: a nickname and backups (Your Nickname in
    /// Settings, `identity.*`).
    case nick
    /// Customize Appearance, 1: the theme, and how it switches by day and
    /// night.
    case theme
    /// Customize Appearance, 2: the window layout and the message style.
    case layout
    /// Customize Appearance, 3: the text size and the density.
    case text
    /// Customize Appearance, 4: the sidebar and the panels, for this device.
    case sidebar

    /// The part of the guide the page belongs to.
    public var path: SetupGuidePath {
        switch self {
        case .sync: .sync
        case .nick: .nick
        case .theme, .layout, .text, .sidebar: .look
        }
    }
}

/// A part of the guide.
public enum SetupGuidePath: String, CaseIterable, Sendable {
    /// Already Use Vela?
    case sync
    /// Choose a Nickname.
    case nick
    /// Customize Appearance: the look and the layout.
    case look

    /// Its pages, in order.
    public var steps: [SetupGuideStep] {
        switch self {
        case .sync: [.sync]
        case .nick: [.nick]
        case .look: [.theme, .layout, .text, .sidebar]
        }
    }
}

/// A way through the guide.
public enum SetupGuideFlow: String, CaseIterable, Sendable {
    /// The first launch: Already Use Vela? where iCloud is available, then
    /// Choose a Nickname (with ways straight past it), then the welcome
    /// screen. Sync with iCloud skips Choose a Nickname: the networks and
    /// the nickname come from the other devices.
    case firstLaunch
    /// Set Up Vela… (Settings, the palette, the empty sidebar): Choose a
    /// Nickname, then Customize Appearance.
    case setUp
    /// Customize Appearance (the welcome screen, the empty sidebar, the
    /// palette, the offer to Vela 1 upgraders): the look pages only.
    case look
    /// Choose a Nickname (the welcome screen, the palette): the nickname
    /// page only.
    case nick

    /// Its pages, in order, without Already Use Vela?.
    public var steps: [SetupGuideStep] { steps(asksAboutSync: false) }

    /// Its pages, in order: a first launch that `asksAboutSync` starts with
    /// Already Use Vela?.
    public func steps(asksAboutSync: Bool) -> [SetupGuideStep] {
        switch self {
        case .firstLaunch where asksAboutSync: SetupGuidePath.sync.steps + SetupGuidePath.nick.steps
        case .firstLaunch, .nick: SetupGuidePath.nick.steps
        case .setUp: SetupGuidePath.nick.steps + SetupGuidePath.look.steps
        case .look: SetupGuidePath.look.steps
        }
    }
}

/// How the guide ended on a device.
public enum SetupGuideOutcome: String, Sendable {
    /// Finished: it never starts by itself again.
    case finished
    /// Skipped or put off: it doesn't start by itself again either, and
    /// Customize Appearance resumes where it was.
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
