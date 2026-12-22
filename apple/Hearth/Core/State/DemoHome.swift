import Foundation

/// A home that lives on the device, so the app works offline, in the simulator, and for App Review.
@MainActor
final class DemoHome {
    private(set) var snapshot: HomeSnapshot
    private(set) var activity: [ActivityEntry]
    var automations: [Automation]
    /// What the demo areas keep between calls, such as reminders and a shopping list, by key.
    var data: [String: JSONValue]
    private let areas = [DemoHome.everyday, DemoHome.household, DemoHome.gadgets, DemoHome.rules]
    let templates: [LayoutTemplate]

    init() {
        let integration = "demo"
        func base(_ id: String, _ name: String, _ room: String?, available: Bool = true) -> DeviceBase {
            DeviceBase(id: "\(integration):\(id)", integrationId: integration, name: name, room: room, available: available)
        }
        func light(_ id: String, _ name: String, _ room: String, on: Bool, brightness: Double, dimmable: Bool = true, hue: Double? = nil, available: Bool = true) -> Device {
            .light(Entity(base: base(id, name, room, available: available), state: Light(on: on, dimmable: dimmable, brightness: brightness, supportsColor: dimmable, color: hue.map { HueSaturation(hue: $0, saturation: 60) }, colorMode: hue == nil ? (dimmable ? "white" : nil) : "color", temperatureRange: dimmable ? KelvinRange(min: 2200, max: 6500) : nil, temperature: dimmable ? 2700 : nil)))
        }
        let areas = [Self.everyday, Self.household, Self.gadgets]
        let devices: [Device] = areas.flatMap(\.devices) + [
            .thermostat(Entity(base: base("thermostat", "Living room", "Living room"), state: Thermostat(unit: "C", current: 20.5, target: 22, min: 10, max: 30, step: 0.5, mode: "heat", modes: ["off", "heat", "cool", "auto"], action: "heating", humidity: 44, preset: "home", presets: ["home", "away", "eco", "sleep"], fanMode: "auto", fanModes: ["auto", "on"], fanTimer: "native"))),
            .thermostat(Entity(base: base("bedroom-thermostat", "Bedroom", "Bedroom"), state: Thermostat(unit: "C", current: 23.5, target: 21, min: 10, max: 30, step: 0.5, mode: "cool", modes: ["off", "heat", "cool", "auto"], action: "cooling", humidity: 51, preset: nil, presets: [], fanMode: "auto", fanModes: ["auto", "on"], fanTimer: "native"))),
            light("kitchen-pendants", "Pendants", "Kitchen", on: true, brightness: 80),
            light("living-lamp", "Floor lamp", "Living room", on: true, brightness: 45),
            light("porch", "Porch light", "Outside", on: false, brightness: 0, dimmable: false),
            light("string-lights", "String lights", "Outside", on: false, brightness: 0, dimmable: false),
            light("bedside", "Bedside lamp", "Bedroom", on: false, brightness: 0, hue: 265),
            light("night-lamp", "Night lamp", "Bedroom", on: true, brightness: 25, hue: 300),
            light("dining", "Dining chandelier", "Kitchen", on: true, brightness: 62),
            light("main-chandelier", "Main chandelier", "Living room", on: true, brightness: 70),
            light("side-light", "Side light", "Living room", on: false, brightness: 0),
            light("bedroom-chandelier", "Bedroom chandelier", "Bedroom", on: false, brightness: 0),
            .fan(Entity(base: base("bedroom-fan", "Ceiling fan", "Bedroom"), state: Fan(on: true, adjustable: true, speed: 40))),
            .fan(Entity(base: base("alex-fan", "Alex's fan", "Office"), state: Fan(on: false, adjustable: true, speed: 0))),
            .switch(Entity(base: base("humidifier", "Humidifier", "Bedroom"), state: Switch(on: true))),
            .switch(Entity(base: base("coffee", "Coffee machine", "Kitchen"), state: Switch(on: false))),
            .switch(Entity(base: base("office-plug", "Desk", "Office"), state: Switch(on: true))),
            .switch(Entity(base: base("tv", "Television", "Living room"), state: Switch(on: false))),
            .switch(Entity(base: base("sprinklers", "Sprinklers", "Outside"), state: Switch(on: false))),
            .switch(Entity(base: base("patio-heater", "Patio heater", "Outside"), state: Switch(on: false))),
            .switch(Entity(base: base("fireplace", "Fireplace", "Living room"), state: Switch(on: false))),
            .switch(Entity(base: base("blanket", "Electric blanket", "Bedroom"), state: Switch(on: false))),
            .switch(Entity(base: base("bedroom-tv", "Bedroom TV", "Bedroom"), state: Switch(on: false))),
            light("shelf-lights", "Shelf lights", "Living room", on: true, brightness: 35),
            light("under-cabinet", "Counter lights", "Kitchen", on: true, brightness: 60),
            light("island", "Island lights", "Kitchen", on: false, brightness: 0),
            light("reading-light", "Reading light", "Bedroom", on: false, brightness: 0),
            light("wardrobe", "Wardrobe", "Bedroom", on: false, brightness: 0, dimmable: false),
            light("vanity", "Vanity light", "Bedroom", on: false, brightness: 0),
            .switch(Entity(base: base("diffuser", "Diffuser", "Bedroom"), state: Switch(on: false))),
            .binarySensor(Entity(base: base("bedroom-door", "Bedroom door", "Bedroom"), state: BinarySensor(sensorClass: "door", active: false))),
            light("garden-lights", "Garden lights", "Outside", on: false, brightness: 0, dimmable: false),
            light("floodlight", "Floodlight", "Outside", on: false, brightness: 0, dimmable: false),
            .fan(Entity(base: base("purifier", "Air purifier", "Living room"), state: Fan(on: true, adjustable: true, speed: 30))),
            .fan(Entity(base: base("range-hood", "Range hood", "Kitchen"), state: Fan(on: false, adjustable: true, speed: 0))),
            .cover(Entity(base: base("shades", "Shades", "Living room"), state: Cover(coverClass: "shade", state: "open", position: 70, canStop: true, canSetPosition: true))),
            .cover(Entity(base: base("kitchen-blinds", "Kitchen blinds", "Kitchen"), state: Cover(coverClass: "blind", state: "open", position: 100, canStop: true, canSetPosition: true))),
            .cover(Entity(base: base("curtains", "Curtains", "Bedroom"), state: Cover(coverClass: "curtain", state: "closed", position: 0, canStop: true, canSetPosition: true))),
            .lock(Entity(base: base("garden-gate", "Garden gate", "Outside"), state: Lock(state: "locked"))),
            .binarySensor(Entity(base: base("living-window", "Living room window", "Living room"), state: BinarySensor(sensorClass: "window", active: false))),
            .binarySensor(Entity(base: base("kitchen-window", "Kitchen window", "Kitchen"), state: BinarySensor(sensorClass: "window", active: false))),
            .binarySensor(Entity(base: base("smoke", "Smoke alarm", "Kitchen"), state: BinarySensor(sensorClass: "smoke", active: false))),
            .binarySensor(Entity(base: base("mailbox", "Mailbox", "Outside"), state: BinarySensor(sensorClass: "opening", active: false))),
            .sensor(Entity(base: base("air-quality", "Air quality", "Living room"), state: Sensor(sensorClass: "pm25", value: 6, unit: "µg/m³"))),
            .sensor(Entity(base: base("living-humidity", "Living room humidity", "Living room"), state: Sensor(sensorClass: "humidity", value: 44, unit: "%"))),
            .sensor(Entity(base: base("kitchen-temp", "Kitchen temperature", "Kitchen"), state: Sensor(sensorClass: "temperature", value: 21.8, unit: "°C"))),
            .sensor(Entity(base: base("dishwasher", "Dishwasher", "Kitchen"), state: Sensor(sensorClass: "power", value: 1260, unit: "W"))),
            .sensor(Entity(base: base("bedroom-co2", "Bedroom CO₂", "Bedroom"), state: Sensor(sensorClass: "carbon_dioxide", value: 640, unit: "ppm"))),
            .sensor(Entity(base: base("bedroom-humidity", "Bedroom humidity", "Bedroom"), state: Sensor(sensorClass: "humidity", value: 51, unit: "%"))),
            .sensor(Entity(base: base("outdoor-temp", "Outdoor temperature", "Outside"), state: Sensor(sensorClass: "temperature", value: 1.5, unit: "°C"))),
            .thermostat(Entity(base: base("kitchen-radiator", "Kitchen radiator", "Kitchen"), state: Thermostat(unit: "C", current: 20.1, target: 21, min: 5, max: 28, step: 0.5, mode: "heat", modes: ["off", "heat"], action: "heating", humidity: nil, preset: nil, presets: [], fanMode: nil, fanModes: [], fanTimer: nil))),
            .lock(Entity(base: base("front-lock", "Front door", "Outside"), state: Lock(state: "locked"))),
            .cover(Entity(base: base("garage", "Garage door", "Outside"), state: Cover(coverClass: "garage", state: "closed", position: 0, canStop: true, canSetPosition: false))),
            .cover(Entity(base: base("bedroom-blinds", "Blinds", "Bedroom"), state: Cover(coverClass: "blind", state: "closed", position: 0, canStop: true, canSetPosition: true))),
            .binarySensor(Entity(base: base("back-door", "Back door", "Kitchen"), state: BinarySensor(sensorClass: "door", active: false))),
            .binarySensor(Entity(base: base("inside-door", "Inside door", "Entry"), state: BinarySensor(sensorClass: "door", active: false))),
            .binarySensor(Entity(base: base("bedroom-window", "Bedroom window", "Bedroom"), state: BinarySensor(sensorClass: "window", active: true))),
            .binarySensor(Entity(base: base("hall-motion", "Hallway motion", "Living room"), state: BinarySensor(sensorClass: "motion", active: false))),
            .sensor(Entity(base: base("hall-temp", "Hallway", "Entry"), state: Sensor(sensorClass: "temperature", value: 21.4, unit: "°C"))),
            .scene(Entity(base: base("evening", "Evening", nil), state: SceneEntity(variant: "scene"))),
        ] + DemoCameras.devices + DemoMusic.devices(integration: integration)
        func tile(_ id: String, _ kind: String, _ size: TileSize, at cell: (Int, Int)? = nil, label: String? = nil, phone: TileSize? = nil, options: TileOptions? = nil) -> SavedTile {
            let link = ["activity", "energy", "weather"].contains(kind) ? nil : id.hasPrefix("scene:") ? id : "\(integration):\(id)"
            return SavedTile(id: "tile-\(id)", kind: kind, link: link, size: size, label: label, options: options, phone: phone.map { PhoneTemplate(size: $0) },
                             at: cell.map { ["8": Cell(column: $0.0, row: $0.1)] })
        }
        var here = TileOptions()
        here.place = Self.toronto
        /// The pages and rooms pack their grids in list order, and each room takes a device's tile from the first page
        /// showing it, so reordering or resizing a tile here can leave a hole in a room; `DemoHomeLayoutTests` checks.
        let layout = [
            tile("front-lock", "lock", TileSize(2, 2)), tile("thermostat", "thermostat", TileSize(4, 2)), tile("garage", "cover", TileSize(2, 1)),
            tile("doorbell", "event", TileSize(2, 1)), tile("main-chandelier", "light", TileSize(2, 2)), tile("side-light", "light", TileSize(1, 1)),
            tile("tv", "switch", TileSize(1, 1)), tile("activity", "activity", TileSize(2, 2), phone: TileSize(4, 2)), tile("night-lamp", "light", TileSize(2, 1)),
            tile("bedroom-fan", "fan", TileSize(1, 1), label: "Standing fan"), tile("bedroom-chandelier", "light", TileSize(1, 1)),
            tile("living-lamp", "light", TileSize(2, 1)), tile("kitchen-pendants", "light", TileSize(2, 1)), tile("dining", "light", TileSize(2, 1)),
            tile("coffee", "switch", TileSize(2, 1)), tile("evening", "scene", TileSize(2, 1)), tile("driveway-camera", "camera", TileSize(4, 3)),
            tile("backyard-camera", "camera", TileSize(4, 3)), tile("music", "media_player", TileSize(4, 2)), tile("front-camera", "camera", TileSize(4, 2)),
            tile("shopping", "todo", TileSize(2, 4)), tile("fridge-power", "sensor", TileSize(4, 2)), tile("sink-leak", "leak", TileSize(2, 2)),
            tile("dishwasher", "sensor", TileSize(4, 2)), tile("kitchen-blinds", "cover", TileSize(2, 2)),
        ]
        let climate = [
            tile("thermostat", "thermostat", TileSize(4, 3)), tile("range-hood", "fan", TileSize(2, 1)), tile("bedroom-temp", "sensor", TileSize(4, 2)),
            tile("bedroom-thermostat", "thermostat", TileSize(4, 3)), tile("kitchen-radiator", "thermostat", TileSize(4, 3)),
            tile("humidifier", "switch", TileSize(2, 1)), tile("kitchen-window", "binary_sensor", TileSize(2, 1)), tile("energy", "energy", TileSize(2, 2)),
            tile("air-quality", "sensor", TileSize(4, 2)), tile("purifier", "fan", TileSize(2, 1)), tile("weather", "weather", TileSize(2, 2), options: here),
            tile("bedroom-humidity", "sensor", TileSize(4, 2)), tile("outdoor-temp", "sensor", TileSize(4, 2)), tile("bedroom-fan", "fan", TileSize(2, 2)),
            tile("kitchen-temp", "sensor", TileSize(4, 2)), tile("living-humidity", "sensor", TileSize(4, 2)), tile("tv-power", "sensor", TileSize(4, 2)),
        ]
        let minimal = [
            tile("thermostat", "thermostat", TileSize(4, 2), at: (0, 0)),
            tile("front-lock", "lock", TileSize(2, 1)), tile("garage", "cover", TileSize(2, 1)),
            tile("kitchen-pendants", "light", TileSize(2, 1)), tile("living-lamp", "light", TileSize(2, 1)),
            tile("dining", "light", TileSize(2, 1)), tile("bedroom-fan", "fan", TileSize(2, 1)),
        ]
        let security = [
            tile("front-lock", "lock", TileSize(2, 1)), tile("garage", "cover", TileSize(2, 1)),
            tile("activity", "activity", TileSize(2, 2), at: (6, 0)),
            tile("back-door", "binary_sensor", TileSize(1, 1)), tile("bedroom-window", "binary_sensor", TileSize(1, 1)),
            tile("hall-motion", "binary_sensor", TileSize(1, 1)), tile("porch", "light", TileSize(1, 1)),
        ]
        let night = [
            tile("scene:good-night", "scene", TileSize(2, 1)), tile("porch", "light", TileSize(2, 1)), tile("bedside", "light", TileSize(2, 1)),
            tile("curtains", "cover", TileSize(2, 2)), tile("garden-gate", "lock", TileSize(2, 2)), tile("bedroom-co2", "sensor", TileSize(4, 2)),
            tile("diffuser", "switch", TileSize(2, 1)), tile("garden-lights", "light", TileSize(2, 2)), tile("alarm", "alarm", TileSize(2, 3)),
            tile("garage", "cover", TileSize(2, 2)), tile("living-window", "binary_sensor", TileSize(2, 1)), tile("front-lock", "lock", TileSize(2, 2)),
            tile("patio-heater", "switch", TileSize(2, 1)), tile("bedroom-window", "binary_sensor", TileSize(2, 1)), tile("blanket", "switch", TileSize(2, 1)),
            tile("reading-light", "light", TileSize(2, 2)), tile("hall-motion", "binary_sensor", TileSize(2, 1)),
            tile("back-door", "binary_sensor", TileSize(2, 1)), tile("fireplace", "switch", TileSize(2, 1)), tile("island", "light", TileSize(2, 1)),
            tile("shelf-lights", "light", TileSize(2, 2)), tile("shades", "cover", TileSize(2, 1)), tile("mailbox", "binary_sensor", TileSize(2, 1)),
            tile("wardrobe", "light", TileSize(2, 2)), tile("bedroom-door", "binary_sensor", TileSize(2, 1)), tile("night-lamp", "light", TileSize(2, 2)),
            tile("sprinklers", "switch", TileSize(2, 1)), tile("smoke", "binary_sensor", TileSize(2, 1)), tile("under-cabinet", "light", TileSize(2, 2)),
            tile("bedroom-blinds", "cover", TileSize(2, 1)), tile("vanity", "light", TileSize(2, 2)), tile("bedroom-tv", "switch", TileSize(2, 1)),
            tile("string-lights", "light", TileSize(2, 2)), tile("vacuum", "vacuum", TileSize(2, 2)), tile("floodlight", "light", TileSize(2, 2)),
            tile("living-lamp", "light", TileSize(2, 1)), tile("kitchen-pendants", "light", TileSize(2, 1)),
        ]
        templates = [
            LayoutTemplate(id: "home", name: "Home", description: "Front door, climate, and garage up top, lights in the middle", tiles: layout, usable: true),
            LayoutTemplate(id: "minimal", name: "Minimal", description: "A large thermostat, the locks, and a few lights", tiles: minimal, usable: true),
            LayoutTemplate(id: "media", name: "Media room", description: "Climate, the lights, and scenes, one tap each", tiles: [
                tile("thermostat", "thermostat", TileSize(2, 2), at: (4, 0)), tile("kitchen-pendants", "light", TileSize(2, 2), at: (0, 0)),
                tile("living-lamp", "light", TileSize(1, 1)), tile("dining", "light", TileSize(1, 1)), tile("tv", "switch", TileSize(2, 1)),
                tile("scene:good-night", "scene", TileSize(2, 1)), tile("evening", "scene", TileSize(2, 1)),
            ], usable: true),
            LayoutTemplate(id: "security", name: "Security", description: "Every way in and what just happened", tiles: security, usable: true),
        ] + areas.compactMap(\.template)
        let scenes = [
            HearthScene(id: "good-night", name: "Good night", icon: "moon", actions: [
                SceneAction(deviceId: "demo:kitchen-pendants", command: .power(false)),
                SceneAction(deviceId: "demo:living-lamp", command: .power(false)),
                SceneAction(deviceId: "demo:dining", command: .power(false)),
                SceneAction(deviceId: "demo:front-lock", command: .lock(true)),
            ]),
        ]
        snapshot = HomeSnapshot(devices: devices, integrations: [IntegrationStatus(id: integration, name: "Demo home", ok: true, deviceCount: devices.count)], cameras: [], scenes: scenes,
                                pages: [DashboardPage(id: "home", name: "Home", layout: layout), DashboardPage(id: "night", name: "Night", layout: night), DashboardPage(id: "climate", name: "Climate", layout: climate), DemoCameras.page], rooms: Array(Set(devices.compactMap(\.room))).sorted(),
                                openMethod: "hold", pinLength: nil, widgets: areas.flatMap(\.widgets), transitReady: true, transitSample: true, sun: Self.sampleSun())
        data = areas.reduce(into: [:]) { $0.merge($1.data) { _, last in last } }

        let now = Date()
        func entry(_ minutes: Double, _ device: String, _ name: String, _ room: String?, _ what: String, _ category: String, by: String?, via: String? = nil) -> ActivityEntry {
            ActivityEntry(id: UUID().uuidString, at: ISO8601.string(now.addingTimeInterval(-minutes * 60)), deviceId: "\(integration):\(device)", name: name, room: room, what: what, category: category, tone: "info", by: by, via: via)
        }
        activity = [
            entry(3, "kitchen-pendants", "Pendants", "Kitchen", "turned on", "lights", by: "Alex"),
            entry(64, "back-door", "Back door", "Kitchen", "opened", "doors", by: nil, via: "at the device"),
            entry(140, "dining", "Dining chandelier", "Kitchen", "turned on", "lights", by: "Alex"),
            entry(1500, "thermostat", "Living room", "Living room", "was set to 20°", "climate", by: "Alex"),
        ]
        activity += [(18, "turned off"), (21, "turned on"), (24, "turned off"), (27, "turned on")].map { entry($0, "porch", "Porch light", "Outside", $1, "lights", by: "Sam") }
        activity += [(41, "closed"), (42, "opened"), (44, "closed"), (47, "opened")].map { entry($0, "garage", "Garage door", "Outside", $1, "doors", by: "Sam") }
        activity += [(52, "locked"), (55, "unlocked")].map { entry($0, "front-lock", "Front door", "Outside", $1, "doors", by: "Sam") }
        activity += [(94, "22"), (94.5, "21.5"), (95, "21"), (96, "20.5")].map { entry($0, "thermostat", "Living room", "Living room", "was set to \($1)°", "climate", by: "Alex") }
        activity += (0..<6).map { entry(1580 + Double($0) * 2, "dining", "Dining chandelier", "Kitchen", $0.isMultiple(of: 2) ? "turned off" : "turned on", "lights", by: "Sam") }
        var together = entry(130, "bedroom-fan", "Ceiling fan and Floor lamp", nil, "turned on", "lights", by: "Alex")
        together.deviceIds = ["\(integration):bedroom-fan", "\(integration):living-lamp"]
        together.members = [ActivityMember(name: "Floor lamp", at: ISO8601.string(now.addingTimeInterval(-130 * 60 + 3))), ActivityMember(name: "Ceiling fan", at: together.at)]
        activity.append(together)
        activity.sort { $0.at > $1.at }
        automations = Self.sampleAutomations(now)
    }

    func send(_ id: String, _ command: DeviceCommand) {
        guard let index = snapshot.devices.firstIndex(where: { $0.id == id }) else { return }
        var next = DemoMusic.apply(command, to: snapshot.devices[index]) ?? snapshot.devices[index].applying(command)
        if case .cover(var cover) = next, cover.state == "opening" || cover.state == "closing" {
            cover.state = cover.state == "opening" ? "open" : "closed"
            cover.position = cover.state == "open" ? 100 : 0
            next = .cover(cover)
        }
        if case .thermostat(var thermostat) = next {
            thermostat.action = Self.action(thermostat.fields)
            next = .thermostat(thermostat)
        }
        let before = snapshot.devices[index]
        if next.state.text != before.state.text { next = next.changed(at: Date()) }
        snapshot.devices[index] = next
        if let what = Self.describe(before, next) { log(next, what) }
    }

    /// Ports the web demo's thermostat: it heats or cools toward its target in the modes that can, and otherwise idles.
    static func action(_ t: Thermostat) -> String {
        let current = t.current ?? 0, goal = t.target ?? current
        if t.mode == "off" { return "off" }
        if t.mode == "dry" { return "drying" }
        if t.mode == "fan" { return "fan" }
        if ["heat", "auto"].contains(t.mode), goal > current + 0.05 { return "heating" }
        if ["cool", "auto"].contains(t.mode), goal < current - 0.05 { return "cooling" }
        return "idle"
    }

    func perform(_ name: String, _ args: [JSONValue]) throws -> String? {
        for area in areas { if let reply = try area.perform(self, name, args) { return reply.id } }
        throw APIError(status: 400, message: "The demo home cannot do that yet.")
    }

    func setWidgets(_ items: [WidgetItem]) { snapshot.widgets = items }

    func setLayout(_ layout: [SavedTile], page: String) { saveLayout(pageId: page, tiles: layout) }

    func setScenes(_ scenes: [HearthScene]) { snapshot.scenes = scenes }

    func value<T: Decodable>(_ key: String, _ type: T.Type = T.self) -> T? { data[key]?.decode(T.self) }

    func set(_ key: String, _ value: some Encodable) { data[key] = JSONValue(value) }

    func saveLayout(pageId: String, tiles: [SavedTile]) {
        guard let index = snapshot.pages.firstIndex(where: { $0.id == pageId }) else { return }
        snapshot.pages[index].layout = tiles
    }

    func setRooms(_ rooms: [String]) { snapshot.rooms = rooms }

    func setPages(_ pages: [DashboardPage]) { snapshot.pages = pages }

    func setBedtime(_ bedtime: Bedtime) { snapshot.bedtime = bedtime }

    func setOpenMethod(_ method: String, pinLength: Int?) { snapshot.openMethod = method; snapshot.pinLength = pinLength }

    private(set) var quiet: Set<String> = []

    func showAs(_ id: String, _ kind: String?) {
        guard let index = snapshot.devices.firstIndex(where: { $0.id == id }) else { return }
        let device = snapshot.devices[index], on = device.isOn
        var base = device.base
        let target = kind ?? base.sourceKind ?? device.kind
        base.sourceKind = kind == nil ? nil : base.sourceKind ?? device.kind
        switch target {
        case "switch": snapshot.devices[index] = .switch(Entity(base: base, state: Switch(on: on)))
        case "fan": snapshot.devices[index] = .fan(Entity(base: base, state: Fan(on: on, adjustable: false, speed: on ? 100 : 0)))
        case "light":
            snapshot.devices[index] = .light(Entity(base: base, state: Light(on: on, dimmable: false, brightness: on ? 100 : 0, supportsColor: false, color: nil, colorMode: nil, temperatureRange: nil, temperature: nil)))
        default: break
        }
    }

    /// Renames a device and the lines it already has in Activity, as the server shows them under its name now.
    func rename(_ id: String, to name: String?) {
        guard let index = snapshot.devices.firstIndex(where: { $0.id == id }) else { return }
        snapshot.devices[index] = snapshot.devices[index].named(name)
        let current = snapshot.devices[index].name
        for line in activity.indices where activity[line].deviceId == id { activity[line].name = current }
    }

    func move(_ id: String, to room: String) {
        guard let index = snapshot.devices.firstIndex(where: { $0.id == id }) else { return }
        snapshot.devices[index] = snapshot.devices[index].inRoom(room.isEmpty ? nil : room)
        if !room.isEmpty, !snapshot.rooms.contains(room) { snapshot.rooms.append(room) }
    }

    func setQuiet(_ ids: [String], _ on: Bool) { if on { quiet.formUnion(ids) } else { quiet.subtract(ids) } }

    /// Moves every device in a room, or out of it when `to` is nil, as the server does with its overrides.
    func moveRoom(_ from: String, to: String?) {
        for index in snapshot.devices.indices where snapshot.devices[index].room == from {
            snapshot.devices[index] = snapshot.devices[index].inRoom(to)
        }
    }

    func runScene(_ id: String) -> SceneRun {
        guard let scene = snapshot.scenes.first(where: { $0.id == id }) else { return SceneRun(ran: 0, failed: []) }
        for action in scene.actions { if let command = action.command { send(action.deviceId, command) } }
        return SceneRun(ran: scene.actions.count, failed: [])
    }

    func ring(_ id: String) {
        guard let index = snapshot.devices.firstIndex(where: { $0.id == id }), case .event(var bell) = snapshot.devices[index] else { return }
        let at = ISO8601.string(Date())
        bell.last = at
        snapshot.devices[index] = .event(bell)
        activity.insert(ActivityEntry(id: UUID().uuidString, at: at, deviceId: id, name: bell.name, room: bell.room, what: "rang", category: "doors", tone: "info", by: nil), at: 0)
    }

    func runFan(_ id: String, until: Date?) {
        guard let index = snapshot.devices.firstIndex(where: { $0.id == id }), case .thermostat(var thermostat) = snapshot.devices[index] else { return }
        thermostat.fanUntil = until.map(ISO8601.string)
        snapshot.devices[index] = .thermostat(thermostat)
    }

    private func log(_ device: Device, _ what: String) {
        let category = ["lock", "cover", "binary_sensor"].contains(device.kind) ? "doors" : device.kind == "thermostat" ? "climate" : "lights"
        activity.insert(ActivityEntry(id: UUID().uuidString, at: ISO8601.string(Date()), deviceId: device.id, name: device.name, room: device.room, what: what, category: category, tone: "info", by: "Alex"), at: 0)
    }

    private static func describe(_ before: Device, _ after: Device) -> String? {
        switch (before, after) {
        case (.thermostat(let a), .thermostat(let b)) where a.target != b.target: "was set to \(Temperature.format(b.target ?? 0))°"
        case (.thermostat(let a), .thermostat(let b)) where a.mode != b.mode: b.mode == "off" ? "was turned off" : "was set to \(b.mode)"
        case (.lock(let a), .lock(let b)) where a.state != b.state: b.state
        case (.cover(let a), .cover(let b)) where a.state != b.state: b.state == "open" ? "opened" : b.state
        case (.light(let a), .light(let b)) where a.on == b.on && a.brightness != b.brightness: "dimmed to \(Int(b.brightness))%"
        default: before.isOn != after.isOn ? (after.isOn ? "turned on" : "turned off") : nil
        }
    }
}

struct DemoReply {
    var id: String?
}

/// One part of the demo home: its devices, a template of tiles that shows them off, widget items, and the server actions it answers.
struct DemoArea {
    var devices: [Device] = []
    var template: LayoutTemplate?
    var widgets: [WidgetItem] = []
    var data: [String: JSONValue] = [:]
    var perform: @MainActor (DemoHome, String, [JSONValue]) throws -> DemoReply? = { _, _, _ in nil }
}
