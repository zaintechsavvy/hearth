import SwiftUI

/// Settings, Cameras, Apple Home: whether this device shows the cameras and devices in its Apple Account's homes, and what it found.
struct HomeKitSettings: View {
    private var cameras: HomeKitCameras { .shared }
    private var devices: HomeKitDevices { .shared }
    @Environment(\.openURL) private var openURL

    var body: some View {
        @Bindable var cameras = cameras
        @Bindable var devices = devices
        Section {
            Toggle("Show Apple Home cameras on this device", isOn: $cameras.enabled.animation(.smooth))
                .accessibilityIdentifier("homeKitToggle")
            Toggle("Apple Home devices", isOn: $devices.enabled.animation(.smooth))
                .accessibilityIdentifier("homeKitDevicesToggle")
            found
            status
            ForEach(cameras.cameras) { camera in
                Label { TwoLine(title: camera.name, detail: detail(camera)) } icon: { Image(systemName: "video") }
            }
        } header: {
            GlassHeader("Apple Home")
        } footer: {
            GlassFooter("Cameras from the Home app, streamed by your home hub straight to this device, and its lights, plugs, locks and sensors, controlled from here through Apple Home. Activity, automations and the web don't see them. Each iPhone or iPad sees the homes of its own Apple Account.")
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
        case .allowed where !cameras.enabled:
            EmptyView()
        case .allowed where !cameras.loaded:
            Waiting(title: "Looking for cameras")
        case .allowed where cameras.cameras.isEmpty:
            TwoLine(title: "No Apple Home cameras", detail: "Cameras you add in the Home app show up here, ready to put on a page.")
        case .allowed:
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
