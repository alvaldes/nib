import CoreGraphics

/// Maps raw digitizer coordinates onto a display, preserving aspect ratio.
///
/// The active tablet area is the largest centered region with the display's aspect
/// ratio; it is stretched onto the whole display and positions outside it clamp.
public struct AreaMapper: Sendable {
    public let display: CGRect
    /// Active area in raw tablet units.
    public let activeArea: CGRect

    public init(display: CGRect, tabletWidth: Int = TabletID.maxX, tabletHeight: Int = TabletID.maxY) {
        self.display = display
        let tablet = CGSize(width: tabletWidth, height: tabletHeight)
        let displayAspect = display.width / display.height
        let tabletAspect = tablet.width / tablet.height

        var active = CGRect(origin: .zero, size: tablet)
        if displayAspect > tabletAspect {
            active.size.height = tablet.width / displayAspect
            active.origin.y = (tablet.height - active.height) / 2
        } else if displayAspect < tabletAspect {
            active.size.width = tablet.height * displayAspect
            active.origin.x = (tablet.width - active.width) / 2
        }
        self.activeArea = active
    }

    public func map(x: UInt16, y: UInt16) -> CGPoint {
        let nx = clamp((CGFloat(x) - activeArea.minX) / activeArea.width)
        let ny = clamp((CGFloat(y) - activeArea.minY) / activeArea.height)
        return CGPoint(x: display.minX + nx * display.width, y: display.minY + ny * display.height)
    }

    private func clamp(_ value: CGFloat) -> CGFloat { min(max(value, 0), 1) }
}
