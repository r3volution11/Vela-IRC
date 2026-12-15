// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

#if DEBUG && os(macOS)
import AppKit
import Foundation
import VelaCore

/// `--live-check <name>`, for Vela Dev in demo mode only: looks at the real
/// main window, at each size in `--live-check-sizes 800x420,1440x900`
/// (points, the window's content), without the focus: draws it to
/// `tmp/LiveCheck-<name>-<W>x<H>.png` in Vela Dev's container (from inside
/// the app, so no screen recording permission), and writes what VoiceOver
/// would go through, in order, and where each message box is, to
/// `tmp/LiveCheck-<name>.txt`. Then Vela Dev quits.
///
///     open -g -n "build/DerivedData/Build/Products/Debug/Vela.app" --args --demo --no-activate --live-check rail --live-check-sizes 800x420
///     open -g "build/DerivedData/Build/Products/Debug/Vela.app"    # shows the window, without the focus
///
/// Not in release builds.
@MainActor
enum WindowLiveCheck {
    static func scheduleIfAsked(app: AppModel) {
        let arguments = ProcessInfo.processInfo.arguments
        guard app.isDemo, let index = arguments.firstIndex(of: "--live-check"), arguments.indices.contains(index + 1) else { return }
        let name = arguments[index + 1]
        let sizes = value(after: "--live-check-sizes", in: arguments).map(parseSizes) ?? [CGSize(width: 1180, height: 760)]
        Task { @MainActor in
            await run(name: name, sizes: sizes)
        }
    }

    private static func run(name: String, sizes: [CGSize]) async {
        var report = ["Live check \(name), \(Date().formatted(date: .numeric, time: .standard))", ""]
        // The window opens when Vela Dev is asked to reopen (open -g).
        var window: NSWindow?
        for _ in 0..<600 {
            window = NSApp.windows.filter { $0.isVisible && $0.contentView != nil && $0.frame.width > 500 }.max { $0.frame.width < $1.frame.width }
            if window != nil { break }
            try? await Task.sleep(for: .milliseconds(100))
        }
        guard let window else {
            write(report + ["no main window: open -g the app again to show it"], name: name)
            NSApp.terminate(nil)
            return
        }
        try? await Task.sleep(for: .seconds(3))
        for size in sizes {
            window.setContentSize(size)
            try? await Task.sleep(for: .seconds(2.5))
            let content = window.contentView!
            content.layoutSubtreeIfNeeded()
            report.append("== \(Int(size.width))×\(Int(size.height)) (content \(Int(content.bounds.width))×\(Int(content.bounds.height)), key: \(window.isKeyWindow), active: \(NSApp.isActive))")
            for composer in findAll(in: content, where: { $0 is ComposerNSTextView }) {
                let frame = composer.convert(composer.bounds, to: nil)
                let label = composer.accessibilityLabel() ?? "?"
                let clipped = frame.minY < 0 || frame.maxY > content.bounds.height
                report.append("message box \(label): y \(Int(frame.minY))…\(Int(frame.maxY)) of \(Int(content.bounds.height))\(clipped ? "  CLIPPED" : "")")
            }
            report.append("VoiceOver, in order:")
            report += accessibilityOutline(of: window).map { "  " + $0 }
            capture(window, to: FileManager.default.temporaryDirectory.appending(path: "LiveCheck-\(name)-\(Int(size.width))x\(Int(size.height)).png"))
        }
        write(report + ["", "done"], name: name)
        NSApp.terminate(nil)
    }

    private static func write(_ lines: [String], name: String) {
        let url = FileManager.default.temporaryDirectory.appending(path: "LiveCheck-\(name).txt")
        try? lines.joined(separator: "\n").write(to: url, atomically: true, encoding: .utf8)
    }

    private static func capture(_ window: NSWindow, to url: URL) {
        guard let view = window.contentView?.superview ?? window.contentView,
              let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: url)
    }

    /// The labeled elements, in the order VoiceOver goes through them, the
    /// tiles' groups and dividers among them (one pass: reading the tree
    /// twice can send SwiftUI's label lookup round in circles).
    private static func accessibilityOutline(of window: NSWindow) -> [String] {
        NSApp.perform(NSSelectorFromString("accessibilitySetEnhancedUserInterfaceAttribute:"), with: NSNumber(value: true))
        var lines: [String] = []
        func visit(_ object: AnyObject, depth: Int) {
            guard lines.count < 600 else { return }
            let element = object as? NSAccessibilityProtocol
            let label = element?.accessibilityLabel() ?? ""
            let role = element?.accessibilityRole()?.rawValue ?? ""
            if !label.isEmpty {
                lines.append(String(repeating: "  ", count: min(depth, 8)) + "\(role) \(label)")
            }
            for child in (object.accessibilityChildren?() ?? nil) ?? [] { visit(child as AnyObject, depth: depth + 1) }
        }
        visit(window, depth: 0)
        return lines
    }

    private static func findAll(in view: NSView, where matches: (NSView) -> Bool) -> [NSView] {
        (matches(view) ? [view] : []) + view.subviews.flatMap { findAll(in: $0, where: matches) }
    }

    private static func value(after flag: String, in arguments: [String]) -> String? {
        guard let index = arguments.firstIndex(of: flag), arguments.indices.contains(index + 1) else { return nil }
        return arguments[index + 1]
    }

    private static func parseSizes(_ text: String) -> [CGSize] {
        text.split(separator: ",").compactMap { part in
            let numbers = part.lowercased().split(separator: "x").compactMap { Double($0) }
            return numbers.count == 2 ? CGSize(width: numbers[0], height: numbers[1]) : nil
        }
    }
}
#endif
