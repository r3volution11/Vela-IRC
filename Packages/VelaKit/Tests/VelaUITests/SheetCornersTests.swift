// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing
@testable import VelaUI

/// Every sheet in Vela has the same corners on iPhone and iPad, 10 points
/// (`sheetCorners()`), where the sheet is presented.
@Suite("Sheet corners")
struct SheetCornersTests {
    @Test func theRadiusIsTenPoints() {
        #expect(SheetCorners.radius == 10)
    }

    /// A file that presents sheets gives each one's content
    /// `.sheetCorners()`: at least as many as it has `.sheet(`.
    @Test func everySheetHasVelasCorners() throws {
        let repository = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent()
        let folders = ["Packages/VelaKit/Sources", "Vela", "Vela-iOS"].map { repository.appendingPathComponent($0) }
        var sheets = 0
        for folder in folders {
            let files = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: nil)
            while let file = files?.nextObject() as? URL {
                guard file.pathExtension == "swift" else { continue }
                let text = try String(contentsOf: file, encoding: .utf8)
                let presented = text.components(separatedBy: ".sheet(").count - 1
                let cornered = text.components(separatedBy: ".sheetCorners()").count - 1
                #expect(cornered >= presented, "\(file.lastPathComponent) presents \(presented) sheets, \(cornered) with .sheetCorners()")
                sheets += presented
            }
        }
        #expect(sheets > 15)
    }
}
