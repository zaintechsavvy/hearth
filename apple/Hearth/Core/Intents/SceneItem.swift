import AppIntents

/// A Hearth scene, or a scene, script or button from the home's integrations.
struct SceneItem: AppEntity, Hashable {
    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Scene", numericFormat: "\(placeholder: .int) scenes")
    static let defaultQuery = SceneQuery()

    let id: String
    let name: String
    let symbol: String

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)", image: .init(systemName: symbol))
    }

    static func all() async throws -> [SceneItem] { all(in: try await HomeService.snapshot(cached: true)) }

    static func all(in snapshot: HomeSnapshot) -> [SceneItem] {
        let own = snapshot.scenes.map { SceneItem(id: "scene:\($0.id)", name: $0.name, symbol: TileIcons.symbol($0.icon ?? "sparkles")) }
        let devices = snapshot.devices.filter { $0.kind == "scene" && $0.available }.map { SceneItem(id: $0.id, name: $0.name, symbol: TileIcons.symbol(TileIcons.defaultStyle($0).icon)) }
        return own + devices
    }

    /// Runs a Hearth scene through the server, or activates an integration's scene as a device.
    func run() async throws {
        if id.hasPrefix("scene:") {
            let sceneId = String(id.dropFirst(6))
            guard let scene = try await HomeService.snapshot(cached: true).scenes.first(where: { $0.id == sceneId }) else {
                throw APIError(status: 404, message: "\(name) is no longer one of your scenes.")
            }
            let result = try await HomeService.run(scene)
            if let failure = result.failed.first { throw APIError(status: 502, message: "\(failure.name): \(failure.error)") }
        } else {
            try await HomeService.send(id, .activate)
        }
    }
}

struct SceneQuery: EntityStringQuery {
    func entities(for identifiers: [String]) async throws -> [SceneItem] {
        try await SceneItem.all().filter { identifiers.contains($0.id) }
    }

    func entities(matching string: String) async throws -> [SceneItem] {
        try await SceneItem.all().filter { $0.name.localizedStandardContains(string) }
    }

    func suggestedEntities() async throws -> [SceneItem] { try await SceneItem.all() }
}
