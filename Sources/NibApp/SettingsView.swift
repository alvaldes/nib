import NibCore
import NibDevice
import ServiceManagement
import SwiftUI

struct SettingsView: View {
    let driver: DriverController

    var body: some View {
        TabView {
            GeneralSettings(driver: driver)
                .tabItem { Label("General", systemImage: "gearshape") }
            AreaSettings(driver: driver)
                .tabItem { Label("Area", systemImage: "rectangle.dashed") }
            PenSettings(driver: driver)
                .tabItem { Label("Pen", systemImage: "scribble.variable") }
            ButtonsSettings(driver: driver)
                .tabItem { Label("Buttons", systemImage: "button.programmable") }
        }
        .frame(width: 480)
        .fixedSize(horizontal: false, vertical: true)
    }
}

// MARK: - General

struct GeneralSettings: View {
    @Bindable var driver: DriverController
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State private var launchError: String?
    @State private var canPostEvents = DriverController.canPostEvents
    @State private var canMonitorInput = DriverController.canMonitorInput

    var body: some View {
        Form {
            Section("Tablet") {
                LabeledContent("Status") {
                    HStack(spacing: 6) {
                        Circle().fill(driver.status.color).frame(width: 8, height: 8)
                        Text(driver.status.title)
                    }
                }
                Toggle("Enabled", isOn: $driver.isEnabled)
                    .disabled(!driver.isTabletConnected)
            }

            Section("Startup") {
                Toggle("Launch at login", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, enabled in setLaunchAtLogin(enabled) }
                if let launchError {
                    Text(launchError).font(.caption).foregroundStyle(.red)
                }
            }

            Section {
                PermissionRow(
                    title: "Accessibility",
                    detail: "Moves the pointer and presses shortcuts.",
                    granted: canPostEvents,
                    settingsAnchor: "Privacy_Accessibility"
                )
                PermissionRow(
                    title: "Input Monitoring",
                    detail: "Reads the pen and the express keys.",
                    granted: driver.isTabletConnected || canMonitorInput,
                    settingsAnchor: "Privacy_ListenEvent"
                )
            } header: {
                Text("Permissions")
            } footer: {
                Text("After granting a permission, quit and reopen Nib.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .task {
            // Permissions change in System Settings; keep the rows current while visible.
            while !Task.isCancelled {
                canPostEvents = DriverController.canPostEvents
                canMonitorInput = DriverController.canMonitorInput
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    private func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            launchError = nil
        } catch {
            launchError = "Could not update login item: \(error.localizedDescription)"
            launchAtLogin = SMAppService.mainApp.status == .enabled
        }
    }
}

struct PermissionRow: View {
    let title: String
    let detail: String
    let granted: Bool
    let settingsAnchor: String

    var body: some View {
        LabeledContent {
            if granted {
                Label("Granted", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green)
            } else {
                Button("Open Settings…") {
                    let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(settingsAnchor)")!
                    NSWorkspace.shared.open(url)
                }
            }
        } label: {
            Text(title)
            Text(detail)
        }
    }
}

// MARK: - Buttons (see ButtonsSettings.swift)

struct BindingRow: View {
    let title: String
    @Binding var binding: ButtonMap.Binding
    /// Lit while the physical control is held, to tell keys apart.
    var highlighted = false

    private enum Kind: Hashable {
        case none, left, right, middle, shortcut, scroll
    }

    private var kind: Binding<Kind> {
        Binding {
            switch binding {
            case .none: .none
            case .mouse(.left): .left
            case .mouse(.right): .right
            case .mouse(.middle): .middle
            case .shortcut: .shortcut
            case .scroll: .scroll
            }
        } set: { newKind in
            switch newKind {
            case .none: binding = .none
            case .left: binding = .mouse(.left)
            case .right: binding = .mouse(.right)
            case .middle: binding = .mouse(.middle)
            case .scroll: binding = .scroll
            case .shortcut:
                if case .shortcut = binding { return }
                binding = .shortcut(KeyShortcut(keyCode: 0x31))
            }
        }
    }

    var body: some View {
        LabeledContent {
            HStack {
                if case .shortcut(let shortcut) = binding {
                    ShortcutRecorder(shortcut: shortcut) { binding = .shortcut($0) }
                }
                Picker(title, selection: kind) {
                    Text("Nothing").tag(Kind.none)
                    Divider()
                    Text("Left Click").tag(Kind.left)
                    Text("Right Click").tag(Kind.right)
                    Text("Middle Click").tag(Kind.middle)
                    Divider()
                    Text("Keyboard Shortcut").tag(Kind.shortcut)
                    Divider()
                    Text("Scroll (hold and move the pen)").tag(Kind.scroll)
                }
                .labelsHidden()
                .fixedSize()
            }
        } label: {
            HStack(spacing: 6) {
                Text(title)
                if highlighted {
                    Image(systemName: "hand.point.up.left.fill")
                        .foregroundStyle(Color.accentColor)
                        .transition(.opacity)
                }
            }
            .fontWeight(highlighted ? .semibold : .regular)
            .foregroundStyle(highlighted ? Color.accentColor : .primary)
            .animation(.easeOut(duration: 0.12), value: highlighted)
        }
    }
}

/// Click to record the next key combination (any key, Esc included);
/// click again while recording to cancel.
struct ShortcutRecorder: View {
    let shortcut: KeyShortcut
    let onChange: (KeyShortcut) -> Void
    @State private var isRecording = false
    @State private var monitor: Any?

    var body: some View {
        Button(isRecording ? "Type shortcut…" : shortcut.displayString) {
            isRecording ? stopRecording() : startRecording()
        }
        .monospaced()
        .help(isRecording ? "Press a key combination, or click to cancel" : "Click to record a shortcut")
        .onDisappear(perform: stopRecording)
    }

    private func startRecording() {
        isRecording = true
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            onChange(KeyShortcut(keyCode: event.keyCode, modifiers: .init(event.modifierFlags)))
            stopRecording()
            return nil
        }
    }

    private func stopRecording() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        isRecording = false
    }
}

extension KeyShortcut.Modifiers {
    init(_ flags: NSEvent.ModifierFlags) {
        self = []
        if flags.contains(.command) { insert(.command) }
        if flags.contains(.shift) { insert(.shift) }
        if flags.contains(.option) { insert(.option) }
        if flags.contains(.control) { insert(.control) }
    }
}
