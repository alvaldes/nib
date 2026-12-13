import CoreGraphics

public enum PenButton: Hashable, Sendable {
    case button1
    case button2
}

/// A pointer action derived from tablet reports, independent of how it is posted.
public enum PointerAction: Equatable, Sendable {
    case proximity(entering: Bool)
    /// Pressure is normalized to 0...1.
    case move(CGPoint, pressure: Double, dragging: Bool)
    case tipDown(CGPoint, pressure: Double)
    case tipUp(CGPoint)
    case buttonDown(PenButton, CGPoint)
    case buttonUp(PenButton, CGPoint)
    case auxKeyDown(Int)
    case auxKeyUp(Int)
}

/// Turns the stream of tablet reports into pointer actions, emitting
/// transitions (proximity, tip, buttons, keys) exactly once.
public struct PenEventPlanner {
    public var mapper: AreaMapper
    /// Displays the cursor may move on in mouse mode.
    public var displays: [CGRect] = []
    /// Current system cursor position; mouse mode starts from it when the pen arrives.
    public var cursorLocation: () -> CGPoint = { .zero }
    private var relative = RelativeMotion()
    public var pressureCurve = PressureCurve.default
    /// Raw pen pressure (0...1) of the last pen report, before the curve.
    public private(set) var lastRawPressure = 0.0
    private var inRange = false
    private var tip = false
    private var button1 = false
    private var button2 = false
    private var lastPoint = CGPoint.zero
    private var pressedKey: Int?

    public init(mapper: AreaMapper) {
        self.mapper = mapper
    }

    public mutating func handle(_ report: TabletReport) -> [PointerAction] {
        switch report {
        case .pen(let state): return handlePen(state)
        case .outOfRange: return handleOutOfRange()
        case .auxKey(let key): return handleAuxKey(key)
        }
    }

    private mutating func handlePen(_ state: PenState) -> [PointerAction] {
        var actions: [PointerAction] = []
        if !inRange {
            inRange = true
            actions.append(.proximity(entering: true))
        }

        let point = position(for: state, entering: actions.contains(.proximity(entering: true)))
        let raw = min(Double(state.pressure) / Double(TabletID.maxPressure), 1)
        let pressure = pressureCurve.apply(raw)
        // A threshold also filters the hardware tip, so light touches do not click.
        let newTip = state.tip && (pressureCurve.threshold == 0 || raw > pressureCurve.threshold)
        lastRawPressure = raw
        lastPoint = point

        switch (tip, newTip) {
        case (false, true): actions.append(.tipDown(point, pressure: pressure))
        case (true, false): actions.append(.tipUp(point))
        default: actions.append(.move(point, pressure: pressure, dragging: newTip))
        }
        tip = newTip

        actions += transition(.button1, from: &button1, to: state.button1, at: point)
        actions += transition(.button2, from: &button2, to: state.button2, at: point)
        return actions
    }

    private mutating func position(for state: PenState, entering: Bool) -> CGPoint {
        guard mapper.mode == .mouse else { return mapper.map(x: state.x, y: state.y) }
        if entering { relative.begin(at: cursorLocation()) }
        relative.pointsPerMillimeter = mapper.mouseSpeed
        return relative.move(to: mapper.tabletPoint(x: state.x, y: state.y), displays: displays)
    }

    private mutating func handleOutOfRange() -> [PointerAction] {
        guard inRange else { return [] }
        var actions: [PointerAction] = []
        if tip { actions.append(.tipUp(lastPoint)) }
        actions += transition(.button1, from: &button1, to: false, at: lastPoint)
        actions += transition(.button2, from: &button2, to: false, at: lastPoint)
        actions.append(.proximity(entering: false))
        tip = false
        inRange = false
        return actions
    }

    private mutating func handleAuxKey(_ key: Int?) -> [PointerAction] {
        guard key != pressedKey else { return [] }
        var actions: [PointerAction] = []
        if let previous = pressedKey { actions.append(.auxKeyUp(previous)) }
        if let key { actions.append(.auxKeyDown(key)) }
        pressedKey = key
        return actions
    }

    private func transition(_ button: PenButton, from current: inout Bool, to next: Bool, at point: CGPoint) -> [PointerAction] {
        guard current != next else { return [] }
        current = next
        return [next ? .buttonDown(button, point) : .buttonUp(button, point)]
    }
}
