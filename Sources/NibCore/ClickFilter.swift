import Foundation

/// Keeps a pen tap a click: after the tip lands, the pointer stays put until the pen
/// moves past `radius` or stays down longer than `delay`, so tip jitter does not
/// turn clicks into drags.
public struct ClickFilter: Codable, Equatable, Sendable {
    /// Millimeters of pen travel before a drag starts.
    public var radius: Double
    /// Seconds after which a drag starts even without travel.
    public var delay: Double

    public init(radius: Double, delay: Double) {
        self.radius = radius
        self.delay = delay
    }

    public static let off = ClickFilter(radius: 0, delay: 0)
    public static let `default` = ClickFilter(radius: 1, delay: 0.15)

    public var isOff: Bool { radius <= 0 || delay <= 0 }

    public static let presets: [(name: String, filter: ClickFilter)] = [
        ("Off", .off),
        ("Low", ClickFilter(radius: 0.5, delay: 0.08)),
        ("Medium", .default),
        ("High", ClickFilter(radius: 2, delay: 0.25)),
    ]
}

public typealias ClickFilterStore = JSONStore<ClickFilter>

extension JSONStore where Value == ClickFilter {
    /// `~/Library/Application Support/Nib/click.json`
    public static var standard: ClickFilterStore { .standard("click.json", defaultValue: .default) }
}
