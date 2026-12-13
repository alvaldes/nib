import CoreGraphics

/// Keeps a mapped point on a real display when the target spans several displays
/// whose bounding box has gaps (displays that do not share an edge).
public enum DisplaySnap {
    public struct Result: Equatable, Sendable {
        public let point: CGPoint
        /// Index of the display in the input array.
        public let display: Int

        public init(point: CGPoint, display: Int) {
            self.point = point
            self.display = display
        }
    }

    /// Returns the point clamped onto the nearest display (itself if already on one).
    public static func snap(_ point: CGPoint, to displays: [CGRect]) -> Result? {
        var best: Result?
        var bestDistance = CGFloat.infinity
        for (index, rect) in displays.enumerated() where !rect.isEmpty {
            // Last pixel is maxX - 1: maxX itself belongs to the next display.
            let clamped = CGPoint(
                x: min(max(point.x, rect.minX), rect.maxX - 1),
                y: min(max(point.y, rect.minY), rect.maxY - 1)
            )
            if rect.contains(point) { return Result(point: point, display: index) }
            let distance = hypot(clamped.x - point.x, clamped.y - point.y)
            if distance < bestDistance {
                bestDistance = distance
                best = Result(point: clamped, display: index)
            }
        }
        return best
    }
}
