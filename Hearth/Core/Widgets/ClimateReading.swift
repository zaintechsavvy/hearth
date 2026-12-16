import SwiftUI

/// A thermostat as the widgets read it: its target, the room's reading, and the tone the dashboard tints it with.
struct ClimateReading: Sendable, Hashable {
    enum Tone: Sendable { case warm, cool, neutral, off }

    var item: DeviceItem
    var name: String
    var current: Double?
    var target: Double?
    var range: ClosedRange<Double>
    var mode: String
    var tone: Tone
    var status: String

    init(_ thermostat: Entity<Thermostat>) {
        let e = thermostat.fields
        let off = e.mode == "off" || !thermostat.available
        let demand = (e.target ?? 0) - (e.current ?? e.target ?? 0)
        let heating = !off && (e.action == "heating" || e.action == nil && ["heat", "auto"].contains(e.mode) && demand > 0.3)
        let cooling = !off && (e.action == "cooling" || e.action == nil && ["cool", "auto"].contains(e.mode) && demand < -0.3)
        item = DeviceItem(.thermostat(thermostat))
        name = thermostat.name
        current = e.current
        target = off ? nil : e.target
        range = e.min...max(e.min + 1, e.max)
        mode = e.mode
        tone = off ? .off : heating || e.mode == "heat" ? .warm : cooling || e.mode == "cool" ? .cool : .neutral
        status = !thermostat.available ? "Not responding" : off ? "Off" : heating ? "Heating" : cooling ? "Cooling" : e.mode == "dry" ? "Drying" : e.mode == "fan" ? "Fan only" : "Holding"
    }

    var color: Color? {
        switch tone {
        case .warm: .warm
        case .cool: .cool
        default: nil
        }
    }

    var symbol: String { ["off": "power", "heat": "flame", "cool": "snowflake", "auto": "thermometer.sun", "dry": "drop", "fan": "fan"][mode] ?? "thermometer.medium" }

    var indoor: String? { current.map { "\(Temperature.format($0))° inside" } }

    func canStep(warmer: Bool) -> Bool {
        guard let target else { return false }
        return warmer ? target < range.upperBound : target > range.lowerBound
    }
}
