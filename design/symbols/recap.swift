// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

// Draws Recap's symbol, an arrow going back around a conversation, as a
// custom SF Symbol. From the repository's folder:
//
//   swift design/symbols/recap.swift > Packages/VelaKit/Sources/VelaUI/Resources/Symbols.xcassets/vela.recap.symbolset/vela.recap.svg

import CoreGraphics
import Foundation

/// The symbol in a 20-point square, as one filled outline.
func outline(lineWidth: CGFloat) -> CGPath {
    let strokes = CGMutablePath()
    // Most of a circle, open at the top left where the arrow is.
    strokes.addArc(center: CGPoint(x: 10, y: 10), radius: 7.75, startAngle: 205 * .pi / 180, endAngle: 170 * .pi / 180, clockwise: false)
    // The arrow's head, pointing back.
    strokes.move(to: CGPoint(x: 2.6, y: 3.1))
    strokes.addLine(to: CGPoint(x: 2.95, y: 6.75))
    strokes.addLine(to: CGPoint(x: 6.6, y: 6.4))
    // Two lines of what was said.
    strokes.move(to: CGPoint(x: 6.9, y: 8.6))
    strokes.addLine(to: CGPoint(x: 13.1, y: 8.6))
    strokes.move(to: CGPoint(x: 6.9, y: 11.9))
    strokes.addLine(to: CGPoint(x: 10.9, y: 11.9))
    return strokes.copy(strokingWithWidth: lineWidth, lineCap: .round, lineJoin: .round, miterLimit: 10).normalized(using: .winding)
}

func data(_ path: CGPath, _ transform: CGAffineTransform) -> String {
    var d = ""
    func p(_ point: CGPoint) -> String {
        let q = point.applying(transform)
        return String(format: "%.3f %.3f", q.x, q.y)
    }
    path.applyWithBlock { element in
        let points = element.pointee.points
        switch element.pointee.type {
        case .moveToPoint: d += "M" + p(points[0])
        case .addLineToPoint: d += "L" + p(points[0])
        case .addQuadCurveToPoint: d += "Q" + p(points[0]) + " " + p(points[1])
        case .addCurveToPoint: d += "C" + p(points[0]) + " " + p(points[1]) + " " + p(points[2])
        case .closeSubpath: d += "Z"
        @unknown default: break
        }
    }
    return d
}

// SF Symbols' template: letters 70.46 high at 100 points, and a circle such
// as clock's about 99.6 across at the medium scale.
let scale: CGFloat = 99.6 / 17
let center = CGPoint(x: 1450, y: 1126 - 35.23)
let transform = CGAffineTransform(translationX: center.x - 10 * scale, y: center.y - 10 * scale).scaledBy(x: scale, y: scale)
let half = 99.6 / 2 + 9

print("""
<?xml version="1.0" encoding="UTF-8"?>
<svg xmlns="http://www.w3.org/2000/svg" version="1.1" width="3300" height="2200">
 <g id="Notes">
  <text id="template-version" x="3036" y="1933" style="stroke:none;fill:black;font-family:sans-serif;font-size:13;text-anchor:end;">Template v.3.0</text>
 </g>
 <g id="Guides">
  <line id="Baseline-S" x1="263" x2="3036" y1="696" y2="696" style="fill:none;stroke:#27AAE1;stroke-width:0.5;"/>
  <line id="Capline-S" x1="263" x2="3036" y1="625.541" y2="625.541" style="fill:none;stroke:#27AAE1;stroke-width:0.5;"/>
  <line id="Baseline-M" x1="263" x2="3036" y1="1126" y2="1126" style="fill:none;stroke:#27AAE1;stroke-width:0.5;"/>
  <line id="Capline-M" x1="263" x2="3036" y1="1055.54" y2="1055.54" style="fill:none;stroke:#27AAE1;stroke-width:0.5;"/>
  <line id="Baseline-L" x1="263" x2="3036" y1="1556" y2="1556" style="fill:none;stroke:#27AAE1;stroke-width:0.5;"/>
  <line id="Capline-L" x1="263" x2="3036" y1="1485.54" y2="1485.54" style="fill:none;stroke:#27AAE1;stroke-width:0.5;"/>
  <line id="left-margin-Regular-M" x1="\(center.x - half)" x2="\(center.x - half)" y1="1030.79" y2="1150.12" style="fill:none;stroke:#00AEEF;stroke-width:0.5;"/>
  <line id="right-margin-Regular-M" x1="\(center.x + half)" x2="\(center.x + half)" y1="1030.79" y2="1150.12" style="fill:none;stroke:#00AEEF;stroke-width:0.5;"/>
 </g>
 <g id="Symbols">
  <g id="Regular-M">
   <path d="\(data(outline(lineWidth: 1.45), transform))"/>
  </g>
 </g>
</svg>
""")
