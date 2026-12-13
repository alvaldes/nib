import Foundation

/// Shapes raw pen pressure (0...1) into output pressure (0...1).
///
/// `threshold` ignores light touches, `maximum` saturates hard presses, and
/// `softness` bends the curve in between: positive values need less force
/// (exponent below 1), negative values need more (exponent above 1).
public struct PressureCurve: Codable, Equatable, Sendable {
    public static let thresholdRange: ClosedRange<Double> = 0...0.9
    public static let minimumSpan = 0.05

    public private(set) var threshold: Double
    public private(set) var maximum: Double
    public private(set) var softness: Double

    public init(threshold: Double, maximum: Double, softness: Double) {
        self.threshold = 0
        self.maximum = 1
        self.softness = 0
        update(threshold: threshold, maximum: maximum, softness: softness)
    }

    public static let `default` = PressureCurve(threshold: 0, maximum: 1, softness: 0)

    /// Sets all three values, clamping them into a valid curve.
    public mutating func update(threshold: Double? = nil, maximum: Double? = nil, softness: Double? = nil) {
        let t = (threshold ?? self.threshold).clamped(to: Self.thresholdRange)
        let m = (maximum ?? self.maximum).clamped(to: (t + Self.minimumSpan)...1)
        self.threshold = t
        self.maximum = m
        self.softness = (softness ?? self.softness).clamped(to: -1...1)
    }

    public var exponent: Double { pow(3, -softness) }

    public func apply(_ pressure: Double) -> Double {
        let normalized = ((pressure - threshold) / (maximum - threshold)).clamped(to: 0...1)
        return pow(normalized, exponent)
    }

    // Decode through `init` so a hand-edited file is clamped too.
    private enum CodingKeys: String, CodingKey { case threshold, maximum, softness }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            threshold: try c.decode(Double.self, forKey: .threshold),
            maximum: try c.decode(Double.self, forKey: .maximum),
            softness: try c.decode(Double.self, forKey: .softness)
        )
    }
}

extension Comparable {
    func clamped(to range: ClosedRange<Self>) -> Self {
        min(max(self, range.lowerBound), range.upperBound)
    }
}
