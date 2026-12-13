import NibCore
import NibDevice
import SwiftUI

struct PenSettings: View {
    @Bindable var driver: DriverController

    var body: some View {
        Form {
            Section {
                PressureCurveGraph(curve: driver.pressureCurve, livePressure: driver.livePressure)
                    .frame(height: 200)
                    .padding(.vertical, 4)
            } header: {
                Text("Pressure Curve")
            } footer: {
                Text("Press the pen on the tablet to see where you are on the curve.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                CurveSlider(title: "Feel", value: softness, values: Self.stops(-1, 1, by: 0.1),
                            minLabel: "Firm", maxLabel: "Soft")
                CurveSlider(title: "Activation", value: threshold,
                            values: Self.stops(0, PressureCurve.thresholdRange.upperBound, by: 0.05),
                            minLabel: "Light", maxLabel: "Heavy")
                CurveSlider(title: "Full pressure at", value: maximum, values: Self.stops(0.1, 1, by: 0.05),
                            minLabel: "Light", maxLabel: "Heavy")
            } footer: {
                Text("Activation ignores touches below it, so light contact neither draws nor clicks.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                LabeledContent("Click stability") {
                    HStack {
                        TickSlider(value: clickLevel, values: ClickFilter.presets.indices.map(Double.init))
                        Text(ClickFilter.presets[Int(clickLevel.wrappedValue)].name)
                            .foregroundStyle(.secondary)
                            .frame(width: 56, alignment: .leading)
                    }
                    .frame(width: 300)
                }
            } footer: {
                Text("Holds the pointer still when the tip lands, so taps stay clicks instead of tiny drags. A drag starts once you move the pen or keep it down a moment.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                HStack {
                    Spacer()
                    Button("Restore Defaults") {
                        driver.pressureCurve = .default
                        driver.clickFilter = .default
                    }
                        .disabled(driver.pressureCurve == .default && driver.clickFilter == .default)
                }
            }
        }
        .formStyle(.grouped)
    }

    /// Evenly spaced slider stops, rounded so they compare exactly.
    static func stops(_ from: Double, _ to: Double, by step: Double) -> [Double] {
        let count = Int(((to - from) / step).rounded())
        return (0...count).map { (((from + Double($0) * step) * 1000).rounded()) / 1000 }
    }

    /// Index of the click stability preset closest to the saved filter.
    private var clickLevel: Binding<Double> {
        Binding {
            let index = ClickFilter.presets.firstIndex { $0.filter == driver.clickFilter }
                ?? ClickFilter.presets.indices.min {
                    abs(ClickFilter.presets[$0].filter.radius - driver.clickFilter.radius)
                        < abs(ClickFilter.presets[$1].filter.radius - driver.clickFilter.radius)
                } ?? 0
            return Double(index)
        } set: { value in
            driver.clickFilter = ClickFilter.presets[Int(value.rounded())].filter
        }
    }

    private var softness: Binding<Double> {
        Binding { driver.pressureCurve.softness } set: { driver.pressureCurve.update(softness: $0) }
    }

    private var threshold: Binding<Double> {
        Binding { driver.pressureCurve.threshold } set: { driver.pressureCurve.update(threshold: $0) }
    }

    private var maximum: Binding<Double> {
        Binding { driver.pressureCurve.maximum } set: { driver.pressureCurve.update(maximum: $0) }
    }
}

struct CurveSlider: View {
    let title: String
    @Binding var value: Double
    let values: [Double]
    let minLabel: String
    let maxLabel: String

    var body: some View {
        LabeledContent(title) {
            HStack {
                Text(minLabel).font(.caption).foregroundStyle(.secondary)
                TickSlider(value: $value, values: values)
                Text(maxLabel).font(.caption).foregroundStyle(.secondary)
            }
            .frame(width: 300)
        }
    }
}

/// Plots output pressure against pen pressure, with a marker for the live pen.
struct PressureCurveGraph: View {
    let curve: PressureCurve
    let livePressure: Double

    var body: some View {
        Canvas { context, size in
            let rect = CGRect(origin: .zero, size: size).insetBy(dx: 1, dy: 1)
            func point(_ x: Double, _ y: Double) -> CGPoint {
                CGPoint(x: rect.minX + x * rect.width, y: rect.maxY - y * rect.height)
            }

            // Grid.
            var grid = Path()
            for step in 1..<4 {
                let t = Double(step) / 4
                grid.move(to: point(t, 0)); grid.addLine(to: point(t, 1))
                grid.move(to: point(0, t)); grid.addLine(to: point(1, t))
            }
            context.stroke(grid, with: .color(.secondary.opacity(0.15)), lineWidth: 1)
            context.stroke(Path(roundedRect: rect, cornerRadius: 6), with: .color(.secondary.opacity(0.3)), lineWidth: 1)

            // Linear reference.
            var linear = Path()
            linear.move(to: point(0, 0)); linear.addLine(to: point(1, 1))
            context.stroke(linear, with: .color(.secondary.opacity(0.35)), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))

            // Curve.
            var path = Path()
            let samples = 120
            for i in 0...samples {
                let x = Double(i) / Double(samples)
                let p = point(x, curve.apply(x))
                i == 0 ? path.move(to: p) : path.addLine(to: p)
            }
            context.stroke(path, with: .color(.accentColor), style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))

            // Live pen.
            if livePressure > 0 {
                let center = point(livePressure, curve.apply(livePressure))
                let dot = CGRect(x: center.x - 6, y: center.y - 6, width: 12, height: 12)
                context.fill(Path(ellipseIn: dot), with: .color(.accentColor))
                context.stroke(Path(ellipseIn: dot), with: .color(.white), lineWidth: 2)
            }
        }
        .overlay(alignment: .bottomTrailing) {
            Text("Pen pressure →").font(.caption2).foregroundStyle(.secondary).padding(6)
        }
        .overlay(alignment: .topLeading) {
            Text("↑ Output").font(.caption2).foregroundStyle(.secondary).padding(6)
        }
        .accessibilityElement()
        .accessibilityLabel("Pressure curve")
        .accessibilityValue("Activation \(Int(curve.threshold * 100))%, full pressure at \(Int(curve.maximum * 100))%")
    }
}
