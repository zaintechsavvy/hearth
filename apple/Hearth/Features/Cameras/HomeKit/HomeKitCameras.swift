import HomeKit
import Observation

/// The cameras in every Apple Home this device's Apple Account can see, read straight from HomeKit. It is per device,
/// since HomeKit data belongs to the Apple Account rather than the Hearth household, and the home manager, which asks
/// for permission the first time, is only made once it is switched on.
@MainActor
@Observable
final class HomeKitCameras: NSObject {
    enum Access: Equatable {
        case off, asking, denied, restricted, allowed
    }

    static let shared = HomeKitCameras()
    static let linkPrefix = "homekit:"
    private static let enabledKey = "homeKitCameras"
    private static let matchesKey = "homeKitCameraMatches"

    var enabled: Bool {
        didSet {
            guard enabled != oldValue else { return }
            UserDefaults.standard.set(enabled, forKey: Self.enabledKey)
            enabled ? start() : stop()
        }
    }

    /// In the demo home, once Home access is allowed, a sample camera joins the real ones: no simulator streams HomeKit video.
    var demo = false
    @ObservationIgnored var ring: ((HomeKitCamera) -> Void)?
    private(set) var access: Access = .off
    private(set) var loaded = false
    private var found: [HomeKitCamera] = []

    @ObservationIgnored private var manager: HMHomeManager?
    @ObservationIgnored private var matches = LocalAppleHome.preference(HomeKitCameras.matchesKey, fallback: [String: String]())
    @ObservationIgnored private let sample = HomeKitCamera(sample: "demo-camera-garden", id: "sample-garden", name: "Garden", room: "Backyard")

    override private init() {
        enabled = UserDefaults.standard.bool(forKey: Self.enabledKey)
        super.init()
        if enabled { start() }
    }

    var cameras: [HomeKitCamera] { found + (demo && access == .allowed ? [sample] : []) }

    /// The demo's tile shows the sample before Apple Home is on, so it never stands as a dead tile.
    func camera(_ id: String) -> HomeKitCamera? { cameras.first { $0.id == id } ?? (demo && !enabled && id == sample.id ? sample : nil) }

    /// The camera a tile's link stands for on this device. HomeKit gives each device its own identifiers for the same
    /// camera, so a link made on another device is matched by the name, room and home it carries, or by the tile's label,
    /// and the match is remembered here so a later rename keeps it.
    func camera(link: String?, label: String? = nil) -> HomeKitCamera? {
        guard let id = Self.id(link) else { return nil }
        if let camera = camera(id) { return camera }
        if let local = matches[id], let camera = camera(local) { return camera }
        if let shared = SharedAppleLink(link) {
            guard shared.kind == .camera, let match = shared.unique(cameras.filter { $0.sample == nil }, fields: {
                HomeKitDevices.fields(Self.link($0))
            }) else { return nil }
            matches[id] = match.id
            LocalAppleHome.setPreference(matches, key: Self.matchesKey)
            return match
        }
        let wanted = Self.query(link)
        let candidates = [wanted.name, label].compactMap(\.self)
        for name in candidates {
            let named = cameras.filter { $0.sample == nil && $0.name.localizedCaseInsensitiveCompare(name) == .orderedSame }
            let placed = named.filter { wanted.room == nil || $0.room == wanted.room }
            let homed = placed.filter { wanted.home == nil || $0.home == wanted.home }
            guard let match = [homed, placed, named].first(where: { $0.count == 1 })?.first else { continue }
            matches[id] = match.id
            LocalAppleHome.setPreference(matches, key: Self.matchesKey)
            return match
        }
        return nil
    }

    /// Why a tile's Apple Home camera isn't showing on this device.
    var missing: Missing {
        if !enabled { return .off }
        switch access {
        case .off, .asking: return .asking
        case .denied: return .denied
        case .restricted: return .restricted
        case .allowed: return loaded ? .unmatched : .looking
        }
    }

    enum Missing: Equatable {
        case off, asking, denied, restricted, looking, unmatched
    }

    static func id(_ link: String?) -> String? {
        guard let link, link.hasPrefix(linkPrefix) else { return nil }
        return String(link.dropFirst(linkPrefix.count).prefix { $0 != "?" })
    }

    /// The name a link was made with, for a tile whose camera this device can't match.
    static func name(_ link: String?) -> String? { id(link) == nil ? nil : query(link).name }

    /// A link to `camera` that other devices in the same home can match: its identifier here, then its name, room and home.
    static func link(_ camera: HomeKitCamera) -> String {
        let fields = [("name", camera.name), ("room", camera.room), ("home", camera.home)].compactMap { key, value in value.map { URLQueryItem(name: key, value: $0) } }
        var components = URLComponents()
        components.queryItems = fields
        return linkPrefix + camera.id + (components.string ?? "")
    }

    private static func query(_ link: String?) -> (name: String?, room: String?, home: String?) {
        guard let link, let start = link.firstIndex(of: "?"), let items = URLComponents(string: String(link[start...]))?.queryItems else { return (nil, nil, nil) }
        let value = { (key: String) in items.first { $0.name == key }?.value.flatMap { $0.isEmpty ? nil : $0 } }
        return (value("name"), value("room"), value("home"))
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
        found = []
        loaded = false
        access = .off
    }

    private func updateAccess(_ status: HMHomeManagerAuthorizationStatus) {
        access = status.contains(.authorized) ? .allowed : status.contains(.restricted) ? .restricted : status.contains(.determined) ? .denied : .asking
    }

    private func reload() {
        guard let manager else { return }
        let existing = Dictionary(found.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var cameras: [HomeKitCamera] = []
        for home in manager.homes {
            for accessory in home.accessories {
                accessory.delegate = self
                for profile in accessory.cameraProfiles ?? [] {
                    let id = accessory.uniqueIdentifier.uuidString
                    guard !cameras.contains(where: { $0.id == id }) else { continue }
                    let camera = existing[id] ?? HomeKitCamera(profile: profile, home: home)
                    camera.update(home: home)
                    cameras.append(camera)
                }
                if accessory.cameraProfiles?.isEmpty == false { listenForRings(accessory) }
            }
        }
        found = cameras.sorted { ($0.home ?? "", $0.room ?? "", $0.name) < ($1.home ?? "", $1.room ?? "", $1.name) }
        loaded = true
    }

    private func listenForRings(_ accessory: HMAccessory) {
        for service in accessory.services where service.serviceType == HMServiceTypeDoorbell {
            for characteristic in service.characteristics where characteristic.characteristicType == HMCharacteristicTypeInputEvent && !characteristic.isNotificationEnabled {
                characteristic.enableNotification(true) { _ in }
            }
        }
    }

    private func rang(_ accessory: HMAccessory) {
        if let camera = camera(accessory.uniqueIdentifier.uuidString) { ring?(camera) }
    }
}

extension HomeKitCameras: HMHomeManagerDelegate, HMHomeDelegate, HMAccessoryDelegate {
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
            manager.homes.forEach { $0.delegate = self }
            reload()
        }
    }

    nonisolated func homeManager(_ manager: HMHomeManager, didAdd home: HMHome) { Task { @MainActor in home.delegate = self; reload() } }
    nonisolated func homeManager(_ manager: HMHomeManager, didRemove home: HMHome) { Task { @MainActor in reload() } }
    nonisolated func home(_ home: HMHome, didAdd accessory: HMAccessory) { Task { @MainActor in reload() } }
    nonisolated func home(_ home: HMHome, didRemove accessory: HMAccessory) { Task { @MainActor in reload() } }
    nonisolated func home(_ home: HMHome, didUpdate room: HMRoom, for accessory: HMAccessory) { Task { @MainActor in reload() } }
    nonisolated func home(_ home: HMHome, didUpdateNameFor room: HMRoom) { Task { @MainActor in reload() } }
    nonisolated func homeDidUpdateName(_ home: HMHome) { Task { @MainActor in reload() } }
    nonisolated func accessoryDidUpdateName(_ accessory: HMAccessory) { Task { @MainActor in reload() } }
    nonisolated func accessoryDidUpdateReachability(_ accessory: HMAccessory) { Task { @MainActor in reload() } }
    nonisolated func accessoryDidUpdateServices(_ accessory: HMAccessory) { Task { @MainActor in reload() } }

    nonisolated func accessory(_ accessory: HMAccessory, service: HMService, didUpdateValueFor characteristic: HMCharacteristic) {
        guard service.serviceType == HMServiceTypeDoorbell, characteristic.characteristicType == HMCharacteristicTypeInputEvent else { return }
        Task { @MainActor in rang(accessory) }
    }
}
