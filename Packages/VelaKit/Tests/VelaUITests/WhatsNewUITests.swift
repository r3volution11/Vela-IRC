// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing
@testable import VelaUI

@Suite("What's New: release notes and launch")
struct WhatsNewUITests {
    static let notes = """
        # What's New in Vela

        Intro paragraph.

        ## Unreleased

        ## 1.2.0 - 2027-02-03

        Short intro with a [link](https://example.com).

        ### Privacy

        - **Bold start.** A sentence that
          continues on the next line.
          - A nested point with `code`.
        - See the [roadmap](ROADMAP.md) and the [guide](/guide/chat-logs).

        1. First step
        2. Second step

        ## [1.1.0] - 2027-01-10

        ### Fixes

        - Something fixed.
        """

    // MARK: Sections

    @Test func sectionsInOrder() {
        let sections = ReleaseNotes.sections(in: Self.notes)
        #expect(sections.map(\.version) == ["Unreleased", "1.2.0", "1.1.0"])
        #expect(sections[1].date == "2027-02-03")
        #expect(sections[2].date == "2027-01-10")
        #expect(sections[0].body.isEmpty)
        #expect(sections[2].body == "### Fixes\n\n- Something fixed.")
    }

    @Test func sectionForTheVersion() {
        let section = ReleaseNotes.section(for: "1.1.0", in: Self.notes)
        #expect(section?.version == "1.1.0")
        #expect(section?.body.contains("Something fixed.") == true)
    }

    @Test func fallsBackToTheNewestSectionWithEntries() {
        // No 1.3.0 yet, and Unreleased is empty.
        #expect(ReleaseNotes.section(for: "1.3.0", in: Self.notes)?.version == "1.2.0")
        // A development build: Unreleased has what's coming.
        let withUnreleased = Self.notes.replacingOccurrences(of: "## Unreleased\n", with: "## Unreleased\n\n- Coming soon.\n")
        #expect(ReleaseNotes.section(for: "1.3.0", in: withUnreleased)?.version == "Unreleased")
        #expect(ReleaseNotes.section(for: "1.0.0", in: "# What's New in Vela\n\nNothing yet.") == nil)
    }

    // MARK: Blocks

    @Test func blocksAndNesting() throws {
        let body = try #require(ReleaseNotes.section(for: "1.2.0", in: Self.notes)).body
        let blocks = ReleaseNotes.blocks(from: body)
        #expect(blocks == [
            .paragraph("Short intro with a [link](https://example.com)."),
            .heading(level: 3, text: "Privacy"),
            .item(level: 0, marker: nil, text: "**Bold start.** A sentence that continues on the next line."),
            .item(level: 1, marker: nil, text: "A nested point with `code`."),
            .item(level: 0, marker: nil, text: "See the [roadmap](ROADMAP.md) and the [guide](/guide/chat-logs)."),
            .item(level: 0, marker: "1.", text: "First step"),
            .item(level: 0, marker: "2.", text: "Second step"),
        ])
    }

    @Test func inlineMarkdownAndLinks() {
        let text = ReleaseNotes.inline("**Bold** and `code`, the [roadmap](ROADMAP.md), the [guide](/guide/chat-logs) and [a site](https://example.com).")
        #expect(String(text.characters) == "Bold and code, the roadmap, the guide and a site.")
        let links = text.runs.compactMap(\.link).map(\.absoluteString)
        #expect(links == [
            "https://github.com/r3volution11/Vela-IRC/blob/main/ROADMAP.md",
            "https://velairc.app/guide/chat-logs",
            "https://example.com",
        ])
        let bold = text.runs.first { $0.inlinePresentationIntent?.contains(.stronglyEmphasized) == true }
        #expect(bold.map { String(text[$0.range].characters) } == "Bold")
    }

    // MARK: The bundled release notes

    /// The repository's root, from this file.
    static let repository = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()

    @Test func bundledNotesAreTheRepositorys() throws {
        let bundled = try #require(ReleaseNotes.bundledText())
        let repository = Self.repository.appending(path: "RELEASE-NOTES.md")
        #expect(bundled == (try String(contentsOf: repository, encoding: .utf8)))
        let released = try #require(ReleaseNotes.section(for: "1.0.0", in: bundled))
        #expect(released.date == "2026-11-18")
        #expect(!ReleaseNotes.blocks(from: released.body).isEmpty)
    }

    /// What people read about a release is short (AGENTS.md, "Release notes
    /// are short"): up to five highlights, each `- **Lead.** …`, then a
    /// **Fixes:** line, with no subheadings or nested lists, and not much
    /// more than 150 words. The detail goes in CHANGELOG.md.
    @Test func everyReleasesNotesAreShort() throws {
        let notes = try #require(ReleaseNotes.bundledText())
        let sections = ReleaseNotes.sections(in: notes)
        #expect(sections.count >= 10)
        // An empty "## Unreleased", waiting for the next release, is fine.
        for section in sections where !(section.version == "Unreleased" && section.body.isEmpty) {
            let name = "## \(section.version)\(section.date.map { " - \($0)" } ?? "")"
            let blocks = ReleaseNotes.blocks(from: section.body)
            #expect(!blocks.isEmpty, "\(name) has no notes")
            var highlights = 0
            var words = 0
            for block in blocks {
                switch block {
                case .heading(_, let text), .paragraph(let text), .item(_, _, let text):
                    words += String(ReleaseNotes.inline(text).characters).split(whereSeparator: \.isWhitespace).count
                }
                switch block {
                case .heading(_, let text):
                    Issue.record("\(name) has a heading, \"\(text)\": the release notes have highlights and a Fixes line, and the sections stay in CHANGELOG.md")
                case .item(let level, let marker, let text):
                    highlights += 1
                    #expect(level == 0 && marker == nil, "\(name): \"\(text)\" isn't a highlight: no nested or numbered lists")
                    #expect(text.hasPrefix("**"), "\(name): a highlight starts with its bold lead, \"- **\": \"\(text)\"")
                case .paragraph:
                    break
                }
            }
            #expect(highlights <= 5, "\(name) has \(highlights) highlights; five at most, and the rest in its Fixes line")
            #expect(words <= 160, "\(name) has \(words) words; keep it short, with the detail in CHANGELOG.md")
        }
    }

    /// Each release in CHANGELOG.md has its short notes, under the same
    /// heading: the same version and date, in the same order. (Sections not
    /// dated yet can differ: not every change is worth a line here.)
    @Test func everyReleaseInTheChangelogHasNotes() throws {
        let notes = try #require(ReleaseNotes.bundledText())
        let changelog = try String(contentsOf: Self.repository.appending(path: "CHANGELOG.md"), encoding: .utf8)
        func released(_ markdown: String) -> [String] {
            ReleaseNotes.sections(in: markdown).compactMap { section in
                guard let date = section.date, date.wholeMatch(of: /\d{4}-\d{2}-\d{2}/) != nil else { return nil }
                return "\(section.version) - \(date)"
            }
        }
        #expect(!released(changelog).isEmpty)
        #expect(released(notes) == released(changelog))
    }

    @Test func windowContent() {
        let exact = WhatsNewContent.make(version: "1.2.0", notes: Self.notes)
        #expect(exact.version == "1.2.0")
        // "February 3, 2027", in the Mac's language.
        #expect(exact.subtitle?.contains("2027") == true)
        #expect(exact.subtitle != "2027-02-03")
        #expect(exact.blocks.count == 7)
        #expect(exact.displayBlocks.count == 7)

        let fallback = WhatsNewContent.make(version: "1.3.0", notes: Self.notes)
        #expect(fallback.subtitle == "Notes from Vela 1.2.0")

        // A section not dated yet, as a store build can carry it until its
        // release day: its notes, without "Unreleased" under the title.
        let undated = WhatsNewContent.make(version: "1.3.0", notes: Self.notes.replacingOccurrences(
            of: "## Unreleased\n", with: "## 1.3.0 - Unreleased\n\n- Coming soon.\n"))
        #expect(undated.version == "1.3.0")
        #expect(undated.subtitle == nil)
        #expect(undated.blocks == [.item(level: 0, marker: nil, text: "Coming soon.")])

        let missing = WhatsNewContent.make(version: "1.3.0", notes: nil)
        #expect(missing.blocks.isEmpty)
        // All Releases: the apps keep linking this address.
        #expect(ReleaseNotes.allReleasesURL.absoluteString == "https://velairc.app/changelog")
    }

    // MARK: Launch

    @MainActor
    @Test func automationRunsNeverShowIt() {
        let plain = ["/Applications/Vela.app/Contents/MacOS/Vela"]
        #expect(!WhatsNewLaunch.isSuppressed(isDemo: false, arguments: plain, environment: [:]))
        #expect(WhatsNewLaunch.isSuppressed(isDemo: true, arguments: plain, environment: [:]))
        for flags in [["--demo"], ["--demo", "--snapshot", "/tmp/a.png"], ["--demo", "--scroll-benchmark"], ["--bench-output", "x"], ["--settings-pane", "messages"]] {
            #expect(WhatsNewLaunch.isSuppressed(isDemo: false, arguments: plain + flags, environment: [:]), "\(flags)")
        }
        #expect(WhatsNewLaunch.isSuppressed(isDemo: false, arguments: plain, environment: ["XCTestConfigurationFilePath": "/x"]))
    }
}
