import Foundation

extension DemoHome {
    static var household: DemoArea {
        let now = Date(), today = Day.key(now)
        func at(_ hours: Double) -> String { ISO8601.string(now.addingTimeInterval(hours * 3600)) }
        func item(_ id: String, _ kind: String, _ position: Int, _ data: some Encodable) -> WidgetItem {
            WidgetItem(id: "demo-\(id)", kind: kind, data: JSONValue(data), position: position, createdAt: at(-24 * 30))
        }
        func tile(_ kind: String, _ size: TileSize, _ column: Int, _ row: Int, item: String? = nil) -> SavedTile {
            SavedTile(id: "tile-\(kind)", kind: kind, size: size, options: item.map { ["itemId": .string("demo-\($0)")] }, at: ["8": Cell(column: column, row: row)])
        }
        let weekday = Calendar.current.component(.weekday, from: now) - 1
        let widgets = [
            item("garbage", "bin", 0, Bin(name: "Garbage", color: "#6b7280", icon: "trash", weekday: (weekday + 1) % 7, every: 1, start: today)),
            item("compost", "bin", 1, Bin(name: "Compost", color: "#22c55e", icon: "leaf", weekday: (weekday + 1) % 7, every: 1, start: today)),
            item("recycling", "bin", 2, Bin(name: "Recycling", color: "#3b82f6", icon: "recycle", weekday: (weekday + 4) % 7, every: 2, start: Day.key(now.addingTimeInterval(4 * 86_400)))),
            item("vitamin", "medication", 0, Medication(name: "Vitamin D", dose: "1 tablet", person: "Alex", times: ["08:00"], weekdays: [], color: "#f59e0b", supply: 40, taken: ["\(today) 08:00": at(-2)])),
            item("allergy", "medication", 1, Medication(name: "Allergy", dose: "10 mg", person: "Sam", times: ["09:00", "21:00"], weekdays: [], color: "#ec4899", supply: 6, taken: [:])),
            item("heartworm", "medication", 2, Medication(name: "Heartworm", dose: "1 chew", person: "The dog", times: ["18:00"], weekdays: [(weekday + 2) % 7], color: "#14b8a6", supply: nil, taken: [:])),
            item("trip", "countdown", 0, Countdown(title: "Lisbon trip", date: Day.key(now.addingTimeInterval(23 * 86_400)), emoji: "✈️", color: "#8b5cf6", yearly: false)),
            item("note-milk", "note", 0, Note(text: "Out of oat milk", color: "yellow", author: "Sam")),
            item("note-plumber", "note", 1, Note(text: "Plumber Thursday 10am, let them in", color: "blue", author: "Alex")),
            item("note-proud", "note", 2, Note(text: "Great job on the garden!", color: "pink", author: "Sam")),
            item("wifi", "wifi", 0, GuestWifi(ssid: "Hearth Guest", password: "warm-kettle-42", security: "WPA", hidden: false)),
            WidgetItem(id: "demo-pasta", kind: "timer", data: JSONValue(HouseTimer(label: "Pasta", durationMs: 600_000, endsAt: at(0.1), remainingMs: 600_000)), position: 0, createdAt: at(-0.07)),
            WidgetItem(id: "demo-bread", kind: "timer", data: JSONValue(HouseTimer(label: "Bread", durationMs: 2_700_000, endsAt: nil, remainingMs: 1_260_000)), position: 1, createdAt: at(-0.5)),
            item("monstera", "plant", 0, Plant(name: "Monstera", emoji: "🪴", everyDays: 7, lastWatered: at(-24 * 8), place: "Living room")),
            item("basil", "plant", 1, Plant(name: "Basil", emoji: "🌿", everyDays: 2, lastWatered: at(-24 * 2), place: "Kitchen")),
            item("cactus", "plant", 2, Plant(name: "Cactus", emoji: "🌵", everyDays: 14, lastWatered: at(-24 * 3), place: "Office")),
            item("headphones", "package", 0, Parcel(name: "Headphones", from: "Amazon", carrier: "amazon", tracking: "TBA123456789000", expected: today, status: "delivered", deliveredAt: at(-1.5), collectedAt: nil, track: nil)),
            item("boots", "package", 1, Parcel(name: "Hiking boots", from: "Trailhead", carrier: "ups", tracking: "1Z999AA10123456784", expected: Day.key(now.addingTimeInterval(86_400)), status: "coming", deliveredAt: nil, collectedAt: nil, track: .init(status: "In transit", info: "Out for delivery soon", location: "Toronto", at: at(-3)))),
            item("seeds", "package", 2, Parcel(name: "Seed packets", from: "", carrier: "canada-post", tracking: "", expected: Day.key(now.addingTimeInterval(4 * 86_400)), status: "coming", deliveredAt: nil, collectedAt: nil, track: nil)),
            item("washer", "appliance", 0, Appliance(name: "Washer", type: "washer", sensorId: "demo:washer-plug", threshold: 5, emptiedAt: nil)),
            item("dryer", "appliance", 1, Appliance(name: "Dryer", type: "dryer", sensorId: "demo:dryer-plug", threshold: 5, emptiedAt: nil)),
        ]
        let devices: [Device] = [
            .sensor(Entity(base: DeviceBase(id: "demo:washer-plug", integrationId: "demo", name: "Washer plug", room: "Laundry", available: true), state: Sensor(sensorClass: "power", value: 480, unit: "W"))),
            .sensor(Entity(base: DeviceBase(id: "demo:dryer-plug", integrationId: "demo", name: "Dryer plug", room: "Laundry", available: true), state: Sensor(sensorClass: "power", value: 0.6, unit: "W"))),
        ]
        let layout = [
            tile("bins", TileSize(4, 1), 0, 0), tile("appliances", TileSize(4, 1), 4, 0),
            tile("medications", TileSize(2, 3), 0, 1), tile("timers", TileSize(4, 2), 2, 1), tile("countdown", TileSize(2, 1), 6, 1, item: "trip"),
            tile("wifi", TileSize(2, 2), 6, 2, item: "wifi"), tile("notes", TileSize(4, 2), 2, 3),
            tile("plants", TileSize(2, 3), 0, 4), tile("packages", TileSize(2, 3), 6, 4),
        ]
        return DemoArea(devices: devices, template: LayoutTemplate(id: "household", name: "Household", description: "Bins, appliances, medications, timers, notes, Wi-Fi, plants, and packages", tiles: layout, usable: true),
                        widgets: widgets, perform: performHousehold)
    }

    /// The washer has run for forty minutes and is still going; the dryer finished half an hour ago.
    func powerHistory(_ sensorId: String) -> PowerHistory {
        let now = Date().timeIntervalSince1970 * 1000, minute = 60_000.0
        let points = stride(from: -180.0, through: -1, by: 5).map { offset in
            let running = sensorId.contains("washer") ? offset >= -40 : offset >= -100 && offset < -30
            return PowerHistory.Point(t: now + offset * minute, v: running ? (sensorId.contains("washer") ? 480 : 2100) : 0.6)
        }
        return PowerHistory(points: points)
    }

    private static func performHousehold(_ home: DemoHome, _ name: String, _ args: [JSONValue]) throws -> DemoReply? {
        var items = home.snapshot.widgets ?? []
        func change<T: Codable>(_ id: String?, _ type: T.Type, _ edit: (inout T) -> Void) {
            guard let index = items.firstIndex(where: { $0.id == id }), var data = items[index].decoded(T.self) else { return }
            edit(&data)
            items[index].data = JSONValue(data)
        }
        var reply = DemoReply()
        switch name {
        case "saveWidgetItem":
            guard let kind = args.first?.string, let data = args[safe: 1] else { throw APIError(status: 400, message: "That widget is not known.") }
            if let id = args[safe: 2]?.string, let index = items.firstIndex(where: { $0.id == id }) {
                items[index].data = data
            } else {
                let item = WidgetItem(id: "demo-\(UUID().uuidString.prefix(8))", kind: kind, data: data, position: (items.of(kind).map(\.position).max() ?? -1) + 1, createdAt: ISO8601.string(Date()))
                items.append(item)
                reply.id = item.id
            }
        case "deleteWidgetItem":
            items.removeAll { $0.id == args.first?.string }
        case "clearNotes":
            let ids = Set(args.first?.array?.compactMap(\.string) ?? [])
            items.removeAll { $0.kind == "note" && ids.contains($0.id) }
        case "setDoseTaken":
            let slot = args[safe: 1]?.string ?? "", taken = args[safe: 2]?.bool ?? false
            change(args.first?.string, Medication.self) { medication in
                let was = medication.taken[slot] != nil
                medication.taken[slot] = taken ? ISO8601.string(Date()) : nil
                if was != taken, let supply = medication.supply { medication.supply = max(0, supply + (taken ? -1 : 1)) }
            }
        case "waterPlant":
            change(args.first?.string, Plant.self) { $0.lastWatered = ISO8601.string(Date()) }
        case "setPackageStatus":
            let status = args[safe: 1]?.string ?? "coming", now = ISO8601.string(Date())
            change(args.first?.string, Parcel.self) { parcel in
                parcel.status = status
                parcel.deliveredAt = status == "coming" ? nil : parcel.deliveredAt ?? now
                parcel.collectedAt = status == "collected" ? parcel.collectedAt ?? now : nil
            }
        case "controlTimer":
            change(args.first?.string, HouseTimer.self) { $0 = $0.applying(args[safe: 1] ?? .null) }
        default:
            return nil
        }
        home.setWidgets(items)
        return reply
    }
}

private extension Array {
    subscript(safe index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}
