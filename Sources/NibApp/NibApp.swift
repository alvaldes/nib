import AppKit
import NibDevice
import SwiftUI

@main
struct NibApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        MenuBarExtra {
            MenuContent(driver: appDelegate.driver)
        } label: {
            Image(systemName: appDelegate.driver.status == .connected ? "pencil.tip" : "pencil.slash")
        }

        Settings {
            SettingsView(driver: appDelegate.driver)
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let driver = DriverController()

    func applicationDidFinishLaunching(_ notification: Notification) {
        if !DriverController.canPostEvents || !DriverController.canMonitorInput {
            DriverController.requestPermissions()
        }
        driver.start()
    }
}

struct MenuContent: View {
    @Bindable var driver: DriverController

    var body: some View {
        Text(driver.status.title)
        Toggle("Enabled", isOn: $driver.isEnabled)
            .disabled(!driver.isTabletConnected)
        Divider()
        SettingsLink {
            Text("Settings…")
        }
        .keyboardShortcut(",")
        Divider()
        Button("Quit Nib") {
            NSApplication.shared.terminate(nil)
        }
        .keyboardShortcut("q")
    }
}

extension DriverController.Status {
    var title: String {
        switch self {
        case .waitingForTablet: "Waiting for tablet"
        case .connected: "Tablet connected"
        case .paused: "Paused"
        case .failed(let message): message
        }
    }

    var color: Color {
        switch self {
        case .connected: .green
        case .paused: .orange
        case .waitingForTablet: .secondary
        case .failed: .red
        }
    }
}
