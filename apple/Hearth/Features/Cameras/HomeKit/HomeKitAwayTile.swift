import SwiftUI

/// A tile linked to an Apple Home camera this device isn't showing: the layout is shared with the web and other devices,
/// while HomeKit belongs to each device's Apple Account. It says what is missing, and a tap fixes it: Home access opens
/// iOS Settings, anything else opens the tile's panel, where the camera can be chosen.
struct HomeKitAwayTile: View {
    let tile: Tile
    @Environment(\.openTile) private var open
    @Environment(\.openURL) private var openURL
    private var cameras: HomeKitCameras { .shared }

    var body: some View {
        let missing = cameras.missing
        HomeKitTileFallback(wait: .camera(missing)) {
            away(missing)
        }.id(tile.link)
    }

    private func away(_ missing: HomeKitCameras.Missing) -> some View {
        let name = tile.label ?? HomeKitCameras.name(tile.link) ?? "Apple Home camera"
        return VStack(spacing: 6) {
            Image(systemName: "homekit").font(.system(size: tile.size.rows > 1 && tile.size.columns > 1 ? 30 : 22)).foregroundStyle(.secondary)
            Text(name).font(.system(size: 13, weight: .medium)).wordLines(name, 2).multilineTextAlignment(.center)
            if tile.size.columns > 1 {
                Text(missing.message).font(.caption2).foregroundStyle(.secondary).multilineTextAlignment(.center)
            }
        }
        .padding(10)
        .tileSurface(.rest)
        .opacity(0.8)
        .tileGesture(onTap: { fix(missing) }, onHold: { open(tile.id) })
        .accessibilityElement(children: .combine)
        .accessibilityHint(missing.message)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("homeKitAway")
    }

    private func fix(_ missing: HomeKitCameras.Missing) {
        Haptics.tap()
        if missing == .denied, let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) } else { open(tile.id) }
    }
}

extension HomeKitCameras.Missing {
    var message: String {
        switch self {
        case .off: "Turn on Apple Home cameras in Hearth Settings → Cameras"
        case .asking: "Allow Home access when asked"
        case .denied: "Allow Hearth to use Apple Home"
        case .restricted: "Home access is restricted on this device"
        case .looking: "Looking for cameras"
        case .unmatched: "Choose a camera"
        }
    }
}
