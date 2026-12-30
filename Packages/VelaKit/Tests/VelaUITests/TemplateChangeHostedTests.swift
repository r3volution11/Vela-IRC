// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppKit
import SwiftUI
import Testing
import VelaCore
import VelaStore
import VelaTestKit
import VelaTheme
@testable import VelaUI

extension LinkSelectionTests {
    /// A change to a message template, as a keystroke in the format editor
    /// or a Nick width step makes, runs only what shows the templates
    /// (#217). It ran every view that read the window's chat style (about
    /// a hundred: the sidebar, tabs, member rows, Settings' controls) and
    /// every view that read any setting: about 60–75 ms of the main
    /// thread's time a step on a fast Mac.
    ///
    /// Nested in the serialized `LinkSelectionTests` with the other suites
    /// that use offscreen windows.
    @MainActor
    @Suite("A template change, hosted", .serialized)
    struct TemplateChangeHostedTests {
        /// Each reader's body runs, and the message template the rows had.
        private final class Runs {
            var counts: [String: Int] = [:]
            var template: MessageTemplate?

            func ran(_ name: String) {
                counts[name, default: 0] += 1
            }

            func saw(_ template: MessageTemplate) {
                self.template = template
            }
        }

        /// Reads the window's chat style, as the sidebar and tabs do.
        private struct StyleReader: View {
            let runs: Runs
            @Environment(\.chatStyle) private var style

            var body: some View {
                let _ = runs.ran("style")
                Text(verbatim: "\(style.fontSize) \(style.sidebarFontSize)")
            }
        }

        /// Reads one setting that isn't the templates, as Settings' switches do.
        private struct SettingReader: View {
            let runs: Runs
            @Environment(AppModel.self) private var app

            var body: some View {
                let _ = runs.ran("setting")
                Text(verbatim: "\(app.settings[.sidebarFontSize])")
            }
        }

        /// Reads the templates from its style, as the rows do.
        private struct TemplateReader: View {
            let runs: Runs
            @Environment(\.chatStyle) private var style

            var body: some View {
                let _ = runs.ran("templates")
                let _ = runs.saw(style.customTemplates.message)
                Text(verbatim: "\(style.customTemplates.message.segments.count)")
            }
        }

        private final class Hosted {
            let window: NSWindow
            init(window: NSWindow) { self.window = window }
            func close() {
                window.orderOut(nil)
                window.contentView = nil
            }
        }

        private func host(app: AppModel, runs: Runs) async throws -> Hosted {
            let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            let content = VStack {
                StyleReader(runs: runs)
                SettingReader(runs: runs)
                // As the message list has them (`ChatColumnView`).
                TemplateReader(runs: runs)
                    .modifier(CustomTemplatesStyle())
            }
            .velaEnvironment(
                app: app,
                themeStore: ThemeStore(userThemesDirectory: root.appendingPathComponent("Themes")),
                uiState: UIState(),
                services: SceneServices(intelligence: .demo()),
                isPrimary: false
            )
            .frame(width: 320, height: 200)
            let window = NSWindow(
                contentRect: CGRect(origin: CGPoint(x: -9000, y: -9000), size: CGSize(width: 320, height: 200)),
                styleMask: [.borderless], backing: .buffered, defer: false
            )
            window.isReleasedWhenClosed = false
            window.contentView = NSHostingView(rootView: content)
            window.contentView?.layoutSubtreeIfNeeded()
            return Hosted(window: window)
        }

        /// Lets SwiftUI catch up, then waits a little more for anything it
        /// would run in a later pass.
        private func settle(_ hosted: Hosted, until condition: () -> Bool = { true }) async -> Bool {
            let held = await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(20)) {
                hosted.window.contentView?.layoutSubtreeIfNeeded()
                return condition()
            }
            try? await Task.sleep(for: .milliseconds(250))
            hosted.window.contentView?.layoutSubtreeIfNeeded()
            return held
        }

        private static func template(width: Int) -> String {
            "[{time}] <{mode}{nick:\(width)}> {text}"
        }

        @Test func aTemplateChangeRunsOnlyWhatShowsTemplates() async throws {
            let app = AppModel.demo(networks: false, selectsChannel: false)
            app.settings[.chatLayout] = .custom
            app.settings[.chatCustomFormat] = .custom
            app.settings[.chatMessageTemplate] = Self.template(width: 10)
            let runs = Runs()
            let hosted = try await host(app: app, runs: runs)
            defer { hosted.close() }
            #expect(await settle(hosted) { runs.template == MessageTemplate(Self.template(width: 10)) })
            let before = runs.counts
            #expect(before["style", default: 0] > 0 && before["setting", default: 0] > 0)

            // Nick width steps, as the format editor's stepper takes them.
            for width in 11...14 {
                app.settings[.chatMessageTemplate] = Self.template(width: width)
                #expect(await settle(hosted) { runs.template == MessageTemplate(Self.template(width: width)) }, "the rows' template with a nick \(width) wide")
            }
            #expect(runs.counts["templates", default: 0] > before["templates", default: 0])
            #expect(runs.counts["style"] == before["style"], "the window's style ran \(runs.counts["style", default: 0] - before["style", default: 0]) more times")
            #expect(runs.counts["setting"] == before["setting"], "a view reading another setting ran \(runs.counts["setting", default: 0] - before["setting", default: 0]) more times")

            // What they do read still runs them.
            let styleRuns = runs.counts["style", default: 0], settingRuns = runs.counts["setting", default: 0]
            app.settings[.sidebarFontSize] = 14
            #expect(await settle(hosted) {
                runs.counts["style", default: 0] > styleRuns && runs.counts["setting", default: 0] > settingRuns
            })
        }

        /// Outside the custom layout, the rows' style doesn't read the
        /// templates at all.
        @Test func otherLayoutsNeverRunForATemplate() async throws {
            let app = AppModel.demo(networks: false, selectsChannel: false)
            app.settings[.chatLayout] = .grouped
            app.settings[.chatCustomFormat] = .custom
            let runs = Runs()
            let hosted = try await host(app: app, runs: runs)
            defer { hosted.close() }
            #expect(await settle(hosted) { runs.template != nil })
            let before = runs.counts
            for width in 11...13 {
                app.settings[.chatMessageTemplate] = Self.template(width: width)
            }
            _ = await settle(hosted)
            #expect(runs.counts == before, "\(runs.counts) against \(before)")
            #expect(runs.template == MessageTemplateSet.fallback.message)
        }
    }
}
