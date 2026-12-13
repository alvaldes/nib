import CoreGraphics
import Testing
@testable import NibCore

@Suite("DisplaySnap")
struct DisplaySnapTests {
    // The user's layout: displays touching only at the corner (1920, 0).
    let main = CGRect(x: 0, y: 0, width: 1920, height: 1080)
    let external = CGRect(x: 1920, y: -878, width: 1352, height: 878)
    var displays: [CGRect] { [main, external] }

    @Test("points on a display stay put and report that display")
    func onDisplay() {
        #expect(DisplaySnap.snap(CGPoint(x: 500, y: 500), to: displays) == .init(point: CGPoint(x: 500, y: 500), display: 0))
        #expect(DisplaySnap.snap(CGPoint(x: 2500, y: -400), to: displays) == .init(point: CGPoint(x: 2500, y: -400), display: 1))
    }

    @Test("dead-zone points move to the nearest display, inside its bounds")
    func deadZone() {
        // Above the main display, far left of the external one → main, top edge.
        #expect(DisplaySnap.snap(CGPoint(x: 300, y: -500), to: displays) == .init(point: CGPoint(x: 300, y: 0), display: 0))
        // Below the external display, far right of main → external, bottom edge (last pixel row).
        #expect(DisplaySnap.snap(CGPoint(x: 3000, y: 900), to: displays) == .init(point: CGPoint(x: 3000, y: -1), display: 1))
    }

    @Test("right and bottom edges clamp to the last pixel so the point stays on that display")
    func maxEdges() {
        #expect(DisplaySnap.snap(CGPoint(x: 1920, y: 1080), to: [main]) == .init(point: CGPoint(x: 1919, y: 1079), display: 0))
    }

    @Test("no displays leaves the point untouched")
    func empty() {
        #expect(DisplaySnap.snap(CGPoint(x: 10, y: 10), to: []) == nil)
    }
}
