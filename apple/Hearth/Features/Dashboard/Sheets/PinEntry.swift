import SwiftUI

/// The household PIN, which the server checks, focused as it appears so opening the home stays one step.
struct PinEntry: View {
    let verb: String
    let submit: (String) async throws -> Void
    @State private var pin = ""
    @State private var error: String?
    @State private var busy = false
    @State private var accepted = 0
    @FocusState private var focused: Bool

    var body: some View {
        VStack(spacing: 12) {
            SecureField("Household PIN", text: $pin)
                .keyboardType(.numberPad)
                .textContentType(.oneTimeCode)
                .font(.title2.monospacedDigit())
                .multilineTextAlignment(.center)
                .padding(.vertical, 12)
                .glassEffect(.regular, in: .rect(cornerRadius: 16))
                .focused($focused)
            Button {
                Task {
                    busy = true
                    do { try await submit(pin); error = nil; accepted += 1 } catch { Haptics.error(); self.error = error.localizedDescription; pin = "" }
                    busy = false
                }
            } label: {
                Text(busy ? "Checking" : verb).font(.headline.weight(.medium)).frame(maxWidth: .infinity).padding(.vertical, 6)
            }
            .buttonStyle(.glassProminent)
            .tint(.onInk)
            .controlSize(.large)
            .disabled(pin.count < 4 || busy)
            if let error { Text(error).font(.footnote).foregroundStyle(.red) }
        }
        .onAppear { focused = true }
        .haptic(.success, trigger: accepted)
    }
}
