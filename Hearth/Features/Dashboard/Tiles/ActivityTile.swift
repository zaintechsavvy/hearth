import SwiftUI

/// The latest changes at home, read again whenever the home changes. A tap opens Activity. Every row is one line of a
/// fixed height, so how many fit whole follows from the tile's size alone; a wide tile reads in two columns, and a narrow
/// one drops the icons before the words.
struct ActivityTile: View {
    let tile: Tile
    @Environment(HomeStore.self) private var store
    @Environment(AppModel.self) private var app: AppModel?
    @Environment(\.showActivity) private var showActivity
    @State private var fetched: [ActivityEntry]?
    @State private var error: String?

    /// The latest lines, with changes sent from here shown before the server tells of them, each under its tile's name.
    private func latest(_ tiles: ActivityTiles) -> [ActivityEntry]? {
        fetched.map { Array(ActivityGrouping.group(store.withSent($0, tiles: tiles, by: app?.account?.firstName)).prefix(24)).map(tiles.named) }
    }

    var body: some View {
        let tiles = ActivityTiles(store.snapshot, homeKit: store.homeKit)
        let entries = latest(tiles)
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("Activity").font(.subheadline.weight(.medium))
                Spacer()
                Text("See all").font(.footnote.weight(.medium)).foregroundStyle(.secondary)
            }
            if let error {
                Text(error).font(.caption).foregroundStyle(.secondary)
            } else if let entries, entries.isEmpty {
                Text("Nothing yet today.").font(.caption).foregroundStyle(.secondary)
            } else if let entries {
                GeometryReader { space in rows(entries, tiles: tiles, in: space.size) }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .tileSurface(.rest)
        .tileGesture(onTap: { showActivity(()) }, onHold: nil)
        .task(id: "\(store.changes)|\(store.activityChanges)") {
            do {
                let page = try await store.activity().entries
                if page != fetched { fetched = page }
                error = nil
            } catch {
                if fetched == nil { self.error = "The activity log is unavailable." }
            }
        }
    }

    private func rows(_ entries: [ActivityEntry], tiles: ActivityTiles, in size: CGSize) -> some View {
        let spacing: CGFloat = 10
        let columns = size.width >= 440 ? 2 : 1
        let lines = max(0, Int((size.height + spacing) / (ActivityRow.tileHeight + spacing)))
        let shown = Array(entries.prefix(lines * columns))
        let narrow = size.width / CGFloat(columns) <= 200
        let gap = lines > 1 ? min(16, (size.height - CGFloat(lines) * ActivityRow.tileHeight) / CGFloat(lines - 1)) : spacing
        return Grid(alignment: .leading, horizontalSpacing: 20, verticalSpacing: gap) {
            ForEach(Array(stride(from: 0, to: shown.count, by: columns)), id: \.self) { start in
                GridRow {
                    ForEach(start..<start + columns, id: \.self) { index in
                        if index < shown.count {
                            ActivityRow(entry: shown[index], device: tiles.device(shown[index]), tileIcon: tiles.icon(shown[index]), style: .tile, showsIcon: !narrow)
                        } else {
                            Color.clear.frame(height: ActivityRow.tileHeight)
                        }
                    }
                }
            }
        }
        .frame(width: size.width, alignment: .topLeading)
    }
}

extension EnvironmentValues {
    @Entry var showActivity = EnvironmentAction<Void> { _ in }
}
