// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppKit
import Foundation
import Savage
import SwiftUI
import Testing
import VelaTheme
@testable import VelaUI

/// Draws nothing; keeps the box around everything filled or stroked, on
/// screen (through the transforms and clips it's given).
private struct BoundsPainter: Painter {
    final class Log {
        var box = CGRect.null
        var fills = 0
    }

    let log: Log
    var transform = CGAffineTransform.identity
    var clipBox = CGRect.infinite

    func fill(_ path: Path, with paint: Paint, style: FillStyle) {
        log.fills += 1
        let box = path.boundingRect.applying(transform).intersection(clipBox)
        if !box.isNull { log.box = log.box.union(box) }
    }

    func stroke(_ path: Path, with paint: Paint, style: StrokeStyle) {
        fill(path.strokedPath(style), with: paint, style: FillStyle())
    }

    mutating func clip(to path: Path) { clipBox = clipBox.intersection(path.boundingRect.applying(transform)) }
    mutating func translateBy(x: CGFloat, y: CGFloat) { transform = CGAffineTransform(translationX: x, y: y).concatenating(transform) }
    mutating func scaleBy(x: CGFloat, y: CGFloat) { transform = CGAffineTransform(scaleX: x, y: y).concatenating(transform) }
    mutating func rotate(by angle: Angle) { transform = CGAffineTransform(rotationAngle: angle.radians).concatenating(transform) }
    mutating func concatenate(_ matrix: CGAffineTransform) { transform = matrix.concatenating(transform) }

    func drawLayer(_ style: LayerStyle, _ content: (inout BoundsPainter) throws -> Void) rethrows {
        var inner = self
        try content(&inner)
    }

    func group(_ name: String, _ content: (inout BoundsPainter) throws -> Void) rethrows {
        var inner = self
        try content(&inner)
    }
}

@MainActor
@Suite("Welcome scene Santa")
struct WelcomeSantaTests {
    let night = WelcomeScene(theme: .fallbackDark)
    let day = WelcomeScene(theme: .fallbackLight)

    @Test(arguments: WelcomeSanta.Look.allCases)
    func everyPhaseStaysInItsBox(_ look: WelcomeSanta.Look) {
        let santa = WelcomeSanta(look: look)
        let center = CGPoint(x: 300, y: 120), length: CGFloat = 160
        for heading in [CGPoint(x: 1, y: 0), CGPoint(x: 1, y: -0.3), CGPoint(x: -1, y: 0.1)] {
            // The box it says it fills, turned to its heading.
            let model = WelcomeSanta.Layout(look).box
            let box = model.applying(santa.transform(at: center, length: length, heading: heading))
            for scene in [night, day] {
                for step in 0..<12 {
                    let log = BoundsPainter.Log()
                    var painter = BoundsPainter(log: log)
                    santa.draw(&painter, theme: scene, at: center, length: length, heading: heading, light: CGPoint(x: 444, y: 91), gallopPhase: Double(step) / 12)
                    #expect(log.fills > 100)
                    #expect(box.insetBy(dx: -0.5, dy: -0.5).contains(log.box), "\(look) \(heading) phase \(step)/12: \(log.box) outside \(box)")
                }
            }
        }
        // Flying right, unturned, the box is `bounds(length:)` around the middle.
        let flat = WelcomeSanta.Layout(look).box.applying(santa.transform(at: .zero, length: length))
        let stated = santa.bounds(length: length)
        #expect(abs(flat.minX - stated.minX) < 0.01 && abs(flat.maxY - stated.maxY) < 0.01)
        #expect(abs(stated.width - length) < 0.01)
        // Santa is in the sleigh, at the back of the team.
        let santaOnScreen = santa.santaPoint.applying(santa.transform(at: .zero, length: length))
        #expect(stated.contains(santaOnScreen) && santaOnScreen.x < stated.minX + stated.width * 0.3)
    }

    @Test func phasesLoopAndDiffer() {
        let santa = WelcomeSanta(look: .b)
        func picture(_ phase: Double) -> CGRect {
            let log = BoundsPainter.Log()
            var painter = BoundsPainter(log: log)
            santa.draw(&painter, theme: night, at: CGPoint(x: 300, y: 120), length: 200, light: CGPoint(x: 444, y: 91), gallopPhase: phase)
            return log.box
        }
        // A stride later it's the same; half a stride later the legs are elsewhere.
        let a = picture(0.2), b = picture(1.2), c = picture(0.7)
        #expect(abs(a.minX - b.minX) < 0.001 && abs(a.minY - b.minY) < 0.001 && abs(a.maxY - b.maxY) < 0.001)
        #expect(abs(a.minY - c.minY) > 0.01 || abs(a.maxY - c.maxY) > 0.01 || abs(a.minX - c.minX) > 0.01)
    }

    @Test func lookArgument() {
        #expect(WelcomeSanta.look(from: ["--demo", "--santa-look", "a"]) == .a)
        #expect(WelcomeSanta.look(from: ["--santa-look", "C"]) == .c)
        #expect(WelcomeSanta.look(from: ["--santa-look", "z"]) == nil)
        #expect(WelcomeSanta.look(from: ["--demo"]) == nil)
    }
}

/// Renders the welcome scene with Santa in its sky, for choosing a look
/// (`VELA_SANTA_RENDER=<folder>`).
@MainActor
@Suite("Welcome scene Santa renders", .enabled(if: ProcessInfo.processInfo.environment["VELA_SANTA_RENDER"] != nil))
struct WelcomeSantaRenders {
    /// Where the renders put the team: its middle, its length and heading,
    /// as fractions of the scene.
    struct Placement {
        var center = CGPoint(x: 0.47, y: 0.33)
        var length: CGFloat = 0.28
        var heading = CGPoint(x: 1, y: -0.10)
    }

    struct Picture: View {
        let scene: WelcomeScene
        let santa: WelcomeSanta
        let placement: Placement
        let phase: Double

        var body: some View {
            Canvas { context, size in
                var painter = CanvasPainter(context: context)
                scene.draw(&painter, size: size)
                santa.draw(&painter, theme: scene, at: CGPoint(x: placement.center.x * size.width, y: placement.center.y * size.height),
                           length: placement.length * size.width, heading: placement.heading,
                           light: CGPoint(x: 0.74 * size.width, y: 0.24 * size.height), gallopPhase: phase)
            }
        }
    }

    static func image(_ scene: WelcomeScene, _ santa: WelcomeSanta, width: CGFloat, scale: CGFloat, phase: Double = 0.15, placement: Placement = Placement()) -> CGImage? {
        let size = CGSize(width: width, height: (width / WelcomeScene.aspectRatio).rounded())
        let renderer = ImageRenderer(content: Picture(scene: scene, santa: santa, placement: placement, phase: phase).frame(width: size.width, height: size.height))
        renderer.scale = scale
        return renderer.cgImage
    }

    /// The team's box in a picture's pixels, with a margin.
    static func teamBox(_ santa: WelcomeSanta, width: CGFloat, scale: CGFloat, placement: Placement = Placement(), margin: CGFloat = 0.12) -> CGRect {
        let height = (width / WelcomeScene.aspectRatio).rounded()
        let t = santa.transform(at: CGPoint(x: placement.center.x * width, y: placement.center.y * height), length: placement.length * width, heading: placement.heading)
        let box = WelcomeSanta.Layout(santa.look).box.applying(t)
        let pad = box.width * margin
        return box.insetBy(dx: -pad, dy: -pad).applying(CGAffineTransform(scaleX: scale, y: scale)).integral
    }

    static func write(_ image: CGImage, _ url: URL) throws {
        let data = try #require(NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]))
        try data.write(to: url)
    }

    /// The three looks at the narrowest scene, night and day side by side.
    @Test func comparisonSheet() throws {
        let folder = URL(filePath: try #require(ProcessInfo.processInfo.environment["VELA_SANTA_RENDER"]), directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let cells = try WelcomeSanta.Look.allCases.map { look in
            try [WelcomeScene(theme: .fallbackDark), WelcomeScene(theme: .fallbackLight)].map { try #require(Self.image($0, WelcomeSanta(look: look), width: 320, scale: 2)) }
        }
        let w = cells[0][0].width, h = cells[0][0].height, gap = 16
        let sheet = WelcomeSceneRendering.context(width: 2 * w + 3 * gap, height: cells.count * h + (cells.count + 1) * gap)
        sheet.setFillColor(CGColor(gray: 0.5, alpha: 1))
        sheet.fill(CGRect(x: 0, y: 0, width: sheet.width, height: sheet.height))
        for (row, pair) in cells.enumerated() {
            for (column, image) in pair.enumerated() {
                sheet.draw(image, in: CGRect(x: gap + column * (w + gap), y: sheet.height - (row + 1) * (h + gap), width: w, height: h))
            }
        }
        try Self.write(try #require(sheet.makeImage()), folder.appending(path: "compare-320@2x.png"))
    }

    /// What drawing the team costs, a frame (`VELA_SANTA_RENDER`): the
    /// drawing code alone, and a render less an empty Canvas's.
    @Test func drawTime() throws {
        let size = CGSize(width: 720, height: 456), scene = WelcomeScene(theme: .fallbackDark)
        for look in WelcomeSanta.Look.allCases {
            let santa = WelcomeSanta(look: look)
            var recorded: [Double] = []
            let team = Canvas { context, _ in
                let start = DispatchTime.now().uptimeNanoseconds
                var painter = CanvasPainter(context: context)
                santa.draw(&painter, theme: scene, at: CGPoint(x: 340, y: 150), length: 0.28 * size.width, heading: CGPoint(x: 1, y: -0.1),
                           light: CGPoint(x: 533, y: 109), gallopPhase: Double(recorded.count % 30) / 30)
                recorded.append(Double(DispatchTime.now().uptimeNanoseconds - start) / 1e6)
            }.frame(width: size.width, height: size.height)
            let empty = Canvas { _, _ in }.frame(width: size.width, height: size.height)
            func render(_ view: some View) -> Double {
                var times: [Double] = []
                for _ in 0..<30 {
                    let renderer = ImageRenderer(content: view)
                    renderer.scale = 2
                    let start = DispatchTime.now().uptimeNanoseconds
                    _ = renderer.cgImage
                    times.append(Double(DispatchTime.now().uptimeNanoseconds - start) / 1e6)
                }
                return times.sorted()[times.count / 2]
            }
            let total = render(team) - render(empty)
            let code = recorded.sorted()[recorded.count / 2]
            print("Santa look \(look.rawValue), 200 pt long in a 720-wide scene @2x: drawing code \(String(format: "%.2f", code)) ms, SwiftUI render \(String(format: "%.2f", total)) ms a frame")
        }
    }

    @Test func renderEveryLook() throws {
        let folder = URL(filePath: try #require(ProcessInfo.processInfo.environment["VELA_SANTA_RENDER"]), directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let scenes = [("night", WelcomeScene(theme: .fallbackDark)), ("day", WelcomeScene(theme: .fallbackLight))]
        for look in WelcomeSanta.Look.allCases {
            let santa = WelcomeSanta(look: look)
            for (time, scene) in scenes {
                // The whole scene: at its widest and narrowest.
                try Self.write(try #require(Self.image(scene, santa, width: 720, scale: 2)), folder.appending(path: "\(look.rawValue)-\(time)-720@2x.png"))
                try Self.write(try #require(Self.image(scene, santa, width: 320, scale: 2)), folder.appending(path: "\(look.rawValue)-\(time)-320@2x.png"))
                try Self.write(try #require(Self.image(scene, santa, width: 320, scale: 1)), folder.appending(path: "\(look.rawValue)-\(time)-320@1x.png"))
                // The team close up: the 720-wide scene at 3×, cropped.
                let big = try #require(Self.image(scene, santa, width: 720, scale: 3))
                try Self.write(try #require(big.cropping(to: Self.teamBox(santa, width: 720, scale: 3))), folder.appending(path: "\(look.rawValue)-\(time)-team@3x.png"))
                // Four points of the gallop, side by side.
                let crops = try (0..<4).map { i in
                    let frame = try #require(Self.image(scene, santa, width: 720, scale: 2, phase: Double(i) / 4))
                    return try #require(frame.cropping(to: Self.teamBox(santa, width: 720, scale: 2, margin: 0.04)))
                }
                let strip = WelcomeSceneRendering.context(width: crops.reduce(0) { $0 + $1.width }, height: crops[0].height)
                var x = 0
                for crop in crops {
                    strip.draw(crop, in: CGRect(x: x, y: 0, width: crop.width, height: crop.height))
                    x += crop.width
                }
                try Self.write(try #require(strip.makeImage()), folder.appending(path: "\(look.rawValue)-\(time)-gallop@2x.png"))
                // Closer still, for checking the drawing (`VELA_SANTA_DETAIL=1`).
                if ProcessInfo.processInfo.environment["VELA_SANTA_DETAIL"] == "1" {
                    let huge = try #require(Self.image(scene, santa, width: 720, scale: 8))
                    let box = Self.teamBox(santa, width: 720, scale: 8, margin: 0.02)
                    let halves = [CGRect(x: box.minX, y: box.minY, width: box.width * 0.5, height: box.height),
                                  CGRect(x: box.midX, y: box.minY, width: box.width * 0.5, height: box.height)]
                    for (i, half) in halves.enumerated() {
                        try Self.write(try #require(huge.cropping(to: half.integral)), folder.appending(path: "detail-\(look.rawValue)-\(time)-\(i).png"))
                    }
                }
            }
        }
    }
}
