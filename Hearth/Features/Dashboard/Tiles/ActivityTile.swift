import SwiftUI

/// The latest changes at home, read again whenever the home changes. A tap opens Activity. Rows keep their natural
/// height and the list fades out at the tile's foot, so a tall line is never squeezed and the header never moves; a
/// wide tile reads in two columns, and a narrow one drops the icons before the words.
struct ActivityTile: View {
    let tile: Tile
    @Environment(HomeStore.self) private var store
    @Environment(\.showActivity) private var showActivity
    @State private var entries: [ActivityEntry]?
    @State private var error: String?
    @State private var narrow = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text("Activity").font(.subheadline.weight(.medium))
                Spacer()
                Text("See all").font(.caption).foregroundStyle(.secondary)
            }
            if let error {
                Text(error).font(.caption).foregroundStyle(.secondary)
            } else if let entries, entries.isEmpty {
                Text("Nothing yet today.").font(.caption).foregroundStyle(.secondary)
            } else if let entries {
                rows(entries)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, minHeight: 0, maxHeight: .infinity, alignment: .topLeading)
                    .clipped()
                    .mask {
                        VStack(spacing: 0) {
                            Color.black
                            LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: 36)
                        }
                    }
                    .animation(.smooth(duration: 0.3), value: entries.map(\.id))
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .onGeometryChange(for: Bool.self) { $0.size.width - 36 <= 230 } action: { narrow = $0 }
        .tileSurface(.rest)
        .tileGesture(onTap: { showActivity(()) }, onHold: nil)
        .task(id: store.changes) {
            do {
                let latest = Array(try await store.activity().entries.prefix(12))
                if latest != entries { entries = latest }
                error = nil
            } catch {
                if entries == nil { self.error = "The activity log is unavailable." }
            }
        }
    }

    @ViewBuilder private func rows(_ entries: [ActivityEntry]) -> some View {
        if tile.size.columns >= 4 {
            Grid(alignment: .leading, horizontalSpacing: 20, verticalSpacing: 8) {
                ForEach(Array(stride(from: 0, to: entries.count, by: 2)), id: \.self) { start in
                    GridRow {
                        ForEach(entries[start..<min(start + 2, entries.count)]) { row($0) }
                    }
                }
            }
        } else {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(entries) { row($0) }
            }
        }
    }

    private func row(_ entry: ActivityEntry) -> some View {
        ActivityRow(entry: entry, device: store.snapshot?.device(entry.deviceId), style: .tile, showsIcon: !narrow)
    }
}

extension EnvironmentValues {
    @Entry var showActivity = EnvironmentAction<Void> { _ in }
}
