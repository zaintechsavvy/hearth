import Foundation

/// Devices this iPhone reaches through Apple Home rather than the server, merged into `HomeStore`'s snapshot.
@MainActor
protocol HomeKitDeviceSource: AnyObject {
    var devices: [Device] { get }
    /// Still finding Apple Home's devices after launch.
    var settling: Bool { get }
    func send(_ device: Device, _ command: DeviceCommand) async throws
    func localized(_ snapshot: HomeSnapshot) -> HomeSnapshot
    func portable(_ layout: [SavedTile], stored: [SavedTile]) -> [SavedTile]
    func migrate(_ reported: HomeSnapshot)
    /// This device's id for the Apple Home device a link made here or on another device stands for.
    func resolve(_ link: String?, label: String?) -> String?
    /// The link a scene keeps for one of this device's Apple Home devices, which other devices can match.
    func link(_ id: String) -> String
    /// The key the server writes this device's Activity under.
    func activityKey(_ id: String) -> String?
}

/// A change this device saw on an Apple Home device, for the server's Activity, which cannot see Apple Home.
struct AppleHomeChange: Encodable, Sendable {
    var link: String
    var name: String
    var room: String?
    /// light, switch, fan, lock, garage, blind or door.
    var kind: String
    /// on, off, locked, unlocked, jammed, open or closed.
    var state: String
    /// The person signed in here made it, from this app.
    var mine: Bool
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
        return home
    }
}
