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

    private let store: ButtonMapStore
    private let emitter: PointerEmitter
    private var planner: PenEventPlanner
    @ObservationIgnored private var tablet: TabletDevice?
    @ObservationIgnored private var screenObserver: NSObjectProtocol?

    public init(store: ButtonMapStore = .standard) {
        let map = store.load()
        self.store = store
        self.buttonMap = map
        self.emitter = PointerEmitter(buttonMap: map)
        self.planner = PenEventPlanner(mapper: Self.mainDisplayMapper())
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

    /// Accessibility ("post events"): required to move the pointer and press keys.
    public static var canPostEvents: Bool { CGPreflightPostEventAccess() }

    /// Input Monitoring: required to read the tablet.
    public static var canMonitorInput: Bool {
        IOHIDCheckAccess(kIOHIDRequestTypeListenEvent) == kIOHIDAccessTypeGranted
    }

    public static func requestPermissions() {
        _ = CGRequestPostEventAccess()
        _ = IOHIDRequestAccess(kIOHIDRequestTypeListenEvent)
    }

    // MARK: - Private

    private func handle(_ bytes: [UInt8]) {
        guard isEnabled, let report = ReportParser.parse(bytes) else { return }
        for action in planner.handle(report) {
            emitter.post(action)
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
