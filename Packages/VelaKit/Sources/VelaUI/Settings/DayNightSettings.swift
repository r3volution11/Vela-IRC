// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import MapKit
import SwiftUI
import VelaCore
import VelaFoundation
import VelaStore
import VelaTheme

/// Settings → Appearance → Day and Night: one theme, or a day and a night
/// theme that switch with the system, at sunrise and sunset, or at set
/// times (`appearance.switching`).
struct DayNightSection: View {
    @Environment(AppModel.self) private var app
    @State private var choosingPlace = false

    var body: some View {
        @Bindable var settings = app.settings
        let switching = settings[.appearanceSwitching]

        SettingsSection("Day and Night") {
            SettingsMenuRow(
                title: "Switch themes",
                detail: Self.detail(for: switching),
                selection: $settings[.appearanceSwitching],
                options: [
                    (.fixed, "Never"),
                    (.system, "With Light and Dark Mode"),
                    (.sun, "At sunrise and sunset"),
                    (.times, "At set times"),
                ]
            )
            if switching == .fixed {
                SettingsRow("Theme", labelsControl: true) {
                    ThemeReferencePicker(key: .appearanceTheme, preferredKind: nil, label: "Theme")
                }
            } else {
                let byMode = switching == .system
                SettingsRow(byMode ? "Light Mode theme" : "Day theme", labelsControl: true) {
                    ThemeReferencePicker(key: .appearanceDayTheme, preferredKind: .light, label: byMode ? "Light Mode theme" : "Day theme")
                }
                SettingsRow(byMode ? "Dark Mode theme" : "Night theme", labelsControl: true) {
                    ThemeReferencePicker(key: .appearanceNightTheme, preferredKind: .dark, label: byMode ? "Dark Mode theme" : "Night theme")
                }
            }
            switch switching {
            case .sun: sunRows
            case .times: timesRows
            case .fixed, .system: EmptyView()
            }
        }
        .sheet(isPresented: $choosingPlace) {
            PlaceSearchView { place in
                app.daylight.use(place)
            }
            .sheetCorners()
            .takesKeysFromBehind()
        }
    }

    static func detail(for switching: ThemeSwitching) -> String {
        switch switching {
        case .fixed: "One theme, whatever the time or the system's appearance."
        case .system: "The day theme in Light Mode and the night theme in Dark Mode, as your \(DeviceWords.device) switches."
        case .sun: "The day theme from sunrise to sunset where you are, and the night theme after."
        case .times: "The day theme from one time to another, and the night theme the rest of the day."
        }
    }

    // MARK: Sunrise and sunset

    @ViewBuilder
    private var sunRows: some View {
        @Bindable var settings = app.settings
        let daylight = app.daylight
        SettingsRow("Place", detail: placeDetail, labelsControl: true) {
            Menu {
                Button("Time Zone (\(DaylightController.timeZonePlace(.current).name))") { daylight.useTimeZone() }
                Button(daylight.isLocating ? "Your Location (Finding…)" : "Your Location") { daylight.useLocation() }
                Button("Choose a Place…") { choosingPlace = true }
            } label: {
                Text(placeLabel)
            }
            .menuStyle(.button)
            .fixedSize()
            .accessibilityLabel("Place for sunrise and sunset: \(placeLabel)")
        }
        if let problem = daylight.locationProblem {
            SettingsCallout(.warning, "Couldn't use your location", message: problem)
        }
        SettingsMenuRow(
            title: "Switch to the day theme",
            selection: $settings[.appearanceSunriseOffset],
            options: Self.offsetOptions(around: "sunrise", including: settings[.appearanceSunriseOffset])
        )
        SettingsMenuRow(
            title: "Switch to the night theme",
            detail: "An hour after sunset waits until it's truly dark.",
            selection: $settings[.appearanceSunsetOffset],
            options: Self.offsetOptions(around: "sunset", including: settings[.appearanceSunsetOffset])
        )
    }

    private var placeLabel: String {
        let daylight = app.daylight
        switch daylight.place.source {
        case .timeZone: return "Time Zone (\(daylight.resolvedPlace.name))"
        case .location: return daylight.place.located == nil ? "Your Location (Finding…)" : "Your Location"
        case .chosen: return daylight.place.chosen?.name ?? "Choose a Place…"
        }
    }

    private var placeDetail: String {
        var parts: [String] = []
        if let today = app.daylight.todaysSwitches, let day = today.dayStarts, let night = today.nightStarts {
            parts.append("Today, day starts at \(day.formatted(date: .omitted, time: .shortened)) and night at \(night.formatted(date: .omitted, time: .shortened)).")
        }
        parts.append("Worked out on this \(DeviceWords.device), which keeps the place to itself: it doesn't go online or sync.")
        return parts.joined(separator: " ")
    }

    /// Three hours either side of `event`, in quarter hours, plus the
    /// current value if settings.json holds an odd one.
    static func offsetOptions(around event: String, including current: Int) -> [(value: Int, label: String)] {
        var values = Array(stride(from: -180, through: 180, by: 15))
        if !values.contains(current) {
            values.append(current)
            values.sort()
        }
        return values.map { ($0, offsetLabel($0, around: event)) }
    }

    /// -75 → "1 hour 15 minutes before sunset".
    static func offsetLabel(_ minutes: Int, around event: String) -> String {
        guard minutes != 0 else { return "At \(event)" }
        let size = abs(minutes)
        var parts: [String] = []
        if size >= 60 { parts.append(size / 60 == 1 ? "1 hour" : "\(size / 60) hours") }
        if size % 60 != 0 { parts.append("\(size % 60) minutes") }
        return "\(parts.joined(separator: " ")) \(minutes < 0 ? "before" : "after") \(event)"
    }

    // MARK: Set times

    @ViewBuilder
    private var timesRows: some View {
        SettingsRow("Day starts", labelsControl: true) {
            DatePicker("Day starts", selection: clockBinding(.appearanceDayStarts, fallback: 7 * 60), displayedComponents: .hourAndMinute)
                .labelsHidden()
                .fixedSize()
        }
        SettingsRow("Night starts", labelsControl: true) {
            DatePicker("Night starts", selection: clockBinding(.appearanceNightStarts, fallback: 19 * 60), displayedComponents: .hourAndMinute)
                .labelsHidden()
                .fixedSize()
        }
    }

    /// "HH:MM" in settings.json, as a time today for a date picker.
    private func clockBinding(_ key: SettingKey<String>, fallback: Int) -> Binding<Date> {
        let settings = app.settings
        return Binding(
            get: {
                let minutes = DaylightSchedule.minutes(fromClockTime: settings[key]) ?? fallback
                return Calendar.current.startOfDay(for: .now).addingTimeInterval(Double(minutes) * 60)
            },
            set: { date in
                let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
                settings[key] = DaylightSchedule.clockTime(fromMinutes: (parts.hour ?? 0) * 60 + (parts.minute ?? 0))
            }
        )
    }
}

/// Settings → Appearance → High Contrast: when Vela Night or Vela Day High
/// Contrast stands in for the chosen theme (`appearance.increaseContrast`).
struct HighContrastSection: View {
    @Environment(AppModel.self) private var app
    @Environment(ThemeStore.self) private var themeStore

    var body: some View {
        @Bindable var settings = app.settings
        SettingsSection("High Contrast", footer: Self.footer) {
            SettingsMenuRow(
                title: "Use a high-contrast theme",
                detail: "Vela Night High Contrast in place of a dark theme, Vela Day High Contrast in place of a light one.",
                selection: $settings[.appearanceIncreaseContrast],
                options: [(.system, "With Increase Contrast"), (.always, "Always"), (.never, "Never")]
            )
            if let current = themeStore.currentInfo, let chosen = themeStore.chosenInfo, current.isHighContrast {
                SettingsCallout(.info, "Using \(current.name)", message: "In place of \(chosen.name).")
            }
        }
    }

    static var footer: String {
        #if os(macOS)
        "Increase Contrast is in System Settings → Accessibility → Display."
        #else
        "Increase Contrast is in Settings → Accessibility → Display & Text Size."
        #endif
    }
}

/// A menu of themes for a theme setting, with themes of `preferredKind`
/// first (light ones for the day, dark ones for the night). Every theme is
/// offered: a dark theme by day is anyone's choice.
struct ThemeReferencePicker: View {
    @Environment(AppModel.self) private var app
    @Environment(ThemeStore.self) private var themeStore
    let key: SettingKey<String>
    let preferredKind: ThemeKind?
    let label: String

    var body: some View {
        let reference = app.settings[key]
        let resolvedID = themeStore.info(for: reference)?.id
        Picker(label, selection: Binding(
            get: { resolvedID ?? reference },
            set: { id in app.settings[key] = themeStore.themes.first { $0.id == id }?.name ?? id }
        )) {
            if resolvedID == nil {
                Text("\(reference) (missing)").tag(reference)
            }
            if let preferredKind {
                let other: ThemeKind = preferredKind == .light ? .dark : .light
                Section(Self.title(for: preferredKind)) { options(of: preferredKind) }
                Section(Self.title(for: other)) { options(of: other) }
            } else {
                ForEach(themeStore.themes) { Text($0.name).tag($0.id) }
            }
        }
        .labelsHidden()
        .pickerStyle(.menu)
        .fixedSize()
    }

    private func options(of kind: ThemeKind) -> some View {
        ForEach(themeStore.themes.filter { $0.kind == kind }) { Text($0.name).tag($0.id) }
    }

    private static func title(for kind: ThemeKind) -> String {
        kind == .light ? "Light" : "Dark"
    }
}

/// Choose a Place…: a city from Apple's geocoder, or coordinates typed in.
struct PlaceSearchView: View {
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss
    let onChoose: (NamedPlace) -> Void

    @State private var query = ""
    @State private var results: [NamedPlace] = []
    @State private var isSearching = false
    @State private var problem: String?
    @State private var search: Task<Void, Never>?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Choose a Place")
                .font(.ui(size: 15, weight: .semibold))
                .foregroundStyle(theme[ThemeKey.settingsForeground])
                .accessibilityAddTraits(.isHeader)
            Text("Type a city, or coordinates such as 39.77, -86.16. Searching sends only what you type to Apple, and only when you search.")
                .font(.ui(size: 12))
                .foregroundStyle(theme[ThemeKey.settingsSecondaryForeground])
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                ThemedTextField("City or coordinates", text: $query, accessibilityName: "City or coordinates", onSubmit: runSearch)
                Button("Search", action: runSearch)
                    .buttonStyle(ThemedButtonStyle(prominent: true))
                    .disabled(query.trimmingCharacters(in: .whitespaces).isEmpty || isSearching)
            }
            if isSearching {
                ProgressView().controlSize(.small)
            }
            if let problem {
                Text(problem)
                    .font(.ui(size: 12))
                    .foregroundStyle(theme[ThemeKey.settingsSecondaryForeground])
            }
            ForEach(Array(results.enumerated()), id: \.offset) { _, place in
                Button {
                    onChoose(place)
                    dismiss()
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(place.name)
                            .font(.ui(size: 13, weight: .medium))
                            .foregroundStyle(theme[ThemeKey.settingsForeground])
                        Text(Self.format(place.coordinate))
                            .font(.ui(size: 11))
                            .foregroundStyle(theme[ThemeKey.settingsSecondaryForeground])
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(place.name), \(Self.format(place.coordinate))")
            }
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                    .buttonStyle(ThemedButtonStyle())
                    .keyboardShortcut(.cancelAction)
            }
        }
        .padding(20)
        #if os(macOS)
        .frame(minWidth: 360, idealWidth: 420)
        #endif
        .sheetBackground(theme[ThemeKey.settingsBackground])
        .onDisappear { search?.cancel() }
    }

    private func runSearch() {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        problem = nil
        if let coordinate = Self.coordinate(from: text) {
            results = [NamedPlace(name: Self.format(coordinate), coordinate: coordinate)]
            return
        }
        guard let request = MKGeocodingRequest(addressString: text) else {
            problem = "Type a city's name."
            return
        }
        search?.cancel()
        isSearching = true
        search = Task {
            defer { isSearching = false }
            do {
                let items = try await request.mapItems
                guard !Task.isCancelled else { return }
                results = items.prefix(8).map { item in
                    let coordinate = item.location.coordinate
                    let name = item.addressRepresentations?.cityWithContext ?? item.name ?? text
                    return NamedPlace(name: name, coordinate: GeoCoordinate(latitude: coordinate.latitude, longitude: coordinate.longitude))
                }
                if results.isEmpty { problem = "No places found for “\(text)”." }
            } catch {
                guard !Task.isCancelled else { return }
                results = []
                problem = "Couldn't search: \(error.localizedDescription)"
            }
        }
    }

    /// "39.77, -86.16" (or with a space instead of the comma).
    static func coordinate(from text: String) -> GeoCoordinate? {
        let parts = text.split(whereSeparator: { $0 == "," || $0 == " " }).filter { !$0.isEmpty }
        guard parts.count == 2, let latitude = Double(parts[0]), let longitude = Double(parts[1]) else { return nil }
        let coordinate = GeoCoordinate(latitude: latitude, longitude: longitude)
        return coordinate.isValid ? coordinate : nil
    }

    static func format(_ coordinate: GeoCoordinate) -> String {
        String(format: "%.2f, %.2f", coordinate.latitude, coordinate.longitude)
    }
}
