import SwiftUI

/// Settings, Cameras, Apple Home: whether this device shows the cameras in its Apple Account's homes, and which it found.
struct HomeKitSettings: View {
    private var cameras: HomeKitCameras { .shared }

    var body: some View {
        @Bindable var cameras = cameras
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Apple Home").font(.headline).accessibilityAddTraits(.isHeader)
                Text("Cameras from the Home app, streamed by your home hub straight to this device.").font(.subheadline).foregroundStyle(.secondary)
            }
            .padding(.top, 12)
            SettingsPanel {
                PanelRow(icon: "homekit", title: "Show Apple Home cameras on this device",
                         meta: "Only this device. Each iPhone or iPad sees the homes of its own Apple Account.") {
                    Toggle(isOn: $cameras.enabled.animation(.smooth)) { EmptyView() }
                        .accessibilityLabel("Show Apple Home cameras on this device")
                        .accessibilityIdentifier("homeKitToggle")
                }
                status
                ForEach(cameras.cameras) { camera in
                    PanelRow(icon: "video", title: camera.name, meta: meta(camera), metaColor: camera.reachable ? nil : .orange) { EmptyView() }
                }
            }
        }
        .animation(.smooth, value: cameras.access)
        .animation(.smooth, value: cameras.cameras.map(\.id))
    }

    @ViewBuilder private var status: some View {
        switch cameras.access {
        case .off:
            EmptyView()
        case .asking:
            HStack(spacing: 12) {
                ProgressView()
                RowText(title: "Waiting for your answer", meta: "Choose Allow so Hearth can see the cameras in your homes.")
            }
            .rowInsets()
        case .denied:
            HomeKitAccessNote(icon: "lock", title: "Hearth can't see your homes", description: "Allow Home access for Hearth in Settings, then come back here.", settings: true)
        case .restricted:
            HomeKitAccessNote(icon: "lock", title: "Home access is restricted", description: "Screen Time or a profile on this device keeps apps out of Home data.", settings: false)
        case .allowed where !cameras.loaded:
            HStack(spacing: 12) {
                ProgressView()
                RowText(title: "Looking for cameras")
            }
            .rowInsets()
        case .allowed where cameras.cameras.isEmpty:
            SettingsEmpty(icon: "video", title: "No Apple Home cameras", description: "Cameras you add in the Home app show up here, ready to put on a page.")
        case .allowed:
            EmptyView()
        }
    }

    private func meta(_ camera: HomeKitCamera) -> String {
        let place = [camera.room, camera.home].compactMap(\.self).joined(separator: " · ")
        if camera.sample != nil { return "\(place) · Sample" }
        return camera.reachable ? place : "\(place) · Not responding"
    }
}

private struct HomeKitAccessNote: View {
    let icon: String
    let title: String
    let description: String
    let settings: Bool
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(spacing: 0) {
            SettingsEmpty(icon: icon, title: title, description: description)
            if settings, let url = URL(string: UIApplication.openSettingsURLString) {
                Button("Open Settings") { openURL(url) }
                    .buttonStyle(.settings())
                    .padding(.bottom, 28)
                    .padding(.top, -20)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("homeKitAccess")
    }
}
