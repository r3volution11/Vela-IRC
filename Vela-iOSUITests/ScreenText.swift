// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import UIKit
import Vision
import XCTest

/// Text read off the screen with Vision, for the tests that check words
/// are drawn whole: an element's label is its whole title whatever is
/// drawn, so only the pixels show "High Contr…", or "Sys" over "tem".
///
/// Each crop is read with the accurate pass and, where that finds no text
/// at all, read again with the fast one. In the iOS 27.2 Simulator the
/// accurate pass finds nothing in some crops it should read, such as
/// Choose a Layout's Columns row, its name beside a picture of columns of
/// dashes, though it reads the name cropped alone, and the fast pass reads
/// "Columns" (#202). A line cut short loses its words either way, so the
/// checks are no looser.
enum ScreenText {
    /// The lines of text on the screen in `frame`, in the order Vision
    /// gives them.
    static func lines(in frame: CGRect) throws -> [String] {
        let read = try XCTUnwrap(observations(in: frame, of: XCUIScreen.main.screenshot().image), "the screen in \(frame)")
        return read.results.compactMap { $0.topCandidates(1).first?.string }
    }

    /// The lines of text in `frame` of `image`, top to bottom, each with
    /// where it is on the screen; none where `frame` is too small to read.
    static func located(in frame: CGRect, of image: UIImage) throws -> [(text: String, frame: CGRect)] {
        guard let read = try observations(in: frame, of: image) else { return [] }
        let cropped = read.cropped
        return read.results
            .sorted { $0.boundingBox.minY > $1.boundingBox.minY }
            .compactMap { result in
                guard let text = result.topCandidates(1).first?.string else { return nil }
                let box = result.boundingBox
                return (text, CGRect(
                    x: cropped.minX + box.minX * cropped.width, y: cropped.minY + (1 - box.maxY) * cropped.height,
                    width: box.width * cropped.width, height: box.height * cropped.height
                ))
            }
    }

    /// What Vision finds in `frame` (in points) of `image`, and the part of
    /// the screen it read: nil where there's nothing to crop.
    private static func observations(in frame: CGRect, of image: UIImage) throws -> (results: [VNRecognizedTextObservation], cropped: CGRect)? {
        let scale = image.scale
        let pixels = CGRect(x: frame.minX * scale, y: frame.minY * scale, width: frame.width * scale, height: frame.height * scale).integral
        guard let crop = image.cgImage?.cropping(to: pixels), crop.width > 2, crop.height > 2 else { return nil }
        var results = try recognize(crop, level: .accurate)
        if results.isEmpty {
            results = try recognize(crop, level: .fast)
            print("ScreenText: nothing read accurately in \(frame); the fast pass read \(results.count) line(s)")
        }
        let cropped = CGRect(x: pixels.minX / scale, y: pixels.minY / scale, width: CGFloat(crop.width) / scale, height: CGFloat(crop.height) / scale)
        return (results, cropped)
    }

    private static func recognize(_ image: CGImage, level: VNRequestTextRecognitionLevel) throws -> [VNRecognizedTextObservation] {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = level
        request.usesLanguageCorrection = false
        try VNImageRequestHandler(cgImage: image).perform([request])
        return request.results ?? []
    }
}
