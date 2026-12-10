import Foundation

extension CameraSource {
    /// What a tile's link shows on this device: a camera Hearth knows about, or one in this device's Apple Home.
    @MainActor init?(tile link: String?, in snapshot: HomeSnapshot) {
        if let id = HomeKitCameras.id(link) {
            guard let camera = HomeKitCameras.shared.camera(id) else { return nil }
            self.init(origin: .homeKit(id), name: camera.name)
        } else {
            self.init(link: link, in: snapshot)
        }
    }
}
