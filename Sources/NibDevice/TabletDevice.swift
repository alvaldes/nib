import Foundation
import IOKit
import IOKit.hid
import IOUSBHost
import NibCore

public enum TabletDeviceError: Error, CustomStringConvertible {
    case usbDeviceNotFound
    case vendorInterfaceNotFound
    case openFailed(UInt32)

    public var description: String {
        switch self {
        case .usbDeviceNotFound: "tablet not connected"
        case .vendorInterfaceNotFound: "tablet vendor interface not found"
        case .openFailed(0xE00002C5): "tablet is held exclusively by another driver (quit LexieTablet)"
        case .openFailed(let code): "cannot open tablet: 0x\(String(code, radix: 16))"
        }
    }
}

/// Switches the tablet to full mode and delivers its vendor reports.
public final class TabletDevice: @unchecked Sendable {
    public typealias ReportHandler = ([UInt8]) -> Void

    private let manager: IOHIDManager
    private var device: IOHIDDevice?
    private let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: TabletID.reportLength)
    private let onReport: ReportHandler

    public init(onReport: @escaping ReportHandler) {
        self.onReport = onReport
        self.manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
    }

    deinit {
        buffer.deallocate()
    }

    /// Requests the initialization string descriptors that switch the firmware to full mode.
    /// The mode persists until the tablet loses power.
    public static func activateFullMode() throws {
        let matching = IOServiceMatching("IOUSBHostDevice") as NSMutableDictionary
        matching["idVendor"] = TabletID.vendorID
        matching["idProduct"] = TabletID.productID
        let service = IOServiceGetMatchingService(kIOMainPortDefault, matching)
        guard service != IO_OBJECT_NULL else { throw TabletDeviceError.usbDeviceNotFound }

        let usb = try IOUSBHostDevice(__ioService: service, options: [], queue: nil, interestHandler: nil)
        defer { usb.destroy() }
        for index in TabletID.initializationStringIndices {
            _ = try? usb.__string(with: index, languageID: 0x0409)
        }
    }

    /// Opens the vendor interface and starts delivering reports on the main run loop.
    public func start() throws {
        IOHIDManagerSetDeviceMatching(manager, [
            kIOHIDVendorIDKey: TabletID.vendorID,
            kIOHIDProductIDKey: TabletID.productID,
            kIOHIDPrimaryUsagePageKey: TabletID.vendorUsagePage,
        ] as CFDictionary)
        let devices = (IOHIDManagerCopyDevices(manager) as? Set<IOHIDDevice>) ?? []
        guard let device = devices.first else { throw TabletDeviceError.vendorInterfaceNotFound }

        let result = UInt32(bitPattern: IOHIDDeviceOpen(device, IOOptionBits(kIOHIDOptionsTypeNone)))
        guard result == 0 else { throw TabletDeviceError.openFailed(result) }

        self.device = device
        IOHIDDeviceRegisterInputReportCallback(
            device, buffer, TabletID.reportLength, Self.inputCallback,
            Unmanaged.passUnretained(self).toOpaque()
        )
        IOHIDDeviceScheduleWithRunLoop(device, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
    }

    private static let inputCallback: IOHIDReportCallback = { context, _, _, _, _, report, length in
        guard let context else { return }
        let tablet = Unmanaged<TabletDevice>.fromOpaque(context).takeUnretainedValue()
        tablet.onReport(Array(UnsafeBufferPointer(start: report, count: length)))
    }
}
