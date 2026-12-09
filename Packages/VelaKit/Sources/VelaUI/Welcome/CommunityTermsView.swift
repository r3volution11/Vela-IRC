// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

#if os(macOS)
import AppKit
#endif
import SwiftUI
import VelaCore
import VelaTheme

extension View {
    /// The Community Terms in place of this window's content until they're
    /// agreed to (``CommunityTermsGate``, App Store builds). On the Mac, on
    /// the main window and the windows the menus can open (Settings, the
    /// Theme Editor, Recaps, a network's channels), so Vela can't be used
    /// before Agree; Agree in any of them opens them all.
    func communityTermsGate() -> some View {
        modifier(CommunityTermsGateModifier())
    }
}

private struct CommunityTermsGateModifier: ViewModifier {
    @Environment(CommunityTermsGate.self) private var gate

    func body(content: Content) -> some View {
        if gate.isShowing {
            CommunityTermsView()
                .rebuildsForTextSize()
        } else {
            content
        }
    }
}

/// The Community Terms (``CommunityTerms``): Vela's icon, the title, the
/// terms, a link to them on velairc.app and one Agree button. Return
/// agrees. Drawn in the theme's chat colors, like the welcome screen that
/// follows it.
///
/// VoiceOver reads it in order: the title (a heading), each paragraph, the
/// link, then Agree. It scrolls at the largest text sizes, with Agree
/// always on screen on iPhone and iPad; nothing moves with Reduce Motion.
struct CommunityTermsView: View {
    @Environment(CommunityTermsGate.self) private var gate
    @Environment(\.theme) private var theme
    @Environment(\.reducesMotion) private var reducesMotion
    @Environment(\.openURL) private var openURL

    /// For UI tests.
    static let agreeIdentifier = "communityTermsAgree"

    var body: some View {
        VStack(spacing: 0) {
            GeometryReader { proxy in
                ScrollView {
                    VStack(spacing: 0) {
                        terms
                        #if os(macOS)
                        agreeButton
                            .padding(.top, 24)
                        #endif
                    }
                    .frame(maxWidth: 500)
                    .padding(.horizontal, Platform.isMac ? 40 : 24)
                    .padding(.vertical, Platform.isMac ? 48 : 32)
                    // Centered while it fits, from the top once it scrolls.
                    .frame(maxWidth: .infinity, minHeight: proxy.size.height)
                }
                .scrollBounceBehavior(.basedOnSize)
            }
            #if os(iOS)
            // Agree stays on screen however large the text, under the
            // terms, so VoiceOver reads it last.
            agreeButton
                .padding(.horizontal, 24)
                .padding(.top, 12)
                .padding(.bottom, 16)
                .frame(maxWidth: 548)
                .frame(maxWidth: .infinity)
            #endif
        }
        .background(theme[ThemeKey.chatBackground].ignoresSafeArea())
        #if os(macOS)
        .frame(minWidth: 480, minHeight: 420)
        .background(TermsWindowConfigurator(theme: theme))
        .themedWindowBorder()
        .ignoresSafeArea()
        #endif
        .devTag("Community Terms", tokens: [ThemeKey.chatBackground, ThemeKey.chatForeground, ThemeKey.accentText])
    }

    private var terms: some View {
        VStack(spacing: 0) {
            Platform.appIcon
                .resizable()
                .frame(width: 72, height: 72)
                .accessibilityHidden(true)
            Text(CommunityTerms.title)
                .font(.ui(size: 22, weight: .bold))
                .foregroundStyle(theme[ThemeKey.chatForeground])
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
                .padding(.top, 16)
            VStack(alignment: .leading, spacing: 12) {
                ForEach(CommunityTerms.paragraphs, id: \.self) { paragraph in
                    Text(paragraph)
                        .font(.ui(size: 13.5))
                        .foregroundStyle(theme[ThemeKey.chatForeground])
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(.top, 16)
            SettingsLinkButton(CommunityTerms.readTitle) { openURL(CommunityTerms.url) }
                .help(CommunityTerms.url.absoluteString)
                .accessibilityAddTraits(.isLink)
                .accessibilityHint("Opens velairc.app/terms in your browser.")
                .padding(.top, 18)
        }
    }

    private var agreeButton: some View {
        Button {
            withAnimation(reducesMotion ? nil : .easeOut(duration: 0.2)) { gate.agree() }
        } label: {
            Text(CommunityTerms.agreeTitle)
                .frame(maxWidth: Platform.isMac ? nil : .infinity)
                .frame(minWidth: Platform.isMac ? 120 : nil, minHeight: Platform.isMac ? nil : 36)
        }
        .buttonStyle(ThemedButtonStyle(prominent: true))
        .keyboardShortcut(.defaultAction)
        .accessibilityIdentifier(Self.agreeIdentifier)
        .accessibilityHint("Agrees to the Community Terms and opens Vela.")
    }
}

#if os(macOS)
/// The window's chrome while the terms show: a transparent title bar over
/// the terms' background, in the theme's light or dark. The title is left
/// alone, so the window keeps its own ("Vela", "Vela Settings") after Agree.
private struct TermsWindowConfigurator: NSViewRepresentable {
    let theme: ResolvedTheme

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async { configure(view.window) }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        configure(nsView.window)
    }

    private func configure(_ window: NSWindow?) {
        guard let window else { return }
        WindowChrome.apply(
            to: window,
            backgroundColor: theme.color(ThemeKey.chatBackground).nsColor,
            appearanceName: theme.appearanceName
        )
    }
}
#endif
