// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

// PNG chores for the App Store screenshots (render.sh and render.mjs):
//
//   swift png.swift flatten <in> <out> <W>x<H> [<in> <out> <W>x<H>…]
//       Saves each image as an sRGB PNG with no alpha channel, as App Store
//       Connect wants, after checking it's exactly W × H pixels.
//   swift png.swift size <png>
//       Prints "<width> <height>".
//   swift png.swift crop <in> <out> <x> <y> <width> <height>
//       Saves that part of the image, pixel for pixel.
//   swift png.swift pixel <png> <x> <y>
//       Prints that pixel's "<red> <green> <blue>", 0–255.
//   swift png.swift upright <in> <out>
//       Saves the image turned the way its EXIF orientation says.
//   swift png.swift square-corner <png>
//       Squares off the top left corner an iPhone Simulator's screenshot
//       rounds in black (its top left 8 × 8 pixels, from the pixels
//       beside them).
//
// Exits 1 if an image can't be read, is the wrong size or can't be saved.

import AppKit
import ImageIO
import UniformTypeIdentifiers

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data("png.swift: \(message)\n".utf8))
    exit(1)
}

func load(_ path: String) -> CGImage {
    guard let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil),
          let image = CGImageSourceCreateImageAtIndex(source, 0, nil)
    else { fail("can't read \(path)") }
    return image
}

func save(_ image: CGImage, to path: String) {
    let url = URL(fileURLWithPath: path)
    try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    guard let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
        fail("can't write \(path)")
    }
    CGImageDestinationAddImage(destination, image, nil)
    guard CGImageDestinationFinalize(destination) else { fail("can't write \(path)") }
}

/// `image` drawn into an sRGB bitmap with no alpha channel.
func opaque(_ image: CGImage) -> CGImage {
    guard let space = CGColorSpace(name: CGColorSpace.sRGB),
          let context = CGContext(
            data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: 0,
            space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
          )
    else { fail("can't make a bitmap") }
    context.interpolationQuality = .none
    context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
    guard let result = context.makeImage() else { fail("can't make a bitmap") }
    return result
}

let arguments = Array(CommandLine.arguments.dropFirst())
switch arguments.first {
case "flatten":
    let jobs = Array(arguments.dropFirst())
    guard !jobs.isEmpty, jobs.count % 3 == 0 else { fail("flatten takes <in> <out> <W>x<H> triples") }
    for start in stride(from: 0, to: jobs.count, by: 3) {
        let (input, output, size) = (jobs[start], jobs[start + 1], jobs[start + 2])
        let parts = size.split(separator: "x").compactMap { Int($0) }
        guard parts.count == 2 else { fail("\(size) isn't a size") }
        let image = load(input)
        guard image.width == parts[0], image.height == parts[1] else {
            fail("\(input) is \(image.width) × \(image.height), not \(parts[0]) × \(parts[1])")
        }
        save(opaque(image), to: output)
    }
case "size":
    guard arguments.count == 2 else { fail("size takes one image") }
    let image = load(arguments[1])
    print(image.width, image.height)
case "pixel":
    guard arguments.count == 4, let x = Int(arguments[2]), let y = Int(arguments[3]) else { fail("pixel takes <png> <x> <y>") }
    let image = opaque(load(arguments[1]))
    guard x >= 0, y >= 0, x < image.width, y < image.height,
          let data = image.dataProvider?.data, let bytes = CFDataGetBytePtr(data)
    else { fail("\(arguments[1]) has no pixel at \(x), \(y)") }
    let offset = y * image.bytesPerRow + x * (image.bitsPerPixel / 8)
    print(bytes[offset], bytes[offset + 1], bytes[offset + 2])
case "upright":
    // A UI test's screenshot of a landscape iPad is stored portrait, with
    // an EXIF orientation saying how to turn it: turned, pixel for pixel.
    guard arguments.count == 3,
          let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: arguments[1]) as CFURL, nil),
          let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
          let width = properties[kCGImagePropertyPixelWidth] as? Int,
          let height = properties[kCGImagePropertyPixelHeight] as? Int,
          let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: max(width, height),
          ] as CFDictionary)
    else { fail("upright takes <in> <out>, a readable image") }
    save(opaque(image), to: arguments[2])
case "square-corner":
    // The iPhone Simulator's screenshots round off their top left corner
    // by a few pixels, in black, and only that corner: squared, as the
    // others are, from the pixels beside it in the same row.
    guard arguments.count == 2 else { fail("square-corner takes <png>") }
    let image = opaque(load(arguments[1]))
    guard let space = CGColorSpace(name: CGColorSpace.sRGB),
          let context = CGContext(
            data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: image.width * 4,
            space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
          ), let bytes = context.data?.assumingMemoryBound(to: UInt8.self)
    else { fail("can't make a bitmap") }
    context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
    let size = 8
    for y in 0..<min(size, image.height) {
        let row = y * image.width * 4
        for x in 0..<min(size, image.width) {
            for channel in 0..<4 { bytes[row + x * 4 + channel] = bytes[row + size * 4 + channel] }
        }
    }
    guard let squared = context.makeImage() else { fail("can't make a bitmap") }
    save(squared, to: arguments[1])
case "crop":
    guard arguments.count == 7, let x = Int(arguments[3]), let y = Int(arguments[4]),
          let width = Int(arguments[5]), let height = Int(arguments[6])
    else { fail("crop takes <in> <out> <x> <y> <width> <height>") }
    let image = load(arguments[1])
    guard x >= 0, y >= 0, width > 0, height > 0, x + width <= image.width, y + height <= image.height,
          let part = image.cropping(to: CGRect(x: x, y: y, width: width, height: height))
    else { fail("\(arguments[1]) (\(image.width) × \(image.height)) has no \(width) × \(height) at \(x), \(y)") }
    save(part, to: arguments[2])
default:
    fail("usage: swift png.swift flatten|size|crop …")
}
