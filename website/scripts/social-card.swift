// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

// Draws velairc.app's 1200×630 social card (Open Graph / Twitter): the app
// icon, name and line on the site's dark page, beside a demo-mode
// screenshot. The text is Inter, the hero's font, from the site's own copy
// (public/fonts/inter, with its SIL Open Font License): "Vela" at the
// display optical size, the line and the address at 24.
//
//   swift website/scripts/social-card.swift <icon.png> <screenshot.png> <out.png>
//
// website/scripts/screenshots.sh runs this and converts the result to JPEG.

import AppKit
import CoreText

let arguments = CommandLine.arguments
guard arguments.count == 4,
      let icon = NSImage(contentsOfFile: arguments[1]),
      let screenshot = NSImage(contentsOfFile: arguments[2])
else {
    FileHandle.standardError.write(Data("usage: social-card.swift <icon.png> <screenshot.png> <out.png>\n".utf8))
    exit(1)
}

// Inter, as a variable font: its optical size and weight are set per kind
// of text, as on the home page's hero (vela.css, Home Hero).
let interURL = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent()
    .appendingPathComponent("../public/fonts/inter/InterVariable-latin.woff2")
    .standardizedFileURL
guard let interDescriptors = CTFontManagerCreateFontDescriptorsFromURL(interURL as CFURL) as? [CTFontDescriptor],
      let interDescriptor = interDescriptors.first
else {
    FileHandle.standardError.write(Data("couldn't read Inter at \(interURL.path)\n".utf8))
    exit(1)
}

/// Inter at `size`, at an optical size and weight.
func inter(_ size: CGFloat, opticalSize: CGFloat, weight: CGFloat) -> NSFont {
    let opsz = 0x6F70_737A // 'opsz'
    let wght = 0x7767_6874 // 'wght'
    let descriptor = CTFontDescriptorCreateCopyWithAttributes(interDescriptor, [
        kCTFontVariationAttribute: [opsz: opticalSize, wght: weight],
    ] as CFDictionary)
    return CTFontCreateWithFontDescriptor(descriptor, size, nil) as NSFont
}

/// `#RRGGBB` with an optional alpha.
func color(_ hex: String, _ alpha: CGFloat = 1) -> NSColor {
    let value = Int(hex.dropFirst(), radix: 16) ?? 0
    return NSColor(
        srgbRed: CGFloat((value >> 16) & 0xFF) / 255,
        green: CGFloat((value >> 8) & 0xFF) / 255,
        blue: CGFloat(value & 0xFF) / 255,
        alpha: alpha
    )
}

let width: CGFloat = 1200
let height: CGFloat = 630
guard let rep = NSBitmapImageRep(
    bitmapDataPlanes: nil, pixelsWide: Int(width), pixelsHigh: Int(height),
    bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
    colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
) else { exit(1) }

NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
NSGraphicsContext.current?.imageInterpolation = .high

// The site's dark page (vela.css: the night scene's ground), with a cyan
// glow (Vela Night's accent) behind the text and a periwinkle one (its
// highlight color) behind the window.
color("#10121A").setFill()
NSRect(x: 0, y: 0, width: width, height: height).fill()
NSGradient(colors: [color("#1AC3FF", 0.22), color("#1AC3FF", 0)])?
    .draw(fromCenter: NSPoint(x: 150, y: 560), radius: 0, toCenter: NSPoint(x: 150, y: 560), radius: 560, options: [])
NSGradient(colors: [color("#A9B4FF", 0.20), color("#A9B4FF", 0)])?
    .draw(fromCenter: NSPoint(x: 1000, y: 120), radius: 0, toCenter: NSPoint(x: 1000, y: 120), radius: 620, options: [])

// The window, bleeding off the right edge, with a soft shadow.
let shotWidth: CGFloat = 800
let shotHeight = shotWidth * screenshot.size.height / screenshot.size.width
let shotRect = NSRect(x: 560, y: (height - shotHeight) / 2 - 6, width: shotWidth, height: shotHeight)
let windowShape = NSBezierPath(roundedRect: shotRect, xRadius: 16, yRadius: 16)

NSGraphicsContext.saveGraphicsState()
let shadow = NSShadow()
shadow.shadowColor = NSColor.black.withAlphaComponent(0.55)
shadow.shadowBlurRadius = 48
shadow.shadowOffset = NSSize(width: 0, height: -14)
shadow.set()
color("#1B1E2B").setFill()
windowShape.fill()
NSGraphicsContext.restoreGraphicsState()

NSGraphicsContext.saveGraphicsState()
windowShape.addClip()
screenshot.draw(in: shotRect, from: .zero, operation: .sourceOver, fraction: 1)
NSGraphicsContext.restoreGraphicsState()
color("#FFFFFF", 0.10).setStroke()
windowShape.lineWidth = 1
windowShape.stroke()

// Icon, name, line and address.
icon.draw(in: NSRect(x: 58, y: 392, width: 148, height: 148))

NSAttributedString(string: "Vela", attributes: [
    .font: inter(92, opticalSize: 32, weight: 700),
    .foregroundColor: color("#EEFFFF"),
    .kern: 92 * -0.012,
]).draw(at: NSPoint(x: 70, y: 268))

// The site's line (the hero's and the page titles'), from just under the
// name down: each sentence over two lines, broken where it reads best.
let paragraph = NSMutableParagraphStyle()
paragraph.lineSpacing = 1
paragraph.paragraphSpacing = 8
NSAttributedString(string: "A modern IRC client for Mac,\u{2028}iPhone and iPad.\nMake it look and work\u{2028}the way you want.", attributes: [
    .font: inter(27, opticalSize: 24, weight: 450),
    .foregroundColor: color("#BEC4D6"),
    .paragraphStyle: paragraph,
]).draw(with: NSRect(x: 72, y: 110, width: 460, height: 150), options: [.usesLineFragmentOrigin])

NSAttributedString(string: "velairc.app", attributes: [
    .font: inter(24, opticalSize: 24, weight: 600),
    .foregroundColor: color("#A9B4FF"),
]).draw(at: NSPoint(x: 72, y: 66))

NSGraphicsContext.restoreGraphicsState()

guard let png = rep.representation(using: .png, properties: [:]) else { exit(1) }
do {
    try png.write(to: URL(fileURLWithPath: arguments[3]))
} catch {
    FileHandle.standardError.write(Data("couldn't write \(arguments[3]): \(error.localizedDescription)\n".utf8))
    exit(1)
}
