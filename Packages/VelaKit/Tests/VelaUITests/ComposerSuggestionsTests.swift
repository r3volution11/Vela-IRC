// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Testing
@testable import VelaUI

/// When the suggestion bar over the message box (iPhone and iPad) offers
/// Tab's candidates, and how they read.
struct ComposerSuggestionsTests {
    @Test func nicksOnceTwoLettersAreTyped() {
        #expect(!ComposerSuggestions.suggests("w", atLineStart: true))
        #expect(ComposerSuggestions.suggests("wr", atLineStart: true))
        #expect(ComposerSuggestions.suggests("wr", atLineStart: false))
    }

    @Test func everyoneAfterAnAtAndEveryChannelAfterAHash() {
        #expect(ComposerSuggestions.suggests("@", atLineStart: false))
        #expect(ComposerSuggestions.suggests("#", atLineStart: false))
    }

    @Test func commandsOnlyToStartALine() {
        #expect(ComposerSuggestions.suggests("/jo", atLineStart: true))
        #expect(!ComposerSuggestions.suggests("/", atLineStart: true), "every command at once is too many")
        #expect(!ComposerSuggestions.suggests("/jo", atLineStart: false), "a path, mid-sentence")
        #expect(!ComposerSuggestions.suggests("//jo", atLineStart: true), "an escaped slash")
    }

    @Test func emojiAfterAColonAndTwoLetters() {
        #expect(!ComposerSuggestions.suggests(":s", atLineStart: false), "a smiley being typed")
        #expect(ComposerSuggestions.suggests(":sm", atLineStart: false))
    }

    @Test func titlesDropTheSeparator() {
        #expect(ComposerSuggestions.title(for: "wren: ") == "wren")
        #expect(ComposerSuggestions.title(for: "wren ") == "wren")
        #expect(ComposerSuggestions.title(for: "/join ") == "/join")
        #expect(ComposerSuggestions.title(for: "😄") == "😄")
    }
}
