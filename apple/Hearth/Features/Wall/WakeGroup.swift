import Foundation

/// The kinds of device that can wake a resting wall screen, in the order the Wake on checklist lists them.
enum WakeGroup: CaseIterable {
    case garages, openings, locks, presence, doorbells

    init?(_ device: Device) {
        switch device {
        case .cover(let cover) where ["garage", "gate", "door"].contains(cover.coverClass): self = .garages
        case .binarySensor(let sensor) where sensor.sensorClass == "garage": self = .garages
        case .binarySensor(let sensor) where ["door", "window", "opening"].contains(sensor.sensorClass): self = .openings
        case .binarySensor(let sensor) where ["motion", "occupancy", "presence"].contains(sensor.sensorClass): self = .presence
        case .lock: self = .locks
        case .event(let event) where event.eventClass == "doorbell": self = .doorbells
        default: return nil
        }
    }

    var title: String {
        switch self {
        case .garages: "Garage doors and gates"
        case .openings: "Doors and windows"
        case .locks: "Locks"
        case .presence: "Motion and presence"
        case .doorbells: "Doorbells"
        }
    }

    /// Doors, locks, garages and gates, which woke the screen before it had a list.
    var entry: Bool { self == .garages || self == .openings || self == .locks }
}

extension WallSettings {
    /// The devices whose changes wake the screen: the saved list, or before there is one, what woke it before the list
    /// existed, so a tablet behaves as it did until someone edits it.
    func waking(_ devices: [Device]) -> Set<String> {
        if let wakeOn { return Set(wakeOn) }
        return Set(devices.filter { device in
            switch WakeGroup(device) {
            case .presence: wakeSensors.contains(device.id)
            case .doorbells: doorbellCall
            case let group?: group.entry
            case nil: false
            }
        }.map(\.id))
    }

    /// Whether `device`, now in `state` after `before`, wakes the screen: a ticked device opening or closing, locking or
    /// unlocking, or ringing, or a ticked sensor seeing someone. A sensor going clear does not.
    func wakes(_ device: Device, from before: String, to state: String, chosen: Set<String>) -> Bool {
        guard before != state, chosen.contains(device.id), let group = WakeGroup(device) else { return false }
        return group == .presence ? state == "on" : true
    }
}
