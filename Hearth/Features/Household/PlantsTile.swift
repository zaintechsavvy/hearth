import SwiftUI

/// Thirstiest first, each with a water meter that empties between waterings and a tap to say it was watered.
struct PlantsTile: View {
    let tile: Tile
    let plants: [(item: WidgetItem, data: Plant)]

    var body: some View {
        if plants.isEmpty {
            SetupTile(tile: tile, symbol: "leaf", title: "Add your plants", hint: "How often each needs water", tone: "#22c55e")
        } else {
            TimelineView(.everyMinute) { context in
                let sorted = plants.sorted { $0.data.thirst(context.date).left < $1.data.thirst(context.date).left }
                let thirsty = sorted.filter { $0.data.thirst(context.date).left <= 0 }.count
                HouseholdPanel(tile: tile, title: "Plants", meta: thirsty > 0 ? "\(thirsty) need water" : "Everyone is happy", warn: thirsty > 0) {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: tile.size.columns >= 4 ? 2 : 1), spacing: 8) {
                        ForEach(sorted.prefix(tile.size.rows * (tile.size.columns >= 4 ? 4 : 2) - 1), id: \.item.id) { PlantRow(plant: $0, now: context.date) }
                    }
                }
            }
        }
    }
}

struct PlantRow: View {
    let plant: (item: WidgetItem, data: Plant)
    let now: Date
    @Environment(HomeStore.self) private var store

    var body: some View {
        let thirst = plant.data.thirst(now)
        let dry = thirst.left <= 0
        HStack(spacing: 10) {
            Text(plant.data.emoji).font(.title3).frame(width: 34, height: 34).background(Circle().fill(Color.primary.opacity(0.06)))
            VStack(alignment: .leading, spacing: 3) {
                Text(plant.data.name + (plant.data.place.isEmpty ? "" : " · \(plant.data.place)")).font(.caption.weight(.medium)).lineLimit(1)
                GeometryReader { proxy in
                    Capsule().fill(Color.primary.opacity(0.08))
                        .overlay(alignment: .leading) { Capsule().fill(dry ? Color(hex: "#f59e0b") : Color(hex: "#3b82f6")).frame(width: proxy.size.width * max(0.04, thirst.level)) }
                }
                .frame(height: 4)
                Text(Plant.words(thirst.left)).font(.caption2).foregroundStyle(dry ? Color(hex: "#d97706") : .secondary).lineLimit(1)
            }
            Button {
                Haptics.success()
                Task { try? await store.perform("waterPlant", .string(plant.item.id)) }
            } label: {
                Image(systemName: "drop.fill").font(.system(size: 13)).foregroundStyle(dry ? .white : Color(hex: "#3b82f6"))
                    .frame(width: 32, height: 32).background(Circle().fill(dry ? Color(hex: "#3b82f6") : Color(hex: "#3b82f6").opacity(0.14)))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Watered \(plant.data.name)")
        }
    }
}

struct PlantsEditor: View {
    let plants: [(item: WidgetItem, data: Plant)]

    private static let emoji = ["🪴", "🌿", "🌵", "🌱", "🌸", "🌻", "🍀", "🌳", "🎋", "🌺"]
    private static let ago: [(String, Double)] = [("Today", 0), ("Yesterday", 1), ("3 days ago", 3), ("A week ago", 7)]

    var body: some View {
        if !plants.isEmpty {
            FieldBox(label: "Water") {
                VStack(spacing: 10) { ForEach(plants, id: \.item.id) { PlantRow(plant: $0, now: Date()) } }
                    .padding(14)
                    .glassEffect(.regular, in: .rect(cornerRadius: 20))
            }
        }
        ItemCollection(kind: "plant", items: plants, addLabel: "Add a plant") {
            Plant(name: "", emoji: "🪴", everyDays: 7, lastWatered: ISO8601.string(Date()), place: "")
        } describe: { plant in
            ItemSummary(title: plant.name, detail: "Every \(plant.everyDays) \(plant.everyDays == 1 ? "day" : "days")\(plant.place.isEmpty ? "" : " · \(plant.place)")", emoji: plant.emoji)
        } fields: { $plant in
            HStack(alignment: .top, spacing: 12) {
                InputField(label: "Plant", text: $plant.name, prompt: "Monstera")
                InputField(label: "Where", text: $plant.place, prompt: "Living room", limit: 30)
            }
            EmojiChoice(value: $plant.emoji, options: Self.emoji)
            FieldBox(label: "Water every") {
                ChipFlow {
                    ForEach([2, 3, 5, 7, 10, 14], id: \.self) { days in Chip(title: "\(days) days", on: plant.everyDays == days) { plant.everyDays = days } }
                    Stepper("\(plant.everyDays)", value: $plant.everyDays, in: 1...60).fixedSize()
                }
            }
            FieldBox(label: "Last watered") {
                ChipFlow {
                    ForEach(Self.ago, id: \.0) { label, days in
                        let date = Date().addingTimeInterval(-days * 86_400)
                        Chip(title: label, on: Day.key(ISO8601.parse(plant.lastWatered) ?? .distantPast) == Day.key(date)) { plant.lastWatered = ISO8601.string(date) }
                    }
                }
            }
        }
    }
}
