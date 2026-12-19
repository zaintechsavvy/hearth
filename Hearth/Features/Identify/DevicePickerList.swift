import SwiftUI

/// One device chosen from a searchable list by room, with Identify above it. `none` names a choice of no device.
struct DevicePickerList: View {
    let devices: [Device]
    let selection: String?
    let none: String?
    let pick: (String?) -> Void
    @Environment(HomeStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var identifier: DeviceIdentifier
    @State private var showingSilent = false

    init(devices: [Device], selection: String?, none: String? = nil, identifying: Bool = false, pick: @escaping (String?) -> Void) {
        self.devices = devices
        self.selection = selection
        self.none = none
        self.pick = pick
        _identifier = State(initialValue: DeviceIdentifier(active: identifying))
    }

    var body: some View {
        let ids = Set(devices.map(\.id))
        let silent = query.isEmpty ? devices.filter { !$0.available && $0.id != selection } : []
        let shown = query.isEmpty ? devices.filter { $0.available || $0.id == selection } : devices.filter { "\($0.name) \($0.room ?? "")".localizedStandardContains(query) }
        let found = identifier.identified(shown)
        let rooms = Dictionary(grouping: shown.filter { !identifier.found.contains($0.id) }) { $0.room ?? "Other" }.sorted { $0.key < $1.key }
        List {
            Section { IdentifyControls(identifier: identifier) }
            if !found.isEmpty {
                Section("Identified") {
                    ForEach(found) { row($0, room: true) }
                }
            }
            if let none, query.isEmpty {
                Section {
                    choice(nil) {
                        Text(none).foregroundStyle(.primary)
                        Spacer()
                    }
                }
            }
            ForEach(rooms, id: \.key) { room, members in
                Section(room) {
                    ForEach(members) { row($0, room: false) }
                }
            }
            if !silent.isEmpty {
                Section { NotRespondingToggle(count: silent.count, shown: $showingSilent) }
                    .listRowBackground(Color.clear)
                if showingSilent {
                    Section("Not responding") { ForEach(silent.sorted { $0.name < $1.name }) { row($0, room: true) } }
                }
            }
        }
        .identifying(identifier, among: (store.snapshot?.devices ?? []).filter { ids.contains($0.id) })
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always))
        .navigationTitle("Device")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func row(_ device: Device, room: Bool) -> some View {
        choice(device.id) {
            VStack(alignment: .leading, spacing: Space.xxs) {
                Text(device.name).foregroundStyle(.primary)
                if room, let name = device.room { Text(name).font(.subheadline).foregroundStyle(.secondary) }
            }
            .opacity(device.available ? 1 : 0.6)
            Spacer()
            Text(device.available ? device.state.text : "No response").font(.subheadline).foregroundStyle(.secondary).contentTransition(.opacity)
        }
        .identifiedRow(identifier.isFlashing(device.id))
    }

    private func choice<Label: View>(_ id: String?, @ViewBuilder label: () -> Label) -> some View {
        Button {
            Haptics.tick()
            pick(id)
            dismiss()
        } label: {
            HStack {
                label()
                if id == selection { Image(systemName: "checkmark").fontWeight(.semibold).foregroundStyle(.tint) }
            }
        }
        .accessibilityAddTraits(id == selection ? .isSelected : [])
    }
}
