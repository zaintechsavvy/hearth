import SwiftUI

/// Lights this device leaves out of the Home header's "N lights on", by device id.
@MainActor
@Observable
final class HeaderLights {
    static let shared = HeaderLights()
    private static let key = "headerMutedLights"

    var muted: Set<String> {
        didSet { UserDefaults.standard.set(muted.sorted(), forKey: Self.key) }
    }

    private init() {
        muted = Set(UserDefaults.standard.stringArray(forKey: Self.key) ?? [])
    }

    func counts(_ device: Device) -> Bool { !muted.contains(device.id) }
}

/// Every light by room, each switched into or out of the header's count, with Identify to find one by switching it.
struct HeaderLightsSettings: View {
    @Environment(HomeStore.self) private var store
    @State private var identifier = DeviceIdentifier()
    private let lights = HeaderLights.shared

    var body: some View {
        let all = (store.snapshot?.devices ?? []).filter { $0.kind == "light" }
        let found = identifier.identified(all)
        let order = store.snapshot?.rooms ?? []
        let rooms = Dictionary(grouping: all.filter { !identifier.found.contains($0.id) }) { $0.room ?? "Other" }
            .sorted { (order.firstIndex(of: $0.key) ?? order.count, $0.key) < (order.firstIndex(of: $1.key) ?? order.count, $1.key) }
        GlassForm {
            Section {
                IdentifyControls(identifier: identifier)
                HStack {
                    Button("Select All") { choose([]) }.disabled(lights.muted.isEmpty)
                    Spacer()
                    Button("Select None") { choose(Set(all.map(\.id))) }.disabled(all.allSatisfy { !lights.counts($0) })
                }
                .buttonStyle(.borderless)
            } footer: {
                GlassFooter("Muted lights still work; they just don't count in 'N lights on'.")
            }
            if !found.isEmpty {
                Section { ForEach(found) { row($0, room: true) } } header: { GlassHeader("Identified") }
            }
            ForEach(rooms, id: \.key) { room, members in
                Section { ForEach(members) { row($0, room: false) } } header: { GlassHeader(room) }
            }
        }
        .identifying(identifier, among: all)
        .calmChange(lights.muted)
    }

    private func row(_ device: Device, room: Bool) -> some View {
        Toggle(isOn: Binding(get: { lights.counts(device) }, set: { on in
            if on { lights.muted.remove(device.id) } else { lights.muted.insert(device.id) }
        })) {
            TwoLine(title: device.name, detail: room ? [device.room, device.state.text].compactMap(\.self).joined(separator: " · ") : device.state.text)
                .contentTransition(.opacity)
        }
        .accessibilityIdentifier("count-\(device.id)")
        .identifiedRow(identifier.isFlashing(device.id), background: .clear)
    }

    private func choose(_ muted: Set<String>) {
        Haptics.tick()
        lights.muted = muted
    }
}
