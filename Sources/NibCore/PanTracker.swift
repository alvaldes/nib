import CoreGraphics

/// Turns successive pen positions into movement deltas for scrolling.
public struct PanTracker: Sendable {
    private var last: CGPoint?

    public init() {}

    /// Movement since the previous point; the first point after a reset yields zero.
    public mutating func delta(to point: CGPoint) -> CGVector {
        defer { last = point }
        guard let last else { return .zero }
        return CGVector(dx: point.x - last.x, dy: point.y - last.y)
    }

    public mutating func reset() {
        last = nil
    }
}
