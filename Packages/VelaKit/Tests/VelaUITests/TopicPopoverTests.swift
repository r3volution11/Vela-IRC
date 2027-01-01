// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

#if os(macOS)
import AppKit
import SwiftUI
import Testing
@testable import VelaCore
import VelaStore
import VelaTestKit
import VelaTheme
@testable import VelaUI

/// The topic, opened from the title bar to change it (#286): it stays open
/// while you're in another app, and ⌘Return sets it, as Return does.
extension LinkSelectionTests {
    @MainActor
    @Suite("Changing the topic")
    struct TopicPopoverTests {
        /// Hears of the popover as it opens and as it closes, and not once
        /// it has: with the Mac's screen locked, AppKit never finishes
        /// either, so it never says it did show or did close.
        private final class Shown: NSObject {
            var popover: NSPopover?
            var closes = false
            override init() {
                super.init()
                NotificationCenter.default.addObserver(self, selector: #selector(shown), name: NSPopover.willShowNotification, object: nil)
                NotificationCenter.default.addObserver(self, selector: #selector(closing), name: NSPopover.willCloseNotification, object: nil)
            }
            @objc private func shown(_ notification: Notification) { popover = notification.object as? NSPopover }
            @objc private func closing(_ notification: Notification) {
                if popover != nil, notification.object as? NSPopover === popover { closes = true }
            }
        }

        private struct Anchor: View {
            let buffer: BufferModel
            let session: NetworkSession
            @State private var isOpen = false
            var body: some View {
                Color.clear
                    .popover(isPresented: $isOpen, arrowEdge: TopicPopover.arrowEdge) {
                        TopicPopover(buffer: buffer, session: session)
                    }
                    .onAppear { isOpen = true }
            }
        }

        @Test func staysOpenInOtherAppsAndCommandReturnSetsIt() async throws {
            let root = FileManager.default.temporaryDirectory.appendingPathComponent("VelaTopic-\(UUID().uuidString)")
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            let app = AppModel(
                settings: SettingsStore(fileURL: root.appendingPathComponent("settings.json")),
                networkStore: NetworkConfigStore(fileURL: root.appendingPathComponent("networks.json")),
                database: nil,
                isDemo: true
            )
            DemoContent.populate(app)
            let session = try #require(app.sessions.first { $0.isConnected })
            let buffer = session.ensureBuffer(name: "##topic", kind: .channel, persist: false)
            buffer.isJoined = true
            buffer.isTopicProtected = false
            buffer.topic = "Before"
            try #require(session.canSetTopic(in: buffer))

            let shown = Shown()
            let host = NSHostingView(rootView: Anchor(buffer: buffer, session: session)
                .velaEnvironment(app: app, themeStore: ThemeStore(userThemesDirectory: root.appendingPathComponent("Themes")), uiState: UIState(),
                                 services: SceneServices(intelligence: .demo()), isPrimary: false)
                .frame(maxWidth: .infinity, maxHeight: .infinity))
            host.sizingOptions = []
            let window = NSWindow(contentRect: CGRect(x: -9000, y: -9000, width: 500, height: 400), styleMask: [.borderless], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = host
            window.orderFrontRegardless()
            defer {
                shown.popover?.close()
                window.orderOut(nil)
                window.contentView = nil
            }

            #expect(await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(30)) { shown.popover?.isShown == true && shown.popover?.contentViewController?.view.window != nil })
            let popover = try #require(shown.popover)
            // `.transient`, SwiftUI's own, closes as Vela loses the front.
            #expect(popover.behavior == .semitransient)

            let content = try #require(popover.contentViewController?.view)
            let panel = try #require(content.window)
            let field = try #require(PickerHost.findAll(in: content) { $0 is NSTextField && ($0 as? NSTextField)?.isEditable == true }.first as? NSTextField)
            #expect(field.stringValue == "Before")
            panel.makeFirstResponder(field)
            let editor = try #require(field.currentEditor() as? NSTextView)
            editor.selectAll(nil)
            editor.insertText("After", replacementRange: NSRange(location: NSNotFound, length: 0))
            try await Task.sleep(for: .milliseconds(200))
            #expect(popover.isShown && !shown.closes, "typing leaves it open")
            // SwiftUI sets its own again as the content updates.
            #expect(popover.behavior == .semitransient, "still, after typing")

            let commandReturn = try #require(NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: .command, timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: panel.windowNumber, context: nil, characters: "\r", charactersIgnoringModifiers: "\r", isARepeat: false, keyCode: 36
            ))
            #expect(panel.performKeyEquivalent(with: commandReturn), "⌘Return is Set Topic's")
            // Set, it closes: only a changed topic does that.
            #expect(await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(30)) { shown.closes })
        }
    }
}
#endif
