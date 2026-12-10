import SwiftUI

/// A tile linked to an Apple Home camera this device cannot see: the layout is shared with the web and other devices,
/// while HomeKit belongs to each device's Apple Account.
struct HomeKitAwayTile: View {
    static let hint = "Open Hearth on a device in that home to see it."

    let tile: Tile
    private var cameras: HomeKitCameras { .shared }

    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: "homekit").font(.system(size: tile.size.rows > 1 && tile.size.columns > 1 ? 30 : 22)).foregroundStyle(.secondary)
            Text(tile.label ?? "Apple Home camera").font(.system(size: 13, weight: .medium)).wordLines(tile.label ?? "Apple Home camera", 2).multilineTextAlignment(.center)
            if tile.size.columns > 1 {
                Text(cameras.enabled ? Self.hint : "Turn on Apple Home in Settings, Cameras, or open Hearth on a device in that home.")
                    .font(.caption2).foregroundStyle(.secondary).multilineTextAlignment(.center)
            }
        }
        .padding(10)
        .tileSurface(.rest)
        .opacity(0.8)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("homeKitAway")
    }
}
