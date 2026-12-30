// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

#if os(macOS)
import AppKit
#else
import UIKit
#endif
import SwiftUI
import UniformTypeIdentifiers
import VelaCore
import VelaStore
import VelaTheme
import VelaFoundation

/// Theme gallery, light/dark following, theme import and the editor.
struct AppearancePane: View {
    @Environment(AppModel.self) private var app
    @Environment(ThemeStore.self) private var themeStore
    @Environment(\.theme) private var theme
    @Environment(\.openWindow) private var openWindow
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    let navigate: (SettingsPane) -> Void

    @State private var filter: KindFilter = .all
    @LargeText private var isLargeText
    @State private var importResult: ImportResult?
    #if os(iOS)
    @State private var isImportingThemes = false
    #endif
    @State private var themePendingDeletion: ThemeInfo?
    @State private var deletionError: String?

    enum KindFilter: String, CaseIterable {
        case all = "All"
        case dark = "Dark"
        case light = "Light"
        /// Themes made for low vision (`highContrast`).
        case highContrast = "High Contrast"
    }

    struct ImportResult: Equatable {
        var imported: [ThemeInfo]
        var failures: [String]
    }

    var body: some View {
        @Bindable var settings = app.settings
        let switches = settings[.appearanceSwitching] != .fixed

        SettingsPage(
            "Appearance",
            subtitle: "Every surface in Vela is drawn from a theme. Pick one, switch between day and night themes, or make your own.",
            pane: .appearance
        ) {
            QuickPresetsStrip(navigate: navigate)

            if themeStore.draft != nil {
                SettingsCallout(.info, "Previewing an unsaved theme", message: "The Theme Editor is showing its work in progress everywhere. Save or close it to go back to your theme.") {
                    Button("Show Theme Editor") { openWindow(id: WindowID.themeEditor) }
                        .buttonStyle(ThemedButtonStyle())
                }
            }

            messageBox
            menus
                // For `--settings-section menus` (screenshots).
                .id("menus")

            SettingsSection(
                "Theme",
                footer: switches
                    ? "Choosing a theme here makes it the theme for now, by day or at night. \(DeviceWords.openMenuCapitalized) a theme to use it for the other."
                    : nil
            ) {
                // The accent rows come first so they're visible without
                // scrolling past the whole gallery.
                ForEach(accentThemes) { entry in
                    if let palette = AccentActions.palette(for: entry.info, themeStore: themeStore) {
                        AccentRow(palette: palette, mode: entry.mode)
                    }
                }
                gallery
            } accessory: {
                // Each segment as wide as its words: all four as wide as
                // High Contrast don't fit a 375-point iPhone, beside the
                // title or under it. The section's header gives it its own
                // width beside the title, or the whole width under it where
                // the two don't fit (the larger text sizes).
                WordWidthSegmentedPicker(
                    "Show themes",
                    selection: $filter,
                    options: KindFilter.allCases.map { (value: $0, label: $0.rawValue) }
                )
            }

            DayNightSection()
            HighContrastSection()

            // The theme editor and theme files are Mac-only for 2.0.
            #if os(macOS)
            SettingsSection(
                "Make Your Own",
                footer: "Themes are JSON files of color tokens, like VS Code themes. Vela reloads them the moment you save, and keeps the last working version if a file has a mistake."
            ) {
                SettingsRow("Theme Editor", detail: "Change any color with a live preview of the whole app, then save or export it.") {
                    Button("Customize…") { openEditor(base: nil) }
                        .buttonStyle(ThemedButtonStyle(prominent: true))
                }
                SettingsRow("Import a theme", detail: "Vela or VS Code themes (.json), or a VS Code extension (.vsix).") {
                    Button("Import Theme…", action: importThemes)
                        .buttonStyle(ThemedButtonStyle())
                }
                SettingsRow("Themes folder", detail: "Drop theme files here, or edit them in your favorite editor.") {
                    Button("Reveal Themes Folder") { SettingsFiles.openFolder(themeStore.userThemesDirectory) }
                        .buttonStyle(ThemedButtonStyle())
                }
            }
            #else
            SettingsSection("Add Themes") {
                SettingsRow("Import a theme", detail: "Vela or VS Code themes (.json), or a VS Code extension (.vsix), from the Files app.") {
                    Button("Import Theme…") { isImportingThemes = true }
                        .buttonStyle(ThemedButtonStyle())
                        .fileImporter(isPresented: $isImportingThemes, allowedContentTypes: Self.themeFileTypes, allowsMultipleSelection: true) { result in
                            themesPicked(result)
                        }
                }
            }
            #endif

            if let importResult { importCallout(importResult) }
            if let deletionError {
                SettingsCallout(.error, "Couldn't delete the theme", message: deletionError)
            }
            problems

            // The Dock icon on the Mac; the Home Screen icon on iPhone and iPad.
            #if os(macOS)
            DockIconSection()
            #else
            HomeScreenIconSection()
            #endif

            SettingsSection("Holidays") {
                SettingsToggle(
                    "Celebrate holidays",
                    detail: "Snow and Santa on the welcome scene in December, and other small touches on holidays. Vela works them out on this \(DeviceWords.device), from its own date and region.",
                    isOn: $settings[.appearanceCelebrateHolidays]
                )
            }

            SettingsSection("Details") {
                let overrides = AccentCustomizations.handWrittenCount(in: settings[.appearanceColorCustomizations])
                SettingsRow(
                    "Color overrides",
                    detail: overrides == 0
                        ? "Adjust any theme without editing it: add \"appearance.colorCustomizations\" to settings.json, e.g. {\"accent\": \"#FF8A65\"}."
                        : "\(overrides) \(overrides == 1 ? "override" : "overrides") from appearance.colorCustomizations \(overrides == 1 ? "is" : "are") applied on top of your themes."
                ) {
                    #if os(macOS)
                    Button("Open settings.json") { SettingsFiles.openSettingsJSON(app.settings) }
                        .buttonStyle(ThemedButtonStyle())
                    #endif
                }
                SettingsRow("Translucency", detail: translucencyDetail) {
                    SettingsPill(text: "\(theme.name): \(theme.vibrancy.rawValue)\(reduceTransparency && theme.vibrancy != .none ? " (off)" : "")")
                }
            }
        }
        .confirmationDialog(
            "Delete “\(themePendingDeletion?.name ?? "theme")”?",
            isPresented: Binding(
                get: { themePendingDeletion != nil },
                set: { if !$0 { themePendingDeletion = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("Delete Theme", role: .destructive) {
                if let info = themePendingDeletion { delete(info) }
                themePendingDeletion = nil
            }
        } message: {
            Text("The theme file is removed from your Themes folder. This can't be undone.")
        }
    }

    private var translucencyDetail: String {
        var text = "A theme can set \"vibrancy\" to \"sidebar\" to put the sidebar, rail and tab bars on \(DeviceWords.system)'s translucent sidebar material, or to \"window\" to make the whole main window translucent. Its colors tint the material: opaque ones at 70%, ones with their own transparency exactly as written. Themes without it are opaque."
        if reduceTransparency {
            text += " Reduce Transparency is on (\(Platform.isMac ? "System Settings → Accessibility → Display" : "Settings → Accessibility → Display & Text Size")), so every theme is drawn opaque."
        }
        return text
    }

    // MARK: Message box

    /// The message box border: a style for every theme, and a color per
    /// theme (for both themes with Match System Appearance, as for accents).
    private var messageBox: some View {
        @Bindable var settings = app.settings
        let style = settings[.appearanceMessageBoxBorder]
        let detail = switch style {
        case .none: "No border, just the field's background."
        case .subtle: "A quiet line that stays the same while you type."
        case .accent: "The line turns the accent color while you type."
        }
        return SettingsSection("Message Box") {
            SettingsSegmentedRow(
                title: "Border",
                detail: detail,
                selection: $settings[.appearanceMessageBoxBorder],
                options: [(MessageBoxBorder.none, "None"), (.subtle, "Subtle"), (.accent, "Accent when typing")]
            )
            ForEach(accentThemes) { entry in
                if let palette = MessageBoxBorderActions.palette(for: entry.info, themeStore: themeStore) {
                    MessageBoxBorderColorRow(palette: palette, info: entry.info, mode: entry.mode)
                        .themedDisabled(style == MessageBoxBorder.none)
                }
            }
        }
    }

    // MARK: Menus

    private var menus: some View {
        @Bindable var settings = app.settings
        let detail = switch settings[.appearanceMenuIcons] {
        case .none: "Menus show only words."
        case .main: "The most used items have an icon, and the ones to be sure of, such as Remove Channel."
        case .all: "Every item that has an icon shows it."
        }
        return SettingsSection("Menus", footer: "For the menus of channels, networks, messages and people.") {
            SettingsSegmentedRow(
                title: "Icons",
                detail: detail,
                selection: $settings[.appearanceMenuIcons],
                options: [(MenuIcons.none, "None"), (.main, "Main actions"), (.all, "All")]
            )
        }
    }

    // MARK: Gallery

    private var visibleThemes: [ThemeInfo] {
        themeStore.themes.filter { info in
            switch filter {
            case .all: true
            case .dark: info.kind == .dark
            case .light: info.kind == .light
            case .highContrast: info.isHighContrast
            }
        }
    }

    @ViewBuilder
    private var gallery: some View {
        let themes = visibleThemes
        if themes.isEmpty {
            Text(themeStore.themes.isEmpty ? "Loading themes…" : "No \(filter.rawValue.lowercased()) themes.")
                .font(.ui(size: 12))
                .foregroundStyle(theme[ThemeKey.settingsSecondaryForeground])
                .padding(14)
        } else {
            let config = galleryConfig
            // One card to a row at the accessibility text sizes on iPhone
            // and iPad, with room for the theme's name.
            let column = isLargeText ? GridItem(.adaptive(minimum: 280), spacing: 12, alignment: .top)
                : GridItem(.adaptive(minimum: 136, maximum: 190), spacing: 12, alignment: .top)
            LazyVGrid(columns: [column], spacing: 14) {
                ForEach(themes) { info in
                    ThemeCard(
                        info: info,
                        resolved: themeStore.resolvedTheme(for: info),
                        config: config,
                        isCurrent: themeStore.currentInfo?.id == info.id,
                        roles: roles(for: info),
                        problemCount: themeStore.problems(for: info).count
                    ) {
                        select(info)
                    }
                    .contextMenu { contextMenu(for: info) }
                    .accessibilityActions { themeActions(for: info) }
                    // A card a demo can open Settings at (--settings-section vela-day).
                    .id(info.id)
                }
            }
            .padding(12)
        }
    }

    /// The user's own layout, without media, so each card previews "my Vela in this theme".
    private var galleryConfig: LayoutSchematicConfig {
        var config = LayoutSchematicConfig(settings: app.settings)
        config.showMedia = false
        return config
    }

    /// A theme whose accent row shows under the gallery.
    private struct AccentTarget: Identifiable {
        let info: ThemeInfo
        /// "Day" or "Night" (or "Light Mode" and "Dark Mode") when both
        /// themes are shown.
        let mode: String?
        var id: String { info.id }
    }

    /// The words for the day and night themes: "Light Mode" and "Dark
    /// Mode" when they switch with the system, "Day" and "Night" otherwise.
    private var roleNames: (day: String, night: String) {
        app.settings[.appearanceSwitching] == .system ? ("Light Mode", "Dark Mode") : ("Day", "Night")
    }

    /// The themes whose accent rows show under the gallery: the theme in use,
    /// or when themes switch, the day and night themes.
    private var accentThemes: [AccentTarget] {
        let settings = app.settings
        guard settings[.appearanceSwitching] != .fixed else {
            return themeStore.info(for: settings[.appearanceTheme]).map { [AccentTarget(info: $0, mode: nil)] } ?? []
        }
        let night = themeStore.info(for: settings[.appearanceNightTheme])
        let day = themeStore.info(for: settings[.appearanceDayTheme])
        if let night, let day, night.id == day.id { return [AccentTarget(info: night, mode: nil)] }
        let names = roleNames
        return [
            day.map { AccentTarget(info: $0, mode: names.day) },
            night.map { AccentTarget(info: $0, mode: names.night) },
        ].compactMap { $0 }
    }

    private func roles(for info: ThemeInfo) -> [String] {
        guard app.settings[.appearanceSwitching] != .fixed else { return [] }
        let names = roleNames
        var roles: [String] = []
        if info.matches(app.settings[.appearanceDayTheme]) { roles.append(names.day) }
        if info.matches(app.settings[.appearanceNightTheme]) { roles.append(names.night) }
        return roles
    }

    @ViewBuilder
    private func contextMenu(for info: ThemeInfo) -> some View {
        Button("Use “\(info.name)”") { select(info) }
        themeActions(for: info, dividers: true)
    }

    /// The context menu after Use (the card's own action), for the menu
    /// and as VoiceOver's actions on the card: Delete Theme… and the rest
    /// would otherwise be a right-click away only.
    @ViewBuilder
    private func themeActions(for info: ThemeInfo, dividers: Bool = false) -> some View {
        let names = roleNames
        let switches = app.settings[.appearanceSwitching] != .fixed
        Button(switches ? "Use for \(names.day)" : "Use by Day") {
            app.settings[.appearanceDayTheme] = info.name
            if !switches { app.settings[.appearanceSwitching] = .system }
        }
        Button(switches ? "Use for \(names.night)" : "Use at Night") {
            app.settings[.appearanceNightTheme] = info.name
            if !switches { app.settings[.appearanceSwitching] = .system }
        }
        if dividers { Divider() }
        // The theme editor is the Mac's for 2.0: iPhone and iPad have no
        // editor window to open.
        #if os(macOS)
        Button("Customize in Theme Editor…") { openEditor(base: info) }
        #endif
        if info.source == .user {
            #if os(macOS)
            Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([info.url]) }
            if dividers { Divider() }
            #endif
            Button("Delete Theme…", role: .destructive) { themePendingDeletion = info }
        }
    }

    private func select(_ info: ThemeInfo) {
        // Same rule as Select Theme (⌃⌘T): when themes switch, this sets the
        // theme for the part of the day it is now, and switching stays on.
        ThemeFileActions.select(info, settings: app.settings, systemAppearance: themeStore.systemAppearance, isDaytime: themeStore.isDaytime)
    }

    private func delete(_ info: ThemeInfo) {
        do {
            try themeStore.deleteUserTheme(info)
            deletionError = nil
        } catch {
            deletionError = error.localizedDescription
        }
    }

    private func openEditor(base: ThemeInfo?) {
        if let base { ThemeEditorHandoff.shared.requestedBase = base }
        openWindow(id: WindowID.themeEditor)
    }

    // MARK: Import

    #if os(macOS)
    private func importThemes() {
        let panel = NSOpenPanel()
        panel.title = "Import Theme"
        panel.message = "Choose Vela or VS Code themes (.json) or VS Code extensions (.vsix)."
        panel.prompt = "Import"
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.allowedContentTypes = [UTType.json]
            + ["jsonc", "vsix"].compactMap { UTType(filenameExtension: $0) }
        guard panel.runModal() == .OK else { return }
        var imported: [ThemeInfo] = []
        var failures: [String] = []
        for url in panel.urls {
            do {
                imported += try themeStore.importTheme(from: url)
            } catch {
                failures.append("\(url.lastPathComponent): \(error.localizedDescription)")
            }
        }
        importResult = ImportResult(imported: imported, failures: failures)
    }
    #endif

    #if os(iOS)
    static let themeFileTypes: [UTType] = [.json] + ["jsonc", "vsix"].compactMap { UTType(filenameExtension: $0) }

    /// Themes picked in the Files app, imported as the Mac's Import Theme…
    /// does.
    private func themesPicked(_ result: Result<[URL], any Error>) {
        var imported: [ThemeInfo] = []
        var failures: [String] = []
        switch result {
        case .success(let urls):
            for url in urls {
                do {
                    imported += try PickedFiles.withAccess(to: url) { try themeStore.importTheme(from: $0) }
                } catch {
                    failures.append("\(url.lastPathComponent): \(error.localizedDescription)")
                }
            }
        case .failure(let error):
            failures.append(error.localizedDescription)
        }
        importResult = ImportResult(imported: imported, failures: failures)
    }
    #endif

    @ViewBuilder
    private func importCallout(_ result: ImportResult) -> some View {
        if !result.imported.isEmpty {
            let names = result.imported.map { "“\($0.name)”" }.joined(separator: ", ")
            SettingsCallout(.success, "Imported \(names)", message: "Imported themes live in your Themes folder.") {
                if let first = result.imported.first {
                    Button("Use “\(first.name)”") {
                        select(first)
                        importResult = nil
                    }
                    .buttonStyle(ThemedButtonStyle(prominent: true))
                }
                Button("Dismiss") { importResult = nil }
                    .buttonStyle(ThemedButtonStyle())
            }
        }
        if !result.failures.isEmpty {
            SettingsCallout(.error, "Some files couldn't be imported", message: result.failures.joined(separator: "\n")) {
                Button("Dismiss") { importResult = nil }
                    .buttonStyle(ThemedButtonStyle())
            }
        }
    }

    // MARK: Problems

    @ViewBuilder
    private var problems: some View {
        let errors = themeStore.loadErrors.sorted { $0.key.lastPathComponent < $1.key.lastPathComponent }
        ForEach(errors, id: \.key) { url, message in
            SettingsCallout(.error, "Couldn't load \(url.lastPathComponent)", message: message) {
                #if os(macOS)
                Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([url]) }
                    .buttonStyle(ThemedButtonStyle())
                #endif
            }
        }
        // Files that loaded but had parts skipped: typos and unusable values.
        let skipped = themeStore.loadProblems
            .filter { themeStore.loadErrors[$0.key] == nil }
            .sorted { $0.key.lastPathComponent < $1.key.lastPathComponent }
        ForEach(skipped, id: \.key) { url, problems in
            SettingsCallout(
                problems.contains { $0.severity == .error } ? .error : .warning,
                "Parts of \(url.lastPathComponent) were ignored",
                message: problems.map { problems.count > 1 ? "• \($0.message)" : $0.message }.joined(separator: "\n")
                    + "\nThe rest of the theme works."
            ) {
                #if os(macOS)
                Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([url]) }
                    .buttonStyle(ThemedButtonStyle())
                #endif
            }
        }
        if !themeStore.customizationProblems.isEmpty {
            SettingsCallout(
                .warning,
                "Problems in appearance.colorCustomizations",
                message: themeStore.customizationProblems.joined(separator: "\n")
            ) {
                #if os(macOS)
                Button("Open settings.json") { SettingsFiles.openSettingsJSON(app.settings) }
                    .buttonStyle(ThemedButtonStyle())
                #endif
            }
        }
    }
}

/// One theme in the gallery: a miniature window drawn in that theme. The
/// setup guide's Theme page shows them too.
struct ThemeCard: View {
    @Environment(\.theme) private var theme
    /// With Reduce Motion the card doesn't grow under the pointer.
    @Environment(\.reducesMotion) private var reduceMotion
    let info: ThemeInfo
    let resolved: ResolvedTheme?
    let config: LayoutSchematicConfig
    let isCurrent: Bool
    let roles: [String]
    /// Typos and skipped values in the theme's file.
    var problemCount = 0
    let select: () -> Void

    @State private var isHovered = false

    /// The card's tooltip: the name, who made it, its description, and for
    /// your own themes the file.
    private var tooltip: String {
        var lines = [info.author.map { "\(info.name), by \($0)" } ?? info.name]
        if let description = info.description { lines.append(description) }
        if info.source == .user { lines.append(info.url.lastPathComponent) }
        if problemCount > 0 {
            lines.append("Parts of the file were ignored; see the message below the gallery.")
        }
        return lines.joined(separator: "\n")
    }

    /// The card to VoiceOver: "Vela Night, dark theme, yours".
    private var accessibilityName: String {
        let kind = info.kind == .dark ? "dark" : "light"
        let yours = info.source == .user ? ", yours" : ""
        return "\(info.name), \(kind) theme\(yours)"
    }

    /// Whether it's in use, and where: "In use, Used in Dark Mode".
    private var accessibilityState: String {
        let inUse: [String] = isCurrent ? ["In use"] : []
        return (inUse + roles.map { "Used in \($0)" }).joined(separator: ", ")
    }

    var body: some View {
        Button(action: select) {
            VStack(alignment: .leading, spacing: 7) {
                ZStack {
                    if let resolved {
                        LayoutSchematic(config: config, theme: resolved)
                    } else {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(theme[ThemeKey.settingsBackground])
                            .aspectRatio(1.6, contentMode: .fit)
                            .overlay {
                                Image(systemName: "exclamationmark.triangle")
                                    .foregroundStyle(theme[ThemeKey.statusWarning])
                            }
                    }
                }
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(theme[ThemeKey.settingsBorder])
                )
                .scaleEffect(isHovered && !isCurrent && !reduceMotion ? 1.02 : 1)
                .animation(reduceMotion ? nil : .snappy(duration: 0.15), value: isHovered)

                HStack(spacing: 4) {
                    Text(info.name)
                        .font(.ui(size: 12, weight: isCurrent ? .semibold : .medium))
                        .foregroundStyle(theme[ThemeKey.settingsForeground])
                        .lineLimit(1, largeText: 3)
                        .truncationMode(.tail)
                    Spacer(minLength: 2)
                    if problemCount > 0 {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.ui(size: 10))
                            .foregroundStyle(theme[ThemeKey.statusWarning])
                            .accessibilityHidden(true)
                    }
                    if isCurrent {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.ui(size: 12))
                            .foregroundStyle(theme[ThemeKey.accent])
                    }
                }
                HStack(spacing: 4) {
                    Text(info.kindLabel)
                    if info.source == .user {
                        Text("· Yours")
                    }
                    ForEach(roles, id: \.self) { role in
                        Text("· \(role)")
                            .foregroundStyle(theme[ThemeKey.accentText])
                    }
                }
                .font(.ui(size: 10.5))
                .foregroundStyle(theme[ThemeKey.settingsSecondaryForeground])
                .lineLimit(1, largeText: 3)
            }
            .padding(7)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(isCurrent ? theme[ThemeKey.accent].opacity(0.12) : (isHovered ? theme[ThemeKey.settingsForeground].opacity(0.05) : .clear))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(isCurrent ? theme[ThemeKey.accent] : .clear, lineWidth: 2)
            )
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .help(tooltip)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityName)
        .accessibilityHint(info.description ?? "")
        .accessibilityValue(accessibilityState)
        .accessibilityAddTraits(isCurrent ? [.isButton, .isSelected] : .isButton)
        // The element made above stands in for the button, and on the Mac it
        // has no Press of its own: VoiceOver's VO-Space and Voice Control
        // press it here.
        .accessibilityAction(.default, select)
    }
}

/// A theme's accent choices: its own accent ("Default") and the other colors
/// it ships, as round swatches. Picking one recolors everything that uses
/// the accent in that theme only.
private struct AccentRow: View {
    @Environment(AppModel.self) private var app
    /// On an iPhone's width the swatches wrap onto more lines.
    @CompactWidth private var isCompactWidth
    @Environment(\.theme) private var theme
    let palette: AccentPalette
    /// "Dark Mode" or "Light Mode" when both preferred themes are shown.
    let mode: String?

    private var swatchLayout: AnyLayout { swatchLayoutFor(compact: isCompactWidth) }

    var body: some View {
        let choice = AccentActions.choice(in: palette, settings: app.settings)
        SettingsRow(mode.map { "\($0) accent" } ?? "Accent color", detail: detail(for: choice)) {
            swatchLayout {
                ForEach(palette.swatches) { swatch in
                    AccentSwatchButton(swatch: swatch, isSelected: choice.swatch == swatch) {
                        AccentActions.select(swatch, in: palette, settings: app.settings)
                    }
                    if swatch.isDefault, palette.swatches.count > 1 {
                        SettingsHairline(vertical: true)
                            .frame(height: 16)
                            .padding(.horizontal, 4)
                    }
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("\(palette.themeName) accent color")
        }
    }

    private func detail(for choice: AccentChoice) -> String {
        if case .custom = choice {
            return "settings.json sets a different accent for \(palette.themeName)."
        }
        if palette.swatches.count < 2 {
            return "\(palette.themeName) has no other colors that work as an accent."
        }
        return "Choose from \(palette.themeName)'s own colors."
    }
}

/// A theme's message box border colors: its own border ("Default"), its
/// quiet neutrals, its accent and other colors, then Custom… for any color.
/// The color shows focused or not.
private struct MessageBoxBorderColorRow: View {
    @Environment(AppModel.self) private var app
    /// On an iPhone's width the swatches wrap onto more lines.
    @CompactWidth private var isCompactWidth
    @Environment(ThemeStore.self) private var themeStore
    @Environment(\.theme) private var theme
    let palette: MessageBoxBorderPalette
    let info: ThemeInfo
    /// "Dark Mode" or "Light Mode" when both preferred themes are shown.
    let mode: String?

    private var swatchLayout: AnyLayout { swatchLayoutFor(compact: isCompactWidth) }

    var body: some View {
        let choice = MessageBoxBorderActions.choice(in: palette, settings: app.settings)
        SettingsRow(mode.map { "\($0) border color" } ?? "Border color", detail: detail(for: choice)) {
            swatchLayout {
                ForEach(palette.swatches) { swatch in
                    AccentSwatchButton(
                        color: swatch.color,
                        title: swatch.title,
                        accessibilityLabel: swatch.accessibilityLabel,
                        isSelected: choice.swatch == swatch
                    ) {
                        MessageBoxBorderActions.select(swatch, in: palette, settings: app.settings)
                    }
                    if swatch.isDefault { divider }
                }
                divider
                customWell(choice: choice)
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("\(palette.themeName) message box border color")
        }
    }

    private var divider: some View {
        SettingsHairline(vertical: true)
            .frame(height: 16)
            .padding(.horizontal, 4)
    }

    /// A color well for any color, ringed when the color is one of no swatch.
    private func customWell(choice: MessageBoxBorderChoice) -> some View {
        var isCustom = false
        if case .custom = choice { isCustom = true }
        // The panel starts from the border as it's drawn now.
        let current: ThemeColor = switch choice {
        case .custom(let color): color
        case .swatch(let swatch) where !swatch.isDefault: swatch.color
        case .swatch: themeStore.resolvedTheme(for: info)?.color(ThemeKey.inputBorder) ?? palette.defaultSwatch.color
        }
        return HStack(spacing: 6) {
            Text("Custom…")
                .font(.ui(size: 12))
                .foregroundStyle(theme[ThemeKey.settingsSecondaryForeground])
                .fixedSize()
                .accessibilityHidden(true)
            ColorPicker(
                "Custom border color",
                selection: Binding(
                    get: { current.color },
                    set: { MessageBoxBorderActions.select(ThemeColor(swiftUIColor: $0), in: palette, settings: app.settings) }
                ),
                supportsOpacity: true
            )
            .labelsHidden()
            .controlSize(.small)
            .fixedSize()
            .padding(3)
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(isCustom ? theme[ThemeKey.settingsForeground] : .clear, lineWidth: 2)
            )
            .help("Any color")
            .accessibilityAddTraits(isCustom ? .isSelected : [])
        }
    }

    private func detail(for choice: MessageBoxBorderChoice) -> String {
        if case .custom = choice, !MessageBoxBorderActions.hasPickedColor(in: palette, settings: app.settings) {
            return "settings.json sets input.border for \(palette.themeName)."
        }
        return "\(palette.themeName)'s own colors, or any color. Shown while you type, too."
    }
}

/// Swatches in a row, or wrapping onto more lines on an iPhone's width.
@MainActor
private func swatchLayoutFor(compact: Bool) -> AnyLayout {
    compact ? AnyLayout(FlowLayout(spacing: 2, lineSpacing: 6)) : AnyLayout(HStackLayout(spacing: 2))
}

/// One round color swatch, ringed when selected.
private struct AccentSwatchButton: View {
    @Environment(\.theme) private var theme
    let color: ThemeColor
    let title: String
    let accessibilityLabel: String
    let isSelected: Bool
    let action: () -> Void

    @State private var isHovered = false

    init(color: ThemeColor, title: String, accessibilityLabel: String, isSelected: Bool, action: @escaping () -> Void) {
        self.color = color
        self.title = title
        self.accessibilityLabel = accessibilityLabel
        self.isSelected = isSelected
        self.action = action
    }

    init(swatch: AccentSwatch, isSelected: Bool, action: @escaping () -> Void) {
        self.init(color: swatch.color, title: swatch.title, accessibilityLabel: swatch.accessibilityLabel, isSelected: isSelected, action: action)
    }

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle()
                    .strokeBorder(
                        isSelected ? theme[ThemeKey.settingsForeground] : (isHovered ? theme[ThemeKey.settingsSecondaryForeground].opacity(0.5) : .clear),
                        lineWidth: 2
                    )
                Circle()
                    .fill(color.color)
                    .overlay(Circle().strokeBorder(theme[ThemeKey.settingsBorder], lineWidth: 1))
                    .padding(4)
            }
            .frame(width: 26, height: 26)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .help(title)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }
}

/// The three preset rows at the top of Appearance: a little 8-bit picture
/// of each choice, as on Settings → Presets' cards, with its name. A row
/// whose settings match no choice says "Customized".
struct QuickPresetsStrip: View {
    @Environment(AppModel.self) private var app
    let navigate: (SettingsPane) -> Void

    var body: some View {
        let settings = app.settings
        SettingsSection(
            "Presets",
            footer: "Where things live, how messages look and how much room they get, each on its own. Presets never change your theme."
        ) {
            ForEach(PresetAxis.allCases) { axis in
                QuickPresetRow(axis: axis, current: settings.currentChoice(for: axis)) { choice in
                    settings.choose(choice)
                }
            }
        } accessory: {
            SettingsLinkButton("All Presets") { navigate(.presets) }
        }
    }
}

/// One axis: its name on the left, its choices' pictures on the right, in
/// columns that line up from row to row. The setup guide's Layout and Text
/// pages use them too.
struct QuickPresetRow: View {
    @Environment(\.theme) private var theme
    @Environment(\.increasesContrast) private var increasesContrast
    let axis: PresetAxis
    let current: PresetChoice?
    let choose: (PresetChoice) -> Void

    private static let spacing: CGFloat = 8
    /// Room for the most choices any row has, so the columns line up.
    private static var pictureWidth: CGFloat {
        let most = CGFloat(PresetAxis.allCases.map(\.choices.count).max() ?? 4)
        return most * PresetPictureTile.width + (most - 1) * spacing
    }

    /// On an iPhone's width the name goes above the pictures, which scroll
    /// sideways: four of them are wider than the screen. At the
    /// accessibility text sizes on iPhone and iPad the choices are a list
    /// instead, each picture with its name beside it, as Settings → Presets
    /// has one card to a row there: in a row, only two names that size fit
    /// the screen, and the second was cut off mid-word.
    @CompactWidth private var isCompactWidth
    @LargeText private var isLargeText

    var body: some View {
        let stacks = isCompactWidth || isLargeText
        let layout = stacks
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 16))
        layout {
            VStack(alignment: .leading, spacing: 6) {
                Text(axis.title)
                    .font(.ui(size: 13))
                    .foregroundStyle(theme[ThemeKey.settingsForeground])
                if current == nil {
                    SettingsPill(text: "Customized", prominent: increasesContrast, tinted: !increasesContrast)
                }
            }
            .padding(.top, 2)
            .frame(maxWidth: .infinity, alignment: .leading)
            // "Window Layout, customized": no choice is selected, and why.
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(current == nil ? "\(axis.title), customized" : axis.title)
            .accessibilityAddTraits(.isHeader)

            if isLargeText {
                PresetChoicePicker(axis: axis, current: current, arrangement: VStackLayout(alignment: .leading, spacing: 10), choose: choose) { choice, state in
                    PresetPictureTile(choice: choice, state: state, nameBeside: true)
                }
                .padding(.vertical, 4)
            } else if stacks {
                ScrollView(.horizontal) {
                    pictures
                        .padding(.vertical, 4)
                        .padding(.horizontal, 4)
                }
                .scrollIndicators(.hidden)
                .padding(.horizontal, -4)
            } else {
                pictures
                    .frame(width: Self.pictureWidth, alignment: .leading)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
    }

    private var pictures: some View {
        PresetChoicePicker(axis: axis, current: current, arrangement: HStackLayout(alignment: .top, spacing: Self.spacing), choose: choose) { choice, state in
            PresetPictureTile(choice: choice, state: state)
        }
    }
}

/// A choice's little picture with its name under it, or beside it in a
/// list (`nameBeside`, at the accessibility text sizes on iPhone and iPad).
/// Selected: an accent border and the name in the accent, in a heavier
/// weight; the keyboard's ring is drawn outside it in the theme's focus
/// color.
struct PresetPictureTile: View {
    @Environment(\.theme) private var theme
    @Environment(\.increasesContrast) private var increasesContrast
    @Environment(\.reducesMotion) private var reduceMotion
    #if os(iOS)
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    #endif
    let choice: PresetChoice
    let state: PresetItemState
    var nameBeside = false

    @State private var isHovered = false

    /// 88 by 55 points: 32 × 20 pixels of 2¾ points.
    static let width: CGFloat = 88
    static let height: CGFloat = width * CGFloat(PresetPixelArt.rows) / CGFloat(PresetPixelArt.columns)

    var body: some View {
        Group {
            if nameBeside {
                HStack(spacing: 12) {
                    picture
                    // On as many lines as it needs, broken only between
                    // words.
                    WholeWordsText(choice.name, size: 11, weight: state.isSelected ? .semibold : .regular)
                        .foregroundStyle(nameColor)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            } else {
                VStack(spacing: 5) {
                    picture
                    if namesWrap {
                        // On two lines where one doesn't fit, broken only
                        // between words.
                        WholeWordsText(choice.name, size: 11, weight: state.isSelected ? .semibold : .regular)
                            .foregroundStyle(nameColor)
                            .multilineTextAlignment(.center)
                            .lineLimit(2)
                            .frame(width: Self.width)
                    } else {
                        Text(choice.name)
                            .font(.ui(size: 11, weight: state.isSelected ? .semibold : .regular))
                            .foregroundStyle(nameColor)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                            .frame(width: Self.width)
                    }
                }
            }
        }
        .contentShape(Rectangle())
        .onHover { isHovered = $0 }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.15), value: state)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: isHovered)
        .devTag(
            "Preset picture",
            tokens: [state.isSelected ? ThemeKey.accent : ThemeKey.settingsBorder, state.isSelected ? ThemeKey.accentText : ThemeKey.settingsForeground],
            font: .system(size: 11)
        )
    }

    /// Above the default text size on iPhone and iPad, a name under its
    /// picture may take two lines: on one, the longer names were cut off
    /// ("Tabs in Title…" on an iPhone 12 mini from XL to XXXL). The Mac's
    /// text keeps its size, and keeps its one line.
    private var namesWrap: Bool {
        #if os(iOS)
        dynamicTypeSize > .large
        #else
        false
        #endif
    }

    private var nameColor: Color {
        theme[state.isSelected ? ThemeKey.accentText : ThemeKey.settingsForeground]
    }

    private var picture: some View {
        let highContrast = increasesContrast
        let shape = RoundedRectangle(cornerRadius: 6, style: .continuous)
        // In a list, and over a name that may take two lines, its own
        // height too: the row offers it only what the name leaves, which
        // squashed it.
        return PresetPixelPicture(choice: choice)
            .frame(width: Self.width, height: nameBeside || namesWrap ? Self.height : nil)
            .clipShape(shape)
            .overlay(shape.strokeBorder(borderColor(highContrast: highContrast), lineWidth: borderWidth(highContrast: highContrast)))
            .overlay {
                if state.isHighlighted {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .strokeBorder(theme[ThemeKey.focusBorder], lineWidth: 2.5)
                        .padding(-4)
                        .accessibilityHidden(true)
                }
            }
    }

    private func borderColor(highContrast: Bool) -> Color {
        if state.isSelected { return theme[ThemeKey.accent] }
        if isHovered { return theme[ThemeKey.settingsSecondaryForeground].opacity(highContrast ? 1 : 0.55) }
        return highContrast ? theme[ThemeKey.settingsSecondaryForeground].opacity(0.8) : theme[ThemeKey.settingsBorder]
    }

    private func borderWidth(highContrast: Bool) -> CGFloat {
        if state.isSelected { return highContrast ? 3 : 2 }
        return highContrast ? 1.5 : 1
    }
}

#if os(macOS)
/// Opening settings.json and folders in Finder.
enum SettingsFiles {
    /// Writes pending changes, creates an empty file if needed, and opens
    /// settings.json in the default editor.
    static func openSettingsJSON(_ settings: SettingsStore) {
        settings.flush()
        let url = settings.fileURL
        if !FileManager.default.fileExists(atPath: url.path) {
            try? Data("{\n}\n".utf8).write(to: url, options: .atomic)
        }
        NSWorkspace.shared.open(url)
    }

    /// Opens a folder (created if missing) in Finder.
    static func openFolder(_ url: URL) {
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        NSWorkspace.shared.open(url)
    }
}
#endif
