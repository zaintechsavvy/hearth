import SwiftUI

/// Settings, Cameras, Apple Home: whether this device shows the cameras in its Apple Account's homes, and which it found.
struct HomeKitSettings: View {
    private var cameras: HomeKitCameras { .shared }
    @Environment(\.openURL) private var openURL

    var body: some View {
        @Bindable var cameras = cameras
        Section {
            Toggle("Show Apple Home cameras on this device", isOn: $cameras.enabled.animation(.smooth))
                .accessibilityIdentifier("homeKitToggle")
            status
            ForEach(cameras.cameras) { camera in
                Label { TwoLine(title: camera.name, detail: detail(camera)) } icon: { Image(systemName: "video") }
            }
        } header: {
            GlassHeader("Apple Home")
        } footer: {
            GlassFooter("Cameras from the Home app, streamed by your home hub straight to this device. Each iPhone or iPad sees the homes of its own Apple Account.")
        }
        .animation(.smooth, value: cameras.access)
        .animation(.smooth, value: cameras.cameras.map(\.id))
    }

    @ViewBuilder private var status: some View {
        switch cameras.access {
        case .off:
            EmptyView()
        case .asking:
            Waiting(title: "Waiting for your answer")
        case .denied:
            TwoLine(title: "Hearth can't see your homes", detail: "Allow Home access for Hearth in Settings, then come back here.")
            if let url = URL(string: UIApplication.openSettingsURLString) {
                Button("Open Settings") { openURL(url) }
            }
        case .restricted:
            TwoLine(title: "Home access is restricted", detail: "Screen Time or a profile on this device keeps apps out of Home data.")
        case .allowed where !cameras.loaded:
            Waiting(title: "Looking for cameras")
        case .allowed where cameras.cameras.isEmpty:
            TwoLine(title: "No Apple Home cameras", detail: "Cameras you add in the Home app show up here, ready to put on a page.")
        case .allowed:
            EmptyView()
        }
    }

    private func detail(_ camera: HomeKitCamera) -> String {
        let place = [camera.room, camera.home].compactMap(\.self).joined(separator: " · ")
        if camera.sample != nil { return "\(place) · Sample" }
        return camera.reachable ? place : "\(place) · Not responding"
    }
}

private struct Waiting: View {
    let title: String

    var body: some View {
        HStack(spacing: 12) {
            ProgressView()
            Text(title).foregroundStyle(.secondary)
        }
    }
}
