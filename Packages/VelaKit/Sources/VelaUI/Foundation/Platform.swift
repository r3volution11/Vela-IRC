// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

#if os(macOS)
import AppKit
#else
import UIKit
#endif
import SwiftUI
import VelaStore
import VelaTheme

// The few platform types and actions shared views need, named once so the
// same code builds for the Mac (AppKit) and for iPhone and iPad (UIKit).
// On the Mac each is exactly the AppKit type or call it replaces.

#if os(macOS)
typealias PlatformColor = NSColor
typealias PlatformFont = NSFont
typealias PlatformImage = NSImage
typealias PlatformView = NSView
typealias PlatformWindow = NSWindow
#else
typealias PlatformColor = UIColor
typealias PlatformFont = UIFont
typealias PlatformImage = UIImage
typealias PlatformView = UIView
typealias PlatformWindow = UIWindow
#endif

extension View {
    /// The pointing hand over something that opens a link. iPad pointers
    /// get the system's hover effect instead.
    func linkPointer() -> some View {
        #if os(macOS)
        pointerStyle(.link)
        #else
        hoverEffect(.highlight)
        #endif
    }
}

extension ChatStyle {
    /// The body font as the platform's text views draw it.
    var bodyPlatformFont: PlatformFont {
        #if os(macOS)
        bodyNSFont
        #else
        bodyUIFont
        #endif
    }
}

extension ThemeColor {
    /// This color as the platform's views take it.
    var platformColor: PlatformColor {
        #if os(macOS)
        nsColor
        #else
        uiColor
        #endif
    }
}

extension Color {
    init(platformColor: PlatformColor) {
        #if os(macOS)
        self.init(nsColor: platformColor)
        #else
        self.init(uiColor: platformColor)
        #endif
    }
}

extension Image {
    init(platformImage: PlatformImage) {
        #if os(macOS)
        self.init(nsImage: platformImage)
        #else
        self.init(uiImage: platformImage)
        #endif
    }
}

/// Actions that leave Vela: opening a link or a file, and the clipboard.
@MainActor
enum Platform {
    /// Opens `url` in the app that handles it: the browser for a link,
    /// Finder or Files for a folder.
    static func open(_ url: URL) {
        #if os(macOS)
        NSWorkspace.shared.open(url)
        #else
        UIApplication.shared.open(url)
        #endif
    }

    /// Running on the Mac (not iPhone or iPad), for layout that differs.
    static var isMac: Bool {
        #if os(macOS)
        true
        #else
        false
        #endif
    }

    /// Whether Vela runs on an iPhone: never on an iPad or a Mac.
    @MainActor static var isPhone: Bool {
        #if os(macOS)
        false
        #else
        UIDevice.current.userInterfaceIdiom == .phone
        #endif
    }

    /// Whether a pointer can hover rows: the Mac, and iPad with a trackpad
    /// or mouse. Never on iPhone, so what only hovering shows (a follow-up
    /// message's time) needs no room there.
    @MainActor static var canHover: Bool {
        #if os(macOS)
        true
        #else
        UIDevice.current.userInterfaceIdiom != .phone
        #endif
    }

    /// What to call the device in text such as "message history on this
    /// Mac": "Mac", "iPhone" or "iPad".
    static var deviceName: String {
        #if os(macOS)
        "Mac"
        #else
        UIDevice.current.model
        #endif
    }

    /// The app's icon, as the Dock or Home Screen shows it.
    static var appIcon: Image {
        #if os(macOS)
        Image(nsImage: NSApp.applicationIconImage)
        #else
        let url = Bundle.module.url(forResource: "vela", withExtension: "png", subdirectory: "AppIcons")
        let image = url.flatMap { UIImage(contentsOfFile: $0.path) } ?? UIImage()
        return Image(uiImage: image)
        #endif
    }

    /// Posted when the app comes back to the front.
    static var didBecomeActiveNotification: Notification.Name {
        #if os(macOS)
        NSApplication.didBecomeActiveNotification
        #else
        UIApplication.didBecomeActiveNotification
        #endif
    }

    /// Posted when the app is about to quit.
    static var willTerminateNotification: Notification.Name {
        #if os(macOS)
        NSApplication.willTerminateNotification
        #else
        UIApplication.willTerminateNotification
        #endif
    }

    /// Whether VoiceOver is running.
    static var isVoiceOverRunning: Bool {
        #if os(macOS)
        NSWorkspace.shared.isVoiceOverEnabled
        #else
        UIAccessibility.isVoiceOverRunning
        #endif
    }

    /// Whether Switch Control is running.
    static var isSwitchControlRunning: Bool {
        #if os(macOS)
        NSWorkspace.shared.isSwitchControlEnabled
        #else
        UIAccessibility.isSwitchControlRunning
        #endif
    }

    /// Whether Vela reduces motion: the system's Reduce Motion, unless
    /// Settings → Accessibility says otherwise. For code outside a view;
    /// views read `\.reducesMotion`.
    static var reducesMotion: Bool { accessibility.reducesMotion }

    /// Vela's accessibility preferences, for code outside a view (views
    /// read them from the environment): the settings that
    /// `VelaEnvironmentModifier` keeps here, over the system's.
    @MainActor
    static var accessibility: AccessibilityPreferences {
        let increasesContrast = accessibilityThemeStore.map(AccessibilityPreferences.increasesContrast(themeStore:)) ?? SystemContrast.isIncreased
        guard let settings = accessibilitySettings else {
            return AccessibilityPreferences(reducesMotion: systemReducesMotion, differentiatesWithoutColor: systemDifferentiatesWithoutColor, increasesContrast: increasesContrast)
        }
        return AccessibilityPreferences(settings: settings, systemReducesMotion: systemReducesMotion, systemDifferentiatesWithoutColor: systemDifferentiatesWithoutColor, increasesContrast: increasesContrast)
    }

    /// The app's settings, for `accessibility`.
    @MainActor static weak var accessibilitySettings: SettingsStore?

    /// The app's themes, for `accessibility`'s Increase Contrast.
    @MainActor static weak var accessibilityThemeStore: ThemeStore?

    /// Whether Reduce Motion is on in the system's accessibility settings.
    static var systemReducesMotion: Bool {
        #if os(macOS)
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        #else
        UIAccessibility.isReduceMotionEnabled
        #endif
    }

    /// Whether Differentiate Without Color is on in the system's
    /// accessibility settings.
    static var systemDifferentiatesWithoutColor: Bool {
        #if os(macOS)
        NSWorkspace.shared.accessibilityDisplayShouldDifferentiateWithoutColor
        #else
        UIAccessibility.shouldDifferentiateWithoutColor
        #endif
    }

    /// Puts plain text on the clipboard, replacing what was there.
    static func copy(_ string: String) {
        #if os(macOS)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(string, forType: .string)
        #else
        UIPasteboard.general.string = string
        #endif
    }
}

/// True on an iPhone's width (a compact horizontal size class): labels go
/// above their fields there, and side-by-side fields go one under the
/// other. Always false on the Mac.
@propertyWrapper
struct CompactWidth: DynamicProperty {
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var sizeClass
    var wrappedValue: Bool { sizeClass == .compact }
    #else
    var wrappedValue: Bool { false }
    #endif

    init() {}
}

extension View {
    /// The width of a sheet or popover: fixed on the Mac. On iPhone, where
    /// it's a sheet as wide as the screen, it fills it; on iPad, `width` is
    /// what a popover or form sheet starts from.
    func presentationWidth(_ width: CGFloat) -> some View {
        #if os(macOS)
        frame(width: width)
        #else
        frame(idealWidth: width, maxWidth: .infinity)
        #endif
    }

    /// A sheet's own color, under all of it. On the Mac it's the content's
    /// background, as the sheet is the content's size. On iPhone and iPad
    /// the sheet is bigger than what's in it (iPad's are wide, iPhone's
    /// tall), so the color fills the whole sheet and is the sheet's
    /// presentation background: otherwise the system's gray shows beside
    /// and below the content.
    func sheetBackground(_ color: Color) -> some View {
        #if os(macOS)
        background(color)
        #else
        frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(color)
            .presentationBackground(color)
        #endif
    }

    /// A sheet's corners on iPhone and iPad: rounded less than the system's
    /// (which follow the screen's own deep corners), so a sheet's title and
    /// buttons aren't crowded by them. Every sheet's content has it, where
    /// the sheet is presented (`SheetCornersTests` checks). Nothing on the
    /// Mac, whose sheets the system draws.
    func sheetCorners() -> some View {
        #if os(iOS)
        presentationCornerRadius(SheetCorners.radius)
        #else
        self
        #endif
    }

    /// A popover's content that iPhone shows as a sheet (one without
    /// `presentationCompactAdaptation(.popover)`): a sheet's corners there,
    /// as `sheetCorners()`. An iPad's popover keeps its own.
    func adaptedSheetCorners() -> some View {
        #if os(iOS)
        presentationCornerRadius(UIDevice.current.userInterfaceIdiom == .phone ? SheetCorners.radius : nil)
        #else
        self
        #endif
    }
}

/// The corner radius of every sheet in Vela on iPhone and iPad
/// (`sheetCorners()`).
enum SheetCorners {
    static let radius: CGFloat = 10
}

extension Font {
    /// The system font at a size in the Mac's points: the interface's text
    /// outside the messages (labels, badges, rows, buttons).
    ///
    /// The same font on the Mac. iPhone and iPad draw it bigger, as they do
    /// the messages (`ChatStyle.touchTextScale(for:)`): by 16/13 at the
    /// default text size, and following Dynamic Type from there.
    /// `MobileRootView` lays the window out again when the text size
    /// changes, so every size is read afresh.
    static func ui(size: CGFloat, weight: Font.Weight? = nil, design: Font.Design? = nil) -> Font {
        #if os(macOS)
        .system(size: size, weight: weight, design: design)
        #else
        .system(size: (size * Platform.textScale).rounded(), weight: weight, design: design)
        #endif
    }
}

#if !os(macOS)
extension Platform {
    /// How much bigger than the Mac's points iPhone and iPad draw the
    /// interface's text, at the current text size (see `Font.ui`).
    @MainActor
    static var textScale: CGFloat {
        16.0 / 13.0 * UIFontMetrics(forTextStyle: .body).scaledValue(for: 17) / 17
    }
}
#endif

/// Where a popover opens, as an `arrowEdge`: the Mac names the edge of
/// what it comes from, iOS the edge of the popover its arrow is on, so the
/// same word puts them on opposite sides.
enum PopoverEdge {
    /// The popover opens below what it comes from (a title bar button).
    static var below: Edge {
        #if os(macOS)
        .bottom
        #else
        .top
        #endif
    }

    /// The popover opens above what it comes from (the message box).
    static var above: Edge {
        #if os(macOS)
        .top
        #else
        .bottom
        #endif
    }
}
