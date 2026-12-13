// nib-probe: activates the tablet's full mode and dumps every raw HID input report.
import CoreGraphics
import Foundation
import IOKit
import IOKit.hid
import IOUSBHost
import NibCore

func hex(_ bytes: UnsafeBufferPointer<UInt8>) -> String {
    bytes.map { String(format: "%02x", $0) }.joined(separator: " ")
}

// MARK: - Click test

/// Posts one left click where the cursor is, adding tablet fields step by step, to find
/// which field some system UI rejects. Variants: plain, pressure, subtype, full.
func clickTest(_ variant: String) -> Never {
    let variants = ["plain", "pressure", "subtype", "full"]
    guard variants.contains(variant) else {
        print("usage: nib-probe --click <\(variants.joined(separator: "|"))>")
        exit(2)
    }
    print("click(\(variant)): put the pointer on the target with the trackpad; clicking in 3 s…")
    sleep(3)
    let source = CGEventSource(stateID: .hidSystemState)
    let location = CGEvent(source: nil)?.location ?? .zero
    for (type, pressure) in [(CGEventType.leftMouseDown, 0.5), (.leftMouseUp, 0.0)] {
        guard let event = CGEvent(mouseEventSource: source, mouseType: type,
                                  mouseCursorPosition: location, mouseButton: .left) else { continue }
        event.setIntegerValueField(.mouseEventClickState, value: 1)
        if variant != "plain" {
            event.setDoubleValueField(.mouseEventPressure, value: pressure)
        }
        if variant == "subtype" || variant == "full" {
            event.setIntegerValueField(.mouseEventSubtype, value: 1) // tablet point
        }
        if variant == "full" {
            event.setDoubleValueField(.tabletEventPointPressure, value: pressure)
            event.setIntegerValueField(.tabletEventDeviceID, value: 1)
        }
        event.post(tap: .cghidEventTap)
        usleep(80_000)
    }
    print("click(\(variant)): posted at \(Int(location.x)),\(Int(location.y))")
    exit(0)
}

// MARK: - Activation

func findUSBService() -> io_service_t {
    let matching = IOServiceMatching("IOUSBHostDevice") as NSMutableDictionary
    matching["idVendor"] = TabletID.vendorID
    matching["idProduct"] = TabletID.productID

    return IOServiceGetMatchingService(kIOMainPortDefault, matching)
}

/// Re-enumerates the device, the software equivalent of unplugging it.
func resetDevice() {
    let service = findUSBService()
    guard service != IO_OBJECT_NULL else {
        print("reset: USB device not found")
        return
    }
    do {
        let device = try IOUSBHostDevice(__ioService: service, options: [], queue: nil, interestHandler: nil)
        try device.reset()
        print("reset: device re-enumerated, waiting for it to come back")
    } catch {
        print("reset: failed: \(error)")
    }
    Thread.sleep(forTimeInterval: 3)
}

func activate() {
    let service = findUSBService()
    guard service != IO_OBJECT_NULL else {
        print("activate: USB device not found")
        return
    }
    do {
        let device = try IOUSBHostDevice(__ioService: service, options: [], queue: nil, interestHandler: nil)
        defer { device.destroy() }
        for index in TabletID.initializationStringIndices {
            do {
                let value = try device.__string(with: index, languageID: 0x0409)
                let scalars = value.unicodeScalars.map { String(format: "%04x", $0.value) }.joined(separator: " ")
                print("activate: string[\(index)] = \(value.debugDescription) [\(scalars)]")
            } catch {
                print("activate: string[\(index)] failed: \(error)")
            }
        }
    } catch {
        print("activate: cannot open USB device: \(error)")
    }
}

// MARK: - HID dump

final class Probe: @unchecked Sendable {
    let label: String
    let buffer: UnsafeMutablePointer<UInt8>
    let size: Int

    init(label: String, size: Int) {
        self.label = label
        self.size = size
        self.buffer = .allocate(capacity: size)
    }
}

nonisolated(unsafe) let inputCallback: IOHIDReportCallback = { context, _, _, _, reportID, report, length in
    guard let context else { return }
    let probe = Unmanaged<Probe>.fromOpaque(context).takeUnretainedValue()
    let bytes = UnsafeBufferPointer(start: report, count: length)
    let stamp = String(format: "%.3f", Date().timeIntervalSince1970.truncatingRemainder(dividingBy: 1000))
    print("\(stamp) [\(probe.label)] id=\(reportID) len=\(length): \(hex(bytes))")
}

/// Keeps the manager and devices alive: if they are released, their input callbacks silently stop.
nonisolated(unsafe) var retainedHIDObjects: [AnyObject] = []

func intProperty(_ device: IOHIDDevice, _ key: String) -> Int {
    (IOHIDDeviceGetProperty(device, key as CFString) as? NSNumber)?.intValue ?? 0
}

func startDump() {
    let manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
    var matches: [[String: Int]] = [[
        kIOHIDVendorIDKey: TabletID.vendorID,
        kIOHIDProductIDKey: TabletID.productID,
    ]]
    if listenToControlMouse {
        // Any generic mouse, as a known-good input source to validate the listener itself.
        matches.append([kIOHIDPrimaryUsagePageKey: 0x01, kIOHIDPrimaryUsageKey: 0x02])
    }
    IOHIDManagerSetDeviceMatchingMultiple(manager, matches as CFArray)
    let devices = (IOHIDManagerCopyDevices(manager) as? Set<IOHIDDevice>) ?? []
    retainedHIDObjects.append(manager)
    retainedHIDObjects.append(contentsOf: Array(devices) as [AnyObject])
    var opened = 0
    for device in devices {
        let page = intProperty(device, kIOHIDPrimaryUsagePageKey)
        let usage = intProperty(device, kIOHIDPrimaryUsageKey)
        let size = max(intProperty(device, kIOHIDMaxInputReportSizeKey), 1)
        let product = (IOHIDDeviceGetProperty(device, kIOHIDProductKey as CFString) as? String) ?? "?"
        let label = String(format: "%@ %04x:%02x", product, page, usage)
        let result = UInt32(bitPattern: IOHIDDeviceOpen(device, IOOptionBits(kIOHIDOptionsTypeNone)))
        guard result == 0 else {
            print("hid: interface \(label) open failed 0x\(String(result, radix: 16))")
            continue
        }
        opened += 1
        if sendVsonInit {
            // Same command LexieTablet sends in didConnectDevice: feature report ID 2, bytes 02 10 01.
            var command: [UInt8] = [0x02, 0x10, 0x01]
            let result = UInt32(bitPattern: IOHIDDeviceSetReport(device, kIOHIDReportTypeFeature, 2, &command, command.count))
            print("hid: interface \(label) vson init -> 0x\(String(result, radix: 16))")
        }
        print("hid: interface \(label) maxInput=\(size) opened")
        let probe = Probe(label: label, size: size)
        IOHIDDeviceRegisterInputReportCallback(
            device, probe.buffer, size, inputCallback,
            Unmanaged.passRetained(probe).toOpaque()
        )
        IOHIDDeviceScheduleWithRunLoop(device, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
    }
    guard opened > 0 else {
        print("hid: no interface could be opened")
        exit(1)
    }
    print("hid: listening — move the pen, press its buttons and the tablet keys. Ctrl-C to stop.")
}

setvbuf(stdout, nil, _IOLBF, 0)
if let index = CommandLine.arguments.firstIndex(of: "--click") {
    let variant = CommandLine.arguments.indices.contains(index + 1) ? CommandLine.arguments[index + 1] : ""
    clickTest(variant)
}
if CommandLine.arguments.contains("--reset") { resetDevice() }
let listenToControlMouse = CommandLine.arguments.contains("--control")
let sendVsonInit = CommandLine.arguments.contains("--vson")
let skipActivation = CommandLine.arguments.contains("--no-activate")
if !skipActivation { activate() }
startDump()
CFRunLoopRun()
