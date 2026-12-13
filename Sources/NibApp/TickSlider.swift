import AppKit
import SwiftUI

/// A native slider that only stops on the given values, with tick marks below
/// and a haptic tick on trackpads at each stop.
struct TickSlider: NSViewRepresentable {
    @Binding var value: Double
    /// Stops, in ascending order; they are spaced evenly on the track.
    let values: [Double]

    func makeNSView(context: Context) -> NSSlider {
        let slider = NSSlider(value: 0, minValue: 0, maxValue: Double(max(values.count - 1, 1)),
                              target: context.coordinator, action: #selector(Coordinator.changed(_:)))
        slider.numberOfTickMarks = values.count
        slider.allowsTickMarkValuesOnly = true
        slider.tickMarkPosition = .below
        slider.isContinuous = true
        slider.controlSize = .regular
        return slider
    }

    func updateNSView(_ slider: NSSlider, context: Context) {
        context.coordinator.parent = self
        slider.numberOfTickMarks = values.count
        slider.maxValue = Double(max(values.count - 1, 1))
        let index = nearestIndex(to: value)
        if Int(slider.doubleValue.rounded()) != index { slider.doubleValue = Double(index) }
        context.coordinator.lastIndex = index
    }

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    /// The stop closest to a stored value, so values saved off-grid still show sensibly.
    func nearestIndex(to value: Double) -> Int {
        values.indices.min { abs(values[$0] - value) < abs(values[$1] - value) } ?? 0
    }

    @MainActor
    final class Coordinator: NSObject {
        var parent: TickSlider
        var lastIndex: Int?

        init(parent: TickSlider) {
            self.parent = parent
        }

        @objc func changed(_ slider: NSSlider) {
            let index = min(max(Int(slider.doubleValue.rounded()), 0), parent.values.count - 1)
            guard index != lastIndex else { return }
            lastIndex = index
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
            parent.value = parent.values[index]
        }
    }
}
