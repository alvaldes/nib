import AppKit
import CoreGraphics
import NibCore

/// Posts pointer actions as native macOS tablet events (pressure-aware mouse events
/// with the tablet-point subtype, plus tablet proximity events).
public final class PointerEmitter {
    private let source = CGEventSource(stateID: .hidSystemState)
    private let deviceID: Int64 = 1
    private var heldButtons: Set<PenButton> = []
    private var lastDown: (time: TimeInterval, point: CGPoint, count: Int64)?

    public var onAuxKey: (Int, Bool) -> Void = { _, _ in }

    public init() {}

    /// Whether this process may post events (Accessibility / "post event" permission).
    public static func hasPostEventAccess(prompt: Bool) -> Bool {
        prompt ? CGRequestPostEventAccess() : CGPreflightPostEventAccess()
    }

    public func post(_ action: PointerAction) {
        switch action {
        case .proximity(let entering):
            postProximity(entering: entering)
        case .move(let point, let pressure, let dragging):
            postMouse(dragType(dragging: dragging), at: point, pressure: pressure)
        case .tipDown(let point, let pressure):
            postMouse(.leftMouseDown, at: point, pressure: pressure, clickState: nextClickState(at: point))
        case .tipUp(let point):
            postMouse(.leftMouseUp, at: point, pressure: 0, clickState: lastDown?.count ?? 1)
        case .buttonDown(let button, let point):
            heldButtons.insert(button)
            postMouse(button == .button1 ? .rightMouseDown : .otherMouseDown, at: point, pressure: 0, button: button)
        case .buttonUp(let button, let point):
            heldButtons.remove(button)
            postMouse(button == .button1 ? .rightMouseUp : .otherMouseUp, at: point, pressure: 0, button: button)
        case .auxKeyDown(let key):
            onAuxKey(key, true)
        case .auxKeyUp(let key):
            onAuxKey(key, false)
        }
    }

    private func dragType(dragging: Bool) -> CGEventType {
        if dragging { return .leftMouseDragged }
        if heldButtons.contains(.button1) { return .rightMouseDragged }
        if heldButtons.contains(.button2) { return .otherMouseDragged }
        return .mouseMoved
    }

    /// Counts consecutive tip presses so double and triple clicks behave natively.
    private func nextClickState(at point: CGPoint) -> Int64 {
        let now = ProcessInfo.processInfo.systemUptime
        var count: Int64 = 1
        if let last = lastDown,
           now - last.time <= NSEvent.doubleClickInterval,
           hypot(point.x - last.point.x, point.y - last.point.y) <= 4 {
            count = last.count + 1
        }
        lastDown = (now, point, count)
        return count
    }

    private func postMouse(_ type: CGEventType, at point: CGPoint, pressure: Double,
                           clickState: Int64 = 1, button: PenButton? = nil) {
        let mouseButton: CGMouseButton = switch button {
        case .button1: .right
        case .button2: .center
        case nil: .left
        }
        guard let event = CGEvent(mouseEventSource: source, mouseType: type,
                                  mouseCursorPosition: point, mouseButton: mouseButton) else { return }
        event.setIntegerValueField(.mouseEventSubtype, value: 1) // kCGEventMouseSubtypeTabletPoint
        event.setIntegerValueField(.mouseEventClickState, value: clickState)
        event.setDoubleValueField(.mouseEventPressure, value: pressure)
        event.setDoubleValueField(.tabletEventPointPressure, value: pressure)
        event.setIntegerValueField(.tabletEventDeviceID, value: deviceID)
        event.post(tap: .cghidEventTap)
    }

    private func postProximity(entering: Bool) {
        guard let event = CGEvent(source: source) else { return }
        event.type = .tabletProximity
        event.setIntegerValueField(.mouseEventSubtype, value: 2) // kCGEventMouseSubtypeTabletProximity
        event.setIntegerValueField(.tabletProximityEventEnterProximity, value: entering ? 1 : 0)
        event.setIntegerValueField(.tabletProximityEventPointerType, value: 1) // pen
        event.setIntegerValueField(.tabletProximityEventDeviceID, value: deviceID)
        event.setIntegerValueField(.tabletProximityEventSystemTabletID, value: deviceID)
        event.setIntegerValueField(.tabletProximityEventVendorID, value: Int64(TabletID.vendorID))
        // Absolute X/Y, buttons and pressure.
        event.setIntegerValueField(.tabletProximityEventCapabilityMask, value: 0x0002 | 0x0004 | 0x0040 | 0x0400)
        event.post(tap: .cghidEventTap)
    }
}
