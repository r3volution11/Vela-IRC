// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Dispatch
#if os(iOS)
import UIKit
#endif
import VelaMedia

/// How hard the system is asking apps to give memory back.
nonisolated enum MemoryPressureLevel: Sendable {
    /// Trim caches to about half.
    case warning
    /// Drop everything that isn't on screen. Views keep what they draw, so
    /// only rows scrolled back to decode again.
    case critical

    /// The share of each cache to keep.
    var keptFraction: Double {
        switch self {
        case .warning: 0.5
        case .critical: 0
        }
    }
}

/// Trims Vela's in-memory caches when macOS reports memory pressure.
///
/// The media caches are always trimmed; other caches (each list's
/// `MessageTextCache`) register themselves and are held weakly. Listening
/// starts with the first registration. Handlers whose objects are gone are
/// forgotten as others register, so lists opened and closed all day (and
/// tiles) don't pile them up between memory warnings.
final class MemoryPressureMonitor {
    static let shared = MemoryPressureMonitor(trimsMediaCaches: true)

    private struct Handler {
        /// Whether its object is still there.
        let isAlive: () -> Bool
        /// Trims it; false once its object is gone.
        let trim: (MemoryPressureLevel) -> Bool
    }

    private var handlers: [Handler] = []
    private var source: DispatchSourceMemoryPressure?

    /// How many handlers are kept (the media caches' and live objects'),
    /// for tests.
    var handlerCount: Int { handlers.count }

    init(trimsMediaCaches: Bool = false) {
        guard trimsMediaCaches else { return }
        handlers.append(Handler(isAlive: { true }) { level in
            EmbedMemory.shared.trim(for: level)
            BlurredMedia.trim(for: level)
            LoopingPlayerPool.shared.trim(for: level)
            Task {
                if level == .critical {
                    await ImageLoader.shared.removeAllCachedImages()
                } else {
                    await ImageLoader.shared.trimCaches(keeping: level.keptFraction)
                }
            }
            return true
        })
    }

    /// Calls `trim` on `object` under memory pressure, for as long as it
    /// lives. Forgets the handlers of objects that are gone.
    func register<Object: AnyObject>(_ object: Object, trim: @escaping (Object, MemoryPressureLevel) -> Void) {
        startListening()
        handlers.removeAll { !$0.isAlive() }
        handlers.append(Handler(isAlive: { [weak object] in object != nil }) { [weak object] level in
            guard let object else { return false }
            trim(object, level)
            return true
        })
    }

    /// Runs every handler, forgetting those whose objects are gone.
    func handle(_ level: MemoryPressureLevel) {
        handlers = handlers.filter { $0.trim(level) }
    }

    private func startListening() {
        guard source == nil else { return }
        let source = DispatchSource.makeMemoryPressureSource(eventMask: [.warning, .critical], queue: .main)
        source.setEventHandler { [weak self, weak source] in
            guard let event = source?.data else { return }
            MainActor.assumeIsolated {
                self?.handle(event.contains(.critical) ? .critical : .warning)
            }
        }
        source.activate()
        self.source = source
        #if os(iOS)
        // iOS's own warning comes just before it ends apps to free memory:
        // drop everything that isn't on screen.
        memoryWarning = NotificationCenter.default.addObserver(
            forName: UIApplication.didReceiveMemoryWarningNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.handle(.critical) }
        }
        #endif
    }

    #if os(iOS)
    private var memoryWarning: (any NSObjectProtocol)?
    #endif
}
