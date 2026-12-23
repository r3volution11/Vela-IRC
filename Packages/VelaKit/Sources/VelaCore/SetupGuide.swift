// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Observation
import VelaStore

/// Set Up Vela: the setup guide's place, and where it goes next.
///
/// - **Four ways through** (``SetupGuideFlow``). The first launch asks
///   whether you already use Vela (Already Use Vela?, where iCloud is
///   available: ``FirstLaunchSync``), then for a nickname (Choose a
///   Nickname, with ways straight past it), and then shows the welcome
///   screen. Set Up Vela… is Choose a Nickname and
///   then the four look pages (Customize Appearance); the welcome screen
///   and the palette open either on its own, and the offer to Vela 1
///   upgraders opens Customize Appearance.
/// - **It writes nothing itself.** Each page's choices write the real
///   settings as they're made, so Not Now keeps them; this keeps only
///   where the guide is.
/// - **It starts by itself once.** At launch, with no networks, on a device
///   where it was never finished or put off (``startsAtLaunch(hasNetworks:progress:)``).
/// - **Each device keeps its own** progress, in ``LaunchRecord``, never
///   synced: Customize Appearance resumes where it was left.
/// - **Someone upgrading from Vela 1** is offered Customize Appearance once
///   (``showsUpgradeOffer``; ``SetupGuideUpgradeOffer`` decides).
@MainActor
@Observable
public final class SetupGuide {
    /// Whether the guide is open.
    public private(set) var isShowing = false
    /// The way through it.
    public private(set) var flow: SetupGuideFlow = .firstLaunch
    /// The page it's on.
    public private(set) var step: SetupGuideStep = .nick
    /// This first launch starts with Already Use Vela? (iCloud is
    /// available here).
    public private(set) var asksAboutSync = false
    /// What this device remembers (``LaunchRecord/setupGuide``).
    public private(set) var progress: SetupGuideProgress

    /// The launch's own start has been considered (it happens once).
    @ObservationIgnored private var consideredLaunch = false
    @ObservationIgnored private let record: LaunchRecord

    public init(record: LaunchRecord) {
        self.record = record
        progress = record.setupGuide
    }

    // MARK: Starting

    /// Whether the guide starts by itself at launch: there are no networks,
    /// and it was never finished or put off on this device.
    public nonisolated static func startsAtLaunch(hasNetworks: Bool, progress: SetupGuideProgress) -> Bool {
        !hasNetworks && progress.outcome == nil
    }

    /// At launch, once: Already Use Vela? where `asksAboutSync` (iCloud is
    /// available), or Choose a Nickname, if the guide ``startsAtLaunch(hasNetworks:progress:)``.
    /// Returns whether it opened. Later calls do nothing, so a window that
    /// opens again doesn't start it.
    @discardableResult
    public func startAtLaunch(hasNetworks: Bool, asksAboutSync: Bool = false) -> Bool {
        guard !consideredLaunch else { return false }
        consideredLaunch = true
        guard Self.startsAtLaunch(hasNetworks: hasNetworks, progress: progress) else { return false }
        open(.firstLaunch, asksAboutSync: asksAboutSync)
        return true
    }

    /// Opens the guide for `flow`, at its first page; Customize Appearance
    /// where it was left, if it was left part way. Answers the upgrade
    /// offer.
    public func open(_ flow: SetupGuideFlow) {
        open(flow, asksAboutSync: false)
    }

    private func open(_ flow: SetupGuideFlow, asksAboutSync: Bool) {
        guard !isShowing else { return }
        self.flow = flow
        self.asksAboutSync = flow == .firstLaunch && asksAboutSync
        var first = steps.first ?? .nick
        if flow == .look, let left = progress.step, left.path == .look, !progress.completedPaths.contains(.look) {
            first = left
        }
        step = first
        progress.step = first
        if progress.upgradeOffer == .pending { progress.upgradeOffer = .answered }
        isShowing = true
        save()
    }

    /// Opens on `step`, for demo mode's `--setup-guide`: Already Use Vela?
    /// and the nickname as a first launch has them (the nickname with no
    /// question before it), a look page as Customize Appearance does.
    public func open(at step: SetupGuideStep) {
        flow = step.path == .look ? .look : .firstLaunch
        asksAboutSync = step == .sync
        self.step = step
        progress.step = step
        isShowing = true
        save()
    }

    // MARK: Moving

    /// The page after this one, or the end of the guide. On Already Use
    /// Vela?, Set Up This Mac (or iPhone, or iPad): on to Choose a
    /// Nickname.
    public func next() {
        let steps = self.steps
        guard let index = steps.firstIndex(of: step) else { return }
        // Leaving a part of the guide finishes it.
        if index + 1 == steps.count || steps[index + 1].path != step.path {
            progress.completedPaths.insert(step.path)
        }
        if index + 1 < steps.count {
            step = steps[index + 1]
            progress.step = step
            save()
        } else {
            finish()
        }
    }

    /// Whether Back has somewhere to go.
    public var canGoBack: Bool {
        (steps.firstIndex(of: step) ?? 0) > 0
    }

    /// The page before this one.
    public func back() {
        let steps = self.steps
        guard let index = steps.firstIndex(of: step), index > 0 else { return }
        step = steps[index - 1]
        progress.step = step
        save()
    }

    // MARK: Ending

    /// Skip, Not Now: closes the guide, keeping everything chosen and
    /// where it was. It doesn't start by itself again.
    public func skip() {
        guard isShowing else { return }
        isShowing = false
        if progress.outcome != .finished { progress.outcome = .skipped }
        save()
    }

    /// Done: closes the guide, back where you were.
    public func finish() {
        isShowing = false
        progress.outcome = .finished
        if progress.completedPaths.contains(.look) { progress.step = nil }
        save()
    }

    // MARK: The offer to upgraders

    /// Whether to offer Customize Appearance to someone upgrading from Vela 1:
    /// once, until it's taken or closed, and never while the guide is open.
    public var showsUpgradeOffer: Bool {
        progress.upgradeOffer == .pending && !isShowing
    }

    /// The offer's button: Customize Appearance (they have their nicknames).
    public func acceptUpgradeOffer() {
        open(.look)
    }

    /// The offer's ×: never shown again.
    public func dismissUpgradeOffer() {
        guard progress.upgradeOffer == .pending else { return }
        progress.upgradeOffer = .answered
        save()
    }

    /// Demo mode's `--setup-guide-offer`: the offer, as an upgrader sees it.
    public func showUpgradeOfferForDemo() {
        progress.upgradeOffer = .pending
    }

    // MARK: Where it is

    /// The pages of this way through.
    public var steps: [SetupGuideStep] { flow.steps(asksAboutSync: asksAboutSync) }

    /// Where the page is: 2 of 5.
    public var position: (index: Int, count: Int) {
        let steps = self.steps
        return ((steps.firstIndex(of: step) ?? 0) + 1, steps.count)
    }

    /// Whether this is the last page of the way through.
    public var isLastStep: Bool { steps.last == step }

    private func save() {
        record.setupGuide = progress
    }
}
