import CoreGraphics
import Foundation
import Testing
@testable import NibCore

@Suite("TabletArea")
struct TabletAreaTests {
    let display = CGRect(x: 0, y: 0, width: 1600, height: 1000) // 1.6, same as the tablet

    @Test("default area is the whole tablet, proportional, on the main display")
    func defaults() {
        let area = TabletArea.default
        #expect(area.region == CGRect(x: 0, y: 0, width: 1, height: 1))
        #expect(area.keepProportions)
        #expect(area.display == .main)
    }

    @Test("a sub-region maps its corners to the display corners")
    func subRegion() {
        // Left half of the tablet (aspect 25400 × 31750 = 0.8), proportions off.
        let area = TabletArea(region: CGRect(x: 0, y: 0, width: 0.5, height: 1), keepProportions: false)
        let mapper = AreaMapper(display: display, area: area)
        #expect(mapper.map(x: 0, y: 0) == CGPoint(x: 0, y: 0))
        #expect(mapper.map(x: 25400, y: 31750) == CGPoint(x: 1600, y: 1000))
        #expect(mapper.map(x: 40000, y: 0) == CGPoint(x: 1600, y: 0)) // outside: clamps
    }

    @Test("keeping proportions crops the region to the display aspect, centered")
    func keepProportionsCrops() {
        // Left half is 25400 × 31750; at 1.6 the height becomes 15875, offset (31750 - 15875) / 2.
        let area = TabletArea(region: CGRect(x: 0, y: 0, width: 0.5, height: 1), keepProportions: true)
        let mapper = AreaMapper(display: display, area: area)
        #expect(mapper.activeArea == CGRect(x: 0, y: 7937.5, width: 25400, height: 15875))
    }

    @Test("default area reproduces the previous full-tablet mapping")
    func defaultMatchesLegacy() {
        let wide = CGRect(x: 0, y: 0, width: 2000, height: 1000)
        #expect(AreaMapper(display: wide, area: .default).activeArea == AreaMapper(display: wide).activeArea)
    }

    @Test("regions are clamped inside the tablet with a minimum size")
    func clampsRegion() {
        let area = TabletArea(region: CGRect(x: 0.95, y: -0.5, width: 0.01, height: 3))
        #expect(area.region.minX >= 0 && area.region.maxX <= 1)
        #expect(area.region.minY >= 0 && area.region.maxY <= 1)
        #expect(area.region.width >= TabletArea.minimumSize)
        #expect(area.region.height <= 1)
    }

    @Test("area round-trips through JSON, display choice included", arguments: [
        TabletArea.Display.main, .allDisplays, .specific(uuid: "37D8832A-2D66-02CA-B9F7-8F30A301B230", name: "LG HDR 4K"),
    ])
    func codable(display: TabletArea.Display) throws {
        let area = TabletArea(region: CGRect(x: 0.1, y: 0.2, width: 0.5, height: 0.6), keepProportions: false, display: display)
        let data = try JSONEncoder().encode(area)
        #expect(try JSONDecoder().decode(TabletArea.self, from: data) == area)
    }
}
