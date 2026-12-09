import Foundation

/// A camera a tile links to: one Hearth relays from RTSP, linked as `camera:<id>`, an integration's camera device, or
/// a camera in this device's Apple Home, linked as `homekit:<accessory UUID>`.
struct CameraSource: Hashable, Sendable {
    enum Origin: Hashable, Sendable {
        case relay(String)
        case device(String)
        case homeKit(String)
    }

    var origin: Origin
    var name: String

    @MainActor init?(link: String?, in snapshot: HomeSnapshot) {
        guard let link else { return nil }
        if let id = HomeKitCameras.id(link) {
            guard let camera = HomeKitCameras.shared.camera(id) else { return nil }
            origin = .homeKit(id)
            name = camera.name
        } else if link.hasPrefix("camera:") {
            let id = String(link.dropFirst("camera:".count))
            guard let camera = snapshot.cameras.first(where: { $0.id == id }) else { return nil }
            origin = .relay(id)
            name = camera.name
        } else {
            guard let device = snapshot.device(link), device.kind == "camera" else { return nil }
            origin = .device(link)
            name = device.name
        }
    }

    /// The camera a notification is about: a camera Hearth relays, a camera device, or the camera a doorbell shows.
    @MainActor init?(notifying id: String, in snapshot: HomeSnapshot) {
        if snapshot.cameras.contains(where: { $0.id == id }) {
            self.init(link: "camera:\(id)", in: snapshot)
        } else if case .event(let bell)? = snapshot.device(id), let camera = bell.camera {
            self.init(link: camera, in: snapshot)
        } else {
            self.init(link: id, in: snapshot)
        }
    }

    /// Where Hearth serves its still; Apple Home cameras are reached through HomeKit instead.
    var snapshotPath: String? {
        switch origin {
        case .relay(let id): "/api/cameras/\(APIClient.escape(id))/snapshot"
        case .device(let id): "/api/devices/\(APIClient.escape(id))/camera?mode=snapshot"
        case .homeKit: nil
        }
    }

    /// The HLS playlist Hearth relays; an integration's camera has to be asked to start one first.
    func playlistPath(_ client: APIClient) async throws -> String {
        switch origin {
        case .relay(let id): "/api/v1/cameras/\(APIClient.escape(id))/hls/stream.m3u8"
        case .device(let id): try await client.cameraPlaylist(id)
        case .homeKit: throw URLError(.unsupportedURL)
        }
    }

    var demoSample: String? {
        if case .device(let id) = origin { DemoCameras.samples[id] } else { nil }
    }
}
