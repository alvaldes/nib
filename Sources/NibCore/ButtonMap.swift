import Foundation

/// A keyboard shortcut as a virtual key code plus modifiers.
public struct KeyShortcut: Codable, Equatable, Sendable {
    public struct Modifiers: OptionSet, Codable, Equatable, Sendable {
        public let rawValue: Int
        public init(rawValue: Int) { self.rawValue = rawValue }

        public static let command = Modifiers(rawValue: 1 << 0)
        public static let shift = Modifiers(rawValue: 1 << 1)
        public static let option = Modifiers(rawValue: 1 << 2)
        public static let control = Modifiers(rawValue: 1 << 3)
    }

    /// macOS virtual key code (kVK_*).
    public var keyCode: UInt16
    public var modifiers: Modifiers

    public init(keyCode: UInt16, modifiers: Modifiers = []) {
        self.keyCode = keyCode
        self.modifiers = modifiers
    }
}

/// A physical control on the tablet or pen.
public enum TabletControl: Hashable, Sendable {
    case pen(PenButton)
    /// Express key index, 1...5.
    case expressKey(Int)
}

/// What each pen button and express key does.
public struct ButtonMap: Codable, Equatable, Sendable {
    public enum MouseButton: String, Codable, Sendable {
        case left, right, middle
    }

    public enum Binding: Codable, Equatable, Sendable {
        case none
        case mouse(MouseButton)
        case shortcut(KeyShortcut)
        /// While held, pen movement scrolls the content under the pointer.
        case scroll
    }

    public static let expressKeyCount = 5
    public static let scrollSpeedRange: ClosedRange<Double> = 0.05...2
    public static let defaultScrollSpeed = 0.25

    public var penButton1: Binding
    public var penButton2: Binding
    /// Bindings for express keys 1...5, in order.
    public var expressKeys: [Binding]
    /// Multiplier for controls bound to scroll.
    public var scrollSpeed: Double = ButtonMap.defaultScrollSpeed {
        didSet { scrollSpeed = scrollSpeed.clamped(to: Self.scrollSpeedRange) }
    }

    public init(penButton1: Binding, penButton2: Binding, expressKeys: [Binding], scrollSpeed: Double = ButtonMap.defaultScrollSpeed) {
        self.penButton1 = penButton1
        self.penButton2 = penButton2
        self.expressKeys = expressKeys
        self.scrollSpeed = scrollSpeed.clamped(to: Self.scrollSpeedRange)
    }

    private enum CodingKeys: String, CodingKey { case penButton1, penButton2, expressKeys, scrollSpeed }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            penButton1: try c.decode(Binding.self, forKey: .penButton1),
            penButton2: try c.decode(Binding.self, forKey: .penButton2),
            expressKeys: try c.decode([Binding].self, forKey: .expressKeys),
            // Absent in files saved before scroll speed existed.
            scrollSpeed: try c.decodeIfPresent(Double.self, forKey: .scrollSpeed) ?? ButtonMap.defaultScrollSpeed
        )
    }

    public static let `default` = ButtonMap(
        penButton1: .mouse(.right),
        penButton2: .mouse(.middle),
        expressKeys: [
            .shortcut(KeyShortcut(keyCode: 0x06, modifiers: .command)),           // ⌘Z undo
            .shortcut(KeyShortcut(keyCode: 0x06, modifiers: [.command, .shift])),  // ⇧⌘Z redo
            .shortcut(KeyShortcut(keyCode: 0x21)),                                 // [ smaller brush
            .shortcut(KeyShortcut(keyCode: 0x1E)),                                 // ] larger brush
            .shortcut(KeyShortcut(keyCode: 0x31)),                                 // space (hold to pan)
        ]
    )

    public func binding(for control: TabletControl) -> Binding {
        switch control {
        case .pen(.button1): penButton1
        case .pen(.button2): penButton2
        case .expressKey(let key): expressKeys.indices.contains(key - 1) ? expressKeys[key - 1] : .none
        }
    }
}

/// Persists a settings value as JSON; a missing or unreadable file yields the default.
public struct JSONStore<Value: Codable & Sendable>: Sendable {
    public let url: URL
    public let defaultValue: Value

    public init(url: URL, defaultValue: Value) {
        self.url = url
        self.defaultValue = defaultValue
    }

    /// `~/Library/Application Support/Nib/<name>`
    public static func standard(_ name: String, defaultValue: Value) -> JSONStore {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return JSONStore(url: support.appendingPathComponent("Nib/\(name)"), defaultValue: defaultValue)
    }

    public func load() -> Value {
        guard let data = try? Data(contentsOf: url),
              let value = try? JSONDecoder().decode(Value.self, from: data) else { return defaultValue }
        return value
    }

    public func save(_ value: Value) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(value).write(to: url, options: .atomic)
    }
}

public typealias ButtonMapStore = JSONStore<ButtonMap>

extension JSONStore where Value == ButtonMap {
    public init(url: URL) {
        self.init(url: url, defaultValue: .default)
    }

    /// `~/Library/Application Support/Nib/bindings.json`
    public static var standard: ButtonMapStore { .standard("bindings.json", defaultValue: .default) }
}

public typealias PressureCurveStore = JSONStore<PressureCurve>

extension JSONStore where Value == PressureCurve {
    /// `~/Library/Application Support/Nib/pressure.json`
    public static var standard: PressureCurveStore { .standard("pressure.json", defaultValue: .default) }
}
