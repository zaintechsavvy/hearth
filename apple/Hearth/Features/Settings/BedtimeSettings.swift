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
        SettingsPage(title: "Good night", description: "What one hold of Good night does, for everyone.") {
            SettingsPanel {
                if !settings.chosen {
                    PanelRow(title: "Nothing chosen yet", meta: "Start from the usual: lock up, close the garage, turn off the lights, arm the alarm, and check the windows.") {
                        Button("Use the usual") { save(.usual) }.buttonStyle(.settings())
                    }
                }
                ForEach(Self.choices, id: \.title) { choice in
                    ChoiceRow(title: choice.title, meta: choice.detail, options: choice.options,
                              selection: Binding(get: { settings[keyPath: choice.key] }, set: { value in var next = settings; next[keyPath: choice.key] = value; save(next) }))
                }
                MoreOptions {
                    list("Also turn on", "A porch light or a night light, turned on for the night.", \.turnOn, switched) { next in var b = settings; b.turnOn = next; b.turnOff.removeAll(where: next.contains); return b }
                    list("Also turn off", "Switches and fans, as well as the lights.", \.turnOff, switched.filter { $0.kind != "light" || settings.lights == "skip" }) { next in var b = settings; b.turnOff = next; b.turnOn.removeAll(where: next.contains); return b }
                    list("Never touch", "Left exactly as they are, and never reported.", \.keep, keepable) { next in var b = settings; b.keep = next; return b }
                }
                if !owner { Text("Only the owner can change this.").font(.subheadline).foregroundStyle(.secondary).rowInsets() }
            }
            .disabled(!owner)
            SettingsError()
        }
    }

    private func list(_ title: String, _ detail: String, _ key: KeyPath<Bedtime, [String]>, _ choices: [Device], change: @escaping ([String]) -> Bedtime) -> some View {
        let ids = settings[keyPath: key]
        let label = { (device: Device) in [device.name, device.room, device.state.text].compactMap(\.self).filter { !$0.isEmpty }.joined(separator: " · ") }
        let left = choices.filter { !ids.contains($0.id) }
        return StackedRow(title: title, meta: detail) {
            let chosen = ids.compactMap { id in devices.first { $0.id == id } }
            if !chosen.isEmpty {
                FlowLayout(spacing: 8) {
                    ForEach(chosen) { device in
                        HStack(spacing: 4) {
                            let rest = [device.room, device.state.text].compactMap(\.self).filter { !$0.isEmpty }.map { " · \($0)" }.joined()
                            Text("\(device.name)\(Text(rest).foregroundStyle(.secondary))")
                            Button("Take \(device.name) off \(title.lowercased())", systemImage: "xmark") { save(change(ids.filter { $0 != device.id })) }
                                .labelStyle(.iconOnly)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                                .frame(width: 24, height: 24)
                                .buttonStyle(.plain)
                        }
                        .font(.subheadline)
                        .padding(.leading, 12)
                        .padding(.trailing, 4)
                        .frame(minHeight: 32)
                        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(SettingsInk.well))
                    }
                }
            }
            if !left.isEmpty, owner {
                SettingsMenu(title: "Choose a device") {
                    ForEach(left) { device in Button(label(device)) { save(change(ids + [device.id])) } }
                }
            }
        }
    }

    private func save(_ next: Bedtime) {
        guard let data = try? JSONEncoder().encode(next), let body = try? JSONDecoder().decode([String: JSONValue].self, from: data) else { return }
        Task {
            if case .demo(let demo) = store.backend { demo.setBedtime(next) }
            await model.send("bedtime", "PUT", body)
        }
    }
}
