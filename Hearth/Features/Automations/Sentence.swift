import SwiftUI

/// Words and tappable tokens that wrap like one line of prose, so a rule reads as it will run.
struct Sentence<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        FlowLayout(spacing: 6) { content }
            .font(.title3)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Plain words between tokens, one view per word so a line breaks where prose would.
struct Words: View {
    let text: String

    init(_ text: String) { self.text = text }

    var body: some View {
        ForEach(Array(text.split(separator: " ").enumerated()), id: \.offset) { _, word in
            Text(word).padding(.vertical, Token.inset).foregroundStyle(.secondary)
        }
    }
}

/// One choice inside a sentence: its current value as text on a soft pill.
struct Token: View {
    static let inset: CGFloat = 5
    let text: String

    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .lineLimit(1)
            .padding(.horizontal, 10)
            .padding(.vertical, Self.inset)
            .background(Capsule().fill(.primary.opacity(0.08)))
            .contentShape(.capsule)
            .contentTransition(.opacity)
    }
}

/// A token that opens a menu of what it can be.
struct MenuToken<Items: View>: View {
    let text: String
    let label: String
    @ViewBuilder var items: Items

    init(_ text: String, label: String, @ViewBuilder items: () -> Items) {
        self.text = text
        self.label = label
        self.items = items()
    }

    var body: some View {
        Menu { items } label: { Token(text) }
            .buttonStyle(.plain)
            .menuOrder(.fixed)
            .accessibilityLabel("\(label): \(text)")
    }
}

/// A token for a clock time, opening a wheel in a popover.
struct TimeToken: View {
    let label: String
    @Binding var text: String?
    let fallback: String
    @State private var open = false

    var body: some View {
        Button { open = true } label: { Token(AutomationOptions.clockWords(text ?? fallback)) }
            .buttonStyle(.plain)
            .accessibilityLabel("\(label): \(AutomationOptions.clockWords(text ?? fallback))")
            .popover(isPresented: $open) {
                DatePicker(label, selection: RuleClock.binding($text, default: fallback), displayedComponents: .hourAndMinute)
                    .datePickerStyle(.wheel)
                    .labelsHidden()
                    .padding()
                    .presentationCompactAdaptation(.popover)
            }
    }
}

/// A token you type into, for an alert's words or a sensor's number.
struct FieldToken: View {
    let label: String
    let field: TextField<Text>

    init(_ label: String, text: Binding<String>) {
        self.label = label
        field = TextField(label, text: text)
    }

    init(_ label: String, value: Binding<Double>) {
        self.label = label
        field = TextField(label, value: value, format: .number)
    }

    var body: some View {
        field
            .fixedSize()
            .frame(minWidth: 44)
            .padding(.horizontal, 10)
            .padding(.vertical, Token.inset)
            .background(Capsule().fill(.primary.opacity(0.08)))
            .accessibilityLabel(label)
    }
}

/// `HH:mm` text as a `Date` for a time picker.
enum RuleClock {
    static func binding(_ text: Binding<String?>, default fallback: String) -> Binding<Date> {
        Binding {
            let parts = (text.wrappedValue ?? fallback).split(separator: ":").compactMap { Int($0) }
            return Calendar.current.date(bySettingHour: parts.first ?? 7, minute: parts.dropFirst().first ?? 0, second: 0, of: Date()) ?? Date()
        } set: { date in
            let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
            text.wrappedValue = String(format: "%02d:%02d", parts.hour ?? 0, parts.minute ?? 0)
        }
    }
}
