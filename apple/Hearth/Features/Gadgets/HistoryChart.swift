import Charts
import SwiftUI

/// A reading's history as a soft area under a smooth line, read again when the home changes.
struct HistoryChart: View {
    let history: DeviceHistory?
    var tint: Color = .tile("teal")
    var axis = true
    let format: (Double) -> String

    var body: some View {
        if let history, history.points.count > 1 {
            let low = history.points.map(\.v).min() ?? 0, high = history.points.map(\.v).max() ?? 1
            let pad = max(0.5, (high - low) * 0.15)
            Chart(history.points, id: \.t) { point in
                AreaMark(x: .value("Time", point.date), yStart: .value("Floor", low - pad), yEnd: .value("Value", point.v))
                    .interpolationMethod(.catmullRom)
                    .foregroundStyle(LinearGradient(colors: [tint.opacity(0.35), tint.opacity(0.02)], startPoint: .top, endPoint: .bottom))
                LineMark(x: .value("Time", point.date), y: .value("Value", point.v))
                    .interpolationMethod(.catmullRom)
                    .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round))
                    .foregroundStyle(tint)
            }
            .chartYScale(domain: (low - pad)...(high + pad))
            .chartYAxis(axis ? .automatic : .hidden)
            .chartXAxis(axis ? .automatic : .hidden)
            .chartYAxis {
                if axis { AxisMarks(position: .trailing, values: .automatic(desiredCount: 3)) { value in
                    AxisGridLine().foregroundStyle(Color.primary.opacity(0.08))
                    AxisValueLabel { if let number = value.as(Double.self) { Text(format(number)) } }
                } }
            }
        } else {
            Text(history == nil ? "Loading" : "No readings yet").font(.caption).foregroundStyle(.secondary).frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

extension HomeStore {
    func history(_ device: Device, range: String = "24h") async throws -> DeviceHistory {
        try await fetch(GadgetPaths.device(device.id, "history?range=\(range)")) { _ in DemoHome.history(device, range: range) }
    }
}
