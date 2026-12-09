import Foundation

/// The demo home's cameras, showing the sample stills the web demo uses, its doorbell, which rings from Settings, and a
/// tile for the sample Apple Home camera, which shows once Apple Home is on in Settings, Cameras.
enum DemoCameras {
    static let doorbell = "demo:doorbell"
    static let samples = ["demo:front-camera": "front-door-doorbell", "demo:backyard-camera": "backyard-wyze"]

    static let devices: [Device] = [
        .other(kind: "camera", DeviceBase(id: "demo:front-camera", integrationId: "demo", name: "Front door", room: "Entry", available: true)),
        .other(kind: "camera", DeviceBase(id: "demo:backyard-camera", integrationId: "demo", name: "Backyard", room: "Outside", available: true)),
        .event(Entity(base: DeviceBase(id: doorbell, integrationId: "demo", name: "Doorbell", room: "Entry", available: true),
                      state: Event(eventClass: "doorbell", last: ISO8601.string(Date().addingTimeInterval(-47 * 60)), camera: "demo:front-camera"))),
    ]

    static let tiles: [SavedTile] = [
        SavedTile(id: "tile-front-camera", kind: "camera", link: "demo:front-camera", size: TileSize(4, 3), at: ["8": Cell(column: 0, row: 5)]),
        SavedTile(id: "tile-backyard-camera", kind: "camera", link: "demo:backyard-camera", size: TileSize(4, 2), at: ["8": Cell(column: 4, row: 5)]),
        SavedTile(id: "tile-doorbell", kind: "event", link: doorbell, size: TileSize(2, 1), at: ["8": Cell(column: 4, row: 7)]),
    ]

    static let page = DashboardPage(id: "cameras", name: "Cameras", layout: [
        SavedTile(id: "cameras-front", kind: "camera", link: "demo:front-camera", size: TileSize(4, 3), at: ["8": Cell(column: 0, row: 0)]),
        SavedTile(id: "cameras-backyard", kind: "camera", link: "demo:backyard-camera", size: TileSize(4, 3), at: ["8": Cell(column: 4, row: 0)]),
        SavedTile(id: "cameras-doorbell", kind: "event", link: doorbell, size: TileSize(2, 1), at: ["8": Cell(column: 0, row: 3)]),
        SavedTile(id: "cameras-garden", kind: "camera", link: "homekit:sample-garden", size: TileSize(4, 3), at: ["8": Cell(column: 4, row: 3)]),
    ])

    @MainActor static func ring(_ store: HomeStore) async {
        guard case .demo(let demo) = store.backend else { return }
        demo.ring(doorbell)
        await store.refresh()
    }
}
