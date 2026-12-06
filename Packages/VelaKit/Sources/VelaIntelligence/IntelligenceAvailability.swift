// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import FoundationModels
import Observation
import VelaCore
import VelaFoundation

/// Whether Apple Intelligence's on-device model can run on this Mac, and if
/// not, why (in words a person can act on).
nonisolated public enum IntelligenceStatus: Equatable, Sendable {
    case available
    /// Turned off in System Settings → Apple Intelligence & Siri.
    case turnedOff
    /// This Mac can't run Apple Intelligence (it needs Apple silicon).
    case deviceNotEligible
    /// Turned on, but the model is still downloading or getting ready.
    case modelNotReady
    /// The Mac's language isn't one Apple Intelligence supports yet.
    case unsupportedLanguage
    /// Anything else the system reports.
    case unavailable(String)

    public var isAvailable: Bool { self == .available }

    /// The devices Apple Intelligence runs on, for "needs …".
    static var eligibleDevices: String {
        switch DeviceWords.device {
        case "iPhone": "an iPhone 15 Pro or later"
        case "iPad": "an iPad with an M1 or A17 Pro chip or later"
        default: "a Mac with Apple silicon"
        }
    }

    /// A short title, e.g. for a settings row.
    public var title: String {
        switch self {
        case .available: "Apple Intelligence is on"
        case .turnedOff: "Apple Intelligence is off"
        case .deviceNotEligible: "Not available on this \(DeviceWords.device)"
        case .modelNotReady: "Apple Intelligence is getting ready"
        case .unsupportedLanguage: "Language not supported yet"
        case .unavailable: "Apple Intelligence isn't available"
        }
    }

    /// One sentence on what it means and what to do.
    public var detail: String { detail(privateCloudCompute: false) }

    /// ``detail``, saying where summaries are made: with
    /// `privateCloudCompute` (`intelligence.privateCloudCompute` on, on
    /// macOS 27+), long ones go to Private Cloud Compute.
    public func detail(privateCloudCompute: Bool) -> String {
        switch self {
        case .available where privateCloudCompute:
            "Catch Me Up summaries are made on this \(DeviceWords.device), except long ones, which go to Apple's Private Cloud Compute. Nothing else is sent anywhere."
        case .available:
            "Catch Me Up summaries are made on this \(DeviceWords.device). The conversation isn't sent anywhere."
        case .turnedOff:
            "Turn on Apple Intelligence in \(DeviceWords.settingsApp) → Apple Intelligence & Siri to use Catch Me Up and Writing Tools."
        case .deviceNotEligible:
            "Apple Intelligence needs \(Self.eligibleDevices). Translation still works."
        case .modelNotReady:
            "\(DeviceWords.system) is still downloading the Apple Intelligence model. Try again in a little while."
        case .unsupportedLanguage:
            "Apple Intelligence doesn't support your \(DeviceWords.device)'s language yet."
        case .unavailable(let reason):
            reason
        }
    }

    /// Where to fix it, if System Settings can. iPhone and iPad have no
    /// link to Apple Intelligence's settings: the text says where they are.
    public var settingsURL: URL? {
        #if os(macOS)
        switch self {
        case .turnedOff, .unsupportedLanguage:
            URL(string: "x-apple.systempreferences:com.apple.Siri-Settings.extension")
        default:
            nil
        }
        #else
        nil
        #endif
    }
}

/// Tracks ``IntelligenceStatus``. The live instance follows the system
/// model as it changes (`SystemLanguageModel` is observable), so a model
/// that finishes downloading while Vela is in front, or Apple Intelligence
/// turned on in System Settings, shows up at once. It also re-checks
/// whenever Vela becomes active, in case a change slipped by.
@Observable
public final class IntelligenceAvailability {
    public private(set) var status: IntelligenceStatus

    @ObservationIgnored private let probe: () -> IntelligenceStatus
    @ObservationIgnored private let tracksChanges: Bool
    /// One observation of what the probe reads is outstanding at a time.
    @ObservationIgnored private var isTracking = false
    @ObservationIgnored private var observer: AppLifecycle.Observation?

    /// - Parameters:
    ///   - probe: Returns the current status; called on refresh.
    ///   - tracksChanges: Refresh whenever observable state the probe read
    ///     changes (Swift Observation; for the live probe, the system
    ///     model's availability). No polling: the probe runs once per change.
    public init(probe: @escaping () -> IntelligenceStatus, tracksChanges: Bool = false) {
        self.probe = probe
        self.tracksChanges = tracksChanges
        self.status = probe()
        if tracksChanges { refresh() }
    }

    /// A fixed status, for demo mode and tests.
    public static func fixed(_ status: IntelligenceStatus) -> IntelligenceAvailability {
        IntelligenceAvailability { status }
    }

    /// The real status from `SystemLanguageModel.default`, kept current.
    public static func live() -> IntelligenceAvailability {
        let availability = IntelligenceAvailability(probe: systemStatus, tracksChanges: true)
        availability.observer = AppLifecycle.observe { [weak availability] event in
            if event == .becameActive { availability?.refresh() }
        }
        return availability
    }

    public func refresh() {
        let current = read()
        if current != status { status = current }
    }

    /// The probe's answer. While changes are tracked and nothing is
    /// watching yet, it also watches what the probe read, to refresh once
    /// that changes (and watch again then).
    private func read() -> IntelligenceStatus {
        guard tracksChanges, !isTracking else { return probe() }
        isTracking = true
        return withObservationTracking(probe) { [weak self] in
            // Called as the change is made, on whichever thread made it:
            // read the new value afterwards, on the main actor.
            Task { @MainActor in
                self?.isTracking = false
                self?.refresh()
            }
        }
    }

    private static func systemStatus() -> IntelligenceStatus {
        let model = SystemLanguageModel.default
        switch model.availability {
        case .available:
            return model.supportsLocale(Locale.current) ? .available : .unsupportedLanguage
        case .unavailable(.appleIntelligenceNotEnabled):
            return .turnedOff
        case .unavailable(.deviceNotEligible):
            return .deviceNotEligible
        case .unavailable(.modelNotReady):
            return .modelNotReady
        case .unavailable(let reason):
            return .unavailable(String(describing: reason))
        }
    }
}
