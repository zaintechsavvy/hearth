import SwiftUI

/// Opening the home is confirmed the way the owner chose: hold to confirm, or the household PIN, which the server checks.
struct ConfirmSheet: View {
    let device: Device
    let command: DeviceCommand
    let openMethod: String
    @Environment(HomeStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var error: String?

    private var verb: String { command.actionWord }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("\(verb) \(device.name)?").font(.title3.weight(.medium))
            Text(openMethod == "pin"
                 ? "\(device.name) is \(device.state.text.lowercased()). Enter the household PIN to \(verb.lowercased()) it."
                 : "\(device.name) is \(device.state.text.lowercased()). This opens your home, so hold the button to \(verb.lowercased()) it.")
                .foregroundStyle(.secondary)
            Spacer(minLength: 4)
            if openMethod == "pin" {
                PinEntry(verb: verb) { pin in
                    try await store.send(device, command, pin: pin)
                    dismiss()
                }
            } else {
                HoldButton(label: "Hold to \(verb.lowercased())") {
                    Task {
                        do {
                            try await store.send(device, command)
                            try? await Task.sleep(for: .milliseconds(600))
                            dismiss()
                        } catch {
                            Haptics.error()
                            self.error = error.localizedDescription
                        }
                    }
                }
                Button("Cancel") { dismiss() }
                    .buttonStyle(.glass)
                    .controlSize(.large)
                    .frame(maxWidth: .infinity)
            }
            if let error { Text(error).font(.footnote).foregroundStyle(.red) }
        }
        .padding(24)
        .presentationDetents([.height(openMethod == "pin" ? 360 : 300)])
    }
}

/// A deliberate press: the button fills as it is held and acts only once full, so a stray tap cannot open the home.
struct HoldButton: View {
    let label: String
    let action: () -> Void
    @State private var progress: Double = 0
    @State private var done = false

    var body: some View {
        let shape = Capsule()
        ZStack(alignment: .leading) {
            GeometryReader { proxy in
                Rectangle().fill(Color.primary.opacity(0.85)).frame(width: proxy.size.width * progress)
            }
            Text(done ? "Done" : label)
                .font(.headline.weight(.medium))
                .frame(maxWidth: .infinity)
                .foregroundStyle(progress > 0.5 ? Color(uiColor: .systemBackground) : .primary)
        }
        .frame(height: 54)
        .clipShape(shape)
        .overlay(shape.strokeBorder(Color.primary.opacity(0.7), lineWidth: 1.5))
        .glassEffect(.regular.interactive(), in: shape)
        .contentShape(shape)
        .onLongPressGesture(minimumDuration: 1, maximumDistance: 40) {
            done = true
            Haptics.success()
            action()
        } onPressingChanged: { pressing in
            guard !done else { return }
            if pressing {
                Haptics.press()
                withAnimation(.linear(duration: 1)) { progress = 1 }
            } else {
                withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { progress = 0 }
            }
        }
        .accessibilityElement()
        .accessibilityLabel(label)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { done = true; action() }
    }
}

struct PinEntry: View {
    let verb: String
    let submit: (String) async throws -> Void
    @State private var pin = ""
    @State private var error: String?
    @State private var busy = false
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
                    do { try await submit(pin); error = nil } catch { Haptics.error(); self.error = error.localizedDescription; pin = "" }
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
    }
}
