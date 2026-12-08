import SwiftUI

/// What one hold of Good night does, for the whole household: what it locks, closes, and turns off, and what it only checks.
struct BedtimeSettings: View {
    @Environment(SettingsModel.self) private var model
    @Environment(HomeStore.self) private var store

    private static let choices: [(key: WritableKeyPath<Bedtime, String>, title: String, detail: String, options: [(String, String)])] = [
        (\.locks, "Locks", "Doors with a smart lock.", [("do", "Lock them"), ("check", "Only check"), ("skip", "Leave alone")]),
        (\.doors, "Garage doors and gates", "Anything with a motor that opens the home.", [("do", "Close them"), ("check", "Only check"), ("skip", "Leave alone")]),
        (\.lights, "Lights", "Every light that is on.", [("do", "Turn off"), ("skip", "Leave on")]),
        (\.alarm, "Alarm", "Armed for the night, or home when it has no night mode.", [("do", "Arm it"), ("check", "Only check"), ("skip", "Leave alone")]),
        (\.openings, "Windows and doors", "Sensors on doors and windows, which can only be checked.", [("check", "Check"), ("skip", "Leave alone")]),
    ]

    private var settings: Bedtime { store.snapshot?.bedtime ?? .none }
    private var owner: Bool { model.settings?.owner != false }
    private var devices: [Device] { store.snapshot?.devices ?? [] }
    private var switched: [Device] { devices.filter { ["light", "switch", "fan"].contains($0.kind) } }
    private var keepable: [Device] {
        devices.filter { device in
            switch device {
            case .lock, .light, .switch, .fan, .alarm: true
            case .cover(let e): ["garage", "gate", "door"].contains(e.coverClass)
            case .binarySensor(let e): ["door", "window", "garage", "opening"].contains(e.sensorClass)
            case .thermostat, .sensor, .event, .scene, .mediaPlayer, .person, .vacuum, .todo: false
            case .other(let kind, _): kind == "alarm"
            }
        }
    }

    var body: some View {
        Form {
            if !settings.chosen {
                Section {
                    SettingRow(title: "Nothing chosen yet", detail: "Start from the usual: lock up, close the garage, turn off the lights, arm the alarm, and check the windows.")
                    Button("Use the usual") { save(.usual) }
                }
            }
            ForEach(Self.choices, id: \.title) { choice in
                Section {
                    Picker(choice.title, selection: Binding(get: { settings[keyPath: choice.key] }, set: { value in var next = settings; next[keyPath: choice.key] = value; save(next) })) {
                        ForEach(choice.options, id: \.0) { Text($0.1).tag($0.0) }
                    }
                    .pickerStyle(.segmented)
                } header: {
                    Text(choice.title)
                } footer: {
                    Text(choice.detail)
                }
            }
            .disabled(!owner)
            MoreOptions {
                list("Also turn on", "A porch light or a night light, turned on for the night.", \.turnOn, switched) { next in var b = settings; b.turnOn = next; b.turnOff.removeAll(where: next.contains); return b }
                list("Also turn off", "Switches and fans, as well as the lights.", \.turnOff, switched.filter { $0.kind != "light" || settings.lights == "skip" }) { next in var b = settings; b.turnOff = next; b.turnOn.removeAll(where: next.contains); return b }
                list("Never touch", "Left exactly as they are, and never reported.", \.keep, keepable) { next in var b = settings; b.keep = next; return b }
            }
            .disabled(!owner)
            if !owner { Section { Text("Only the owner can change this.").foregroundStyle(.secondary) } }
            SettingsError()
        }
        .navigationTitle("Good night")
    }

    @ViewBuilder private func list(_ title: String, _ detail: String, _ key: KeyPath<Bedtime, [String]>, _ choices: [Device], change: @escaping ([String]) -> Bedtime) -> some View {
        let ids = settings[keyPath: key]
        VStack(alignment: .leading, spacing: 8) {
            SettingRow(title: title, detail: detail)
            ForEach(ids.compactMap { id in devices.first { $0.id == id } }) { device in
                HStack {
                    Text([device.name, device.room].compactMap(\.self).joined(separator: " · ")).font(.subheadline)
                    Spacer()
                    Button("Take \(device.name) off \(title.lowercased())", systemImage: "xmark.circle.fill") { save(change(ids.filter { $0 != device.id })) }
                        .labelStyle(.iconOnly)
                        .foregroundStyle(.secondary)
                        .buttonStyle(.plain)
                }
            }
            let left = choices.filter { !ids.contains($0.id) }
            if !left.isEmpty {
                Menu("Add a device") {
                    ForEach(left) { device in
                        Button([device.name, device.room].compactMap(\.self).joined(separator: " · ")) { save(change(ids + [device.id])) }
                    }
                }
            }
        }
        .padding(.vertical, 4)
    }

    private func save(_ next: Bedtime) {
        guard let data = try? JSONEncoder().encode(next), let body = try? JSONDecoder().decode([String: JSONValue].self, from: data) else { return }
        Task {
            if case .demo(let demo) = store.backend { demo.setBedtime(next) }
            await model.send("bedtime", "PUT", body)
        }
    }
}
