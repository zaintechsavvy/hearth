import SwiftUI

/// A tile's Show when: a device's state, one kind of screen, or both. Each change saves itself.
struct ShowWhenPicker: View {
    let tileId: String
    let editor: DashboardEditor
    let snapshot: HomeSnapshot

    private var when: TileWhen { editor.tile(tileId)?.when ?? TileWhen() }

    private var devices: [Device] {
        snapshot.devices
            .filter { !TileConditions.states($0).isEmpty && $0.base.isAuxiliary != true }
            .sorted { $0.name.localizedCompare($1.name) == .orderedAscending }
    }

    var body: some View {
        Form {
            Section {
                Picker("Device", selection: Binding(get: { when.device?.id }, set: pick)) {
                    Text("Any time").tag(String?.none)
                    if let id = when.device?.id, snapshot.device(id) == nil { Text("A device that is gone").tag(Optional(id)) }
                    ForEach(devices) { device in
                        Text([device.name, device.room].compactMap(\.self).joined(separator: " · ")).tag(Optional(device.id))
                    }
                }
                .pickerStyle(.navigationLink)
                if let rule = when.device, let device = snapshot.device(rule.id) {
                    Picker("Is", selection: Binding(get: { rule.state }, set: { state in change { $0.device?.state = state; $0.device?.value = Self.measured(state) ? rule.value ?? 20 : nil } })) {
                        ForEach(TileConditions.states(device), id: \.self) { Text(TileConditions.words[$0] ?? $0).tag($0) }
                    }
                    if Self.measured(rule.state) {
                        LabeledContent("Value") {
                            TextField("Value", value: Binding(get: { rule.value ?? 20 }, set: { value in change { $0.device?.value = value } }), format: .number)
                                .keyboardType(.decimalPad)
                                .multilineTextAlignment(.trailing)
                        }
                    }
                }
            }
            Section {
                Picker("Screen", selection: Binding(get: { when.screen }, set: { screen in change { $0.screen = screen } })) {
                    Text("Every screen").tag(String?.none)
                    ForEach(TileConditions.screens, id: \.value) { Text($0.label).tag(Optional($0.value)) }
                }
            } footer: {
                Text("While this does not hold, the tile is hidden and the tiles around it close up. You still see it while editing.")
            }
        }
        .scrollContentBackground(.hidden)
        .navigationTitle("Show When")
        .navigationBarTitleDisplayMode(.inline)
    }

    private static func measured(_ state: String) -> Bool { state == "above" || state == "below" }

    private func pick(_ id: String?) {
        let state = snapshot.device(id).flatMap { TileConditions.states($0).first }
        change { when in when.device = id.flatMap { id in state.map { TileWhen.Rule(id: id, state: $0, value: Self.measured($0) ? 20 : nil) } } }
    }

    private func change(_ edit: (inout TileWhen) -> Void) {
        var next = when
        edit(&next)
        editor.setWhen(tileId, next)
    }

    static func summary(_ when: TileWhen?, in snapshot: HomeSnapshot) -> String {
        var parts: [String] = []
        if let rule = when?.device {
            let name = snapshot.device(rule.id)?.name ?? "A device that is gone"
            let state = (TileConditions.words[rule.state] ?? rule.state).lowercased()
            parts.append(measured(rule.state) ? "\(name) is \(state) \(rule.value.map { $0.formatted() } ?? "")" : "\(name) is \(state)")
        }
        if let screen = when?.screen { parts.append(TileConditions.screens.first { $0.value == screen }?.label ?? screen) }
        return parts.isEmpty ? "Always" : parts.joined(separator: " · ")
    }
}
