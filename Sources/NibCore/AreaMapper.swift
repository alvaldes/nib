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
    /// Hardware size in raw units.
    private let tabletSize: CGSize
    /// Size as the user sees the tablet (swapped when portrait).
    private let orientedSize: CGSize
    private let rotation: TabletArea.Rotation
    public let mode: TabletArea.Mode
    public let mouseSpeed: Double

    public init(display: CGRect, area: TabletArea = .default,
                tabletWidth: Int = TabletID.maxX, tabletHeight: Int = TabletID.maxY) {
        self.display = display
        self.tabletSize = CGSize(width: tabletWidth, height: tabletHeight)
        self.rotation = area.rotation
        self.mode = area.mode
        self.mouseSpeed = area.mouseSpeed
        let tablet = area.rotation.isPortrait
            ? CGSize(width: tabletHeight, height: tabletWidth)
            : CGSize(width: tabletWidth, height: tabletHeight)
        self.orientedSize = tablet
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
        let p = oriented(x: x, y: y)
        let nx = clamp((p.x - activeArea.minX) / activeArea.width)
        let ny = clamp((p.y - activeArea.minY) / activeArea.height)
        return CGPoint(x: display.minX + nx * display.width, y: display.minY + ny * display.height)
    }

    /// Pen position in user-facing normalized tablet coordinates (0...1).
    public func normalizedPosition(x: UInt16, y: UInt16) -> CGPoint {
        let p = oriented(x: x, y: y)
        return CGPoint(x: p.x / orientedSize.width, y: p.y / orientedSize.height)
    }

    /// Pen position in raw tablet units, in the user-facing orientation.
    public func tabletPoint(x: UInt16, y: UInt16) -> CGPoint {
        oriented(x: x, y: y)
    }

    /// Raw coordinates in the user-facing orientation, for a tablet turned clockwise.
    private func oriented(x: UInt16, y: UInt16) -> CGPoint {
        let x = CGFloat(x), y = CGFloat(y)
        let w = tabletSize.width, h = tabletSize.height
        return switch rotation {
        case .none: CGPoint(x: x, y: y)
        case .degrees90: CGPoint(x: h - y, y: x)
        case .degrees180: CGPoint(x: w - x, y: h - y)
        case .degrees270: CGPoint(x: y, y: w - x)
        }
    }

    private func clamp(_ value: CGFloat) -> CGFloat { min(max(value, 0), 1) }
}
