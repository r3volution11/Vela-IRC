// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
//
// Renders KLIPY's logos (Packages/VelaKit/Sources/VelaUI/Resources/KLIPY/
// *.svg, KLIPY's own files) to PNGs beside them, for iPhone and iPad, which
// can't read SVG files at run time. The Mac draws the SVGs themselves.
//
//   swift scripts/render-klipy-logos.swift
//
// Each PNG is 192 pixels tall, transparent around the logo as the SVG is:
// enough for the logos' largest size on screen (about 16 points) at 3x,
// with room to spare. Rerun it when KLIPY's files change.

import AppKit

let folder = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent().deletingLastPathComponent()
    .appending(path: "Packages/VelaKit/Sources/VelaUI/Resources/KLIPY")
let pixelHeight = 192

let svgs = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
    .filter { $0.pathExtension == "svg" }
for svg in svgs {
    guard let image = NSImage(contentsOf: svg), image.size.height > 0 else {
        print("Couldn't read \(svg.lastPathComponent)")
        exit(1)
    }
    let pixelWidth = Int((CGFloat(pixelHeight) * image.size.width / image.size.height).rounded())
    guard let bitmap = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: pixelWidth, pixelsHigh: pixelHeight, bitsPerSample: 8,
        samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
    ) else { exit(1) }
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    image.draw(in: NSRect(x: 0, y: 0, width: pixelWidth, height: pixelHeight))
    NSGraphicsContext.restoreGraphicsState()
    let png = svg.deletingPathExtension().appendingPathExtension("png")
    try bitmap.representation(using: .png, properties: [:])?.write(to: png)
    print("\(png.lastPathComponent): \(pixelWidth) × \(pixelHeight)")
}
