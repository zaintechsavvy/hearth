import Charts
import SwiftUI

/// A reading's history as a soft area under a smooth line, read again when the home changes. With `trend` the line is
/// tinted by whether the reading is rising or falling there; with `scrubs` a short hold reads off the point under the finger,
/// with a rule, a dot and a callout, then follows the drag, ticking as it moves from one reading to the next.
struct HistoryChart: View {
    let history: DeviceHistory?
    var tint: Color = .tile("teal")
    var axis = true
    var scrubs = false
    var trend: (rise: Color, fall: Color)?
    let format: (Double) -> String
    @Environment(\.scrollLock) private var lock
    @State private var selected: HistoryPoint?

    var body: some View {
        if let history, history.points.count > 1 {
            let low = history.points.map(\.v).min() ?? 0, high = history.points.map(\.v).max() ?? 1
            let pad = max(0.5, (high - low) * 0.15)
            Chart {
                ForEach(history.points, id: \.t) { point in
                    AreaMark(x: .value("Time", point.date), yStart: .value("Floor", low - pad), yEnd: .value("Value", point.v))
                        .interpolationMethod(.catmullRom)
                        .foregroundStyle(LinearGradient(colors: [tint.opacity(0.35), tint.opacity(0.02)], startPoint: .top, endPoint: .bottom))
                    LineMark(x: .value("Time", point.date), y: .value("Value", point.v))
                        .interpolationMethod(.catmullRom)
                        .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round))
                        .foregroundStyle(trend.map { Self.trendStyle(history.points, $0) } ?? AnyShapeStyle(tint))
                }
                if let selected {
                    RuleMark(x: .value("Time", selected.date))
                        .foregroundStyle(Color.primary.opacity(0.3))
                        .lineStyle(StrokeStyle(lineWidth: 1))
                    PointMark(x: .value("Time", selected.date), y: .value("Value", selected.v))
                        .symbolSize(70)
                        .foregroundStyle(Color.primary)
                }
            }
            .chartOverlay { proxy in
                if scrubs {
                    GeometryReader { geometry in
                        Rectangle().fill(.clear).contentShape(.rect)
                            .gesture(HoldThenDrag(duration: 0.15, changed: { drag in
                                lock?.locked = true
                                guard let plot = proxy.plotFrame, let date: Date = proxy.value(atX: drag.location.x - geometry[plot].origin.x) else { return }
                                pick(history.points.min { abs($0.date.timeIntervalSince(date)) < abs($1.date.timeIntervalSince(date)) })
                            }, ended: {
                                lock?.locked = false
                                selected = nil
                            }))
                        if let selected, let plot = proxy.plotFrame, let x = proxy.position(forX: selected.date) {
                            let frame = geometry[plot], width = geometry.size.width
                            callout(selected, history)
                                .fixedSize()
                                .alignmentGuide(.leading) { -min(max(0, frame.minX + x - $0.width / 2), width - $0.width) }
                                .frame(width: width, alignment: .topLeading)
                                .offset(y: frame.minY)
                                .allowsHitTesting(false)
                        }
                    }
                }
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

    private func callout(_ point: HistoryPoint, _ history: DeviceHistory) -> some View {
        let span = (history.points.last?.t ?? 0) - (history.points.first?.t ?? 0)
        let time = span > 86_400_000 * 1.5 ? point.date.formatted(.dateTime.weekday(.abbreviated).day().hour().minute()) : point.date.formatted(date: .omitted, time: .shortened)
        return VStack(spacing: 0) {
            Text(format(point.v)).font(.subheadline.weight(.semibold)).foregroundStyle(Color.primary)
            Text(time).font(.caption2).foregroundStyle(Color.secondary)
        }
        .monospacedDigit()
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .glassEffect(.regular, in: .capsule)
    }

    private func pick(_ point: HistoryPoint?) {
        guard let point, point != selected else { return }
        Haptics.tick()
        selected = point
    }

    /// Stops along the line, warm where the reading rises and cool where it falls, judged over a few readings either
    /// side so the small ripple of a heating cycle does not flicker the colour.
    private static func trendStyle(_ points: [HistoryPoint], _ colors: (rise: Color, fall: Color)) -> AnyShapeStyle {
        guard let first = points.first?.t, let last = points.last?.t, last > first else { return AnyShapeStyle(colors.rise) }
        let reach = max(1, points.count / 24)
        let stops = points.indices.map { index in
            let ahead = points[min(points.count - 1, index + reach)].v, behind = points[max(0, index - reach)].v
            return Gradient.Stop(color: ahead >= behind ? colors.rise : colors.fall, location: (points[index].t - first) / (last - first))
        }
        return AnyShapeStyle(LinearGradient(stops: stops, startPoint: .leading, endPoint: .trailing))
    }
}

extension HomeStore {
    func history(_ device: Device, range: String = "24h") async throws -> DeviceHistory {
        try await fetch(GadgetPaths.device(device.id, "history?range=\(range)")) { _ in DemoHome.history(device, range: range) }
    }
}
