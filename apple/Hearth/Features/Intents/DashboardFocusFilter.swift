import AppIntents

struct PageItem: AppEntity {
    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Dashboard page", numericFormat: "\(placeholder: .int) pages")
    static let defaultQuery = PageQuery()

    let id: String
    let name: String

    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)", image: .init(systemName: "rectangle.grid.2x2")) }
}

struct PageQuery: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [PageItem] {
        try await suggestedEntities().filter { identifiers.contains($0.id) }
    }

    func suggestedEntities() async throws -> [PageItem] {
        try await HomeService.snapshot(cached: true).pages.map { PageItem(id: $0.id, name: $0.name) }
    }
}

/// Shows a chosen dashboard page while a Focus is on, such as the Bedroom page in Sleep, and puts the usual one back after.
struct DashboardFocusFilter: SetFocusFilterIntent {
    static let title: LocalizedStringResource = "Show a Hearth page"
    static let description: IntentDescription? = IntentDescription("Opens Hearth on this dashboard page while the Focus is on.")

    @Parameter(title: "Page") var page: PageItem?

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(page?.name ?? "Usual page")")
    }

    func perform() async throws -> some IntentResult {
        let defaults = UserDefaults.standard
        let saved = "pageBeforeFocus"
        if let page {
            if defaults.string(forKey: saved) == nil { defaults.set(defaults.string(forKey: "page") ?? "home", forKey: saved) }
            defaults.set(page.id, forKey: "page")
        } else if let previous = defaults.string(forKey: saved) {
            defaults.set(previous, forKey: "page")
            defaults.removeObject(forKey: saved)
        }
        return .result()
    }
}
