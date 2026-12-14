import Foundation

extension DemoHome {
    static var gadgets: DemoArea {
        let now = Date()
        func base(_ id: String, _ name: String, _ room: String?, changed minutes: Double? = nil) -> DeviceBase {
            DeviceBase(id: "demo:\(id)", integrationId: "demo", name: name, room: room, available: true, changedAt: minutes.map { ISO8601.string(now.addingTimeInterval(-$0 * 60)) })
        }
        func sensor(_ id: String, _ name: String, _ room: String?, _ kind: String, _ value: Double, _ unit: String) -> Device {
            .sensor(Entity(base: base(id, name, room), state: Sensor(sensorClass: kind, value: value, unit: unit)))
        }
        let devices: [Device] = [
            .person(Entity(base: base("alex", "Alex", nil), state: Person(home: true, place: nil, picture: nil, since: ISO8601.string(now.addingTimeInterval(-95 * 60)), battery: 64))),
            .person(Entity(base: base("sam", "Sam", nil), state: Person(home: false, place: "Work", picture: nil, since: ISO8601.string(now.addingTimeInterval(-4 * 3600)), battery: 14))),
            .vacuum(Entity(base: base("vacuum", "Robot vacuum", "Living room"), state: Vacuum(state: "docked", battery: 86, fanSpeed: "standard", fanSpeeds: ["quiet", "standard", "turbo", "max"],
                                                                                         can: .init(start: true, pause: true, stop: true, dock: true, locate: true, spot: true, areas: true)))),
            .alarm(Entity(base: base("alarm", "House alarm", "Entry"), state: Alarm(state: "disarmed", modes: ["home", "away", "night"], codeFormat: "number", codeToArm: false))),
            .todo(Entity(base: base("shopping", "Shopping list", "Kitchen"), state: Todo(open: 4, can: .init(add: true, remove: true, check: true)))),
            .binarySensor(Entity(base: base("sink-leak", "Under the sink", "Kitchen", changed: 3 * 24 * 60), state: BinarySensor(sensorClass: "leak", active: false))),
            .binarySensor(Entity(base: base("basement-leak", "Water heater", "Basement", changed: 4), state: BinarySensor(sensorClass: "leak", active: true))),
            sensor("bedroom-temp", "Bedroom temperature", "Bedroom", "temperature", 19.6, "°C"),
            sensor("bathroom-humidity", "Bathroom humidity", "Bathroom", "humidity", 58, "%"),
            sensor("home-power", "Home power", nil, "power", 1840, "W"),
            sensor("home-energy", "Home energy", nil, "energy", 5321.4, "kWh"),
            sensor("dryer-power", "Dryer power", "Laundry", "power", 1120, "W"),
            sensor("fridge-power", "Fridge power", "Kitchen", "power", 142, "W"),
            sensor("desk-power", "Desk power", "Office", "power", 96, "W"),
            sensor("tv-power", "TV power", "Living room", "power", 64, "W"),
        ]
        func tile(_ id: String, _ kind: String, _ size: TileSize, _ cell: (Int, Int), link: String? = nil) -> SavedTile {
            SavedTile(id: "tile-g-\(id)", kind: kind, link: link.map { "demo:\($0)" }, size: size, at: ["8": Cell(column: cell.0, row: cell.1)])
        }
        let layout = [
            tile("people", "people", TileSize(2, 2), (0, 0)),
            tile("alarm", "alarm", TileSize(2, 3), (2, 0), link: "alarm"),
            tile("energy", "energy", TileSize(4, 2), (4, 0)),
            tile("alex", "person", TileSize(2, 1), (0, 2), link: "alex"),
            tile("vacuum", "vacuum", TileSize(2, 2), (4, 2), link: "vacuum"),
            tile("shopping", "todo", TileSize(2, 3), (6, 2), link: "shopping"),
            tile("sam", "person", TileSize(1, 1), (0, 3), link: "sam"),
            tile("sink-leak", "leak", TileSize(1, 1), (1, 3), link: "sink-leak"),
            tile("people-card", "people", TileSize(2, 1), (2, 3)),
            tile("bedroom-temp", "sensor", TileSize(4, 2), (0, 4), link: "bedroom-temp"),
            tile("announce", "announce", TileSize(2, 2), (4, 4)),
            tile("basement-leak", "leak", TileSize(2, 2), (6, 5), link: "basement-leak"),
            tile("bathroom-humidity", "sensor", TileSize(2, 2), (0, 6), link: "bathroom-humidity"),
            tile("vacuum-card", "vacuum", TileSize(2, 1), (2, 6), link: "vacuum"),
            tile("alarm-card", "alarm", TileSize(2, 1), (2, 7), link: "alarm"),
            tile("energy-small", "energy", TileSize(2, 2), (4, 6)),
            tile("alarm-large", "alarm", TileSize(2, 2), (6, 7), link: "alarm"),
            tile("people-wide", "people", TileSize(4, 1), (0, 8)),
            tile("sink-card", "leak", TileSize(2, 1), (4, 8), link: "sink-leak"),
        ]
        let items = [("Milk", false), ("Eggs", false), ("Sourdough", false), ("Lemons", false), ("Coffee beans", true)].enumerated().map { index, item in
            TodoItem(uid: "item-\(index)", summary: item.0, done: item.1)
        }
        return DemoArea(devices: devices, page: DashboardPage(id: "gadgets", name: "Devices", layout: layout), data: ["todo:demo:shopping": JSONValue(items)])
    }

    static let vacuumAreas = VacuumAreas(areas: [
        VacuumArea(id: "kitchen", name: "Kitchen"), VacuumArea(id: "living", name: "Living room"), VacuumArea(id: "hall", name: "Hallway"), VacuumArea(id: "bedroom", name: "Bedroom"),
    ])

    /// A made-up but steady history: a day's swing around the reading now, or a running total that climbs to it.
    static func history(_ device: Device, range: String) -> DeviceHistory {
        if case .thermostat(let thermostat) = device, let value = thermostat.current { return indoor(value, target: thermostat.target ?? value, range: range) }
        guard case .sensor(let sensor) = device, let value = sensor.value else { return DeviceHistory(points: [], min: nil, max: nil, average: nil) }
        let span: Double = range == "30d" ? 30 * 86_400 : range == "7d" ? 7 * 86_400 : 86_400
        let step: Double = range == "30d" ? 6 * 3600 : range == "7d" ? 3600 : 900
        let end = Date().timeIntervalSince1970
        let seed = Double(sensor.id.unicodeScalars.reduce(0) { $0 + Int($1.value) } % 17)
        let points = stride(from: end - span, through: end, by: step).map { time -> HistoryPoint in
            let hours = time / 3600, left = (end - time) / 86_400
            let v: Double = switch sensor.sensorClass {
            case "energy": value - left * 14 - sin(hours / 3) * 0.2
            case "power": max(40, value * (0.55 + 0.35 * sin((hours + seed) / 2.7) + 0.15 * sin(hours * 1.9)))
            default: value + sin((hours - 15 + seed) / 24 * 2 * .pi) * max(1.2, value * 0.06) + sin(hours * 1.3) * 0.25
            }
            return HistoryPoint(t: time * 1000, v: (v * 10).rounded() / 10)
        }
        let values = points.map(\.v)
        return DeviceHistory(points: points, min: values.min(), max: values.max(), average: values.reduce(0, +) / Double(max(1, values.count)))
    }

    /// A room held near its setpoint: cooler overnight and through the early morning setback, warmer in the afternoon sun,
    /// and the small ripple of the heating cycling on and off, ending at the reading now.
    private static func indoor(_ value: Double, target: Double, range: String) -> DeviceHistory {
        let span: Double = range == "30d" ? 30 * 86_400 : range == "7d" ? 7 * 86_400 : 86_400
        let step: Double = range == "30d" ? 3 * 3600 : range == "7d" ? 3600 : 600
        let end = Date().timeIntervalSince1970
        let hour = { (time: Double) -> Double in
            let parts = Calendar.current.dateComponents([.hour, .minute], from: Date(timeIntervalSince1970: time))
            return Double(parts.hour ?? 0) + Double(parts.minute ?? 0) / 60
        }
        let shape = { (time: Double) -> Double in
            let h = hour(time), day = (time / 86_400).rounded(.down)
            let setback = h < 6 ? -2.2 : h < 7.5 ? -2.2 * (7.5 - h) / 1.5 : h > 22.5 ? -2.2 * min(1, (h - 22.5) / 1.5) : 0
            let sun = max(0, sin((h - 10) / 8 * .pi)) * 0.9
            let cycle = sin(time / 2700 * 2 * .pi) * 0.12
            return target - 0.4 + setback + sun + cycle + sin(day * 1.7) * 0.4
        }
        let shift = value - shape(end)
        let points = stride(from: end - span, through: end, by: step).map { time in
            HistoryPoint(t: time * 1000, v: ((shape(time) + shift * max(0, 1 - (end - time) / 7200)) * 10).rounded() / 10)
        }
        let values = points.map(\.v)
        return DeviceHistory(points: points, min: values.min(), max: values.max(), average: values.reduce(0, +) / Double(max(1, values.count)))
    }

    func todoItems(_ id: String) -> [TodoItem] { value("todo:\(id)") ?? [] }

    func applyTodo(_ id: String, _ command: DeviceCommand) {
        guard case .todo(let action, let item) = command else { return }
        var items = todoItems(id)
        switch action {
        case "add": items.insert(TodoItem(uid: UUID().uuidString, summary: item, done: false), at: 0)
        case "remove": items.removeAll { $0.uid == item }
        default: items = items.map { $0.uid == item ? TodoItem(uid: $0.uid, summary: $0.summary, done: action == "check") : $0 }
        }
        set("todo:\(id)", items)
    }
}
