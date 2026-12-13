import CoreGraphics
import Foundation
import Testing
@testable import NibCore

@Suite("Left-handed mode")
struct LeftHandedTests {
    let display = CGRect(x: 0, y: 0, width: 1600, height: 1000)

    @Test("rotating 180° maps the tablet's far corner to the display origin")
    func rotated() {
        var area = TabletArea.default
        area.leftHanded = true
        let mapper = AreaMapper(display: display, area: area)
        #expect(mapper.map(x: UInt16(TabletID.maxX), y: UInt16(TabletID.maxY)) == CGPoint(x: 0, y: 0))
        #expect(mapper.map(x: 0, y: 0) == CGPoint(x: 1600, y: 1000))
    }

    @Test("the region is chosen in the rotated, user-facing orientation")
    func regionIsUserFacing() {
        // Left half as the user sees it = right half of the hardware.
        let area = TabletArea(region: CGRect(x: 0, y: 0, width: 0.5, height: 1), keepProportions: false, leftHanded: true)
        let mapper = AreaMapper(display: display, area: area)
        #expect(mapper.map(x: UInt16(TabletID.maxX), y: UInt16(TabletID.maxY)) == CGPoint(x: 0, y: 0))
        #expect(mapper.map(x: 25400, y: 0) == CGPoint(x: 1600, y: 1000))
    }

    @Test("normalized pen position follows the orientation")
    func normalizedPosition() {
        var area = TabletArea.default
        area.leftHanded = true
        let mapper = AreaMapper(display: display, area: area)
        #expect(mapper.normalizedPosition(x: 0, y: 0) == CGPoint(x: 1, y: 1))
    }

    @Test("an area.json saved before left-handed mode still loads, right-handed")
    func legacyAreaFile() throws {
        let json = #"{"display":{"main":{}},"keepProportions":false,"region":[[0.1,0.2],[0.5,0.6]]}"#
        let area = try JSONDecoder().decode(TabletArea.self, from: Data(json.utf8))
        #expect(area.leftHanded == false)
        #expect(area.keepProportions == false)
        #expect(area.region == CGRect(x: 0.1, y: 0.2, width: 0.5, height: 0.6))
    }
}

@Suite("Scroll binding")
struct ScrollBindingTests {
    @Test("scroll binding round-trips through JSON")
    func roundTrip() throws {
        var map = ButtonMap.default
        map.penButton2 = .scroll
        let decoded = try JSONDecoder().decode(ButtonMap.self, from: JSONEncoder().encode(map))
        #expect(decoded.binding(for: .pen(.button2)) == .scroll)
    }

    @Test("a bindings.json saved before scroll existed still loads")
    func legacyBindingsFile() throws {
        let json = #"{"expressKeys":[{"none":{}},{"none":{}},{"none":{}},{"none":{}},{"none":{}}],"penButton1":{"mouse":{"_0":"right"}},"penButton2":{"shortcut":{"_0":{"keyCode":49,"modifiers":0}}}}"#
        let map = try JSONDecoder().decode(ButtonMap.self, from: Data(json.utf8))
        #expect(map.penButton1 == .mouse(.right))
        #expect(map.penButton2 == .shortcut(KeyShortcut(keyCode: 49)))
    }

    @Test("pan deltas follow the pen and start from zero")
    func panDeltas() {
        var pan = PanTracker()
        #expect(pan.delta(to: CGPoint(x: 100, y: 100)) == .zero)
        #expect(pan.delta(to: CGPoint(x: 110, y: 95)) == CGVector(dx: 10, dy: -5))
        pan.reset()
        #expect(pan.delta(to: CGPoint(x: 500, y: 500)) == .zero)
    }
}
