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

/// A built-in theme, by its id.
func builtInTheme(_ id: String) throws -> ResolvedTheme {
    let definition = try ThemeLoader.load(contentsOf: ThemeLoader.builtInThemesDirectory.appendingPathComponent("\(id).json"))
    return try ThemeResolver.resolve(definition, id: id, includeLoader: { try ThemeLoader.builtInDefinition(named: $0) }, overrides: [String: String]())
}

@MainActor
@Suite("Welcome scene Santa")
struct WelcomeSantaTests {
    let night = WelcomeScene(theme: .fallbackDark)
    let day = WelcomeScene(theme: .fallbackLight)
    let santa = WelcomeSanta()

    @Test func everyPhaseStaysInItsBox() {
        let center = CGPoint(x: 300, y: 120), length: CGFloat = 160
        for heading in [CGPoint(x: 1, y: 0), CGPoint(x: 1, y: -0.3), CGPoint(x: -1, y: 0.1)] {
            // The box it says it fills, turned to its heading.
            let box = WelcomeSanta.Layout.box.applying(santa.transform(at: center, length: length, heading: heading))
            for scene in [night, day] {
                for step in 0..<12 {
                    let log = BoundsPainter.Log()
                    var painter = BoundsPainter(log: log)
                    santa.draw(&painter, theme: scene, at: center, length: length, heading: heading, light: CGPoint(x: 444, y: 91), gallopPhase: Double(step) / 12)
                    #expect(log.fills > 60)
                    #expect(box.insetBy(dx: -0.5, dy: -0.5).contains(log.box), "\(heading) phase \(step)/12: \(log.box) outside \(box)")
                }
            }
        }
        // Flying right, unturned, the box is `bounds(length:)` around the middle.
        let flat = WelcomeSanta.Layout.box.applying(santa.transform(at: .zero, length: length))
        let stated = santa.bounds(length: length)
        #expect(abs(flat.minX - stated.minX) < 0.01 && abs(flat.maxY - stated.maxY) < 0.01)
        #expect(abs(stated.width - length) < 0.01)
        // Santa is in the sleigh, at the back of the team.
        let santaOnScreen = santa.santaPoint.applying(santa.transform(at: .zero, length: length))
        #expect(stated.contains(santaOnScreen) && santaOnScreen.x < stated.minX + stated.width * 0.3)
    }

    @Test func phasesLoopAndDiffer() {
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

    /// The parts drawn in one fill wind the same way, so where they
    /// overlap is filled, not a hole.
    @Test func partsInOneFillMakeAUnion() {
        let strap = WelcomeSanta.ribbon([CGPoint(x: 0, y: 0), CGPoint(x: 4, y: 0)], 0.5, 0.5)
        let square = [CGPoint(x: 1, y: -1), CGPoint(x: 3, y: -1), CGPoint(x: 3, y: 1), CGPoint(x: 1, y: 1)]
        for points in [square, square.reversed()] {
            var union = strap
            union.addPath(SceneShapes.closed(WelcomeSanta.wound(points), smooth: false))
            #expect(union.contains(CGPoint(x: 2, y: 0)))
            var capsule = SceneShapes.capsule(CGPoint(x: 0, y: 0), CGPoint(x: 4, y: 0), 0.5, 0.5)
            capsule.addPath(SceneShapes.closed(WelcomeSanta.wound(points), smooth: false))
            #expect(capsule.contains(CGPoint(x: 2, y: 0)))
        }
    }

    /// No olive, khaki-green or muddy green on the team, by moonlight or
    /// sunlight, in Vela's own themes and the fallbacks (whose day accent is
    /// a teal): its shadows stay in the sky's blue-violet.
    @Test(arguments: ["vela-night", "vela-day", "fallback-dark", "fallback-light"])
    func noGreenInItsShadows(_ id: String) throws {
        let theme: ResolvedTheme = switch id {
        case "fallback-dark": .fallbackDark
        case "fallback-light": .fallbackLight
        default: try builtInTheme(id)
        }
        var scene = WelcomeScene(theme: theme)
        scene.snowCover = true
        let size = CGSize(width: 720, height: 456), length = SantaFlight.length * size.width
        var opaque = 0, green = 0, khaki = 0
        // Toward the moon (or the sun), across it and past it.
        for (center, heading) in [(CGPoint(x: 640, y: 160), CGPoint(x: -1, y: -0.3)), (CGPoint(x: 530, y: 110), CGPoint(x: -1, y: -0.1)),
                                  (CGPoint(x: 330, y: 70), CGPoint(x: -1, y: 0))] {
            let team = Canvas { context, _ in
                var painter = CanvasPainter(context: context)
                santa.draw(&painter, theme: scene, at: center, length: length, heading: heading, light: WelcomeArt.lightCenter(in: size), gallopPhase: 0.3)
            }.frame(width: size.width, height: size.height)
            let image = try #require(SantaFilm.picture(of: ImageRenderer(content: team), width: 720, height: 456, scale: 1))
            let bitmap = WelcomeSceneRendering.bitmap(image)
            for y in 0..<bitmap.height {
                for x in 0..<bitmap.width {
                    let p = bitmap.pixel(x, y)
                    guard p.a > 0.9 else { continue }
                    opaque += 1
                    let r = p.r / p.a, g = p.g / p.a, b = p.b / p.a
                    let high = max(r, g, b), low = min(r, g, b)
                    guard high > 0.06, (high - low) / high > 0.14 else { continue }
                    // Hue, in degrees.
                    var hue: Double = high == r ? 60 * ((g - b) / (high - low)) : high == g ? 60 * (2 + (b - r) / (high - low)) : 60 * (4 + (r - g) / (high - low))
                    if hue < 0 { hue += 360 }
                    if hue > 62, hue < 170 { green += 1 }
                    // Dull yellows: khaki and olive (gold is brighter and
                    // more saturated, tan and brown redder).
                    if hue > 36, hue <= 62, (high - low) / high < 0.45, high < 0.85 { khaki += 1 }
                }
            }
        }
        #expect(opaque > 3000)
        print("SANTA-HUES \(id): \(opaque) pixels, \(green) green, \(khaki) khaki")
        #expect(Double(green) / Double(opaque) < 0.002, "\(id): \(green) of \(opaque) pixels yellow-green to green")
        #expect(Double(khaki) / Double(opaque) < 0.02, "\(id): \(khaki) of \(opaque) pixels khaki or olive")
    }
}

/// Stills of the welcome scene with Santa crossing it, drawn as the film
/// draws him (`VELA_SANTA_RENDER=<folder>`): at the sizes the scene is shown,
/// by moonlight and by sunlight, with close-ups three times over.
@MainActor
@Suite("Welcome scene Santa renders", .enabled(if: ProcessInfo.processInfo.environment["VELA_SANTA_RENDER"] != nil))
struct WelcomeSantaRenders {
    /// The scene, December's snow on it, and the team: one of the film's
    /// pictures turned and placed as Core Animation shows it, or (`picture`
    /// nil) the still Reduce Motion shows.
    struct Still: View {
        let scene: WelcomeScene
        let size: CGSize
        var picture: CGImage?
        var pose: SantaFlight.Pose?
        var frame = CGSize.zero
        var scale: CGFloat = 1

        var body: some View {
            Canvas { context, size in
                var painter = CanvasPainter(context: context)
                scene.draw(&painter, size: size)
                if let picture, let pose {
                    var team = context
                    team.translateBy(x: pose.center.x, y: pose.center.y)
                    team.rotate(by: .radians(SantaFilm.turn(pose)))
                    team.draw(Image(decorative: picture, scale: scale), in: CGRect(x: -frame.width / 2, y: -frame.height / 2, width: frame.width, height: frame.height))
                } else {
                    SantaArt.draw(&context, size: size, scene: scene, flight: SantaFlight(exit: .starfield), time: nil)
                }
            }
            .frame(width: size.width, height: size.height)
        }
    }

    static func write(_ image: CGImage, _ url: URL) throws {
        let data = try #require(NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]))
        try data.write(to: url)
    }

    /// `rect` (model units) of the team at `pose`, in a still's pixels.
    static func pixels(_ rect: CGRect, pose: SantaFlight.Pose, length: CGFloat, scale: CGFloat, in image: CGImage) -> CGRect {
        let t = WelcomeSanta().transform(at: pose.center, length: length, heading: CGPoint(x: cos(pose.heading), y: sin(pose.heading)))
        return rect.applying(t).applying(CGAffineTransform(scaleX: scale, y: scale)).insetBy(dx: -3, dy: -3).integral
            .intersection(CGRect(x: 0, y: 0, width: image.width, height: image.height))
    }

    /// A part of a picture, its pixels three times over.
    static func enlarged(_ image: CGImage, _ rect: CGRect) throws -> CGImage {
        let crop = try #require(image.cropping(to: rect))
        let big = WelcomeSceneRendering.context(width: crop.width * 3, height: crop.height * 3)
        big.interpolationQuality = .none
        big.draw(crop, in: CGRect(x: 0, y: 0, width: big.width, height: big.height))
        return try #require(big.makeImage())
    }

    @Test func stills() async throws {
        let folder = URL(filePath: try #require(ProcessInfo.processInfo.environment["VELA_SANTA_RENDER"]), directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let devices: [(name: String, width: CGFloat, scale: CGFloat)] = [("mac-720", 720, 2), ("mac-welcome-440", 440, 2), ("iphone-402", 402, 3)]
        // Coming toward the moon (or the sun), in front of it, and past it.
        let moments = [("1-toward", 26), ("2-across", 44), ("3-past", 63)]
        let flight = SantaFlight(exit: .starfield)
        for (time, id) in [("night", "vela-night"), ("day", "vela-day")] {
            var scene = WelcomeScene(theme: try builtInTheme(id))
            scene.snowCover = true
            for device in devices {
                let size = CGSize(width: device.width, height: (device.width / WelcomeScene.aspectRatio).rounded())
                let length = SantaFlight.length * size.width
                let film = try #require(await SantaFilm.make(scene: scene, flight: flight, size: size, scale: device.scale))
                let width = Int(size.width * device.scale), height = Int(size.height * device.scale)
                for (moment, k) in moments {
                    let pose = try #require(flight.pose(at: SantaFilm.time(k), size: size))
                    let still = Still(scene: scene, size: size, picture: film.pictures[k], pose: pose, frame: film.frame, scale: device.scale)
                    let image = try #require(SantaFilm.picture(of: ImageRenderer(content: still), width: width, height: height, scale: device.scale))
                    let name = "\(device.name)-\(time)-\(moment)"
                    try Self.write(image, folder.appending(path: "\(name).png"))
                    if moment == "1-toward" || moment == "3-past" {
                        for (part, rect) in [("sleigh", WelcomeSanta.Layout.sleigh), ("leaders", WelcomeSanta.Layout.leaders)] {
                            let crop = Self.pixels(rect, pose: pose, length: length, scale: device.scale, in: image)
                            try Self.write(try Self.enlarged(image, crop), folder.appending(path: "\(name)-\(part)@3x.png"))
                        }
                    }
                }
                // With Reduce Motion: small and still, in front of the moon.
                let image = try #require(SantaFilm.picture(of: ImageRenderer(content: Still(scene: scene, size: size)), width: width, height: height, scale: device.scale))
                try Self.write(image, folder.appending(path: "\(device.name)-\(time)-4-reduce-motion.png"))
                // Closer still, drawn big, for checking the drawing
                // (`VELA_SANTA_DETAIL=1`).
                if device.name == "mac-720", ProcessInfo.processInfo.environment["VELA_SANTA_DETAIL"] == "1" {
                    let big = try #require(await SantaFilm.make(scene: scene, flight: flight, size: size, scale: 8))
                    let pose = try #require(flight.pose(at: SantaFilm.time(26), size: size))
                    let still = Still(scene: scene, size: size, picture: big.pictures[26], pose: pose, frame: big.frame, scale: 8)
                    let image = try #require(SantaFilm.picture(of: ImageRenderer(content: still), width: Int(size.width * 8), height: Int(size.height * 8), scale: 8))
                    for (part, rect) in [("sleigh", WelcomeSanta.Layout.sleigh), ("leaders", WelcomeSanta.Layout.leaders)] {
                        let crop = try #require(image.cropping(to: Self.pixels(rect, pose: pose, length: length, scale: 8, in: image)))
                        try Self.write(crop, folder.appending(path: "detail-\(time)-\(part)@8x.png"))
                    }
                }
                // Eight points of the leaders' gallop, three times over.
                if device.name == "mac-720" {
                    let pose = try #require(flight.pose(at: SantaFilm.time(26), size: size))
                    var crops: [CGImage] = []
                    for step in 0..<8 {
                        let k = 26 + step
                        let frame = Still(scene: scene, size: size, picture: film.pictures[k], pose: pose, frame: film.frame, scale: device.scale)
                        let image = try #require(SantaFilm.picture(of: ImageRenderer(content: frame), width: width, height: height, scale: device.scale))
                        crops.append(try Self.enlarged(image, Self.pixels(WelcomeSanta.Layout.leaders, pose: pose, length: length, scale: device.scale, in: image)))
                    }
                    let strip = WelcomeSceneRendering.context(width: crops.reduce(0) { $0 + $1.width }, height: crops[0].height)
                    var x = 0
                    for crop in crops {
                        strip.draw(crop, in: CGRect(x: x, y: 0, width: crop.width, height: crop.height))
                        x += crop.width
                    }
                    try Self.write(try #require(strip.makeImage()), folder.appending(path: "\(device.name)-\(time)-gallop@3x.png"))
                }
            }
        }
    }

    /// What drawing the team costs, a frame: the drawing code alone, and a
    /// render less an empty Canvas's.
    @Test func drawTime() throws {
        let size = CGSize(width: 720, height: 456), scene = WelcomeScene(theme: .fallbackDark)
        let santa = WelcomeSanta()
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
        print("Santa, 200 pt long in a 720-wide scene @2x: drawing code \(String(format: "%.2f", code)) ms, SwiftUI render \(String(format: "%.2f", total)) ms a frame")
    }
}

/// What the film costs to make, on this Mac (`VELA_SANTA_COST=<label>`):
/// the 88 pictures' drawing time and the memory they and their drawing take,
/// at the Mac's widest scene and the iPhone's; and one frame of the team
/// drawn live, as the exit draws it.
@MainActor
@Suite("Welcome scene Santa cost", .enabled(if: ProcessInfo.processInfo.environment["VELA_SANTA_COST"] != nil))
struct WelcomeSantaCost {
    static var label: String { ProcessInfo.processInfo.environment["VELA_SANTA_COST"] ?? "" }
    static var santa: WelcomeSanta { WelcomeSanta() }

    /// The process's memory footprint, as Activity Monitor counts it.
    static func footprint() -> Double {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count) }
        }
        return result == KERN_SUCCESS ? Double(info.phys_footprint) / 1_048_576 : 0
    }

    /// `SantaPicture`, with the team given.
    struct Picture: View {
        let santa: WelcomeSanta
        let scene: WelcomeScene
        let size: CGSize
        let pose: SantaFlight.Pose
        let length: CGFloat
        let frame: CGSize

        var body: some View {
            Canvas { context, frame in
                var painter = CanvasPainter(context: context)
                let middle = CGPoint(x: frame.width / 2, y: frame.height / 2)
                let a = SantaFilm.turn(pose)
                let light = WelcomeArt.lightCenter(in: size)
                let away = CGPoint(x: light.x - pose.center.x, y: light.y - pose.center.y)
                let level = CGPoint(x: away.x * cos(a) + away.y * sin(a), y: -away.x * sin(a) + away.y * cos(a))
                santa.draw(&painter, theme: scene, at: middle, length: length, heading: CGPoint(x: cos(pose.heading) < 0 ? -1 : 1, y: 0),
                           light: CGPoint(x: middle.x + level.x, y: middle.y + level.y), gallopPhase: pose.gallop)
            }
            .frame(width: frame.width, height: frame.height)
        }
    }

    @Test func film() throws {
        var scene = WelcomeScene(theme: .fallbackDark)
        scene.snowCover = true
        let santa = Self.santa
        for (device, size, scale) in [("Mac 720 pt @2x", CGSize(width: 720, height: 456), 2.0), ("iPhone 402 pt @3x", CGSize(width: 402, height: 255), 3.0)] {
            let flight = SantaFlight(exit: .starfield)
            let length = SantaFlight.length * size.width
            let box = santa.bounds(length: length)
            let frame = CGSize(width: ceil(box.width + 6), height: ceil(box.height + 6))
            let width = Int((frame.width * scale).rounded(.up)), height = Int((frame.height * scale).rounded(.up))
            var totals: [Double] = [], worst: [Double] = [], medians: [Double] = [], peaks: [Double] = []
            for _ in 0..<4 {
                var renderer: ImageRenderer<Picture>?
                var pictures: [CGImage] = []
                var times: [Double] = []
                let base = Self.footprint()
                var peak = base
                for k in 0..<SantaFilm.count {
                    let pose = try #require(flight.pose(at: SantaFilm.time(k), size: size))
                    let content = Picture(santa: santa, scene: scene, size: size, pose: pose, length: length, frame: frame)
                    let start = DispatchTime.now().uptimeNanoseconds
                    if let renderer { renderer.content = content } else { renderer = ImageRenderer(content: content) }
                    let drawer = try #require(renderer)
                    pictures.append(try #require(SantaFilm.picture(of: drawer, width: width, height: height, scale: scale)))
                    times.append(Double(DispatchTime.now().uptimeNanoseconds - start) / 1e6)
                    peak = max(peak, Self.footprint())
                }
                totals.append(times.reduce(0, +))
                medians.append(times.sorted()[times.count / 2])
                worst.append(times.max() ?? 0)
                peaks.append(peak - base)
                _ = pictures.count
            }
            // The first run warms SwiftUI up; the rest are the cost.
            let warm = Array(totals.dropFirst()).sorted()[1], med = Array(medians.dropFirst()).sorted()[1], high = Array(worst.dropFirst()).sorted()[1]
            let mb = Double(width * height * 4 * SantaFilm.count) / 1_048_576
            print("SANTA-COST \(Self.label) \(device): picture \(width)x\(height) px, 88 pictures \(String(format: "%.1f", mb)) MB; drawing \(String(format: "%.0f", warm)) ms in all (first run \(String(format: "%.0f", totals[0])) ms), \(String(format: "%.2f", med)) ms median, \(String(format: "%.2f", high)) ms worst; footprint peak +\(peaks.map { String(format: "%.1f", $0) }.joined(separator: "/")) MB")
        }
    }

    /// One frame of the team drawn live (the exit's way), 0.19 of a
    /// 720-point scene, at 2x: the drawing code, and a render less an empty
    /// Canvas's.
    @Test func liveFrame() throws {
        var scene = WelcomeScene(theme: .fallbackDark)
        scene.snowCover = true
        let santa = Self.santa
        let size = CGSize(width: 720, height: 456)
        var recorded: [Double] = []
        let team = Canvas { context, _ in
            let start = DispatchTime.now().uptimeNanoseconds
            var painter = CanvasPainter(context: context)
            santa.draw(&painter, theme: scene, at: CGPoint(x: 260, y: 80), length: SantaFlight.length * size.width, heading: CGPoint(x: -1, y: -0.2),
                       light: WelcomeArt.lightCenter(in: size), gallopPhase: Double(recorded.count % 30) / 30)
            recorded.append(Double(DispatchTime.now().uptimeNanoseconds - start) / 1e6)
        }.frame(width: size.width, height: size.height)
        let empty = Canvas { _, _ in }.frame(width: size.width, height: size.height)
        func render(_ view: some View) -> Double {
            var times: [Double] = []
            for _ in 0..<40 {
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
        let log = BoundsPainter.Log()
        var counter = BoundsPainter(log: log)
        santa.draw(&counter, theme: scene, at: CGPoint(x: 260, y: 80), length: SantaFlight.length * size.width, light: WelcomeArt.lightCenter(in: size), gallopPhase: 0.3)
        print("SANTA-COST \(Self.label) live frame, 137 pt long @2x: \(log.fills) fills, drawing code \(String(format: "%.2f", code)) ms, render \(String(format: "%.2f", total)) ms")
    }
}
