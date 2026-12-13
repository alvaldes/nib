import Foundation
import IOKit
import IOKit.hid
import IOUSBHost
import NibCore

public enum TabletDeviceError: Error, Equatable, CustomStringConvertible {
    case usbDeviceNotFound
    case activationFailed(String)
    case openFailed(UInt32)

    public var description: String {
        switch self {
        case .usbDeviceNotFound: "Tablet USB device not found"
        case .activationFailed(let reason): "Could not switch the tablet to full mode: \(reason)"
        case .openFailed(0xE00002C5): "The tablet is held by another driver. Quit LexieTablet and reconnect the tablet."
        case .openFailed(let code): "Could not open the tablet (0x\(String(code, radix: 16)))"
        }
    }
}

/// Watches for the tablet, switches it to full mode on every connection and
/// delivers its vendor reports on the main run loop.
public final class TabletDevice: @unchecked Sendable {
    public enum Event: Equatable, Sendable {
        case connected
        case disconnected
        case failed(TabletDeviceError)
    }

    public typealias ReportHandler = ([UInt8]) -> Void
    public typealias EventHandler = (Event) -> Void

    /// Common modes, not just the default one: while AppKit tracks the mouse in Nib's own
    /// menus and controls, the main run loop runs in event-tracking mode. If tablet reports
    /// stopped there, the mouse-up that ends the tracking would never be posted.
    private static var runLoopMode: CFString { CFRunLoopMode.commonModes.rawValue }

    private let manager: IOHIDManager
    private var device: IOHIDDevice?
    private let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: TabletID.reportLength)
    private let onReport: ReportHandler
    private let onEvent: EventHandler

    public init(onReport: @escaping ReportHandler, onEvent: @escaping EventHandler) {
        self.onReport = onReport
        self.onEvent = onEvent
        self.manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
    }

    deinit {
        stop()
        buffer.deallocate()
    }

    /// Starts watching; an already connected tablet is reported immediately.
    public func start() {
        IOHIDManagerSetDeviceMatching(manager, [
            kIOHIDVendorIDKey: TabletID.vendorID,
            kIOHIDProductIDKey: TabletID.productID,
            kIOHIDPrimaryUsagePageKey: TabletID.vendorUsagePage,
        ] as CFDictionary)
        let context = Unmanaged.passUnretained(self).toOpaque()
        IOHIDManagerRegisterDeviceMatchingCallback(manager, Self.matchingCallback, context)
        IOHIDManagerRegisterDeviceRemovalCallback(manager, Self.removalCallback, context)
        IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetMain(), Self.runLoopMode)
    }

    public func stop() {
        IOHIDManagerUnscheduleFromRunLoop(manager, CFRunLoopGetMain(), Self.runLoopMode)
        if let device {
            IOHIDDeviceUnscheduleFromRunLoop(device, CFRunLoopGetMain(), Self.runLoopMode)
            IOHIDDeviceClose(device, IOOptionBits(kIOHIDOptionsTypeNone))
        }
        device = nil
    }

    /// Requests the initialization string descriptors that switch the firmware to full mode.
    /// The mode persists until the tablet loses power.
    public static func activateFullMode() throws {
        let matching = IOServiceMatching("IOUSBHostDevice") as NSMutableDictionary
        matching["idVendor"] = TabletID.vendorID
        matching["idProduct"] = TabletID.productID
        let service = IOServiceGetMatchingService(kIOMainPortDefault, matching)
        guard service != IO_OBJECT_NULL else { throw TabletDeviceError.usbDeviceNotFound }

        do {
            let usb = try IOUSBHostDevice(__ioService: service, options: [], queue: nil, interestHandler: nil)
            defer { usb.destroy() }
            for index in TabletID.initializationStringIndices {
                _ = try usb.__string(with: index, languageID: 0x0409)
            }
        } catch {
            throw TabletDeviceError.activationFailed(error.localizedDescription)
        }
    }

    private func attach(_ device: IOHIDDevice) {
        do {
            try Self.activateFullMode()
        } catch let error as TabletDeviceError {
            onEvent(.failed(error))
            return
        } catch {
            onEvent(.failed(.activationFailed(error.localizedDescription)))
            return
        }

        let result = UInt32(bitPattern: IOHIDDeviceOpen(device, IOOptionBits(kIOHIDOptionsTypeNone)))
        guard result == 0 else {
            onEvent(.failed(.openFailed(result)))
            return
        }
        self.device = device
        IOHIDDeviceRegisterInputReportCallback(
            device, buffer, TabletID.reportLength, Self.inputCallback,
            Unmanaged.passUnretained(self).toOpaque()
        )
        IOHIDDeviceScheduleWithRunLoop(device, CFRunLoopGetMain(), Self.runLoopMode)
        onEvent(.connected)
    }

    private func detach(_ removed: IOHIDDevice) {
        guard let device, CFEqual(device, removed) else { return }
        self.device = nil
        onEvent(.disconnected)
    }

    private static let matchingCallback: IOHIDDeviceCallback = { context, _, _, device in
        guard let context else { return }
        Unmanaged<TabletDevice>.fromOpaque(context).takeUnretainedValue().attach(device)
    }

    private static let removalCallback: IOHIDDeviceCallback = { context, _, _, device in
        guard let context else { return }
        Unmanaged<TabletDevice>.fromOpaque(context).takeUnretainedValue().detach(device)
    }

    private static let inputCallback: IOHIDReportCallback = { context, _, _, _, _, report, length in
        guard let context else { return }
        let tablet = Unmanaged<TabletDevice>.fromOpaque(context).takeUnretainedValue()
        tablet.onReport(Array(UnsafeBufferPointer(start: report, count: length)))
    }
}
