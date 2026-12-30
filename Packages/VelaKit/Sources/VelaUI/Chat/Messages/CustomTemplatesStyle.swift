// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI
import VelaCore

/// The custom layout's templates, put in the style of what's under it:
/// a conversation's rows, or a preview of them (`ChatStyle.customTemplates`).
///
/// The style the windows hand every view doesn't carry them, since about a
/// hundred views read it: the sidebar, the tabs, the member list and
/// Settings' own controls. With the templates in it, every keystroke in the
/// format editor, and every Nick width step, ran them all (#217). Here
/// they're read once a conversation, only in the custom layout, and a
/// change runs this, the list and the rows near the reader (`StyleHold`).
struct CustomTemplatesStyle: ViewModifier {
    @Environment(AppModel.self) private var app
    @Environment(\.chatStyle) private var style

    func body(content: Content) -> some View {
        content.environment(\.chatStyle, style.withCustomTemplates(from: app.settings))
    }
}
