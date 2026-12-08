import SwiftUI

/// How unlocking a door, opening the garage, or disarming the alarm is confirmed, for everyone in the home.
struct SecuritySettings: View {
    @Environment(SettingsModel.self) private var model
    @Environment(HomeStore.self) private var store
    @State private var choice = "hold"
    @State private var pin = ""
    @State private var saved = false

    private var owner: Bool { model.settings?.owner == true }
    private var hasPin: Bool { model.settings?.security.hasPin == true }

    var body: some View {
        Form {
            Section {
                Picker("Confirm with", selection: $choice) {
                    Text("Hold to confirm").tag("hold")
                    Text("PIN").tag("pin")
                }
                .pickerStyle(.segmented)
                .disabled(!owner)
                .onChange(of: choice) { _, next in
                    saved = false
                    if owner, next != model.settings?.security.method, next == "hold" || hasPin { save(next, pin: nil) }
                }
                if owner, choice == "pin" {
                    SecureField(hasPin ? "New PIN" : "PIN", text: $pin)
                        .keyboardType(.numberPad)
                        .textContentType(.newPassword)
                        .onChange(of: pin) { _, next in pin = String(next.filter(\.isNumber).prefix(8)) }
                    Button(hasPin ? "Change PIN" : "Set PIN") { save("pin", pin: pin) }.disabled(pin.count < 4)
                }
            } header: {
                Text("Unlock, open the garage, and disarm with")
            } footer: {
                Text(!owner ? "Only the owner can change this." : choice == "hold" ? "Hold a button for a second, so a stray tap does nothing." : "A household PIN, so children and visitors cannot open the home. 4 to 8 digits, shared by everyone in the household, guests included.")
            }
            if saved { Section { Label("Saved", systemImage: "checkmark").foregroundStyle(.green) } }
            SettingsError()
        }
        .navigationTitle("Doors and alarm")
        .onAppear { choice = model.settings?.security.method ?? store.snapshot?.openMethod ?? "hold" }
    }

    private func save(_ method: String, pin: String?) {
        Task {
            var body: [String: JSONValue] = ["method": .string(method)]
            if let pin { body["pin"] = .string(pin) }
            let length = pin?.count
            let done = await model.send("security", "PUT", body) { settings in
                settings.security = .init(method: method, hasPin: settings.security.hasPin || pin != nil)
            }
            if case .demo(let demo) = store.backend, done != nil { demo.setOpenMethod(method, pinLength: method == "pin" ? length ?? 4 : nil); await store.refresh() }
            saved = done != nil
            if done != nil { self.pin = "" }
        }
    }
}
