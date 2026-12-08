import SwiftUI

/// The next buses and trains from the chosen stops, soonest first, with live times marked.
struct DeparturesTile: View {
    let tile: Tile
    @Environment(HomeStore.self) private var store
    @Environment(\.openTile) private var open
    @State private var departures: [Departure]?
    @State private var error: String?

    private static let rows = ["2x2": 4, "2x3": 7, "4x2": 8]
    private var stops: [TransitStop] { tile.options.stops ?? [] }

    var body: some View {
        Group {
            if store.snapshot?.transitReady != true || stops.isEmpty {
                VStack(spacing: 6) {
                    TileBadge(symbol: "bus", tone: .on, tint: Color(hex: "#16a34a"))
                    Text("Choose your stops").font(.subheadline.weight(.medium))
                    Text(store.snapshot?.transitReady == true ? "Buses and trains near home" : "Free with a Transitland key").font(.caption).foregroundStyle(.secondary)
                }
                .multilineTextAlignment(.center)
                .padding()
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    DeparturesHeader(stops: stops, sample: store.snapshot?.transitSample == true)
                    TimelineView(.periodic(from: .now, by: 15)) { context in
                        DepartureRows(departures: departures, error: error, stops: stops, limit: Self.rows[tile.size.description] ?? 4, now: context.date, wide: tile.size.columns >= 4)
                    }
                    Spacer(minLength: 0)
                }
                .padding(16)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        }
        .clipped()
        .tileSurface(.rest)
        .tileGesture(onTap: { open(tile.id) }, onHold: { open(tile.id) })
        .task(id: stops) {
            guard !stops.isEmpty else { return }
            while !Task.isCancelled {
                do { departures = try await DepartureRows.load(store, stops); error = nil } catch { self.error = error.localizedDescription }
                try? await Task.sleep(for: .seconds(30))
            }
        }
    }
}

struct DeparturesHeader: View {
    let stops: [TransitStop]
    let sample: Bool

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "bus").font(.system(size: 13, weight: .medium)).foregroundStyle(Color(hex: "#16a34a"))
                .frame(width: 28, height: 28).background(Circle().fill(Color(hex: "#16a34a").opacity(0.16)))
            Text(stops.count == 1 ? stops[0].name : "\(stops.count) stops").font(.subheadline.weight(.medium)).lineLimit(1)
            Spacer(minLength: 0)
            if sample { Text("Sample times").font(.caption2.weight(.medium)).foregroundStyle(.secondary).padding(.horizontal, 8).padding(.vertical, 3).background(Capsule().fill(Color.primary.opacity(0.07))) }
        }
    }
}

struct DepartureRows: View {
    let departures: [Departure]?
    let error: String?
    let stops: [TransitStop]
    let limit: Int
    let now: Date
    var wide = false

    static func load(_ store: HomeStore, _ stops: [TransitStop]) async throws -> [Departure] {
        let json = (try? String(decoding: JSONEncoder().encode(stops), as: UTF8.self)) ?? "[]"
        let query = json.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? ""
        return try await store.fetch("/api/transit/departures?stops=\(query)") { _ in DepartureList(departures: DemoHome.departures(stops)) }.departures
    }

    var body: some View {
        if let error, departures == nil {
            Text(error).font(.footnote).foregroundStyle(.secondary)
        } else if let departures {
            let rows = departures.filter { !$0.canceled || (ISO8601.parse($0.at) ?? now) > now }.prefix(limit)
            if rows.isEmpty {
                Text("Nothing leaves in the next hour and a half.").font(.footnote).foregroundStyle(.secondary)
            } else {
                let columns = wide ? [GridItem(.flexible(), spacing: 16), GridItem(.flexible(), spacing: 16)] : [GridItem(.flexible())]
                LazyVGrid(columns: columns, alignment: .leading, spacing: 8) {
                    ForEach(Array(rows)) { item in row(item) }
                }
            }
        } else {
            Text("Checking the timetable").font(.footnote).foregroundStyle(.secondary)
        }
    }

    private func row(_ item: Departure) -> some View {
        let tint = item.color.map(Color.init(hex:)) ?? Color.primary.opacity(0.12)
        return HStack(spacing: 10) {
            Text(item.route.isEmpty ? "—" : item.route)
                .font(.caption.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(item.color.map(Self.ink) ?? .primary)
                .lineLimit(1)
                .frame(minWidth: 34)
                .padding(.horizontal, 6)
                .padding(.vertical, 3)
                .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(tint))
            VStack(alignment: .leading, spacing: 0) {
                Text(item.canceled ? "Cancelled" : item.headsign.isEmpty ? "Next departure" : item.headsign).font(.footnote.weight(.medium)).lineLimit(1)
                if stops.count > 1 { Text(item.stop).font(.caption2).foregroundStyle(.secondary).lineLimit(1) }
            }
            Spacer(minLength: 4)
            HStack(spacing: 3) {
                if item.live { Image(systemName: "dot.radiowaves.up.forward").font(.system(size: 10, weight: .semibold)).foregroundStyle(Color(hex: "#16a34a")).accessibilityLabel("Live time") }
                Text(Self.minutes(item.at, now)).font(.footnote.weight(.medium)).monospacedDigit()
            }
        }
        .strikethrough(item.canceled)
        .opacity(item.canceled ? 0.55 : 1)
    }

    static func minutes(_ at: String, _ now: Date) -> String {
        guard let date = ISO8601.parse(at) else { return "" }
        let minutes = Int((date.timeIntervalSince(now) / 60).rounded())
        if minutes <= 0 { return "Now" }
        if minutes < 60 { return "\(minutes) min" }
        return date.formatted(date: .omitted, time: .shortened)
    }

    /// Black or white, whichever reads on a route's own colour.
    static func ink(_ hex: String) -> Color {
        let value = UInt64(hex.trimmingCharacters(in: CharacterSet(charactersIn: "#")), radix: 16) ?? 0
        let r = Double((value >> 16) & 0xff) / 255, g = Double((value >> 8) & 0xff) / 255, b = Double(value & 0xff) / 255
        return 0.2126 * r + 0.7152 * g + 0.0722 * b > 0.55 ? Color(hex: "#111111") : .white
    }
}
