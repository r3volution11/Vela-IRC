// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppKit
import SwiftUI
import Testing
@testable import VelaCore
import VelaIRC
import VelaStore
import VelaTestKit
import VelaTheme
@testable import VelaUI

extension LinkSelectionTests {
    /// Notices follow one formula: a sheet asks, a card offers, a capsule
    /// tells. Checked in the main window, hosted offscreen on the Mac: the
    /// taken nickname's sheet over the console alone, the main window's
    /// cards in the corner or docked, the contrast offer in Settings →
    /// Appearance, and the capsules at the largest text sizes. Nested in the
    /// serialized `LinkSelectionTests` with the other suites that use
    /// offscreen windows.
    @MainActor
    @Suite("Notices, hosted", .serialized)
    struct NoticeHostedTests {
        private static let nickTitle = "Choose Another Nickname"
        private static let historyTitle = "Your Chat History Is Still Saved"

        /// What VoiceOver can reach: the labels, and whether the message
        /// box is among them.
        private func reachable(in hosted: KeyboardHostedWindow) -> (labels: [String], hasMessageBox: Bool) {
            EnhancedAccessibility.begin()
            defer { EnhancedAccessibility.end() }
            var labels: [String] = []
            var hasMessageBox = false
            func visit(_ object: AnyObject, depth: Int) {
                guard depth < 60 else { return }
                if object is ComposerNSTextView { hasMessageBox = true }
                if let label = object.accessibilityLabel?() ?? nil, !label.isEmpty { labels.append(label) }
                for child in (object.accessibilityChildren?() ?? nil) ?? [] { visit(child as AnyObject, depth: depth + 1) }
            }
            visit(hosted.window, depth: 0)
            return (labels, hasMessageBox)
        }

        /// Each element's frame by what VoiceOver reads: its label, or a
        /// text's value (the Mac's static texts carry their words there).
        private func texts(in hosted: KeyboardHostedWindow) -> [String: CGRect] {
            EnhancedAccessibility.begin()
            defer { EnhancedAccessibility.end() }
            var frames: [String: CGRect] = [:]
            func visit(_ object: AnyObject, depth: Int) {
                guard depth < 60 else { return }
                let frame = hosted.window.convertFromScreen(object.accessibilityFrame?() ?? .zero)
                if let label = object.accessibilityLabel?() ?? nil, !label.isEmpty, frames[label] == nil { frames[label] = frame }
                if let element = object as? NSObject, let value = element.value(forKey: "accessibilityValue") as? String, !value.isEmpty, frames[value] == nil {
                    frames[value] = frame
                }
                for child in (object.accessibilityChildren?() ?? nil) ?? [] { visit(child as AnyObject, depth: depth + 1) }
            }
            visit(hosted.window, depth: 0)
            return frames
        }

        private func shows(_ text: String, in hosted: KeyboardHostedWindow) -> Bool {
            texts(in: hosted)[text] != nil
        }

        // MARK: The taken nickname

        /// The question drops over Libera.Chat's console only: its field has
        /// the keyboard, the console leaves VoiceOver's reach, and the
        /// sidebar stays.
        @Test func theNicknameSheetCoversTheConsoleAlone() async throws {
            let hosted = try await KeyboardHostedWindow.show(configure: { $0.showNickRequestForDemo() })
            defer { hosted.close() }
            #expect(await RunningDeadline.wait(timeout: .seconds(10)) { shows(Self.nickTitle, in: hosted) }, "the sheet")
            #expect(await RunningDeadline.wait(timeout: .seconds(5)) { hosted.fieldEditorHasFocus }, "the nickname field has the keyboard")
            let reach = reachable(in: hosted)
            #expect(reach.labels.contains("Libera.Chat"), "the sidebar, beside the sheet: \(reach.labels)")
            #expect(reach.labels.contains("Connect"))
            #expect(reach.labels.contains("Not Now"))
            #expect(!reach.hasMessageBox, "the console's message box, under the sheet")

            // Tab stays in the sheet.
            if !NSApp.isFullKeyboardAccessEnabled {
                try await hosted.press(.tab)
                #expect(hosted.fieldEditorHasFocus, "Tab stays in the nickname field")
                try await hosted.press(.tab)
                #expect(hosted.fieldEditorHasFocus, "and again")
            }
        }

        /// Esc picks the safe choice, Not Now: the sheet goes and the
        /// console's capsule says it's waiting, with Choose… to answer.
        /// Going away and back asks again.
        @Test func escapePutsTheQuestionOff() async throws {
            let hosted = try await KeyboardHostedWindow.show(configure: { $0.showNickRequestForDemo() })
            defer { hosted.close() }
            #expect(await RunningDeadline.wait(timeout: .seconds(10)) { hosted.fieldEditorHasFocus })
            try await hosted.press(.escape)
            #expect(await RunningDeadline.wait(timeout: .seconds(5)) { !shows(Self.nickTitle, in: hosted) }, "put off")
            let libera = try hosted.session("Libera.Chat")
            #expect(libera.nickRequest != nil, "still waiting for an answer")
            #expect(hosted.uiState.nickQuestionPutOff?.sessionID == libera.id)
            #expect(await RunningDeadline.wait(timeout: .seconds(5)) { shows("Libera.Chat needs another nickname", in: hosted) }, "the capsule: \(texts(in: hosted).keys.sorted())")

            // Choose… asks again.
            try await hosted.click("Choose…")
            #expect(await RunningDeadline.wait(timeout: .seconds(5)) { shows(Self.nickTitle, in: hosted) }, "asked again")

            // ⌘. puts it off too.
            #expect(await RunningDeadline.wait(timeout: .seconds(5)) { hosted.fieldEditorHasFocus })
            try await hosted.press(.commandPeriod)
            #expect(await RunningDeadline.wait(timeout: .seconds(5)) { !shows(Self.nickTitle, in: hosted) }, "⌘. puts it off")

            // Away and back: asked again.
            let vela = try #require(libera.buffers.first { $0.name == "#vela" })
            hosted.app.select(vela)
            try await hosted.settle()
            hosted.app.select(libera.serverBuffer)
            #expect(await RunningDeadline.wait(timeout: .seconds(5)) { shows(Self.nickTitle, in: hosted) }, "back in the console")
        }

        /// One network's question never stops the others: with it up, the
        /// sidebar still opens another conversation, where you can type.
        @Test func otherNetworksKeepWorking() async throws {
            let hosted = try await KeyboardHostedWindow.show(configure: { $0.showNickRequestForDemo() })
            defer { hosted.close() }
            #expect(await RunningDeadline.wait(timeout: .seconds(10)) { shows(Self.nickTitle, in: hosted) })
            let frames = hosted.accessibilityFrames()
            let debian = try #require(frames.keys.first { $0.contains("debian") }, "\(frames.keys.sorted())")
            try await hosted.click(debian)
            #expect(await RunningDeadline.wait(timeout: .seconds(5)) { hosted.selectedName == "#debian" }, "\(hosted.selectedName ?? "nothing")")
            #expect(await RunningDeadline.wait(timeout: .seconds(5)) { !shows(Self.nickTitle, in: hosted) }, "no sheet over #debian")
            #expect(reachable(in: hosted).hasMessageBox, "#debian's message box")
            #expect(try hosted.session("Libera.Chat").nickRequest != nil, "Libera.Chat still waits")
        }

        /// Connect answers it.
        @Test func connectAnswers() async throws {
            let hosted = try await KeyboardHostedWindow.show(configure: { $0.showNickRequestForDemo() })
            defer { hosted.close() }
            #expect(await RunningDeadline.wait(timeout: .seconds(10)) { hosted.fieldEditorHasFocus })
            try await hosted.press(.return)
            #expect(await RunningDeadline.wait(timeout: .seconds(5)) { !shows(Self.nickTitle, in: hosted) }, "answered")
            #expect(try hosted.session("Libera.Chat").nickRequest == nil)
        }

        // MARK: The main window's cards

        /// History kept on this device as it updated: its card comes once
        /// the launch settles, without waiting here.
        private static func historyKept(_ app: AppModel) {
            app.launchRecord.recordEvent(HistorySaveMigration.keptHistoryEvent, version: AppModel.appVersion)
            app.settings[.historySave] = true
            app.notices.windowAppeared(at: .distantPast)
        }

        private func composerFrame(_ hosted: KeyboardHostedWindow) throws -> CGRect {
            let composer = try #require(KeyboardHostedWindow.findAll(in: hosted.host) { $0 is ComposerNSTextView }.first)
            return composer.convert(composer.bounds, to: nil)
        }

        /// 560 points or wider: the card floats in the conversation's
        /// bottom-trailing corner, 340 points wide, just above the message
        /// box. OK answers it for good.
        @Test func theCardSitsInTheCornerOfAWideConversation() async throws {
            let hosted = try await KeyboardHostedWindow.show(size: CGSize(width: 1100, height: 700), configure: Self.historyKept)
            defer { hosted.close() }
            #expect(await RunningDeadline.wait(timeout: .seconds(10)) { shows(Self.historyTitle, in: hosted) }, "the card")
            try await Task.sleep(for: .milliseconds(600))
            let frames = texts(in: hosted)
            let title = try #require(frames[Self.historyTitle])
            let ok = try #require(frames["OK"])
            let composer = try composerFrame(hosted)
            // The conversation's trailing edge is the message box's (the
            // member list is beside it).
            #expect(abs(ok.maxX - composer.maxX) < 70, "at the conversation's trailing edge: \(ok), \(composer)")
            #expect(title.minX > ok.maxX - NoticeDevice.cardWidth, "340 wide: \(title), \(ok)")
            #expect(title.minX > composer.minX + 100, "not across the conversation: \(title), \(composer)")
            #expect(ok.minY > composer.maxY, "above the message box: \(ok), \(composer)")
            #expect(hosted.app.notices.shown == .historyKept)

            try await hosted.click("OK")
            #expect(await RunningDeadline.wait(timeout: .seconds(5)) { !shows(Self.historyTitle, in: hosted) }, "answered")
            #expect(hosted.app.launchRecord.isNoticeAnswered(HistorySaveMigration.keptHistoryEvent))
        }

        /// Narrower than 560 points: the card docks above the message box,
        /// as wide as the conversation, and the messages make room.
        @Test func theCardDocksInANarrowConversation() async throws {
            let hosted = try await KeyboardHostedWindow.show(size: CGSize(width: 760, height: 700), configure: Self.historyKept)
            defer { hosted.close() }
            #expect(await RunningDeadline.wait(timeout: .seconds(10)) { shows(Self.historyTitle, in: hosted) }, "the card")
            try await Task.sleep(for: .milliseconds(600))
            let frames = texts(in: hosted)
            let title = try #require(frames[Self.historyTitle])
            let ok = try #require(frames["OK"])
            let composer = try composerFrame(hosted)
            #expect(ok.minY > composer.maxY, "above the message box: \(ok), \(composer)")
            #expect(title.minX < composer.minX + 40, "from the conversation's leading edge: \(title), \(composer)")
            #expect(abs(ok.maxX - composer.maxX) < 70, "to its trailing edge: \(ok), \(composer)")
        }

        /// Nothing comes while you type: the card waits until a few seconds
        /// after the last key.
        @Test func noCardWhileTyping() async throws {
            let hosted = try await KeyboardHostedWindow.show(configure: { app in
                app.launchRecord.recordEvent(HistorySaveMigration.keptHistoryEvent, version: AppModel.appVersion)
                app.settings[.historySave] = true
            })
            defer { hosted.close() }
            #expect(try await hosted.waitForMessageBox())
            hosted.app.notices.windowAppeared(at: .distantPast)
            try await hosted.press(.text("hello"))
            #expect(hosted.uiState.lastTypedAt != nil)
            #expect(!WindowNoticeCandidates.isCalm(app: hosted.app, uiState: hosted.uiState))
            try await Task.sleep(for: .seconds(1.5))
            #expect(hosted.app.notices.shown == nil, "not while typing")
            #expect(await RunningDeadline.wait(timeout: .seconds(10)) { hosted.app.notices.shown == .historyKept }, "once typing stops")
        }

        /// The offer to Vela 1's people: a card, once. Not Now answers it
        /// for good, and the setup guide's record says so.
        @Test func theSetupOfferIsACard() async throws {
            let hosted = try await KeyboardHostedWindow.show(configure: { app in
                app.setupGuide.showUpgradeOfferForDemo()
                app.notices.windowAppeared(at: .distantPast)
            })
            defer { hosted.close() }
            #expect(await RunningDeadline.wait(timeout: .seconds(10)) { shows("Make Vela 2 Yours", in: hosted) }, "the card")
            try await Task.sleep(for: .milliseconds(500))
            try await hosted.click("Not Now")
            #expect(await RunningDeadline.wait(timeout: .seconds(5)) { !shows("Make Vela 2 Yours", in: hosted) })
            #expect(!hosted.app.setupGuide.showsUpgradeOffer)
            #expect(hosted.app.notices.isAnswered(.setupOffer))
        }

        // MARK: The contrast offer

        private func themeStore(_ settings: (SettingsStore) -> Void) -> (AppModel, ThemeStore) {
            let app = AppModel.demo()
            settings(app.settings)
            let store = ThemeStore(
                userThemesDirectory: FileManager.default.temporaryDirectory.appendingPathComponent("VelaNotices-\(UUID().uuidString)"),
                settings: ThemeSettings(settings: app.settings)
            )
            store.reload()
            return (app, store)
        }

        /// Only for a theme the audit keeps as designed (Dracula), never
        /// with Increase Contrast on.
        @Test func theContrastOfferIsOnlyForThemesKeptAsDesigned() throws {
            NoticeDemo.contrastOffer = true
            defer { NoticeDemo.contrastOffer = false }
            let (dracula, draculaStore) = themeStore { $0[.appearanceTheme] = "Dracula"; $0[.appearanceSwitching] = .fixed }
            #expect(ContrastOffer.theme(themeStore: draculaStore, increasesContrast: false)?.id == "dracula")
            #expect(WindowNoticeCandidates.current(app: dracula, themeStore: draculaStore, increasesContrast: false) == [.contrastOffer(themeID: "dracula")])
            // The system's Increase Contrast, or Vela's.
            #expect(WindowNoticeCandidates.current(app: dracula, themeStore: draculaStore, increasesContrast: true).isEmpty)
            let (always, alwaysStore) = themeStore {
                $0[.appearanceTheme] = "Dracula"; $0[.appearanceSwitching] = .fixed; $0[.appearanceIncreaseContrast] = .always
            }
            #expect(WindowNoticeCandidates.current(app: always, themeStore: alwaysStore, increasesContrast: false).isEmpty)
            // A theme that passes.
            let (night, nightStore) = themeStore { $0[.appearanceTheme] = "Vela Night"; $0[.appearanceSwitching] = .fixed }
            #expect(WindowNoticeCandidates.current(app: night, themeStore: nightStore, increasesContrast: false).isEmpty)

            // Its words: the audit's, plainly; Choose a Theme…, as Dracula
            // has no high-contrast version of its own.
            let words = ContrastOffer.words(themeID: "dracula", themeStore: draculaStore, inSettings: false)
            #expect(words.title == "Dracula Has Lower Contrast in Places")
            #expect(words.message.contains("like offline networks' names on the tabs"))
            #expect(words.writesInForeground)
            let draculaInfo = try #require(draculaStore.currentInfo)
            #expect(ContrastOffer.ownHighContrastVersion(of: draculaInfo, themeStore: draculaStore) == nil)

            // Keep Dracula is the safe choice, the one VoiceOver's escape
            // picks; the history card's is OK.
            let actions = WindowNoticeActions(app: dracula, uiState: UIState(), themeStore: draculaStore)
            let offer = WindowNotice.contrastOffer(themeID: "dracula")
            #expect(actions.primary(offer).title == "Choose a Theme…")
            #expect(actions.secondary(offer).title == "Keep Dracula")
            #expect(actions.safeChoice(offer).title == "Keep Dracula")
            #expect(actions.safeChoice(.setupOffer).title == "Not Now")
            #expect(actions.safeChoice(.historyKept).title == "OK")
        }

        private func appearance(_ configure: @escaping (AppModel) -> Void) async throws -> KeyboardHostedWindow {
            try await KeyboardHostedWindow.show(size: CGSize(width: 760, height: 900), configure: configure, loadsThemes: true) {
                AnyView(AppearancePane(navigate: { _ in }))
            }
        }

        private static let contrastTitle = "Dracula Has Lower Contrast in Places"

        /// In Settings → Appearance, at the top of the Theme section, until
        /// it's answered; then never again for Dracula, on this device.
        @Test func theContrastOfferInSettingsStaysAnswered() async throws {
            var hosted = try await appearance { app in
                app.settings[.appearanceTheme] = "Dracula"
                app.settings[.appearanceSwitching] = .fixed
            }
            #expect(await RunningDeadline.wait(timeout: .seconds(10)) { shows(Self.contrastTitle, in: hosted) }, "the offer")
            #expect(shows("Choose a Theme…", in: hosted))
            #expect(hosted.app.notices.contrastOfferWasShownInSettings(themeID: "dracula"), "the window won't offer it")
            try await hosted.click("Keep Dracula")
            #expect(await RunningDeadline.wait(timeout: .seconds(5)) { !shows(Self.contrastTitle, in: hosted) }, "answered")
            #expect(hosted.app.notices.isAnswered(.contrastOffer(themeID: "dracula")))
            hosted.close()

            // Increase Contrast on: never.
            hosted = try await appearance { app in
                app.settings[.appearanceTheme] = "Dracula"
                app.settings[.appearanceSwitching] = .fixed
                app.settings[.appearanceIncreaseContrast] = .always
            }
            defer { hosted.close() }
            try await Task.sleep(for: .milliseconds(500))
            #expect(!shows(Self.contrastTitle, in: hosted))
        }

        /// Choose a Theme… shows the high-contrast themes.
        @Test func chooseATheme() async throws {
            let hosted = try await appearance { app in
                app.settings[.appearanceTheme] = "Dracula"
                app.settings[.appearanceSwitching] = .fixed
            }
            defer { hosted.close() }
            #expect(await RunningDeadline.wait(timeout: .seconds(10)) { shows("Choose a Theme…", in: hosted) })
            try await hosted.click("Choose a Theme…")
            #expect(await RunningDeadline.wait(timeout: .seconds(5)) { !shows(Self.contrastTitle, in: hosted) }, "answered")
            #expect(await RunningDeadline.wait(timeout: .seconds(5)) {
                let labels = texts(in: hosted).keys
                return labels.contains { $0.contains("Vela Night High Contrast") } && !labels.contains { $0.contains("Nord") }
            }, "the high-contrast themes: \(texts(in: hosted).keys.sorted())")
        }

        // MARK: Capsules at the largest text

        /// At the accessibility text sizes a capsule's words get its whole
        /// width, wrapping a word at a time, with its buttons under them.
        @Test func capsulesStackTheirButtonsAtTheLargestText() async throws {
            let hosted = try await KeyboardHostedWindow.show(size: CGSize(width: 320, height: 300), configure: { app in
                app.showNickRequestForDemo(selectsConsole: false)
                app.sessions.first { $0.displayName == "OFTC" }?.connectionState = .disconnected
            }) {
                AnyView(CapsulePreview())
            }
            defer { hosted.close() }
            let frames = texts(in: hosted)
            let words = try #require(frames["Libera.Chat needs another nickname"], "\(frames.keys.sorted())")
            let choose = try #require(frames["Choose…"])
            #expect(choose.maxY <= words.minY + 1, "Choose… under the words: \(choose), \(words)")
            let offline = try #require(frames["OFTC is offline"], "\(frames.keys.sorted())")
            let reconnect = try #require(frames["Reconnect"])
            #expect(reconnect.maxY <= offline.minY + 1, "Reconnect under the words: \(reconnect), \(offline)")
        }

        private struct CapsulePreview: View {
            @Environment(AppModel.self) private var app

            var body: some View {
                VStack(spacing: 0) {
                    if let libera = app.sessions.first(where: { $0.displayName == "Libera.Chat" }), let request = libera.nickRequest {
                        NickRequestTop(session: libera, request: request, isShown: true)
                    }
                    if let oftc = app.sessions.first(where: { $0.displayName == "OFTC" }) {
                        ConnectionBubble(session: oftc)
                    }
                    Spacer()
                }
                .environment(\.dynamicTypeSize, .accessibility5)
            }
        }
    }
}
