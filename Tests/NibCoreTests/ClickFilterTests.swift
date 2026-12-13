import CoreGraphics
import Foundation
import Testing
@testable import NibCore

@Suite("Click stability")
struct ClickFilterTests {
    let display = CGRect(x: 0, y: 0, width: 1600, height: 1000)
    let mm = UInt16(TabletID.unitsPerMillimeter)

    final class Clock { var now: TimeInterval = 100 }

    func planner(_ filter: ClickFilter, clock: Clock) -> PenEventPlanner {
        var planner = PenEventPlanner(mapper: AreaMapper(display: display))
        planner.clickFilter = filter
        planner.clock = { clock.now }
        return planner
    }

    func pen(_ x: UInt16, _ y: UInt16, tip: Bool) -> TabletReport {
        .pen(PenState(x: x, y: y, pressure: tip ? 4096 : 0, tip: tip, button1: false, button2: false))
    }

    @Test("jitter inside the radius does not drag, and the click releases where it landed")
    func jitterIsIgnored() {
        let clock = Clock()
        var p = planner(ClickFilter(radius: 1, delay: 0.15), clock: clock)
        _ = p.handle(pen(10000, 10000, tip: false))
        let down = p.handle(pen(10000, 10000, tip: true))
        guard case .tipDown(let anchor, _) = down.first else { Issue.record("no tipDown"); return }

        clock.now += 0.05
        #expect(p.handle(pen(10000 + mm / 2, 10000, tip: true)).isEmpty)   // 0.5 mm: held
        clock.now += 0.05
        #expect(p.handle(pen(10000 + mm / 2, 10000, tip: false)) == [.tipUp(anchor)])
    }

    @Test("moving past the radius starts the drag at the pen's position")
    func dragPastRadius() {
        let clock = Clock()
        var p = planner(ClickFilter(radius: 1, delay: 0.15), clock: clock)
        _ = p.handle(pen(10000, 10000, tip: false))
        _ = p.handle(pen(10000, 10000, tip: true))
        clock.now += 0.02
        let actions = p.handle(pen(10000 + 2 * mm, 10000, tip: true))
        guard case .move(let point, _, true) = actions.first else { Issue.record("expected a drag"); return }
        #expect(point == AreaMapper(display: display).map(x: 10000 + 2 * mm, y: 10000))
    }

    @Test("holding past the delay starts the drag even without moving far")
    func dragAfterDelay() {
        let clock = Clock()
        var p = planner(ClickFilter(radius: 1, delay: 0.15), clock: clock)
        _ = p.handle(pen(10000, 10000, tip: false))
        _ = p.handle(pen(10000, 10000, tip: true))
        clock.now += 0.2
        let actions = p.handle(pen(10000 + mm / 4, 10000, tip: true))
        guard case .move(_, _, true) = actions.first else { Issue.record("expected a drag"); return }
        // Once dragging, small moves keep dragging.
        clock.now += 0.01
        guard case .move(_, _, true) = p.handle(pen(10000 + mm / 2, 10000, tip: true)).first else {
            Issue.record("expected the drag to continue"); return
        }
    }

    @Test("off drags immediately, as before")
    func off() {
        let clock = Clock()
        var p = planner(.off, clock: clock)
        _ = p.handle(pen(10000, 10000, tip: false))
        _ = p.handle(pen(10000, 10000, tip: true))
        guard case .move(_, _, true) = p.handle(pen(10000 + mm / 10, 10000, tip: true)).first else {
            Issue.record("expected an immediate drag"); return
        }
    }

    @Test("presets go from off to high and medium is the app default")
    func presets() {
        #expect(ClickFilter.presets.map(\.name) == ["Off", "Low", "Medium", "High"])
        #expect(ClickFilter.presets.first?.filter == .off)
        #expect(ClickFilter.default == ClickFilter(radius: 1, delay: 0.15))
    }

    @Test("round-trips through the store, defaulting to medium")
    func store() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = JSONStore(url: directory.appendingPathComponent("click.json"), defaultValue: ClickFilter.default)
        #expect(store.load() == .default)
        try store.save(.off)
        #expect(store.load() == .off)
    }
}
