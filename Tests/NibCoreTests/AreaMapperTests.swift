import CoreGraphics
import Testing
@testable import NibCore

@Suite("AreaMapper")
struct AreaMapperTests {
    let maxX = UInt16(TabletID.maxX)
    let maxY = UInt16(TabletID.maxY)

    @Test("same aspect ratio maps corners to corners")
    func sameAspect() {
        // Tablet is 50800 × 31750 = 1.6, display 1600 × 1000 = 1.6.
        let mapper = AreaMapper(display: CGRect(x: 0, y: 0, width: 1600, height: 1000))
        #expect(mapper.map(x: 0, y: 0) == CGPoint(x: 0, y: 0))
        #expect(mapper.map(x: maxX, y: maxY) == CGPoint(x: 1600, y: 1000))
        #expect(mapper.map(x: maxX / 2, y: maxY / 2) == CGPoint(x: 800, y: 500))
    }

    @Test("wider display crops the tablet area vertically, centered")
    func widerDisplay() {
        // Display 2:1 → active tablet height 25400, top offset (31750 - 25400) / 2 = 3175.
        let mapper = AreaMapper(display: CGRect(x: 0, y: 0, width: 2000, height: 1000))
        #expect(mapper.map(x: 0, y: 3175) == CGPoint(x: 0, y: 0))
        #expect(mapper.map(x: maxX, y: 3175 + 25400) == CGPoint(x: 2000, y: 1000))
    }

    @Test("taller display crops the tablet area horizontally, centered")
    func tallerDisplay() {
        // Display 1:1 → active tablet width 31750, left offset (50800 - 31750) / 2 = 9525.
        let mapper = AreaMapper(display: CGRect(x: 0, y: 0, width: 1000, height: 1000))
        #expect(mapper.map(x: 9525, y: 0) == CGPoint(x: 0, y: 0))
        #expect(mapper.map(x: 9525 + 31750, y: maxY) == CGPoint(x: 1000, y: 1000))
    }

    @Test("positions outside the active area clamp to the display edges")
    func clamps() {
        let mapper = AreaMapper(display: CGRect(x: 0, y: 0, width: 2000, height: 1000))
        #expect(mapper.map(x: 0, y: 0) == CGPoint(x: 0, y: 0))
        #expect(mapper.map(x: maxX, y: maxY) == CGPoint(x: 2000, y: 1000))
    }

    @Test("display origin is honored for secondary displays")
    func displayOrigin() {
        let mapper = AreaMapper(display: CGRect(x: -1600, y: 200, width: 1600, height: 1000))
        #expect(mapper.map(x: 0, y: 0) == CGPoint(x: -1600, y: 200))
        #expect(mapper.map(x: maxX, y: maxY) == CGPoint(x: 0, y: 1200))
    }
}
