import SwiftUI

/// Deliveries: what is coming and when, and, once one arrives, a nudge to collect it with a tap to say it is in.
struct PackagesTile: View {
    let tile: Tile
    let parcels: [(item: WidgetItem, data: Parcel)]

    static func shown(_ parcels: [(item: WidgetItem, data: Parcel)], _ now: Date) -> [(item: WidgetItem, data: Parcel, mood: Parcel.Mood, words: String)] {
        parcels
            .filter { $0.data.status != "collected" || ($0.data.collectedAt.flatMap(ISO8601.parse).map { now.timeIntervalSince($0) < 86_400 } ?? false) }
            .map { entry in let status = entry.data.mood(now); return (entry.item, entry.data, status.mood, status.words) }
            .sorted { ($0.mood.rawValue, $0.data.expected ?? "9999") < ($1.mood.rawValue, $1.data.expected ?? "9999") }
    }

    var body: some View {
        if parcels.isEmpty {
            SetupTile(tile: tile, symbol: "shippingbox", title: "Track a package", hint: "When it arrives, and a nudge to collect it", tone: "#f59e0b")
        } else {
            TimelineView(.everyMinute) { context in
                let shown = Self.shown(parcels, context.date)
                let collect = shown.filter { $0.mood == .collect }.count, coming = shown.filter { $0.data.status == "coming" }.count
                let meta = [collect > 0 ? "\(collect) to collect" : nil, coming > 0 ? "\(coming) on the way" : nil].compactMap(\.self).joined(separator: " · ")
                HouseholdPanel(tile: tile, title: "Packages", meta: meta.isEmpty ? "All collected" : meta, warn: collect > 0) {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: tile.size.columns >= 4 ? 2 : 1), spacing: 8) {
                        ForEach(shown.prefix(tile.size.rows * (tile.size.columns >= 4 ? 4 : 2) - 1), id: \.item.id) { ParcelRow(item: $0.item, parcel: $0.data, mood: $0.mood, words: $0.words) }
                    }
                }
            }
        }
    }
}

struct ParcelRow: View {
    let item: WidgetItem
    let parcel: Parcel
    let mood: Parcel.Mood
    let words: String
    @Environment(HomeStore.self) private var store
    @Environment(\.openURL) private var openURL

    var body: some View {
        let tint: Color = mood == .collect ? Color(hex: "#f59e0b") : mood == .late ? Color(hex: "#e5546e") : mood == .today ? Color(hex: "#3b82f6") : .secondary
        HStack(spacing: 10) {
            Image(systemName: mood == .collected ? "shippingbox.and.arrow.backward" : "shippingbox.fill").font(.system(size: 14))
                .foregroundStyle(mood == .collect ? .white : tint)
                .frame(width: 32, height: 32).background(Circle().fill(mood == .collect ? tint : tint.opacity(0.14)))
            VStack(alignment: .leading, spacing: 0) {
                Text(parcel.name + (parcel.source.isEmpty ? "" : " · \(parcel.source)")).font(.caption.weight(.medium)).lineLimit(1)
                Text([words, parcel.status == "coming" ? (parcel.track?.info.isEmpty == false ? parcel.track?.info : parcel.track?.location) : nil].compactMap(\.self).filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.caption2).foregroundStyle(mood == .collect || mood == .late ? tint : .secondary).lineLimit(1)
            }
            Spacer(minLength: 0)
            if let url = parcel.trackingURL, mood != .collect, mood != .collected {
                Button { openURL(url) } label: { Image(systemName: "arrow.up.right.square").font(.system(size: 15)) }.buttonStyle(.plain).foregroundStyle(.secondary).accessibilityLabel("Track \(parcel.name)")
            }
            switch parcel.status {
            case "coming": step("Arrived", "truck.box", to: "delivered", prominent: false)
            case "delivered": step("Collected", "checkmark", to: "collected", prominent: true)
            default: step("Undo", "arrow.uturn.backward", to: "delivered", prominent: false)
            }
        }
    }

    private func step(_ title: String, _ symbol: String, to status: String, prominent: Bool) -> some View {
        Button {
            Haptics.tap()
            Task { try? await store.perform("setPackageStatus", .string(item.id), .string(status)) }
        } label: {
            Label(title, systemImage: symbol).font(.caption.weight(.semibold)).labelStyle(.iconOnly)
                .frame(width: 30, height: 30)
                .foregroundStyle(prominent ? .white : .primary)
                .background(Circle().fill(prominent ? Color(hex: "#f59e0b") : Color.primary.opacity(0.08)))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title == "Undo" ? "\(parcel.name) is not collected yet" : "\(title) \(parcel.name)")
    }
}

struct PackagesEditor: View {
    let parcels: [(item: WidgetItem, data: Parcel)]

    var body: some View {
        ItemCollection(kind: "package", items: parcels, addLabel: "Add a package") {
            Parcel(name: "", from: "", carrier: "other", tracking: "", expected: Day.key(Date().addingTimeInterval(2 * 86_400)), status: "coming", deliveredAt: nil, collectedAt: nil, track: nil)
        } describe: { parcel in
            let due = parcel.expected.map { Day.noon($0).formatted(.dateTime.month(.abbreviated).day()) }
            let state = parcel.status == "collected" ? "Collected" : parcel.status == "delivered" ? "Delivered" : due.map { "Due \($0)" } ?? "On the way"
            return ItemSummary(title: parcel.name, detail: [parcel.source, state].filter { !$0.isEmpty }.joined(separator: " · "), color: "#f59e0b", symbol: "shippingbox")
        } fields: { $parcel in
            HStack(alignment: .top, spacing: 12) {
                InputField(label: "What is it", text: $parcel.name, prompt: "New headphones", limit: 50)
                InputField(label: "From", text: $parcel.from, prompt: "Amazon", limit: 30)
            }
            InputField(label: "Tracking number", text: Binding { parcel.tracking } set: { value in
                if let carrier = Parcel.detect(value), parcel.carrier == "other" { parcel.carrier = carrier; if carrier == "amazon", parcel.from.isEmpty { parcel.from = "Amazon" } }
                parcel.tracking = value
            }, prompt: "Optional, such as TBA123456789000", limit: 60)
            HStack {
                Picker("Carrier", selection: $parcel.carrier) { ForEach(Parcel.carrierOrder, id: \.self) { Text(Parcel.carriers[$0] ?? $0).tag($0) } }
                Spacer()
                DatePicker("Expected", selection: Binding { Day.noon(parcel.expected ?? Day.key(Date())) } set: { parcel.expected = Day.key($0) }, displayedComponents: .date)
            }
            .font(.subheadline)
            FieldBox(label: "Status") {
                Picker("Status", selection: $parcel.status) {
                    Text("On the way").tag("coming")
                    Text("Delivered").tag("delivered")
                    Text("Collected").tag("collected")
                }
                .pickerStyle(.segmented)
            }
        }
    }
}
