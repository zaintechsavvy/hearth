import AppIntents

struct RoomItem: AppEntity {
    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Room", numericFormat: "\(placeholder: .int) rooms")
    static let defaultQuery = RoomQuery()

    let id: String
    var name: String { id }

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(id)", image: .init(systemName: "square.split.bottomrightquarter"))
    }

    static func all() async throws -> [RoomItem] {
        try await HomeService.snapshot(cached: true).rooms.map(RoomItem.init)
    }
}

struct RoomQuery: EntityStringQuery {
    func entities(for identifiers: [String]) async throws -> [RoomItem] {
        try await RoomItem.all().filter { identifiers.contains($0.id) }
    }

    func entities(matching string: String) async throws -> [RoomItem] {
        try await RoomItem.all().filter { $0.id.localizedStandardContains(string) }
    }

    func suggestedEntities() async throws -> [RoomItem] { try await RoomItem.all() }
}
