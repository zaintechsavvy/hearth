import SwiftUI

/// What one hold of Good night does, for the whole household: what it locks, closes, and turns off, and what it only checks.
struct BedtimeSettings: View {
    @Environment(SettingsModel.self) private var model
    @Environment(HomeStore.self) private var store

    private static let choices: [(key: WritableKeyPath<Bedtime, String>, title: String, symbol: String, options: [(String, String)])] = [
        (\.locks, "Locks", "lock", [("do", "Lock"), ("check", "Check Only"), ("skip", "Leave Alone")]),
        (\.doors, "Garage & Gates", "door.garage.closed", [("do", "Close"), ("check", "Check Only"), ("skip", "Leave Alone")]),
        (\.lights, "Lights", "lightbulb", [("do", "Turn Off"), ("skip", "Leave On")]),
        (\.alarm, "Alarm", "shield", [("do", "Arm"), ("check", "Check Only"), ("skip", "Leave Alone")]),
        (\.openings, "Windows & Doors", "window.vertical.closed", [("check", "Check"), ("skip", "Leave Alone")]),
    ]

    private var settings: Bedtime { store.snapshot?.bedtime ?? .none }
    private var owner: Bool { model.settings?.owner != false }

    var body: some View {
        GlassForm {
            if !settings.chosen, owner {
                Section {
                    Button { BedtimeStore(model: model, store: store).save(.usual) } label: { Label("Use Recommended", systemImage: "sparkles") }
                } footer: {
                    GlassFooter("Locks up, closes the garage, turns off the lights and arms the alarm.")
                }
            }
            Section {
                ForEach(Self.choices, id: \.title) { choice in
                    Picker(selection: Binding(get: { settings[keyPath: choice.key] }, set: { value in
                        var next = settings
                        next[keyPath: choice.key] = value
                        BedtimeStore(model: model, store: store).save(next)
                    })) {
                        ForEach(choice.options, id: \.0) { Text($0.1).tag($0.0) }
                    } label: {
                        Label(choice.title, systemImage: choice.symbol)
                    }
                }
            } footer: {
                GlassFooter(owner ? "What one hold of Good Night does, for everyone." : "Only the owner can change this.")
            }
            Section {
                NavigationLink { BedtimeAdvanced() } label: { Label("Advanced", systemImage: "slider.horizontal.3") }
            }
            ErrorSection()
        }
        .disabled(!owner)
        .calmChange(store.snapshot?.bedtime)
        .calmChange(model.error)
    }
}

/// Saves Good night to the server, and to the demo home on the device.
@MainActor
private struct BedtimeStore {
    let model: SettingsModel
    let store: HomeStore

    func save(_ next: Bedtime) {
        Task {
            if case .demo(let demo) = store.backend { demo.setBedtime(next) }
            await model.send("bedtime", "PUT", jsonBody(next))
        }
    }
}

/// Devices Good night also turns on or off, or never touches.
private struct BedtimeAdvanced: View {
    @Environment(SettingsModel.self) private var model
    @Environment(HomeStore.self) private var store

    private var settings: Bedtime { store.snapshot?.bedtime ?? .none }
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
        GlassForm {
            list("Also Turn On", "A porch light or night light, on for the night.", \.turnOn, switched) { var b = settings; b.turnOn = $0; b.turnOff.removeAll(where: $0.contains); return b }
            list("Also Turn Off", "Switches and fans, as well as the lights.", \.turnOff, switched.filter { $0.kind != "light" || settings.lights == "skip" }) { var b = settings; b.turnOff = $0; b.turnOn.removeAll(where: $0.contains); return b }
            list("Never Touch", "Left as they are, and never reported.", \.keep, keepable) { var b = settings; b.keep = $0; return b }
            ErrorSection()
        }
        .disabled(model.settings?.owner == false)
        .calmChange(store.snapshot?.bedtime)
        .calmChange(model.error)
        .glassTitle("Advanced")
    }

    private func list(_ title: String, _ footer: String, _ key: KeyPath<Bedtime, [String]>, _ choices: [Device], change: @escaping ([String]) -> Bedtime) -> some View {
        let ids = settings[keyPath: key]
        let chosen = ids.compactMap { id in devices.first { $0.id == id } }
        let left = choices.filter { !ids.contains($0.id) }
        let save = { (next: [String]) in BedtimeStore(model: model, store: store).save(change(next)) }
        return Section {
            ForEach(chosen) { device in
                TwoLine(title: device.name, detail: device.room)
                    .swipeActions { Button("Remove", role: .destructive) { save(ids.filter { $0 != device.id }) } }
                    .accessibilityAction(named: "Remove") { save(ids.filter { $0 != device.id }) }
            }
            if !left.isEmpty {
                Menu {
                    ForEach(left) { device in Button(device.room.map { "\(device.name), \($0)" } ?? device.name) { save(ids + [device.id]) } }
                } label: {
                    Label("Add Device", systemImage: "plus")
                }
            }
        } header: {
            GlassHeader(title)
        } footer: {
            GlassFooter(footer)
        }
    }
}
