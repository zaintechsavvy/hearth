import SwiftUI

/// The panel of a tile whose Apple Home camera this device isn't showing: what to do about it, or, once Home access is
/// on, this device's cameras to link the tile to.
struct HomeKitCameraChooser: View {
    let tile: Tile
    @Environment(HomeStore.self) private var store
    @Environment(\.openURL) private var openURL
    @State private var error: String?
    private var cameras: HomeKitCameras { .shared }

    var body: some View {
        let missing = cameras.missing
        if missing == .unmatched, !cameras.cameras.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text("Choose a camera").font(.footnote.weight(.medium)).foregroundStyle(.secondary).padding(.leading, 4)
                ForEach(cameras.cameras) { camera in
                    Button { choose(camera) } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "video").foregroundStyle(.secondary)
                            TwoLine(title: camera.name, detail: [camera.room, camera.home].compactMap(\.self).joined(separator: " · "))
                            Spacer()
                        }
                        .padding(.horizontal, 16)
                        .frame(minHeight: 50)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 18))
                }
                if let error { Text(error).font(.footnote).foregroundStyle(.red).padding(.leading, 4) }
            }
            .padding(.top, 8)
        } else {
            ContentUnavailableView {
                Label(title(missing), systemImage: "homekit")
            } description: {
                Text(detail(missing))
            } actions: {
                switch missing {
                case .off: Button("Turn on Apple Home cameras") { cameras.enabled = true }.buttonStyle(.glassProminent)
                case .denied: Button("Open Settings") { if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) } }.buttonStyle(.glassProminent)
                case .looking: ProgressView()
                case .asking, .restricted, .unmatched: EmptyView()
                }
            }
        }
    }

    private func title(_ missing: HomeKitCameras.Missing) -> String {
        switch missing {
        case .off: "Apple Home cameras are off on this device"
        case .asking: "Waiting for Home access"
        case .denied: "Allow Hearth to use Apple Home"
        case .restricted: "Home access is restricted"
        case .looking: "Looking for cameras"
        case .unmatched: "No Apple Home cameras"
        }
    }

    private func detail(_ missing: HomeKitCameras.Missing) -> String {
        switch missing {
        case .off: "Turn them on here or in Hearth Settings → Cameras. iOS then asks to let Hearth use Apple Home."
        case .asking: "Allow Home access when iOS asks."
        case .denied: "Turn on Home for Hearth in iOS Settings, then come back."
        case .restricted: "Screen Time or a profile on this device keeps apps out of Home data."
        case .looking: "Reading the cameras in your Apple Home."
        case .unmatched: "This device's Apple Account sees no cameras. Open Hearth on a device in that home."
        }
    }

    private func choose(_ camera: HomeKitCamera) {
        guard let snapshot = store.snapshot, let page = snapshot.pages.first(where: { $0.layout.contains { $0.id == tile.id } }) else { return }
        var tiles = DashboardLayout.resolve(page.layout, devices: snapshot.devices)
        guard let index = tiles.firstIndex(where: { $0.id == tile.id }) else { return }
        Haptics.tick()
        tiles[index].link = HomeKitCameras.link(camera)
        Task {
            do {
                try await store.saveLayout(pageId: page.id, tiles: tiles)
            } catch {
                Haptics.error()
                self.error = error.localizedDescription
            }
        }
    }
}
