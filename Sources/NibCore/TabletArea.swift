import CoreGraphics

/// Which part of the tablet is active and which display it drives.
public struct TabletArea: Codable, Equatable, Sendable {
    public enum Display: Codable, Equatable, Hashable, Sendable {
        case main
        /// The bounding box of every connected display.
        case allDisplays
        /// A display identified by its stable UUID; `name` is only for showing it
        /// when that display is disconnected.
        case specific(uuid: String, name: String)
    }

    /// Smallest region side, as a fraction of the tablet.
    public static let minimumSize: CGFloat = 0.1

    /// Active region in normalized tablet coordinates (0...1, origin top-left).
    public private(set) var region: CGRect
    /// Crops the region to the display's aspect ratio so shapes are not stretched.
    public var keepProportions: Bool
    public var display: Display
    /// Rotates the tablet 180° so the express keys sit on the right.
    /// The region is expressed in this user-facing orientation.
    public var leftHanded: Bool

    public init(region: CGRect = CGRect(x: 0, y: 0, width: 1, height: 1),
                keepProportions: Bool = true, display: Display = .main, leftHanded: Bool = false) {
        self.region = Self.clamp(region)
        self.keepProportions = keepProportions
        self.display = display
        self.leftHanded = leftHanded
    }

    public static let `default` = TabletArea()

    public mutating func setRegion(_ region: CGRect) {
        self.region = Self.clamp(region)
    }

    private static func clamp(_ rect: CGRect) -> CGRect {
        let width = rect.width.clamped(to: minimumSize...1)
        let height = rect.height.clamped(to: minimumSize...1)
        return CGRect(
            x: rect.minX.clamped(to: 0...(1 - width)),
            y: rect.minY.clamped(to: 0...(1 - height)),
            width: width,
            height: height
        )
    }

    // Decode through `init` so a hand-edited file is clamped too.
    private enum CodingKeys: String, CodingKey { case region, keepProportions, display, leftHanded }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            region: try c.decode(CGRect.self, forKey: .region),
            keepProportions: try c.decode(Bool.self, forKey: .keepProportions),
            display: try c.decode(Display.self, forKey: .display),
            // Absent in files saved before left-handed mode existed.
            leftHanded: try c.decodeIfPresent(Bool.self, forKey: .leftHanded) ?? false
        )
    }
}

public typealias TabletAreaStore = JSONStore<TabletArea>

extension JSONStore where Value == TabletArea {
    /// `~/Library/Application Support/Nib/area.json`
    public static var standard: TabletAreaStore { .standard("area.json", defaultValue: .default) }
}
