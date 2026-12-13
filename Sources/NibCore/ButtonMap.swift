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
public enum TabletControl: Equatable, Sendable {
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
    }

    public static let expressKeyCount = 5

    public var penButton1: Binding
    public var penButton2: Binding
    /// Bindings for express keys 1...5, in order.
    public var expressKeys: [Binding]

    public init(penButton1: Binding, penButton2: Binding, expressKeys: [Binding]) {
        self.penButton1 = penButton1
        self.penButton2 = penButton2
        self.expressKeys = expressKeys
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

/// Persists the button map as JSON; a missing or unreadable file yields the defaults.
public struct ButtonMapStore: Sendable {
    public let url: URL

    public init(url: URL) {
        self.url = url
    }

    /// `~/Library/Application Support/Nib/bindings.json`
    public static var standard: ButtonMapStore {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return ButtonMapStore(url: support.appendingPathComponent("Nib/bindings.json"))
    }

    public func load() -> ButtonMap {
        guard let data = try? Data(contentsOf: url),
              let map = try? JSONDecoder().decode(ButtonMap.self, from: data) else { return .default }
        return map
    }

    public func save(_ map: ButtonMap) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(map).write(to: url, options: .atomic)
    }
}
