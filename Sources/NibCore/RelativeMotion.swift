import CoreGraphics

/// Mouse-style positioning: the cursor moves by the pen's travel, starting from
/// wherever it was when the pen came into range.
public struct RelativeMotion: Sendable, Equatable {
    /// Screen points per millimeter of pen travel.
    public var pointsPerMillimeter: Double
    private var cursor = CGPoint.zero
    private var last: CGPoint?

    public init(pointsPerMillimeter: Double = TabletArea.defaultMouseSpeed) {
        self.pointsPerMillimeter = pointsPerMillimeter
    }

    /// Starts a new stroke from the current cursor position; the next pen point moves nothing.
    public mutating func begin(at cursor: CGPoint) {
        self.cursor = cursor
        last = nil
    }

    /// Moves by the travel since the previous pen point (raw tablet units), kept on a display.
    public mutating func move(to tabletPoint: CGPoint, displays: [CGRect]) -> CGPoint {
        defer { last = tabletPoint }
        if let last {
            let scale = pointsPerMillimeter / Double(TabletID.unitsPerMillimeter)
            cursor.x += (tabletPoint.x - last.x) * scale
            cursor.y += (tabletPoint.y - last.y) * scale
        }
        if let snapped = DisplaySnap.snap(cursor, to: displays) { cursor = snapped.point }
        return cursor
    }
}
