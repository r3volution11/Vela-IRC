// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppKit
import Foundation
import Testing
import VelaMedia
@testable import VelaUI

/// What a GIF someone paused or played, and a video Vela closed, keep
/// while Vela runs (`MediaPlaybackMemory`).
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

        for index in 0..<100 {
            memory.rememberVideoPosition(Double(index + 1), for: keys[index])
        }
        #expect(memory.videoPositionCount <= 40)
        #expect(memory.videoPosition(for: keys[99]) == 100)
        #expect(memory.videoPosition(for: keys[0]) == nil)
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

    // MARK: The full-size viewer

    private func viewerItem(_ key: EmbedPlayerKey?) -> ImageViewerItem {
        var item = ImageViewerItem(
            linkURL: URL(string: "https://example.com/spin.gif")!,
            imageURL: URL(string: "https://example.com/spin.gif")!,
            image: LoadedImage(data: Data(), pixelSize: CGSize(width: 160, height: 120), frameCount: 8, utType: "com.compuserve.gif")
        )
        item.playbackKey = key
        return item
    }

    @Test func theViewerOpensAGIFAsTheUserLeftIt() {
        let memory = MediaPlaybackMemory()
        let paused = key()
        let played = key()
        let untouched = key()
        memory.rememberAnimationChoice(false, for: paused)
        memory.rememberAnimationChoice(true, for: played)
        #expect(!viewerItem(paused).playsWhenOpened(reduceMotion: false, memory: memory), "paused in the chat: opens paused")
        #expect(viewerItem(played).playsWhenOpened(reduceMotion: false, memory: memory))
        #expect(viewerItem(untouched).playsWhenOpened(reduceMotion: false, memory: memory), "nobody pressed: plays, as before")
        #expect(viewerItem(nil).playsWhenOpened(reduceMotion: false, memory: memory))
        // Reduce Motion: still until pressed, a remembered play included.
        #expect(!viewerItem(untouched).playsWhenOpened(reduceMotion: true, memory: memory))
        #expect(!viewerItem(played).playsWhenOpened(reduceMotion: true, memory: memory))
        #expect(!viewerItem(paused).playsWhenOpened(reduceMotion: true, memory: memory))
    }

    @Test func aPressInTheViewerIsRememberedAndTheRowFollows() {
        let memory = MediaPlaybackMemory()
        let gif = key()
        var item = viewerItem(gif)
        let told = Presses()
        item.onPlaybackChoice = { told.all.append($0) }
        item.choosePlayback(false, memory: memory)
        #expect(memory.animationChoice(for: gif) == false)
        item.choosePlayback(true, memory: memory)
        #expect(memory.animationChoice(for: gif) == true)
        #expect(told.all == [false, true])
    }

    // MARK: Video positions

    @Test func aVideoPicksUpOnlyBetweenItsStartAndItsEnd() {
        #expect(VideoResume.position(seconds: 42, duration: 600) == 42)
        #expect(VideoResume.position(seconds: 42, duration: nil) == 42)
        #expect(VideoResume.position(seconds: 0.4, duration: 600) == nil, "barely started")
        #expect(VideoResume.position(seconds: 599.5, duration: 600) == nil, "at its end: start over")
        #expect(VideoResume.position(seconds: .nan, duration: 600) == nil)
        #expect(VideoResume.position(seconds: 42, duration: .infinity) == 42, "a stream")
    }
}

/// What the row a viewer was opened from was told.
@MainActor
final class Presses {
    var all: [Bool] = []
}

// MARK: - The store

/// A player that says where it is.
@MainActor
private final class PositionedSurface: EmbedPlaybackSurface {
    let source: EmbedPlayerSource
    let view = NSView(frame: NSRect(x: 0, y: 0, width: 10, height: 10))
    var isInFullscreen = false
    var onEvent: ((EmbedPlaybackEvent) -> Void)?
    var resumePosition: Double?
    private(set) var seeks: [Double] = []
    private(set) var pauseCount = 0
    private(set) var playCount = 0

    init(source: EmbedPlayerSource) {
        self.source = source
    }

    func pause() { pauseCount += 1 }
    func play() { playCount += 1 }
    func seek(to seconds: Double) { seeks.append(seconds) }
    func stop() { view.removeFromSuperview() }
}

/// The players it made.
@MainActor
private final class MadeSurfaces {
    var all: [PositionedSurface] = []
}

@MainActor
@Suite("Embed player store: picking up again")
struct EmbedPlayerResumeTests {
    private let memory = MediaPlaybackMemory()
    private let made = MadeSurfaces()

    private func makeStore() -> EmbedPlayerStore {
        EmbedPlayerStore(
            makeSurface: { [made] source in
                let surface = PositionedSurface(source: source)
                made.all.append(surface)
                return surface
            },
            deferral: { _, _ in },
            memory: memory
        )
    }

    private func key(_ name: String) -> EmbedPlayerKey {
        EmbedPlayerKey(lineID: UUID(), linkID: name)
    }

    @discardableResult
    private func start(_ store: EmbedPlayerStore, _ key: EmbedPlayerKey, source: EmbedPlayerSource? = nil) -> PositionedSurface {
        let url = URL(string: "https://example.com/\(key.linkID).mp4")!
        store.start(
            key,
            source: source ?? .file(url),
            info: EmbedPlayerInfo(linkURL: url, title: key.linkID, provider: nil, siteName: "example.com", aspectRatio: 16.0 / 9.0)
        )
        // swiftlint:disable:next force_cast
        return store.surface(for: key) as! PositionedSurface
    }

    @Test func aPlayerClosedForAFourthPicksUpWhereItWas() {
        let store = makeStore()
        let first = key("a")
        let surface = start(store, first)
        surface.resumePosition = 42
        for name in ["b", "c", "d"] { start(store, key(name)) }
        #expect(!store.isLive(first))
        #expect(memory.videoPosition(for: first) == 42)

        let again = start(store, first)
        #expect(again !== surface)
        #expect(again.seeks == [42])
        #expect(memory.videoPosition(for: first) == nil, "used up")
    }

    @Test func closingTheWindowRemembersEveryPlayer() {
        let store = makeStore()
        let a = key("a")
        let b = key("b")
        start(store, a).resumePosition = 12
        start(store, b).resumePosition = nil
        store.stopAll()
        #expect(memory.videoPosition(for: a) == 12)
        #expect(memory.videoPosition(for: b) == nil, "nowhere to pick up from")
        #expect(start(store, b).seeks.isEmpty)
    }

    @Test func aVideoTheUserStopsStartsOver() {
        let store = makeStore()
        let a = key("a")
        start(store, a).resumePosition = 30
        store.stopAll()
        #expect(memory.videoPosition(for: a) == 30)
        start(store, a).resumePosition = 50
        store.stop(a)
        #expect(memory.videoPosition(for: a) == nil)
        #expect(start(store, a).seeks.isEmpty)
    }

    @Test func aProvidersPlayerStartsThereFromItsAddress() throws {
        let store = makeStore()
        let a = key("yt")
        guard case .embed(let video) = MediaClassifier.classify(URL(string: "https://www.youtube.com/watch?v=aqz-KE-bpKQ")!) else {
            Issue.record("not a YouTube video")
            return
        }
        start(store, a, source: .embed(video)).resumePosition = 95.6
        store.stopAll()
        start(store, a, source: .embed(video))
        let source = try #require(made.all.last?.source)
        guard case .embed(let started) = source else {
            Issue.record("not an embed: \(source)")
            return
        }
        #expect(started.startSeconds == 95)
        let query = URLComponents(url: started.embedURL, resolvingAgainstBaseURL: false)?.queryItems ?? []
        #expect(query.first { $0.name == "start" }?.value == "95")
    }
}

/// A Reddit "GIF" (a muted loop) in the player store: a GIF, not a video.
@MainActor
@Suite("Embed player store: muted loops")
struct EmbedPlayerLoopTests {
    private let memory = MediaPlaybackMemory()
    private let made = MadeSurfaces()

    private func makeStore() -> EmbedPlayerStore {
        EmbedPlayerStore(
            makeSurface: { [made] source in
                let surface = PositionedSurface(source: source)
                made.all.append(surface)
                return surface
            },
            deferral: { _, _ in },
            memory: memory
        )
    }

    private func key(_ name: String) -> EmbedPlayerKey {
        EmbedPlayerKey(lineID: UUID(), linkID: name)
    }

    @discardableResult
    private func start(_ store: EmbedPlayerStore, _ key: EmbedPlayerKey, loop: Bool) -> PositionedSurface {
        let url = URL(string: "https://v.redd.it/\(key.linkID)/HLSPlaylist.m3u8")!
        store.start(
            key, source: loop ? .silentLoop(url) : .file(url),
            info: EmbedPlayerInfo(linkURL: url, title: key.linkID, provider: .reddit, siteName: "Reddit", aspectRatio: 1)
        )
        // swiftlint:disable:next force_cast
        return store.surface(for: key) as! PositionedSurface
    }

    /// In its line, as a row shows it.
    private func host(_ store: EmbedPlayerStore, _ key: EmbedPlayerKey) -> NSView {
        let container = NSView(frame: NSRect(x: 0, y: 0, width: 100, height: 100))
        store.attach(container, for: key, placement: .inline)
        return container
    }

    @Test func loopsAndVideosDontPauseEachOther() {
        let store = makeStore()
        let video = start(store, key("video"), loop: false)
        let loop = start(store, key("loop"), loop: true)
        #expect(video.pauseCount == 0, "starting a loop paused a video")
        let other = start(store, key("other"), loop: false)
        #expect(loop.pauseCount == 0, "starting a video paused a loop")
        #expect(video.pauseCount == 1, "videos are still one at a time")
        loop.onEvent?(.startedPlaying)
        #expect(other.pauseCount == 0)
        other.onEvent?(.startedPlaying)
        #expect(loop.pauseCount == 0)
    }

    @Test func aLoopPlaysAgainWhenItComesBackIntoView() {
        let store = makeStore()
        let k = key("loop")
        let loop = start(store, k, loop: true)
        let container = host(store, k)
        #expect(loop.view.superview === container)
        #expect(memory.animationChoice(for: k) == true, "▶ on its facade is a press of play")

        store.inlineVisibilityChanged(k, isVisible: false)
        #expect(loop.pauseCount == 1)
        store.inlineVisibilityChanged(k, isVisible: true)
        #expect(loop.playCount == 1, "it stayed paused")

        // A video doesn't start by itself.
        let v = key("video")
        let video = start(store, v, loop: false)
        _ = host(store, v)
        store.inlineVisibilityChanged(v, isVisible: false)
        store.inlineVisibilityChanged(v, isVisible: true)
        #expect(video.playCount == 0)
    }

    @Test func reduceMotionKeepsALoopStill() {
        let store = makeStore()
        let k = key("loop")
        let loop = start(store, k, loop: true)
        _ = host(store, k)
        store.inlineVisibilityChanged(k, isVisible: false)
        store.inlineVisibilityChanged(k, isVisible: true, reduceMotion: true)
        #expect(loop.playCount == 0)
        // Played by hand, it plays.
        store.setLoopPlaying(true, for: k)
        #expect(loop.playCount == 1)
    }

    @Test func aLoopTheUserPausedStaysPaused() {
        let store = makeStore()
        let k = key("loop")
        let loop = start(store, k, loop: true)
        _ = host(store, k)
        store.setLoopPlaying(false, for: k)
        #expect(store.isLoopHeld(k))
        #expect(memory.animationChoice(for: k) == false)
        #expect(loop.pauseCount == 1)

        // Leaving the conversation and coming back: still paused.
        store.selectedBufferChanged()
        store.inlineVisibilityChanged(k, isVisible: false)
        store.inlineVisibilityChanged(k, isVisible: true)
        #expect(loop.playCount == 0)

        store.setLoopPlaying(true, for: k)
        #expect(!store.isLoopHeld(k))
        #expect(memory.animationChoice(for: k) == true)
        #expect(loop.playCount == 1)

        // Stopped and started again, it's played: nothing held.
        store.setLoopPlaying(false, for: k)
        store.stop(k)
        #expect(!store.isLoopHeld(k))
        start(store, k, loop: true)
        #expect(memory.animationChoice(for: k) == true)
    }

    @Test func onlyLoopsTakeAPauseOrPlay() {
        let store = makeStore()
        let k = key("video")
        let video = start(store, k, loop: false)
        store.setLoopPlaying(false, for: k)
        #expect(!store.isLoopHeld(k))
        #expect(video.pauseCount == 0)
        #expect(memory.animationChoice(for: k) == nil)
    }
}
