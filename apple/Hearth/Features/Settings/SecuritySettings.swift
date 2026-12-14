import SwiftUI

/// How unlocking a door, opening the garage, or disarming the alarm is confirmed, for everyone in the home.
struct SecuritySettings: View {
    @Environment(SettingsModel.self) private var model
    @Environment(HomeStore.self) private var store
    @State private var settingPin = false
    @AppStorage(OnDeviceAssistant.confirmKey) private var assistantConfirms = true

    private var owner: Bool { model.settings?.owner == true }
    private var hasPin: Bool { model.settings?.security.hasPin == true }
    private var method: String { model.settings?.security.method ?? store.snapshot?.openMethod ?? "hold" }

    var body: some View {
        GlassForm {
            Section {
                Picker("Confirm With", selection: Binding(get: { method }, set: choose)) {
                    Label("Hold to Confirm", systemImage: "hand.tap").tag("hold")
                    Label("Household PIN", systemImage: "circle.grid.3x3").tag("pin")
                }
                .pickerStyle(.inline)
                .labelsHidden()
                .disabled(!owner)
            } header: {
                GlassHeader("Confirm Unlocking With")
            } footer: {
                GlassFooter(owner ? method == "hold" ? "Hold the button to unlock, open the garage or disarm." : "Everyone enters the same PIN, guests included." : "Only the owner can change this.")
            }
            if owner, method == "pin" {
                Section { Button { settingPin = true } label: { Label("Change PIN", systemImage: "key") } }
            }
            Section {
                Toggle("Hold to Confirm in Ask Hearth", isOn: $assistantConfirms)
            } footer: {
                GlassFooter("Ask Hearth asks you to hold before unlocking or opening. Turn off to act straight away.")
            }
            ErrorSection()
        }
        .calmChange(model.settings)
        .sheet(isPresented: $settingPin) { PinSheet(hasPin: hasPin) { await save("pin", pin: $0) } }
    }

    private func choose(_ next: String) {
        guard next != method else { return }
        if next == "pin", !hasPin { settingPin = true } else { Task { await save(next, pin: nil) } }
    }

    @discardableResult
    private func save(_ method: String, pin: String?) async -> Bool {
        var body: [String: JSONValue] = ["method": .string(method)]
        if let pin { body["pin"] = .string(pin) }
        let done = await model.send("security", "PUT", body) { settings in
            settings.security = .init(method: method, hasPin: settings.security.hasPin || pin != nil)
        } != nil
        if case .demo(let demo) = store.backend, done {
            demo.setOpenMethod(method, pinLength: method == "pin" ? pin?.count ?? store.snapshot?.pinLength ?? 4 : nil)
            await store.refresh()
        }
        if done { Haptics.success() }
        return done
    }
}

/// Asks for a new household PIN twice, digits only.
private struct PinSheet: View {
    let hasPin: Bool
    let save: (String) async -> Bool
    @Environment(\.dismiss) private var dismiss
    @State private var pin = ""
    @State private var again = ""
    @State private var busy = false
    @FocusState private var focused: Bool

    private var valid: Bool { (4...8).contains(pin.count) && pin == again }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    SecureField("New PIN", text: digits($pin)).focused($focused)
                    SecureField("Confirm PIN", text: digits($again))
                } footer: {
                    Text(!again.isEmpty && again.count >= pin.count && pin != again ? "The PINs do not match." : "4 to 8 digits.")
                }
            }
            .calmChange(pin != again && again.count >= pin.count)
            .keyboardType(.numberPad)
            .textContentType(.oneTimeCode)
            .navigationTitle(hasPin ? "Change PIN" : "Set PIN")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        busy = true
                        Task { if await save(pin) { dismiss() }; busy = false }
                    }
                    .disabled(!valid || busy)
                }
            }
            .onAppear { focused = true }
        }
        .presentationDetents([.medium, .large])
    }

    private func digits(_ text: Binding<String>) -> Binding<String> {
        Binding(get: { text.wrappedValue }, set: { text.wrappedValue = String($0.filter(\.isNumber).prefix(8)) })
    }
}
