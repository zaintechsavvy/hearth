import AppIntents

/// A camera a widget shows, named by its link: `camera:<id>` for one Hearth relays, otherwise the camera device's id.
struct CameraItem: AppEntity, Hashable {
    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Camera", numericFormat: "\(placeholder: .int) cameras")
    static let defaultQuery = CameraQuery()

    let id: String
    let name: String
    let room: String?

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)", subtitle: room.map { "\($0)" }, image: .init(systemName: "video"))
    }

    static func all() async throws -> [CameraItem] {
        let snapshot = try await HomeService.snapshot(cached: true)
        return snapshot.cameras.map { CameraItem(id: "camera:\($0.id)", name: $0.name, room: nil) }
            + snapshot.devices.filter { $0.kind == "camera" && $0.available }.map { CameraItem(id: $0.id, name: $0.name, room: $0.room) }
    }
}

struct CameraQuery: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [CameraItem] {
        try await CameraItem.all().filter { identifiers.contains($0.id) }
    }

    func suggestedEntities() async throws -> [CameraItem] { try await CameraItem.all() }
}
