// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import UserNotifications

/// Posts user-visible notifications for highlights and private messages.
public protocol Notifier: AnyObject {
    /// `line` is the message it's about, when it's about one: clicking the
    /// notification scrolls to it.
    func post(title: String, subtitle: String, body: String, bufferID: BufferID, line: LineReference?, playSound: Bool)
    /// The app icon's badge on iPhone and iPad (0 for none). The Mac's Dock
    /// badge is the Dock tile's, not a notification's.
    func setAppIconBadge(_ count: Int)
}

extension Notifier {
    public func setAppIconBadge(_ count: Int) {}
}

/// Does nothing (demo mode, tests).
public final class SilentNotifier: Notifier {
    public init() {}
    public func post(title: String, subtitle: String, body: String, bufferID: BufferID, line: LineReference?, playSound: Bool) {}
}

/// macOS Notification Center delivery. Clicking a notification shows its
/// message (``onActivate``).
public final class UserNotificationNotifier: NSObject, Notifier, UNUserNotificationCenterDelegate {
    /// A notification was clicked: its buffer, and its message if it's
    /// about one.
    public var onActivate: ((BufferID, LineReference?) -> Void)?
    /// Adds to each notification before it's posted: the app sets this to
    /// attach the channel's and message's App Intents entities
    /// (`appEntityIdentifiers`), so Siri can act on "reply to this". The
    /// `UUID` is the message's line id.
    public static var decorateContent: ((UNMutableNotificationContent, BufferID, UUID?) -> Void)?
    private var authorizationRequested = false
    private var authorized = false

    /// Whether there's a notification center to use: only inside an app.
    /// A test process has no app bundle, and on iOS asking for the center
    /// there stops the process.
    static let isAvailable = Bundle.main.bundleURL.pathExtension == "app"

    public override init() {
        super.init()
        if Self.isAvailable { UNUserNotificationCenter.current().delegate = self }
    }

    public func setAppIconBadge(_ count: Int) {
        guard Self.isAvailable else { return }
        UNUserNotificationCenter.current().setBadgeCount(count) { _ in }
    }

    public func post(title: String, subtitle: String, body: String, bufferID: BufferID, line: LineReference?, playSound: Bool) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.subtitle = subtitle
        content.body = body
        content.threadIdentifier = bufferID.description
        content.userInfo = Self.userInfo(bufferID: bufferID, line: line)
        if playSound { content.sound = .default }
        Self.decorateContent?(content, bufferID, line?.id)
        let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)

        guard Self.isAvailable else { return }
        if authorized {
            UNUserNotificationCenter.current().add(request)
            return
        }
        guard !authorizationRequested else { return }
        authorizationRequested = true
        Task {
            let granted = (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
            self.authorized = granted
            if granted { try? await UNUserNotificationCenter.current().add(request) }
        }
    }

    public nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        guard let target = Self.target(from: response.notification.request.content.userInfo) else { return }
        await MainActor.run { self.onActivate?(target.bufferID, target.line) }
    }

    public nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }

    // MARK: What a notification carries

    /// What a notification's `userInfo` holds: its buffer, and its
    /// message's line id, time and msgid when it's about one. Property-list
    /// values only.
    nonisolated static func userInfo(bufferID: BufferID, line: LineReference?) -> [String: Any] {
        var info: [String: Any] = ["networkID": bufferID.networkID.uuidString, "buffer": bufferID.foldedName]
        if let line {
            info["lineID"] = line.id.uuidString
            info["lineTime"] = line.time.timeIntervalSince1970
            if let msgid = line.msgid { info["msgid"] = msgid }
        }
        return info
    }

    /// The buffer and message a clicked notification is about, from its
    /// `userInfo` (``userInfo(bufferID:line:)``). A notification from before
    /// messages were carried has only its buffer.
    nonisolated static func target(from info: [AnyHashable: Any]) -> (bufferID: BufferID, line: LineReference?)? {
        guard let network = (info["networkID"] as? String).flatMap(UUID.init(uuidString:)),
              let buffer = info["buffer"] as? String else { return nil }
        var line: LineReference?
        if let id = (info["lineID"] as? String).flatMap(UUID.init(uuidString:)), let time = info["lineTime"] as? Double {
            line = LineReference(id: id, time: Date(timeIntervalSince1970: time), msgid: info["msgid"] as? String)
        }
        return (BufferID(networkID: network, foldedName: buffer), line)
    }
}
