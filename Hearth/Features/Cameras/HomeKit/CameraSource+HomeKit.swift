import Foundation

extension CameraSource {
    /// What a tile's link shows on this device: a camera Hearth knows about, or one in this device's Apple Home.
    @MainActor init?(tile link: String?, label: String? = nil, in snapshot: HomeSnapshot) {
        if HomeKitCameras.id(link) != nil {
            guard let camera = HomeKitCameras.shared.camera(link: link, label: label) else { return nil }
            self.init(origin: .homeKit(camera.id), name: camera.name)
        } else {
            self.init(link: link, in: snapshot)
        }
    }
}
