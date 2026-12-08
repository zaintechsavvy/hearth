import SwiftUI

struct TodoItem: Codable, Hashable, Sendable, Identifiable {
    var uid: String
    var summary: String
    var done: Bool

    var id: String { uid }
}

struct HistoryPoint: Codable, Hashable, Sendable {
    var t: Double
    var v: Double

    var date: Date { Date(timeIntervalSince1970: t / 1000) }
}

struct DeviceHistory: Codable, Hashable, Sendable {
    var points: [HistoryPoint]
    var min: Double?
    var max: Double?
    var average: Double?
}

struct VacuumArea: Codable, Hashable, Sendable, Identifiable {
    var id: String
    var name: String
}

struct VacuumAreas: Codable, Sendable {
    var areas: [VacuumArea]
}

enum GadgetPaths {
    static func device(_ id: String, _ rest: String) -> String {
        "/api/devices/\(id.addingPercentEncoding(withAllowedCharacters: .alphanumerics.union(CharacterSet(charactersIn: "-._~"))) ?? id)/\(rest)"
    }
}

enum Reading {
    static func format(_ sensor: Entity<Sensor>, _ value: Double?) -> String {
        guard let value else { return "—" }
        let shown = Temperature.format((value * 10).rounded() / 10)
        if sensor.sensorClass == "temperature" { return "\(shown)°" }
        return sensor.unit == "%" ? "\(shown)%" : "\(shown)\(sensor.unit.map { " \($0)" } ?? "")"
    }

    static func watts(_ value: Double) -> String {
        value >= 1000 ? String(format: "%.1f kW", value / 1000) : "\(Int(value.rounded())) W"
    }
}

/// A round glass button with a word under it, as the web's vacuum actions are laid out.
struct RoundAction: View {
    let label: String
    let symbol: String
    var disabled = false
    var size: CGFloat = 40
    let action: () -> Void

    var body: some View {
        Button {
            Haptics.tap()
            action()
        } label: {
            VStack(spacing: 5) {
                Image(systemName: symbol).font(.system(size: size * 0.4, weight: .medium)).frame(width: size, height: size).glassEffect(.regular.interactive(), in: .circle)
                Text(label).font(.caption2.weight(.medium)).foregroundStyle(.secondary)
            }
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .opacity(disabled ? 0.45 : 1)
    }
}

/// A pill to pick from a few choices, filled while it is the one chosen.
struct ChoiceChip: View {
    let label: String
    var symbol: String?
    var selected = false
    let action: () -> Void

    var body: some View {
        let button = Button {
            Haptics.tick()
            action()
        } label: {
            Label { Text(label) } icon: { if let symbol { Image(systemName: symbol) } }
                .font(.subheadline.weight(.medium))
                .lineLimit(1)
        }
        if selected {
            button.buttonStyle(.glassProminent).tint(Color(uiColor: .label)).foregroundStyle(Color(uiColor: .systemBackground))
        } else {
            button.buttonStyle(.glass)
        }
    }
}

struct SheetSection<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.caption.weight(.medium)).foregroundStyle(.secondary)
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
