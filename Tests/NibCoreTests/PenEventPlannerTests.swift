import CoreGraphics
import Testing
@testable import NibCore

@Suite("PenEventPlanner")
struct PenEventPlannerTests {
    let mapper = AreaMapper(display: CGRect(x: 0, y: 0, width: 1600, height: 1000))

    func pen(x: UInt16 = 0, y: UInt16 = 0, pressure: UInt16 = 0, tip: Bool = false,
             button1: Bool = false, button2: Bool = false) -> TabletReport {
        .pen(PenState(x: x, y: y, pressure: pressure, tip: tip, button1: button1, button2: button2))
    }

    @Test("first pen report enters proximity, then hovers")
    func entersProximity() {
        var planner = PenEventPlanner(mapper: mapper)
        #expect(planner.handle(pen()) == [.proximity(entering: true), .move(.zero, pressure: 0, dragging: false)])
        #expect(planner.handle(pen()) == [.move(.zero, pressure: 0, dragging: false)])
    }

    @Test("tip press, drag with normalized pressure, release")
    func tipStroke() {
        var planner = PenEventPlanner(mapper: mapper)
        _ = planner.handle(pen())
        #expect(planner.handle(pen(pressure: 4096, tip: true)) == [.tipDown(.zero, pressure: 0.5)])
        #expect(planner.handle(pen(pressure: 8192, tip: true)) == [.move(.zero, pressure: 1, dragging: true)])
        #expect(planner.handle(pen()) == [.tipUp(.zero)])
    }

    @Test("pen buttons emit down and up on transitions only", arguments: [PenButton.button1, .button2])
    func penButtons(button: PenButton) {
        var planner = PenEventPlanner(mapper: mapper)
        _ = planner.handle(pen())
        let pressed = pen(button1: button == .button1, button2: button == .button2)
        #expect(planner.handle(pressed) == [.move(.zero, pressure: 0, dragging: false), .buttonDown(button, .zero)])
        #expect(planner.handle(pressed) == [.move(.zero, pressure: 0, dragging: false)])
        #expect(planner.handle(pen()) == [.move(.zero, pressure: 0, dragging: false), .buttonUp(button, .zero)])
    }

    @Test("leaving proximity mid-stroke releases tip and buttons first")
    func leavesProximity() {
        var planner = PenEventPlanner(mapper: mapper)
        _ = planner.handle(pen())
        _ = planner.handle(pen(pressure: 100, tip: true, button1: true))
        #expect(planner.handle(.outOfRange) == [.tipUp(.zero), .buttonUp(.button1, .zero), .proximity(entering: false)])
        #expect(planner.handle(.outOfRange) == [])
    }

    @Test("express keys report down and up, switching keys releases the previous one")
    func expressKeys() {
        var planner = PenEventPlanner(mapper: mapper)
        #expect(planner.handle(.auxKey(3)) == [.auxKeyDown(3)])
        #expect(planner.handle(.auxKey(5)) == [.auxKeyUp(3), .auxKeyDown(5)])
        #expect(planner.handle(.auxKey(nil)) == [.auxKeyUp(5)])
        #expect(planner.handle(.auxKey(nil)) == [])
    }
}
