import NibCore
import NibDevice
import SwiftUI

struct AreaSettings: View {
    @Bindable var driver: DriverController
    @State private var displays: [DisplayInfo] = []

    var body: some View {
        Form {
            Section {
                Picker("Display", selection: $driver.area.display) {
                    Text(mainDisplayTitle).tag(TabletArea.Display.main)
                    if displays.count > 1 {
                        Text("All Displays").tag(TabletArea.Display.allDisplays)
                    }
                    Divider()
                    ForEach(displays) { display in
                        Text(display.name).tag(TabletArea.Display.specific(uuid: display.uuid, name: display.name))
                    }
                    if case .specific(let uuid, let name) = driver.area.display,
                       !displays.contains(where: { $0.uuid == uuid }) {
                        Text("\(name) (Disconnected)").tag(driver.area.display)
                    }
                }
            } footer: {
                if case .specific(let uuid, _) = driver.area.display, !displays.contains(where: { $0.uuid == uuid }) {
                    Text("This display is not connected; the main display is used until it is.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Section {
                Picker("Pen moves the cursor", selection: $driver.area.mode) {
                    Text("Like a pen").tag(TabletArea.Mode.pen)
                    Text("Like a mouse").tag(TabletArea.Mode.mouse)
                }
                .pickerStyle(.segmented)
                if driver.area.mode == .mouse {
                    LabeledContent("Speed") {
                        HStack {
                            Text("Slow").font(.caption).foregroundStyle(.secondary)
                            TickSlider(value: $driver.area.mouseSpeed, values: Self.mouseSpeeds)
                            Text("Fast").font(.caption).foregroundStyle(.secondary)
                        }
                        .frame(width: 300)
                    }
                }
            } footer: {
                Text(driver.area.mode == .pen
                     ? "Each point of the tablet is a point on the screen. Best for drawing."
                     : "The cursor moves as far as the pen does, from where it is, and stays put when you lift the pen.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                TabletAreaEditor(
                    region: regionBinding,
                    activeArea: normalizedActiveArea,
                    livePosition: driver.livePosition,
                    rotation: driver.area.rotation,
                    pressedKey: driver.pressedExpressKey
                )
                .aspectRatio(orientedSize.width / orientedSize.height, contentMode: .fit)
                .frame(maxHeight: 320)
                .disabled(driver.area.mode == .mouse)
                .opacity(driver.area.mode == .mouse ? 0.45 : 1)
                .padding(.vertical, 4)

                Toggle("Keep proportions", isOn: $driver.area.keepProportions)
                Picker("Express keys", selection: $driver.area.rotation) {
                    Text("Left (standard)").tag(TabletArea.Rotation.none)
                    Text("Top (90°)").tag(TabletArea.Rotation.degrees90)
                    Text("Right (180°, left-handed)").tag(TabletArea.Rotation.degrees180)
                    Text("Bottom (270°)").tag(TabletArea.Rotation.degrees270)
                }
            } header: {
                Text("Active Area")
            } footer: {
                Text(footer)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                HStack {
                    Spacer()
                    Button("Restore Defaults") { driver.area = .default }
                        .disabled(driver.area == .default)
                }
            }
        }
        .formStyle(.grouped)
        .task {
            // Displays come and go; keep the list current while visible.
            while !Task.isCancelled {
                let current = Displays.connected()
                if current != displays { displays = current }
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }

    /// Mouse-mode speeds, in screen points per millimeter of pen travel.
    static let mouseSpeeds: [Double] = [2, 3, 4, 5, 6, 8, 10, 12, 15, 20, 25, 30]

    private var mainDisplayTitle: String {
        if let main = displays.first(where: \.isMain) { "Main Display (\(main.name))" } else { "Main Display" }
    }

    private var regionBinding: Binding<CGRect> {
        Binding { driver.area.region } set: { driver.area.setRegion($0) }
    }

    /// The area the pen actually uses, after cropping to the display's proportions.
    private var normalizedActiveArea: CGRect {
        let active = AreaMapper(display: Displays.bounds(for: driver.area.display), area: driver.area).activeArea
        let size = orientedSize
        return CGRect(x: active.minX / size.width, y: active.minY / size.height,
                      width: active.width / size.width, height: active.height / size.height)
    }

    /// Tablet size as the user sees it, in raw units.
    private var orientedSize: CGSize {
        driver.area.rotation.isPortrait
            ? CGSize(width: TabletID.maxY, height: TabletID.maxX)
            : CGSize(width: TabletID.maxX, height: TabletID.maxY)
    }

    private var footer: String {
        // The digitizer reports 200 units per millimeter.
        let active = AreaMapper(display: Displays.bounds(for: driver.area.display), area: driver.area).activeArea
        let size = "\(Int((active.width / 200).rounded())) × \(Int((active.height / 200).rounded())) mm"
        return "Drag the area to move it and its corners to resize it. Active: \(size). Press an express key to see which number it is."
    }
}

/// Interactive tablet diagram: the configured region (dashed), the active area actually
/// used (filled), and the live pen position.
struct TabletAreaEditor: View {
    @Binding var region: CGRect
    let activeArea: CGRect
    let livePosition: CGPoint?
    /// Where the express keys are, as the user sees the tablet.
    let rotation: TabletArea.Rotation
    let pressedKey: Int?

    @State private var dragStart: CGRect?

    private enum Corner: CaseIterable {
        case topLeft, topRight, bottomLeft, bottomRight
    }

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 8)
                    .fill(.quaternary.opacity(0.5))
                RoundedRectangle(cornerRadius: 8)
                    .strokeBorder(.secondary.opacity(0.4))

                ExpressKeysStrip(rotation: rotation, size: size, pressedKey: pressedKey)
                    .allowsHitTesting(false)
                    .zIndex(1)

                Rectangle()
                    .fill(Color.accentColor.opacity(0.22))
                    .frame(width: activeArea.width * size.width, height: activeArea.height * size.height)
                    .offset(x: activeArea.minX * size.width, y: activeArea.minY * size.height)
                    .allowsHitTesting(false)

                Rectangle()
                    .strokeBorder(Color.accentColor, style: StrokeStyle(lineWidth: 1.5, dash: [5, 3]))
                    .contentShape(Rectangle())
                    .frame(width: region.width * size.width, height: region.height * size.height)
                    .offset(x: region.minX * size.width, y: region.minY * size.height)
                    .gesture(moveGesture(in: size))
                    .onHover { inside in inside ? NSCursor.openHand.push() : NSCursor.pop() }

                ForEach(Corner.allCases, id: \.self) { corner in
                    let point = position(of: corner)
                    Circle()
                        .fill(.white)
                        .overlay(Circle().strokeBorder(Color.accentColor, lineWidth: 2))
                        .frame(width: 12, height: 12)
                        .offset(x: point.x * size.width - 6, y: point.y * size.height - 6)
                        .gesture(resizeGesture(corner, in: size))
                }

                if let livePosition {
                    Circle()
                        .fill(Color.accentColor)
                        .overlay(Circle().strokeBorder(.white, lineWidth: 2))
                        .frame(width: 10, height: 10)
                        .offset(x: livePosition.x * size.width - 5, y: livePosition.y * size.height - 5)
                        .allowsHitTesting(false)
                }
            }
        }
        .accessibilityElement()
        .accessibilityLabel("Tablet active area")
        .accessibilityValue("\(Int(region.width * 100))% wide, \(Int(region.height * 100))% tall")
    }

    private func position(of corner: Corner) -> CGPoint {
        switch corner {
        case .topLeft: CGPoint(x: region.minX, y: region.minY)
        case .topRight: CGPoint(x: region.maxX, y: region.minY)
        case .bottomLeft: CGPoint(x: region.minX, y: region.maxY)
        case .bottomRight: CGPoint(x: region.maxX, y: region.maxY)
        }
    }

    private func moveGesture(in size: CGSize) -> some Gesture {
        DragGesture()
            .onChanged { value in
                let start = dragStart ?? region
                dragStart = start
                region = start.offsetBy(dx: value.translation.width / size.width,
                                        dy: value.translation.height / size.height)
            }
            .onEnded { _ in dragStart = nil }
    }

    private func resizeGesture(_ corner: Corner, in size: CGSize) -> some Gesture {
        DragGesture()
            .onChanged { value in
                let start = dragStart ?? region
                dragStart = start
                let dx = value.translation.width / size.width
                let dy = value.translation.height / size.height
                let minSide = TabletArea.minimumSize
                var minX = start.minX, minY = start.minY, maxX = start.maxX, maxY = start.maxY
                switch corner {
                case .topLeft:
                    minX = min(max(start.minX + dx, 0), maxX - minSide); minY = min(max(start.minY + dy, 0), maxY - minSide)
                case .topRight:
                    maxX = max(min(start.maxX + dx, 1), minX + minSide); minY = min(max(start.minY + dy, 0), maxY - minSide)
                case .bottomLeft:
                    minX = min(max(start.minX + dx, 0), maxX - minSide); maxY = max(min(start.maxY + dy, 1), minY + minSide)
                case .bottomRight:
                    maxX = max(min(start.maxX + dx, 1), minX + minSide); maxY = max(min(start.maxY + dy, 1), minY + minSide)
                }
                region = CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
            }
            .onEnded { _ in dragStart = nil }
    }
}

/// The express keys, numbered as the tablet reports them and placed where they are
/// for the chosen orientation. The key being held lights up.
struct ExpressKeysStrip: View {
    let rotation: TabletArea.Rotation
    let size: CGSize
    let pressedKey: Int?

    /// Key 1 is assumed to be the top one in the standard orientation (keys on the left).
    static let keyOrder = Array(1...ButtonMap.expressKeyCount)
    private let inset: CGFloat = 12

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(Array(Self.keyOrder.enumerated()), id: \.element) { slot, key in
                let center = position(slot: slot)
                let lit = pressedKey == key
                Text("\(key)")
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .foregroundStyle(lit ? Color.white : Color.secondary)
                    .frame(width: 18, height: 18)
                    .background(Circle().fill(lit ? Color.accentColor : Color.secondary.opacity(0.18)))
                    .scaleEffect(lit ? 1.2 : 1)
                    .animation(.easeOut(duration: 0.12), value: lit)
                    .offset(x: center.x - 9, y: center.y - 9)
            }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Express keys")
    }

    /// Slot position on the hardware's left edge, turned with the tablet.
    private func position(slot: Int) -> CGPoint {
        let v = 0.2 + 0.6 * Double(slot) / Double(ButtonMap.expressKeyCount - 1)
        let (u, w): (Double, Double) = switch rotation {
        case .none: (0, v)
        case .degrees90: (1 - v, 0)
        case .degrees180: (1, 1 - v)
        case .degrees270: (v, 1)
        }
        return CGPoint(x: min(max(u * size.width, inset), size.width - inset),
                       y: min(max(w * size.height, inset), size.height - inset))
    }
}
