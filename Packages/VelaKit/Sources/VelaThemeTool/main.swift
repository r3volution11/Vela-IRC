// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppKit
import Foundation
import VelaTheme

let usage = """
    Usage: vela-theme-tool <command> [arguments]

    Commands:
      schema                     Print the JSON Schema for theme files
                                 (schemas/vela-theme.schema.json).
      customizations-schema      Print the JSON Schema for settings colorCustomizations.
      tokens                     Print the Markdown token reference (docs/THEMES.md).
      check [theme ...]          Resolve themes (built-in ids/names or file paths;
                                 default: all built-ins) and report typos in the
                                 file (unknown keys and tokens, bad values) and
                                 contrast (high-contrast themes at their own,
                                 higher level), and that links read apart from
                                 the text. A built-in theme's pair kept as
                                 designed (ThemeAudit.asDesigned) is a warning.
                                 Exits 1 if a check fails, a value is unusable
                                 or the as-designed list has a problem. Add
                                 --verbose to list passes.
      changes <ref | folder>     List the colors each built-in theme changed
                                 since an earlier version (a git ref such as
                                 v2.0, or a folder of theme files), flagging
                                 any whose lightness moved more than a subtle
                                 contrast fix may (0.035 in OKLab). Exits 1 if
                                 one did. Add --verbose to list every change.
      import <file>              Convert a VS Code theme (.json) or extension (.vsix)
                                 to Vela theme JSON on stdout.
      preview <theme> <out.png>  Render a mock Vela window using the theme.
    """

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(1)
}

/// Resolves a theme given a file path or a built-in id/name.
func loadTheme(_ reference: String) throws -> ResolvedTheme {
    try loadCheckedTheme(reference).theme
}

/// Resolves a theme given a file path or a built-in id/name, with the
/// problems found in its file.
func loadCheckedTheme(_ reference: String) throws -> (theme: ResolvedTheme, problems: [ThemeProblem]) {
    let url = URL(fileURLWithPath: reference)
    let definition: ThemeDefinition
    let id: String
    var problems: [ThemeProblem] = []
    if FileManager.default.fileExists(atPath: url.path) {
        let checked = try ThemeLoader.loadChecked(contentsOf: url)
        definition = checked.definition
        problems = checked.problems
        id = ThemeLoader.themeID(for: url)
    } else if let builtIn = try ThemeLoader.builtInDefinition(named: reference) {
        definition = builtIn
        id = ThemeLoader.builtInDefinitions.first { $0.value == builtIn }?.key ?? reference
        let file = ThemeLoader.builtInThemesDirectory.appendingPathComponent("\(id).json")
        problems = (try? ThemeLoader.loadChecked(contentsOf: file).problems) ?? []
    } else {
        throw ThemeError.includeNotFound(reference)
    }
    let theme = try ThemeResolver.resolve(definition, id: id, includeLoader: { reference in
        let sibling = url.deletingLastPathComponent().appendingPathComponent(reference)
        if FileManager.default.fileExists(atPath: sibling.path) {
            return try ThemeLoader.load(contentsOf: sibling)
        }
        return try ThemeLoader.builtInDefinition(named: reference)
    }, overrides: [:])
    return (theme, problems)
}

/// The built-in themes as they were at a git ref (`v2.0`), read from this
/// source tree's history, or as the theme files in a folder; by id.
func earlierBuiltInDefinitions(_ reference: String) throws -> [String: ThemeDefinition] {
    var isFolder: ObjCBool = false
    if FileManager.default.fileExists(atPath: reference, isDirectory: &isFolder), isFolder.boolValue {
        let folder = URL(fileURLWithPath: reference, isDirectory: true)
        var definitions: [String: ThemeDefinition] = [:]
        for url in ThemeLoader.themeFiles(in: folder) {
            definitions[ThemeLoader.themeID(for: url)] = try ThemeLoader.load(contentsOf: url)
        }
        return definitions
    }
    // The built-in themes' folder in the source tree this tool was built from.
    let folder = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("VelaTheme/BuiltInThemes")
    func git(_ arguments: [String]) throws -> Data? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/git")
        process.arguments = ["-C", folder.path] + arguments
        let output = Pipe()
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        try process.run()
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return process.terminationStatus == 0 ? data : nil
    }
    guard let listing = try git(["ls-tree", "--name-only", reference, "./"]) else {
        fail("“\(reference)” is neither a folder nor a git ref of this source tree.")
    }
    var definitions: [String: ThemeDefinition] = [:]
    for name in String(decoding: listing, as: UTF8.self).split(separator: "\n") where name.hasSuffix(".json") {
        guard let data = try git(["show", "\(reference):./\(name)"]) else { continue }
        let id = String(name.dropLast(".json".count))
        definitions[id] = try ThemeLoader.decode(data)
    }
    return definitions
}

var arguments = Array(CommandLine.arguments.dropFirst())
let verbose = arguments.contains("--verbose")
arguments.removeAll { $0 == "--verbose" }

switch arguments.first {
case "schema":
    print(ThemeSchema.themeFileSchemaJSON(), terminator: "")

case "customizations-schema":
    let data = (try? ThemeSchema.colorCustomizationsSchema().prettyPrinted()) ?? Data()
    print(String(decoding: data, as: UTF8.self))

case "tokens":
    print(ThemeSchema.markdownTokenTable(), terminator: "")

case "check":
    var references = Array(arguments.dropFirst())
    if references.isEmpty {
        references = ThemeLoader.builtInDefinitions.keys.sorted()
    }
    var failures = 0
    // The built-in themes kept as designed: a high-contrast theme, a pair
    // the audit doesn't check or an entry no longer needed fails.
    for problem in ThemeAudit.asDesignedProblems() {
        failures += 1
        print("✗ As designed: \(problem)")
    }
    for reference in references {
        do {
            let (theme, problems) = try loadCheckedTheme(reference)
            // At the theme's own level: a high-contrast theme's file says so.
            let findings = ThemeAudit.audit(theme)
            let link = ThemeAudit.linkFinding(theme)
            let failed = findings.filter(\.fails) + (link.passes ? [] : [link])
            let designed = findings.filter { !$0.passes && $0.asDesigned != nil }
            let errors = problems.filter { $0.severity == .error }
            failures += failed.count + errors.count
            let body = theme.color(ThemeKey.chatForeground).contrastRatio(against: theme.color(ThemeKey.chatBackground))
            let mark = !failed.isEmpty || !errors.isEmpty ? "✗" : (problems.isEmpty && designed.isEmpty ? "✓" : "⚠")
            var summary = String(format: "%@ %@ (%@, body %.2f:1", mark, theme.name, theme.kind.rawValue, body)
            if theme.isHighContrast { summary += ", high contrast: text 7:1" }
            if theme.vibrancy != .none { summary += ", vibrancy \(theme.vibrancy.rawValue)" }
            print(summary + ")")
            for problem in problems {
                print("    \(problem.severity == .error ? "✗" : "⚠") \(problem.message)")
            }
            for finding in findings where verbose || !finding.passes {
                if let designed = finding.asDesigned {
                    print(String(
                        format: "    ⚠ %@ on %@: %.2f:1 (needs %.1f). %@",
                        finding.foreground, finding.background, finding.ratio, finding.minimum, designed.reason
                    ))
                } else {
                    print("    \(finding.passes ? " " : "!") \(finding)")
                }
            }
            if verbose || !link.passes {
                print(String(
                    format: "    %@ chat.link vs chat.foreground: %.3f apart (OKLab; needs %.2f)",
                    link.passes ? " " : "!", link.ratio, link.minimum
                ))
            }
        } catch {
            failures += 1
            print("✗ \(reference): \(error.localizedDescription)")
        }
    }
    exit(failures == 0 ? 0 : 1)

case "changes":
    guard arguments.count == 2 else { fail(usage) }
    do {
        let earlier = try earlierBuiltInDefinitions(arguments[1])
        var large = 0
        for id in ThemeLoader.builtInDefinitions.keys.sorted() {
            let theme = try loadTheme(id)
            guard let definition = earlier[id] else {
                print("+ \(theme.name): new")
                continue
            }
            let before = try ThemeResolver.resolve(definition, id: id, includeLoader: { earlier[$0] }, overrides: [:])
            let changes = ThemeAudit.colorChanges(from: before, to: theme)
            let over = changes.filter { !$0.isSubtle }
            large += over.count
            guard !changes.isEmpty else { continue }
            print(
                "\(over.isEmpty ? "✓" : "!") \(theme.name): \(changes.count) \(changes.count == 1 ? "color" : "colors") changed,",
                "\(over.isEmpty ? "none" : "\(over.count)") by more than \(ThemeAudit.subtleLightnessChange) in lightness"
            )
            for change in changes where verbose || !change.isSubtle {
                print(String(
                    format: "    %@ %@: %@ → %@, lightness %+.3f",
                    change.isSubtle ? " " : "!", change.key, change.old.hex, change.new.hex, change.lightness
                ))
            }
        }
        for id in earlier.keys.sorted() where ThemeLoader.builtInDefinitions[id] == nil {
            print("- \(earlier[id]?.name ?? id): removed")
        }
        exit(large == 0 ? 0 : 1)
    } catch {
        fail(error.localizedDescription)
    }

case "import":
    guard arguments.count == 2 else { fail(usage) }
    let url = URL(fileURLWithPath: arguments[1])
    do {
        let definitions: [ThemeDefinition]
        if url.pathExtension.lowercased() == "vsix" {
            definitions = try VSCodeThemeImporter.importVSIX(at: url)
        } else {
            definitions = [try VSCodeThemeImporter.importTheme(data: Data(contentsOf: url), fileName: url.lastPathComponent)]
        }
        for definition in definitions {
            print(String(decoding: definition.jsonData(), as: UTF8.self), terminator: "")
        }
    } catch {
        fail(error.localizedDescription)
    }

case "preview":
    guard arguments.count == 3 else { fail(usage) }
    do {
        let theme = try loadTheme(arguments[1])
        try renderPreview(theme, to: URL(fileURLWithPath: arguments[2]))
    } catch {
        fail(error.localizedDescription)
    }

default:
    fail(usage)
}
