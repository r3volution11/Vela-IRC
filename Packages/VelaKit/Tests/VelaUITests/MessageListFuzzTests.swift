// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppKit
import SwiftUI
import Testing
@testable import VelaCore
import VelaIntelligence
import VelaMedia
import VelaStore
import VelaTheme
@testable import VelaUI

/// The real message list (`ChatColumnView`), driven every way a reader
/// drives it, as fast as it goes: new lines and bursts, sends, the window
/// resized, Page Up and Down, Home and End, messages picked with the arrow
/// keys, the unread marker moved, jumps to a line, the message box growing
/// and emptied, the typing line, the reply bar and switching channels, in a
/// long channel where one-line messages sit between video players and long
/// messages. 45 seconds for each of four presets.
///
/// It finds freezes, not wrong results: on macOS 26 SwiftUI's lazy stack
/// could lock up the main thread for good (`MessageListView`'s
/// `sizeChangeAnchor`). A run that freezes stops logging and never ends.
/// `scripts/fuzz-message-list.sh` runs it over and over with a watchdog and
/// samples a run that stops; run that on macOS 26 (a VM) after changing how
/// the list scrolls.
///
/// Opt-in, as it takes three minutes: `VELA_LIST_FUZZ=1`. And:
/// - `VELA_LIST_FUZZ_SECONDS`: seconds per preset (45).
/// - `VELA_LIST_FUZZ_PAUSE`: the longest pause between steps, in ms (60).
/// - `VELA_LIST_FUZZ_ONLY`: only these kinds of step, comma-separated (see
///   `fuzz`). `0,1,2,3,4,5,10,11,12,13`, the list changing size and nothing
///   else, with a pause of 20, froze macOS 26 most often.
/// - `VELA_LIST_FUZZ_SCROLLING=1`: the reader scrolls too (kind 16). Swipes
///   and the mouse wheel scroll only a window on screen, which
///   `VELA_LIST_FUZZ_ONSCREEN=1` puts at the bottom left of the main
///   display: in a VM, never on your own screen.
/// - `VELA_LIST_FUZZ_HISTORY=1`: older history arrives above too (kind 17),
///   while the list keeps what's on screen in place.
/// - `VELA_LIST_FUZZ_LONGEST`: the longest message, in sentences (30).
/// - `VELA_LIST_FUZZ_PRESETS`: only these presets, comma-separated
///   (`focus,classic,tabbed,modern`), to run one over and over.
/// - `VELA_LIST_FUZZ_SIZES=1` (or `live`): the window sizes on, in
///   Columns, and live drags of the window's width across Columns' line
///   and back (kind 22), each restyling the messages as it crosses, once a
///   drag, and settling as it's let go (`WindowSizes`).
/// - Tiles (kinds 18–21, while tiling is on: Vela Dev's tests): tiles split
///   and closed beside the fuzzed channel's, dividers dragged (every frame
///   for a moment, then let go), the active tile, the arrangement and the
///   tiles' places changed, and the window made too small for them (they
///   fold) and big again. `VELA_LIST_FUZZ_TILES=0` leaves them out.
///
/// Each step goes to standard error as `FUZZ <time> op <n> kind <kind>`,
/// and a run that ends during a seed says how (`FuzzEndReport`).
@MainActor
@Suite("Message list fuzz", .serialized, .enabled(if: ProcessInfo.processInfo.environment["VELA_LIST_FUZZ"] == "1"))
struct MessageListFuzzTests {
    private static let environment = ProcessInfo.processInfo.environment
    private static let seconds = Double(environment["VELA_LIST_FUZZ_SECONDS"] ?? "") ?? 45
    private static let pause = Int(environment["VELA_LIST_FUZZ_PAUSE"] ?? "") ?? 60
    private static let only = environment["VELA_LIST_FUZZ_ONLY"].map { $0.split(separator: ",").compactMap { Int($0) } }
    private static let scrolls = environment["VELA_LIST_FUZZ_SCROLLING"] == "1"
    private static let history = environment["VELA_LIST_FUZZ_HISTORY"] == "1"
    /// The longest message, in times the 60-character sentence (30: far
    /// past what one IRC line holds, about 7).
    private static let longest = max(1, Int(environment["VELA_LIST_FUZZ_LONGEST"] ?? "") ?? 30)
    private static let onScreen = environment["VELA_LIST_FUZZ_ONSCREEN"] == "1"
    private static let presets = environment["VELA_LIST_FUZZ_PRESETS"].map { $0.split(separator: ",").map(String.init) }
    private static let tiles = TilingFeature.isEnabled && environment["VELA_LIST_FUZZ_TILES"] != "0"
    private static let sizes = environment["VELA_LIST_FUZZ_SIZES"].flatMap { $0 == "1" || $0 == "live" ? $0 : nil }

    private static var lineNumber = 0

    private static func log(_ text: String) {
        let time = String(format: "%.3f", Date().timeIntervalSince1970.truncatingRemainder(dividingBy: 10_000))
        FileHandle.standardError.write(Data("FUZZ \(time) \(text)\n".utf8))
    }

    private static func findAll(in view: NSView, where matches: (NSView) -> Bool) -> [NSView] {
        (matches(view) ? [view] : []) + view.subviews.flatMap { findAll(in: $0, where: matches) }
    }

    private static func line(_ nick: String, _ text: String, at time: Date, isHistory: Bool, highlight: Bool = false) -> ChatLine {
        lineNumber += 1
        return ChatLine(msgid: "fuzz-\(lineNumber)", time: time, kind: .message, nick: nick, userHost: "\(nick)@x", text: text, isHighlight: highlight, isHistory: isHistory)
    }

    /// Mostly one-liners; a video every 9 lines, and long messages.
    private static func text(_ index: Int) -> String {
        if index % 9 == 0 { return "watch this https://www.youtube.com/watch?v=aqz-KE-bpKQ&t=\(index)" }
        if index % 7 == 2 {
            return String(repeating: "a long message that wraps over several lines, number \(index), ", count: 1 + (index * 7919) % longest)
        }
        return "message number \(index)"
    }

    private static func key(_ code: Int, _ keyCode: UInt16, in window: NSWindow) {
        let characters = String(Character(UnicodeScalar(UInt32(code))!))
        guard let event = NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: .function, timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: window.windowNumber, context: nil, characters: characters, charactersIgnoringModifiers: characters,
            isARepeat: false, keyCode: keyCode
        ) else { return }
        window.sendEvent(event)
    }

    private static func listScrollView(in host: NSView) -> NSScrollView? {
        findAll(in: host) { $0 is ListScrollViewProbe.ProbeView }.first?.enclosingScrollView
    }

    /// Scroll-wheel events over the middle of the list: a trackpad swipe
    /// (began, changed and ended phases, as `ScrollBenchmark` sends them)
    /// or mouse-wheel lines.
    private static func wheel(in window: NSWindow, host: NSView, distance: Double, events count: Int, trackpad: Bool) async {
        guard let list = listScrollView(in: host) else { return }
        // A trackpad's gesture needs the window on a screen there: off every
        // screen, as the fuzz's window is unless VELA_LIST_FUZZ_ONSCREEN=1,
        // macOS 26 throws as the gesture begins ("Can't resume an
        // NSScrollingConcurrentVBLMonitor with nil screen") and the test
        // process ends, which no person's scrolling can do. There the wheel
        // turns instead.
        var trackpad = trackpad
        if #unavailable(macOS 27), window.screen == nil { trackpad = false }
        let inWindow = list.convert(CGPoint(x: list.bounds.midX, y: list.bounds.midY), to: nil)
        // An event made this way belongs to no window: its location on
        // screen, flipped, is its location in the window.
        let location = CGPoint(x: inWindow.x, y: (NSScreen.screens.first?.frame.maxY ?? 0) - inWindow.y)
        var carry = 0.0
        for index in 0...count {
            let event: CGEvent?
            if trackpad {
                let exact = (index == count ? 0 : distance / Double(count)) + carry
                let whole = exact.rounded(.towardZero)
                carry = exact - whole
                event = CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 1, wheel1: Int32(whole), wheel2: 0, wheel3: 0)
                event?.setIntegerValueField(.scrollWheelEventIsContinuous, value: 1)
                event?.setIntegerValueField(.scrollWheelEventScrollPhase, value: index == 0 ? 1 : index == count ? 4 : 2)
            } else {
                guard index < count else { break }
                event = CGEvent(scrollWheelEvent2Source: nil, units: .line, wheelCount: 1, wheel1: Int32(max(-10, min(10, distance / 40))), wheel2: 0, wheel3: 0)
            }
            guard let event else { return }
            event.location = location
            guard let nsEvent = NSEvent(cgEvent: event) else { return }
            window.sendEvent(nsEvent)
            try? await Task.sleep(for: .milliseconds(trackpad ? 8 : 16))
        }
    }

    /// The scroll bar's knob dragged: the clip view scrolled step by step.
    private static func drag(host: NSView, distance: Double, steps: Int) async {
        guard let list = listScrollView(in: host), let document = list.documentView else { return }
        let clip = list.contentView
        let from = clip.bounds.minY
        for step in 1...steps {
            let maxY = max(0, document.frame.height - clip.bounds.height)
            clip.scroll(to: NSPoint(x: clip.bounds.minX, y: max(0, min(maxY, from - distance * Double(step) / Double(steps)))))
            list.reflectScrolledClipView(clip)
            try? await Task.sleep(for: .milliseconds(16))
        }
    }

    @Test(arguments: [(2, "focus"), (3, "classic"), (4, "tabbed"), (5, "modern")])
    func fuzz(_ seed: Int, _ preset: String) async throws {
        if let presets = Self.presets, !presets.contains(preset) { return }
        var rng = SystemRandomNumberGenerator()
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("VelaListFuzz-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let app = AppModel(
            settings: SettingsStore(fileURL: root.appendingPathComponent("settings.json")),
            networkStore: NetworkConfigStore(fileURL: root.appendingPathComponent("networks.json")),
            database: nil,
            isDemo: true
        )
        DemoContent.populate(app)
        app.settings.apply(SettingsPreset.all.first { $0.id == preset } ?? .tabbed)
        // Video thumbnails are never fetched; the players keep their size.
        app.settings[.mediaSiteRules] = ["ytimg.com": .string("block")]
        app.settings[.mediaShowLinkCards] = false
        app.settings[.chatScrollbackInMemory] = 500
        // No spelling, grammar or correction bubbles in the message boxes,
        // where the steps leave bits of words: AppKit's spelling guesses
        // come up after a pause (`NSCorrectionPanel`), and showing them
        // posts an event, which stops the main thread's run loop so the
        // event loop takes it. Vela's event loop carries on; the test
        // runner's main thread runs a bare `CFRunLoopRun()` and exits with
        // 0 when it returns, which ended about one run in ten on macOS 26,
        // quietly (#64).
        app.settings[.inputSpellCheck] = false
        app.settings[.inputGrammarCheck] = false
        app.settings[.inputAutocorrect] = .off
        app.settings[.inputTextReplacements] = .off
        app.settings[.inputWritingTools] = false
        // The window sizes' trial: Columns, which Vela switches by size.
        if Self.sizes != nil { app.settings[.chatLayout] = .columns }
        let session = try #require(app.sessions.first)
        let buffer = session.ensureBuffer(name: "##fuzz", kind: .channel, persist: false)
        buffer.isJoined = true
        let count = 450
        let start = Date().addingTimeInterval(-Double(count + 10) * 30)
        buffer.insertSorted((0..<count).map {
            Self.line(["ann", "bob", "cy", "dee"][$0 % 4], Self.text($0), at: start.addingTimeInterval(Double($0) * 30), isHistory: true)
        })
        app.select(buffer)
        let uiState = Self.sizes == nil ? UIState() : UIState(windowSizes: WindowSizes(isActive: true))
        let view = ChatColumnView()
            .velaEnvironment(
                app: app,
                themeStore: ThemeStore(userThemesDirectory: root.appendingPathComponent("Themes")),
                uiState: uiState,
                services: SceneServices(intelligence: .demo()),
                isPrimary: false
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        let host = NSHostingView(rootView: view)
        host.sizingOptions = []
        let origin = Self.onScreen ? CGPoint(x: 20, y: 20) : CGPoint(x: -9000, y: -9000)
        let window = NSWindow(contentRect: CGRect(origin: origin, size: CGSize(width: 900, height: 640)), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        window.orderFrontRegardless()
        defer {
            window.orderOut(nil)
            window.contentView = nil
        }
        try await Task.sleep(for: .milliseconds(600))
        func composer() -> ComposerNSTextView? { Self.findAll(in: host) { $0 is ComposerNSTextView }.first as? ComposerNSTextView }
        let kinds = (Self.only ?? Array(0..<16) + (Self.scrolls ? [16] : []) + (Self.history ? [17] : []) + (Self.tiles ? [18, 19, 20, 21] : [])
            + (Self.sizes != nil ? [22, 22] : []))
            .filter { Self.tiles || $0 < 18 || ($0 == 22 && Self.sizes != nil) }
        app.tileLimit = Self.tiles ? 4 : 1
        let others = ["#vela", "#swift", "marisol", "#vela-offtopic"].compactMap { session.buffer(named: $0) }
        let began = Date()
        var ops = 0
        var index = count
        FuzzEndReport.install()
        FuzzEndReport.seed = Int32(seed)
        defer { FuzzEndReport.seed = 0 }
        Self.log("start seed \(seed) \(preset)")
        while Date().timeIntervalSince(began) < Self.seconds {
            ops += 1
            let op = kinds.randomElement(using: &rng)!
            Self.log("op \(ops) kind \(op) lines \(buffer.lines.count) frame \(window.frame.size)")
            switch op {
            case 0, 1:
                // A line from someone else; every fifth a mention.
                index += 1
                session.add(Self.line(["eve", "fay"][index % 2], Self.text(index), at: Date(), isHistory: false, highlight: index % 5 == 0), to: buffer)
            case 2:
                // A burst.
                for _ in 0..<Int.random(in: 5...40, using: &rng) {
                    index += 1
                    session.add(Self.line("gus", Self.text(index), at: Date(), isHistory: false), to: buffer)
                }
            case 3:
                // A message sent, one line or two.
                if let composer = composer() {
                    window.makeFirstResponder(composer)
                    composer.insertText("sent \(ops)", replacementRange: composer.selectedRange())
                    if Bool.random(using: &rng) {
                        composer.insertNewlineIgnoringFieldEditor(nil)
                        composer.insertText("more", replacementRange: composer.selectedRange())
                    }
                    composer.doCommand(by: #selector(NSResponder.insertNewline(_:)))
                }
            case 4:
                var frame = window.frame
                frame.size.width = [883, 900, 917, 760].randomElement(using: &rng)!
                window.setFrame(frame, display: false)
            case 5:
                var frame = window.frame
                frame.size.height = [640, 575, 520, 700].randomElement(using: &rng)!
                window.setFrame(frame, display: false)
            case 6:
                // Page Up, Page Down, Home or End in the message box.
                if let composer = composer() { window.makeFirstResponder(composer) }
                let keys: [(Int, UInt16)] = [(NSPageUpFunctionKey, 116), (NSPageDownFunctionKey, 121), (NSHomeFunctionKey, 115), (NSEndFunctionKey, 119)]
                let (code, keyCode) = keys.randomElement(using: &rng)!
                Self.key(code, keyCode, in: window)
            case 7:
                // Messages picked with the arrow keys.
                uiState.focus(.messages)
                for _ in 0..<Int.random(in: 1...8, using: &rng) {
                    Self.key(Bool.random(using: &rng) ? NSUpArrowFunctionKey : NSDownArrowFunctionKey, Bool.random(using: &rng) ? 126 : 125, in: window)
                }
            case 8:
                buffer.unreadMarkerAfter = Bool.random(using: &rng) ? nil : buffer.lines.randomElement(using: &rng)?.time.addingTimeInterval(-1)
            case 9:
                // A jump to a line (a search result, a reply's quote).
                uiState.scrollTarget = buffer.lines.randomElement(using: &rng)?.id
            case 10:
                // The message box growing.
                if let composer = composer() {
                    window.makeFirstResponder(composer)
                    for _ in 0..<Int.random(in: 1...4, using: &rng) { composer.insertNewlineIgnoringFieldEditor(nil) }
                    composer.insertText("x", replacementRange: composer.selectedRange())
                }
            case 11:
                if let composer = composer() {
                    composer.string = ""
                    composer.didChangeText()
                }
            case 12:
                buffer.updateTyping(nick: "gus", state: Bool.random(using: &rng) ? .active : .done)
            case 13:
                uiState.replyTargets[buffer.id] = Bool.random(using: &rng) ? buffer.lines.last : nil
            case 14:
                if let other = session.buffer(named: "#vela") {
                    app.select(other)
                    try await Task.sleep(for: .milliseconds(Int.random(in: 0...100, using: &rng)))
                    app.select(buffer)
                }
            case 17:
                // Older history arrives above, as when the reader scrolls
                // to the top (`MessageListView.loadOlderHistory`).
                buffer.isLoadingHistory = true
                try await Task.sleep(for: .milliseconds(Int.random(in: 0...150, using: &rng)))
                let first = buffer.lines.first?.time ?? Date()
                // Not trimmed like new lines: kept to about as many.
                let older = buffer.lines.count < 800 ? Int.random(in: 10...60, using: &rng) : 0
                buffer.insertSorted((0..<older).map { step in
                    index += 1
                    return Self.line("old", Self.text(index), at: first.addingTimeInterval(-Double(step + 1)), isHistory: true)
                })
                try await Task.sleep(for: .milliseconds(Int.random(in: 0...150, using: &rng)))
                buffer.isLoadingHistory = false
            case 18:
                // A tile split beside one, or one closed (never the fuzzed
                // channel's).
                let tiles = app.screenTiles
                if tiles.count > 1, Bool.random(using: &rng), let victim = tiles.filter({ $0.bufferID != buffer.id }).randomElement(using: &rng) {
                    app.closeTile(victim.id)
                } else if let other = others.filter({ !app.isTiled($0.id) }).randomElement(using: &rng) {
                    app.split(TileEdge.allCases.randomElement(using: &rng)!, showing: other, beside: tiles.randomElement(using: &rng)?.id)
                }
            case 19:
                // A divider dragged for a moment, then let go.
                if case .split(let split)? = app.tileGroup?.layout.root {
                    let start = split.fractions
                    for frame in 0..<Int.random(in: 2...20, using: &rng) {
                        var fractions = start
                        let swing = 0.12 * sin(Double(frame) / 3)
                        fractions[0] += swing
                        fractions[1] -= swing
                        uiState.tileFractions.fractions = [[]: fractions]
                        try await Task.sleep(for: .milliseconds(16))
                    }
                    let final = uiState.tileFractions.fractions[[]] ?? start
                    uiState.tileFractions.fractions = [:]
                    app.setTileFractions(final, at: [], minimum: 0.15)
                }
            case 20:
                // Another tile active, a new arrangement, or two swapped.
                let tiles = app.screenTiles
                switch Int.random(in: 0..<3, using: &rng) {
                case 0: if let tile = tiles.randomElement(using: &rng) { app.activateTile(tile.id) }
                case 1: app.arrangeTiles(TileArrangement.allCases.randomElement(using: &rng)!)
                default: if tiles.count > 1 { app.swapTiles(tiles[0].id, tiles[tiles.count - 1].id) }
                }
                if !app.isTiled(buffer.id), app.tileGroup != nil { app.untile() }
            case 21:
                // Too small for the tiles (they fold), or big again.
                var frame = window.frame
                frame.size = Bool.random(using: &rng) ? CGSize(width: 560, height: 420) : CGSize(width: 900, height: 640)
                window.setFrame(frame, display: false)
            case 22:
                // A live drag of the window's width, as by its edge: across
                // Columns' line (and the Narrow one) and back, a few points
                // a frame, now and then held still a moment.
                let sizes = uiState.windowSizes
                sizes.beginLive(.windowResize)
                let from = window.frame.width
                let to = Double([420, 480, 540, 600, 700, 900, 980].randomElement(using: &rng)!)
                let frames = Int.random(in: 4...60, using: &rng)
                for step in 1...frames {
                    var frame = window.frame
                    frame.size.width = (from + (to - from) * Double(step) / Double(frames)).rounded()
                    window.setFrame(frame, display: true)
                    try await Task.sleep(for: .milliseconds(Int.random(in: 0...5, using: &rng) == 0 ? 120 : 16))
                }
                sizes.endLive(.windowResize)
                Self.log("sizes commits \(sizes.commitID) shown \(sizes.shownLayout(in: app.activeTileID, settings: app.settings)?.rawValue ?? "none") at \(Int(window.frame.width))")
            case 16:
                // The reader scrolls, mostly up.
                let distance = Double(Int.random(in: 40...1600, using: &rng)) * (Int.random(in: 0..<3, using: &rng) == 0 ? -1 : 1)
                switch Int.random(in: 0..<3, using: &rng) {
                case 0: await Self.wheel(in: window, host: host, distance: distance, events: Int.random(in: 4...30, using: &rng), trackpad: true)
                case 1: await Self.wheel(in: window, host: host, distance: distance, events: Int.random(in: 1...8, using: &rng), trackpad: false)
                default: await Self.drag(host: host, distance: distance, steps: Int.random(in: 1...12, using: &rng))
                }
            default:
                host.layoutSubtreeIfNeeded()
            }
            try await Task.sleep(for: .milliseconds(Int.random(in: 0...Self.pause, using: &rng)))
        }
        Self.log("done seed \(seed) ops \(ops)")
    }
}

/// Says, on standard error, how a fuzz run ended while a seed was under
/// way, so `scripts/fuzz-message-list.sh` can tell why a run stopped early
/// (#64): `exit()` called, with the stack that called it; AppKit
/// terminating, with the stack that asked; or a signal that can be caught.
/// SIGKILL can't be: the script reads the status the process ended with.
nonisolated enum FuzzEndReport {
    /// The seed under way, or 0 between seeds.
    nonisolated(unsafe) static var seed: Int32 = 0
    nonisolated(unsafe) private static var installed = false

    /// The signals that end a process quietly, without a crash report.
    private static let signals = [SIGTERM, SIGHUP, SIGINT, SIGQUIT, SIGPIPE, SIGALRM, SIGUSR1, SIGUSR2, SIGXCPU, SIGXFSZ, SIGVTALRM, SIGPROF]

    /// Nonisolated, as everything here is: `exit()` can be called on any
    /// thread (Swift Testing calls it off the main one once the run is
    /// over), and a main-actor callback would trap there.
    static func install() {
        guard !installed else { return }
        installed = true
        atexit(exited)
        NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: nil) { _ in
            FileHandle.standardError.write(Data("FUZZ ended: AppKit terminating during seed \(seed)\n\(Thread.callStackSymbols.joined(separator: "\n"))\n".utf8))
        }
        for number in signals {
            // Only where the signal would end the process: one the test
            // runner ignores or handles stays as it was.
            let previous = signal(number, caught)
            if previous != nil { signal(number, previous) }
        }
    }

    /// `exit()` called during a seed: by whom. From
    /// `swift_task_asyncMainDrainQueue`, the main run loop stopped: the
    /// test runner's main thread runs it (`CFRunLoopRun`) and exits with 0
    /// as soon as it returns.
    private static let exited: @convention(c) () -> Void = {
        guard seed != 0 else { return }
        let stack = Thread.callStackSymbols
        let why = stack.contains { $0.contains("asyncMainDrainQueue") } ? ", as the main run loop stopped" : ""
        FileHandle.standardError.write(Data("FUZZ ended: exit() called during seed \(seed)\(why)\n\(stack.joined(separator: "\n"))\n".utf8))
    }

    /// Writes which signal came (with nothing a signal handler can't
    /// call), then lets it end the process as it would have.
    private static let caught: @convention(c) (Int32) -> Void = { number in
        let text: StaticString = switch number {
        case SIGTERM: "FUZZ ended: signal SIGTERM\n"
        case SIGHUP: "FUZZ ended: signal SIGHUP\n"
        case SIGINT: "FUZZ ended: signal SIGINT\n"
        case SIGQUIT: "FUZZ ended: signal SIGQUIT\n"
        case SIGPIPE: "FUZZ ended: signal SIGPIPE\n"
        case SIGALRM: "FUZZ ended: signal SIGALRM\n"
        case SIGUSR1: "FUZZ ended: signal SIGUSR1\n"
        case SIGUSR2: "FUZZ ended: signal SIGUSR2\n"
        case SIGXCPU: "FUZZ ended: signal SIGXCPU\n"
        case SIGXFSZ: "FUZZ ended: signal SIGXFSZ\n"
        case SIGVTALRM: "FUZZ ended: signal SIGVTALRM\n"
        case SIGPROF: "FUZZ ended: signal SIGPROF\n"
        default: "FUZZ ended: a signal\n"
        }
        _ = write(2, text.utf8Start, text.utf8CodeUnitCount)
        signal(number, SIG_DFL)
        raise(number)
    }
}
