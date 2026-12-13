import Foundation

/// Button and key bindings used while a specific app is frontmost.
public struct AppProfile: Codable, Equatable, Identifiable, Sendable {
    public var bundleID: String
    public var name: String
    public var buttonMap: ButtonMap

    public var id: String { bundleID }

    public init(bundleID: String, name: String, buttonMap: ButtonMap) {
        self.bundleID = bundleID
        self.name = name
        self.buttonMap = buttonMap
    }

    /// The map for the frontmost app: its profile if it has one, else the default.
    public static func buttonMap(for bundleID: String?, profiles: [AppProfile], default defaultMap: ButtonMap) -> ButtonMap {
        guard let bundleID else { return defaultMap }
        return profiles.first { $0.bundleID == bundleID }?.buttonMap ?? defaultMap
    }
}

public typealias AppProfileStore = JSONStore<[AppProfile]>

extension JSONStore where Value == [AppProfile] {
    /// `~/Library/Application Support/Nib/profiles.json`
    public static var standard: AppProfileStore { .standard("profiles.json", defaultValue: []) }
}

/// Remembers the binding performed when a control was pressed, so its release
/// performs the same binding even if the active map changed in between
/// (e.g. switching apps while a key is held).
public struct BindingLatch: Sendable {
    private var held: [TabletControl: ButtonMap.Binding] = [:]

    public init() {}

    public mutating func press(_ control: TabletControl, binding: ButtonMap.Binding) {
        held[control] = binding
    }

    public mutating func release(_ control: TabletControl, current: ButtonMap.Binding) -> ButtonMap.Binding {
        held.removeValue(forKey: control) ?? current
    }
}
