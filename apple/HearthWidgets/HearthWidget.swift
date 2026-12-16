import AppIntents
import SwiftUI
import WidgetKit

/// A device or scene the Hearth widget can show, so one list keeps both in the order they were picked.
struct AccessoryItem: AppEntity, Hashable {
    /// The Favourites widget's name for it, which placed widgets saved their picks under.
    static let persistentIdentifier = "FavouriteItem"
    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Accessory", numericFormat: "\(placeholder: .int) accessories")
    static let defaultQuery = AccessoryQuery()

    let id: String
    let name: String
    let detail: String?
    let symbol: String

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)", subtitle: detail.map { "\($0)" }, image: .init(systemName: symbol))
    }

    static func all() async throws -> [AccessoryItem] {
        let snapshot = try await HomeService.snapshot(cached: true)
        let devices = snapshot.devices.filter { $0.available && $0.kind != "scene" && WidgetTile($0) != nil }
            .map { AccessoryItem(id: $0.id, name: $0.name, detail: $0.room, symbol: DeviceItem($0).symbol) }
        return devices + SceneItem.all(in: snapshot).map { AccessoryItem(id: $0.id, name: $0.name, detail: "Scene", symbol: $0.symbol) }
    }
}

struct AccessoryQuery: EntityStringQuery {
    func entities(for identifiers: [String]) async throws -> [AccessoryItem] {
        let all = try await AccessoryItem.all()
        return identifiers.compactMap { id in all.first { $0.id == id } }
    }

    func entities(matching string: String) async throws -> [AccessoryItem] {
        try await AccessoryItem.all().filter { $0.name.localizedStandardContains(string) || ($0.detail?.localizedStandardContains(string) ?? false) }
    }

    func suggestedEntities() async throws -> [AccessoryItem] { try await AccessoryItem.all() }
}

struct HearthConfiguration: WidgetConfigurationIntent {
    /// The Favourites widget's name for it, so placed widgets keep their configuration.
    static let persistentIdentifier = "FavouritesConfiguration"
    static let title: LocalizedStringResource = "Hearth"
    static let description = IntentDescription("Pick what to control, in order, or leave it empty for the top of your dashboard.")

    @Parameter(title: "Accessories", size: [.systemSmall: 4, .systemMedium: 6, .systemLarge: 8, .accessoryCircular: 1, .accessoryRectangular: 2, .accessoryInline: 1])
    var items: [AccessoryItem]?
}

struct HearthWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "com.zaintechsavvy.hearth.favourites", intent: HearthConfiguration.self, provider: HearthProvider()) { entry in
            FamilyView { HearthWidgetView(entry: entry, family: $0) }
        }
        .configurationDisplayName("Hearth")
        .description("Control the lights, locks, garage, thermostat and scenes you pick.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryCircular, .accessoryRectangular, .accessoryInline])
        .contentMarginsDisabled()
    }
}

/// Hands a widget view its family, which only the environment knows.
struct FamilyView<Content: View>: View {
    @ViewBuilder let content: (WidgetFamily) -> Content
    @Environment(\.widgetFamily) private var family

    var body: some View { content(family) }
}
