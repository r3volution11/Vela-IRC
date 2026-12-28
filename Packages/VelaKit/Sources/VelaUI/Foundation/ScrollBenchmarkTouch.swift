// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

// iPhone and iPad: the scroll benchmark's runner (the Mac's is in
// ScrollBenchmark.swift, with what both share).
#if os(iOS)

import Darwin
import OSLog
import QuartzCore
import SwiftUI
import UIKit
import VelaCore
import VelaStore
import VelaTheme

/// Drives one benchmark run on iPhone or iPad: finds the message list in
/// the app's window, plays the scenarios and records what happened.
///
/// An app can't touch its own screen, so the list's scroll view is moved
/// directly, a little every frame, along the same swipes and glides as on
/// the Mac (`swipe(at:distance:duration:velocity:)`). SwiftUI lays out,
/// draws and loads what the list shows just as when a finger moves it.
@MainActor
final class ScrollBenchmarkRunner: NSObject {
    private let options: ScrollBenchmarkOptions
    private let app: AppModel
    private let uiState: UIState

    private var window: UIWindow?
    private var scrollView: UIScrollView?
    private var displayLink: CADisplayLink?
    /// The display link's frame interval, as it runs (60 Hz on an iPhone).
    private var linkInterval: Double = 1.0 / 60
    private let probe = ScrollBenchmarkProbe()
    private var results: [[String: Any]] = []
    private var census: [[String: Any]] = []
    private var notes: [String] = []
    private let launchedAt = CACurrentMediaTime()

    /// A bit of a gesture: points toward the top (older lines) at a time.
    private struct PlannedMove {
        var time: CFTimeInterval
        var delta: Double
    }

    private var plan: [PlannedMove] = []
    private var drained: [CheckedContinuation<Void, Never>] = []
    /// What `sweep` moves, one per frame.
    private var sweepMoves: [Double] = []
    private var sweepDone: CheckedContinuation<Void, Never>?

    private var recording: ScenarioRecorder?
    private let signposter = OSSignposter(subsystem: Bundle.main.bundleIdentifier ?? "Vela", category: .pointsOfInterest)
    private var interval: OSSignpostIntervalState?
    private var finished = false

    init(options: ScrollBenchmarkOptions, app: AppModel, themeStore: ThemeStore, uiState: UIState, services: SceneServices) {
        self.options = options
        self.app = app
        self.uiState = uiState
    }

    func start() {
        // Nobody touches the device for the run: it mustn't lock meanwhile.
        UIApplication.shared.isIdleTimerDisabled = true
        // A run that hangs (no list, say) still ends, with what it has.
        DispatchQueue.main.asyncAfter(deadline: .now() + 300) { [weak self] in
            self?.finish(error: "timed out after 300 s")
        }
        Task { await run() }
    }

    private func run() async {
        guard let window = await mainWindow() else {
            finish(error: "couldn't find the app's window")
            return
        }
        self.window = window
        guard let scrollView = await messageList(in: window) else {
            finish(error: "couldn't find the message list's scroll view")
            return
        }
        self.scrollView = scrollView
        // The channel lays out and its media arrives; then everything rests.
        await sleep(3)
        probe.start()
        startDisplayLink()
        await sleep(1)
        takeCensus("start")
        if options.forcesAccessibility {
            notes.append("--bench-accessibility on is Mac-only; accessibility is on here only with VoiceOver, Switch Control and the like")
        }

        for scenario in options.scenarios {
            let accessibilityBefore = Self.accessibilityIsActive
            switch scenario {
            case .slow: await slow()
            case .medium: await medium()
            case .fling: await fling()
            case .jump: await jump()
            case .sweep: await sweep()
            case .sweepAccessibility:
                notes.append("sweep-a11y skipped: it's Mac-only")
                continue
            case .resize, .resizePauses:
                // The scenario moves the divider as the Mac's pointer
                // does; --bench-tiles works here as there.
                notes.append("resize skipped: it's Mac-only")
                continue
            case .restyle:
                notes.append("restyle skipped: it's Mac-only")
                continue
            }
            if !results.isEmpty {
                let accessibilityAfter = Self.accessibilityIsActive
                results[results.count - 1]["accessibility"] = accessibilityBefore == accessibilityAfter
                    ? (accessibilityAfter ? "on" : "off")
                    : "turned on"
            }
            await sleep(0.8)
        }
        finish(error: nil)
    }

    /// Whether SwiftUI is building accessibility for the views: with
    /// VoiceOver, Switch Control or the like running.
    private static var accessibilityIsActive: Bool {
        UIAccessibility.isVoiceOverRunning || UIAccessibility.isSwitchControlRunning
    }

    // MARK: Scenarios (as on the Mac)

    /// Reading back: short swipes up with a short glide, a pause after each.
    private func slow() async {
        begin("slow")
        for _ in 0..<14 {
            if atTop { break }
            let start = CACurrentMediaTime()
            schedule(swipe(at: start, distance: 120, duration: 0.28, velocity: 320))
            await sleep(until: start + 1.1)
        }
        await planDrained()
        await sleep(0.3)
        end()
    }

    /// Steady scrolling: a swipe every 0.6 s, each cutting the last one's
    /// glide short, as a new touch does.
    private func medium() async {
        begin("medium")
        for _ in 0..<24 {
            if atTop { break }
            let start = CACurrentMediaTime()
            schedule(swipe(at: start, distance: 320, duration: 0.18, velocity: 2_200))
            await sleep(until: start + 0.6)
        }
        await planDrained()
        await sleep(0.3)
        end()
        takeCensus("after medium")
    }

    /// Hard, repeated flings up to the top of the channel, then down to the bottom.
    private func fling() async {
        begin("fling")
        for direction in [1.0, -1.0] {
            for _ in 0..<60 {
                if direction > 0 ? atTop : atBottom { break }
                let start = CACurrentMediaTime()
                schedule(swipe(at: start, distance: 520 * direction, duration: 0.12, velocity: 10_000 * direction))
                await sleep(until: start + 0.4)
            }
            await planDrained()
            await sleep(0.4)
        }
        end()
    }

    /// The cost of scrolling, apart from how fast the device is: from the
    /// bottom, the list moves exactly `sweepStep` points every frame,
    /// 24,000 points up and back down, so the work done depends on the app,
    /// not on the frame rate.
    private func sweep() async {
        if !atBottom {
            scroll(toOffset: maxOffset)
            await sleep(1)
        }
        begin("sweep")
        for direction in [1.0, -1.0] {
            let steps = Int(Self.sweepDistance / Self.sweepStep)
            sweepMoves = Array(repeating: Self.sweepStep * direction, count: steps)
            await withCheckedContinuation { sweepDone = $0 }
            await sleep(0.3)
        }
        end()
    }

    private static let sweepStep = 48.0
    private static let sweepDistance = 24_000.0

    /// To the top and back to the bottom, as a tap on the status bar and
    /// the jump-to-latest button do, three times. Each is the reader's
    /// doing, like a swipe (the next frame ends it).
    private func jump() async {
        begin("jump")
        for _ in 0..<3 {
            recording?.markActive(for: 1.0)
            beginDragging()
            scroll(toOffset: 0)
            await sleep(1.3)
            recording?.markActive(for: 1.0)
            beginDragging()
            scroll(toOffset: maxOffset)
            await sleep(1.3)
        }
        end()
    }

    // MARK: Gestures

    /// A swipe: the finger's part, speeding up and slowing down, then the
    /// glide after it lifts, from `velocity` points a second, slowing down
    /// as UIKit's normal deceleration does. Planned at 120 moves a second;
    /// each frame applies the ones due.
    private func swipe(at start: CFTimeInterval, distance: Double, duration: Double, velocity: Double) -> [PlannedMove] {
        let rate = 120.0
        let count = max(2, Int((duration * rate).rounded()))
        let weights = (0..<count).map { index -> Double in
            let x = (Double(index) + 0.5) / Double(count)
            return pow(sin(.pi * x), 2)
        }
        let total = weights.reduce(0, +)
        var moves = weights.enumerated().map { index, weight in
            PlannedMove(time: start + Double(index) / rate, delta: distance * weight / total)
        }
        var time = start + Double(count - 1) / rate
        // UIKit's normal deceleration: 0.998 per millisecond.
        let decay = pow(0.998, 1_000 / rate)
        var speed = velocity
        while abs(speed) > 20 {
            time += 1 / rate
            moves.append(PlannedMove(time: time, delta: speed / rate))
            speed *= decay
        }
        return moves
    }

    /// Adds a gesture. A new touch stops the glide still playing.
    private func schedule(_ moves: [PlannedMove]) {
        guard let start = moves.first?.time else { return }
        plan.removeAll { $0.time >= start }
        plan.append(contentsOf: moves)
        plan.sort { $0.time < $1.time }
    }

    private func planDrained() async {
        guard !plan.isEmpty else { return }
        await withCheckedContinuation { drained.append($0) }
    }

    // MARK: Display link

    private func startDisplayLink() {
        let link = CADisplayLink(target: self, selector: #selector(tick(_:)))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 120, preferred: 120)
        link.add(to: .main, forMode: .common)
        displayLink = link
    }

    @objc private func tick(_ link: CADisplayLink) {
        let now = CACurrentMediaTime()
        let frame = link.targetTimestamp - link.timestamp
        if frame > 0.001 { linkInterval = frame }
        var delta = 0.0
        if !sweepMoves.isEmpty {
            delta += sweepMoves.removeFirst()
            recording?.markActive(until: now + 0.1)
            if sweepMoves.isEmpty {
                sweepDone?.resume()
                sweepDone = nil
            }
        }
        while let next = plan.first, next.time <= now {
            plan.removeFirst()
            delta += next.delta
            recording?.markActive(until: now + 0.1)
        }
        if delta != 0 {
            beginDragging()
            move(by: delta)
        } else if plan.isEmpty, sweepMoves.isEmpty {
            endDragging()
        }
        if plan.isEmpty, !drained.isEmpty {
            let waiting = drained
            drained.removeAll()
            for continuation in waiting { continuation.resume() }
        }
        recording?.frame(at: link.timestamp, offset: offset)
    }

    // MARK: The finger

    /// Whether the scroll view has been told a drag is under way.
    private var dragging = false

    /// Tells the scroll view's delegate a finger started moving it, as
    /// UIKit does when a touch starts a scroll: SwiftUI then reports the
    /// scroll phase as interacting, so the list takes the moves as the
    /// reader's (scrolling up stops following the newest line) rather than
    /// as drift to undo.
    private func beginDragging() {
        guard !dragging, let scrollView else { return }
        dragging = true
        scrollView.delegate?.scrollViewWillBeginDragging?(scrollView)
    }

    /// The finger lifted and the glide ended.
    private func endDragging() {
        guard dragging, let scrollView else { return }
        dragging = false
        var target = scrollView.contentOffset
        scrollView.delegate?.scrollViewWillEndDragging?(scrollView, withVelocity: .zero, targetContentOffset: &target)
        scrollView.delegate?.scrollViewDidEndDragging?(scrollView, willDecelerate: false)
    }

    // MARK: Window and list

    private func mainWindow() async -> UIWindow? {
        for _ in 0..<200 {
            let windows = UIApplication.shared.connectedScenes
                .compactMap { $0 as? UIWindowScene }
                .flatMap(\.windows)
            if let window = windows.first(where: \.isKeyWindow) ?? windows.first {
                return window
            }
            await sleep(0.1)
        }
        return nil
    }

    /// The scroll view with the most content in the window: the channel's.
    /// (Text views are scroll views too; they're skipped.)
    private func messageList(in window: UIWindow) async -> UIScrollView? {
        for _ in 0..<200 {
            window.layoutIfNeeded()
            var found: [UIScrollView] = []
            var queue: [UIView] = [window]
            while let view = queue.popLast() {
                if let scrollView = view as? UIScrollView, !(view is UITextView), !scrollView.isHidden, scrollView.window != nil {
                    found.append(scrollView)
                }
                queue.append(contentsOf: view.subviews)
            }
            if let best = found.max(by: { $0.contentSize.height < $1.contentSize.height }), best.contentSize.height > 5_000 {
                return best
            }
            await sleep(0.1)
        }
        return nil
    }

    /// The highest and lowest content offsets.
    private var offsetRange: ClosedRange<Double> {
        guard let scrollView else { return 0...0 }
        let insets = scrollView.adjustedContentInset
        let low = -insets.top
        let high = max(low, scrollView.contentSize.height - scrollView.bounds.height + insets.bottom)
        return low...high
    }

    /// How far down the channel the list is, in points from the top.
    private var offset: Double {
        guard let scrollView else { return 0 }
        return scrollView.contentOffset.y - offsetRange.lowerBound
    }

    private var maxOffset: Double { offsetRange.upperBound - offsetRange.lowerBound }
    private var atTop: Bool { offset <= 1 }
    private var atBottom: Bool { offset >= maxOffset - 1 }

    /// Moves the list `delta` points toward the top (negative: toward the
    /// bottom), stopping at either end.
    private func move(by delta: Double) {
        guard let scrollView else { return }
        let range = offsetRange
        let y = min(range.upperBound, max(range.lowerBound, scrollView.contentOffset.y - delta))
        scrollView.contentOffset = CGPoint(x: scrollView.contentOffset.x, y: y)
    }

    /// Straight to `target` points from the top.
    private func scroll(toOffset target: Double) {
        guard let scrollView else { return }
        let range = offsetRange
        let y = min(range.upperBound, range.lowerBound + target)
        scrollView.setContentOffset(CGPoint(x: scrollView.contentOffset.x, y: y), animated: false)
    }

    /// UIViews in the list, by class: what each row costs UIKit.
    private func takeCensus(_ moment: String) {
        guard let scrollView else { return }
        var counts: [String: Int] = [:]
        var total = 0
        var queue: [UIView] = [scrollView]
        while let view = queue.popLast() {
            total += 1
            counts[String(describing: type(of: view)), default: 0] += 1
            queue.append(contentsOf: view.subviews)
        }
        let top = counts.sorted { $0.value > $1.value }.prefix(20).map { ["class": $0.key, "count": $0.value] as [String: Any] }
        census.append(["moment": moment, "views": total, "byClass": top, "contentHeight": scrollView.contentSize.height])
    }

    // MARK: Recording

    private func begin(_ name: String) {
        recording = ScenarioRecorder(name: name, refreshInterval: linkInterval, probe: probe, offset: offset)
        interval = signposter.beginInterval("Scroll benchmark", id: signposter.makeSignpostID(), "\(name, privacy: .public)")
    }

    private func end() {
        guard let recording else { return }
        if let interval { signposter.endInterval("Scroll benchmark", interval) }
        interval = nil
        results.append(recording.finish(offset: offset))
        self.recording = nil
    }

    private func finish(error: String?) {
        guard !finished else { return }
        finished = true
        displayLink?.invalidate()
        let report = makeReport(error: error)
        let summary = ScrollBenchmarkReport.summary(report)
        do {
            try FileManager.default.createDirectory(at: options.output.deletingLastPathComponent(), withIntermediateDirectories: true)
            let data = try JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys])
            try data.write(to: options.output)
            try Data(summary.utf8).write(to: options.output.deletingPathExtension().appendingPathExtension("txt"))
        } catch {
            FileHandle.standardError.write(Data("scroll benchmark: couldn't write \(options.output.path): \(error.localizedDescription)\n".utf8))
        }
        FileHandle.standardOutput.write(Data((summary + "\n").utf8))
        if let error { FileHandle.standardError.write(Data("scroll benchmark failed: \(error)\n".utf8)) }
        DemoScratch.removeOwn()
        exit(error == nil ? 0 : 1)
    }

    private func makeReport(error: String?) -> [String: Any] {
        let settings = app.settings
        let info = Bundle.main.infoDictionary ?? [:]
        let screen = window?.windowScene?.screen
        let memory = probe.sample()
        var media = ScrollBenchmarkMedia.counts.withLock { $0 }
        media.notFound.sort()
        let size = window?.bounds.size ?? .zero
        var report: [String: Any] = [
            "schema": 1,
            "label": options.label,
            "date": ISO8601DateFormatter().string(from: Date()),
            "app": [
                "version": info["CFBundleShortVersionString"] as? String ?? "?",
                "build": info["CFBundleVersion"] as? String ?? "?",
                "bundleID": Bundle.main.bundleIdentifier ?? "?",
            ],
            "machine": ScrollBenchmarkProbe.machine(),
            "display": [
                "name": UIDevice.current.model,
                // The rate the benchmark ran at: an iPhone's app frames are
                // 60 Hz unless it asks for more, even on a 120 Hz screen.
                "refreshHz": Int((1 / linkInterval).rounded()),
                "screenMaxHz": screen?.maximumFramesPerSecond ?? 0,
                "scale": screen?.scale ?? 0,
            ],
            "config": [
                "layout": settings[.chatLayout].rawValue,
                "preset": settings.matchingPreset()?.id ?? "custom",
                "theme": settings[.appearanceSwitching] == .fixed ? settings[.appearanceTheme] : settings[.appearanceSwitching].rawValue,
                "avatars": settings[.chatShowAvatars],
                "mix": options.mix,
                "window": "\(Int(size.width))x\(Int(size.height))",
                "textSize": UIApplication.shared.preferredContentSizeCategory.rawValue,
                "lines": app.selectedBuffer?.lines.count ?? 0,
                "arguments": Array(ScrollBenchmark.arguments.dropFirst()),
            ],
            "scenarios": results,
            "memory": [
                "peakMB": Double(memory.peakFootprint) / 1_048_576,
                "endMB": Double(memory.footprint) / 1_048_576,
            ],
            "media": [
                "served": media.served,
                "notFound": media.notFoundCount,
                "notFoundExamples": media.notFound,
            ],
            "viewCensus": census,
            "notes": notes,
            "thermalState": ProcessInfo.processInfo.thermalState.rawValue,
            "lowPowerMode": ProcessInfo.processInfo.isLowPowerModeEnabled,
            "elapsedS": CACurrentMediaTime() - launchedAt,
        ]
        if let error { report["error"] = error }
        // While the window sizes are on, the size the run had and the
        // style the key tile showed at it.
        let sizes = uiState.windowSizes.benchmarkConfig(app: app)
        if !sizes.isEmpty, var config = report["config"] as? [String: Any] {
            config.merge(sizes) { _, new in new }
            report["config"] = config
        }
        return report
    }

    // MARK: Time

    private func sleep(_ seconds: Double) async {
        try? await Task.sleep(for: .seconds(seconds))
    }

    private func sleep(until time: CFTimeInterval) async {
        let wait = time - CACurrentMediaTime()
        if wait > 0 { await sleep(wait) }
    }
}

#endif
