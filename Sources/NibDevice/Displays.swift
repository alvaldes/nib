import AppKit
import CoreGraphics
import NibCore

/// A connected display as offered in Settings.
public struct DisplayInfo: Identifiable, Hashable, Sendable {
    public let uuid: String
    public let name: String
    /// Global display coordinates (origin at the top-left of the main display).
    public let bounds: CGRect
    public let isMain: Bool

    public var id: String { uuid }
}

public enum Displays {
    @MainActor
    public static func connected() -> [DisplayInfo] {
        let names = Dictionary(NSScreen.screens.compactMap { screen -> (CGDirectDisplayID, String)? in
            guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else { return nil }
            return (CGDirectDisplayID(number.uint32Value), screen.localizedName)
        }, uniquingKeysWith: { first, _ in first })

        return activeDisplayIDs().compactMap { id in
            guard let uuid = uuid(of: id) else { return nil }
            return DisplayInfo(uuid: uuid, name: names[id] ?? "Display \(id)",
                               bounds: CGDisplayBounds(id), isMain: CGDisplayIsMain(id) != 0)
        }
    }

    /// Bounds for the configured target; a disconnected display falls back to the main one.
    @MainActor
    public static func bounds(for target: TabletArea.Display) -> CGRect {
        switch target {
        case .main:
            return CGDisplayBounds(CGMainDisplayID())
        case .allDisplays:
            return allBounds().reduce(CGRect.null) { $0.union($1) }
        case .specific(let uuid, _):
            return connected().first { $0.uuid == uuid }?.bounds ?? CGDisplayBounds(CGMainDisplayID())
        }
    }

    /// Bounds of every active display, in global coordinates.
    public static func allBounds() -> [CGRect] {
        activeDisplayIDs().map(CGDisplayBounds)
    }

    private static func activeDisplayIDs() -> [CGDirectDisplayID] {
        var count: UInt32 = 0
        guard CGGetActiveDisplayList(0, nil, &count) == .success, count > 0 else { return [] }
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
        guard CGGetActiveDisplayList(count, &ids, &count) == .success else { return [] }
        return Array(ids.prefix(Int(count)))
    }

    private static func uuid(of id: CGDirectDisplayID) -> String? {
        guard let uuid = CGDisplayCreateUUIDFromDisplayID(id)?.takeRetainedValue() else { return nil }
        return CFUUIDCreateString(nil, uuid) as String
    }
}
