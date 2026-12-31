import Foundation

/// Devices this iPhone reaches through Apple Home rather than the server, merged into `HomeStore`'s snapshot.
@MainActor
protocol HomeKitDeviceSource: AnyObject {
    var devices: [Device] { get }
    /// Still finding Apple Home's devices after launch.
    var settling: Bool { get }
    func send(_ device: Device, _ command: DeviceCommand) async throws
    func localized(_ snapshot: HomeSnapshot) -> HomeSnapshot
    /// This device's id for the Apple Home device a link made here or on another device stands for.
    func resolve(_ link: String?, label: String?) -> String?
    /// The local fields used to make a portable match code on save.
    func link(_ id: String) -> String
    /// The key the server writes this device's Activity under.
    func activityKey(_ id: String) -> String?
}

extension Device {
    static let homeKitIntegration = "homekit"

    var isHomeKit: Bool { base.integrationId == Self.homeKitIntegration }

    /// Whether a device id or link names an Apple Home device, which only this app can reach.
    static func isHomeKit(_ id: String) -> Bool { id.hasPrefix(homeKitIntegration + ":") }
}

extension HomeSnapshot {
    /// The home without its Apple Home devices, for the extensions, which reach the home only through the server.
    var withoutHomeKit: HomeSnapshot {
        var home = self
        home.devices.removeAll(where: \.isHomeKit)
        for index in home.pages.indices { home.pages[index].layout.removeAll(where: LocalAppleHome.isPrivate) }
        home.scenes.removeAll { Device.isHomeKit($0.id) || $0.actions.contains { Device.isHomeKit($0.deviceId) } }
        return home
    }
}
