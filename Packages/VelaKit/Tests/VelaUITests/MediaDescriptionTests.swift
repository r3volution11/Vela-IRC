// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import CoreGraphics
import Foundation
import Testing
import VelaMedia
@testable import VelaUI

/// What VoiceOver reads for images, GIFs, videos and link cards, and the
/// touch viewer's zoom without gestures.
@MainActor
@Suite("Media descriptions")
struct MediaDescriptionTests {
    private func url(_ string: String) -> URL { URL(string: string)! }

    // MARK: Inline images

    @Test func imagesSayWhatTheyShow() {
        let link = url("https://i.imgur.com/AbCd123.jpg")
        #expect(InlineImageView.accessibilityLabel(description: "A cat asleep on a keyboard", linkURL: link, isAnimated: false)
            == "Image: A cat asleep on a keyboard")
        #expect(InlineImageView.accessibilityLabel(description: " Spinning earth ", linkURL: link, isAnimated: true)
            == "Animated image: Spinning earth")
    }

    @Test func imagesFallBackToTheirFileNameOrSite() {
        // The file name, percent-decoded.
        #expect(InlineImageView.accessibilityLabel(
            description: nil, linkURL: url("https://upload.wikimedia.org/a/Rotating_earth%20(large).gif"), isAnimated: true
        ) == "Animated image: Rotating_earth (large).gif")
        #expect(InlineImageView.accessibilityLabel(description: "  ", linkURL: url("https://example.com/cat.png"), isAnimated: false)
            == "Image: cat.png")
        // No file name: where it's from.
        #expect(InlineImageView.accessibilityLabel(description: nil, linkURL: url("https://imgur.com/AbCd123"), isAnimated: false)
            == "Image from imgur.com")
        #expect(InlineImageView.accessibilityLabel(description: nil, linkURL: url("https://www.example.com/"), isAnimated: false)
            == "Image from example.com")
    }

    @Test func aPreviewDescribesItsImage() {
        let link = url("https://example.com/photo")
        var preview = LinkPreview(url: link, kind: .image, mediaURL: url("https://cdn.example.com/p.jpg"))
        // A direct image's preview says nothing more: the file name it is.
        #expect(InlineImageView.accessibilityLabel(description: preview.mediaDescription, linkURL: link, isAnimated: false)
            == "Image from example.com")
        preview.title = "Harbor at dusk"
        #expect(InlineImageView.accessibilityLabel(description: preview.mediaDescription, linkURL: link, isAnimated: false)
            == "Image: Harbor at dusk")
        preview.imageDescription = "Boats moored in a harbor at dusk"
        #expect(InlineImageView.accessibilityLabel(description: preview.mediaDescription, linkURL: link, isAnimated: false)
            == "Image: Boats moored in a harbor at dusk")
    }

    // MARK: GIFs

    @Test func gifsPreferAltTextThenTheirTitle() {
        let link = url("https://tenor.com/view/karate-kid-gif-10249931")
        let titled = GIFInfo(provider: .tenor, title: "Karate Kid Body Bag GIF")
        #expect(InlineGIFView.accessibilityLabel(description: nil, gif: titled, linkURL: link)
            == "GIF, Karate Kid Body Bag GIF, via Tenor")
        #expect(InlineGIFView.accessibilityLabel(description: "Daniel LaRusso laughing", gif: titled, linkURL: link)
            == "GIF, Daniel LaRusso laughing, via Tenor")
        #expect(InlineGIFView.shownDescription("  ", gif: titled) == "Karate Kid Body Bag GIF")

        let untitled = GIFInfo(provider: .giphy)
        #expect(InlineGIFView.shownDescription(nil, gif: untitled) == nil)
        #expect(InlineGIFView.accessibilityLabel(
            description: nil, gif: untitled, linkURL: url("https://media.giphy.com/media/W0Jhy2gEBx4mQIf6Vh/giphy.gif")
        ) == "GIF, giphy.gif, via GIPHY")
    }

    // MARK: Videos

    @Test func directVideosUseATitleWhenThereIsOne() {
        let link = url("https://interactive-examples.mdn.mozilla.net/media/cc0-videos/flower.mp4")
        #expect(DirectVideoView.name(title: nil, linkURL: link) == "flower.mp4")
        #expect(DirectVideoView.name(title: "  ", linkURL: link) == "flower.mp4")
        #expect(DirectVideoView.name(title: "A flower opening", linkURL: link) == "A flower opening")
    }

    // MARK: Link cards

    private func card(alt: String?, title: String? = "Harbor at dusk", summary: String? = "Photos from the coast.") -> LinkPreview {
        LinkPreview(
            url: url("https://example.com/harbor"), kind: .page, title: title, summary: summary, siteName: "Example",
            imageURL: url("https://cdn.example.com/harbor.jpg"), imageDescription: alt
        )
    }

    @Test func cardsNameTheirImage() {
        let described = card(alt: "Boats moored in a harbor")
        #expect(LinkCardView.accessibilitySummary(described, showsImage: true, imageBlurred: false)
            == "Link preview, Example, Harbor at dusk, Photos from the coast., with image: Boats moored in a harbor")
        // No image drawn (text only, or it failed): nothing to name.
        #expect(LinkCardView.accessibilitySummary(described, showsImage: false, imageBlurred: false)
            == "Link preview, Example, Harbor at dusk, Photos from the coast.")
        // Blurred: what it shows stays hidden until it's revealed.
        #expect(LinkCardView.accessibilitySummary(described, showsImage: true, imageBlurred: true)
            == "Link preview, Example, Harbor at dusk, Photos from the coast., image blurred")
    }

    @Test func cardsSkipAltTextThatRepeatsThem() {
        #expect(LinkCardView.accessibilitySummary(card(alt: nil), showsImage: true, imageBlurred: false)
            == "Link preview, Example, Harbor at dusk, Photos from the coast.")
        #expect(LinkCardView.accessibilitySummary(card(alt: "harbor at dusk"), showsImage: true, imageBlurred: false)
            == "Link preview, Example, Harbor at dusk, Photos from the coast.")
        #expect(LinkCardView.accessibilitySummary(card(alt: "Example"), showsImage: true, imageBlurred: false)
            == "Link preview, Example, Harbor at dusk, Photos from the coast.")
        #expect(LinkCardView.accessibilitySummary(card(alt: "Boats", title: nil, summary: nil), showsImage: true, imageBlurred: false)
            == "Link preview, Example, with image: Boats")
    }

    // MARK: Touch viewer zoom

    @Test func zoomStepsInAndOut() {
        #expect(ViewerZoom.zoomedIn(from: 1) == 1.5)
        #expect(ViewerZoom.zoomedIn(from: 1.7) == 2)
        #expect(ViewerZoom.zoomedIn(from: 4) == ViewerZoom.maxZoom)
        #expect(ViewerZoom.zoomedOut(from: 4) == 3)
        #expect(ViewerZoom.zoomedOut(from: 2.5) == 2)
        #expect(ViewerZoom.zoomedOut(from: 1.5) == 1)
        #expect(ViewerZoom.zoomedOut(from: 1) == 1)
    }

    @Test func actualSizeIsAPointPerPixel() {
        // A 3000 px image fitted to 1000 points: three times.
        #expect(ViewerZoom.actualSize(natural: CGSize(width: 3000, height: 2000), fitted: CGSize(width: 1000, height: 667)) == 3)
        // Already at its own size.
        #expect(ViewerZoom.actualSize(natural: CGSize(width: 400, height: 300), fitted: CGSize(width: 400, height: 300)) == 1)
        // As far as zoom goes.
        #expect(ViewerZoom.actualSize(natural: CGSize(width: 8000, height: 100), fitted: CGSize(width: 400, height: 5)) == ViewerZoom.maxZoom)
        #expect(ViewerZoom.actualSize(natural: .zero, fitted: .zero) == 1)
    }

    @Test func zoomIsSaidInWords() {
        #expect(ViewerZoom.valueDescription(1) == "Fit to screen")
        #expect(ViewerZoom.valueDescription(2.5) == "Zoom 250%")
        #expect(ViewerZoom.valueDescription(1.5) == "Zoom 150%")
    }
}
