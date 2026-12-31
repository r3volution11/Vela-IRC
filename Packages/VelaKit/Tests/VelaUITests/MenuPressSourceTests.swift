// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing
@testable import VelaUI

/// Every menu SwiftUI draws itself on the Mac has `pressOpensMenu`, so
/// Press opens it on macOS 26 (#204, #212).
///
/// A `Menu` with `.menuStyle(.button)` and `.buttonStyle(.plain)`, or a
/// button style of Vela's own, is drawn by SwiftUI rather than AppKit. On
/// macOS 26 it then has Show Menu as its only accessibility action: Press
/// reports success and opens nothing, so whatever presses rather than shows
/// a menu can't open it. `pressOpensMenu(identifier:)` and
/// `pressOpensMenu(uniqueIdentifier:)` give it a Press there. CI's Mac runs
/// macOS 27, where SwiftUI's own Press opens such a menu, so a hosted test
/// there can't see a menu that lacks it. This reads the sources instead.
///
/// It sees the styles in the menu's own modifiers, not one an enclosing
/// view sets for everything in it. With no button style of its own, or
/// AppKit's (`.borderless`, `.bordered`), the menu is AppKit's pull-down
/// button, which has Press on 26 too. iPhone and iPad have Press either
/// way, so menus only they show (inside `#if os(iOS)`) aren't counted.
@Suite("Menus Press opens, in the sources")
struct MenuPressSourceTests {
    @Test func everyMenuSwiftUIDrawsHasPressOpensMenu() throws {
        let repository = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent()
        let folders = ["Packages/VelaKit/Sources", "Vela", "Vela-iOS", "Vela-AppStore"].map { repository.appendingPathComponent($0) }
        var menus = 0
        for folder in folders {
            let files = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: nil)
            while let file = files?.nextObject() as? URL {
                guard file.pathExtension == "swift", file.lastPathComponent != "MenuPress.swift" else { continue }
                let lines = try String(contentsOf: file, encoding: .utf8)
                    .components(separatedBy: .newlines)
                    .map { $0.trimmingCharacters(in: .whitespaces) }
                let iOSOnly = Self.iOSOnlyLines(lines)
                for (index, line) in lines.enumerated() where line.hasPrefix(".menuStyle(.button)") && !iOSOnly[index] {
                    let chain = Self.modifiers(around: index, in: lines)
                    guard chain.contains(where: Self.isDrawnBySwiftUI) else { continue }
                    menus += 1
                    #expect(
                        chain.contains { $0.hasPrefix(".pressOpensMenu(") },
                        "\(file.lastPathComponent):\(index + 1): a menu SwiftUI draws, with no .pressOpensMenu(identifier:) or (uniqueIdentifier:): Press won't open it on macOS 26"
                    )
                }
            }
        }
        #expect(menus >= 10, "the scan found the menus it's about")
    }

    /// A button style that has SwiftUI draw the menu: `.plain`, or one of
    /// Vela's own (a type's name).
    private static func isDrawnBySwiftUI(_ line: String) -> Bool {
        guard line.hasPrefix(".buttonStyle(") else { return false }
        let style = line.dropFirst(".buttonStyle(".count)
        return style.hasPrefix(".plain") || style.first?.isUppercase == true
    }

    /// The modifiers of the view whose modifier line is at `index`: the
    /// lines before it back to the view's closing brace, and after it
    /// while they're modifiers, comments, `#if` lines, or the inside of a
    /// modifier's closure.
    private static func modifiers(around index: Int, in lines: [String]) -> [String] {
        func continues(_ line: String) -> Bool {
            line.hasPrefix(".") || line.hasPrefix("#") || line.hasPrefix("//")
        }
        var chain = [lines[index]]
        var before = index - 1
        while before >= 0, continues(lines[before]) {
            chain.append(lines[before])
            before -= 1
        }
        var depth = 0
        for line in lines[(index + 1)...] {
            guard depth > 0 || continues(line) else { break }
            chain.append(line)
            depth += line.filter { $0 == "{" }.count - line.filter { $0 == "}" }.count
        }
        return chain
    }

    /// Which lines only iPhone and iPad compile: inside `#if os(iOS)`
    /// (before its `#else`).
    private static func iOSOnlyLines(_ lines: [String]) -> [Bool] {
        var stack: [Bool] = []
        return lines.map { line in
            if line.hasPrefix("#if ") {
                stack.append(line.hasPrefix("#if os(iOS)"))
            } else if line.hasPrefix("#else") || line.hasPrefix("#elseif"), !stack.isEmpty {
                stack[stack.count - 1] = false
            } else if line.hasPrefix("#endif"), !stack.isEmpty {
                stack.removeLast()
            }
            return stack.contains(true)
        }
    }
}
