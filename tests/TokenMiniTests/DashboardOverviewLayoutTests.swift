import AppKit
import SwiftUI
import XCTest
@testable import TokenMini

final class DashboardOverviewLayoutTests: XCTestCase {
    @MainActor
    func testFourMetricsFillOneRowAcrossWindowSizes() throws {
        let settings = DisplaySettings.shared
        let previousTheme = settings.theme
        settings.theme = .prism
        defer { settings.theme = previousTheme }

        let usage = UsageStore()
        var data = DashboardData()
        data.overview.totalCostUSD = 12345
        data.overview.prevCostUSD = 200
        usage.injectForPreview(data)
        let renderer = ImageRenderer(content: OverviewCards().environmentObject(usage).environmentObject(QuotaStore()))
        renderer.scale = 1

        // Sample the actual card surfaces. The dashboard adds a 20-point margin on each side.
        for width in [720, 940, 944, 1240, 1688, 720] {
            renderer.proposedSize = ProposedViewSize(width: CGFloat(width), height: nil)
            let bitmap = NSBitmapImageRep(cgImage: try XCTUnwrap(renderer.cgImage))
            XCTAssertEqual(bitmap.pixelsWide, width)
            let midY = bitmap.pixelsHigh / 2
            let cardWidth = CGFloat(width - 3 * 16) / 4
            for column in 0..<4 {
                let start = CGFloat(column) * (cardWidth + 16)
                let left = Int(start)
                let right = Int(start + cardWidth)
                let center = (left + right) / 2
                for (x, y) in [(left + 2, midY), (right - 3, midY), (center, 2), (center, bitmap.pixelsHigh - 3)] {
                    XCTAssertGreaterThan(try XCTUnwrap(bitmap.colorAt(x: x, y: y)).alphaComponent, 0.9,
                                         "Card \(column + 1) does not fill its column at width \(width)")
                }
                if column > 0 {
                    XCTAssertLessThan(try XCTUnwrap(bitmap.colorAt(x: left - 8, y: midY)).alphaComponent, 0.1,
                                      "Missing gutter before card \(column + 1) at width \(width)")
                }
            }
        }
    }
}
