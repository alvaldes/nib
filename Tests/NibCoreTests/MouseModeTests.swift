import CoreGraphics
import Foundation
import Testing
@testable import NibCore

@Suite("Mouse mode")
struct MouseModeTests {
    let display = CGRect(x: 0, y: 0, width: 1600, height: 1000)
    /// 1 mm of pen travel in tablet units.
    let mm = UInt16(TabletID.unitsPerMillimeter)

    func planner(speed: Double = 10, cursor: CGPoint = CGPoint(x: 800, y: 500)) -> PenEventPlanner {
        let area = TabletArea(mode: .mouse, mouseSpeed: speed)
        var planner = PenEventPlanner(mapper: AreaMapper(display: display, area: area))
        planner.displays = [display]
        planner.cursorLocation = { cursor }
        return planner
    }

    func hover(_ x: UInt16, _ y: UInt16) -> TabletReport {
        .pen(PenState(x: x, y: y, pressure: 0, tip: false, button1: false, button2: false))
    }

    func point(_ actions: [PointerAction]) -> CGPoint? {
        for case .move(let p, _, _) in actions { return p }
        return nil
    }

    @Test("entering proximity keeps the cursor where it is")
    func noJumpOnEnter() {
        var p = planner()
        #expect(point(p.handle(hover(30000, 20000))) == CGPoint(x: 800, y: 500))
    }

    @Test("the cursor moves by pen travel times speed (pixels per millimeter)")
    func relativeMovement() {
        var p = planner(speed: 10)
        _ = p.handle(hover(10000, 10000))
        // 3 mm right, 2 mm up → +30 px, -20 px.
        #expect(point(p.handle(hover(10000 + 3 * mm, 10000 - 2 * mm))) == CGPoint(x: 830, y: 480))
    }

    @Test("lifting the pen and putting it down elsewhere does not jump")
    func liftAndReposition() {
        var cursor = CGPoint(x: 800, y: 500)
        var p = planner()
        p.cursorLocation = { cursor }
        _ = p.handle(hover(10000, 10000))
        _ = p.handle(hover(10000 + 5 * mm, 10000))        // cursor → 850
        _ = p.handle(.outOfRange)
        cursor = CGPoint(x: 850, y: 500)                    // where the system cursor now is
        #expect(point(p.handle(hover(40000, 30000))) == CGPoint(x: 850, y: 500))
    }

    @Test("the cursor stays on the display")
    func clampsToDisplay() {
        var p = planner(speed: 30, cursor: CGPoint(x: 1590, y: 10))
        _ = p.handle(hover(10000, 10000))
        #expect(point(p.handle(hover(10000 + 10 * mm, 10000 - 10 * mm))) == CGPoint(x: 1599, y: 0))
    }

    @Test("movement follows the tablet orientation")
    func rotated() {
        var area = TabletArea(mode: .mouse, mouseSpeed: 10)
        area.rotation = .degrees180
        var p = PenEventPlanner(mapper: AreaMapper(display: display, area: area))
        p.displays = [display]
        p.cursorLocation = { CGPoint(x: 800, y: 500) }
        _ = p.handle(hover(10000, 10000))
        // Hardware +x is user-facing -x when the tablet is upside down.
        #expect(point(p.handle(hover(10000 + 2 * mm, 10000))) == CGPoint(x: 780, y: 500))
    }

    @Test("pen mode is the default and older area files load in pen mode")
    func legacyIsPenMode() throws {
        #expect(TabletArea.default.mode == .pen)
        let json = #"{"display":{"main":{}},"keepProportions":true,"region":[[0,0],[1,1]],"rotation":0}"#
        let area = try JSONDecoder().decode(TabletArea.self, from: Data(json.utf8))
        #expect(area.mode == .pen)
        #expect(area.mouseSpeed == TabletArea.defaultMouseSpeed)
    }

    @Test("mode and speed round-trip through JSON")
    func roundTrip() throws {
        let area = TabletArea(mode: .mouse, mouseSpeed: 6)
        #expect(try JSONDecoder().decode(TabletArea.self, from: JSONEncoder().encode(area)) == area)
    }
}
