// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Observation
import VelaStore

/// Set Up Vela: the setup guide's place, and where it goes next.
///
/// - **Two paths, either order.** The first page offers Make It Yours (the
///   theme, the layout, the text size and the sidebar) and Connect (a
///   channel, a network or a bouncer). Finishing one offers the other.
/// - **It writes nothing itself.** Each page's choices write the real
///   settings as they're made, so Not Now keeps them; this keeps only
///   where the guide is.
/// - **It starts by itself once.** At launch, with no networks, on a device
///   where it was never finished or put off (``startsAtLaunch(hasNetworks:progress:)``).
///   Afterwards it opens from Set Up Vela… (Settings, the palette, the
///   empty sidebar), where it left off.
/// - **Each device keeps its own** progress, in ``LaunchRecord``, never
///   synced.
/// - **Someone upgrading from Vela 1** is offered it once
///   (``showsUpgradeOffer``; ``SetupGuideUpgradeOffer`` decides).
@MainActor
@Observable
public final class SetupGuide {
    /// Whether the guide is open.
    public private(set) var isShowing = false
    /// The page it's on.
    public private(set) var step: SetupGuideStep = .start
    /// What this device remembers (``LaunchRecord/setupGuide``).
    public private(set) var progress: SetupGuideProgress

    /// The pages Back goes through, most recent last.
    @ObservationIgnored private var trail: [SetupGuideStep] = []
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

    /// At launch, once: opens the guide if it ``startsAtLaunch(hasNetworks:progress:)``,
    /// where it was left (a launch that quit part way). Returns whether it
    /// opened. Later calls do nothing, so a window that opens again
    /// doesn't start it.
    @discardableResult
    public func startAtLaunch(hasNetworks: Bool) -> Bool {
        guard !consideredLaunch else { return false }
        consideredLaunch = true
        guard Self.startsAtLaunch(hasNetworks: hasNetworks, progress: progress) else { return false }
        open()
        return true
    }

    /// The guide was opened before and left part way: Set Up Vela… reads
    /// "Continue Setup".
    public var canContinue: Bool {
        guard progress.outcome != .finished, let step = progress.step else { return false }
        return step != .start
    }

    /// Opens the guide: where it was left, or at the first page when it
    /// was finished or never opened. Answers the upgrade offer.
    public func open() {
        guard !isShowing else { return }
        if progress.outcome == .finished || progress.step == nil {
            if progress.outcome == .finished { progress.completedPaths = [] }
            go(to: .start, trail: [])
        } else {
            let resumed = progress.step ?? .start
            go(to: resumed, trail: Self.trail(to: resumed, completed: progress.completedPaths))
        }
        if progress.upgradeOffer == .pending { progress.upgradeOffer = .answered }
        isShowing = true
        save()
    }

    /// Opens on `step`, for demo mode's `--setup-guide`: a page as if it
    /// was reached by its path (and the end of a path, `done`, as after
    /// Make It Yours).
    public func open(at step: SetupGuideStep) {
        if step == .done { progress.completedPaths = [.look] }
        go(to: step, trail: Self.trail(to: step, completed: progress.completedPaths))
        isShowing = true
        save()
    }

    /// What Back goes through to reach `step` from the first page.
    static func trail(to step: SetupGuideStep, completed: Set<SetupGuidePath>) -> [SetupGuideStep] {
        guard let path = step.path else {
            return step == .start ? [] : [.start]
        }
        var trail: [SetupGuideStep] = [.start]
        // The other path first, when it's done: Back goes back through it.
        if completed.contains(path.other) {
            trail += path.other.steps + [.done]
        }
        trail += path.steps.prefix { $0 != step }
        return trail
    }

    // MARK: Moving

    /// Takes `path` from the first page or the end of the other one.
    public func begin(_ path: SetupGuidePath) {
        guard let first = path.steps.first else { return }
        go(to: first, trail: trail + [step])
        save()
    }

    /// The page after this one: the next in the path, or the end of it.
    /// From Connect without a network yet, the end without it.
    public func next() {
        guard let path = step.path, let index = path.steps.firstIndex(of: step) else { return }
        let steps = path.steps
        if index + 1 < steps.count {
            go(to: steps[index + 1], trail: trail + [step])
        } else {
            // Connect is done when a network is added (`networkAdded()`).
            if path == .look { progress.completedPaths.insert(.look) }
            go(to: .done, trail: trail + [step])
        }
        save()
    }

    /// Whether Back has somewhere to go.
    public var canGoBack: Bool { !trail.isEmpty }

    /// The page before this one.
    public func back() {
        guard let previous = trail.last else { return }
        go(to: previous, trail: Array(trail.dropLast()))
        save()
    }

    /// Goes straight to `target`, from the list of pages (the side by side
    /// layout). A page of the other path starts that path there.
    public func jump(to target: SetupGuideStep) {
        guard target != step else { return }
        go(to: target, trail: Self.trail(to: target, completed: progress.completedPaths))
        save()
    }

    /// A network was added (one joined from the guide, through Quick
    /// Connect, or added in the network editor): Connect is done, and the
    /// guide moves on from its page.
    public func networkAdded() {
        guard progress.outcome != .finished else { return }
        progress.completedPaths.insert(.connect)
        if isShowing, step == .connect {
            go(to: .done, trail: trail + [step])
        }
        save()
    }

    // MARK: Ending

    /// Skip for Now, or Not Now: closes the guide, keeping everything
    /// chosen and where it was. It doesn't start by itself again.
    public func skip() {
        guard isShowing else { return }
        isShowing = false
        if progress.outcome != .finished { progress.outcome = .skipped }
        save()
    }

    /// Done: closes the guide for good. Set Up Vela… starts it over.
    public func finish() {
        isShowing = false
        progress.outcome = .finished
        save()
    }

    // MARK: The offer to upgraders

    /// Whether to offer the guide to someone upgrading from Vela 1: once,
    /// until it's taken or closed, and never while the guide is open or
    /// after it was finished.
    public var showsUpgradeOffer: Bool {
        progress.upgradeOffer == .pending && !isShowing && progress.outcome != .finished
    }

    /// The offer's Set Up Vela…: opens the guide (which answers it).
    public func acceptUpgradeOffer() {
        open()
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

    // MARK: Pages in a path

    /// The pages of the path the guide is on (none on the first and last).
    public var stepsInPath: [SetupGuideStep] {
        step.path?.steps ?? []
    }

    /// Where the page is in its path: 2 of 4. Nil on the first and last
    /// pages.
    public var position: (index: Int, count: Int)? {
        let steps = stepsInPath
        guard let index = steps.firstIndex(of: step) else { return nil }
        return (index + 1, steps.count)
    }

    /// Whether `step` was passed or finished: its path is done, or it comes
    /// before this page in this path.
    public func isDone(_ step: SetupGuideStep) -> Bool {
        guard let path = step.path else { return false }
        if progress.completedPaths.contains(path) { return true }
        guard self.step.path == path, let here = path.steps.firstIndex(of: self.step), let there = path.steps.firstIndex(of: step) else { return false }
        return there < here
    }

    // MARK: Private

    private func go(to target: SetupGuideStep, trail: [SetupGuideStep]) {
        step = target
        self.trail = trail
        progress.step = target
    }

    private func save() {
        var saved = progress
        // A finished guide has nowhere to continue from.
        if saved.outcome == .finished { saved.step = nil }
        record.setupGuide = saved
    }
}
