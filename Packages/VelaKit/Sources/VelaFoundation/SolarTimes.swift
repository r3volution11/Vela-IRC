// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation

/// A place on Earth, in degrees: north and east are positive.
public struct GeoCoordinate: Sendable, Hashable, Codable {
    public var latitude: Double
    public var longitude: Double

    public init(latitude: Double, longitude: Double) {
        self.latitude = latitude
        self.longitude = longitude
    }

    /// Whether both numbers are on the globe.
    public var isValid: Bool {
        latitude.isFinite && longitude.isFinite && (-90...90).contains(latitude) && (-180...180).contains(longitude)
    }
}

/// Sunrise and sunset for one day at one place, worked out on the device
/// with NOAA's solar equations (good to about a minute away from the
/// poles). Nothing is looked up online.
public enum SolarTimes {
    /// What the sun does on a day.
    public enum Day: Sendable, Equatable {
        /// It rises and sets.
        case normal(sunrise: Date, sunset: Date)
        /// Midnight sun: it never sets.
        case alwaysUp
        /// Polar night: it never rises.
        case alwaysDown
    }

    /// The sun's rise and set on the calendar day containing `date` in
    /// `timeZone`, at `place`. The sun's upper edge at the horizon with
    /// standard refraction (90.833° from overhead), as almanacs give it.
    public static func day(containing date: Date, at place: GeoCoordinate, in timeZone: TimeZone) -> Day {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        guard let year = parts.year, let month = parts.month, let day = parts.day else { return .alwaysDown }

        // 0h UTC of that calendar date.
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC")!
        guard let midnightUTC = utc.date(from: DateComponents(year: year, month: month, day: day)) else { return .alwaysDown }

        let julianMidnight = midnightUTC.timeIntervalSince1970 / 86_400 + 2_440_587.5
        // The sun's position is taken at the place's solar noon.
        let t = (julianMidnight + 0.5 - place.longitude / 360 - 2_451_545) / 36_525
        let sun = position(atCenturies: t)

        let latitude = radians(place.latitude)
        let zenith = radians(90.833)
        let cosHourAngle = cos(zenith) / (cos(latitude) * cos(sun.declination)) - tan(latitude) * tan(sun.declination)
        if cosHourAngle > 1 { return .alwaysDown }
        if cosHourAngle < -1 { return .alwaysUp }
        let hourAngle = degrees(acos(cosHourAngle))

        // Minutes after 0h UTC.
        let solarNoon = 720 - 4 * place.longitude - sun.equationOfTime
        let sunrise = solarNoon - 4 * hourAngle
        let sunset = solarNoon + 4 * hourAngle
        return .normal(
            sunrise: midnightUTC.addingTimeInterval(sunrise * 60),
            sunset: midnightUTC.addingTimeInterval(sunset * 60)
        )
    }

    /// The sun's declination (radians) and the equation of time (minutes)
    /// at `t` Julian centuries since J2000.
    private static func position(atCenturies t: Double) -> (declination: Double, equationOfTime: Double) {
        let meanLongitude = radians((280.46646 + t * (36_000.76983 + t * 0.0003032)).truncatingRemainder(dividingBy: 360))
        let meanAnomaly = radians(357.52911 + t * (35_999.05029 - 0.0001537 * t))
        let eccentricity = 0.016708634 - t * (0.000042037 + 0.0000001267 * t)
        let center = sin(meanAnomaly) * (1.914602 - t * (0.004817 + 0.000014 * t))
            + sin(2 * meanAnomaly) * (0.019993 - 0.000101 * t)
            + sin(3 * meanAnomaly) * 0.000289
        let trueLongitude = degrees(meanLongitude) + center
        let omega = radians(125.04 - 1_934.136 * t)
        let apparentLongitude = radians(trueLongitude - 0.00569 - 0.00478 * sin(omega))
        let meanObliquity = 23 + (26 + (21.448 - t * (46.815 + t * (0.00059 - t * 0.001813))) / 60) / 60
        let obliquity = radians(meanObliquity + 0.00256 * cos(omega))
        let declination = asin(sin(obliquity) * sin(apparentLongitude))

        let y = pow(tan(obliquity / 2), 2)
        let equationOfTime = 4 * degrees(
            y * sin(2 * meanLongitude)
                - 2 * eccentricity * sin(meanAnomaly)
                + 4 * eccentricity * y * sin(meanAnomaly) * cos(2 * meanLongitude)
                - 0.5 * y * y * sin(4 * meanLongitude)
                - 1.25 * eccentricity * eccentricity * sin(2 * meanAnomaly)
        )
        return (declination, equationOfTime)
    }

    private static func radians(_ degrees: Double) -> Double { degrees * .pi / 180 }
    private static func degrees(_ radians: Double) -> Double { radians * 180 / .pi }
}
