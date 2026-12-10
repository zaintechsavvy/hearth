import AppIntents
import WidgetKit

/// The Hearth widget's timeline: the tiles for its configuration and family. A tile armed for a second tap gets an
/// entry each second until it lapses, so its ring counts down and it reverts on its own.
struct HearthProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> WidgetEntry<[WidgetTile]> {
        WidgetEntry(content: AppGroup.cachedSnapshot().map { WidgetTile.tiles($0, family: context.family) })
    }

    func snapshot(for configuration: HearthConfiguration, in context: Context) async -> WidgetEntry<[WidgetTile]> {
        await entry(configuration, context.family, cached: context.isPreview)
    }

    func timeline(for configuration: HearthConfiguration, in context: Context) async -> Timeline<WidgetEntry<[WidgetTile]>> {
        let entry = await entry(configuration, context.family, cached: false)
        let now = Date()
        guard let tiles = entry.content else { return Timeline(entries: [entry], policy: .after(now.addingTimeInterval(15 * 60))) }
        let ticks = Set(tiles.compactMap(\.armedUntil).flatMap { until in (0...Int(ArmedAction.window)).map { until.addingTimeInterval(-Double($0)) } }).filter { $0 > now }.sorted()
        let moving = tiles.contains { ["Opening", "Closing", "Locking", "Unlocking"].contains($0.state) }
        return Timeline(entries: [entry] + ticks.map { WidgetEntry(date: $0, content: WidgetTile.lapsed(tiles, at: $0)) },
                        policy: .after(now.addingTimeInterval(moving ? 20 : 15 * 60)))
    }

    private func entry(_ configuration: HearthConfiguration, _ family: WidgetFamily, cached: Bool) async -> WidgetEntry<[WidgetTile]> {
        do {
            let snapshot = try await HomeService.snapshot(cached: cached)
            return WidgetEntry(content: WidgetTile.tiles(snapshot, chosen: (configuration.items ?? []).map(\.id), family: family))
        } catch let error as APIError where error.unauthorized {
            return .signedOut
        } catch {
            return WidgetEntry(message: error.localizedDescription)
        }
    }
}
