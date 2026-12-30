// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing

/// Every sheet takes the keys from what's behind it on iPhone and iPad
/// (`takesKeysFromBehind()`), and gives them back as it closes.
///
/// UIKit leaves a keyboard's keys where they were as a sheet comes over the
/// window: in the message box, or the sidebar, the messages or the member
/// list, outside the sheet's responder chain. Then none of the sheet's own
/// shortcuts reached it: Esc didn't close a Recap or Find Channels, and ↑
/// and ↓ moved the selection behind it. Settings had the fix first (#207);
/// this holds it for every sheet, Settings' own included, since a sheet
/// added later would have the bug again. Pressing the keys in the real
/// app is `SheetKeysTests`, in the iOS UI tests.
@Suite("Sheets take the keys")
struct SheetKeysSourceTests {
    /// The content of each `.sheet(…)` or `.fullScreenCover(…)` in VelaUI,
    /// its trailing closure, has `.takesKeysFromBehind()`, or is a view
    /// that applies it itself, or is the system's own.
    @Test func everySheetTakesTheKeysFromBehind() throws {
        let sources = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Sources/VelaUI")
        // Views that take the keys themselves, and the system's Mail,
        // whose own controller does.
        let takeThemThemselves = ["MobileSettingsView()", "MailComposeView("]
        var sheets = 0
        let files = FileManager.default.enumerator(at: sources, includingPropertiesForKeys: nil)
        while let file = files?.nextObject() as? URL {
            guard file.pathExtension == "swift" else { continue }
            let lines = try String(contentsOf: file, encoding: .utf8)
                .components(separatedBy: .newlines)
                .map { line in
                    // Code only: a comment's braces and words don't count.
                    let code = line.range(of: "//").map { String(line[..<$0.lowerBound]) } ?? line
                    return code.trimmingCharacters(in: .whitespaces)
                }
            for (index, line) in lines.enumerated() where line.hasPrefix(".sheet(") || line.hasPrefix(".fullScreenCover(") {
                sheets += 1
                let content = Self.trailingClosure(in: lines, from: index)
                let takesKeys = content.contains { line in
                    line.contains(".takesKeysFromBehind()") || takeThemThemselves.contains { line.hasPrefix($0) }
                }
                #expect(takesKeys, "\(file.lastPathComponent):\(index + 1): a sheet without .takesKeysFromBehind()")
            }
        }
        #expect(sheets >= 20, "the scan found the sheets it's about")
        let settings = try String(contentsOf: sources.appendingPathComponent("Mobile/MobileSettingsView.swift"), encoding: .utf8)
        #expect(settings.contains(".takesKeysFromBehind()"), "Settings takes the keys itself")
    }

    /// The lines of the trailing closure of the call that starts at
    /// `start`: from the first `{` after its arguments (the closures in
    /// them, such as a `Binding`'s, are skipped) to the `}` that closes it.
    private static func trailingClosure(in lines: [String], from start: Int) -> ArraySlice<String> {
        var parentheses = 0
        var braces = 0
        var opened = false
        for index in start..<lines.count {
            for character in lines[index] {
                if opened {
                    if character == "{" { braces += 1 }
                    if character == "}" { braces -= 1 }
                    if braces == 0 { return lines[start...index] }
                } else if character == "(" {
                    parentheses += 1
                } else if character == ")" {
                    parentheses -= 1
                } else if character == "{", parentheses == 0 {
                    opened = true
                    braces = 1
                }
            }
        }
        return lines[start...]
    }
}
