import CoreGraphics
import Foundation
import Testing
@testable import NibCore

@Suite("PressureCurve")
struct PressureCurveTests {
    @Test("default curve is linear and the identity")
    func linearDefault() {
        let curve = PressureCurve.default
        for p in [0.0, 0.25, 0.5, 0.75, 1.0] {
            #expect(abs(curve.apply(p) - p) < 1e-9)
        }
    }

    @Test("threshold maps everything at or below it to zero and rescales the rest")
    func threshold() {
        let curve = PressureCurve(threshold: 0.2, maximum: 1, softness: 0)
        #expect(curve.apply(0.1) == 0)
        #expect(curve.apply(0.2) == 0)
        #expect(abs(curve.apply(0.6) - 0.5) < 1e-9)
        #expect(curve.apply(1) == 1)
    }

    @Test("maximum saturates: anything above it is full pressure")
    func maximum() {
        let curve = PressureCurve(threshold: 0, maximum: 0.8, softness: 0)
        #expect(abs(curve.apply(0.4) - 0.5) < 1e-9)
        #expect(curve.apply(0.8) == 1)
        #expect(curve.apply(0.95) == 1)
    }

    @Test("soft curves give more output for light pressure, firm curves less")
    func softness() {
        let soft = PressureCurve(threshold: 0, maximum: 1, softness: 1)
        let firm = PressureCurve(threshold: 0, maximum: 1, softness: -1)
        #expect(abs(soft.apply(0.125) - 0.5) < 1e-9)   // 0.125^(1/3)
        #expect(abs(firm.apply(0.5) - 0.125) < 1e-9)   // 0.5^3
        #expect(soft.apply(1) == 1 && firm.apply(1) == 1)
    }

    @Test("out-of-range settings are clamped to a valid curve")
    func clampsSettings() {
        let curve = PressureCurve(threshold: 0.9, maximum: 0.5, softness: 5)
        #expect(curve.softness == 1)
        #expect(curve.maximum > curve.threshold)
        #expect(curve.apply(1) == 1)
    }

    @Test("planner applies the curve to pressure and ignores tips below the threshold")
    func plannerUsesCurve() {
        var planner = PenEventPlanner(mapper: AreaMapper(display: CGRect(x: 0, y: 0, width: 1600, height: 1000)))
        planner.pressureCurve = PressureCurve(threshold: 0.25, maximum: 1, softness: 0)
        _ = planner.handle(.pen(PenState(x: 0, y: 0, pressure: 0, tip: false, button1: false, button2: false)))

        // 1024 / 8192 = 0.125: below the threshold, still hovering.
        let light = PenState(x: 0, y: 0, pressure: 1024, tip: true, button1: false, button2: false)
        #expect(planner.handle(.pen(light)) == [.move(.zero, pressure: 0, dragging: false)])

        // 6144 / 8192 = 0.75 → (0.75 - 0.25) / 0.75 = 2/3.
        let firm = PenState(x: 0, y: 0, pressure: 6144, tip: true, button1: false, button2: false)
        guard case .tipDown(_, let pressure) = planner.handle(.pen(firm)).first else {
            Issue.record("expected tipDown"); return
        }
        #expect(abs(pressure - 2.0 / 3.0) < 1e-9)
    }

    @Test("store round-trips the curve and defaults when missing")
    func store() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = JSONStore(url: directory.appendingPathComponent("pressure.json"), defaultValue: PressureCurve.default)
        #expect(store.load() == .default)
        let curve = PressureCurve(threshold: 0.1, maximum: 0.9, softness: 0.4)
        try store.save(curve)
        #expect(store.load() == curve)
    }
}
