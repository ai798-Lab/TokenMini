import XCTest
import AppKit
@testable import TokenMini

final class AnchoredPopoverTests: XCTestCase {
    private let notchedMacBook = ScreenAnchorGeometry(
        frame: NSRect(x: 0, y: 0, width: 1512, height: 982),
        visibleFrame: NSRect(x: 0, y: 60, width: 1512, height: 889), // maxY = 949
        safeAreaTop: 32,
        auxTopLeft: NSRect(x: 0, y: 950, width: 663, height: 32),
        auxTopRight: NSRect(x: 848, y: 950, width: 664, height: 32)
    )

    private let externalDisplay = ScreenAnchorGeometry(
        frame: NSRect(x: 0, y: 0, width: 2560, height: 1440),
        visibleFrame: NSRect(x: 0, y: 0, width: 2560, height: 1415),
        safeAreaTop: 0,
        auxTopLeft: nil,
        auxTopRight: nil
    )

    func testVisibleStatusIconAlignsUnderIconAndFlushToTop() {
        let iconRect = NSRect(x: 1080, y: 950, width: 80, height: 32) // midX = 1120
        let visible = MenuBarAnchorResolver.isStatusItemVisible(
            iconRect: iconRect,
            windowVisible: true,
            occlusionVisible: true,
            alpha: 1,
            on: notchedMacBook
        )
        XCTAssertTrue(visible)

        let placement = MenuBarAnchorResolver.resolveOrigin(
            panelSize: NSSize(width: 360, height: 620),
            iconRect: iconRect,
            iconVisible: visible,
            iconScreen: notchedMacBook,
            preferredScreen: notchedMacBook
        )

        // Centered under icon midX (1120 - 180 = 940), top edge at visibleFrame.maxY - 4 = 945 -> y = 325
        XCTAssertEqual(placement, .statusIcon(origin: NSPoint(x: 940, y: 325)))
    }

    func testVisibleStatusIconNearRightEdgeClampsInsideScreen() {
        let iconRect = NSRect(x: 1440, y: 950, width: 60, height: 32) // midX = 1470
        let placement = MenuBarAnchorResolver.resolveOrigin(
            panelSize: NSSize(width: 360, height: 620),
            iconRect: iconRect,
            iconVisible: true,
            iconScreen: notchedMacBook,
            preferredScreen: notchedMacBook
        )

        // Clamped X: 1512 - 360 - 8 = 1144
        XCTAssertEqual(placement, .statusIcon(origin: NSPoint(x: 1144, y: 325)))
    }

    func testStatusIconPushedIntoNotchIsTreatedAsOccludedAndAnchorsToNotch() {
        // Icon pushed left of auxTopRight.minX (848) into the physical notch area
        let occludedRect = NSRect(x: 780, y: 950, width: 76, height: 32)
        let visible = MenuBarAnchorResolver.isStatusItemVisible(
            iconRect: occludedRect,
            windowVisible: true,
            occlusionVisible: true,
            alpha: 1,
            on: notchedMacBook
        )
        XCTAssertFalse(visible)

        let placement = MenuBarAnchorResolver.resolveOrigin(
            panelSize: NSSize(width: 360, height: 620),
            iconRect: occludedRect,
            iconVisible: visible,
            iconScreen: notchedMacBook,
            preferredScreen: notchedMacBook
        )

        // Notch center = (663 + 848) / 2 = 755.5 -> x = round(755.5 - 180) = 576
        // Top edge flush with notch bottom (min(949, 982 - 32) = 949) -> y = 949 - 620 = 329
        XCTAssertEqual(placement, .notch(origin: NSPoint(x: 576, y: 329)))
    }

    func testHiddenStatusIconOnNonNotchedScreenAnchorsTopCenter() {
        let placement = MenuBarAnchorResolver.resolveOrigin(
            panelSize: NSSize(width: 360, height: 620),
            iconRect: nil,
            iconVisible: false,
            iconScreen: nil,
            preferredScreen: externalDisplay
        )

        // Center X = 1280 - 180 = 1100; top edge = 1415 - 4 = 1411 -> y = 791
        XCTAssertEqual(placement, .topCenter(origin: NSPoint(x: 1100, y: 791)))
    }
}
