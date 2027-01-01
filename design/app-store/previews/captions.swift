// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

// Draws the layers the app previews are made of (compose.py runs it), as
// PNGs the size of the preview, in Vela Night's colors:
//
// - the frame: the band's color everywhere but a window of the screen's
//   shape, left clear for the recording, with an edge drawn around it;
// - each caption on its own (clear everywhere else), in Inter 4.1
//   SemiBold at its display optical size, wrapped to fit the band at the
//   top and centered in it, so the captions can fade in and out over the
//   frame. Inter is the font of the text baked into Vela's pictures
//   (Doug C. Hardester, 2026-12-30), from design/fonts/inter, with its
//   license. It stops with an error if the font isn't there.
//
//   swift captions.swift layers.json
//
// layers.json is a list of {"out", "layer": "frame" or "caption",
// "width", "height", "caption", "fontSize", "lineSpacing", "paddingX",
// "band", "background", "text", "edge", "edgeWidth", "screen": {"x", "y",
// "width", "height", "radius", "flushBottom"}}, sizes in pixels and colors
// as #RRGGBB. It prints each caption's lines; a caption that would need
// more than the band holds stops it with an error.

import AppKit
import CoreText
import Foundation

struct Screen: Decodable {
    let x, y, width, height, radius: Double
    let flushBottom: Bool
}

struct Layer: Decodable {
    let out: String
    let layer: String
    let width, height: Int
    let caption: String
    let fontSize, lineSpacing, paddingX, band: Double
    let background, text, edge: String
    let edgeWidth: Double
    let screen: Screen
}

/// Inter SemiBold at `size`, at its display optical size, from
/// design/fonts/inter (this file is design/app-store/previews/).
func inter(ofSize size: Double) -> NSFont {
    let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .appendingPathComponent("../../fonts/inter/InterVariable.woff2").standardizedFileURL
    let descriptors = CTFontManagerCreateFontDescriptorsFromURL(url as CFURL) as? [CTFontDescriptor] ?? []
    guard let base = descriptors.first else {
        FileHandle.standardError.write(Data("Inter isn't at \(url.path)\n".utf8))
        exit(1)
    }
    // The variation axes' identifiers: 'wght' and 'opsz'.
    let wght = 0x7767_6874, opsz = 0x6F70_737A
    let semibold = CTFontDescriptorCreateCopyWithAttributes(base, [
        kCTFontVariationAttribute: [wght: 600, opsz: 32],
    ] as CFDictionary)
    return CTFontCreateWithFontDescriptor(semibold, size, nil) as NSFont
}

func color(_ hex: String) -> NSColor {
    let value = UInt32(hex.dropFirst(), radix: 16) ?? 0
    return NSColor(
        srgbRed: CGFloat((value >> 16) & 0xFF) / 255, green: CGFloat((value >> 8) & 0xFF) / 255,
        blue: CGFloat(value & 0xFF) / 255, alpha: 1
    )
}

/// The screen's outline, in a flipped context (y down): rounded at the
/// top, and at the bottom too unless it runs off the frame's bottom edge.
func outline(_ screen: Screen, inset: Double = 0) -> CGPath {
    let rect = CGRect(x: screen.x, y: screen.y, width: screen.width, height: screen.height).insetBy(dx: inset, dy: inset)
    let r = max(0, screen.radius - inset)
    let path = CGMutablePath()
    if screen.flushBottom {
        let bottom = rect.maxY + abs(inset) + 4   // past the frame's edge
        path.move(to: CGPoint(x: rect.minX, y: bottom))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + r))
        path.addArc(tangent1End: CGPoint(x: rect.minX, y: rect.minY), tangent2End: CGPoint(x: rect.minX + r, y: rect.minY), radius: r)
        path.addLine(to: CGPoint(x: rect.maxX - r, y: rect.minY))
        path.addArc(tangent1End: CGPoint(x: rect.maxX, y: rect.minY), tangent2End: CGPoint(x: rect.maxX, y: rect.minY + r), radius: r)
        path.addLine(to: CGPoint(x: rect.maxX, y: bottom))
        path.closeSubpath()
    } else {
        path.addRoundedRect(in: rect, cornerWidth: r, cornerHeight: r)
    }
    return path
}

let arguments = CommandLine.arguments
guard arguments.count == 2, let data = FileManager.default.contents(atPath: arguments[1]) else {
    FileHandle.standardError.write(Data("usage: swift captions.swift layers.json\n".utf8))
    exit(2)
}
let layers = try JSONDecoder().decode([Layer].self, from: data)
var failed = false

for layer in layers {
    guard let bitmap = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: layer.width, pixelsHigh: layer.height, bitsPerSample: 8,
        samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
    ), let context = NSGraphicsContext(bitmapImageRep: bitmap) else { exit(1) }
    bitmap.size = NSSize(width: layer.width, height: layer.height)   // 1 point = 1 pixel
    NSGraphicsContext.saveGraphicsState()
    let cg = context.cgContext
    // y down, like the video; AppKit's text draws the right way up in a
    // context it's told is flipped.
    cg.translateBy(x: 0, y: CGFloat(layer.height))
    cg.scaleBy(x: 1, y: -1)
    NSGraphicsContext.current = NSGraphicsContext(cgContext: cg, flipped: true)

    if layer.layer == "frame" {
        // The band's color everywhere but the screen's window.
        cg.setFillColor(color(layer.background).cgColor)
        cg.fill(CGRect(x: 0, y: 0, width: layer.width, height: layer.height))
        cg.setBlendMode(.clear)
        cg.addPath(outline(layer.screen))
        cg.fillPath()
        cg.setBlendMode(.normal)
        // The edge, just outside the window.
        if layer.edgeWidth > 0 {
            cg.setStrokeColor(color(layer.edge).cgColor)
            cg.setLineWidth(layer.edgeWidth)
            cg.addPath(outline(layer.screen, inset: -layer.edgeWidth / 2))
            cg.strokePath()
        }
    } else {
        // The caption, wrapped, left-aligned with the screen and centered
        // in the band.
        let font = inter(ofSize: layer.fontSize)
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineBreakMode = .byWordWrapping
        paragraph.alignment = .left
        paragraph.lineSpacing = layer.lineSpacing
        let text = NSAttributedString(string: layer.caption, attributes: [
            .font: font, .foregroundColor: color(layer.text), .paragraphStyle: paragraph, .kern: -0.2,
        ])
        let width = Double(layer.width) - 2 * layer.paddingX
        let bounds = text.boundingRect(with: NSSize(width: width, height: 10_000), options: [.usesLineFragmentOrigin, .usesFontLeading])
        let lineHeight = font.ascender - font.descender + font.leading
        let lines = Int(((bounds.height + layer.lineSpacing) / (lineHeight + layer.lineSpacing)).rounded())
        print("\(layer.caption): \(lines) line\(lines == 1 ? "" : "s")")
        if bounds.height > layer.band - 24 {
            FileHandle.standardError.write(Data("\"\(layer.caption)\" needs \(Int(bounds.height)) px, more than the band's \(Int(layer.band))\n".utf8))
            failed = true
        }
        let top = (layer.band - bounds.height) / 2
        text.draw(with: NSRect(x: layer.paddingX, y: top, width: width, height: bounds.height + 4), options: [.usesLineFragmentOrigin, .usesFontLeading])
    }
    NSGraphicsContext.restoreGraphicsState()

    guard let png = bitmap.representation(using: .png, properties: [:]) else { exit(1) }
    try png.write(to: URL(fileURLWithPath: layer.out))
}
exit(failed ? 1 : 0)
