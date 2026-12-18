// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

#if DEBUG && os(iOS)
import UIKit

/// What VoiceOver can reach in the window, as UIKit's accessibility
/// containers expose it (XCUITest's tree lists views hidden from VoiceOver
/// too): for the step-back prototype, `--a11y-dump <folder>` in a Debug
/// build writes it there as the sidebar steps back and comes forward.
@MainActor
enum AccessibilityDump {
    static var folder: String? {
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: "--a11y-dump"), index + 1 < arguments.count else { return nil }
        return arguments[index + 1]
    }

    /// Writes the elements VoiceOver reaches, a second from now (once an
    /// animation is done), to `name`.txt in the folder.
    static func dump(_ name: String) {
        guard let folder else { return }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.2))
            guard let window = UIApplication.shared.connectedScenes
                .compactMap({ ($0 as? UIWindowScene)?.keyWindow }).first else { return }
            var lines: [String] = []
            walk(window, into: &lines)
            let path = (folder as NSString).appendingPathComponent("\(name).txt")
            try? lines.joined(separator: "\n").write(toFile: path, atomically: true, encoding: .utf8)
        }
    }

    private static func walk(_ object: NSObject, into lines: inout [String]) {
        if object.accessibilityElementsHidden { return }
        if let view = object as? UIView, view.isHidden || view.alpha < 0.01 { return }
        if object.isAccessibilityElement {
            let frame = object.accessibilityFrame
            let parts = [object.accessibilityLabel, object.accessibilityValue, object.accessibilityHint].map { $0 ?? "" }
            lines.append("\(parts[0]) | \(parts[1]) | \(parts[2]) | x \(Int(frame.minX)) w \(Int(frame.width)) y \(Int(frame.minY)) h \(Int(frame.height))")
            return
        }
        var children: [NSObject] = []
        if let elements = object.accessibilityElements as? [NSObject] {
            children = elements
        } else {
            let count = object.accessibilityElementCount()
            if count > 0, count != NSNotFound {
                children = (0..<count).compactMap { object.accessibilityElement(at: $0) as? NSObject }
            } else if let view = object as? UIView {
                children = view.subviews
            }
        }
        for child in children { walk(child, into: &lines) }
    }
}
#endif
