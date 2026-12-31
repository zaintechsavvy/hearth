import HomeKit
import Observation
import OSLog
import UIKit

/// The lights, switches, fans, locks, doors, coverings, thermostats and sensors in every Apple Home this device's Apple
/// Account can see, as Hearth devices with ids `homekit:<accessory>:<service>`. Like `HomeKitCameras` it is per device
/// and makes its home manager, which asks for permission, only once switched on. The server never sees these devices.
///
/// Match shared references against this Apple Home. The original names and
/// hardware identifiers are used only on this device.
@MainActor
@Observable
final class HomeKitDevices: NSObject, HomeKitDeviceSource {
    static let shared = HomeKitDevices()
    private static let enabledKey = "homeKitDevices"
    private static let hiddenKey = "homeKitDevicesHidden"
    private static let matchesKey = "homeKitDeviceMatches"
    private static let fanV2 = "000000B7-0000-1000-8000-0026BB765291"
    private static let timerPrefix = "Hearth timer "
    /// Errors that mean the accessory itself did not answer, as opposed to a refused or malformed request.
    private static let silences: Set<HMError.Code> = [
        .accessoryNotReachable, .bridgedAccessoryNotReachable, .communicationFailure, .accessoryCommunicationFailure,
        .operationTimedOut, .timedOutWaitingForAccessory,
    ]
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
    var settling: Bool { enabled && !loaded && access != .denied && access != .restricted }
    /// Every device found, of which Hearth shows those not in `hidden`.
    private(set) var choices: [Choice] = [] {
        didSet {
            publish()
        }
    }

    /// The keys of the devices left out of Hearth, so a device is shown until it is deselected.
    var hidden: Set<String> {
        didSet {
            guard hidden != oldValue else { return }
            LocalAppleHome.setPreference(hidden.sorted(), key: Self.hiddenKey)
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
    @ObservationIgnored private var matches = LocalAppleHome.preference(HomeKitDevices.matchesKey, fallback: [String: String]())
    /// Accessories whose latest read or write went unanswered, with nothing getting through since.
    @ObservationIgnored private var silent: Set<UUID> = []
    /// Accessories that answered a read or write, or failed to, since Apple Home devices were switched on. Until then
    /// HomeKit's values are only what it cached, so the device shows as unknown.
    @ObservationIgnored private var heard: Set<UUID> = []

    override private init() {
        enabled = UserDefaults.standard.bool(forKey: Self.enabledKey)
        hidden = Set(LocalAppleHome.preference(Self.hiddenKey, fallback: [String]()))
        super.init()
        if enabled { start() }
        NotificationCenter.default.addObserver(self, selector: #selector(becameActive), name: UIApplication.didBecomeActiveNotification, object: nil)
    }

    /// HomeKit sends no changes while the app is in the background, so its cached values are stale on return.
    @objc private func becameActive() {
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
        silent = []
        heard = []
        choices = []
        loaded = false
        access = .off
    }

    private func updateAccess(_ status: HMHomeManagerAuthorizationStatus) {
        access = status.contains(.authorized) ? .allowed : status.contains(.restricted) ? .restricted : status.contains(.determined) ? .denied : .asking
    }

    private func reload() {
        guard let manager else { return }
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
                    Self.device(service, of: accessory, room: room, available: !silent.contains(accessory.uniqueIdentifier),
                                unknown: !heard.contains(accessory.uniqueIdentifier)).map {
                        Choice(device: $0, home: home.name, accessory: accessory.name, service: service.name, type: Self.short(service.serviceType), shared: shared,
                               own: hardware.own, maker: hardware.maker, model: hardware.model)
                    }
                }
            }
        }
        .sorted { ($0.home, $0.device.room ?? "~", $0.device.name) < ($1.home, $1.device.room ?? "~", $1.device.name) }
    }

    /// As in the Home app, an accessory is not responding only once a read or write to it goes unanswered, until anything
    /// gets through again. `isReachable` is ignored: accessories behind a hub often report false while fully controllable.
    private func answered(_ id: UUID, _ error: (any Error)? = nil) {
        heard.insert(id)
        let name = manager?.homes.lazy.flatMap(\.accessories).first { $0.uniqueIdentifier == id }?.name ?? id.uuidString
        if let error = error as? HMError, Self.silences.contains(error.code) {
            if silent.insert(id).inserted { Self.log.notice("\(name, privacy: .private) did not answer (HMError \(error.code.rawValue)); shown as not responding") }
        } else if error == nil, silent.remove(id) != nil {
            Self.log.info("\(name, privacy: .private) answered; shown as available")
        }
        soon()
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
        if let shared = SharedAppleLink(link) { return shared.kind == .device ? link : nil }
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

    /// A local lookup key. SharedAppleLink turns this into a salted reference for saving.
    static func link(_ choice: Choice) -> String {
        var components = URLComponents()
        components.queryItems = [("name", choice.accessory), ("service", choice.shared ? choice.service : nil),
                                 ("type", choice.shared ? choice.type : nil), ("room", choice.device.room), ("home", choice.home)]
            .compactMap { key, value in value.map { URLQueryItem(name: key, value: $0) } }
        return choice.id + (components.string ?? "")
    }

    func link(_ id: String) -> String { shown[id].map(Self.link) ?? id }
    func activityKey(_ id: String) -> String? { ActivityTiles.appleKey(id, homeKit: self) }

    /// The id on this device of the device a link stands for: the same id, a match remembered here, then the shown
    /// device the link's names narrow to one, from home, room, accessory and service down to the accessory alone, then
    /// the one the tile's label names. A new match is remembered, so a later rename keeps it.
    func resolve(_ link: String?, label: String? = nil) -> String? {
        guard let link, let id = Self.id(link) else { return nil }
        if shown[id] != nil { return id }
        if let local = matches[id], shown[local] != nil { return local }
        if let shared = SharedAppleLink(link) {
            guard let match = shared.unique(choices, fields: { Self.fields(Self.link($0)) }), shown[match.id] != nil else { return nil }
            matches[id] = match.id
            LocalAppleHome.setPreference(matches, key: Self.matchesKey)
            return match.id
        }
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
        LocalAppleHome.setPreference(matches, key: Self.matchesKey)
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

    static func fields(_ link: String) -> [String: String] { SharedAppleLink.fields(link) }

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
        let id = service.accessory?.uniqueIdentifier
        do {
            for (characteristic, value) in writes { try await characteristic.writeValue(characteristic.formatted(value)) }
        } catch {
            if let id { answered(id, error) }
            throw error
        }
        if let id { answered(id) }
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
    /// for it before. HomeKit fires timers only on the minute, so it fires on the nearest one at least 30 seconds away.
    func switchLater(_ device: Device, on: Bool, after seconds: Int) async throws {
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

    private static func device(_ service: HMService, of accessory: HMAccessory, room: String?, available: Bool, unknown: Bool) -> Device? {
        let base = DeviceBase(id: id(accessory, service), integrationId: Device.homeKitIntegration, name: service.name.isEmpty ? accessory.name : service.name,
                              room: room, available: available, unknown: unknown)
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
    nonisolated func accessoryDidUpdateReachability(_ accessory: HMAccessory) {
        let name = accessory.name, reachable = accessory.isReachable
        Task { @MainActor in
            Self.log.info("\(name, privacy: .private) reports isReachable \(reachable)")
            reload()
        }
    }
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
