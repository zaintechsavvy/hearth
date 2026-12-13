import SwiftUI

/// Finds a device by someone switching or pressing it: while `active`, each watched device whose state changes moves to
/// the front of `found`, which keeps the three most recent. Readings that drift on their own never count.
@MainActor
@Observable
final class DeviceIdentifier {
    var active: Bool
    private(set) var found: [String] = []
    private(set) var flash: String?
    @ObservationIgnored private(set) var watched: [Device] = []

    init(active: Bool = false) {
        self.active = active
    }

    func identified<Item: Identifiable>(_ items: [Item]) -> [Item] where Item.ID == String {
        found.compactMap { id in items.first { $0.id == id } }
    }

    func isFlashing(_ id: String) -> Bool { flash == id }

    fileprivate func compare(_ old: [Device], _ new: [Device]) {
        watched = new
        guard active else { return }
        let before = Dictionary(old.compactMap { device in Self.touch(device).map { (device.id, $0) } }, uniquingKeysWith: { first, _ in first })
        let touched = new.filter { device in before[device.id].map { $0 != Self.touch(device) } ?? false }
        guard let latest = touched.first else { return }
        for device in touched.reversed() { found = [device.id] + found.filter { $0 != device.id }.prefix(2) }
        Haptics.press()
        flash = latest.id
        Task {
            try? await Task.sleep(for: .seconds(1.5))
            if flash == latest.id { flash = nil }
        }
    }

    /// What someone changes at a device. Sensors, people and lists have nothing to change, and a thermostat's reading is left out.
    private static func touch(_ device: Device) -> String? {
        switch device {
        case .light(let e): "\(e.on) \(e.brightness)"
        case .switch(let e): "\(e.on)"
        case .fan(let e): "\(e.on) \(e.speed)"
        case .thermostat(let e): "\(e.mode) \(e.target ?? 0)"
        case .lock(let e): e.state
        case .cover(let e): e.state
        case .binarySensor(let e): "\(e.active)"
        case .event(let e): e.last ?? ""
        case .mediaPlayer(let e): e.state
        case .vacuum(let e): e.state
        case .alarm(let e): e.state
        default: nil
        }
    }
}

extension View {
    /// Watches `devices` for `identifier` and animates what it finds.
    func identifying(_ identifier: DeviceIdentifier, among devices: [Device]) -> some View {
        onChange(of: devices, initial: true) { old, new in identifier.compare(old, new) }
            .animation(Motion.reduced(.smooth), value: identifier.found)
            .animation(Motion.fade, value: identifier.flash)
    }

    /// The tint a row takes for a moment once it is identified.
    func identifiedHighlight(_ on: Bool) -> some View {
        background(Color.accentColor.opacity(on ? 0.18 : 0))
    }

    /// `identifiedHighlight` for a row of a `List` or `Form`, which keeps `background` otherwise.
    func identifiedRow(_ on: Bool, background: Color? = nil) -> some View {
        listRowBackground(on ? Color.accentColor.opacity(0.18) : background)
    }
}

/// Start Identifying, which reads Stop Identifying while on, with what to do beneath it.
struct IdentifyControls: View {
    let identifier: DeviceIdentifier
    @Environment(HomeStore.self) private var store

    var body: some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            Button(identifier.active ? "Stop Identifying" : "Start Identifying", systemImage: identifier.active ? "stop.circle" : "dot.radiowaves.left.and.right", action: toggle)
                .buttonStyle(.glass)
                .accessibilityIdentifier("identify")
            if identifier.active {
                Label("Turn a device on or off, or press a button…", systemImage: "hand.tap")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .transition(Motion.arrive)
                    .accessibilityIdentifier("identify-hint")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .animation(Motion.reduced(Motion.fade), value: identifier.active)
    }

    /// The demo home has nothing to press, so starting there switches one of the listed lights or switches a moment later.
    private func toggle() {
        Haptics.tick()
        identifier.active.toggle()
        guard identifier.active, store.isDemo,
              let id = identifier.watched.last(where: { !$0.isHomeKit && ["light", "switch", "fan"].contains($0.kind) })?.id else { return }
        Task {
            try? await Task.sleep(for: .seconds(2))
            guard identifier.active, let device = store.snapshot?.device(id) else { return }
            try? await store.send(device, .power(!device.isOn))
        }
    }
}
