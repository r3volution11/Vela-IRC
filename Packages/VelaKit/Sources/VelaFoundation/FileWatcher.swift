// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

#if os(macOS)
import CoreServices
#endif
import Foundation

/// Watches a directory and reports the paths of files that changed in it.
///
/// - **macOS** uses FSEvents with file-level events, which catches both
///   atomic saves (write to a temp file, then rename) and in-place writes,
///   the two ways editors save. It watches the whole tree.
/// - **iOS** watches the directory itself with a dispatch source and
///   compares each file's size and modification date. That catches files
///   added, removed or replaced, which is how anything outside Vela can
///   change its files there (the Files app and iCloud save atomically). It
///   doesn't look into subfolders, and it misses an in-place write that
///   doesn't touch the directory, which only Vela itself makes.
///
/// Events are coalesced over `latency` seconds; the first one after a quiet
/// spell is reported at once on macOS and after `latency` on iOS. The
/// handler runs on a private utility queue.
public final class FileWatcher: @unchecked Sendable {
    public typealias Handler = @Sendable ([URL]) -> Void

    private let url: URL
    private let latency: TimeInterval
    private let handler: Handler
    private let queue = DispatchQueue(label: "vela.filewatcher", qos: .utility)
    #if os(macOS)
    private var stream: FSEventStreamRef?
    #else
    private var source: DispatchSourceFileSystemObject?
    private var stamps: [String: Stamp] = [:]
    private var pendingScan: DispatchWorkItem?
    #endif

    public init(directory url: URL, latency: TimeInterval = 0.15, handler: @escaping Handler) {
        self.url = url
        self.latency = latency
        self.handler = handler
        queue.setSpecific(key: Self.queueKey, value: ())
    }

    deinit { stop() }

    public func start() {
        queue.sync { startOnQueue() }
    }

    public func stop() {
        if DispatchQueue.getSpecific(key: Self.queueKey) != nil {
            stopOnQueue()
        } else {
            queue.sync { stopOnQueue() }
        }
    }

    private static let queueKey = DispatchSpecificKey<Void>()

    #if os(macOS)
    private func startOnQueue() {
        guard stream == nil else { return }
        var context = FSEventStreamContext(
            version: 0,
            info: Unmanaged.passUnretained(self).toOpaque(),
            retain: nil,
            release: nil,
            copyDescription: nil
        )
        let callback: FSEventStreamCallback = { _, info, count, paths, _, _ in
            guard let info else { return }
            let watcher = Unmanaged<FileWatcher>.fromOpaque(info).takeUnretainedValue()
            let cfPaths = unsafeBitCast(paths, to: NSArray.self)
            var urls: [URL] = []
            for index in 0..<count {
                if let path = cfPaths[index] as? String {
                    urls.append(URL(fileURLWithPath: path))
                }
            }
            watcher.handler(urls)
        }
        let flags = UInt32(
            kFSEventStreamCreateFlagFileEvents
                | kFSEventStreamCreateFlagUseCFTypes
                | kFSEventStreamCreateFlagNoDefer
        )
        guard let created = FSEventStreamCreate(
            kCFAllocatorDefault,
            callback,
            &context,
            [url.path] as CFArray,
            FSEventStreamEventId(kFSEventStreamEventIdSinceNow),
            latency,
            flags
        ) else { return }
        FSEventStreamSetDispatchQueue(created, queue)
        FSEventStreamStart(created)
        stream = created
    }

    private func stopOnQueue() {
        guard let stream else { return }
        FSEventStreamStop(stream)
        FSEventStreamInvalidate(stream)
        FSEventStreamRelease(stream)
        self.stream = nil
    }
    #else
    /// What a scan compares: a file changed when either differs.
    private struct Stamp: Equatable {
        var modified: Date?
        var size: Int?
    }

    private func startOnQueue() {
        guard source == nil else { return }
        let descriptor = open(url.path, O_EVTONLY)
        guard descriptor >= 0 else { return }
        stamps = Self.stamps(in: url)
        let created = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: descriptor,
            eventMask: [.write, .extend, .attrib, .link, .rename, .delete],
            queue: queue
        )
        created.setEventHandler { [weak self] in self?.scheduleScan() }
        created.setCancelHandler { close(descriptor) }
        created.resume()
        source = created
    }

    private func stopOnQueue() {
        pendingScan?.cancel()
        pendingScan = nil
        source?.cancel()
        source = nil
    }

    /// Scans once per `latency`, however many events arrive in between.
    private func scheduleScan() {
        guard pendingScan == nil else { return }
        let scan = DispatchWorkItem { [weak self] in self?.scan() }
        pendingScan = scan
        queue.asyncAfter(deadline: .now() + latency, execute: scan)
    }

    private func scan() {
        pendingScan = nil
        let current = Self.stamps(in: url)
        let names = Set(current.keys).union(stamps.keys)
        let changed = names.filter { current[$0] != stamps[$0] }.sorted()
        stamps = current
        guard !changed.isEmpty else { return }
        handler(changed.map { url.appendingPathComponent($0) })
    }

    private static func stamps(in directory: URL) -> [String: Stamp] {
        let keys: [URLResourceKey] = [.contentModificationDateKey, .fileSizeKey]
        guard let files = try? FileManager.default.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: keys
        ) else { return [:] }
        var stamps: [String: Stamp] = [:]
        for file in files {
            let values = try? file.resourceValues(forKeys: Set(keys))
            stamps[file.lastPathComponent] = Stamp(modified: values?.contentModificationDate, size: values?.fileSize)
        }
        return stamps
    }
    #endif
}
