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
    @ObservationIgnored private let sample = HomeKitCamera(sample: "side-gate-homekit", id: "sample-garden", name: "Garden", room: "Backyard")

    override private init() {
        enabled = UserDefaults.standard.bool(forKey: Self.enabledKey)
        super.init()
        if enabled { start() }
    }

    var cameras: [HomeKitCamera] { found + (demo && access == .allowed ? [sample] : []) }

    /// The demo's tile shows the sample before Apple Home is on, so it never stands as a dead tile.
    func camera(_ id: String) -> HomeKitCamera? { cameras.first { $0.id == id } ?? (demo && !enabled && id == sample.id ? sample : nil) }

    static func id(_ link: String?) -> String? {
        guard let link, link.hasPrefix(linkPrefix) else { return nil }
        return String(link.dropFirst(linkPrefix.count))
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
