import AppIntents
import SwiftUI
import WidgetKit

/// A device or scene the Favourites widget can show, so one list keeps both in the order they were picked.
struct FavouriteItem: AppEntity, Hashable {
    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Favourite", numericFormat: "\(placeholder: .int) favourites")
    static let defaultQuery = FavouriteQuery()

    let id: String
    let name: String
    let detail: String?
    let symbol: String

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)", subtitle: detail.map { "\($0)" }, image: .init(systemName: symbol))
    }

    static func all() async throws -> [FavouriteItem] {
        let snapshot = try await HomeService.snapshot(cached: true)
        let devices = snapshot.devices.filter { $0.available && $0.tapCommand != nil && $0.kind != "scene" }
            .map { FavouriteItem(id: $0.id, name: $0.name, detail: $0.room, symbol: DeviceItem($0).symbol) }
        return devices + SceneItem.all(in: snapshot).map { FavouriteItem(id: $0.id, name: $0.name, detail: "Scene", symbol: $0.symbol) }
    }
}

struct FavouriteQuery: EntityStringQuery {
    func entities(for identifiers: [String]) async throws -> [FavouriteItem] {
        let all = try await FavouriteItem.all()
        return identifiers.compactMap { id in all.first { $0.id == id } }
    }

    func entities(matching string: String) async throws -> [FavouriteItem] {
        try await FavouriteItem.all().filter { $0.name.localizedStandardContains(string) || ($0.detail?.localizedStandardContains(string) ?? false) }
    }

    func suggestedEntities() async throws -> [FavouriteItem] { try await FavouriteItem.all() }
}

struct FavouritesConfiguration: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Favourites"
    static let description = IntentDescription("Pick devices and scenes in the order to show them, or leave it empty for the top of your dashboard.")

    @Parameter(title: "Favourites", size: [.systemSmall: 2, .systemMedium: 4, .systemLarge: 8]) var items: [FavouriteItem]?
}

struct HomeWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "com.zaintechsavvy.hearth.favourites", intent: FavouritesConfiguration.self, provider: HomeProvider<FavouritesConfiguration, [WidgetTile]>(
            make: { configuration, snapshot in WidgetTile.favourites(snapshot, chosen: (configuration.items ?? []).map(\.id)) },
            refresh: { tiles in tiles.contains { $0.state == "Opening" || $0.state == "Closing" } ? 20 : 15 * 60 },
            armed: { tiles in tiles.compactMap(\.armedUntil) },
            lapse: { tiles, date in tiles.map { tile in var tile = tile; if let until = tile.armedUntil, until <= date { tile.armedUntil = nil }; return tile } }
        )) { entry in
            FamilyView { HomeWidgetView(entry: entry, family: $0) }
        }
        .configurationDisplayName("Favourites")
        .description("Control the lights, locks, garage and scenes you pick, a tap each.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

/// Hands a widget view its family, which only the environment knows.
struct FamilyView<Content: View>: View {
    @ViewBuilder let content: (WidgetFamily) -> Content
    @Environment(\.widgetFamily) private var family

    var body: some View { content(family) }
}
