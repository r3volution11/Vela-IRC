// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

#if os(macOS)
import AppKit
#else
import UIKit
#endif
import SwiftUI
import VelaCore

/// Vela's own symbols, for what SF Symbols has no good picture of, and SF
/// Symbols by their names. Vela's are drawn as templates, so they take the
/// color of what they're in, as SF Symbols do.
@MainActor
enum VelaSymbol {
    /// The image named `name`: one of Vela's own (`UserMenu.recapSymbol`)
    /// or an SF Symbol. In a menu.
    static func image(_ name: String) -> Image {
        guard name == UserMenu.recapSymbol else { return Image(systemName: name) }
        #if os(macOS)
        return Image(nsImage: recap(size: 16)).renderingMode(.template)
        #else
        // As large as an SF Symbol in a menu, at the text size in use.
        return Image(uiImage: recap(size: UIFontMetrics(forTextStyle: .body).scaledValue(for: 21)))
        #endif
    }

    #if os(macOS)
    /// For an `NSMenu`.
    static func nsImage(_ name: String) -> NSImage? {
        name == UserMenu.recapSymbol ? recap(size: 16) : NSImage(systemSymbolName: name, accessibilityDescription: nil)
    }

    private static func recap(size: CGFloat) -> NSImage {
        let image = NSImage(size: CGSize(width: size, height: size), flipped: true) { rect in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            draw(in: context, rect: rect)
            return true
        }
        image.isTemplate = true
        return image
    }
    #else
    private static func recap(size: CGFloat) -> UIImage {
        let bounds = CGRect(x: 0, y: 0, width: size, height: size)
        return UIGraphicsImageRenderer(bounds: bounds).image { draw(in: $0.cgContext, rect: bounds) }
            .withRenderingMode(.alwaysTemplate)
    }
    #endif

    private static func draw(in context: CGContext, rect: CGRect) {
        context.addPath(RecapSymbol().path(in: rect).cgPath)
        context.setFillColor(CGColor(gray: 0, alpha: 1))
        context.fillPath()
    }
}

/// Recap's symbol beside words of `size` points, growing with them.
struct RecapGlyph: View {
    @ScaledMetric private var side: CGFloat

    init(size: CGFloat) {
        _side = ScaledMetric(wrappedValue: size * 1.25)
    }

    var body: some View {
        RecapSymbol(lineWidth: 2)
            .frame(width: side, height: side)
    }
}

/// Recap's symbol: an arrow going back around a conversation, for what was
/// said while you were away. In a 20-point square.
struct RecapSymbol: Shape {
    var lineWidth: CGFloat = 1.5

    nonisolated func path(in rect: CGRect) -> Path {
        let round = StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round)
        var strokes = Path()
        // Most of a circle, open at the top left where the arrow is.
        strokes.addArc(
            center: CGPoint(x: 10, y: 10), radius: 7.75,
            startAngle: .degrees(205), endAngle: .degrees(170), clockwise: false
        )
        // The arrow's head, at the arc's start, pointing back.
        strokes.move(to: CGPoint(x: 2.6, y: 3.1))
        strokes.addLine(to: CGPoint(x: 2.95, y: 6.75))
        strokes.addLine(to: CGPoint(x: 6.6, y: 6.4))
        // Two lines of what was said.
        strokes.move(to: CGPoint(x: 6.9, y: 8.6))
        strokes.addLine(to: CGPoint(x: 13.1, y: 8.6))
        strokes.move(to: CGPoint(x: 6.9, y: 11.9))
        strokes.addLine(to: CGPoint(x: 10.9, y: 11.9))
        let side = min(rect.width, rect.height)
        return strokes.strokedPath(round)
            .applying(CGAffineTransform(translationX: rect.midX - side / 2, y: rect.midY - side / 2).scaledBy(x: side / 20, y: side / 20))
    }
}
