import CoreGraphics

/// Maps raw digitizer coordinates onto a display.
///
/// The active area is the configured tablet region; when it keeps proportions it is
/// cropped, centered, to the display's aspect ratio. The active area is stretched onto
/// the whole display and positions outside it clamp to the display edges.
public struct AreaMapper: Sendable {
    public let display: CGRect
    /// Active area in raw tablet units.
    public let activeArea: CGRect

    public init(display: CGRect, area: TabletArea = .default,
                tabletWidth: Int = TabletID.maxX, tabletHeight: Int = TabletID.maxY) {
        self.display = display
        let tablet = CGSize(width: tabletWidth, height: tabletHeight)
        var active = CGRect(
            x: area.region.minX * tablet.width,
            y: area.region.minY * tablet.height,
            width: area.region.width * tablet.width,
            height: area.region.height * tablet.height
        )

        if area.keepProportions, display.width > 0, display.height > 0 {
            let displayAspect = display.width / display.height
            let regionAspect = active.width / active.height
            if displayAspect > regionAspect {
                let height = active.width / displayAspect
                active.origin.y += (active.height - height) / 2
                active.size.height = height
            } else if displayAspect < regionAspect {
                let width = active.height * displayAspect
                active.origin.x += (active.width - width) / 2
                active.size.width = width
            }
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
