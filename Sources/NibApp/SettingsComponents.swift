import SwiftUI

/// A settings tab: a grouped form with the tab's reset actions below it, outside the
/// form, so one button does not take a whole group of its own.
struct SettingsPage<Content: View, Actions: View>: View {
    @ViewBuilder var content: Content
    @ViewBuilder var actions: Actions

    var body: some View {
        VStack(spacing: 0) {
            Form { content }
                .formStyle(.grouped)
            HStack {
                Spacer()
                actions
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 16)
        }
    }
}

/// Secondary text under a section.
struct FooterText: View {
    let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Text(text)
            .font(.caption)
            .foregroundStyle(.secondary)
    }
}

/// A labeled stepped slider, the same width on every tab: captions for both ends and,
/// optionally, the current value.
struct StepSlider: View {
    let title: String
    @Binding var value: Double
    let values: [Double]
    let minLabel: String
    let maxLabel: String
    var valueText: String?

    var body: some View {
        LabeledContent(title) {
            HStack(spacing: 8) {
                Text(minLabel).font(.caption).foregroundStyle(.secondary)
                TickSlider(value: $value, values: values)
                Text(maxLabel).font(.caption).foregroundStyle(.secondary)
                if let valueText {
                    Text(valueText)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .frame(width: 48, alignment: .trailing)
                }
            }
            .frame(width: 270)
        }
    }
}
