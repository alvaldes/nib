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

    /// How the tablet is turned on the desk, clockwise. Named in the UI by where
    /// the express keys end up: left (none), top (90°), right (180°), bottom (270°).
    public enum Rotation: Int, Codable, CaseIterable, Sendable {
        case none = 0
        case degrees90 = 90
        case degrees180 = 180
        case degrees270 = 270

        /// 90° and 270° turn the tablet portrait.
        public var isPortrait: Bool { self == .degrees90 || self == .degrees270 }
    }

    /// Pen: each tablet point is a fixed screen point. Mouse: the cursor moves by
    /// the pen's travel from wherever it is, and does not jump when the pen is lifted.
    public enum Mode: String, Codable, CaseIterable, Sendable {
        case pen
        case mouse
    }

    /// Mouse-mode speed, in screen points per millimeter of pen travel.
    public static let defaultMouseSpeed = 8.0

    /// Smallest region side, as a fraction of the tablet.
    public static let minimumSize: CGFloat = 0.1

    /// Active region in normalized tablet coordinates (0...1, origin top-left).
    public private(set) var region: CGRect
    /// Crops the region to the display's aspect ratio so shapes are not stretched.
    public var keepProportions: Bool
    public var display: Display
    /// The region is expressed in this user-facing orientation.
    public var rotation: Rotation
    public var mode: Mode
    public var mouseSpeed: Double

    public init(region: CGRect = CGRect(x: 0, y: 0, width: 1, height: 1),
                keepProportions: Bool = true, display: Display = .main, rotation: Rotation = .none,
                mode: Mode = .pen, mouseSpeed: Double = TabletArea.defaultMouseSpeed) {
        self.region = Self.clamp(region)
        self.keepProportions = keepProportions
        self.display = display
        self.rotation = rotation
        self.mode = mode
        self.mouseSpeed = mouseSpeed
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
    private enum CodingKeys: String, CodingKey {
        case region, keepProportions, display, rotation, mode, mouseSpeed
        /// Read-only: files saved before rotation stored a left-handed flag (= 180°).
        case leftHanded
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            region: try c.decode(CGRect.self, forKey: .region),
            keepProportions: try c.decode(Bool.self, forKey: .keepProportions),
            display: try c.decode(Display.self, forKey: .display),
            rotation: try c.decodeIfPresent(Rotation.self, forKey: .rotation)
                ?? (try c.decodeIfPresent(Bool.self, forKey: .leftHanded) == true ? .degrees180 : .none),
            // Absent in files saved before mouse mode existed.
            mode: try c.decodeIfPresent(Mode.self, forKey: .mode) ?? .pen,
            mouseSpeed: try c.decodeIfPresent(Double.self, forKey: .mouseSpeed) ?? TabletArea.defaultMouseSpeed
        )
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(region, forKey: .region)
        try c.encode(keepProportions, forKey: .keepProportions)
        try c.encode(display, forKey: .display)
        try c.encode(rotation, forKey: .rotation)
        try c.encode(mode, forKey: .mode)
        try c.encode(mouseSpeed, forKey: .mouseSpeed)
    }
}

public typealias TabletAreaStore = JSONStore<TabletArea>

extension JSONStore where Value == TabletArea {
    /// `~/Library/Application Support/Nib/area.json`
    public static var standard: TabletAreaStore { .standard("area.json", defaultValue: .default) }
}
