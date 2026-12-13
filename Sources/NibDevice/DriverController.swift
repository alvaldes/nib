import AppKit
import CoreGraphics
import IOKit.hid
import NibCore
import Observation

/// Owns the tablet connection and turns its reports into native events.
/// Shared by the menu bar app and the `nib-driver` command-line tool.
@MainActor
@Observable
public final class DriverController {
    public enum Status: Equatable {
        case waitingForTablet
        case connected
        case paused
        case failed(String)
    }

    public private(set) var status: Status = .waitingForTablet
    public private(set) var isTabletConnected = false

    /// When false, reports are ignored and the tablet does nothing.
    public var isEnabled = true {
        didSet {
            guard isEnabled != oldValue else { return }
            if !isEnabled { releaseEverything() }
            refreshStatus()
        }
    }

    public var buttonMap: ButtonMap {
        didSet {
            emitter.buttonMap = buttonMap
            try? store.save(buttonMap)
        }
    }

    public var pressureCurve: PressureCurve {
        didSet {
            planner.pressureCurve = pressureCurve
            try? curveStore.save(pressureCurve)
        }
    }

    /// Raw pen pressure (0...1) while the pen touches, for the curve preview.
    public private(set) var livePressure = 0.0

    private let store: ButtonMapStore
    private let curveStore: PressureCurveStore
    private let emitter: PointerEmitter
    private var planner: PenEventPlanner
    @ObservationIgnored private var tablet: TabletDevice?
    @ObservationIgnored private var screenObserver: NSObjectProtocol?

    public init(store: ButtonMapStore = .standard, curveStore: PressureCurveStore = .standard) {
        let map = store.load()
        let curve = curveStore.load()
        self.store = store
        self.curveStore = curveStore
        self.buttonMap = map
        self.pressureCurve = curve
        self.emitter = PointerEmitter(buttonMap: map)
        self.planner = PenEventPlanner(mapper: Self.mainDisplayMapper())
        self.planner.pressureCurve = curve
    }

    public func start() {
        guard tablet == nil else { return }
        let tablet = TabletDevice(
            onReport: { [weak self] bytes in MainActor.assumeIsolated { self?.handle(bytes) } },
            onEvent: { [weak self] event in MainActor.assumeIsolated { self?.handle(event) } }
        )
        self.tablet = tablet
        tablet.start()

        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.planner.mapper = Self.mainDisplayMapper() }
        }
    }

    // MARK: - Permissions

    /// Accessibility: required to move the pointer and press keys.
    /// The Accessibility switch in System Settings is reported by `AXIsProcessTrusted`;
    /// `CGPreflightPostEventAccess` alone can stay false while posting already works.
    public static var canPostEvents: Bool { AXIsProcessTrusted() || CGPreflightPostEventAccess() }

    /// Input Monitoring as granted by TCC. The tablet's vendor interface does not
    /// require it, so prefer `canReadTablet` for what the user sees.
    public static var canMonitorInput: Bool {
        IOHIDCheckAccess(kIOHIDRequestTypeListenEvent) == kIOHIDAccessTypeGranted
    }

    /// True when the tablet is actually being read, or TCC grants input access.
    public var canReadTablet: Bool { isTabletConnected || Self.canMonitorInput }

    public static func requestPermissions() {
        if !canPostEvents { _ = CGRequestPostEventAccess() }
        if !canMonitorInput { _ = IOHIDRequestAccess(kIOHIDRequestTypeListenEvent) }
    }

    // MARK: - Private

    private func handle(_ bytes: [UInt8]) {
        guard isEnabled, let report = ReportParser.parse(bytes) else { return }
        for action in planner.handle(report) {
            emitter.post(action)
        }
        updateLivePressure(report)
    }

    /// Throttled so SwiftUI only redraws for visible changes.
    private func updateLivePressure(_ report: TabletReport) {
        let pressure: Double = if case .pen(let state) = report, state.tip { planner.lastRawPressure } else { 0 }
        if abs(pressure - livePressure) >= 0.01 || (pressure == 0 && livePressure != 0) {
            livePressure = pressure
        }
    }

    private func handle(_ event: TabletDevice.Event) {
        switch event {
        case .connected:
            isTabletConnected = true
            refreshStatus()
        case .disconnected:
            releaseEverything()
            isTabletConnected = false
            refreshStatus()
        case .failed(let error):
            isTabletConnected = false
            status = .failed(error.description)
        }
    }

    /// Lifts the tip, buttons and keys so nothing stays pressed.
    private func releaseEverything() {
        for action in planner.handle(.outOfRange) + planner.handle(.auxKey(nil)) {
            emitter.post(action)
        }
    }

    private func refreshStatus() {
        if !isTabletConnected {
            status = .waitingForTablet
        } else {
            status = isEnabled ? .connected : .paused
        }
    }

    private static func mainDisplayMapper() -> AreaMapper {
        AreaMapper(display: CGDisplayBounds(CGMainDisplayID()))
    }
}
