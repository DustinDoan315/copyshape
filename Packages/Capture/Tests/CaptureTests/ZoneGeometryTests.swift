import CoreGraphics
import Testing
@testable import Capture

struct ZoneGeometryTests {
    @Test func flipsAppKitToQuartz() {
        let appKit = CGRect(x: 100, y: 700, width: 200, height: 100) // top edge at y = 800
        let quartz = ZoneGeometry.quartzRect(fromAppKit: appKit, primaryDisplayHeight: 1000)
        #expect(quartz == CGRect(x: 100, y: 200, width: 200, height: 100))
    }

    @Test func appKitQuartzRoundTrip() {
        let appKit = CGRect(x: 40, y: 300, width: 500, height: 200)
        let quartz = ZoneGeometry.quartzRect(fromAppKit: appKit, primaryDisplayHeight: 1117)
        #expect(ZoneGeometry.appKitRect(fromQuartz: quartz, primaryDisplayHeight: 1117) == appKit)
    }

    @Test func snapPicksFrontMostWindowUnderPointer() {
        let windows = [
            CGRect(x: 100, y: 100, width: 300, height: 200), // front
            CGRect(x: 0, y: 0, width: 1000, height: 800),     // behind
        ]
        #expect(ZoneGeometry.frontWindow(containing: CGPoint(x: 150, y: 150), windowFrames: windows) == windows[0])
        #expect(ZoneGeometry.frontWindow(containing: CGPoint(x: 900, y: 700), windowFrames: windows) == windows[1])
        #expect(ZoneGeometry.frontWindow(containing: CGPoint(x: 2000, y: 0), windowFrames: windows) == nil)
    }

    @Test func picksDisplayWithLargestOverlap() throws {
        let displays = [
            CGRect(x: 0, y: 0, width: 1000, height: 800),
            CGRect(x: 1000, y: 0, width: 1920, height: 1080),
        ]
        // Mostly on the second display.
        let zone = CGRect(x: 950, y: 100, width: 300, height: 100)
        let result = try #require(ZoneGeometry.bestDisplay(for: zone, displayFrames: displays))
        #expect(result.index == 1)
        #expect(result.localRect == CGRect(x: 0, y: 100, width: 250, height: 100))
    }

    @Test func offScreenZoneHasNoDisplay() {
        let displays = [CGRect(x: 0, y: 0, width: 1000, height: 800)]
        #expect(ZoneGeometry.bestDisplay(for: CGRect(x: 2000, y: 0, width: 10, height: 10), displayFrames: displays) == nil)
    }
}
