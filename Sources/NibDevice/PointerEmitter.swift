import AppKit
import CoreGraphics
import NibCore

/// Posts pointer actions as native macOS tablet events (pressure-aware mouse events
/// with the tablet-point subtype, plus tablet proximity events), and performs the
/// configured binding for pen buttons and express keys.
public final class PointerEmitter {
    public var buttonMap: ButtonMap
    /// When set (all displays mode), points are kept on a real display and the cursor
    /// is warped between displays, which posted events alone cannot cross unless the
    /// displays share an edge.
    public var displays: [CGRect] = [] {
        didSet { currentDisplay = nil }
    }
    private var currentDisplay: Int?
    private var latch = BindingLatch()
    /// Controls currently held with a scroll binding.
    private var scrollHolds = 0
    private var pan = PanTracker()
    private var scrollRemainder = CGVector.zero
    /// A tip press that started while scrolling; its release must not click either.
    private var tipSuppressed = false

    private let source = CGEventSource(stateID: .hidSystemState)
    private let deviceID: Int64 = 1
    private var heldMouseButtons: Set<ButtonMap.MouseButton> = []
    private var lastPoint = CGPoint.zero
    private var lastDown: (time: TimeInterval, point: CGPoint, count: Int64)?

    public init(buttonMap: ButtonMap) {
        self.buttonMap = buttonMap
        // Warping would otherwise suppress events for 0.25 s.
        source?.localEventsSuppressionInterval = 0
    }

    /// Whether this process may post events (Accessibility / "post event" permission).
    public static func hasPostEventAccess(prompt: Bool) -> Bool {
        prompt ? CGRequestPostEventAccess() : CGPreflightPostEventAccess()
    }

    public func post(_ action: PointerAction) {
        switch action {
        case .proximity(let entering):
            postProximity(entering: entering)
        case .move(let point, let pressure, let dragging):
            if scrollHolds > 0 { scroll(to: point); return }
            lastPoint = point
            postMouse(dragType(dragging: dragging), at: point, pressure: pressure)
        case .tipDown(let point, let pressure):
            if scrollHolds > 0 { tipSuppressed = true; return }
            lastPoint = point
            postMouse(.leftMouseDown, at: point, pressure: pressure, clickState: nextClickState(at: point))
        case .tipUp(let point):
            if tipSuppressed { tipSuppressed = false; return }
            postMouse(.leftMouseUp, at: point, pressure: 0, clickState: lastDown?.count ?? 1)
        case .buttonDown(let button, let point):
            press(.pen(button), at: point)
        case .buttonUp(let button, let point):
            release(.pen(button), at: point)
        case .auxKeyDown(let key):
            press(.expressKey(key), at: lastPoint)
        case .auxKeyUp(let key):
            release(.expressKey(key), at: lastPoint)
        }
    }

    // MARK: - Bindings

    private func press(_ control: TabletControl, at point: CGPoint) {
        let binding = buttonMap.binding(for: control)
        latch.press(control, binding: binding)
        perform(binding, down: true, at: point)
    }

    /// Releases what was pressed, even if the map changed while it was held.
    private func release(_ control: TabletControl, at point: CGPoint) {
        perform(latch.release(control, current: buttonMap.binding(for: control)), down: false, at: point)
    }

    private func perform(_ binding: ButtonMap.Binding, down: Bool, at point: CGPoint) {
        switch binding {
        case .none:
            break
        case .mouse(let button):
            if down { heldMouseButtons.insert(button) } else { heldMouseButtons.remove(button) }
            postMouse(mouseType(button, down: down), at: point, pressure: 0, button: button)
        case .shortcut(let shortcut):
            postKey(shortcut, down: down)
        case .scroll:
            scrollHolds = max(0, scrollHolds + (down ? 1 : -1))
            pan.reset()
            scrollRemainder = .zero
        }
    }

    private func mouseType(_ button: ButtonMap.MouseButton, down: Bool) -> CGEventType {
        switch button {
        case .left: down ? .leftMouseDown : .leftMouseUp
        case .right: down ? .rightMouseDown : .rightMouseUp
        case .middle: down ? .otherMouseDown : .otherMouseUp
        }
    }

    private func postKey(_ shortcut: KeyShortcut, down: Bool) {
        guard let event = CGEvent(keyboardEventSource: source, virtualKey: shortcut.keyCode, keyDown: down) else { return }
        var flags: CGEventFlags = []
        if shortcut.modifiers.contains(.command) { flags.insert(.maskCommand) }
        if shortcut.modifiers.contains(.shift) { flags.insert(.maskShift) }
        if shortcut.modifiers.contains(.option) { flags.insert(.maskAlternate) }
        if shortcut.modifiers.contains(.control) { flags.insert(.maskControl) }
        event.flags = flags
        event.post(tap: .cghidEventTap)
    }

    // MARK: - Scroll

    /// Scrolls by the pen's movement, so the content follows the pen like a grabbed page.
    /// The pointer stays where scrolling started.
    private func scroll(to point: CGPoint) {
        let delta = pan.delta(to: point)
        let speed = buttonMap.scrollSpeed
        let dx = delta.dx * speed + scrollRemainder.dx
        let dy = delta.dy * speed + scrollRemainder.dy
        let wheelX = Int32(dx.rounded(.towardZero))
        let wheelY = Int32(dy.rounded(.towardZero))
        scrollRemainder = CGVector(dx: dx - CGFloat(wheelX), dy: dy - CGFloat(wheelY))
        guard wheelX != 0 || wheelY != 0,
              let event = CGEvent(scrollWheelEvent2Source: source, units: .pixel, wheelCount: 2,
                                  wheel1: wheelY, wheel2: wheelX, wheel3: 0) else { return }
        event.location = place(lastPoint)
        event.post(tap: .cghidEventTap)
    }

    // MARK: - Pointer

    private func dragType(dragging: Bool) -> CGEventType {
        if dragging || heldMouseButtons.contains(.left) { return .leftMouseDragged }
        if heldMouseButtons.contains(.right) { return .rightMouseDragged }
        if heldMouseButtons.contains(.middle) { return .otherMouseDragged }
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
                           clickState: Int64 = 1, button: ButtonMap.MouseButton = .left) {
        let mouseButton: CGMouseButton = switch button {
        case .left: .left
        case .right: .right
        case .middle: .center
        }
        guard let event = CGEvent(mouseEventSource: source, mouseType: type,
                                  mouseCursorPosition: place(point), mouseButton: mouseButton) else { return }
        event.setIntegerValueField(.mouseEventSubtype, value: 1) // kCGEventMouseSubtypeTabletPoint
        event.setIntegerValueField(.mouseEventClickState, value: clickState)
        event.setDoubleValueField(.mouseEventPressure, value: pressure)
        event.setDoubleValueField(.tabletEventPointPressure, value: pressure)
        event.setIntegerValueField(.tabletEventDeviceID, value: deviceID)
        event.post(tap: .cghidEventTap)
    }

    private func place(_ point: CGPoint) -> CGPoint {
        guard let snapped = DisplaySnap.snap(point, to: displays) else { return point }
        if snapped.display != currentDisplay {
            CGWarpMouseCursorPosition(snapped.point)
            currentDisplay = snapped.display
        }
        return snapped.point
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
