import CoreGraphics
import Foundation
import Testing
@testable import NibCore

@Suite("Tablet orientation")
struct OrientationTests {
    let maxX = UInt16(TabletID.maxX)
    let maxY = UInt16(TabletID.maxY)

    func mapper(_ rotation: TabletArea.Rotation, display: CGRect) -> AreaMapper {
        AreaMapper(display: display, area: TabletArea(rotation: rotation))
    }

    @Test("180° maps the tablet's far corner to the display origin")
    func rotated180() {
        let m = mapper(.degrees180, display: CGRect(x: 0, y: 0, width: 1600, height: 1000))
        #expect(m.map(x: maxX, y: maxY) == CGPoint(x: 0, y: 0))
        #expect(m.map(x: 0, y: 0) == CGPoint(x: 1600, y: 1000))
    }

    @Test("90°: the tablet is portrait and the hardware's top-left becomes the top-right")
    func rotated90() {
        // Portrait display with the rotated tablet's aspect (31750 × 50800 = 0.625).
        let m = mapper(.degrees90, display: CGRect(x: 0, y: 0, width: 1000, height: 1600))
        #expect(m.map(x: 0, y: 0) == CGPoint(x: 1000, y: 0))
        #expect(m.map(x: maxX, y: maxY) == CGPoint(x: 0, y: 1600))
        #expect(m.activeArea == CGRect(x: 0, y: 0, width: 31750, height: 50800))
    }

    @Test("270°: the hardware's top-left becomes the bottom-left")
    func rotated270() {
        let m = mapper(.degrees270, display: CGRect(x: 0, y: 0, width: 1000, height: 1600))
        #expect(m.map(x: 0, y: 0) == CGPoint(x: 0, y: 1600))
        #expect(m.map(x: maxX, y: maxY) == CGPoint(x: 1000, y: 0))
    }

    @Test("portrait tablet on a landscape display keeps proportions by cropping vertically")
    func portraitOnLandscape() {
        let m = mapper(.degrees90, display: CGRect(x: 0, y: 0, width: 1600, height: 1000))
        // 31750 wide → height 31750 / 1.6 = 19843.75, centered in 50800.
        #expect(m.activeArea == CGRect(x: 0, y: (50800 - 19843.75) / 2, width: 31750, height: 19843.75))
    }

    @Test("the region is chosen in the rotated, user-facing orientation")
    func regionIsUserFacing() {
        // Left half as the user sees it at 180° = right half of the hardware.
        let area = TabletArea(region: CGRect(x: 0, y: 0, width: 0.5, height: 1), keepProportions: false, rotation: .degrees180)
        let m = AreaMapper(display: CGRect(x: 0, y: 0, width: 1600, height: 1000), area: area)
        #expect(m.map(x: maxX, y: maxY) == CGPoint(x: 0, y: 0))
        #expect(m.map(x: 25400, y: 0) == CGPoint(x: 1600, y: 1000))
    }

    @Test("normalized pen position follows the orientation", arguments: [
        (TabletArea.Rotation.none, CGPoint(x: 0, y: 0)),
        (.degrees90, CGPoint(x: 1, y: 0)),
        (.degrees180, CGPoint(x: 1, y: 1)),
        (.degrees270, CGPoint(x: 0, y: 1)),
    ])
    func normalizedPosition(rotation: TabletArea.Rotation, expected: CGPoint) {
        #expect(mapper(rotation, display: CGRect(x: 0, y: 0, width: 1600, height: 1000)).normalizedPosition(x: 0, y: 0) == expected)
    }

    @Test("area files from before rotation load: leftHanded true is 180°, absent is none", arguments: [
        (#"{"display":{"main":{}},"keepProportions":false,"region":[[0.1,0.2],[0.5,0.6]]}"#, TabletArea.Rotation.none),
        (#"{"display":{"main":{}},"keepProportions":true,"leftHanded":true,"region":[[0,0],[1,1]]}"#, .degrees180),
        (#"{"display":{"main":{}},"keepProportions":true,"leftHanded":false,"region":[[0,0],[1,1]]}"#, .none),
    ])
    func legacyAreaFile(json: String, rotation: TabletArea.Rotation) throws {
        let area = try JSONDecoder().decode(TabletArea.self, from: Data(json.utf8))
        #expect(area.rotation == rotation)
    }

    @Test("rotation round-trips through JSON", arguments: TabletArea.Rotation.allCases)
    func roundTrip(rotation: TabletArea.Rotation) throws {
        let area = TabletArea(rotation: rotation)
        #expect(try JSONDecoder().decode(TabletArea.self, from: JSONEncoder().encode(area)) == area)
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
        #expect(map.scrollSpeed == 0.25)
    }

    @Test("scroll speed defaults to 0.25×, round-trips, and is clamped to 0.05...2")
    func scrollSpeed() throws {
        #expect(ButtonMap.default.scrollSpeed == 0.25)
        #expect(ButtonMap.scrollSpeedRange == 0.05...2)
        var map = ButtonMap.default
        map.scrollSpeed = 1.5
        #expect(try JSONDecoder().decode(ButtonMap.self, from: JSONEncoder().encode(map)).scrollSpeed == 1.5)
        map.scrollSpeed = 99
        #expect(map.scrollSpeed == ButtonMap.scrollSpeedRange.upperBound)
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
