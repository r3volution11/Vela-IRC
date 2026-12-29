// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import CoreGraphics
import Foundation
import Testing
import VelaCore
import VelaStore
import VelaTestKit
@testable import VelaUI

@Suite("Scroll pinning")
struct ScrollPinningTests {
    /// A 600pt viewport whose bottom edge is `distance` above the end of
    /// `content`. The space after the last row, at the very end, is laid out
    /// when it's in the viewport.
    private func at(distance: CGFloat, content: CGFloat = 3000, container: CGFloat = 600) -> ScrollMetrics {
        let maxY = content - distance
        return ScrollMetrics(
            visibleMinY: maxY - container, visibleMaxY: maxY, contentHeight: content, containerHeight: container,
            contentEnd: distance < container ? content : nil
        )
    }

    /// Pinning that has seen `metrics` (idle) as its last frame.
    private func pinning(pinned: Bool, at metrics: ScrollMetrics) -> ScrollPinning {
        var pinning = ScrollPinning(isPinned: pinned)
        _ = pinning.update(metrics, driver: .programmatic)
        return pinning
    }

    // MARK: Bottom tolerance

    @Test func nearAndAtBottom() {
        #expect(ScrollPinning.isNearBottom(at(distance: 40)))
        #expect(!ScrollPinning.isNearBottom(at(distance: 41)))
        #expect(ScrollPinning.isAtBottom(at(distance: 0.5)))
        #expect(!ScrollPinning.isAtBottom(at(distance: 2)))
        // Content shorter than the viewport is always at the bottom.
        let short = ScrollMetrics(visibleMinY: 0, visibleMaxY: 600, contentHeight: 300, containerHeight: 600)
        #expect(ScrollPinning.isAtBottom(short))
    }

    /// The content height is partly estimated, and can run far past the
    /// last row: the bottom is where the space after the last row ends.
    @Test func theLastRowNotTheEstimateIsTheBottom() {
        // At the last row, with the estimate running 600pt further.
        let atEnd = ScrollMetrics(visibleMinY: 1600, visibleMaxY: 2200, contentHeight: 2800, containerHeight: 600, contentEnd: 2200)
        #expect(atEnd.distanceFromBottom == 0)
        #expect(ScrollPinning.isAtBottom(atEnd))
        // The content's height is rounded up to a whole point: resting a
        // fraction past the last row is still at it.
        let rounded = ScrollMetrics(visibleMinY: 1600.5, visibleMaxY: 2200.5, contentHeight: 2201, containerHeight: 600, contentEnd: 2200)
        #expect(ScrollPinning.isAtBottom(rounded))
        // Short of it.
        let above = ScrollMetrics(visibleMinY: 1500, visibleMaxY: 2100, contentHeight: 2800, containerHeight: 600, contentEnd: 2200)
        #expect(above.distanceFromBottom == 100)
        #expect(!ScrollPinning.isAtBottom(above))
        #expect(!ScrollPinning.isNearBottom(above))
        // Past it: empty space below the last row. Near (so a gesture
        // ending there re-pins), but not at the bottom.
        let past = ScrollMetrics(visibleMinY: 1900, visibleMaxY: 2500, contentHeight: 2500, containerHeight: 600, contentEnd: 2200)
        #expect(past.distanceFromBottom == 0)
        #expect(past.distancePastEnd == 300)
        #expect(ScrollPinning.isNearBottom(past))
        #expect(!ScrollPinning.isAtBottom(past))
        // At the bottom edge of the estimated content with the last row
        // nowhere in view: possibly nothing laid out at all.
        let estimated = ScrollMetrics(visibleMinY: 9400, visibleMaxY: 10_000, contentHeight: 10_000, containerHeight: 600)
        #expect(estimated.distanceFromBottom == 0)
        #expect(!ScrollPinning.isAtBottom(estimated))
    }

    /// A pinned list whose visible rect ended up below the last row (the
    /// content height re-estimated under it) or where the last row isn't
    /// laid out scrolls back to it, and stops once it's there.
    @Test func pinnedFollowsBackToTheLastRow() {
        var pinning = pinning(pinned: true, at: at(distance: 0))
        let past = ScrollMetrics(visibleMinY: 33_557, visibleMaxY: 34_027, contentHeight: 34_027, containerHeight: 470, contentEnd: 33_551)
        let r1 = pinning.update(past, driver: .idle)
        #expect(r1)
        let nowhere = ScrollMetrics(visibleMinY: 141_935, visibleMaxY: 142_470, contentHeight: 142_470, containerHeight: 535)
        let r2 = pinning.update(nowhere, driver: .idle)
        #expect(r2)
        #expect(pinning.isPinned)
        let there = ScrollMetrics(visibleMinY: 33_081, visibleMaxY: 33_551, contentHeight: 34_027, containerHeight: 470, contentEnd: 33_551)
        let r3 = pinning.update(there, driver: .idle)
        #expect(!r3)
        #expect(pinning.settle() == false)
    }

    // MARK: Pinned

    @Test func pinnedFollowsGrowth() {
        var pinning = pinning(pinned: true, at: at(distance: 0))
        // A new line or an image loading pushes the bottom down.
        let r47 = pinning.update(at(distance: 320, content: 3320), driver: .idle)
        #expect(r47)
        #expect(pinning.isPinned)
        // Back at the bottom: nothing to do.
        let r50 = pinning.update(at(distance: 0, content: 3320), driver: .idle)
        #expect(!r50)
    }

    @Test func driftWithoutAGestureNeverUnpins() {
        var pinning = pinning(pinned: true, at: at(distance: 0))
        // SwiftUI moving the offset on its own (a lazy row re-measured, a
        // correction during live resize) is pulled back to the bottom.
        let r57 = pinning.update(at(distance: 217), driver: .idle)
        #expect(r57)
        #expect(pinning.isPinned)
        let r59 = pinning.update(at(distance: 900, content: 1800, container: 400), driver: .idle)
        #expect(r59)
        #expect(pinning.isPinned)
    }

    @Test func scrollingUpPastTheToleranceUnpins() {
        var pinning = pinning(pinned: true, at: at(distance: 0))
        // A little peek stays pinned…
        let r66 = pinning.update(at(distance: 30), driver: .user)
        #expect(!r66)
        #expect(pinning.isPinned)
        // …further up unpins.
        let r69 = pinning.update(at(distance: 120), driver: .user)
        #expect(!r69)
        #expect(!pinning.isPinned)
        // Unpinned, growth below doesn't move the reader.
        let r72 = pinning.update(at(distance: 400, content: 3280), driver: .idle)
        #expect(!r72)
        #expect(!pinning.isPinned)
    }

    @Test func rowsMeasuredMidGestureDontRepin() {
        // The reader scrolls up 80pt; then, without moving, rows below are
        // re-measured smaller and the distance shrinks under the tolerance.
        var pinning = pinning(pinned: true, at: at(distance: 0, content: 4000))
        _ = pinning.update(at(distance: 80, content: 4000), driver: .user)
        #expect(!pinning.isPinned)
        let minY = at(distance: 80, content: 4000).visibleMinY
        let shrunk = ScrollMetrics(visibleMinY: minY, visibleMaxY: minY + 600, contentHeight: 3940, containerHeight: 600)
        #expect(shrunk.distanceFromBottom == 20)
        _ = pinning.update(shrunk, driver: .user)
        #expect(!pinning.isPinned)
        // With the bottom anchor, rows shrinking while pinned move the
        // offset up without the reader leaving the bottom.
        var anchored = self.pinning(pinned: true, at: at(distance: 0, content: 4000))
        _ = anchored.update(at(distance: 0, content: 3800), driver: .user)
        #expect(anchored.isPinned)
    }

    @Test func scrollingBackDownRepins() {
        var pinning = pinning(pinned: false, at: at(distance: 800))
        _ = pinning.update(at(distance: 300), driver: .user)
        #expect(!pinning.isPinned)
        _ = pinning.update(at(distance: 35), driver: .user)
        #expect(pinning.isPinned)
    }

    @Test func gestureEndingNearTheBottomRepins() {
        var near = pinning(pinned: false, at: at(distance: 30))
        _ = near.gestureEnded()
        #expect(near.isPinned)
        var far = pinning(pinned: false, at: at(distance: 300))
        _ = far.gestureEnded()
        #expect(!far.isPinned)
    }

    /// New lines (or a sent message) during a gesture that never left the
    /// bottom: the list doesn't scroll under the reader's fingers, so it
    /// follows when the gesture ends. Nothing else would: its geometry has
    /// stopped changing.
    @Test func aFollowHeldBackDuringAGestureHappensWhenItEnds() {
        // Lines arrived (the list now 60 pt short) while fingers rested on
        // the trackpad.
        var resting = pinning(pinned: true, at: at(distance: 0))
        _ = resting.update(at(distance: 60, content: 3060), driver: .user)
        resting.holdBackFollow()
        #expect(resting.followHeldBack)
        let follows = resting.gestureEnded()
        #expect(follows)
        #expect(resting.isPinned)
        #expect(!resting.followHeldBack)
        // Reported once.
        let again = resting.gestureEnded()
        #expect(!again)

        // At the bottom by the end (the anchor kept it there): nothing to do.
        var kept = pinning(pinned: true, at: at(distance: 0))
        kept.holdBackFollow()
        _ = kept.update(at(distance: 0, content: 3060), driver: .user)
        let keptFollows = kept.gestureEnded()
        #expect(!keptFollows)

        // Nothing held back: a peek within the tolerance stays where the
        // reader left it.
        var peek = pinning(pinned: true, at: at(distance: 0))
        _ = peek.update(at(distance: 30), driver: .user)
        let peekFollows = peek.gestureEnded()
        #expect(!peekFollows)
        #expect(peek.isPinned)
    }

    /// A reader who scrolled away during the gesture isn't brought back.
    @Test func aFollowHeldBackIsDroppedWhenTheReaderScrollsAway() {
        var away = pinning(pinned: true, at: at(distance: 0))
        away.holdBackFollow()
        _ = away.update(at(distance: 400), driver: .user)
        #expect(!away.isPinned)
        let follows = away.gestureEnded()
        #expect(!follows)
        #expect(!away.isPinned)

        // Unpinned already: nothing to hold back.
        var unpinned = pinning(pinned: false, at: at(distance: 400))
        unpinned.holdBackFollow()
        #expect(!unpinned.followHeldBack)

        // Jumping to a message drops it too.
        var jumped = pinning(pinned: true, at: at(distance: 0))
        jumped.holdBackFollow()
        jumped.unpin()
        #expect(!jumped.followHeldBack)
    }

    @Test func unpinnedFollowsAgainOnceTheBottomIsInView() {
        var pinning = pinning(pinned: false, at: at(distance: 200))
        // The window grew (or content shrank) until the end is visible.
        let r114 = pinning.update(at(distance: 0, content: 3000, container: 800), driver: .idle)
        #expect(!r114)
        #expect(pinning.isPinned)
    }

    // MARK: The list getting shorter

    /// The composer grew a line while the list followed the newest line.
    /// SwiftUI reports the list at the bottom, anchored, but the scroll view
    /// may not have moved: it scrolls there anew all the same.
    @Test func gettingShorterWhilePinnedScrollsAnew() {
        let before = at(distance: 0)
        var pinning = pinning(pinned: true, at: before)
        let shorter = at(distance: 0, container: 584)
        let follow = pinning.update(shorter, driver: .idle)
        #expect(!follow)
        #expect(pinning.mustScrollToBottomAnew(from: before, to: shorter, driver: .idle))
        // During a programmatic scroll too (the typing line easing in).
        #expect(pinning.mustScrollToBottomAnew(from: before, to: shorter, driver: .programmatic))
        // Not while the reader scrolls, which moves the scroll view itself.
        #expect(!pinning.mustScrollToBottomAnew(from: before, to: shorter, driver: .user))
        // Nor when the list got taller or only its content changed.
        #expect(!pinning.mustScrollToBottomAnew(from: shorter, to: before, driver: .idle))
        #expect(!pinning.mustScrollToBottomAnew(from: before, to: at(distance: 0, content: 3040), driver: .idle))
        #expect(!pinning.mustScrollToBottomAnew(from: nil, to: shorter, driver: .idle))
    }

    /// Scrolled up, the list getting shorter leaves the reader alone.
    @Test func gettingShorterWhileScrolledUpStays() {
        let before = at(distance: 800)
        var pinning = pinning(pinned: false, at: before)
        let shorter = at(distance: 816, container: 584)
        let follow = pinning.update(shorter, driver: .idle)
        #expect(!follow)
        #expect(!pinning.mustScrollToBottomAnew(from: before, to: shorter, driver: .idle))
        #expect(!pinning.isPinned)
    }

    // MARK: Programmatic scrolls

    @Test func programmaticFramesAreIgnoredThenSettled() {
        var pinning = pinning(pinned: true, at: at(distance: 0))
        pinning.unpin()   // jumping to a reply
        let r123 = pinning.update(at(distance: 25), driver: .programmatic)
        #expect(!r123)
        #expect(!pinning.isPinned)
        // It landed near the bottom: follow from here.
        let r126 = pinning.settle()
        #expect(!r126)
        #expect(pinning.isPinned)

        // "Jump to Present" that fell short of the bottom asks for another scroll.
        var short = self.pinning(pinned: false, at: at(distance: 5000))
        short.pin()
        _ = short.update(at(distance: 60), driver: .programmatic)
        let r133 = short.settle()
        #expect(r133)
        #expect(short.isPinned)

        // A jump that lands far up stays unpinned.
        var far = self.pinning(pinned: false, at: at(distance: 0))
        _ = far.update(at(distance: 1500), driver: .programmatic)
        let r139 = far.settle()
        #expect(!r139)
        #expect(!far.isPinned)
    }

    /// Bringing a row selected with the keyboard into view a little above
    /// the bottom: following the newest line from there would cut it off
    /// again, so only landing right at the bottom follows.
    @Test func aScrollToASelectedRowFollowsOnlyFromTheBottom() {
        var near = pinning(pinned: true, at: at(distance: 0))
        near.unpin()
        _ = near.update(at(distance: 25), driver: .programmatic)
        let nearFollows = near.settle(followsNearBottom: false)
        #expect(!nearFollows)
        #expect(!near.isPinned)

        var atBottom = pinning(pinned: false, at: at(distance: 300))
        _ = atBottom.update(at(distance: 0), driver: .programmatic)
        let atBottomFollows = atBottom.settle(followsNearBottom: false)
        #expect(!atBottomFollows)
        #expect(atBottom.isPinned)
    }

    // MARK: Holding the reader's place

    /// An iPhone turning while the reader is up the conversation: the row
    /// they were reading goes back to the top. Where that shows the newest
    /// line, the list doesn't follow it again, so turned back it's at the
    /// same row, not the newest line.
    @Test func aHeldPlaceDoesntFollowTheNewestLineIntoView() {
        var pinning = pinning(pinned: false, at: at(distance: 900))
        pinning.holdPlace()
        #expect(pinning.holdsPlace)
        // Wider, the rows are shorter: the bottom comes into view.
        let follows = pinning.update(at(distance: 0, content: 2400), driver: .idle)
        #expect(!follows)
        #expect(!pinning.isPinned)
        // Nor once the scroll that put the row back has settled near it.
        _ = pinning.update(at(distance: 20, content: 2400), driver: .programmatic)
        let settles = pinning.settle()
        #expect(!settles)
        #expect(!pinning.isPinned)
        // Let go, the bottom in view follows again.
        pinning.releasePlace()
        _ = pinning.update(at(distance: 0, content: 2400), driver: .idle)
        #expect(pinning.isPinned)
    }

    /// The reader scrolling, a gesture ending, a send or Jump to Present:
    /// the place is theirs to move again.
    @Test func theReaderTakesAHeldPlaceBack() {
        var scrolled = pinning(pinned: false, at: at(distance: 900))
        scrolled.holdPlace()
        _ = scrolled.update(at(distance: 880), driver: .user)
        #expect(!scrolled.holdsPlace)

        var gesture = pinning(pinned: false, at: at(distance: 900))
        gesture.holdPlace()
        _ = gesture.gestureEnded()
        #expect(!gesture.holdsPlace)

        var sent = pinning(pinned: false, at: at(distance: 900))
        sent.holdPlace()
        sent.pin()
        #expect(!sent.holdsPlace)
        #expect(sent.isPinned)
    }

    /// Following the newest line, there's no place to hold.
    @Test func aListFollowingTheNewestLineHoldsNoPlace() {
        var pinning = pinning(pinned: true, at: at(distance: 0))
        pinning.holdPlace()
        #expect(!pinning.holdsPlace)
    }

    /// The Mac's window resized while the reader is up the conversation.
    /// On macOS 27.0 a pass at the new width put the list at its newest
    /// line, the rows' estimate short of where the reader was: held, it
    /// doesn't follow it. Once the width holds still, the place is let go,
    /// and the list stays where it is, up the conversation.
    @Test func aPlaceHeldThroughAWidthChangeIsLetGoWhereItIs() {
        var pinning = pinning(pinned: false, at: at(distance: 900))
        pinning.holdPlace()
        let scrolls = pinning.update(at(distance: 0, content: 2400), driver: .idle)
        #expect(!scrolls)
        #expect(!pinning.isPinned)
        // The estimate grew back, and the list is up the conversation again.
        _ = pinning.update(at(distance: 900, content: 3000), driver: .idle)
        let follows = pinning.widthSettled()
        #expect(!follows)
        #expect(!pinning.holdsPlace)
        #expect(!pinning.isPinned)
        // Let go, the bottom coming into view follows again, as before.
        _ = pinning.update(at(distance: 0, content: 2400), driver: .idle)
        #expect(pinning.isPinned)
    }

    /// A window made wide enough to show the newest line: once its width
    /// holds still there, the list follows it again.
    @Test func aWidthThatSettlesAtTheNewestLineFollowsIt() {
        var pinning = pinning(pinned: false, at: at(distance: 900))
        pinning.holdPlace()
        _ = pinning.update(at(distance: 0, content: 2400), driver: .idle)
        #expect(!pinning.isPinned)
        let follows = pinning.widthSettled()
        #expect(follows)
        #expect(pinning.isPinned)
        #expect(!pinning.holdsPlace)
    }

    /// The reader took the place back before the width held still: it's
    /// theirs, and where it is when the width settles changes nothing.
    @Test func aWidthSettlingAfterTheReaderScrolledChangesNothing() {
        var pinning = pinning(pinned: false, at: at(distance: 900))
        pinning.holdPlace()
        _ = pinning.update(at(distance: 880), driver: .user)
        _ = pinning.update(at(distance: 0, content: 2400), driver: .programmatic)
        let follows = pinning.widthSettled()
        #expect(!follows)
        #expect(!pinning.isPinned)
    }
}

@Suite("The clip view in step")
struct ClipViewSyncTests {
    /// SwiftUI reports the list at 2616 while the clip view stayed at 2585
    /// (seen when the composer grew a line): scroll, once.
    @Test func aClipViewOutOfStepIsScrolledForOnce() {
        var sync = ClipViewSync()
        let first = sync.needsScroll(reportedMinY: 2616, clipMinY: 2585)
        #expect(first)
        // The same difference again, with no sign the scroll fixed it:
        // something a scroll can't fix, so it's left alone.
        let repeated = sync.needsScroll(reportedMinY: 2616, clipMinY: 2585)
        #expect(!repeated)
        // Another difference is.
        let other = sync.needsScroll(reportedMinY: 2632, clipMinY: 2585)
        #expect(other)
    }

    /// Once the scroll brought the two together, the same difference
    /// coming back (the composer growing another line) is scrolled for.
    @Test func aDifferenceIsScrolledForAgainOnceTheyAgreed() {
        var sync = ClipViewSync()
        let first = sync.needsScroll(reportedMinY: 2601, clipMinY: 2585)
        #expect(first)
        sync.observe(reportedMinY: 2601, clipMinY: 2601)
        #expect(sync.resynced == nil)
        let next = sync.needsScroll(reportedMinY: 2617, clipMinY: 2601)
        #expect(next)
        // Still apart after the scroll: remembered.
        sync.observe(reportedMinY: 2617, clipMinY: 2601)
        #expect(sync.resynced != nil)
    }

    /// Within a point (fractions of a point rounded to the display's
    /// pixels) the two agree.
    @Test func withinAPointTheyAgree() {
        var sync = ClipViewSync()
        let half = sync.needsScroll(reportedMinY: 2616.5, clipMinY: 2616)
        #expect(!half)
        let one = sync.needsScroll(reportedMinY: 2617, clipMinY: 2616)
        #expect(!one)
        let more = sync.needsScroll(reportedMinY: 2618, clipMinY: 2616)
        #expect(more)
    }

    /// Seen on macOS 26 under load: SwiftUI reported the list at 4472,
    /// 74 pt short of the bottom, while the clip view showed the bottom at
    /// 4545.5. Where the list is shown, it's at the bottom, and a page up
    /// from there is a page from what the reader sees.
    @Test func theListIsWhereTheClipViewShowsIt() {
        var end = ListEnd()
        end.laidOut(at: CGRect(x: 0, y: 5070.5, width: 883, height: 10))
        var reported = ScrollMetrics(visibleMinY: 4472, visibleMaxY: 5007, contentHeight: 5081, containerHeight: 535)
        reported.contentEnd = end.contentEnd(visibleMinY: reported.visibleMinY, visibleMaxY: reported.visibleMaxY)
        #expect(!ScrollPinning.isAtBottom(reported))
        #expect(reported.distanceFromBottom == 74)

        let shown = ClipViewSync.shown(reported, clipMinY: 4545.5, end: end)
        #expect(shown.visibleMinY == 4545.5)
        #expect(shown.visibleMaxY == 5080.5)
        #expect(shown.contentEnd == 5080.5)
        #expect(ScrollPinning.isAtBottom(shown))
        #expect(shown.contentHeight == reported.contentHeight)
        #expect(shown.containerHeight == reported.containerHeight)

        // In step (within a point), the report stands.
        #expect(ClipViewSync.shown(reported, clipMinY: 4472.5, end: end) == reported)
        // Out of date, the end's frame says nothing about where the list ends.
        end.disappeared()
        end.markOutOfDate()
        #expect(ClipViewSync.shown(reported, clipMinY: 4545.5, end: end).contentEnd == nil)
    }
}

@Suite("The end of the list")
struct ListEndTests {
    /// Where the list sits at the bottom, in content coordinates, with the
    /// space after the last row at 3035–3045 (as in the sending test).
    private let bottom = ScrollMetrics(visibleMinY: 2575, visibleMaxY: 3045, contentHeight: 3078, containerHeight: 470)
    private let endFrame = CGRect(x: 0, y: 3035, width: 900, height: 10)

    private func metrics(_ base: ScrollMetrics, contentHeight: CGFloat? = nil, end: ListEnd) -> ScrollMetrics {
        var metrics = base
        if let contentHeight { metrics.contentHeight = contentHeight }
        metrics.contentEnd = end.contentEnd(visibleMinY: metrics.visibleMinY, visibleMaxY: metrics.visibleMaxY)
        return metrics
    }

    @Test func aFrameCountsUntilItTurnsOutOfDate() {
        var end = ListEnd()
        #expect(end.contentEnd(visibleMinY: 2575, visibleMaxY: 3045) == nil)
        end.laidOut(at: endFrame)
        _ = end.appeared()
        #expect(end.isLaidOut)
        #expect(end.contentEnd(visibleMinY: 2575, visibleMaxY: 3045) == 3045)
        // Out of the visible rect.
        #expect(end.contentEnd(visibleMinY: 1000, visibleMaxY: 1470) == nil)
        // Out of the stack, usually only for a moment: it still counts…
        end.disappeared()
        #expect(end.contentEnd(visibleMinY: 2575, visibleMaxY: 3045) == 3045)
        // …until it's found not to be there.
        end.markOutOfDate()
        #expect(end.contentEnd(visibleMinY: 2575, visibleMaxY: 3045) == nil)
        // Still known, for what it's worth.
        #expect(end.frame == endFrame)
        // Back in the stack where it was (no new frame reported): it counts
        // again, and says so.
        let countsAgain = end.appeared()
        #expect(countsAgain)
        #expect(end.contentEnd(visibleMinY: 2575, visibleMaxY: 3045) == 3045)
        // In the stack, it's never out of date.
        end.markOutOfDate()
        #expect(!end.isOutOfDate)
        let unchanged = end.appeared()
        #expect(!unchanged)
        // Laid out somewhere else, it counts there.
        end.disappeared()
        end.markOutOfDate()
        end.laidOut(at: CGRect(x: 0, y: 4035, width: 883, height: 10))
        #expect(!end.isOutOfDate)
        #expect(end.contentEnd(visibleMinY: 3575, visibleMaxY: 4045) == 4045)
    }

    /// Seen on CI and reproduced by narrowing the list just before a send:
    /// the rows were measured anew and everything moved down a thousand
    /// points, the space after the last row out of the stack with it, its
    /// frame unreported. SwiftUI then reported the list at its old offset,
    /// where that old frame sat at the bottom of the visible rect: the list
    /// judged itself at the bottom and stopped, older messages in view. Once
    /// the space is found missing there, it isn't, and it follows the
    /// newest line.
    @Test func aFrameFromBeforeTheRowsMovedIsNotTheBottom() {
        var end = ListEnd()
        end.laidOut(at: endFrame)
        var pinning = ScrollPinning(isPinned: true)
        let follows = pinning.update(metrics(bottom, end: end), driver: .idle)
        #expect(!follows)

        // The rows are measured anew: the space leaves the stack, unreported,
        // and SwiftUI reports the old offset. By the old frame, that's the
        // bottom…
        end.disappeared()
        #expect(ScrollPinning.isAtBottom(metrics(bottom, contentHeight: 4067, end: end)))
        // …but the space isn't there (`MessageListController.queueEndCheck`).
        end.markOutOfDate()
        let moved = metrics(bottom, contentHeight: 4067, end: end)
        #expect(moved.contentEnd == nil)
        #expect(!ScrollPinning.isAtBottom(moved))
        let followsAgain = pinning.update(moved, driver: .idle)
        #expect(followsAgain)
        #expect(pinning.isPinned)

        // Once it's laid out at the bottom again, the list is there.
        end.laidOut(at: CGRect(x: 0, y: 4035, width: 883, height: 10))
        let there = metrics(ScrollMetrics(visibleMinY: 3575, visibleMaxY: 4045, contentHeight: 4045, containerHeight: 470), end: end)
        let followsThere = pinning.update(there, driver: .idle)
        #expect(!followsThere)
    }

    /// An iPhone turned back upright: the rows were laid out again at the
    /// new width, the space after the last row with them, unreported, and
    /// its old frame was in view where it now ended 400 points further
    /// down. Until it's laid out again, the estimate is the end.
    @Test func aNewWidthLeavesTheFrameOutOfDate() {
        var end = ListEnd()
        end.laidOut(at: endFrame)
        #expect(end.contentEnd(visibleMinY: 2575, visibleMaxY: 3045) == 3045)
        end.widthChanged()
        #expect(end.contentEnd(visibleMinY: 2575, visibleMaxY: 3045) == nil)
        #expect(!ScrollPinning.isAtBottom(metrics(bottom, contentHeight: 3445, end: end)))
        end.laidOut(at: CGRect(x: 0, y: 3435, width: 375, height: 10))
        #expect(end.contentEnd(visibleMinY: 2975, visibleMaxY: 3445) == 3445)
    }

    /// Issue #189, as a live resize a page up left it on macOS 27: the lazy
    /// stack laid the space out just below the rows in view, its frame
    /// reported, without it appearing, then let it go without a word as
    /// the rows grew 1,300 points past it. With the reader's row back at
    /// the top, that frame was in view. It isn't the stack holding the
    /// space, so the check a turn later finds it out of date
    /// (`theEndIsCheckedOnTheNextTurn`), and the list is up the
    /// conversation again, Jump to Present with it.
    @Test func aFrameReportedWithoutAppearingIsntTheStackHoldingIt() {
        var end = ListEnd()
        end.laidOut(at: CGRect(x: 0, y: 43905, width: 637, height: 23))
        #expect(!end.isLaidOut)
        let reading = ScrollMetrics(visibleMinY: 43565, visibleMaxY: 44220, contentHeight: 45210, containerHeight: 655)
        // For now, the frame counts…
        #expect(metrics(reading, end: end).contentEnd == 43928)
        // …until it's found not to be there.
        end.markOutOfDate()
        let checked = metrics(reading, end: end)
        #expect(checked.contentEnd == nil)
        #expect(!ScrollPinning.isAtBottom(checked))
        #expect(checked.distanceFromBottom > checked.containerHeight * 0.5)
        // Appearing, the stack holds it, and its frame is current.
        let countsAgain = end.appeared()
        #expect(countsAgain)
        #expect(end.isLaidOut)
    }

    /// The check a turn later: a space that's back in the stack by then was
    /// only early; one still missing is out of date, and the list judges
    /// its position again.
    @MainActor
    @Test func theEndIsCheckedOnTheNextTurn() async throws {
        let session = NetworkSession(config: NetworkConfig(name: "Test", host: "irc.test", nick: "doug"), database: nil)
        let controller = MessageListController(buffer: session.ensureBuffer(name: "#end", kind: .channel, persist: false), session: session)
        controller.isShown = true
        controller.end.laidOut(at: endFrame)
        _ = controller.scrollGeometryChanged(metrics(bottom, end: controller.end))
        #expect(controller.metrics.map(ScrollPinning.isAtBottom) == true)

        // Back in time: nothing to do.
        var judgedAgain = 0
        controller.end.disappeared()
        controller.queueEndCheck { judgedAgain += 1 }
        _ = controller.end.appeared()
        let early = await RunningDeadline.wait(timeout: .seconds(1)) { judgedAgain > 0 }
        #expect(!early)
        #expect(!controller.end.isOutOfDate)

        // Still missing a turn later: out of date, judged again.
        controller.end.disappeared()
        controller.queueEndCheck { judgedAgain += 1 }
        // Asked again before then: one check.
        controller.queueEndCheck { judgedAgain += 1 }
        let checked = await RunningDeadline.wait(timeout: .seconds(5)) { judgedAgain > 0 }
        #expect(checked)
        try await Task.sleep(for: .milliseconds(50))
        #expect(judgedAgain == 1)
        #expect(controller.end.isOutOfDate)
        #expect(controller.contentEnd(in: bottom) == nil)
    }

    /// A frame reported without the space appearing is checked a turn
    /// later as well: it never says the stack holds the space (#189).
    @MainActor
    @Test func aFrameReportedWithoutAppearingIsCheckedOnTheNextTurn() async throws {
        let session = NetworkSession(config: NetworkConfig(name: "Test", host: "irc.test", nick: "doug"), database: nil)
        let controller = MessageListController(buffer: session.ensureBuffer(name: "#end", kind: .channel, persist: false), session: session)
        controller.isShown = true
        controller.end.laidOut(at: endFrame)
        _ = controller.scrollGeometryChanged(metrics(bottom, end: controller.end))
        let judged = controller.metrics?.contentEnd
        #expect(judged == 3045)

        var judgedAgain = 0
        controller.queueEndCheck { judgedAgain += 1 }
        let checked = await RunningDeadline.wait(timeout: .seconds(5)) { judgedAgain > 0 }
        #expect(checked)
        let isOutOfDate = controller.end.isOutOfDate
        let contentEnd = controller.contentEnd(in: bottom)
        #expect(isOutOfDate)
        #expect(contentEnd == nil)
    }
}

@Suite("The list's stack")
struct ListStackChoiceTests {
    @Test func aShortConversationIsLaidOutWhole() {
        var stack = ListStackChoice()
        #expect(stack.laysOutEveryRow)
        let atNone = stack.update(rows: 0)
        let atMost = stack.update(rows: ListStackChoice.wholeUpTo)
        #expect(!atNone && !atMost)
        #expect(stack.laysOutEveryRow)
    }

    @Test func aLongOneOnlyNearWhatsShown() {
        var stack = ListStackChoice()
        let atLazy = stack.update(rows: ListStackChoice.lazyFrom)
        #expect(atLazy)
        #expect(!stack.laysOutEveryRow)
        let longer = stack.update(rows: 5000)
        #expect(!longer)
        #expect(!stack.laysOutEveryRow)
    }

    /// In between, a conversation keeps the stack it has: one line more or
    /// less at the edge never swaps them.
    @Test func betweenItKeepsTheStackItHas() {
        let between = (ListStackChoice.wholeUpTo + 1)..<ListStackChoice.lazyFrom
        var stack = ListStackChoice()
        for rows in between {
            let changed = stack.update(rows: rows)
            #expect(!changed && stack.laysOutEveryRow, "\(rows)")
        }
        let toLazy = stack.update(rows: ListStackChoice.lazyFrom)
        #expect(toLazy)
        for rows in between.reversed() {
            let changed = stack.update(rows: rows)
            #expect(!changed && !stack.laysOutEveryRow, "\(rows)")
        }
        let toWhole = stack.update(rows: ListStackChoice.wholeUpTo)
        #expect(toWhole)
        #expect(stack.laysOutEveryRow)
    }

    /// macOS 26 alone lays short conversations out whole.
    @MainActor
    @Test func onlyOnMacOS26() {
        let session = NetworkSession(config: NetworkConfig(name: "Test", host: "irc.test", nick: "doug"), database: nil)
        let controller = MessageListController(buffer: session.ensureBuffer(name: "#stack", kind: .channel, persist: false), session: session)
        var onMacOS26 = false
        #if os(macOS)
        if #unavailable(macOS 27) { onMacOS26 = true }
        #endif
        #expect(controller.laysOutShortConversationsWhole == onMacOS26)
        #expect(controller.laysOutEveryRow(rows: 10) == onMacOS26)
    }

    /// A new stack makes the rows anew: the space after the last row isn't
    /// laid out until the new stack's appears.
    @MainActor
    @Test func aNewStackLetsTheEndGo() {
        let session = NetworkSession(config: NetworkConfig(name: "Test", host: "irc.test", nick: "doug"), database: nil)
        let controller = MessageListController(buffer: session.ensureBuffer(name: "#stack", kind: .channel, persist: false), session: session)
        controller.laysOutShortConversationsWhole = true
        #expect(controller.laysOutEveryRow(rows: 10))
        controller.end.laidOut(at: CGRect(x: 0, y: 300, width: 600, height: 10))
        _ = controller.end.appeared()
        #expect(!controller.laysOutEveryRow(rows: ListStackChoice.lazyFrom + 1))
        #expect(!controller.end.isLaidOut)
        // The new stack's space appears; the same stack again changes nothing.
        controller.end.laidOut(at: CGRect(x: 0, y: 900, width: 600, height: 10))
        _ = controller.end.appeared()
        #expect(!controller.laysOutEveryRow(rows: ListStackChoice.lazyFrom + 2))
        #expect(controller.end.isLaidOut)
    }
}

@Suite("Line tracking")
struct LineTrackerTests {
    private let start = Date(timeIntervalSince1970: 1_800_000_000)

    private func line(_ nick: String, _ seconds: Double, isSelf: Bool = false, history: Bool = false,
                      kind: ChatLineKind = .message) -> ChatLine {
        ChatLine(time: start.addingTimeInterval(seconds), kind: kind, nick: nick, text: "hi", isSelf: isSelf, isHistory: history)
    }

    @Test func countsAppendedLinesFromOthers() {
        var lines = [line("a", 0), line("b", 1)]
        var tracker = LineTracker(lines: lines)
        lines += [line("c", 2), line("me", 3, isSelf: true, history: true), line("x", 4, kind: .join)]
        let change = tracker.update(lines)
        #expect(change.appended == 3)
        #expect(change.newFromOthers == 1)
        #expect(change.inserted == 0)
        #expect(!change.sentMessage)
    }

    @Test func detectsSentMessages() {
        var lines = [line("a", 0), line("me", 1, isSelf: true)]
        var tracker = LineTracker(lines: lines)
        // An own line that was already there isn't "just sent".
        let r168 = tracker.update(lines).sentMessage
        #expect(!r168)
        lines.append(line("me", 2, isSelf: true))
        let r170 = tracker.update(lines).sentMessage
        #expect(r170)
        // Reported once.
        lines.append(line("b", 3))
        let r173 = tracker.update(lines).sentMessage
        #expect(!r173)
        // Actions count; own joins and replayed own messages don't.
        lines.append(line("me", 4, isSelf: true, kind: .action))
        let r176 = tracker.update(lines).sentMessage
        #expect(r176)
        lines.append(line("me", 5, isSelf: true, kind: .join))
        lines.append(line("me", 6, isSelf: true, history: true))
        let r179 = tracker.update(lines).sentMessage
        #expect(!r179)
    }

    @Test func detectsSentMessageInsertedBeforeTheLastLine() {
        // The bouncer's clock runs ahead: local echo sorts before the newest line.
        var lines = [line("a", 0), line("b", 10)]
        var tracker = LineTracker(lines: lines)
        lines.insert(line("me", 9, isSelf: true), at: 1)
        let change = tracker.update(lines)
        #expect(change.sentMessage)
        #expect(change.appended == 0)
        #expect(change.inserted == 1)
    }

    @Test func historyInsertedAboveIsNotNew() {
        var lines = [line("a", 100), line("b", 101)]
        var tracker = LineTracker(lines: lines)
        lines.insert(contentsOf: [line("old", 1), line("old", 2)], at: 0)
        let change = tracker.update(lines)
        #expect(change.appended == 0)
        #expect(change.newFromOthers == 0)
        #expect(change.inserted == 2)
    }

    @Test func signatureNoticesAppendsInsertionsAndTrims() {
        let lines = [line("a", 0), line("b", 1), line("c", 2)]
        let base = LinesSignature(lines)
        #expect(LinesSignature(lines + [line("d", 3)]) != base)
        #expect(LinesSignature([line("z", -1)] + lines) != base)
        #expect(LinesSignature(Array(lines.dropFirst())) != base)
        #expect(LinesSignature(lines) == base)
    }
}

@Suite("Settling at the bottom")
struct BottomSettleTests {
    /// Checks every `every` seconds, never at the bottom, until the settle
    /// gives up; returns the anchors it scrolled with.
    private func tries(every waited: TimeInterval, settle: inout BottomSettle) -> [CGFloat] {
        var anchors: [CGFloat] = []
        for _ in 0..<10_000 {
            switch settle.check(waited: waited, otherScrollUnderWay: false, atBottom: false) {
            case .scroll(let anchor): anchors.append(anchor)
            case .wait: continue
            case .done: return anchors
            }
        }
        Issue.record("never gave up")
        return anchors
    }

    @Test func stopsOnceAtTheBottom() {
        var settle = BottomSettle()
        #expect(settle.check(waited: 0.03, otherScrollUnderWay: false, atBottom: true) == .done(settleBack: false))
        // Got there on a try with another anchor: back on `.bottom`.
        var nudged = BottomSettle()
        guard case .scroll(let anchor) = nudged.check(waited: 0.03, otherScrollUnderWay: false, atBottom: false) else {
            Issue.record("didn't scroll")
            return
        }
        #expect(anchor != 1)
        #expect(nudged.check(waited: 0.03, otherScrollUnderWay: false, atBottom: true) == .done(settleBack: true))
        // A scroll made anew, off `.bottom`, settles back on it; its first
        // try uses another anchor, so that isn't ignored either.
        var anew = BottomSettle(firstAnchor: BottomSettle.anewAnchor)
        #expect(BottomSettle.anewAnchor != 1)
        #expect(anew.check(waited: 0.03, otherScrollUnderWay: false, atBottom: true) == .done(settleBack: true))
        var anewTry = BottomSettle(firstAnchor: BottomSettle.anewAnchor)
        guard case .scroll(let first) = anewTry.check(waited: 0.03, otherScrollUnderWay: false, atBottom: false) else {
            Issue.record("didn't scroll")
            return
        }
        #expect(first != BottomSettle.anewAnchor)
    }

    /// Time, not a count of tries: checks every 30 ms keep going for the
    /// whole budget, each try with an anchor other than the last.
    @Test func keepsTryingForTheBudget() {
        var settle = BottomSettle()
        let anchors = tries(every: BottomSettle.interval, settle: &settle)
        let inBudget = anchors.count - BottomSettle.lateTries.count
        #expect(Double(inBudget) * BottomSettle.interval >= BottomSettle.budget - BottomSettle.interval)
        #expect(zip([1] + anchors, anchors).allSatisfy { $0 != $1 })
        #expect(anchors.allSatisfy { abs($0 - 1) < 0.001 })
    }

    /// A busy main actor delays every check by half a second: the budget
    /// runs out in time, but not before the minimum number of tries.
    @Test func aBusyMainActorStillGetsItsTries() {
        var settle = BottomSettle()
        let anchors = tries(every: 0.5, settle: &settle)
        #expect(anchors.count == BottomSettle.minimumTries + BottomSettle.lateTries.count)
    }

    /// Time while another scroll or animation runs doesn't count.
    @Test func otherScrollsDontUseTheBudget() {
        var settle = BottomSettle()
        for _ in 0..<500 {
            #expect(settle.check(waited: 0.03, otherScrollUnderWay: true, atBottom: false) == .wait)
        }
        #expect(settle.spent == 0)
        #expect(settle.tries == 0)
        #expect(settle.wait == BottomSettle.interval)
        guard case .scroll = settle.check(waited: 0.03, otherScrollUnderWay: false, atBottom: false) else {
            Issue.record("didn't scroll once the other scroll ended")
            return
        }
    }

    /// Once the budget is spent: a few tries further apart, then it stops.
    @Test func lateTriesThenStops() {
        var settle = BottomSettle()
        while settle.wait == BottomSettle.interval {
            _ = settle.check(waited: BottomSettle.interval, otherScrollUnderWay: false, atBottom: false)
        }
        var waits: [TimeInterval] = []
        var step = BottomSettle.Step.wait
        repeat {
            waits.append(settle.wait)
            step = settle.check(waited: settle.wait, otherScrollUnderWay: false, atBottom: false)
        } while step != .done(settleBack: true) && step != .done(settleBack: false)
        #expect(Array(waits.prefix(BottomSettle.lateTries.count)) == BottomSettle.lateTries)
        #expect(settle.lateTriesMade == BottomSettle.lateTries.count)
    }

    /// Seen on macOS 26 as the composer grew a line: the list at the
    /// stack's estimate of the bottom (5529.5), 600 pt past the last row,
    /// nothing in view, the space after the last row judged out of date,
    /// and each scroll to it by id changing nothing. Twice like that, it's
    /// stuck.
    @Test func stuckPastTheEndScrollsBack() {
        let past = ScrollMetrics(visibleMinY: 5529.5, visibleMaxY: 6032.5, contentHeight: 6033, containerHeight: 503)
        var stuck = BottomSettle.Stuck()
        var results: [Bool] = []
        for _ in 0..<3 { results.append(stuck.check(past, showsNoRows: true, endIsOutOfDate: true)) }
        #expect(results == [false, false, true])

        // A try that moved the list starts the count again.
        var moved = past
        moved.visibleMinY = 5400
        results = (0..<2).map { _ in stuck.check(moved, showsNoRows: true, endIsOutOfDate: true) }
        #expect(results == [false, false])
        // Rows in view, or a space that isn't out of date: never stuck.
        var rows = BottomSettle.Stuck()
        results = (0..<4).map { _ in rows.check(past, showsNoRows: false, endIsOutOfDate: true) }
        #expect(!results.contains(true))
        var current = BottomSettle.Stuck()
        results = (0..<4).map { _ in current.check(past, showsNoRows: true, endIsOutOfDate: false) }
        #expect(!results.contains(true))
    }
}
