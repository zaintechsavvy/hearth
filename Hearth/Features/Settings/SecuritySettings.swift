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
        SettingsPage(title: "Doors and alarm", description: "How opening the home is confirmed, for everyone.") {
            SettingsPanel {
                StackedRow(title: "Confirm unlocking, the garage, and the alarm",
                           meta: choice == "hold" ? "Hold the button down to act, so a stray tap does nothing." : "A household PIN, so children and visitors cannot open the home.") {
                    SegmentedChoice(options: [("hold", "Hold to confirm"), ("pin", "PIN")], selection: $choice)
                        .disabled(!owner)
                    if owner, choice == "pin" {
                        HStack(alignment: .bottom, spacing: 12) {
                            SettingsField(label: hasPin ? "New PIN" : "PIN") {
                                SecureField("", text: $pin).keyboardType(.numberPad).textContentType(.newPassword)
                            }
                            Button(hasPin ? "Change PIN" : "Set PIN") { save("pin", pin: pin) }.buttonStyle(.settings()).disabled(pin.count < 4)
                        }
                        Text("4 to 8 digits, shared by everyone in the household, guests included.").font(.subheadline).foregroundStyle(.secondary)
                    }
                    if !owner { Text("Only the owner can change this.").font(.subheadline).foregroundStyle(.secondary) }
                    if saved { Text("Saved.").font(.subheadline).foregroundStyle(.secondary) }
                }
            }
            SettingsError()
        }
        .onAppear { choice = model.settings?.security.method ?? store.snapshot?.openMethod ?? "hold" }
        .onChange(of: choice) { _, next in
            saved = false
            if owner, next != model.settings?.security.method, next == "hold" || hasPin { save(next, pin: nil) }
        }
        .onChange(of: pin) { _, next in pin = String(next.filter(\.isNumber).prefix(8)) }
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
