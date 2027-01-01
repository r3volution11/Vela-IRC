// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing
import UserNotifications
@testable import VelaCore

/// Notifications, with a stand-in for the system's center.
@MainActor
@Suite("Notifier")
struct NotifierTests {
    private final class FakeCenter: NotificationCenterClient {
        var current: NotificationPermission
        var timesAsked = 0
        var added: [String] = []
        private var answer: CheckedContinuation<Bool, Never>?

        init(_ permission: NotificationPermission) { current = permission }

        var isAsking: Bool { answer != nil }
        func permission() async -> NotificationPermission { current }
        func requestPermission() async -> Bool {
            timesAsked += 1
            return await withCheckedContinuation { answer = $0 }
        }
        func add(_ request: UNNotificationRequest) async { added.append(request.content.body) }

        func answer(_ allowed: Bool) {
            current = allowed ? .allowed : .denied
            answer?.resume(returning: allowed)
            answer = nil
        }
    }

    private let bufferID = BufferID(networkID: UUID(), foldedName: "#vela")

    private func post(_ body: String, with notifier: UserNotificationNotifier) {
        notifier.post(title: "ada in #vela", subtitle: "Libera.Chat", body: body, bufferID: bufferID, line: nil, playSound: false)
    }

    @Test func everyMentionIsPostedInOrder() async throws {
        let center = FakeCenter(.allowed)
        let notifier = UserNotificationNotifier(center: center)
        let bodies = (1...4).map { "mention \($0)" }
        for body in bodies { post(body, with: notifier) }
        try await waitUntil { center.added.count == 4 }
        #expect(center.added == bodies)
        #expect(center.timesAsked == 0)
    }

    /// Those that came while the system was asking used to be dropped.
    @Test func whatComesWhilePermissionIsAskedForIsPostedOnceAllowed() async throws {
        let center = FakeCenter(.notAsked)
        let notifier = UserNotificationNotifier(center: center)
        post("first", with: notifier)
        try await waitUntil { center.isAsking }
        post("second", with: notifier)
        post("third", with: notifier)
        #expect(center.added.isEmpty)
        center.answer(true)
        try await waitUntil { center.added.count == 3 }
        #expect(center.added == ["first", "second", "third"])
        #expect(center.timesAsked == 1, "asked once")
    }

    @Test func onlyTheNewestWaitForTheAnswer() async throws {
        let center = FakeCenter(.notAsked)
        let notifier = UserNotificationNotifier(center: center)
        post("0", with: notifier)
        try await waitUntil { center.isAsking }
        for number in 1...9 { post("\(number)", with: notifier) }
        center.answer(true)
        try await waitUntil { center.added.last == "9" }
        #expect(center.added == ["5", "6", "7", "8", "9"])
    }

    /// Turned on in Settings after a refusal, without opening Vela again.
    @Test func turnedOnInSettingsTheNextMentionIsPosted() async throws {
        let center = FakeCenter(.notAsked)
        let notifier = UserNotificationNotifier(center: center)
        post("refused", with: notifier)
        try await waitUntil { center.isAsking }
        center.answer(false)
        try await Task.sleep(for: .milliseconds(50))
        #expect(center.added.isEmpty)

        center.current = .allowed
        post("now on", with: notifier)
        try await waitUntil { !center.added.isEmpty }
        #expect(center.added == ["now on"])
        #expect(center.timesAsked == 1, "never asked again")
    }

    // MARK: Clicking one

    /// UIKit stops the app if it's told off the main thread (#298).
    @Test func aClickToldOnAnyThreadIsAnsweredOnTheMainThread() async {
        let notifier = UserNotificationNotifier(center: nil)
        var shown: [BufferID] = []
        notifier.onActivate = { id, _ in shown.append(id) }
        let id = bufferID
        let onMain = await withCheckedContinuation { continuation in
            DispatchQueue.global().async {
                notifier.received(UserNotificationNotifier.userInfo(bufferID: id, line: nil)) {
                    continuation.resume(returning: Thread.isMainThread)
                }
            }
        }
        #expect(onMain)
        #expect(shown == [bufferID])
    }

    @Test func aClickThatOpensVelaWaitsForIt() {
        let notifier = UserNotificationNotifier(center: nil)
        var isDone = false
        notifier.received(UserNotificationNotifier.userInfo(bufferID: bufferID, line: nil)) { isDone = true }
        #expect(isDone)
        var shown: [BufferID] = []
        notifier.onActivate = { id, _ in shown.append(id) }
        #expect(shown == [bufferID])
        notifier.onActivate = { id, _ in shown.append(id) }
        #expect(shown.count == 1, "shown once")
    }

    @Test func aNotificationThatIsntVelasIsStillAnswered() {
        let notifier = UserNotificationNotifier(center: nil)
        var isDone = false
        notifier.received([:]) { isDone = true }
        #expect(isDone)
    }
}
