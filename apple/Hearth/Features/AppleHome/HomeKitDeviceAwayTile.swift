import SwiftUI

/// A tile linked to an Apple Home device this device can't match: the layout is shared with the web and other devices,
/// while HomeKit belongs to each device's Apple Account. It says what is missing, and a tap opens the device picker, with
/// Start Identifying, to link the tile to one of this device's devices.
struct HomeKitDeviceAwayTile: View {
    let tile: Tile
    @Environment(HomeStore.self) private var store
    @Environment(\.openTile) private var open
    @Environment(\.openURL) private var openURL
    @State private var editor: DashboardEditor?
    private var devices: HomeKitDevices { .shared }

    var body: some View {
        HomeKitTileFallback(wait: .device(enabled: devices.enabled, access: devices.access, loaded: devices.loaded)) {
            away
        }.id(tile.link)
    }

    @ViewBuilder private var away: some View {
        let name = tile.label ?? HomeKitDevices.name(tile.link) ?? "Apple Home device"
        let message = message
        VStack(spacing: 6) {
            Image(systemName: "homekit").font(.system(size: tile.size.rows > 1 && tile.size.columns > 1 ? 30 : 22)).foregroundStyle(.secondary).accessibilityHidden(true)
            Text(name).font(.system(size: 13, weight: .medium)).wordLines(name, 2).multilineTextAlignment(.center)
            if tile.size.columns > 1 {
                Text(message).font(.caption2).foregroundStyle(.secondary).multilineTextAlignment(.center)
            }
        }
        .padding(10)
        .tileSurface(.rest)
        .opacity(0.8)
        .tileGesture(onTap: choose, onHold: { open(tile.id) })
        .accessibilityElement(children: .combine)
        .accessibilityHint(message)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("homeKitDeviceAway")
        .sheet(isPresented: Binding(get: { editor != nil }, set: { if !$0 { editor = nil } })) {
            if let editor { chooser(editor) }
        }
    }

    private var message: String {
        if !devices.enabled { return "Turn on Apple Home devices in Hearth Settings → Cameras" }
        switch devices.access {
        case .off, .asking: return "Allow Home access when asked"
        case .denied: return "Allow Hearth to use Apple Home"
        case .restricted: return "Home access is restricted on this device"
        case .allowed: return devices.loaded ? "Choose a device" : "Looking for devices"
        }
    }

    private func choose() {
        Haptics.tap()
        if devices.enabled, devices.access == .denied, let url = URL(string: UIApplication.openSettingsURLString) { return openURL(url) }
        guard let snapshot = store.snapshot, let page = snapshot.pages.first(where: { $0.layout.contains { $0.id == tile.id } }) else { return }
        editor = DashboardEditor(store: store, pageId: page.id, tiles: DashboardLayout.resolve(page.layout, devices: snapshot.devices))
    }

    private func chooser(_ editor: DashboardEditor) -> some View {
        NavigationStack {
            Group {
                if let snapshot = store.snapshot, devices.enabled, devices.access == .allowed, devices.loaded {
                    DeviceChooser(kind: tile.kind, editor: editor, snapshot: snapshot, adding: false) { link in
                        guard let link else { return }
                        Haptics.tick()
                        editor.relink(tile.id, to: link)
                        self.editor = nil
                    }
                } else {
                    ContentUnavailableView {
                        Label("Apple Home devices aren't showing", systemImage: "homekit")
                    } description: {
                        Text(message)
                    } actions: {
                        if !devices.enabled {
                            Button("Turn on Apple Home devices") { devices.enabled = true }.buttonStyle(.glassProminent)
                        } else if devices.access == .allowed {
                            ProgressView()
                        }
                    }
                }
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button(role: .close) { self.editor = nil } }
            }
        }
        .presentationBackground(.thickMaterial)
    }
}
