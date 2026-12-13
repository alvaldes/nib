import AppKit
import NibCore
import NibDevice
import SwiftUI
import UniformTypeIdentifiers

struct ButtonsSettings: View {
    @Bindable var driver: DriverController
    /// Selected profile's bundle ID; nil edits the "All Apps" map.
    @State private var selection: String?

    var body: some View {
        Form {
            Section {
                Picker("Profile", selection: $selection) {
                    Text("All Apps").tag(String?.none)
                    if !driver.profiles.isEmpty { Divider() }
                    ForEach(driver.profiles) { profile in
                        Label { Text(profile.name) } icon: { AppIcon(bundleID: profile.bundleID) }
                            .tag(Optional(profile.bundleID))
                    }
                }
                HStack {
                    Text(activeDescription)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Menu("Add App") {
                        ForEach(addableRunningApps, id: \.bundleID) { app in
                            Button(app.name) { addProfile(bundleID: app.bundleID, name: app.name) }
                        }
                        if !addableRunningApps.isEmpty { Divider() }
                        Button("Choose Application…", action: chooseApplication)
                    }
                    .fixedSize()
                    if let selection {
                        Button("Remove", role: .destructive) { removeProfile(selection) }
                    }
                }
            } footer: {
                Text("Apps without a profile use All Apps.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Pen") {
                BindingRow(title: "Button 1", binding: map.penButton1,
                           highlighted: driver.pressedPenButtons.contains(.button1))
                BindingRow(title: "Button 2", binding: map.penButton2,
                           highlighted: driver.pressedPenButtons.contains(.button2))
            }
            Section("Express Keys") {
                ForEach(0..<ButtonMap.expressKeyCount, id: \.self) { index in
                    BindingRow(title: "Key \(index + 1)", binding: map.expressKeys[index],
                               highlighted: driver.pressedExpressKey == index + 1)
                }
            }
            if usesScroll {
                Section {
                    LabeledContent("Scroll speed") {
                        HStack {
                            Text("Slow").font(.caption).foregroundStyle(.secondary)
                            TickSlider(value: map.scrollSpeed, values: Self.scrollSpeeds)
                            Text("Fast").font(.caption).foregroundStyle(.secondary)
                            Text(map.wrappedValue.scrollSpeed, format: .number.precision(.fractionLength(2)))
                                .monospacedDigit()
                                .frame(width: 36, alignment: .trailing)
                            Text("×").foregroundStyle(.secondary)
                        }
                        .frame(width: 340)
                    }
                } footer: {
                    Text("Applies to controls set to Scroll in this profile.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Section {
                HStack {
                    Spacer()
                    Button(selection == nil ? "Restore Defaults" : "Copy from All Apps") {
                        map.wrappedValue = selection == nil ? .default : driver.buttonMap
                    }
                }
            }
        }
        .formStyle(.grouped)
        .onChange(of: driver.profiles) { _, profiles in
            if let selection, !profiles.contains(where: { $0.bundleID == selection }) { self.selection = nil }
        }
    }

    /// The map being edited: the selected profile's, or the default one.
    private var map: Binding<ButtonMap> {
        if let selection, let index = driver.profiles.firstIndex(where: { $0.bundleID == selection }) {
            return $driver.profiles[index].buttonMap
        }
        return $driver.buttonMap
    }

    /// Slider stops: fine steps at slow speeds, where the difference is felt the most.
    static let scrollSpeeds: [Double] = [0.05, 0.1, 0.15, 0.2, 0.25, 0.3, 0.4, 0.5, 0.75, 1, 1.25, 1.5, 2]

    private var usesScroll: Bool {
        let m = map.wrappedValue
        return ([m.penButton1, m.penButton2] + m.expressKeys).contains(.scroll)
    }

    private var activeDescription: String {
        guard let app = driver.frontmostApp else { return "In use: All Apps" }
        return "In use for \(app.name): \(driver.activeProfile?.name ?? "All Apps")"
    }

    private var addableRunningApps: [(bundleID: String, name: String)] {
        let existing = Set(driver.profiles.map(\.bundleID))
        return NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular }
            .compactMap { app in
                guard let id = app.bundleIdentifier, id != Bundle.main.bundleIdentifier, !existing.contains(id) else { return nil }
                return (id, app.localizedName ?? id)
            }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    private func addProfile(bundleID: String, name: String) {
        if !driver.profiles.contains(where: { $0.bundleID == bundleID }) {
            // Start from the current All Apps bindings, then customize.
            driver.profiles.append(AppProfile(bundleID: bundleID, name: name, buttonMap: driver.buttonMap))
        }
        selection = bundleID
    }

    private func removeProfile(_ bundleID: String) {
        driver.profiles.removeAll { $0.bundleID == bundleID }
        selection = nil
    }

    private func chooseApplication() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.prompt = "Add"
        guard panel.runModal() == .OK, let url = panel.url,
              let bundle = Bundle(url: url), let bundleID = bundle.bundleIdentifier else { return }
        let name = FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
        addProfile(bundleID: bundleID, name: name)
    }
}

struct AppIcon: View {
    let bundleID: String

    var body: some View {
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
                .resizable()
                .frame(width: 16, height: 16)
        } else {
            Image(systemName: "app.dashed")
        }
    }
}
