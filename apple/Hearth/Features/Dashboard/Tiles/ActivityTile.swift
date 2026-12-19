import SwiftUI

/// The latest changes at home, read again whenever the home changes. A tap opens Activity. Every row is one line of a
/// fixed height, so how many fit whole follows from the tile's size alone; a wide tile reads in two columns, and a narrow
/// one drops the icons before the words.
struct ActivityTile: View {
    let tile: Tile
    @Environment(HomeStore.self) private var store
    @Environment(\.showActivity) private var showActivity
    @State private var entries: [ActivityEntry]?
    @State private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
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
                GeometryReader { space in rows(entries, in: space.size) }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .tileSurface(.rest)
        .tileGesture(onTap: { showActivity(()) }, onHold: nil)
        .task(id: store.changes) {
            do {
                let latest = Array(ActivityGrouping.group(try await store.activity().entries).prefix(24))
                if latest != entries { entries = latest }
                error = nil
            } catch {
                if entries == nil { self.error = "The activity log is unavailable." }
            }
        }
    }

    private func rows(_ entries: [ActivityEntry], in size: CGSize) -> some View {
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
                            ActivityRow(entry: shown[index], device: store.snapshot?.device(shown[index].deviceId), style: .tile, showsIcon: !narrow)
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
