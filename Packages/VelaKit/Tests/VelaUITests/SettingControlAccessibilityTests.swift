// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppKit
import SwiftUI
import Testing
@testable import VelaUI

/// What VoiceOver reads for Settings → Advanced's controls. The Mac
/// accessibility audit found a menu read as "Appearance: Switching,
/// Appearance: Switching": a Picker's title is already its label, and an
/// .accessibilityLabel on top of it was read as well.
@MainActor
@Suite("Setting control labels", .serialized)
struct SettingControlAccessibilityTests {
    private struct Element {
        let object: AnyObject
        var label: String? { object.accessibilityLabel?() ?? nil }
        var role: NSAccessibility.Role? { object.accessibilityRole?() ?? nil }
        var children: [Element] { ((object.accessibilityChildren?() ?? nil) ?? []).map { Element(object: $0 as AnyObject) } }
        var all: [Element] { [self] + children.flatMap(\.all) }
    }

    /// The elements VoiceOver finds in `view`, with SwiftUI's accessibility
    /// on as an assistive app turns it on.
    private func elements(of view: some View, until found: ([Element]) -> Bool) async throws -> [Element] {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 360, height: 160), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: view.frame(width: 360, height: 160))
        window.orderBack(nil)
        defer { window.close() }
        let enhancedInterface = NSSelectorFromString("accessibilitySetEnhancedUserInterfaceAttribute:")
        NSApp.perform(enhancedInterface, with: NSNumber(value: true))
        defer { NSApp.perform(enhancedInterface, with: NSNumber(value: false)) }
        var all: [Element] = []
        for _ in 0..<40 {
            all = Element(object: window).all
            if found(all) { break }
            try await Task.sleep(for: .milliseconds(50))
        }
        return all
    }

    @Test func aChoiceMenuReadsItsTitleOnce() async throws {
        let control = EnumSettingControl(title: "Appearance: Switching", current: "fixed", options: ["fixed", "system", "sun"]) { _ in }
        let all = try await elements(of: control) { $0.contains { $0.role == .popUpButton } }
        let menu = try #require(all.first { $0.role == .popUpButton }, "\(all.map { "\($0.role?.rawValue ?? "-") \($0.label ?? "-")" })")
        #expect(menu.label == "Appearance: Switching")
    }

    @Test func aHiddenTitleSegmentedPickerReadsItsTitle() async throws {
        // As the Theme Editor's Dark/Light switch is built.
        let picker = Picker("Theme type", selection: .constant(0)) {
            Text("Dark").tag(0)
            Text("Light").tag(1)
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        let all = try await elements(of: picker) { $0.contains { $0.label == "Theme type" } }
        #expect(all.contains { $0.label == "Theme type" }, "\(all.map { "\($0.role?.rawValue ?? "-") \($0.label ?? "-")" })")
        #expect(!all.contains { ($0.label ?? "").contains("Theme type, Theme type") })
    }
}
