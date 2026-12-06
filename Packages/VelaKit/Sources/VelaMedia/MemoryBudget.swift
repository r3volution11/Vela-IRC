// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation

/// Sizes in-memory caches to the device they run on.
///
/// The budgets in the code are for Macs with 16 GB or more. A Mac with less
/// (in practice 8 GB, the smallest that runs macOS 26) gets half of each, so
/// Vela's caches don't push the rest of the system into swap. Bigger Macs
/// don't get more: the caches only hold what's near the screen.
///
/// iPhones and iPads have no swap, and iOS ends an app that uses much more
/// than half the memory, so they get less: a quarter on 4 GB and smaller
/// (iPhone 11, iPhone SE), three eighths on 6 GB, half on 8 GB and up. A
/// phone's screen shows fewer images at once, too.
public enum MemoryBudget {
    /// What kind of device a budget is for.
    public enum Device: Sendable {
        case mac
        /// iPhone and iPad.
        case touch

        public static var current: Device {
            #if os(iOS)
            .touch
            #else
            .mac
            #endif
        }
    }

    private static let gigabyte: UInt64 = 1024 * 1024 * 1024

    /// Below this much memory, a Mac's budgets are halved. Macs come with
    /// 8 GB, then 16 GB or more, so this splits them cleanly.
    static let fullBudgetMemory: UInt64 = 12 * gigabyte

    /// This device's memory, in bytes.
    public static let physicalMemory = ProcessInfo.processInfo.physicalMemory

    /// The share of a full budget that a device with `physicalMemory`
    /// bytes gets. iPhones and iPads report a little under their nominal
    /// memory, so their tiers split between the sizes they come in.
    public static func scale(forPhysicalMemory physicalMemory: UInt64, device: Device = .current) -> Double {
        switch device {
        case .mac:
            return physicalMemory < fullBudgetMemory ? 0.5 : 1
        case .touch:
            if physicalMemory < 5 * gigabyte { return 0.25 }
            if physicalMemory < 7 * gigabyte { return 0.375 }
            return 0.5
        }
    }

    /// `base` (a byte or entry budget for a 16 GB Mac) scaled to this device.
    public static func scaled(_ base: Int, physicalMemory: UInt64 = MemoryBudget.physicalMemory, device: Device = .current) -> Int {
        max(1, Int((Double(base) * scale(forPhysicalMemory: physicalMemory, device: device)).rounded()))
    }
}
