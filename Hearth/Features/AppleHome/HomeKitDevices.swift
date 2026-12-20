import HomeKit
import Observation
import OSLog
import UIKit

/// The lights, switches, fans, locks, doors, coverings, thermostats and sensors in every Apple Home this device's Apple
/// Account can see, as Hearth devices with ids `homekit:<accessory>:<service>`. Like `HomeKitCameras` it is per device
/// and makes its home manager, which asks for permission, only once switched on. The server never sees these devices.
///
/// HomeKit gives each device its own identifiers for the same accessory, so the layout the server keeps links them as
/// `homekit:<accessory>:<service>?name=…&room=…&own=…&home=…`, adding the service's name and type when the accessory has
/// several, and the name the accessory gives itself, its maker and model, so the server can find the same accessory in
/// Home Assistant however either was renamed: HomeKit has not given apps serial numbers since iOS 11. A link too long
/// drops fields from the end, so the accessory's own name comes before the rest. `localized` swaps each link this device
/// can match for its own id, and `portable` swaps them back on saving, keeping a link made on another device as it was
/// so devices never take turns rewriting it.
///
/// The server's Activity cannot see these devices either, so each change seen while the app is open is reported to it.
@MainActor
@Observable
final class HomeKitDevices: NSObject, HomeKitDeviceSource {
    static let shared = HomeKitDevices()
    private static let enabledKey = "homeKitDevices"
    private static let hiddenKey = "homeKitDevicesHidden"
    private static let matchesKey = "homeKitDeviceMatches"
    private static let longestLink = 300
    private static let fanV2 = "000000B7-0000-1000-8000-0026BB765291"
    private static let timerPrefix = "Hearth timer "
    /// A change this soon after a command sent from here was made by the person signed in.
    private static let mineWindow: TimeInterval = 15
    /// HomeKit reports accessories behind a hub as unreachable for moments at a time while they still answer, so a
    /// device is shown as not responding only after this long unreachable with no read or write getting through.
    private static let unreachableGrace: TimeInterval = 30
    private static let log = Logger(subsystem: "Hearth", category: "HomeKitDevices")

    var enabled: Bool {
        didSet {
            guard enabled != oldValue else { return }
            UserDefaults.standard.set(enabled, forKey: Self.enabledKey)
            enabled ? start() : stop()
        }
    }

    private(set) var access: HomeKitCameras.Access = .off
    private(set) var loaded = false
    /// Still reading Apple Home after launch, so a tile whose device is not found yet should wait rather than ask for a device.
    var settling: Bool { enabled && !loaded && access != .denied && access != .restricted }
    /// Every device found, of which Hearth shows those not in `hidden`.
    private(set) var choices: [Choice] = [] {
        didSet {
            let before = devices
            publish()
            // The accessory's own name, read after launch, changes no device but every link made from it, which the server needs to find the twin.
            if devices == before, choices.map(\.own) != oldValue.map(\.own) { store?.homeKitChanged() }
        }
    }

    /// The keys of the devices left out of Hearth, so a device is shown until it is deselected.
    var hidden: Set<String> {
        didSet {
            guard hidden != oldValue else { return }
            UserDefaults.standard.set(hidden.sorted(), forKey: Self.hiddenKey)
            publish()
        }
    }

    private(set) var devices: [Device] = [] {
        didSet { if devices != oldValue { store?.homeKitChanged() } }
    }

    @ObservationIgnored private weak var store: HomeStore?
    @ObservationIgnored private var manager: HMHomeManager?
    @ObservationIgnored private var rebuilding = false
    @ObservationIgnored private var shown: [String: Choice] = [:]
    @ObservationIgnored private var matches = UserDefaults.standard.dictionary(forKey: HomeKitDevices.matchesKey) as? [String: String] ?? [:]
    @ObservationIgnored private var migrated: Set<[SavedTile]> = []
    /// Each device's last state worth reporting, so a change is reported once it settles, past opening or locking.
    @ObservationIgnored private var reported: [String: String] = [:]
    /// Values read on return from the background or a reload changed at times nobody saw, so they are not reported.
    @ObservationIgnored private var unreportedUntil = Date.distantPast
    @ObservationIgnored private var sentAt: [String: Date] = [:]
    @ObservationIgnored private var unreachableSince: [UUID: Date] = [:]
    @ObservationIgnored private var answeredAt: [UUID: Date] = [:]
    @ObservationIgnored private var silent: Set<UUID> = []
    @ObservationIgnored private var recheckAt: Date?

    override private init() {
        enabled = UserDefaults.standard.bool(forKey: Self.enabledKey)
        hidden = Set(UserDefaults.standard.stringArray(forKey: Self.hiddenKey) ?? [])
        super.init()
        if enabled { start() }
        NotificationCenter.default.addObserver(self, selector: #selector(becameActive), name: UIApplication.didBecomeActiveNotification, object: nil)
    }

    /// HomeKit sends no changes while the app is in the background, so its cached values are stale on return.
    @objc private func becameActive() {
        holdReports()
        for service in manager?.homes.flatMap(\.accessories).flatMap(\.services) ?? [] where Self.kinds.contains(service.serviceType) { read(service) }
    }

    /// Reads a device's state from the accessory itself, as when its tile appears.
    func refresh(_ id: String) {
        if let service = service(id) { read(service) }
    }

    func attach(_ store: HomeStore) {
        self.store = store
        store.homeKit = self
    }

    private func start() {
        guard manager == nil else { return }
        let manager = HMHomeManager()
        manager.delegate = self
        self.manager = manager
        updateAccess(manager.authorizationStatus)
    }

    private func stop() {
        manager?.delegate = nil
        manager = nil
        reported = [:]
        unreachableSince = [:]
        answeredAt = [:]
        silent = []
        choices = []
        loaded = false
        access = .off
    }

    private func updateAccess(_ status: HMHomeManagerAuthorizationStatus) {
        access = status.contains(.authorized) ? .allowed : status.contains(.restricted) ? .restricted : status.contains(.determined) ? .denied : .asking
    }

    private func reload() {
        guard let manager else { return }
        holdReports()
        for home in manager.homes {
            home.delegate = self
            for accessory in home.accessories {
                accessory.delegate = self
                for service in accessory.services where Self.kinds.contains(service.serviceType) { read(service) }
                if let own = accessory.information?.characteristic(HMCharacteristicTypeName), own.value == nil,
                   own.properties.contains(HMCharacteristicPropertyReadable) {
                    let id = accessory.uniqueIdentifier
                    own.readValue { [weak self] error in Task { @MainActor in self?.answered(id, error) } }
                }
            }
        }
        rebuild()
        loaded = true
        sweep()
    }

    /// Listens to every characteristic a device is drawn from and reads them, as HomeKit's cached values can be stale.
    private func read(_ service: HMService) {
        for characteristic in service.characteristics {
            if characteristic.properties.contains(HMCharacteristicPropertySupportsEventNotification) { characteristic.enableNotification(true) { _ in } }
            if characteristic.properties.contains(HMCharacteristicPropertyReadable), let id = service.accessory?.uniqueIdentifier {
                characteristic.readValue { [weak self] error in Task { @MainActor in self?.answered(id, error) } }
            }
        }
    }

    /// Rebuilds once for a burst of reads and changes, such as every tile reading its device at launch.
    private func soon() {
        guard !rebuilding else { return }
        rebuilding = true
        Task {
            try? await Task.sleep(for: .milliseconds(200))
            rebuilding = false
            rebuild()
        }
    }

    private func rebuild() {
        guard let manager else { return }
        choices = manager.homes.flatMap { home in
            home.accessories.flatMap { accessory in
                let room = accessory.room.flatMap { $0 == home.roomForEntireHome() ? nil : $0.name }
                let shared = accessory.services.count(where: { Self.kinds.contains($0.serviceType) }) > 1
                let hardware = Self.hardware(accessory)
                return accessory.services.compactMap { service in
                    Self.device(service, of: accessory, room: room, available: available(accessory)).map {
                        Choice(device: $0, home: home.name, accessory: accessory.name, service: service.name, type: Self.short(service.serviceType), shared: shared,
                               own: hardware.own, maker: hardware.maker, model: hardware.model)
                    }
                }
            }
        }
        .sorted { ($0.home, $0.device.room ?? "~", $0.device.name) < ($1.home, $1.device.room ?? "~", $1.device.name) }
        reportChanges()
    }

    /// A read, write or change that got through shows the accessory is there, whatever `isReachable` says; a failed read
    /// changes nothing, since reads time out on reachable accessories too.
    private func answered(_ id: UUID, _ error: (any Error)? = nil) {
        if error == nil { answeredAt[id] = Date() }
        soon()
    }

    private func available(_ accessory: HMAccessory) -> Bool {
        let id = accessory.uniqueIdentifier, now = Date()
        if accessory.isReachable {
            unreachableSince[id] = nil
            if silent.remove(id) != nil { Self.log.info("\(accessory.name, privacy: .private) is reachable again") }
            return true
        }
        let since = unreachableSince[id] ?? now
        unreachableSince[id] = since
        let quietSince = max(since, answeredAt[id] ?? .distantPast)
        guard now.timeIntervalSince(quietSince) >= Self.unreachableGrace else {
            if silent.remove(id) != nil { Self.log.info("\(accessory.name, privacy: .private) answered while unreachable; shown as available") }
            recheck(at: quietSince.addingTimeInterval(Self.unreachableGrace))
            return true
        }
        if silent.insert(id).inserted {
            Self.log.notice("\(accessory.name, privacy: .private) unreachable for \(Int(now.timeIntervalSince(since)))s with nothing getting through; shown as not responding")
        }
        return false
    }

    private func recheck(at date: Date) {
        if let recheckAt, recheckAt <= date, recheckAt > Date() { return }
        recheckAt = date
        Task {
            try? await Task.sleep(for: .seconds(max(0, date.timeIntervalSinceNow) + 0.1))
            guard recheckAt == date else { return }
            recheckAt = nil
            rebuild()
        }
    }

    /// The name the accessory gives itself, which renaming it in Apple Home leaves alone, its maker and model, from its
    /// Accessory Information service; any of them may be missing.
    private static func hardware(_ accessory: HMAccessory) -> (own: String?, maker: String?, model: String?) {
        let text = { (type: String) -> String? in
            guard let value = (accessory.information?.characteristic(type)?.value as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) else { return nil }
            return value.isEmpty ? nil : value
        }
        let maker = accessory.manufacturer?.trimmingCharacters(in: .whitespacesAndNewlines), model = accessory.model?.trimmingCharacters(in: .whitespacesAndNewlines)
        return (text(HMCharacteristicTypeName), maker?.isEmpty == false ? maker : text(HMCharacteristicTypeManufacturer),
                model?.isEmpty == false ? model : text(HMCharacteristicTypeModel))
    }

    // MARK: Activity

    private func holdReports() {
        unreportedUntil = Date().addingTimeInterval(5)
    }

    /// Reports each shown device whose state settled on another since the last look, unless the values were only read
    /// afresh or its tile is kept out of Activity.
    private func reportChanges() {
        let reporting = loaded && Date() >= unreportedUntil && UIApplication.shared.applicationState == .active
        let quiet = Set((store?.snapshot?.pages.flatMap(\.layout) ?? []).filter { $0.options?.flag("quiet") == true }.compactMap { $0.link.flatMap { ActivityTiles.appleKey($0, homeKit: self) } })
        for choice in choices {
            guard let now = Self.reportable(choice.device) else { continue }
            let was = reported.updateValue(now.state, forKey: choice.id)
            guard reporting, let was, was != now.state, !hidden.contains(choice.key) else { continue }
            let link = Self.link(choice)
            if let key = ActivityTiles.appleKey(link, homeKit: self), quiet.contains(key) { continue }
            let mine = sentAt[choice.id].map { -$0.timeIntervalSinceNow < Self.mineWindow } ?? false
            store?.report(AppleHomeChange(link: link, name: choice.device.name, room: choice.device.room, kind: now.kind, state: now.state, mine: mine))
        }
    }

    /// What Activity tells of a device, as the server's report names it, or nil while it is between states or unreachable.
    static func reportable(_ device: Device) -> (kind: String, state: String)? {
        guard device.base.available else { return nil }
        switch device {
        case .light(let light): return ("light", light.on ? "on" : "off")
        case .switch(let entity): return ("switch", entity.on ? "on" : "off")
        case .fan(let fan): return ("fan", fan.on ? "on" : "off")
        case .lock(let lock): return ["locked", "unlocked", "jammed"].contains(lock.state) ? ("lock", lock.state) : nil
        case .cover(let cover): return ["open", "closed"].contains(cover.state) ? (cover.coverClass == "garage" ? "garage" : "blind", cover.state) : nil
        case .binarySensor(let sensor) where sensor.sensorClass == "door": return ("door", sensor.active ? "open" : "closed")
        default: return nil
        }
    }

    private func publish() {
        let visible = choices.filter { !hidden.contains($0.key) }
        shown = Dictionary(visible.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        devices = visible.map(\.device).sorted { ($0.room ?? "~", $0.name) < ($1.room ?? "~", $1.name) }
    }

    func shows(_ choice: Choice) -> Bool { !hidden.contains(choice.key) }

    func show(_ choice: Choice, _ shown: Bool) {
        if shown { hidden.remove(choice.key) } else { hidden.insert(choice.key) }
    }

    func showAll(_ shown: Bool) {
        hidden = shown ? hidden.subtracting(choices.map(\.key)) : hidden.union(choices.map(\.key))
    }

    /// A device found in Apple Home, kept shown or hidden under its home, room, accessory and service names, as HomeKit's
    /// identifiers for the same accessory differ between devices.
    struct Choice: Identifiable, Equatable {
        let device: Device
        let home: String
        let accessory: String
        let service: String
        let type: String
        /// Whether the accessory has other services Hearth shows, such as the outlets of a strip.
        let shared: Bool
        let own: String?
        let maker: String?
        let model: String?

        var id: String { device.id }
        var key: String { [home, device.room ?? "", accessory, service].joined(separator: "\n") }
    }

    // MARK: Links

    /// The device id within a link to an Apple Home device, made on this device or another.
    static func id(_ link: String?) -> String? {
        guard let link, link.hasPrefix(Device.homeKitIntegration + ":") else { return nil }
        let id = String(link.prefix { $0 != "?" })
        let parts = id.split(separator: ":", omittingEmptySubsequences: false)
        return parts.count == 3 && parts.dropFirst().allSatisfy { UUID(uuidString: String($0)) != nil } ? id : nil
    }

    /// The name a link was made with, for a tile whose device this device can't match.
    static func name(_ link: String?) -> String? {
        guard let link, id(link) != nil else { return nil }
        let fields = fields(link)
        return fields["service"] ?? fields["name"]
    }

    static func link(_ choice: Choice) -> String {
        let fields = [("name", choice.accessory), ("service", choice.shared ? choice.service : nil), ("type", choice.shared ? choice.type : nil),
                      ("room", choice.device.room), ("own", choice.own), ("home", choice.home), ("maker", choice.maker), ("model", choice.model)]
            .compactMap { key, value in value.map { URLQueryItem(name: key, value: $0) } }
        for count in stride(from: fields.count, to: 0, by: -1) {
            var components = URLComponents()
            components.queryItems = Array(fields.prefix(count))
            let link = choice.id + (components.string ?? "")
            if link.count <= longestLink { return link }
        }
        return choice.id
    }

    func link(_ id: String) -> String { shown[id].map(Self.link) ?? id }

    /// The id on this device of the device a link stands for: the same id, a match remembered here, then the shown
    /// device the link's names narrow to one, from home, room, accessory and service down to the accessory alone, then
    /// the one the tile's label names. A new match is remembered, so a later rename keeps it.
    func resolve(_ link: String?, label: String? = nil) -> String? {
        guard let link, let id = Self.id(link) else { return nil }
        if shown[id] != nil { return id }
        if let local = matches[id], shown[local] != nil { return local }
        let wanted = Self.fields(link), all = Array(shown.values)
        var levels: [[Choice]] = []
        if let name = wanted["name"] {
            let named = all.filter { Self.same($0.accessory, name) }
            let typed = named.filter { Self.same($0.type, wanted["type"]) }
            let serviced = typed.filter { Self.same($0.service, wanted["service"]) }
            let placed = serviced.filter { Self.same($0.device.room ?? "", wanted["room"]) }
            levels = [placed.filter { Self.same($0.home, wanted["home"]) }, placed, serviced, typed, named]
        }
        if let label { levels.append(all.filter { Self.same($0.device.name, label) }) }
        guard let match = levels.first(where: { $0.count == 1 })?.first else { return nil }
        matches[id] = match.id
        UserDefaults.standard.set(matches, forKey: Self.matchesKey)
        return match.id
    }

    /// The home with each Apple Home link in its layout that this device can match replaced by this device's id.
    func localized(_ snapshot: HomeSnapshot) -> HomeSnapshot {
        var snapshot = snapshot
        for page in snapshot.pages.indices {
            for index in snapshot.pages[page].layout.indices {
                let tile = snapshot.pages[page].layout[index]
                if let local = resolve(tile.link, label: tile.label) { snapshot.pages[page].layout[index].link = local }
                if let local = resolve(tile.when?.device?.id) { snapshot.pages[page].layout[index].when?.device?.id = local }
            }
        }
        return snapshot
    }

    /// Tiles to save, with links other devices can match. A tile still on the device its saved link stood for keeps that
    /// link when it was made on another device; otherwise its link is made afresh from this device's names.
    func portable(_ layout: [SavedTile], stored: [SavedTile]) -> [SavedTile] {
        let before = Dictionary(stored.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return layout.map { tile in
            var tile = tile
            let was = before[tile.id]
            tile.link = portable(tile.link, was: was?.link, label: tile.label)
            if let id = tile.when?.device?.id { tile.when?.device?.id = portable(id, was: was?.when?.device?.id) ?? id }
            return tile
        }
    }

    private func portable(_ link: String?, was: String?, label: String? = nil) -> String? {
        if Self.id(link) == nil, let id = HomeKitCameras.id(link), let camera = HomeKitCameras.shared.camera(id), camera.sample == nil { return HomeKitCameras.link(camera) }
        guard let local = resolve(link, label: label), let choice = shown[local] else { return link }
        if let was, Self.id(was) != local, resolve(was, label: label) == local { return Self.withHardware(was, of: choice) }
        return Self.link(choice)
    }

    /// A link made on another device, with the accessory's own name, maker and model it lacks, which are the same on every device.
    private static func withHardware(_ link: String, of choice: Choice) -> String {
        guard fields(link)["own"] == nil, choice.own != nil, var components = URLComponents(string: link) else { return link }
        var items = components.queryItems ?? []
        for (key, value) in [("own", choice.own), ("maker", choice.maker), ("model", choice.model)] {
            guard let value, !items.contains(where: { $0.name == key }) else { continue }
            components.queryItems = items + [URLQueryItem(name: key, value: value)]
            guard let longer = components.string, longer.count <= longestLink else { break }
            items = components.queryItems ?? items
        }
        components.queryItems = items
        return components.string ?? link
    }

    /// Saves again each page the server keeps with a link to one of this device's own devices or cameras that lacks its
    /// names or carries old ones, so other devices can match it. Each layout is tried once.
    func migrate(_ reported: HomeSnapshot) {
        guard let store, !shown.isEmpty || HomeKitCameras.shared.loaded else { return }
        for page in reported.pages {
            let layout = portable(page.layout, stored: page.layout)
            guard layout != page.layout, migrated.insert(layout).inserted else { continue }
            Task { try? await store.perform("saveLayout", JSONValue(layout), .string(page.id)) }
        }
    }

    static func fields(_ link: String) -> [String: String] {
        guard let start = link.firstIndex(of: "?"), let items = URLComponents(string: String(link[start...]))?.queryItems else { return [:] }
        return Dictionary(items.compactMap { item in item.value.flatMap { $0.isEmpty ? nil : (item.name, $0) } }, uniquingKeysWith: { first, _ in first })
    }

    private static func same(_ value: String, _ wanted: String?) -> Bool {
        wanted.map { value.localizedCaseInsensitiveCompare($0) == .orderedSame } ?? true
    }

    private static func short(_ type: String) -> String {
        String(type.prefix { $0 != "-" }.drop { $0 == "0" })
    }

    // MARK: Commands

    func send(_ device: Device, _ command: DeviceCommand) async throws {
        guard let service = service(device.id) else { throw APIError(status: 404, message: "\(device.name) is no longer in Apple Home.") }
        let planned = Self.writes(command, to: service) ?? []
        let writes = planned.compactMap { type, value in service.characteristic(type).map { ($0, value) } }
        guard !planned.isEmpty, writes.count == planned.count else { throw APIError(status: 400, message: "\(device.name) cannot do that through Apple Home.") }
        sentAt[device.id] = Date()
        for (characteristic, value) in writes { try await characteristic.writeValue(characteristic.formatted(value)) }
        if let accessory = service.accessory { answeredAt[accessory.uniqueIdentifier] = Date() }
        for characteristic in service.characteristics where characteristic.properties.contains(HMCharacteristicPropertyReadable) { try? await characteristic.readValue() }
        rebuild()
    }

    private func service(_ id: String) -> HMService? {
        let parts = id.split(separator: ":").map(String.init)
        guard parts.count == 3, parts[0] == Device.homeKitIntegration, let accessory = UUID(uuidString: parts[1]), let service = UUID(uuidString: parts[2]) else { return nil }
        return manager?.homes.lazy.flatMap(\.accessories).first { $0.uniqueIdentifier == accessory }?.services.first { $0.uniqueIdentifier == service }
    }

    /// The characteristics a command sets, in order, with values in HomeKit's units; nil when the service cannot do it.
    private static func writes(_ command: DeviceCommand, to service: HMService) -> [(String, Double)]? {
        let power = { (on: Bool) in service.has(HMCharacteristicTypePowerState) ? (HMCharacteristicTypePowerState, on ? 1.0 : 0) : (HMCharacteristicTypeActive, on ? 1 : 0) }
        switch (service.serviceType, command) {
        case (HMServiceTypeThermostat, .power(let on)): return [(HMCharacteristicTypeTargetHeatingCooling, on ? 1 : 0)]
        case (HMServiceTypeThermostat, .targetTemperature(let value)): return [(HMCharacteristicTypeTargetTemperature, value)]
        case (HMServiceTypeThermostat, .thermostatMode(let mode)): return modes.firstIndex(of: mode).map { [(HMCharacteristicTypeTargetHeatingCooling, Double($0))] }
        case (HMServiceTypeLockMechanism, .lock(let locked)): return [(HMCharacteristicTypeTargetLockMechanismState, locked ? 1 : 0)]
        case (HMServiceTypeGarageDoorOpener, .cover(let action)) where action != "stop": return [(HMCharacteristicTypeTargetDoorState, action == "open" ? 0 : 1)]
        case (HMServiceTypeWindowCovering, .cover("stop")): return [(HMCharacteristicTypeHoldPosition, 1)]
        case (HMServiceTypeWindowCovering, .cover(let action)): return [(HMCharacteristicTypeTargetPosition, action == "open" ? 100 : 0)]
        case (HMServiceTypeWindowCovering, .coverPosition(let value)): return [(HMCharacteristicTypeTargetPosition, value)]
        case (HMServiceTypeLightbulb, .brightness(let value)), (HMServiceTypeFan, .fanSpeed(let value)), (fanV2, .fanSpeed(let value)):
            let level = service.serviceType == HMServiceTypeLightbulb ? HMCharacteristicTypeBrightness : HMCharacteristicTypeRotationSpeed
            return value > 0 ? [power(true), (level, value)] : [power(false)]
        case (HMServiceTypeLightbulb, .color(let hue, let saturation)): return [power(true), (HMCharacteristicTypeHue, hue), (HMCharacteristicTypeSaturation, saturation)]
        case (HMServiceTypeLightbulb, .temperature(let kelvin)): return [power(true), (HMCharacteristicTypeColorTemperature, 1_000_000 / max(1, kelvin))]
        case (HMServiceTypeLightbulb, .power(let on)), (HMServiceTypeSwitch, .power(let on)), (HMServiceTypeOutlet, .power(let on)), (HMServiceTypeFan, .power(let on)), (fanV2, .power(let on)):
            return [power(on)]
        default: return nil
        }
    }

    // MARK: Timers

    /// Has the home hub switch a device on or off later, so it happens with the app closed, replacing the timer Hearth set
    /// for it before. HomeKit fires timers only on the minute, so this returns the minute it fires.
    func switchLater(_ device: Device, on: Bool, after seconds: Int) async throws -> Date {
        guard let service = service(device.id), let home = manager?.homes.first(where: { $0.accessories.contains { $0 === service.accessory } }),
              let (type, value) = Self.writes(.power(on), to: service)?.first, let characteristic = service.characteristic(type)
        else { throw APIError(status: 404, message: "\(device.name) is no longer in Apple Home.") }
        let name = Self.timerPrefix + service.uniqueIdentifier.uuidString
        await remove([name], from: home)
        let at = Date().addingTimeInterval(Double(seconds))
        var fire = Date(timeIntervalSinceReferenceDate: (at.timeIntervalSinceReferenceDate / 60).rounded() * 60)
        if fire.timeIntervalSinceNow < 30 { fire += 60 }
        do {
            let actions = try await home.addActionSet(named: name)
            try await actions.addAction(HMCharacteristicWriteAction(characteristic: characteristic, targetValue: characteristic.formatted(value)))
            let trigger = HMTimerTrigger(name: name, fireDate: fire, recurrence: nil)
            try await home.addTrigger(trigger)
            try await trigger.addActionSet(actions)
            try await trigger.enable(true)
        } catch {
            await remove([name], from: home)
            if let error = error as? HMError, [.noHomeHub, .noCompatibleHomeHub].contains(error.code) {
                throw APIError(status: 503, message: "Timers for Apple Home devices need a home hub, such as an Apple TV or HomePod, set up in the Home app.")
            }
            throw error
        }
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(fire.timeIntervalSinceNow + 90))
            self?.sweep()
        }
        return fire
    }

    /// Removes the timers Hearth set that have fired, with their action sets.
    private func sweep() {
        for home in manager?.homes ?? [] {
            let fired = home.triggers.compactMap { $0 as? HMTimerTrigger }.filter { $0.name.hasPrefix(Self.timerPrefix) && $0.fireDate.timeIntervalSinceNow < -60 }
            if !fired.isEmpty { Task { await remove(Set(fired.map(\.name)), from: home) } }
        }
    }

    private func remove(_ names: Set<String>, from home: HMHome) async {
        for trigger in home.triggers where names.contains(trigger.name) { try? await home.removeTrigger(trigger) }
        for actions in home.actionSets where names.contains(actions.name) { try? await home.removeActionSet(actions) }
    }

    // MARK: Mapping

    private static let kinds: Set<String> = [
        HMServiceTypeLightbulb, HMServiceTypeSwitch, HMServiceTypeOutlet, HMServiceTypeFan, fanV2, HMServiceTypeLockMechanism,
        HMServiceTypeGarageDoorOpener, HMServiceTypeWindowCovering, HMServiceTypeThermostat, HMServiceTypeTemperatureSensor,
        HMServiceTypeHumiditySensor, HMServiceTypeContactSensor, HMServiceTypeMotionSensor, HMServiceTypeLeakSensor, HMServiceTypeSmokeSensor,
    ]

    private static let modes = ["off", "heat", "cool", "auto"]

    static func id(_ accessory: HMAccessory, _ service: HMService) -> String {
        "\(Device.homeKitIntegration):\(accessory.uniqueIdentifier.uuidString):\(service.uniqueIdentifier.uuidString)"
    }

    private static func device(_ service: HMService, of accessory: HMAccessory, room: String?, available: Bool) -> Device? {
        let base = DeviceBase(id: id(accessory, service), integrationId: Device.homeKitIntegration, name: service.name.isEmpty ? accessory.name : service.name,
                              room: room, available: available)
        let value = { (type: String) in service.number(type) }
        switch service.serviceType {
        case HMServiceTypeLightbulb:
            let supportsColor = service.has(HMCharacteristicTypeHue) && service.has(HMCharacteristicTypeSaturation)
            let mireds = service.characteristic(HMCharacteristicTypeColorTemperature)
            let range = mireds?.metadata.flatMap { meta in
                meta.minimumValue.flatMap { low in meta.maximumValue.map { KelvinRange(min: 1_000_000 / $0.doubleValue, max: 1_000_000 / low.doubleValue) } }
            }
            let temperature = mireds.flatMap { ($0.value as? NSNumber).map { 1_000_000 / max(1, $0.doubleValue) } }
            let color = supportsColor ? HueSaturation(hue: value(HMCharacteristicTypeHue) ?? 0, saturation: value(HMCharacteristicTypeSaturation) ?? 0) : nil
            let colorMode = supportsColor && (temperature == nil || (color?.saturation ?? 0) > 0) ? "color" : temperature != nil ? "white" : nil
            return .light(Entity(base: base, state: Light(on: service.flag(HMCharacteristicTypePowerState), dimmable: service.has(HMCharacteristicTypeBrightness),
                                                          brightness: value(HMCharacteristicTypeBrightness) ?? 0, supportsColor: supportsColor, color: color,
                                                          colorMode: colorMode, temperatureRange: range, temperature: temperature)))
        case HMServiceTypeSwitch, HMServiceTypeOutlet:
            return .switch(Entity(base: base, state: Switch(on: service.flag(HMCharacteristicTypePowerState))))
        case HMServiceTypeFan, fanV2:
            let speed = service.characteristic(HMCharacteristicTypeRotationSpeed)
            return .fan(Entity(base: base, state: Fan(on: service.flag(HMCharacteristicTypePowerState) || service.flag(HMCharacteristicTypeActive),
                                                      adjustable: speed != nil, speed: speed.map(\.percent) ?? 0)))
        case HMServiceTypeLockMechanism:
            let current = value(HMCharacteristicTypeCurrentLockMechanismState).map(Int.init), target = value(HMCharacteristicTypeTargetLockMechanismState).map(Int.init)
            let state = switch (current, target) {
            case (0, 1): "locking"
            case (1, 0): "unlocking"
            case (0, _): "unlocked"
            case (1, _): "locked"
            case (2, _): "jammed"
            default: "unknown"
            }
            return .lock(Entity(base: base, state: Lock(state: state)))
        case HMServiceTypeGarageDoorOpener:
            let state = ["open", "closed", "opening", "closing", "stopped"][safe: value(HMCharacteristicTypeCurrentDoorState).map(Int.init)] ?? "unknown"
            return .cover(Entity(base: base, state: Cover(coverClass: "garage", state: state, position: nil, canStop: false, canSetPosition: false)))
        case HMServiceTypeWindowCovering:
            let current = value(HMCharacteristicTypeCurrentPosition) ?? 0, target = value(HMCharacteristicTypeTargetPosition) ?? current
            let state = target > current ? "opening" : target < current ? "closing" : current == 0 ? "closed" : "open"
            return .cover(Entity(base: base, state: Cover(coverClass: "blind", state: state, position: current, canStop: service.has(HMCharacteristicTypeHoldPosition),
                                                          canSetPosition: true)))
        case HMServiceTypeThermostat:
            let target = service.characteristic(HMCharacteristicTypeTargetTemperature)
            let action = ["idle", "heating", "cooling"][safe: value(HMCharacteristicTypeCurrentHeatingCooling).map(Int.init)]
            return .thermostat(Entity(base: base, state: Thermostat(
                unit: "C", current: value(HMCharacteristicTypeCurrentTemperature), target: value(HMCharacteristicTypeTargetTemperature),
                min: target?.metadata?.minimumValue?.doubleValue ?? 10, max: target?.metadata?.maximumValue?.doubleValue ?? 38,
                step: target?.metadata?.stepValue?.doubleValue ?? 0.5, mode: modes[safe: value(HMCharacteristicTypeTargetHeatingCooling).map(Int.init)] ?? "off",
                modes: modes, action: action, humidity: value(HMCharacteristicTypeCurrentRelativeHumidity), preset: nil, presets: [], fanMode: nil, fanModes: [])))
        case HMServiceTypeTemperatureSensor:
            return .sensor(Entity(base: base, state: Sensor(sensorClass: "temperature", value: value(HMCharacteristicTypeCurrentTemperature), unit: "°C")))
        case HMServiceTypeHumiditySensor:
            return .sensor(Entity(base: base, state: Sensor(sensorClass: "humidity", value: value(HMCharacteristicTypeCurrentRelativeHumidity), unit: "%")))
        case HMServiceTypeContactSensor:
            return .binarySensor(Entity(base: base, state: BinarySensor(sensorClass: "door", active: value(HMCharacteristicTypeContactState) == 1)))
        case HMServiceTypeMotionSensor:
            return .binarySensor(Entity(base: base, state: BinarySensor(sensorClass: "motion", active: service.flag(HMCharacteristicTypeMotionDetected))))
        case HMServiceTypeLeakSensor:
            return .binarySensor(Entity(base: base, state: BinarySensor(sensorClass: "leak", active: value(HMCharacteristicTypeLeakDetected) == 1)))
        case HMServiceTypeSmokeSensor:
            return .binarySensor(Entity(base: base, state: BinarySensor(sensorClass: "smoke", active: value(HMCharacteristicTypeSmokeDetected) == 1)))
        default:
            return nil
        }
    }
}

extension HomeKitDevices: HMHomeManagerDelegate, HMHomeDelegate, HMAccessoryDelegate {
    nonisolated func homeManager(_ manager: HMHomeManager, didUpdate status: HMHomeManagerAuthorizationStatus) {
        Task { @MainActor in
            guard manager === self.manager else { return }
            updateAccess(status)
            reload()
        }
    }

    nonisolated func homeManagerDidUpdateHomes(_ manager: HMHomeManager) {
        Task { @MainActor in
            guard manager === self.manager else { return }
            updateAccess(manager.authorizationStatus)
            reload()
        }
    }

    nonisolated func homeManager(_ manager: HMHomeManager, didAdd home: HMHome) { Task { @MainActor in reload() } }
    nonisolated func homeManager(_ manager: HMHomeManager, didRemove home: HMHome) { Task { @MainActor in reload() } }
    nonisolated func home(_ home: HMHome, didAdd accessory: HMAccessory) { Task { @MainActor in reload() } }
    nonisolated func home(_ home: HMHome, didRemove accessory: HMAccessory) { Task { @MainActor in reload() } }
    nonisolated func home(_ home: HMHome, didUpdate room: HMRoom, for accessory: HMAccessory) { Task { @MainActor in rebuild() } }
    nonisolated func home(_ home: HMHome, didUpdateNameFor room: HMRoom) { Task { @MainActor in rebuild() } }
    nonisolated func accessoryDidUpdateName(_ accessory: HMAccessory) { Task { @MainActor in rebuild() } }
    nonisolated func accessory(_ accessory: HMAccessory, didUpdateNameFor service: HMService) { Task { @MainActor in rebuild() } }
    nonisolated func accessoryDidUpdateReachability(_ accessory: HMAccessory) { Task { @MainActor in reload() } }
    nonisolated func accessoryDidUpdateServices(_ accessory: HMAccessory) { Task { @MainActor in reload() } }
    nonisolated func accessory(_ accessory: HMAccessory, service: HMService, didUpdateValueFor characteristic: HMCharacteristic) {
        let id = accessory.uniqueIdentifier
        Task { @MainActor in answered(id) }
    }
}

private extension HMAccessory {
    var information: HMService? { services.first { $0.serviceType == HMServiceTypeAccessoryInformation } }
}

private extension HMService {
    func characteristic(_ type: String) -> HMCharacteristic? { characteristics.first { $0.characteristicType == type } }
    func has(_ type: String) -> Bool { characteristic(type) != nil }
    func number(_ type: String) -> Double? { (characteristic(type)?.value as? NSNumber)?.doubleValue }
    func flag(_ type: String) -> Bool { (characteristic(type)?.value as? NSNumber)?.boolValue ?? false }
}

private extension HMCharacteristic {
    /// A value in the characteristic's own format and range; speeds arrive as a percentage of its maximum.
    func formatted(_ value: Double) -> NSNumber {
        let low = metadata?.minimumValue?.doubleValue ?? -.infinity, top = metadata?.maximumValue?.doubleValue ?? .infinity
        let scaled = characteristicType == HMCharacteristicTypeRotationSpeed && top.isFinite ? value / 100 * top : value
        let clamped = min(top, max(low, scaled))
        switch metadata?.format {
        case HMCharacteristicMetadataFormatBool: return NSNumber(value: clamped != 0)
        case HMCharacteristicMetadataFormatFloat: return NSNumber(value: clamped)
        default: return NSNumber(value: Int(clamped.rounded()))
        }
    }

    var percent: Double {
        let top = metadata?.maximumValue?.doubleValue ?? 100
        return ((value as? NSNumber)?.doubleValue ?? 0) / (top > 0 ? top : 100) * 100
    }
}

private extension Array {
    subscript(safe index: Int?) -> Element? {
        guard let index, indices.contains(index) else { return nil }
        return self[index]
    }
}
