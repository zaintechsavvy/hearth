import Foundation

/// Devices this iPhone reaches through Apple Home rather than the server, merged into `HomeStore`'s snapshot.
@MainActor
protocol HomeKitDeviceSource: AnyObject {
    var devices: [Device] { get }
    func send(_ device: Device, _ command: DeviceCommand) async throws
    func localized(_ snapshot: HomeSnapshot) -> HomeSnapshot
    func portable(_ layout: [SavedTile], stored: [SavedTile]) -> [SavedTile]
    func migrate(_ reported: HomeSnapshot)
}

extension Device {
    static let homeKitIntegration = "homekit"

    var isHomeKit: Bool { base.integrationId == Self.homeKitIntegration }
}

extension HomeSnapshot {
    /// The home without its Apple Home devices, for the extensions, which reach the home only through the server.
    var withoutHomeKit: HomeSnapshot {
        var home = self
        home.devices.removeAll(where: \.isHomeKit)
        return home
    }
}
