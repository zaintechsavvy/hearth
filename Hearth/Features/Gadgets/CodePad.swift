import SwiftUI

/// A phone-style keypad: dots for what is typed and big keys. With a known length it sends on the last digit; text codes get a field instead.
struct CodePad: View {
    let label: String
    let submitLabel: String
    var text = false
    var length: Int?
    let submit: (String) async throws -> Void
    @State private var code = ""
    @State private var error: String?
    @State private var busy = false

    private static let keys = ["1", "2", "3", "4", "5", "6", "7", "8", "9"]

    var body: some View {
        VStack(spacing: 10) {
            if text {
                SecureField(label, text: $code)
                    .multilineTextAlignment(.center)
                    .padding(.vertical, 10)
                    .glassEffect(.regular, in: .rect(cornerRadius: 14))
                    .onSubmit { send() }
                submitButton
            } else {
                HStack(spacing: 10) {
                    ForEach(0..<max(length ?? 4, code.count), id: \.self) { index in
                        Circle().fill(index < code.count ? Color.primary : Color.primary.opacity(0.15)).frame(width: 10, height: 10)
                    }
                }
                .frame(height: 16)
                .accessibilityElement()
                .accessibilityLabel("\(label), \(code.count) typed")
                Grid(horizontalSpacing: 10, verticalSpacing: 10) {
                    ForEach(0..<3) { row in
                        GridRow { ForEach(Self.keys[(row * 3)..<(row * 3 + 3)], id: \.self) { key($0) } }
                    }
                    GridRow {
                        pad(symbol: "delete.left", label: "Delete") { if !code.isEmpty { code.removeLast() } }.disabled(code.isEmpty)
                        key("0")
                        if length == nil {
                            pad(symbol: "checkmark", label: submitLabel, prominent: true) { send() }.disabled(code.count < 4 || busy)
                        } else {
                            Color.clear.gridCellUnsizedAxes([.horizontal, .vertical])
                        }
                    }
                }
            }
            Text(error ?? " ").font(.caption).foregroundStyle(.red).lineLimit(1)
        }
    }

    private var submitButton: some View {
        Button { send() } label: {
            Text(busy ? "Checking" : submitLabel).font(.headline.weight(.medium)).frame(maxWidth: .infinity).padding(.vertical, 4)
        }
        .buttonStyle(.glassProminent)
        .tint(.onInk)
        .disabled(code.isEmpty || busy)
    }

    private func key(_ digit: String) -> some View {
        pad(text: digit, label: digit) {
            guard !busy, code.count < (length ?? 12) else { return }
            code += digit
            if code.count == length { send() }
        }
    }

    private func pad(text: String? = nil, symbol: String? = nil, label: String, prominent: Bool = false, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.tick()
            action()
        } label: {
            Group {
                if let text { Text(text).font(.title2.weight(.regular)) } else if let symbol { Image(systemName: symbol).font(.title3) }
            }
            .frame(maxWidth: .infinity, minHeight: 36, maxHeight: 58)
            .foregroundStyle(prominent ? Color(uiColor: .systemBackground) : .primary)
            .background(prominent ? Capsule().fill(Color.primary) : nil)
            .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .glassEffect(prominent ? .identity : .regular.interactive(), in: .capsule)
        .accessibilityLabel(label)
    }

    private func send() {
        guard !busy, !code.isEmpty else { return }
        busy = true
        let typed = code
        Task {
            do {
                try await submit(typed)
                error = nil
                Haptics.success()
            } catch {
                Haptics.error()
                self.error = error.localizedDescription
            }
            code = ""
            busy = false
        }
    }
}
