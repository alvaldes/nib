// nib-driver: runs the tablet as a native macOS pen without the menu bar app.
import AppKit
import NibDevice

setvbuf(stdout, nil, _IOLBF, 0)

MainActor.assumeIsolated {
    guard DriverController.canPostEvents else {
        DriverController.requestPermissions()
        print("nib: grant Accessibility to this terminal (System Settings → Privacy & Security), then run again")
        exit(1)
    }

    let driver = DriverController()
    driver.start()

    let printer = StatusPrinter(driver: driver)
    let timer = Timer(timeInterval: 0.25, repeats: true) { _ in
        MainActor.assumeIsolated { printer.printIfChanged() }
    }
    RunLoop.main.add(timer, forMode: .default)
    print("nib: Ctrl-C to stop.")
    CFRunLoopRun()
}

/// Prints the driver status whenever it changes.
@MainActor
final class StatusPrinter {
    let driver: DriverController
    private var lastStatus: DriverController.Status?

    init(driver: DriverController) {
        self.driver = driver
    }

    func printIfChanged() {
        guard driver.status != lastStatus else { return }
        lastStatus = driver.status
        print("nib: \(driver.status)")
    }
}
