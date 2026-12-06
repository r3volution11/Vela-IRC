// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

// iPhone and iPad: the Home Screen icon picker (the Mac's is the Dock's).
#if os(iOS)

import SwiftUI
import VelaCore
import VelaStore
import VelaTheme

/// Settings → Appearance → App Icon: the six icons, the one in use ringed.
/// The choice is `appearance.appIcon`, which `HomeScreenIcon` puts on the
/// Home Screen as an alternate icon.
struct HomeScreenIconSection: View {
    @Environment(AppModel.self) private var app
    @Environment(\.theme) private var theme

    var body: some View {
        let settings = app.settings
        let current = settings[.appearanceAppIcon]
        SettingsSection("App Icon", footer: "The icon on your Home Screen, in the App Library and in Spotlight. Each follows your Home Screen's Dark, Clear and Tinted styles.") {
            VStack(alignment: .leading, spacing: 10) {
                Text("\(AppIconInfo.title(current)). \(AppIconInfo.summary(current)).")
                    .font(.ui(size: 13))
                    .foregroundStyle(theme[ThemeKey.settingsForeground])
                    .fixedSize(horizontal: false, vertical: true)
                FlowLayout(spacing: 10, lineSpacing: 10) {
                    ForEach(AppIcon.allCases, id: \.self) { icon in
                        HomeScreenIconButton(icon: icon, isSelected: icon == current) {
                            settings[.appearanceAppIcon] = icon
                        }
                    }
                }
                .accessibilityElement(children: .contain)
                .accessibilityLabel("App icon")
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
        }
    }
}

/// One icon, ringed when it's the one in use.
private struct HomeScreenIconButton: View {
    @Environment(\.theme) private var theme
    let icon: AppIcon
    let isSelected: Bool
    let action: () -> Void

    private static let size: CGFloat = 60
    private static let ring: CGFloat = 55

    var body: some View {
        Button(action: action) {
            ZStack {
                if let url = AppIconInfo.resourceURL(for: icon), let image = UIImage(contentsOfFile: url.path) {
                    Image(uiImage: image)
                        .resizable()
                        .interpolation(.high)
                } else {
                    Image(systemName: "app.dashed")
                        .font(.ui(size: 28))
                        .foregroundStyle(theme[ThemeKey.settingsSecondaryForeground])
                }
            }
            .frame(width: Self.size, height: Self.size)
            .overlay {
                // The render keeps the icon grid's margins (its body is
                // 824/1024 of it): the ring sits just outside the body.
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(theme[ThemeKey.accent], lineWidth: isSelected ? 2.5 : 0)
                    .frame(width: Self.ring, height: Self.ring)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(AppIconInfo.title(icon)) icon")
        .accessibilityHint("\(AppIconInfo.summary(icon)).")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
#endif
