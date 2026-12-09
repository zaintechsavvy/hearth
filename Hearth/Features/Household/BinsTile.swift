import SwiftUI

/// When the bins go out. Bins collected the same day share one card; bins on different days get a card each.
struct BinsTile: View {
    let tile: Tile
    let bins: [(item: WidgetItem, data: Bin)]

    private static let cards = ["2x1": 2, "4x1": 3, "2x2": 2]

    var body: some View {
        if bins.isEmpty {
            SetupTile(tile: tile, symbol: "arrow.3.trianglepath", title: "Set up bin day", hint: "Trash, recycling, compost", tone: "#22c55e")
        } else {
            TimelineView(.everyMinute) { context in
                let groups = Self.groups(bins.map(\.data), context.date).prefix(Self.cards[tile.size.description] ?? 2)
                let layout = tile.size == TileSize(2, 2) ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))
                layout {
                    ForEach(Array(groups.enumerated()), id: \.element.date) { index, group in
                        card(group, now: context.date, compact: groups.count > 1 && tile.size.columns == 2 && tile.size.rows == 1)
                    }
                }
            }
        }
    }

    static func groups(_ bins: [Bin], _ now: Date) -> [(date: String, days: Int, bins: [Bin])] {
        Dictionary(grouping: bins) { $0.nextPickup(now) }.sorted { $0.key < $1.key }.map { ($0.key, Day.between(now, Day.noon($0.key)), $0.value) }
    }

    private func card(_ group: (date: String, days: Int, bins: [Bin]), now: Date, compact: Bool) -> some View {
        let names = group.bins.map(\.name)
        let label = names.count > 1 ? names.dropLast().joined(separator: ", ") + " and " + (names.last ?? "").lowercased() : names.first ?? ""
        let urgent = group.days <= 1
        let tint = Color(hex: group.bins.first?.color ?? "#6b7280")
        return HStack(spacing: 10) {
            if !compact {
                HStack(spacing: -8) {
                    ForEach(group.bins, id: \.self) { bin in
                        Image(systemName: bin.symbol)
                            .font(.system(size: 15, weight: .medium))
                            .foregroundStyle(urgent ? .white : Color(hex: bin.color))
                            .frame(width: 36, height: 36)
                            .background(Circle().fill(urgent ? Color(hex: bin.color) : Color(hex: bin.color).opacity(0.16)))
                            .overlay(Circle().strokeBorder(Color(uiColor: .systemBackground).opacity(group.bins.count > 1 ? 0.6 : 0), lineWidth: 2))
                    }
                }
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(Bin.words(group.days, now)).font(.headline.weight(.medium)).wordLines(Bin.words(group.days, now), 2)
                Text(label).font(.caption).foregroundStyle(.secondary).lineLimit(compact ? 1 : 2)
            }
            Spacer(minLength: 0)
            if group.days > 1, !compact {
                VStack(spacing: 0) {
                    Text("\(group.days)").font(.title2.weight(.medium)).monospacedDigit()
                    Text(Day.noon(group.date).formatted(.dateTime.weekday(.abbreviated))).font(.caption2).foregroundStyle(.secondary)
                }
            }
        }
        .padding(.horizontal, compact ? 12 : 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { if urgent { LinearGradient(colors: [tint.opacity(0.22), tint.opacity(0.06)], startPoint: .leading, endPoint: .trailing) } }
        .householdSurface(tile)
        .accessibilityElement(children: .combine)
    }
}

struct BinsEditor: View {
    let bins: [(item: WidgetItem, data: Bin)]

    private static let presets: [(name: String, icon: String, color: String)] = [
        ("Garbage", "trash", "#6b7280"), ("Recycling", "recycle", "#3b82f6"), ("Compost", "leaf", "#22c55e"),
        ("Yard waste", "tree", "#a16207"), ("Glass", "wine", "#14b8a6"), ("Cardboard", "package", "#f59e0b"),
    ]
    private static let every = [1: "Every", 2: "Every other", 4: "Every fourth"]

    var body: some View {
        ItemCollection(kind: "bin", items: bins, addLabel: "Add a bin") {
            Bin(name: "Garbage", color: "#6b7280", icon: "trash", weekday: 3, every: 1, start: Day.key(Date()))
        } describe: { bin in
            ItemSummary(title: bin.name, detail: "\(Self.every[bin.every] ?? "Every") \(Day.weekdays[bin.weekday]), next \(Day.noon(bin.nextPickup(Date())).formatted(.dateTime.month(.abbreviated).day()))", color: bin.color, symbol: bin.symbol)
        } fields: { $bin in
            FieldBox(label: "Quick start") {
                ChipFlow {
                    ForEach(Self.presets, id: \.name) { preset in
                        Chip(title: preset.name, symbol: Bin.symbols[preset.icon], tint: Color(hex: preset.color), on: bin.name == preset.name) {
                            bin.name = preset.name; bin.icon = preset.icon; bin.color = preset.color
                        }
                    }
                }
            }
            InputField(label: "Name", text: $bin.name)
            FieldBox(label: "Icon") {
                HStack(spacing: 8) {
                    ForEach(["trash", "recycle", "leaf", "package", "wine", "tree"], id: \.self) { icon in
                        Button { bin.icon = icon } label: {
                            Image(systemName: Bin.symbols[icon] ?? "trash").font(.system(size: 16)).frame(width: 40, height: 40)
                                .foregroundStyle(Color(hex: bin.color))
                                .background(Circle().fill(Color(hex: bin.color).opacity(bin.icon == icon ? 0.25 : 0.06)))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(icon)
                    }
                }
            }
            ColorChoice(value: $bin.color, label: "Bin colour")
            WeekdayChoice(value: Binding { [bin.weekday] } set: { bin.weekday = $0.first ?? bin.weekday }, label: "Pickup day")
            FieldBox(label: "How often") {
                Picker("How often", selection: $bin.every) {
                    Text("Weekly").tag(1)
                    Text("Every 2 weeks").tag(2)
                    Text("Every 4 weeks").tag(4)
                }
                .pickerStyle(.segmented)
            }
            if bin.every > 1 { DayField(label: "A recent or upcoming pickup", day: $bin.start) }
        }
    }
}
