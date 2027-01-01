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

/// Whether the system lets Vela post notifications.
enum NotificationPermission {
    case notAsked, denied, allowed
}

/// What Vela needs of the system's notification center, so tests can stand
/// in for it.
protocol NotificationCenterClient: AnyObject {
    /// As it is now: people change it in Settings while Vela is open.
    func permission() async -> NotificationPermission
    /// Asks, and answers whether it was allowed.
    func requestPermission() async -> Bool
    func add(_ request: UNNotificationRequest) async
}

private final class SystemNotificationCenter: NotificationCenterClient {
    func permission() async -> NotificationPermission {
        switch await UNUserNotificationCenter.current().notificationSettings().authorizationStatus {
        case .notDetermined: .notAsked
        case .denied: .denied
        default: .allowed
        }
    }

    func requestPermission() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
    }

    func add(_ request: UNNotificationRequest) async {
        try? await UNUserNotificationCenter.current().add(request)
    }
}

/// Notification Center delivery, on the Mac, iPhone and iPad. Clicking or
/// tapping a notification shows its message (``onActivate``).
public final class UserNotificationNotifier: NSObject, Notifier, UNUserNotificationCenterDelegate {
    /// A notification was clicked: its buffer, and its message if it's
    /// about one. One clicked before this is set (it opened Vela) waits
    /// for it.
    public var onActivate: ((BufferID, LineReference?) -> Void)? {
        didSet {
            guard let onActivate, let target = waitingActivation else { return }
            waitingActivation = nil
            onActivate(target.bufferID, target.line)
        }
    }
    /// Adds to each notification before it's posted: the app sets this to
    /// attach the channel's and message's App Intents entities
    /// (`appEntityIdentifiers`), so Siri can act on "reply to this". The
    /// `UUID` is the message's line id.
    public static var decorateContent: ((UNMutableNotificationContent, BufferID, UUID?) -> Void)?

    private let center: (any NotificationCenterClient)?
    private var waitingActivation: (bufferID: BufferID, line: LineReference?)?
    /// Posted in turn by ``delivery``: they wait here while the system
    /// asks for permission.
    private var waiting: [UNNotificationRequest] = []
    private var delivery: Task<Void, Never>?
    /// The most that wait for the answer, the newest: it can be a while.
    static let waitingLimit = 5

    /// Whether there's a notification center to use: only inside an app.
    /// A test process has no app bundle, and on iOS asking for the center
    /// there stops the process.
    static let isAvailable = Bundle.main.bundleURL.pathExtension == "app"

    public override convenience init() {
        self.init(center: Self.isAvailable ? SystemNotificationCenter() : nil)
        if Self.isAvailable { UNUserNotificationCenter.current().delegate = self }
    }

    init(center: (any NotificationCenterClient)?) {
        self.center = center
        super.init()
    }

    public func setAppIconBadge(_ count: Int) {
        guard Self.isAvailable else { return }
        UNUserNotificationCenter.current().setBadgeCount(count) { _ in }
    }

    public func post(title: String, subtitle: String, body: String, bufferID: BufferID, line: LineReference?, playSound: Bool) {
        guard let center else { return }
        let content = UNMutableNotificationContent()
        content.title = title
        content.subtitle = subtitle
        content.body = body
        content.threadIdentifier = bufferID.description
        content.userInfo = Self.userInfo(bufferID: bufferID, line: line)
        if playSound { content.sound = .default }
        Self.decorateContent?(content, bufferID, line?.id)
        waiting.append(UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil))
        guard delivery == nil else {
            if waiting.count > Self.waitingLimit { waiting.removeFirst(waiting.count - Self.waitingLimit) }
            return
        }
        delivery = Task { [weak self] in
            await self?.deliverWaiting(to: center)
            self?.delivery = nil
        }
    }

    /// Goes by the system's setting each time: turned on in Settings, it
    /// holds from the next message, without opening Vela again (#299).
    private func deliverWaiting(to center: any NotificationCenterClient) async {
        while !waiting.isEmpty {
            var permission = await center.permission()
            if permission == .notAsked { permission = await center.requestPermission() ? .allowed : .denied }
            guard permission == .allowed else {
                waiting = []
                return
            }
            guard !waiting.isEmpty else { return }
            await center.add(waiting.removeFirst())
        }
    }

    // The delegate's methods take the system's completion handlers, called
    // on the main thread: as `async` methods, Swift called them from a
    // background one, where UIKit stops the app, so tapping a notification
    // crashed Vela on iPhone and iPad (#298).

    public nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        received(response.notification.request.content.userInfo, completionHandler: completionHandler)
    }

    /// A notification with `userInfo` was clicked, told on any thread.
    nonisolated func received(_ userInfo: [AnyHashable: Any], completionHandler: @escaping () -> Void) {
        let target = Self.target(from: userInfo)
        nonisolated(unsafe) let completionHandler = completionHandler
        Self.onMain {
            if let target { self.activate(target.bufferID, line: target.line) }
            completionHandler()
        }
    }

    public nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        nonisolated(unsafe) let completionHandler = completionHandler
        Self.onMain { completionHandler([.banner, .sound]) }
    }

    private func activate(_ bufferID: BufferID, line: LineReference?) {
        if let onActivate { onActivate(bufferID, line) } else { waitingActivation = (bufferID, line) }
    }

    private nonisolated static func onMain(_ body: @escaping @MainActor @Sendable () -> Void) {
        if Thread.isMainThread {
            MainActor.assumeIsolated(body)
        } else {
            DispatchQueue.main.async(execute: body)
        }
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
