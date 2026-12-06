// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing
@testable import VelaUI

/// How a message's long-press menu names its links (Open Link and Copy
/// Link, with several in one message).
struct LinkMenuTitleTests {
    @Test func hostAndPathWithoutTheScheme() {
        #expect(LinkMenuTitle.title(for: URL(string: "https://www.swift.org/blog/")!) == "swift.org/blog")
        #expect(LinkMenuTitle.title(for: URL(string: "https://velairc.app")!) == "velairc.app")
        #expect(LinkMenuTitle.title(for: URL(string: "http://example.com/a/b?q=1")!) == "example.com/a/b")
    }

    @Test func longOnesAreShortenedInTheMiddle() {
        let url = URL(string: "https://upload.wikimedia.org/wikipedia/commons/thumb/e/e1/Rotating_earth_animated.gif")!
        let title = LinkMenuTitle.title(for: url)
        #expect(title.count == LinkMenuTitle.maxLength)
        #expect(title.hasPrefix("upload.wikimedia.org/"))
        #expect(title.hasSuffix("animated.gif"))
        #expect(title.contains("…"))
    }

    @Test func withoutAHostTheWholeLink() {
        #expect(LinkMenuTitle.title(for: URL(string: "mailto:doug@example.com")!) == "mailto:doug@example.com")
    }
}
