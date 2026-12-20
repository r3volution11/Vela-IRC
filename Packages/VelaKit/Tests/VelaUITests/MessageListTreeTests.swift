// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppKit
import SwiftUI
import Testing
@testable import VelaCore
import VelaIntelligence
import VelaIRC
import VelaStore
import VelaTestKit
import VelaTheme
@testable import VelaUI

extension LinkSelectionTests {
    /// What VoiceOver finds in a short conversation's list on the Mac, in
    /// either stack (`ListStackChoice`): a "Messages" group holding the
    /// rows, each row in its own words, and the Messages rotor going
    /// through them. The lazy stack is that group of its own; the stack
    /// that lays out every row (macOS 26) has to be made one, or the list's
    /// name went to every row and each message read as "Messages".
    ///
    /// The column is hosted as in the window (`ChatColumnView`) in an
    /// offscreen window, and its accessibility tree walked from there.
    @MainActor
    @Suite("The message list for VoiceOver, hosted", .serialized)
    struct MessageListTreeTests {
        private final class Hosted {
            let session: NetworkSession
            let buffer: BufferModel
            let window: NSWindow
            let host: NSView

            init(session: NetworkSession, buffer: BufferModel, window: NSWindow, host: NSView) {
                self.session = session
                self.buffer = buffer
                self.window = window
                self.host = host
            }

            func close() {
                window.orderOut(nil)
                window.contentView = nil
            }
        }

        private static var lineNumber = 0

        private static func line(_ nick: String, _ text: String, at time: Date) -> ChatLine {
            lineNumber += 1
            return ChatLine(msgid: "tree-\(lineNumber)", time: time, kind: .message, nick: nick, userHost: "\(nick)@user/\(nick)", text: text, isHistory: true)
        }

        private static let texts = ["message number 0", "message number 1", "message number 2", "message number 3", "the newest line"]

        /// A channel of four lines, the last two unread (so the New line is
        /// among the rows); the fifth comes once the stack is chosen.
        private func host() throws -> Hosted {
            let root = FileManager.default.temporaryDirectory.appendingPathComponent("VelaListTree-\(UUID().uuidString)")
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            let app = AppModel(
                settings: SettingsStore(fileURL: root.appendingPathComponent("settings.json")),
                networkStore: NetworkConfigStore(fileURL: root.appendingPathComponent("networks.json")),
                database: nil,
                isDemo: true
            )
            DemoContent.populate(app)
            app.settings.apply(.focus)
            let session = try #require(app.sessions.first)
            let buffer = session.ensureBuffer(name: "##tree", kind: .channel, persist: false)
            buffer.isJoined = true
            let start = Date().addingTimeInterval(-600)
            buffer.insertSorted((0..<4).map { index in
                Self.line(["ann", "bob"][index % 2], Self.texts[index], at: start.addingTimeInterval(Double(index) * 30))
            })
            buffer.unreadMarkerAfter = start.addingTimeInterval(59)
            app.select(buffer)

            let themeStore = ThemeStore(userThemesDirectory: root.appendingPathComponent("Themes"))
            let view = ChatColumnView()
                .velaEnvironment(app: app, themeStore: themeStore, uiState: UIState(), services: SceneServices(intelligence: .demo()), isPrimary: false)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            let host = NSHostingView(rootView: view)
            host.sizingOptions = []
            let window = NSWindow(contentRect: CGRect(x: -9000, y: -9000, width: 900, height: 640), styleMask: [.borderless], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = host
            window.orderFrontRegardless()
            return Hosted(session: session, buffer: buffer, window: window, host: host)
        }

        private static func findAll(in view: NSView, where matches: (NSView) -> Bool) -> [NSView] {
            (matches(view) ? [view] : []) + view.subviews.flatMap { findAll(in: $0, where: matches) }
        }

        /// An accessibility attribute, read by its getter (SwiftUI's
        /// elements are private classes).
        private static func attribute(_ element: Any, _ name: String) -> Any? {
            guard let element = element as? NSObject, element.responds(to: NSSelectorFromString(name)) else { return nil }
            return element.value(forKey: name)
        }

        private static func string(_ element: Any, _ name: String) -> String {
            let value = attribute(element, name)
            return value as? String ?? (value as? NSAttributedString)?.string ?? ""
        }

        private static func children(_ element: Any) -> [Any] {
            attribute(element, "accessibilityChildren") as? [Any] ?? []
        }

        /// What VoiceOver says for an element: its label, or a static
        /// text's value (where the Mac's texts carry their words).
        private static func words(_ element: Any) -> String {
            let label = string(element, "accessibilityLabel")
            return label.isEmpty ? string(element, "accessibilityValue") : label
        }

        private struct Tree: CustomStringConvertible {
            /// The "Messages" group's rows, by their words; nil when no
            /// element in the list is that group.
            var groupRows: [String]?
            /// Every element in the list read as "Messages".
            var namedMessages: Int
            /// What the Messages rotor goes through, in order, by its
            /// entries' labels. (Each names its row by a SwiftUI loading
            /// token, which nothing in this process turns into the row's
            /// element: VoiceOver does that from outside.)
            var rotorRows: [String]
            /// The list's elements, for a failure's message.
            var dump: String

            var description: String { dump }
        }

        private static func tree(of hosted: Hosted) -> Tree? {
            func rotors(_ element: Any) -> [NSAccessibilityCustomRotor] {
                attribute(element, "accessibilityCustomRotors") as? [NSAccessibilityCustomRotor] ?? []
            }
            func find(_ element: Any, depth: Int = 0) -> Any? {
                guard depth < 40 else { return nil }
                if rotors(element).contains(where: { $0.label == MessageRotor.messages.name }) { return element }
                for child in children(element) { if let found = find(child, depth: depth + 1) { return found } }
                return nil
            }
            guard let list = find(hosted.window) else { return nil }

            var groupRows: [String]?
            var namedMessages = 0
            var dump = ""
            func walk(_ element: Any, depth: Int) {
                guard depth < 40 else { return }
                let said = words(element)
                let elements = children(element)
                dump += String(repeating: "  ", count: depth) + "\(string(element, "accessibilityRole")) \"\(said)\" [\(elements.count)]\n"
                if said == "Messages" {
                    namedMessages += 1
                    if groupRows == nil, !elements.isEmpty { groupRows = elements.map(words) }
                }
                for child in elements { walk(child, depth: depth + 1) }
            }
            walk(list, depth: 0)

            var rotorRows: [String] = []
            if let rotor = rotors(list).first(where: { $0.label == MessageRotor.messages.name }), let search = rotor.itemSearchDelegate {
                var current: NSAccessibilityCustomRotor.ItemResult?
                for _ in 0..<20 {
                    let parameters = NSAccessibilityCustomRotor.SearchParameters()
                    parameters.searchDirection = .next
                    parameters.currentItem = current
                    guard let result = search.rotor(rotor, resultFor: parameters) else { break }
                    rotorRows.append(result.customLabel ?? "")
                    current = result
                }
            }
            return Tree(groupRows: groupRows, namedMessages: namedMessages, rotorRows: rotorRows, dump: dump)
        }

        private static func isRight(_ tree: Tree) -> Bool {
            guard let rows = tree.groupRows, tree.namedMessages == 1 else { return false }
            let saysEach = texts.allSatisfy { text in rows.contains { $0.contains(text) } }
            let rotorSaysEach = tree.rotorRows.count == texts.count && zip(tree.rotorRows, texts).allSatisfy { $0.contains($1) }
            return saysEach && rows.contains("Today") && rotorSaysEach
        }

        nonisolated struct Stack: CustomStringConvertible, Sendable {
            var whole: Bool
            var description: String { whole ? "every row laid out" : "the lazy stack" }
        }

        @Test(arguments: [Stack(whole: true), Stack(whole: false)])
        func aGroupNamedMessagesHoldsTheRowsInTheirOwnWords(_ stack: Stack) async throws {
            EnhancedAccessibility.begin()
            defer { EnhancedAccessibility.end() }
            let hosted = try host()
            defer { hosted.close() }

            var deadline = RunningDeadline(.seconds(30))
            var controller: MessageListController?
            while controller == nil, deadline.hasTimeLeft() {
                try await Task.sleep(for: .milliseconds(100))
                hosted.host.layoutSubtreeIfNeeded()
                controller = Self.findAll(in: hosted.host) { $0 is MessageKeyView }
                    .compactMap { ($0 as? MessageKeyView)?.handler?.controller }
                    .first { $0.buffer === hosted.buffer }
            }
            let list = try #require(controller, "the list's controller")
            // Either stack, whatever this Mac's system: a line arriving
            // runs the list's body, which chooses it.
            list.laysOutShortConversationsWhole = stack.whole
            hosted.session.add(Self.line("ann", Self.texts[4], at: Date()), to: hosted.buffer)

            deadline = RunningDeadline(.seconds(30))
            var tree = Self.tree(of: hosted)
            while !(list.laysOutEveryRow == stack.whole && tree.map(Self.isRight) == true), deadline.hasTimeLeft() {
                try await Task.sleep(for: .milliseconds(100))
                hosted.host.layoutSubtreeIfNeeded()
                tree = Self.tree(of: hosted)
            }
            #expect(list.laysOutEveryRow == stack.whole, "\(stack)")
            let found = try #require(tree, "\(stack): the list, by its Messages rotor")
            #expect(found.namedMessages == 1, "\(stack): one element read as Messages, the list's group, not \(found.namedMessages):\n\(found)")
            let rows = try #require(found.groupRows, "\(stack): a Messages group holding the rows:\n\(found)")
            for text in Self.texts {
                #expect(rows.contains { $0.contains(text) }, "\(stack): a row says \"\(text)\":\n\(found)")
            }
            #expect(rows.contains("Today"), "\(stack): the day's heading keeps its name:\n\(found)")
            #expect(found.rotorRows.count == Self.texts.count, "\(stack): the Messages rotor offers the \(Self.texts.count) messages, not \(found.rotorRows)")
            for (row, text) in zip(found.rotorRows, Self.texts) {
                #expect(row.contains(text), "\(stack): the rotor's \"\(text)\" says so, not \"\(row)\"")
            }
        }
    }
}
