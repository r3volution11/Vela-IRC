// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import CoreLocation
import Foundation
import Observation
import VelaFoundation
import VelaStore

/// A named place for sunrise and sunset.
public struct NamedPlace: Codable, Sendable, Equatable {
    public var name: String
    public var coordinate: GeoCoordinate
    /// When a location fix was taken (nil for a chosen place).
    public var updated: Date?

    public init(name: String, coordinate: GeoCoordinate, updated: Date? = nil) {
        self.name = name
        self.coordinate = coordinate
        self.updated = updated
    }
}

/// Where Vela works out sunrise and sunset. Kept on this device only, in
/// its user defaults: never in settings.json, never in iCloud.
public struct SunPlace: Codable, Sendable, Equatable {
    public enum Source: String, Codable, Sendable, CaseIterable {
        /// The main city of the device's time zone: no permission needed.
        case timeZone
        /// The device's location, at reduced accuracy (about a city).
        case location
        /// A city or coordinates the person chose.
        case chosen
    }

    public var source: Source = .timeZone
    /// The last location fix, for `.location`.
    public var located: NamedPlace?
    /// The chosen place, for `.chosen`.
    public var chosen: NamedPlace?

    public init(source: Source = .timeZone, located: NamedPlace? = nil, chosen: NamedPlace? = nil) {
        self.source = source
        self.located = located
        self.chosen = chosen
    }
}

/// Whether it's day or night for themes that switch at sunrise and sunset
/// (`appearance.switching` `sun`) or at set times (`times`), and when that
/// changes next. A timer fires at each switch; waking from sleep, a new
/// time zone, a clock change and coming back to the foreground check again.
@MainActor
@Observable
public final class DaylightController {
    /// Day or night now. Always day for `fixed` and `system` switching.
    public private(set) var isDaytime = true
    /// The next switch, when one is scheduled.
    public private(set) var nextChange: Date?
    /// Where sunrise and sunset come from.
    public private(set) var place: SunPlace
    /// Why the device's location isn't available, when it was asked for
    /// and refused.
    public private(set) var locationProblem: String?
    /// True while a location fix is on its way.
    public private(set) var isLocating = false

    @ObservationIgnored private let settings: SettingsStore
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private var timer: Task<Void, Never>?
    @ObservationIgnored private var observers: [(NotificationCenter, NSObjectProtocol)] = []
    @ObservationIgnored private var lifecycle: AppLifecycle.Observation?
    @ObservationIgnored private var locator: Locator?
    @ObservationIgnored private var started = false

    static let placeKey = "VelaSunPlace"
    /// How old a location fix can get before it's refreshed.
    static let locationLifetime: TimeInterval = 24 * 3600

    public init(settings: SettingsStore, defaults: UserDefaults = .standard, now: @escaping () -> Date = Date.init) {
        self.settings = settings
        self.defaults = defaults
        self.now = now
        self.place = defaults.data(forKey: Self.placeKey).flatMap { try? JSONDecoder().decode(SunPlace.self, from: $0) } ?? SunPlace()
        update()
    }

    /// Watches the settings and the clock. Safe to call twice.
    public func start() {
        guard !started else { return }
        started = true
        observeSettings()
        let names: [Notification.Name] = [.NSSystemTimeZoneDidChange, .NSSystemClockDidChange, .NSCalendarDayChanged]
        for name in names {
            let token = NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.update() }
            }
            observers.append((.default, token))
        }
        lifecycle = AppLifecycle.observe { [weak self] event in
            guard event == .resuming || event == .becameActive else { return }
            self?.update()
            self?.refreshLocationIfStale()
        }
        // The settings may have changed since `init` (demo arguments, a
        // sync, an edit to settings.json), and the timer starts here.
        update()
        refreshLocationIfStale()
    }

    public func stop() {
        timer?.cancel()
        timer = nil
        for (center, token) in observers { center.removeObserver(token) }
        observers = []
        lifecycle = nil
        started = false
    }

    // MARK: - The schedule

    /// The schedule for the current settings, or nil when the theme doesn't
    /// switch with the time.
    public var schedule: DaylightSchedule? {
        let timeZone = TimeZone.current
        switch settings[.appearanceSwitching] {
        case .fixed, .system:
            return nil
        case .sun:
            return DaylightSchedule(
                rule: .sun(
                    place: resolvedPlace.coordinate,
                    sunriseOffset: Self.clampedOffset(settings[.appearanceSunriseOffset]),
                    sunsetOffset: Self.clampedOffset(settings[.appearanceSunsetOffset])
                ),
                timeZone: timeZone
            )
        case .times:
            return DaylightSchedule(
                rule: .times(
                    dayStarts: DaylightSchedule.minutes(fromClockTime: settings[.appearanceDayStarts]) ?? 7 * 60,
                    nightStarts: DaylightSchedule.minutes(fromClockTime: settings[.appearanceNightStarts]) ?? 19 * 60
                ),
                timeZone: timeZone
            )
        }
    }

    /// The place sunrise and sunset are worked out for, with a name for
    /// Settings. Falls back to the time zone's city when the chosen source
    /// has nothing yet.
    public var resolvedPlace: NamedPlace {
        switch place.source {
        case .location: if let located = place.located { return located }
        case .chosen: if let chosen = place.chosen { return chosen }
        case .timeZone: break
        }
        return Self.timeZonePlace(TimeZone.current)
    }

    /// The time zone's main city, or a point on its meridian at a middling
    /// latitude for a zone the table doesn't have.
    public static func timeZonePlace(_ timeZone: TimeZone) -> NamedPlace {
        if let coordinate = TimeZoneLocations.coordinate(for: timeZone) {
            return NamedPlace(name: TimeZoneLocations.cityName(for: timeZone), coordinate: coordinate)
        }
        let longitude = Double(timeZone.secondsFromGMT()) / 240
        return NamedPlace(name: timeZone.identifier, coordinate: GeoCoordinate(latitude: 40, longitude: max(-180, min(180, longitude))))
    }

    /// Today's switches, for Settings: when day and night start.
    public var todaysSwitches: (dayStarts: Date?, nightStarts: Date?)? {
        schedule?.todaysSwitches(containing: now())
    }

    /// Re-reads the settings and the clock, and schedules the next switch.
    public func update() {
        timer?.cancel()
        timer = nil
        guard let schedule else {
            if !isDaytime { isDaytime = true }
            if nextChange != nil { nextChange = nil }
            return
        }
        let phase = schedule.phase(at: now())
        if isDaytime != phase.isDaytime { isDaytime = phase.isDaytime }
        // With no switch in the next two days (the polar day or night),
        // look again in six hours.
        let next = phase.nextChange ?? now().addingTimeInterval(6 * 3600)
        if nextChange != phase.nextChange { nextChange = phase.nextChange }
        guard started else { return }
        let delay = max(1, next.timeIntervalSince(now()) + 1)
        timer = Task { [weak self] in
            try? await Task.sleep(for: .seconds(delay))
            guard !Task.isCancelled else { return }
            self?.update()
        }
    }

    static func clampedOffset(_ minutes: Int) -> Int {
        max(-180, min(180, minutes))
    }

    private func observeSettings() {
        withObservationTracking {
            _ = settings[.appearanceSwitching]
            _ = settings[.appearanceSunriseOffset]
            _ = settings[.appearanceSunsetOffset]
            _ = settings[.appearanceDayStarts]
            _ = settings[.appearanceNightStarts]
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in
                guard let self, self.started else { return }
                self.update()
                self.refreshLocationIfStale()
                self.observeSettings()
            }
        }
    }

    // MARK: - The place

    /// Uses the time zone's city.
    public func useTimeZone() {
        setPlace { $0.source = .timeZone }
        locationProblem = nil
    }

    /// Uses a chosen city or coordinates.
    public func use(_ chosen: NamedPlace) {
        setPlace {
            $0.source = .chosen
            $0.chosen = chosen
        }
        locationProblem = nil
    }

    /// Uses the device's location: asks for permission the first time,
    /// then takes one fix at reduced accuracy (about a city).
    public func useLocation() {
        setPlace { $0.source = .location }
        requestLocation()
    }

    private func refreshLocationIfStale() {
        guard place.source == .location, settings[.appearanceSwitching] == .sun else { return }
        let age = place.located?.updated.map { now().timeIntervalSince($0) } ?? .infinity
        if age > Self.locationLifetime { requestLocation() }
    }

    private func requestLocation() {
        guard !isLocating else { return }
        isLocating = true
        locationProblem = nil
        let locator = Locator { [weak self] result in
            guard let self else { return }
            self.isLocating = false
            self.locator = nil
            switch result {
            case .success(let coordinate):
                self.setPlace { $0.located = NamedPlace(name: "Your location", coordinate: coordinate, updated: self.now()) }
            case .failure(let problem):
                self.locationProblem = problem.message
            }
        }
        self.locator = locator
        locator.start()
    }

    private func setPlace(_ change: (inout SunPlace) -> Void) {
        var place = self.place
        change(&place)
        guard place != self.place else { return }
        self.place = place
        if let data = try? JSONEncoder().encode(place) { defaults.set(data, forKey: Self.placeKey) }
        update()
    }
}

// MARK: - Location

/// Why a location fix failed.
struct LocationProblem: Error {
    let message: String
}

/// One location fix at reduced accuracy, asking for permission first if
/// needed.
@MainActor
private final class Locator: NSObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private let completion: @MainActor (Result<GeoCoordinate, LocationProblem>) -> Void
    private var finished = false

    init(completion: @escaping @MainActor (Result<GeoCoordinate, LocationProblem>) -> Void) {
        self.completion = completion
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyReduced
    }

    func start() {
        switch manager.authorizationStatus {
        case .notDetermined:
            manager.requestWhenInUseAuthorization()
        case .denied, .restricted:
            finish(.failure(Self.deniedProblem))
        default:
            manager.requestLocation()
        }
    }

    private func finish(_ result: Result<GeoCoordinate, LocationProblem>) {
        guard !finished else { return }
        finished = true
        completion(result)
    }

    static var deniedProblem: LocationProblem {
        #if os(macOS)
        LocationProblem(message: "Vela isn't allowed to use your location. Turn it on in System Settings → Privacy & Security → Location Services, or use your time zone or a place you choose.")
        #else
        LocationProblem(message: "Vela isn't allowed to use your location. Turn it on in Settings → Privacy & Security → Location Services, or use your time zone or a place you choose.")
        #endif
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        MainActor.assumeIsolated {
            switch status {
            case .notDetermined: break
            case .denied, .restricted: finish(.failure(Self.deniedProblem))
            default: self.manager.requestLocation()
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else { return }
        let coordinate = GeoCoordinate(latitude: location.coordinate.latitude, longitude: location.coordinate.longitude)
        MainActor.assumeIsolated { finish(.success(coordinate)) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: any Error) {
        let message = "Couldn't find your location: \(error.localizedDescription)"
        MainActor.assumeIsolated { finish(.failure(LocationProblem(message: message))) }
    }
}
