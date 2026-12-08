import AppIntents
import SwiftUI
import WidgetKit

struct FavouritesConfiguration: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Favourites"
    static let description: IntentDescription? = IntentDescription("Pick devices and scenes, or leave it empty to use the top of your dashboard.")

    @Parameter(title: "Devices", optionsProvider: TappableOptions()) var devices: [DeviceItem]?
    @Parameter(title: "Scenes") var scenes: [SceneItem]?
}

struct TappableOptions: DynamicOptionsProvider {
    func results() async throws -> [DeviceItem] {
        try await HomeService.snapshot(cached: true).devices.filter { $0.available && $0.tapCommand != nil && $0.kind != "scene" }.map(DeviceItem.init)
    }
}

struct HomeWidgetProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> HomeWidgetEntry {
        HomeWidgetEntry(date: Date(), tiles: [], message: "Your home")
    }

    func snapshot(for configuration: FavouritesConfiguration, in context: Context) async -> HomeWidgetEntry {
        await entry(configuration, cached: context.isPreview)
    }

    func timeline(for configuration: FavouritesConfiguration, in context: Context) async -> Timeline<HomeWidgetEntry> {
        let entry = await entry(configuration, cached: false)
        let moving = entry.tiles.contains { $0.state == "Opening" || $0.state == "Closing" }
        return Timeline(entries: [entry], policy: .after(Date().addingTimeInterval(moving ? 20 : 15 * 60)))
    }

    private func entry(_ configuration: FavouritesConfiguration, cached: Bool) async -> HomeWidgetEntry {
        do {
            let snapshot = try await HomeService.snapshot(cached: cached)
            let chosen = (configuration.devices ?? []).map(\.id) + (configuration.scenes ?? []).map(\.id)
            return HomeWidgetEntry(date: Date(), tiles: WidgetTile.favourites(snapshot, chosen: chosen))
        } catch let error as APIError where error.unauthorized {
            return .signedOut
        } catch {
            return HomeWidgetEntry(date: Date(), tiles: [], message: error.localizedDescription)
        }
    }
}

struct HomeWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "com.zaintechsavvy.hearth.favourites", intent: FavouritesConfiguration.self, provider: HomeWidgetProvider()) { entry in
            HomeWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("Favourites")
        .description("Lights, locks, the garage and scenes, a tap away.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

private struct HomeWidgetEntryView: View {
    let entry: HomeWidgetEntry
    @Environment(\.widgetFamily) private var family

    var body: some View { HomeWidgetView(entry: entry, family: family) }
}

struct StatusProvider: TimelineProvider {
    let kind: StatusEntry.Kind

    func placeholder(in context: Context) -> StatusEntry { StatusEntry(kind, nil) }

    func getSnapshot(in context: Context, completion: @escaping @Sendable (StatusEntry) -> Void) {
        let kind = kind
        Task { completion(StatusEntry(kind, try? await HomeService.snapshot(cached: true))) }
    }

    func getTimeline(in context: Context, completion: @escaping @Sendable (Timeline<StatusEntry>) -> Void) {
        let kind = kind
        Task {
            let entry = StatusEntry(kind, try? await HomeService.snapshot())
            let moving = entry.state == "Opening" || entry.state == "Closing"
            completion(Timeline(entries: [entry], policy: .after(Date().addingTimeInterval(moving ? 20 : 15 * 60))))
        }
    }
}

struct GarageStatusWidget: Widget {
    var body: some WidgetConfiguration { statusConfiguration(.garage, name: "Garage", description: "Whether the garage is open.") }
}

struct LockStatusWidget: Widget {
    var body: some WidgetConfiguration { statusConfiguration(.lock, name: "Door lock", description: "Whether the door is locked.") }
}

struct TemperatureWidget: Widget {
    var body: some WidgetConfiguration { statusConfiguration(.temperature, name: "Indoor temperature", description: "The temperature inside.") }
}

@MainActor
private func statusConfiguration(_ kind: StatusEntry.Kind, name: LocalizedStringResource, description: LocalizedStringResource) -> some WidgetConfiguration {
    StaticConfiguration(kind: "com.zaintechsavvy.hearth.status.\(kind)", provider: StatusProvider(kind: kind)) { entry in
        StatusEntryView(entry: entry)
    }
    .configurationDisplayName(name)
    .description(description)
    .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryInline])
}

private struct StatusEntryView: View {
    let entry: StatusEntry
    @Environment(\.widgetFamily) private var family

    var body: some View { StatusWidgetView(entry: entry, family: family) }
}
