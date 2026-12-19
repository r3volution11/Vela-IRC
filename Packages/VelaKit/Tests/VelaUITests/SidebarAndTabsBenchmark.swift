// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

#if VELA_BENCH

import AppKit
import Darwin
import Observation
import QuartzCore
import SwiftUI
import Testing
import VelaCore
import VelaStore
@testable import VelaUI

/// What resizing and scrolling the sidebar and a tab row cost, step by
/// step, in an offscreen window: a sidebar of 300 conversations dragged
/// through 30 widths and scrolled from top to bottom, and a row of 40 tabs
/// resized from whole to scrolling and scrolled to its end. Each step is
/// one change, then its layout and drawing: the wall time until they're
/// done, the main thread's CPU time and the instructions retired until
/// it's idle again (anything SwiftUI did a turn later included), and how
/// many rows and tabs were built and laid out (`BenchCounters`). Compare
/// instructions on a busy Mac: times move with the core a run gets.
///
/// It needs a build with the counters, optimized:
///
///     VELA_SIDEBAR_BENCHMARK=1 swift test --package-path Packages/VelaKit -c release \
///         -Xswiftc -enable-testing -Xswiftc -DVELA_BENCH --filter SidebarAndTabsBenchmark
///
/// `VELA_BENCH_VARIANT=off` turns `navigation.hidePrefixWhenCut` off, and
/// `VELA_BENCH_COUNT=1` also counts what's asked of the sidebar's names,
/// which wraps each in a layout of its own: count in one run, and time in
/// others.
@MainActor
@Suite("Sidebar and tabs benchmark", .serialized, .enabled(if: ProcessInfo.processInfo.environment["VELA_SIDEBAR_BENCHMARK"] == "1"))
struct SidebarAndTabsBenchmark {
    @Observable
    final class Width {
        var value: CGFloat
        init(_ value: CGFloat) { self.value = value }
    }

    struct Sample {
        var scenario: String
        var step: Int
        var parameter: CGFloat
        var wallMS: Double
        var cpuMS: Double
        /// The process's instructions retired, in millions: the same on a
        /// fast core or a slow one, and on a busy Mac.
        var instructions: Double
        var counts: BenchCounters.Snapshot
    }

    static var variant: String { ProcessInfo.processInfo.environment["VELA_BENCH_VARIANT"] ?? "on" }

    /// The setting the benchmark compares.
    static func applyVariant(_ app: AppModel) {
        app.settings[.navigationHidePrefixWhenCut] = variant != "off"
    }

    /// The main thread's user and system time, in milliseconds.
    static func threadCPUMS() -> Double {
        var info = thread_basic_info()
        var count = mach_msg_type_number_t(MemoryLayout<thread_basic_info_data_t>.size / MemoryLayout<integer_t>.size)
        let thread = mach_thread_self()
        defer { mach_port_deallocate(mach_task_self_, thread) }
        let result = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                thread_info(thread, thread_flavor_t(THREAD_BASIC_INFO), $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return 0 }
        func ms(_ time: time_value_t) -> Double { Double(time.seconds) * 1_000 + Double(time.microseconds) / 1_000 }
        return ms(info.user_time) + ms(info.system_time)
    }

    /// Instructions the process has retired.
    static func instructionsRetired() -> UInt64 {
        var info = rusage_info_v6()
        let result = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) {
                proc_pid_rusage(getpid(), RUSAGE_INFO_V6, $0)
            }
        }
        return result == 0 ? info.ri_instructions : 0
    }

    /// One change, laid out and drawn now, then whatever it sets off (a
    /// turn later, or an animation) until the main thread is idle again:
    /// the main thread's CPU time counts both, the wall time the first.
    static func step(_ scenario: String, _ index: Int, _ parameter: CGFloat, in hosted: KeyboardHostedWindow, _ change: () -> Void) async throws -> Sample {
        let counts = BenchCounters.snapshot
        let instructions = instructionsRetired()
        let cpu = threadCPUMS()
        let start = ContinuousClock.now
        change()
        hosted.host.layoutSubtreeIfNeeded()
        hosted.window.displayIfNeeded()
        CATransaction.flush()
        let wall = start.duration(to: .now)
        var cpuMS = threadCPUMS() - cpu
        var retired = instructionsRetired() - instructions
        // Up to 2 seconds; a quiet 20 ms ends it, and isn't counted.
        for _ in 0..<100 {
            let before = threadCPUMS()
            let beforeInstructions = instructionsRetired()
            try await Task.sleep(for: .milliseconds(20))
            let used = threadCPUMS() - before
            if used < 0.5 { break }
            cpuMS += used
            retired += instructionsRetired() - beforeInstructions
        }
        let wallMS = Double(wall.components.attoseconds) / 1e15 + Double(wall.components.seconds) * 1_000
        return Sample(scenario: scenario, step: index, parameter: parameter, wallMS: wallMS, cpuMS: cpuMS, instructions: Double(retired) / 1e6, counts: BenchCounters.snapshot - counts)
    }

    static func print(_ samples: [Sample]) {
        var lines: [String] = []
        for sample in samples {
            let counts = sample.counts
            lines.append([
                "BENCH", variant, sample.scenario, "\(sample.step)", String(format: "%.1f", sample.parameter),
                String(format: "%.3f", sample.wallMS), String(format: "%.3f", sample.cpuMS),
                "\(counts.sidebarRowBodies)", "\(counts.sidebarNameSizings)", "\(counts.sidebarNamePlacements)",
                "\(counts.channelTabBodies)", "\(counts.tabLabelSizings)", "\(counts.tabLabelPlacements)",
                String(format: "%.3f", sample.instructions),
            ].joined(separator: "\t"))
        }
        Swift.print(lines.joined(separator: "\n"))
    }

    /// The largest scroll view in `view`: the sidebar's, or the tab row's.
    static func scrollView(in view: NSView, horizontal: Bool) -> NSScrollView? {
        var found: [NSScrollView] = []
        func visit(_ view: NSView) {
            if let scroll = view as? NSScrollView { found.append(scroll) }
            view.subviews.forEach(visit)
        }
        visit(view)
        return found.max { a, b in
            let lhs = a.documentView?.frame.size ?? .zero
            let rhs = b.documentView?.frame.size ?? .zero
            return horizontal ? lhs.width < rhs.width : lhs.height < rhs.height
        }
    }

    // MARK: The sidebar

    private struct SidebarHarness: View {
        let width: Width

        var body: some View {
            SidebarTreeView()
                .frame(width: width.value)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
    }

    /// Long and short channel names, private chats among them, a few
    /// channels that differ only in their #s.
    static func addConversations(to app: AppModel, total: Int = 300) {
        let words = ["swift", "linux", "rust-lang", "photography", "the-coffee-house", "kubernetes", "retro-computing", "go", "vim", "a-channel-with-a-rather-long-name"]
        let existing = app.sessions.reduce(0) { $0 + $1.buffers.count }
        for index in 0..<max(0, total - existing) {
            let session = app.sessions[index % app.sessions.count]
            let word = words[index % words.count]
            if index % 5 == 4 {
                let nick = index % 2 == 0 ? "nick\(index)" : "somebody_with_a_long_nickname_\(index)"
                session.ensureBuffer(name: nick, kind: .query, persist: false)
            } else if index % 37 == 0 {
                session.ensureBuffer(name: "##\(word)-\(index)", kind: .channel, persist: false)
                session.ensureBuffer(name: "#\(word)-\(index)", kind: .channel, persist: false)
            } else {
                session.ensureBuffer(name: "#\(word)-\(index)", kind: .channel, persist: false)
            }
        }
    }

    @Test func sidebar() async throws {
        let width = Width(CGFloat(SidebarMetrics.widthRange.upperBound))
        let hosted = try await KeyboardHostedWindow.show(size: CGSize(width: 420, height: 800), configure: { app in
            app.settings[.navigationStyle] = .sidebar
            app.settings[.sidebarCollapsed] = false
            Self.applyVariant(app)
            Self.addConversations(to: app)
        }, content: { AnyView(SidebarHarness(width: width)) })
        defer { hosted.close() }
        let conversations = hosted.app.sessions.reduce(0) { $0 + $1.sidebarBuffers.count }
        Swift.print("BENCH-INFO\t\(Self.variant)\tsidebar\t\(conversations) conversations")

        let range = SidebarMetrics.widthRange
        // 30 steps from the widest, each narrower.
        let widths = (1...30).map { CGFloat(range.upperBound - (range.upperBound - range.lowerBound) * Double($0) / 30).rounded() }
        // Once through unmeasured, so text and fonts are warm.
        for value in widths { width.value = value; hosted.host.layoutSubtreeIfNeeded() }
        width.value = CGFloat(range.upperBound)
        try await hosted.settle()

        var samples: [Sample] = []
        for (index, value) in widths.enumerated() {
            samples.append(try await Self.step("sidebar-width", index, value, in: hosted) { width.value = value })
        }

        // Scrolled from top to bottom in 30 steps, at a width that cuts names.
        width.value = 180
        try await hosted.settle()
        let scroll = try #require(Self.scrollView(in: hosted.host, horizontal: false))
        let document = scroll.documentView?.frame.height ?? 0
        let end = max(0, document - scroll.contentSize.height)
        Swift.print("BENCH-INFO\t\(Self.variant)\tsidebar\tscrolls \(Int(end)) pt")
        for index in 0..<30 {
            let offset = end * CGFloat(index + 1) / 30
            samples.append(try await Self.step("sidebar-scroll", index, offset, in: hosted) {
                scroll.contentView.scroll(to: CGPoint(x: 0, y: offset))
                scroll.reflectScrolledClipView(scroll.contentView)
            })
        }
        Self.print(samples)
    }

    // MARK: Tabs

    private struct TabsHarness: View {
        let width: Width

        var body: some View {
            TabStackView(placement: .top)
                .frame(width: width.value)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    @Test func tabs() async throws {
        let width = Width(6000)
        let hosted = try await KeyboardHostedWindow.show(size: CGSize(width: 6000, height: 200), configure: { app in
            app.settings[.navigationStyle] = .tabs
            app.settings[.tabsPlacement] = .top
            Self.applyVariant(app)
            let session = app.selectedSession!
            let words = ["swift", "linux", "rust-lang", "photography", "the-coffee-house", "kubernetes", "go", "vim", "a-rather-long-channel-name"]
            var index = 0
            while session.buffers.count < 40 {
                session.ensureBuffer(name: "#\(words[index % words.count])-\(index)", kind: .channel, persist: false)
                index += 1
            }
        }, content: { AnyView(TabsHarness(width: width)) })
        defer { hosted.close() }
        let session = try #require(hosted.app.selectedSession)
        let scroll = try #require(Self.scrollView(in: hosted.host, horizontal: true))
        let natural = (scroll.documentView?.frame.width ?? 0).rounded()
        Swift.print("BENCH-INFO\t\(Self.variant)\ttabs\t\(session.buffers.count) tabs, \(Int(natural)) pt whole")

        // From whole, through trimmed, to scrolling.
        let widths = (1...30).map { (natural + 40 - (natural + 40 - 900) * CGFloat($0) / 30).rounded() }
        for value in widths { width.value = value; hosted.host.layoutSubtreeIfNeeded() }
        width.value = natural + 40
        try await hosted.settle()

        var samples: [Sample] = []
        for (index, value) in widths.enumerated() {
            samples.append(try await Self.step("tabs-width", index, value, in: hosted) { width.value = value })
        }

        try await hosted.settle()
        let row = try #require(Self.scrollView(in: hosted.host, horizontal: true))
        let end = max(0, (row.documentView?.frame.width ?? 0) - row.contentSize.width)
        Swift.print("BENCH-INFO\t\(Self.variant)\ttabs\tscrolls \(Int(end)) pt")
        for index in 0..<30 {
            let offset = end * CGFloat(index + 1) / 30
            samples.append(try await Self.step("tabs-scroll", index, offset, in: hosted) {
                row.contentView.scroll(to: CGPoint(x: offset, y: 0))
                row.reflectScrolledClipView(row.contentView)
            })
        }
        Self.print(samples)
    }
}

#endif
