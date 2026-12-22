import Foundation

/// The demo home's cameras, each showing a bundled still, its doorbell, which rings from Settings, and a tile for the
/// sample Apple Home camera.
enum DemoCameras {
    static let doorbell = "demo:doorbell"
    static let samples = ["demo:front-camera": "demo-camera-front-door", "demo:driveway-camera": "demo-camera-driveway", "demo:backyard-camera": "demo-camera-backyard"]

    static let devices: [Device] = [
        .other(kind: "camera", DeviceBase(id: "demo:driveway-camera", integrationId: "demo", name: "Driveway", room: "Outside", available: true)),
        .other(kind: "camera", DeviceBase(id: "demo:backyard-camera", integrationId: "demo", name: "Backyard", room: "Outside", available: true)),
        .other(kind: "camera", DeviceBase(id: "demo:side-gate-camera", integrationId: "demo", name: "Side gate", room: "Outside", available: false)),
        .other(kind: "camera", DeviceBase(id: "demo:front-camera", integrationId: "demo", name: "Front door", room: "Outside", available: true)),
        .event(Entity(base: DeviceBase(id: doorbell, integrationId: "demo", name: "Doorbell", room: "Outside", available: true),
                      state: Event(eventClass: "doorbell", last: ISO8601.string(Date().addingTimeInterval(-47 * 60)), camera: "demo:front-camera"))),
    ]

    /// The sample Apple Home camera first and the front door last, then the ways in they watch.
    static let page = DashboardPage(id: "cameras", name: "Cameras", layout: [
        SavedTile(id: "cameras-garden", kind: "camera", link: "homekit:sample-garden", size: TileSize(4, 4)),
        SavedTile(id: "cameras-driveway", kind: "camera", link: "demo:driveway-camera", size: TileSize(4, 4)),
        SavedTile(id: "cameras-backyard", kind: "camera", link: "demo:backyard-camera", size: TileSize(4, 4)),
        SavedTile(id: "cameras-front", kind: "camera", link: "demo:front-camera", size: TileSize(4, 4)),
        SavedTile(id: "cameras-doorbell", kind: "event", link: doorbell, size: TileSize(2, 1)),
        SavedTile(id: "cameras-front-lock", kind: "lock", link: "demo:front-lock", size: TileSize(2, 1)),
        SavedTile(id: "cameras-garage", kind: "cover", link: "demo:garage", size: TileSize(2, 1)),
        SavedTile(id: "cameras-porch", kind: "light", link: "demo:porch", size: TileSize(2, 1)),
    ])

    @MainActor static func ring(_ store: HomeStore) async {
        guard case .demo(let demo) = store.backend else { return }
        demo.ring(doorbell)
        await store.refresh()
    }
}
