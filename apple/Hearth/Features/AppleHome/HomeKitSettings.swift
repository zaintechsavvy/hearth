import SwiftUI

/// Settings, Apple Home: whether this device shows the cameras and devices in its Apple Account's homes, and what it found.
struct HomeKitSettings: View {
    private var cameras: HomeKitCameras { .shared }
    private var devices: HomeKitDevices { .shared }
    @Environment(\.openURL) private var openURL

    var body: some View {
        @Bindable var cameras = cameras
        @Bindable var devices = devices
        GlassForm {
            if access != .off, access != .allowed {
                Section { status }
            }
            Section {
                Toggle("Show Apple Home Devices", isOn: $devices.enabled.animation(.smooth))
                    .accessibilityIdentifier("homeKitDevicesToggle")
                found
            } header: {
                GlassHeader("Devices")
            } footer: {
                GlassFooter("Tiles and scenes sync through Hearth with matching codes. Each device needs Home access. Ask Hearth runs on device while Apple Home is enabled.")
            }
            Section {
                Toggle("Show Apple Home Cameras", isOn: $cameras.enabled.animation(.smooth))
                    .accessibilityIdentifier("homeKitToggle")
                cameraStatus
                ForEach(cameras.cameras) { camera in
                    Label { TwoLine(title: camera.name, detail: detail(camera)) } icon: { Image(systemName: "video") }
                }
            } header: {
                GlassHeader("Cameras")
            } footer: {
                GlassFooter("Camera tiles sync using matching codes. Apple Home video and snapshots stay on this device.")
            }
        }
        .animation(.smooth, value: access)
        .animation(.smooth, value: devices.choices.isEmpty)
        .animation(.smooth, value: cameras.cameras.map(\.id))
    }

    private var access: HomeKitCameras.Access { cameras.access == .off ? devices.access : cameras.access }

    @ViewBuilder private var status: some View {
        switch access {
        case .off:
            EmptyView()
        case .asking:
            Waiting(title: "Waiting for your answer")
        case .denied:
            TwoLine(title: "Allow Hearth to use Apple Home", detail: "Turn on Home for Hearth in iOS Settings, then come back here.")
            if let url = URL(string: UIApplication.openSettingsURLString) {
                Button("Open Settings") { openURL(url) }
            }
        case .restricted:
            TwoLine(title: "Home access is restricted", detail: "Screen Time or a profile on this device keeps apps out of Home data.")
        case .allowed:
            EmptyView()
        }
    }

    @ViewBuilder private var cameraStatus: some View {
        switch cameras.access {
        case .allowed where !cameras.enabled:
            EmptyView()
        case .allowed where !cameras.loaded:
            Waiting(title: "Looking for cameras")
        case .allowed where cameras.cameras.isEmpty:
            TwoLine(title: "No Apple Home cameras", detail: "Cameras you add in the Home app show up here, ready to put on a page.")
        case .off, .asking, .denied, .restricted, .allowed:
            EmptyView()
        }
    }

    @ViewBuilder private var found: some View {
        if devices.enabled, devices.access == .allowed {
            if !devices.loaded {
                Waiting(title: "Looking for devices")
            } else if devices.choices.isEmpty {
                TwoLine(title: "No Apple Home devices", detail: "Lights, plugs, locks and sensors you add in the Home app show up here.")
            } else {
                NavigationLink { HomeKitDeviceChooser() } label: {
                    LabeledContent("Choose Devices", value: "\(devices.devices.count) of \(devices.choices.count)")
                }
                .accessibilityIdentifier("homeKitChooseDevices")
            }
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
