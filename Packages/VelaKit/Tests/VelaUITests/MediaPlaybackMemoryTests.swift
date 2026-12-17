// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing
import VelaMedia
@testable import VelaUI

/// What a GIF someone paused or played keeps while Vela runs
/// (`MediaPlaybackMemory`).
@MainActor
@Suite("Media playback memory")
struct MediaPlaybackMemoryTests {
    private func key(_ link: String = "https://example.com/spin.gif", line: UUID = UUID()) -> EmbedPlayerKey {
        EmbedPlayerKey(lineID: line, linkID: link)
    }

    // MARK: Keys

    @Test func theSameGIFInTwoLinesIsTwoGIFs() {
        let memory = MediaPlaybackMemory()
        let first = key()
        let second = key()
        memory.rememberAnimationChoice(false, for: first)
        #expect(memory.animationChoice(for: first) == false)
        #expect(memory.animationChoice(for: second) == nil)
        memory.rememberAnimationChoice(true, for: second)
        #expect(memory.animationChoice(for: first) == false)
        #expect(memory.animationChoice(for: second) == true)
    }

    @Test func twoGIFsInOneLineAreTwoGIFs() {
        let memory = MediaPlaybackMemory()
        let line = UUID()
        let spin = key("https://example.com/spin.gif", line: line)
        let wave = key("https://example.com/wave.gif", line: line)
        memory.rememberAnimationChoice(false, for: spin)
        #expect(memory.animationChoice(for: wave) == nil)
    }

    @Test func aLaterPressReplacesAnEarlierOne() {
        let memory = MediaPlaybackMemory()
        let gif = key()
        memory.rememberAnimationChoice(false, for: gif)
        memory.rememberAnimationChoice(true, for: gif)
        #expect(memory.animationChoice(for: gif) == true)
        #expect(memory.animationChoiceCount == 1)
    }

    /// A GIF outside chat (no line) keeps its choice to its row.
    @Test func withoutAKeyNothingIsKept() {
        let memory = MediaPlaybackMemory()
        memory.rememberAnimationChoice(false, for: nil)
        #expect(memory.animationChoice(for: nil) == nil)
        #expect(memory.animationChoiceCount == 0)
    }

    // MARK: Bounded

    @Test func keepsAtMostItsLimitDroppingTheLeastRecentlyUsed() {
        let memory = MediaPlaybackMemory(countLimit: 40)
        let keys = (0..<100).map { key("https://example.com/\($0).gif") }
        let kept = keys[0]
        memory.rememberAnimationChoice(false, for: kept)
        for gif in keys.dropFirst() {
            memory.rememberAnimationChoice(true, for: gif)
            // Seen again on the way (its row made again): used recently.
            _ = memory.animationChoice(for: kept)
        }
        #expect(memory.animationChoiceCount <= 40)
        #expect(memory.animationChoice(for: kept) == false, "the one in use stays")
        #expect(memory.animationChoice(for: keys[99]) == true, "the newest stays")
        #expect(memory.animationChoice(for: keys[1]) == nil, "the oldest go")
    }

    @Test func theSharedMemoryHoldsAFewHundred() {
        #expect((200...1_000).contains(MediaPlaybackMemory.countLimit))
    }

    // MARK: Whose choice

    @Test func aChoiceMadeOnTheRowWins() {
        #expect(GIFPlayback.choice(pressed: true, remembered: false, reduceMotion: false) == true)
        #expect(GIFPlayback.choice(pressed: false, remembered: true, reduceMotion: false) == false)
        #expect(GIFPlayback.choice(pressed: nil, remembered: nil, reduceMotion: false) == nil)
        // Pressing play with Reduce Motion plays, as it always has.
        #expect(GIFPlayback.choice(pressed: true, remembered: nil, reduceMotion: true) == true)
    }

    @Test func aRememberedChoiceBeatsAutoplay() {
        func plays(remembered: Bool?, compact: Bool = false, hovering: Bool = false) -> Bool {
            GIFPlayback.shouldPlay(
                isReady: true, isBlurred: false, isVisible: true,
                userChoice: GIFPlayback.choice(pressed: nil, remembered: remembered, reduceMotion: false),
                reduceMotion: false, compact: compact, hovering: hovering
            )
        }
        #expect(plays(remembered: nil))
        #expect(!plays(remembered: false), "a GIF paused before stays paused")
        #expect(!plays(remembered: false, compact: true, hovering: true), "even under the pointer")
        #expect(plays(remembered: true, compact: true), "a thumbnail played before plays without the pointer")
    }

    @Test func reduceMotionWinsOverARememberedPlay() {
        #expect(GIFPlayback.choice(pressed: nil, remembered: true, reduceMotion: true) == nil)
        #expect(GIFPlayback.choice(pressed: nil, remembered: false, reduceMotion: true) == false)
        #expect(!GIFPlayback.shouldPlay(
            isReady: true, isBlurred: false, isVisible: true,
            userChoice: GIFPlayback.choice(pressed: nil, remembered: true, reduceMotion: true),
            reduceMotion: true, compact: false, hovering: false
        ))
    }

    /// Automatic pauses are decided each time, on top of the choice: out of
    /// view or blurred, a GIF played before is still.
    @Test func automaticPausesStillApplyOnTopOfAChoice() {
        let choice = GIFPlayback.choice(pressed: nil, remembered: true, reduceMotion: false)
        #expect(!GIFPlayback.shouldPlay(
            isReady: true, isBlurred: false, isVisible: false, userChoice: choice,
            reduceMotion: false, compact: false, hovering: false
        ))
        #expect(!GIFPlayback.shouldPlay(
            isReady: true, isBlurred: true, isVisible: true, userChoice: choice,
            reduceMotion: false, compact: false, hovering: false
        ))
    }
}
