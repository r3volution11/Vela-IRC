// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppKit
import AVFoundation
import SwiftUI
import Testing
@testable import VelaCore
@testable import VelaMedia
import VelaStore
import VelaTestKit
@testable import VelaUI

extension LinkSelectionTests {
    /// Leaving a conversation and coming back: a GIF someone paused stays
    /// paused, a video is where it was, paused, and a Reddit "GIF" plays
    /// again unless someone paused it. And the full-size viewer opens a GIF
    /// as it was left.
    ///
    /// Nested in the serialized `LinkSelectionTests` with the other suites
    /// that use offscreen windows.
    @MainActor
    @Suite("Media coming back to a conversation", .serialized)
    struct MediaPlaybackHostedTests {
        private static let gifLink = URL(string: "https://gifs.example.com/vela-tests/spin.gif")!
        private static let videoLink = URL(string: "https://videos.example.com/vela-tests/clip.mp4")!
        private static let gifLabel = "Animated image: spin.gif"

        private struct Hosted {
            let window: KeyboardHostedWindow
            let media: BufferModel
            let quiet: BufferModel
            let line: ChatLine
        }

        /// The main window on a conversation whose newest line links to
        /// `link`, and a quiet one to switch to. Media loads by itself, and
        /// Reduce Motion is off.
        private func host(_ link: URL) async throws -> Hosted {
            var made: (media: BufferModel, quiet: BufferModel, line: ChatLine)?
            let window = try await KeyboardHostedWindow.show(configure: { app in
                app.settings[.mediaAutoLoad] = true
                app.settings[.accessibilityReduceMotion] = .off
                guard let session = app.sessions.first else { return }
                let start = Date().addingTimeInterval(-600)
                let media = session.ensureBuffer(name: "##media-\(UUID().uuidString.prefix(6))", kind: .channel, persist: false)
                let line = ChatLine(
                    msgid: UUID().uuidString, time: start.addingTimeInterval(60), kind: .message,
                    nick: "ada", userHost: "ada@user/ada", text: "look \(link.absoluteString)", isHistory: true
                )
                media.insertSorted([
                    ChatLine(msgid: UUID().uuidString, time: start, kind: .message, nick: "wren", userHost: "wren@user/wren", text: "anything new?", isHistory: true),
                    line,
                ])
                let quiet = session.ensureBuffer(name: "##quiet-\(UUID().uuidString.prefix(6))", kind: .channel, persist: false)
                quiet.insertSorted([
                    ChatLine(msgid: UUID().uuidString, time: start, kind: .message, nick: "eve", userHost: "eve@user/eve", text: "a quiet line", isHistory: true),
                ])
                app.select(media)
                made = (media, quiet, line)
            }, reduceMotion: false)
            let (media, quiet, line) = try #require(made)
            return Hosted(window: window, media: media, quiet: quiet, line: line)
        }

        /// Switches to the quiet conversation, waits past the players'
        /// grace, and comes back.
        private func goAwayAndBack(_ hosted: Hosted) async throws {
            hosted.window.app.select(hosted.quiet)
            try await hosted.window.settle()
            try await Task.sleep(for: EmbedPlayerStore.adoptionGrace + .milliseconds(300))
            hosted.window.app.select(hosted.media)
            try await hosted.window.settle()
        }

        // MARK: VoiceOver's view

        /// The custom actions' names of the element VoiceOver calls `label`;
        /// nil while there's none.
        private func actions(of label: String, in hosted: Hosted) -> [NSAccessibilityCustomAction]? {
            var found: [NSAccessibilityCustomAction]?
            func visit(_ object: AnyObject) {
                guard found == nil else { return }
                if (object.accessibilityLabel?() ?? nil) == label {
                    found = (object.accessibilityCustomActions?() ?? nil) ?? []
                    return
                }
                for child in (object.accessibilityChildren?() ?? nil) ?? [] { visit(child as AnyObject) }
            }
            visit(hosted.window.window)
            return found
        }

        /// Waits for the GIF to load and offer `action` ("Pause animation"
        /// while it plays, "Play animation" while it's paused).
        private func waitForGIF(offering action: String, in hosted: Hosted) async -> Bool {
            await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(50)) {
                hosted.window.window.contentView?.layoutSubtreeIfNeeded()
                return actions(of: Self.gifLabel, in: hosted)?.contains { $0.name == action } == true
            }
        }

        private func perform(_ name: String, on label: String, in hosted: Hosted) async throws {
            let actions = actions(of: label, in: hosted) ?? []
            let action = try #require(actions.first { $0.name == name }, "\(label): \(actions.map(\.name))")
            if let handler = action.handler {
                _ = handler()
            } else {
                _ = action.target?.perform(action.selector)
            }
            try await hosted.window.settle()
        }

        // MARK: GIFs

        @Test func aGIFYouPauseStaysPausedWhenYouComeBack() async throws {
            // The GIF, with no network: 8 frames, 160 × 120.
            await ImageLoader.shared.remember(
                LoadedImage(data: GIFMediaStandIn.animatedGIF, pixelSize: CGSize(width: 160, height: 120), frameCount: 8, utType: "com.compuserve.gif"),
                for: Self.gifLink
            )
            let hosted = try await host(Self.gifLink)
            defer { hosted.window.close() }
            EnhancedAccessibility.begin()
            defer { EnhancedAccessibility.end() }
            let key = EmbedPlayerKey(lineID: hosted.line.id, linkID: EmbedLink(url: Self.gifLink).id)
            let memory = MediaPlaybackMemory.shared

            #expect(await waitForGIF(offering: "Pause animation", in: hosted), "the GIF didn't play")
            // Leaving pauses it by itself, which isn't a choice: back, it plays.
            try await goAwayAndBack(hosted)
            #expect(await waitForGIF(offering: "Pause animation", in: hosted), "the GIF didn't play again")
            #expect(memory.animationChoice(for: key) == nil, "an automatic pause was remembered")

            try await perform("Pause animation", on: Self.gifLabel, in: hosted)
            #expect(await waitForGIF(offering: "Play animation", in: hosted), "pausing didn't pause")
            #expect(memory.animationChoice(for: key) == false)

            try await goAwayAndBack(hosted)
            #expect(await waitForGIF(offering: "Play animation", in: hosted), "the GIF came back playing")
            // And stays so once it has loaded and settled.
            try await Task.sleep(for: .milliseconds(400))
            try await hosted.window.settle()
            #expect(actions(of: Self.gifLabel, in: hosted)?.map(\.name).contains("Play animation") == true)

            // Playing it again is remembered too.
            try await perform("Play animation", on: Self.gifLabel, in: hosted)
            #expect(await waitForGIF(offering: "Pause animation", in: hosted))
            try await goAwayAndBack(hosted)
            #expect(await waitForGIF(offering: "Pause animation", in: hosted), "the GIF played again came back paused")
            #expect(memory.animationChoice(for: key) == true)
        }

        // MARK: Videos

        /// A video file of `seconds` seconds at 10 frames a second, on disk.
        private static func videoFile(seconds: Int) async throws -> URL {
            let fileURL = FileManager.default.temporaryDirectory.appending(path: "vela-resume-\(UUID().uuidString).mp4")
            let writer = try AVAssetWriter(outputURL: fileURL, fileType: .mp4)
            let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
                AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: 160, AVVideoHeightKey: 90,
            ])
            input.expectsMediaDataInRealTime = false
            let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
                kCVPixelBufferWidthKey as String: 160,
                kCVPixelBufferHeightKey as String: 90,
            ])
            writer.add(input)
            #expect(writer.startWriting())
            writer.startSession(atSourceTime: .zero)
            for frame in 0..<(seconds * 10) {
                // A writer that fails is never ready again: stop, rather than
                // wait for good.
                let ready = await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(5)) {
                    input.isReadyForMoreMediaData || writer.status != .writing
                }
                try #require(ready, "the video writer took no frame for 30 seconds")
                try #require(writer.status == .writing, "the video writer stopped: \(String(describing: writer.error))")
                let pool = try #require(adaptor.pixelBufferPool)
                var buffer: CVPixelBuffer?
                CVPixelBufferPoolCreatePixelBuffer(nil, pool, &buffer)
                let pixels = try #require(buffer)
                CVPixelBufferLockBaseAddress(pixels, [])
                if let base = CVPixelBufferGetBaseAddress(pixels) {
                    memset(base, Int32(frame * 7 % 255), CVPixelBufferGetDataSize(pixels))
                }
                CVPixelBufferUnlockBaseAddress(pixels, [])
                adaptor.append(pixels, withPresentationTime: CMTime(value: CMTimeValue(frame), timescale: 10))
            }
            input.markAsFinished()
            await writer.finishWriting()
            #expect(writer.status == .completed)
            return fileURL
        }

        @Test func aVideoComesBackPausedWhereItWas() async throws {
            let file = try await Self.videoFile(seconds: 30)
            defer { try? FileManager.default.removeItem(at: file) }
            let hosted = try await host(Self.videoLink)
            defer { hosted.window.close() }
            let store = EmbedPlayerStore.shared
            let key = EmbedPlayerKey(lineID: hosted.line.id, linkID: EmbedLink(url: Self.videoLink).id)
            defer { store.stop(key) }
            let info = EmbedPlayerInfo(linkURL: Self.videoLink, title: "clip.mp4", provider: nil, siteName: "videos.example.com", aspectRatio: 16.0 / 9.0)
            // As ▶ does, but from the file on disk.
            store.start(key, source: .file(file), info: info)
            let surface = try #require(store.surface(for: key) as? FilePlayerSurface)
            let player = surface.player

            let inItsLine = await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(50)) {
                surface.view.window === hosted.window.window
            }
            #expect(inItsLine, "the player isn't in its line")
            let played = await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(50)) {
                player.currentTime().seconds >= 1.5
            }
            #expect(played, "the video didn't play")

            try await goAwayAndBack(hosted)
            #expect(player.rate == 0, "leaving didn't pause it")
            let position = player.currentTime().seconds
            #expect(position >= 1.5)

            let back = await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(50)) {
                surface.view.window === hosted.window.window
            }
            #expect(back, "the player didn't come back to its line")
            #expect(store.placement(of: key) == .inline)
            #expect(store.surface(for: key) === surface, "the player was made again")
            // Paused where it was, and it stays paused.
            try await Task.sleep(for: .milliseconds(500))
            #expect(player.rate == 0, "it played by itself")
            #expect(abs(player.currentTime().seconds - position) < 0.2, "moved from \(position) to \(player.currentTime().seconds)")

            // Closing the window closes it; played again, it picks up there.
            store.stopAll()
            #expect(!store.isLive(key))
            #expect(abs((MediaPlaybackMemory.shared.videoPosition(for: key) ?? 0) - position) < 0.2)
            store.start(key, source: .file(file), info: info)
            let again = try #require(store.surface(for: key) as? FilePlayerSurface)
            // Held still, so only the seek can move it.
            again.pause()
            let resumed = await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(50)) {
                again.player.currentItem?.status == .readyToPlay && again.player.currentTime().seconds > 0.5
            }
            #expect(resumed, "it started over, at \(again.player.currentTime().seconds)")
            #expect(abs(again.player.currentTime().seconds - position) < 0.2)
        }

        /// Leaving the conversation and coming back never takes the AVKit
        /// player out of the window: it waits there, hidden, and moves into
        /// its line again. AVKit's player view shows its controls each time
        /// it moves into a window, so before #246 every return flashed them.
        @Test func aVideoWaitsInItsWindowWhileItsConversationIsAway() async throws {
            let file = try await Self.videoFile(seconds: 30)
            defer { try? FileManager.default.removeItem(at: file) }
            let hosted = try await host(Self.videoLink)
            defer { hosted.window.close() }
            let store = EmbedPlayerStore.shared
            let key = EmbedPlayerKey(lineID: hosted.line.id, linkID: EmbedLink(url: Self.videoLink).id)
            defer { store.stop(key) }
            store.start(key, source: .file(file), info: EmbedPlayerInfo(
                linkURL: Self.videoLink, title: "clip.mp4", provider: nil, siteName: "videos.example.com", aspectRatio: 16.0 / 9.0
            ), bufferID: hosted.media.id)
            let surface = try #require(store.surface(for: key) as? FilePlayerSurface)
            let window = hosted.window.window
            func inItsLine() -> Bool {
                surface.view.window === window && surface.view.superview is EmbedPlayerContainerView
                    && !surface.view.isHiddenOrHasHiddenAncestor
            }
            #expect(await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(50)) { inItsLine() }, "the player isn't in its line")

            hosted.window.app.select(hosted.quiet)
            try await hosted.window.settle()
            #expect(surface.view.window === window, "the player left the window with its conversation")
            #expect(surface.view.superview is EmbedPlayerParkingView)
            #expect(surface.view.isHiddenOrHasHiddenAncestor, "the parked player shows")
            try await Task.sleep(for: EmbedPlayerStore.adoptionGrace + .milliseconds(300))
            #expect(surface.view.window === window)
            #expect(surface.player.rate == 0, "leaving didn't pause it")

            hosted.window.app.select(hosted.media)
            try await hosted.window.settle()
            #expect(await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(50)) { inItsLine() }, "the player didn't come back to its line")
            #expect(store.surface(for: key) === surface, "the player was made again")
            #expect(surface.playerView.player === surface.player)
            #expect(surface.player.rate == 0, "it played by itself")
        }

        // MARK: Reddit's "GIFs"

        /// A muted loop (a Reddit "GIF") plays again when its conversation
        /// comes back, unless the user paused it, as a GIF does.
        @Test func aRedditGIFPlaysAgainWhenYouComeBackUnlessYouPausedIt() async throws {
            let file = try await Self.videoFile(seconds: 3)
            defer { try? FileManager.default.removeItem(at: file) }
            let hosted = try await host(Self.videoLink)
            defer { hosted.window.close() }
            let store = EmbedPlayerStore.shared
            let key = EmbedPlayerKey(lineID: hosted.line.id, linkID: EmbedLink(url: Self.videoLink).id)
            defer { store.stop(key) }
            // As ▶ on a Reddit "GIF" does, but from the file on disk.
            store.start(key, source: .silentLoop(file), info: EmbedPlayerInfo(
                linkURL: Self.videoLink, title: "clip", provider: .reddit, siteName: "Reddit", aspectRatio: 16.0 / 9.0
            ))
            let player = try #require(store.surface(for: key) as? FilePlayerSurface).player
            #expect(player.isMuted)
            func playing() async -> Bool {
                await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(50)) { player.rate > 0 }
            }
            #expect(await playing(), "it didn't play")

            try await goAwayAndBack(hosted)
            #expect(await playing(), "it stayed paused after coming back")
            #expect(MediaPlaybackMemory.shared.animationChoice(for: key) == true)

            // Paused by the user: it stays paused.
            store.setLoopPlaying(false, for: key)
            #expect(player.rate == 0)
            try await goAwayAndBack(hosted)
            try await Task.sleep(for: .milliseconds(500))
            #expect(player.rate == 0, "it played by itself")
            #expect(MediaPlaybackMemory.shared.animationChoice(for: key) == false)

            store.setLoopPlaying(true, for: key)
            #expect(await playing())
        }

        // MARK: The full-size viewer

        /// A GIF paused in the chat opens paused full size; Play there plays
        /// it, and is remembered and told to the row.
        @Test func theViewerOpensAPausedGIFPaused() async throws {
            let link = URL(string: "https://gifs.example.com/vela-tests/viewer.gif")!
            let key = EmbedPlayerKey(lineID: UUID(), linkID: EmbedLink(url: link).id)
            MediaPlaybackMemory.shared.rememberAnimationChoice(false, for: key)
            var item = ImageViewerItem(
                linkURL: link, imageURL: link,
                image: LoadedImage(data: GIFMediaStandIn.animatedGIF, pixelSize: CGSize(width: 160, height: 120), frameCount: 8, utType: "com.compuserve.gif")
            )
            item.playbackKey = key
            let told = Presses()
            item.onPlaybackChoice = { told.all.append($0) }
            let shown = item
            let hosted = try await KeyboardHostedWindow.show(configure: { app in
                app.settings[.accessibilityReduceMotion] = .off
            }, reduceMotion: false, content: {
                AnyView(ImageViewerView(item: shown, onClose: {}))
            })
            defer { hosted.close() }
            let opened = await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(50)) {
                hosted.accessibilityFrames()["Play"] != nil
            }
            #expect(opened, "it didn't open paused: \(hosted.accessibilityFrames().keys.sorted())")

            try await hosted.click("Play")
            let played = await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(50)) {
                hosted.accessibilityFrames()["Pause"] != nil
            }
            #expect(played, "Play didn't play")
            #expect(MediaPlaybackMemory.shared.animationChoice(for: key) == true)
            #expect(told.all == [true])
        }

        @Test func theViewerPlaysAGIFNobodyPressed() async throws {
            let link = URL(string: "https://gifs.example.com/vela-tests/untouched.gif")!
            var item = ImageViewerItem(
                linkURL: link, imageURL: link,
                image: LoadedImage(data: GIFMediaStandIn.animatedGIF, pixelSize: CGSize(width: 160, height: 120), frameCount: 8, utType: "com.compuserve.gif")
            )
            item.playbackKey = EmbedPlayerKey(lineID: UUID(), linkID: EmbedLink(url: link).id)
            let shown = item
            let hosted = try await KeyboardHostedWindow.show(configure: { app in
                app.settings[.accessibilityReduceMotion] = .off
            }, reduceMotion: false, content: {
                AnyView(ImageViewerView(item: shown, onClose: {}))
            })
            defer { hosted.close() }
            let playing = await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(50)) {
                hosted.accessibilityFrames()["Pause"] != nil
            }
            #expect(playing, "it didn't play: \(hosted.accessibilityFrames().keys.sorted())")
        }
    }
}
