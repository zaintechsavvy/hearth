import SwiftUI

/// The latest changes at home, as the store last read them, read again whenever Activity is written to. A tap opens
/// Activity. Every row has a fixed height, so how many fit whole follows from the tile's size alone; a tile two rows high
/// fills with lines two tall, who and when under the change, the last running off its bottom edge; a wide tile reads in two columns, and a narrow one drops the
/// icons before the words.
struct ActivityTile: View {
    let tile: Tile
    @Environment(HomeStore.self) private var store
    @Environment(AppModel.self) private var app: AppModel?
    @Environment(\.showActivity) private var showActivity
    @State private var error: String?

    /// The latest lines, with changes sent from here shown before the server tells of them, each under its tile's name.
    private func latest(_ tiles: ActivityTiles) -> [ActivityEntry]? {
        store.recentActivity.map { Array(ActivityGrouping.group(store.withSent($0, tiles: tiles, by: app?.account?.firstName)).prefix(24)).map(tiles.named) }
    }

    var body: some View {
        let tiles = ActivityTiles(store.snapshot, homeKit: store.homeKit)
        let entries = latest(tiles)
        let roomy = tile.size.rows <= 2
        return VStack(alignment: .leading, spacing: roomy ? 11 : 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("Activity").font(roomy ? .subheadline.weight(.semibold) : .subheadline.weight(.medium))
                Spacer()
                Text("See all").font(.footnote.weight(.medium)).foregroundStyle(.secondary)
            }
            if let error {
                Text(error).font(.caption).foregroundStyle(.secondary)
            } else if let entries, entries.isEmpty {
                Text("Nothing yet today.").font(.caption).foregroundStyle(.secondary)
            } else if let entries {
                GeometryReader { space in rows(entries, tiles: tiles, in: space.size) }
                    .padding(.bottom, roomy ? -16 : 0)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .tileSurface(.rest)
        .tileGesture(onTap: { showActivity(()) }, onHold: nil)
        .task(id: store.activityVersion) {
            do {
                try await store.loadRecentActivity()
                error = nil
            } catch {
                if store.recentActivity == nil, !Task.isCancelled { self.error = "The activity log is unavailable." }
            }
        }
    }

    private func rows(_ entries: [ActivityEntry], tiles: ActivityTiles, in size: CGSize) -> some View {
        let spacing: CGFloat = 10
        let columns = size.width >= 440 ? 2 : 1
        let short = tile.size.rows <= 2
        let height = ActivityRow.height(roomy: short)
        let lines = short ? Int(((size.height + spacing) / (height + spacing)).rounded(.up)) : max(0, Int((size.height + spacing) / (height + spacing)))
        let shown = Array(entries.prefix(lines * columns))
        let narrow = size.width / CGFloat(columns) <= 200
        let gap = short ? spacing : lines > 1 ? min(16, (size.height - CGFloat(lines) * height) / CGFloat(lines - 1)) : spacing
        return Grid(alignment: .leading, horizontalSpacing: 20, verticalSpacing: gap) {
            ForEach(Array(stride(from: 0, to: shown.count, by: columns)), id: \.self) { start in
                GridRow {
                    ForEach(start..<start + columns, id: \.self) { index in
                        if index < shown.count {
                            ActivityRow(entry: shown[index], device: tiles.device(shown[index]), tileIcon: tiles.icon(shown[index]), style: .tile, showsIcon: !narrow, roomy: short)
                        } else {
                            Color.clear.frame(height: height)
                        }
                    }
                }
            }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .clipped()
        .mask {
            LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: short ? 0.8 : 1), .init(color: short ? .clear : .black, location: 1)], startPoint: .top, endPoint: .bottom)
        }
    }
}

extension EnvironmentValues {
    @Entry var showActivity = EnvironmentAction<Void> { _ in }
}
