// nib-driver: runs the tablet as a native macOS pen (pressure, buttons, express keys).
import CoreGraphics
import Foundation
import NibCore
import NibDevice

setvbuf(stdout, nil, _IOLBF, 0)

guard PointerEmitter.hasPostEventAccess(prompt: true) else {
    print("nib: grant Accessibility to this terminal (System Settings → Privacy & Security), then run again")
    exit(1)
}

let display = CGDisplayBounds(CGMainDisplayID())
var planner = PenEventPlanner(mapper: AreaMapper(display: display))
let store = ButtonMapStore.standard
let emitter = PointerEmitter(buttonMap: store.load())
print("nib: bindings from \(store.url.path)")

let tablet = TabletDevice { bytes in
    guard let report = ReportParser.parse(bytes) else { return }
    for action in planner.handle(report) {
        emitter.post(action)
    }
}

do {
    try TabletDevice.activateFullMode()
    try tablet.start()
} catch {
    print("nib: \(error)")
    exit(1)
}

print("nib: running on display \(Int(display.width))×\(Int(display.height)). Ctrl-C to stop.")
CFRunLoopRun()
