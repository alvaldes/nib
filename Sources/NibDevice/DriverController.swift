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

    /// Bindings for apps without a profile ("All Apps").
    public var buttonMap: ButtonMap {
        didSet {
            refreshButtonMap()
            try? store.save(buttonMap)
        }
    }

    /// Per-app bindings, used while that app is frontmost.
    public var profiles: [AppProfile] {
        didSet {
            refreshButtonMap()
            try? profileStore.save(profiles)
        }
    }

    /// The frontmost app, as seen when choosing bindings.
    public private(set) var frontmostApp: (bundleID: String, name: String)?

    /// The profile in use right now, or nil when the default map applies.
    public var activeProfile: AppProfile? {
        guard let bundleID = frontmostApp?.bundleID else { return nil }
        return profiles.first { $0.bundleID == bundleID }
    }

    public var pressureCurve: PressureCurve {
        didSet {
            planner.pressureCurve = pressureCurve
            try? curveStore.save(pressureCurve)
        }
    }

    /// Keeps taps as clicks by holding the pointer still while the tip settles.
    public var clickFilter: ClickFilter {
        didSet {
            planner.clickFilter = clickFilter
            try? clickStore.save(clickFilter)
        }
    }

    public var area: TabletArea {
        didSet {
            refreshMapper()
            try? areaStore.save(area)
        }
    }

    /// Raw pen pressure (0...1) while the pen touches, for the curve preview.
    public private(set) var livePressure = 0.0
    /// Pen position in normalized tablet coordinates while in range, for the area preview.
    public private(set) var livePosition: CGPoint?
    /// Express key held right now (1...5), so Settings can show which key is which.
    public private(set) var pressedExpressKey: Int?
    /// Pen buttons held right now.
    public private(set) var pressedPenButtons: Set<PenButton> = []

    private let store: ButtonMapStore
    private let curveStore: PressureCurveStore
    private let areaStore: TabletAreaStore
    private let clickStore: ClickFilterStore
    private let profileStore: AppProfileStore
    private let emitter: PointerEmitter
    private var planner: PenEventPlanner
    @ObservationIgnored private var tablet: TabletDevice?
    @ObservationIgnored private var screenObserver: NSObjectProtocol?
    @ObservationIgnored private var appObserver: NSObjectProtocol?

    public init(store: ButtonMapStore = .standard, curveStore: PressureCurveStore = .standard,
                areaStore: TabletAreaStore = .standard, profileStore: AppProfileStore = .standard,
                clickStore: ClickFilterStore = .standard) {
        let map = store.load()
        let curve = curveStore.load()
        let area = areaStore.load()
        self.store = store
        self.curveStore = curveStore
        self.areaStore = areaStore
        self.profileStore = profileStore
        self.clickStore = clickStore
        self.clickFilter = clickStore.load()
        self.profiles = profileStore.load()
        self.buttonMap = map
        self.pressureCurve = curve
        self.area = area
        self.emitter = PointerEmitter(buttonMap: map)
        self.planner = PenEventPlanner(mapper: Self.mapper(for: area))
        self.planner.pressureCurve = curve
        self.planner.cursorLocation = { CGEvent(source: nil)?.location ?? .zero }
        self.planner.clickFilter = clickFilter
        refreshMapper()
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
            MainActor.assumeIsolated { self?.refreshMapper() }
        }

        updateFrontmostApp(NSWorkspace.shared.frontmostApplication)
        appObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] notification in
            let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            let bundleID = app?.bundleIdentifier
            let name = app?.localizedName
            MainActor.assumeIsolated { self?.updateFrontmostApp(bundleID: bundleID, name: name) }
        }
    }

    private func updateFrontmostApp(_ app: NSRunningApplication?) {
        updateFrontmostApp(bundleID: app?.bundleIdentifier, name: app?.localizedName)
    }

    private func updateFrontmostApp(bundleID: String?, name: String?) {
        // Nib's own Settings window must not switch the map away from the app being drawn in.
        if let bundleID, bundleID == Bundle.main.bundleIdentifier { return }
        frontmostApp = bundleID.map { ($0, name ?? $0) }
        refreshButtonMap()
    }

    private func refreshButtonMap() {
        emitter.buttonMap = AppProfile.buttonMap(for: frontmostApp?.bundleID, profiles: profiles, default: buttonMap)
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
        updateLivePosition(report)
        updatePressedControls(report)
    }

    private func updatePressedControls(_ report: TabletReport) {
        switch report {
        case .pen(let state):
            var buttons: Set<PenButton> = []
            if state.button1 { buttons.insert(.button1) }
            if state.button2 { buttons.insert(.button2) }
            if buttons != pressedPenButtons { pressedPenButtons = buttons }
        case .outOfRange:
            if !pressedPenButtons.isEmpty { pressedPenButtons = [] }
        case .auxKey(let key):
            if key != pressedExpressKey { pressedExpressKey = key }
        }
    }

    private func updateLivePosition(_ report: TabletReport) {
        switch report {
        case .pen(let state):
            let position = planner.mapper.normalizedPosition(x: state.x, y: state.y)
            if let current = livePosition, hypot(position.x - current.x, position.y - current.y) < 0.004 { return }
            livePosition = position
        case .outOfRange:
            if livePosition != nil { livePosition = nil }
        case .auxKey:
            break
        }
    }

    private func refreshMapper() {
        planner.mapper = Self.mapper(for: area)
        emitter.displays = area.display == .allDisplays ? Displays.allBounds() : [Displays.bounds(for: area.display)]
        planner.displays = emitter.displays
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

    private static func mapper(for area: TabletArea) -> AreaMapper {
        AreaMapper(display: Displays.bounds(for: area.display), area: area)
    }
}
